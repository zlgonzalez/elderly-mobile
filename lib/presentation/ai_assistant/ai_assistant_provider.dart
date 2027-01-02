import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/repositories/ai_assistant_repository.dart';
import '../../domain/entities/ai_message.dart';
import '../family_portal/resident_provider.dart';

class AiAssistantState {
  final List<AiMessage> messages;
  final bool isGenerating;
  final List<String> quickSuggestions;

  const AiAssistantState({
    this.messages = const [],
    this.isGenerating = false,
    this.quickSuggestions = const [
      'What should I bring on visits?',
      'How to soothe agitation during sundowning?',
      'Dignity-first ways to encourage meal intake',
      'Montessori activities for calm afternoons',
      'What does Margaret enjoy most?',
    ],
  });

  AiAssistantState copyWith({
    List<AiMessage>? messages,
    bool? isGenerating,
    List<String>? quickSuggestions,
  }) {
    return AiAssistantState(
      messages: messages ?? this.messages,
      isGenerating: isGenerating ?? this.isGenerating,
      quickSuggestions: quickSuggestions ?? this.quickSuggestions,
    );
  }
}

class AiAssistantNotifier extends StateNotifier<AiAssistantState> {
  final AiAssistantRepository _repository;
  final String _residentName;
  final String _residentContextId;
  StreamSubscription<String>? _activeStreamSub;
  Completer<void>? _activeCompleter;
  int _streamToken = 0;

  AiAssistantNotifier({
    required AiAssistantRepository repository,
    required String residentName,
    String? residentId,
  })  : _repository = repository,
        _residentName = residentName,
        _residentContextId =
            (residentId != null && residentId.isNotEmpty) ? residentId : residentName,
        super(const AiAssistantState()) {
    _initWelcome();
  }

  void _completeActiveStream() {
    final completer = _activeCompleter;
    _activeCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  @override
  void dispose() {
    _streamToken++;
    _activeStreamSub?.cancel();
    _activeStreamSub = null;
    _completeActiveStream();
    super.dispose();
  }

  void _initWelcome() {
    state = state.copyWith(
      messages: [
        AiMessage(
          id: 'welcome_1',
          sender: MessageSender.assistant,
          content: 'Hello! I am your Kubo Care Companion. How can I support you and $_residentName today?',
          timestamp: DateTime.now(),
        ),
      ],
    );
  }

  Future<void> sendMessage(String text, {String? contextScreen}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || state.isGenerating || !mounted) return;

    if (_activeStreamSub != null) {
      await _activeStreamSub!.cancel();
      _activeStreamSub = null;
      _completeActiveStream();
      if (!mounted) return;
    } else {
      _completeActiveStream();
    }
    final token = ++_streamToken;

    final userMsg = AiMessage(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      sender: MessageSender.user,
      content: trimmed,
      timestamp: DateTime.now(),
      contextScreen: contextScreen,
    );

    final assistantMsgId = 'reply_${DateTime.now().millisecondsSinceEpoch}';
    final initialAssistantMsg = AiMessage(
      id: assistantMsgId,
      sender: MessageSender.assistant,
      content: '',
      timestamp: DateTime.now(),
      isStreaming: true,
      contextScreen: contextScreen,
    );

    state = state.copyWith(
      messages: [...state.messages, userMsg, initialAssistantMsg],
      isGenerating: true,
    );

    final completer = Completer<void>();
    _activeCompleter = completer;
    final buffer = StringBuffer();

    try {
      final stream = _repository.streamResponse(
        trimmed,
        residentContext: _residentContextId,
        screenContext: contextScreen,
      );

      _activeStreamSub = stream.listen(
        (chunk) {
          if (!mounted || token != _streamToken) return;
          buffer.write(chunk);
          final currentContent = buffer.toString();

          final updatedList = state.messages.map((m) {
            if (m.id == assistantMsgId) {
              return m.copyWith(content: currentContent);
            }
            return m;
          }).toList();

          state = state.copyWith(messages: updatedList);
        },
        onError: (_) {
          _activeStreamSub = null;
          if (!mounted || token != _streamToken) {
            if (!completer.isCompleted) completer.complete();
            return;
          }
          final errorList = state.messages.map((m) {
            if (m.id == assistantMsgId) {
              return m.copyWith(
                content:
                    'I apologize, but I encountered an issue. In Montessori care, focusing on calm presence and comfort is always the best path.',
                isStreaming: false,
              );
            }
            return m;
          }).toList();
          state = state.copyWith(messages: errorList, isGenerating: false);
          if (!completer.isCompleted) completer.complete();
        },
        onDone: () {
          _activeStreamSub = null;
          if (!mounted || token != _streamToken) {
            if (!completer.isCompleted) completer.complete();
            return;
          }
          final finalList = state.messages.map((m) {
            if (m.id == assistantMsgId) {
              return m.copyWith(isStreaming: false);
            }
            return m;
          }).toList();
          state = state.copyWith(messages: finalList, isGenerating: false);
          if (!completer.isCompleted) completer.complete();
        },
        cancelOnError: true,
      );

      await completer.future;
    } catch (_) {
      if (!mounted || token != _streamToken) return;
      final errorList = state.messages.map((m) {
        if (m.id == assistantMsgId) {
          return m.copyWith(
            content:
                'I apologize, but I encountered an issue. In Montessori care, focusing on calm presence and comfort is always the best path.',
            isStreaming: false,
          );
        }
        return m;
      }).toList();
      state = state.copyWith(messages: errorList, isGenerating: false);
    } finally {
      if (identical(_activeCompleter, completer)) {
        _activeCompleter = null;
      }
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  void clearHistory() {
    _streamToken++;
    _activeStreamSub?.cancel();
    _activeStreamSub = null;
    _completeActiveStream();
    if (!mounted) return;
    state = state.copyWith(isGenerating: false);
    _initWelcome();
  }
}

final aiAssistantProvider = StateNotifierProvider<AiAssistantNotifier, AiAssistantState>((ref) {
  final repo = ref.watch(aiAssistantRepositoryProvider);
  final resident = ref.watch(activeResidentProvider);
  return AiAssistantNotifier(
    repository: repo,
    residentName: resident?.fullName ?? 'your loved one',
    residentId: resident?.id,
  );
});
