import 'package:flutter_test/flutter_test.dart';
import 'package:elderly_mobile/core/security/secure_token_storage.dart';

void main() {
  group('SecureTokenStorage (FR-007)', () {
    test('saves, reads, updates tokens, updates lastActivity, and clears session', () async {
      final storage = InMemorySecureTokenStorage();
      expect(await storage.readSession(), isNull);

      final initial = AuthSessionTokens(
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        institutionId: 'inst-1',
        userProfileJson: '{"id":"u1","username":"clara","fullName":"Clara","role":"caregiver"}',
        lastActivityEpochMs: 1000,
      );
      await storage.saveSession(initial);

      final loaded = await storage.readSession();
      expect(loaded, isNotNull);
      expect(loaded!.accessToken, 'access-1');
      expect(loaded.refreshToken, 'refresh-1');
      expect(loaded.institutionId, 'inst-1');

      await storage.updateTokens(
        accessToken: 'access-2',
        refreshToken: 'refresh-2',
      );
      final updated = await storage.readSession();
      expect(updated!.accessToken, 'access-2');
      expect(updated.refreshToken, 'refresh-2');

      final now = DateTime.fromMillisecondsSinceEpoch(999999);
      await storage.updateLastActivity(now);
      expect((await storage.readSession())!.lastActivityEpochMs, 999999);

      await storage.clearSession();
      expect(await storage.readSession(), isNull);
    });

    test('AuthSessionTokens JSON roundtrip preserves all fields', () {
      const tokens = AuthSessionTokens(
        accessToken: 'tok-abc',
        refreshToken: 'ref-xyz',
        institutionId: 'inst-99',
        userProfileJson: '{"id":"1"}',
        lastActivityEpochMs: 123456789,
      );
      final restored = AuthSessionTokens.fromJson(tokens.toJson());
      expect(restored.accessToken, tokens.accessToken);
      expect(restored.refreshToken, tokens.refreshToken);
      expect(restored.institutionId, tokens.institutionId);
      expect(restored.userProfileJson, tokens.userProfileJson);
      expect(restored.lastActivityEpochMs, tokens.lastActivityEpochMs);
    });
  });
}
