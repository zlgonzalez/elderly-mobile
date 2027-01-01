import 'dart:convert';
import 'package:crypto/crypto.dart';

class PIISanitizer {
  static const String defaultDevSalt = 'kubo-telemetry-privacy-salt-2026';

  final String appSalt;
  late final Hmac _hmac;

  static const Set<String> _redactedKeyPatterns = {
    'password',
    'pass',
    'token',
    'secret',
    'jwt',
    'auth',
    'authorization',
    'patient_name',
    'name',
    'first_name',
    'last_name',
    'full_name',
    'email',
    'phone',
    'phone_number',
    'ssn',
    'government_id',
    'notes',
    'clinical_notes',
    'diagnosis',
    'medical_history',
    'dob',
    'date_of_birth',
    'address',
    'medication',
    'allergy',
    'allergies',
  };

  static const Set<String> _pseudonymizedKeys = {
    'user_id',
    'account_id',
    'caregiver_id',
    'admin_id',
    'resident_id',
    'patient_id',
  };

  static final Set<String> _exactOnlyRedactedKeys = {'dob', 'pass', 'auth'};
  static final Set<String> _normalizedSubstringRedactedPatterns =
      _redactedKeyPatterns
          .where((p) => !_exactOnlyRedactedKeys.contains(p))
          .map(_normalizeKey)
          .toSet();
  static final Set<String> _normalizedExactRedactedKeys =
      _redactedKeyPatterns.map(_normalizeKey).toSet();
  static final Set<String> _normalizedPseudonymizedKeys =
      _pseudonymizedKeys.map(_normalizeKey).toSet();

  static String _normalizeKey(String key) =>
      key.toLowerCase().replaceAll(RegExp(r'[_-]'), '');

  static final RegExp _emailRegex =
      RegExp(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b');
  static final RegExp _bearerRegex =
      RegExp(r'Bearer\s+[A-Za-z0-9\-._~+/]+=*', caseSensitive: false);
  static final RegExp _jwtRegex =
      RegExp(r'\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b');
  static final RegExp _ssnRegex = RegExp(r'\b\d{3}-\d{2}-\d{4}\b');
  static final RegExp _phoneRegex =
      RegExp(r'\b(?:\+?1[-.\s]?)?\(?\d{3}\)?[-.\s]\d{3}[-.\s]\d{4}\b');
  static final RegExp _urlQueryRegex = RegExp(r'(https?://[^\s?]+)\?[^\s]+');

  PIISanitizer({this.appSalt = defaultDevSalt}) {
    _hmac = Hmac(sha256, utf8.encode(appSalt));
  }

  /// Hashes user/resident identifiers using HMAC-SHA256 for distinct metrics.
  String hashIdentifier(String rawIdentifier) {
    if (rawIdentifier.isEmpty) return '';
    final digest = _hmac.convert(utf8.encode(rawIdentifier));
    return digest.toString();
  }

  /// Scrubs embedded emails, JWT/Bearer tokens, SSNs, and URL query strings from free-text values.
  String sanitizeString(String input) {
    if (input.isEmpty) return input;
    return input
        .replaceAll(_bearerRegex, 'Bearer [REDACTED]')
        .replaceAll(_jwtRegex, '[REDACTED_JWT]')
        .replaceAll(_emailRegex, '[REDACTED_EMAIL]')
        .replaceAll(_ssnRegex, '[REDACTED_SSN]')
        .replaceAll(_phoneRegex, '[REDACTED_PHONE]')
        .replaceAllMapped(_urlQueryRegex, (m) => '${m.group(1)}?[REDACTED]');
  }

  /// Recursively scrubs sensitive keys and values from telemetry payloads.
  Map<String, dynamic> sanitizeMap(Map<String, dynamic> map) {
    final sanitized = <String, dynamic>{};

    for (final entry in map.entries) {
      final keyLower = entry.key.toLowerCase();
      final keyNormalized = _normalizeKey(entry.key);

      // 1. Pseudonymize user/caregiver/resident IDs (snake_case & camelCase)
      if (_pseudonymizedKeys.contains(keyLower) ||
          _normalizedPseudonymizedKeys.contains(keyNormalized)) {
        sanitized[entry.key] = hashIdentifier(entry.value.toString());
        continue;
      }

      // 2. Redact passwords, PHI, names, tokens (snake_case & camelCase)
      if (_redactedKeyPatterns.contains(keyLower) ||
          _normalizedExactRedactedKeys.contains(keyNormalized) ||
          _normalizedSubstringRedactedPatterns
              .any((pat) => keyNormalized.contains(pat))) {
        sanitized[entry.key] = '[REDACTED]';
        continue;
      }

      // 3. Recurse nested objects & scrub string values
      final value = entry.value;
      if (value is Map<String, dynamic>) {
        sanitized[entry.key] = sanitizeMap(value);
      } else if (value is List) {
        sanitized[entry.key] = _sanitizeList(value);
      } else if (value is String) {
        sanitized[entry.key] = sanitizeString(value);
      } else {
        sanitized[entry.key] = value;
      }
    }

    return sanitized;
  }

  List<dynamic> _sanitizeList(List<dynamic> list) {
    return list.map((item) {
      if (item is Map<String, dynamic>) {
        return sanitizeMap(item);
      } else if (item is List) {
        return _sanitizeList(item);
      } else if (item is String) {
        return sanitizeString(item);
      }
      return item;
    }).toList();
  }

  /// Strips query parameters and normalizes route patterns.
  String sanitizeUrl(String url) {
    try {
      final uri = Uri.parse(url);
      final cleanPath = uri.path
          .replaceAll(
            RegExp(
                r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'),
            '{id}',
          )
          .replaceAll(RegExp(r'/\d+(?=/|$)'), '/{id}');
      return cleanPath;
    } catch (_) {
      return url;
    }
  }
}
