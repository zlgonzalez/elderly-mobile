import 'dart:async';
import 'package:flutter/widgets.dart';

/// Tracks caregiver interaction and app background duration to enforce
/// HIPAA-aligned automatic logoff (FR-011).
class InactivityTimeoutController {
  final Duration timeout;
  final Duration warningLeadTime;
  final DateTime Function() _clock;
  final VoidCallback onWarningStart;
  final ValueChanged<int>? onWarningTick;
  final VoidCallback? onWarningDismissed;
  final ValueChanged<DateTime>? onActivityPersisted;
  final VoidCallback onTimeout;

  DateTime _lastActivityAt;
  DateTime? _lastPersistedAt;
  final Stopwatch _monotonicClock = Stopwatch();
  bool _isActive = false;
  bool _warningVisible = false;
  int _warningSecondsRemaining = 0;
  Timer? _warningTimer;
  Timer? _countdownTimer;

  InactivityTimeoutController({
    required this.timeout,
    this.warningLeadTime = const Duration(seconds: 60),
    DateTime Function()? clock,
    required this.onWarningStart,
    this.onWarningTick,
    this.onWarningDismissed,
    this.onActivityPersisted,
    required this.onTimeout,
  })  : _clock = clock ?? DateTime.now,
        _lastActivityAt = (clock ?? DateTime.now)();

  bool get isActive => _isActive;
  bool get isWarningVisible => _warningVisible;
  int get warningSecondsRemaining => _warningSecondsRemaining;
  DateTime get lastActivityAt => _lastActivityAt;

  void start() {
    _isActive = true;
    _lastActivityAt = _clock();
    _monotonicClock
      ..reset()
      ..start();
    _warningVisible = false;
    _persistActivityIfDue(force: true);
    _scheduleTimers();
  }

  void stop() {
    _isActive = false;
    _monotonicClock.stop();
    _cancelTimers();
    if (_warningVisible) {
      _warningVisible = false;
      onWarningDismissed?.call();
    }
  }

  /// Resets the inactivity clock on pointer/keyboard interaction or "Stay Signed In".
  void recordActivity({bool fromWarningAction = false}) {
    if (!_isActive) return;
    if (_warningVisible && !fromWarningAction) return;

    final now = _clock();
    // Throttle high-frequency pointer moves (60-120 Hz) to avoid timer churn.
    if (!fromWarningAction &&
        now.difference(_lastActivityAt) < const Duration(seconds: 1)) {
      return;
    }

    _lastActivityAt = now;
    _monotonicClock
      ..reset()
      ..start();
    _persistActivityIfDue(force: fromWarningAction);
    if (_warningVisible) {
      _warningVisible = false;
      onWarningDismissed?.call();
    }
    _scheduleTimers();
  }

  /// Persists activity on background pause and evaluates elapsed background time on resume.
  void handleLifecycleChange(AppLifecycleState state) {
    if (!_isActive) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _persistActivityIfDue(force: true);
      return;
    }
    if (state == AppLifecycleState.resumed) {
      final wallElapsed = _clock().difference(_lastActivityAt);
      if (wallElapsed.isNegative) {
        // Wall-clock moved backward: fail closed immediately so tampering cannot extend sessions.
        _triggerTimeout();
        return;
      }
      final monotonicElapsed = _monotonicClock.elapsed;
      final elapsed =
          monotonicElapsed > wallElapsed ? monotonicElapsed : wallElapsed;
      if (elapsed >= timeout) {
        _triggerTimeout();
        return;
      }
      final remaining = timeout - elapsed;
      if (warningLeadTime <= Duration.zero) {
        _scheduleTimers(overrideDelay: remaining);
      } else if (remaining <= warningLeadTime) {
        final maxSec = warningLeadTime.inSeconds < 1 ? 1 : warningLeadTime.inSeconds;
        _startWarningCountdown(remaining.inSeconds.clamp(1, maxSec));
      } else {
        _scheduleTimers(overrideDelay: remaining - warningLeadTime);
      }
    }
  }

  void _persistActivityIfDue({bool force = false}) {
    final cb = onActivityPersisted;
    if (cb == null) return;
    final now = _clock();
    if (force ||
        _lastPersistedAt == null ||
        now.difference(_lastPersistedAt!) >= const Duration(seconds: 30)) {
      _lastPersistedAt = now;
      cb(now);
    }
  }

  void _scheduleTimers({Duration? overrideDelay}) {
    _cancelTimers();
    if (!_isActive) return;

    final effectiveWarningLead =
        warningLeadTime >= timeout ? Duration.zero : warningLeadTime;
    final delayToWarning =
        overrideDelay ?? (timeout - effectiveWarningLead);

    if (delayToWarning <= Duration.zero) {
      _startWarningCountdown(effectiveWarningLead.inSeconds);
      return;
    }

    _warningTimer = Timer(delayToWarning, () {
      if (!_isActive) return;
      if (effectiveWarningLead <= Duration.zero) {
        _triggerTimeout();
      } else {
        _startWarningCountdown(effectiveWarningLead.inSeconds);
      }
    });
  }

  void _startWarningCountdown(int seconds) {
    _cancelTimers();
    if (!_isActive) return;
    if (seconds <= 0) {
      _triggerTimeout();
      return;
    }
    _warningVisible = true;
    _warningSecondsRemaining = seconds;
    onWarningStart();
    onWarningTick?.call(_warningSecondsRemaining);

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!_isActive) {
        timer.cancel();
        return;
      }
      _warningSecondsRemaining -= 1;
      if (_warningSecondsRemaining <= 0) {
        timer.cancel();
        _triggerTimeout();
      } else {
        onWarningTick?.call(_warningSecondsRemaining);
      }
    });
  }

  void _triggerTimeout() {
    _cancelTimers();
    _isActive = false;
    if (_warningVisible) {
      _warningVisible = false;
      onWarningDismissed?.call();
    }
    onTimeout();
  }

  void _cancelTimers() {
    _warningTimer?.cancel();
    _warningTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  void dispose() {
    _cancelTimers();
    _isActive = false;
  }
}
