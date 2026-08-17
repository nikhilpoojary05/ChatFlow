import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:otp/otp.dart';

/// Handles Two-Step Verification (TOTP) logic.
class TwoFactorService {
  TwoFactorService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  /// Generates a random Base32 string to be used as a TOTP secret.
  String generateTotpSecret() {
    final random = Random.secure();
    final bytes = List<int>.generate(20, (i) => random.nextInt(256));
    // Simple custom base32 encode for the secret (RFC 4648)
    const base32Chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    String secret = '';
    for (int i = 0; i < bytes.length; i++) {
      secret += base32Chars[bytes[i] % 32];
    }
    return secret;
  }

  /// Verifies a 6-digit TOTP code against a secret.
  bool verifyTotpCode(String secret, String code) {
    final now = DateTime.now().millisecondsSinceEpoch;
    // We check current, previous, and next windows for slight time sync issues
    return OTP.generateTOTPCodeString(secret, now) == code ||
        OTP.generateTOTPCodeString(secret, now - 30000) == code ||
        OTP.generateTOTPCodeString(secret, now + 30000) == code;
  }

  /// Generates 6 random recovery codes (e.g. ABCD-EFGH).
  List<String> generateRecoveryCodes() {
    final random = Random.secure();
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    return List.generate(6, (_) {
      final part1 = List.generate(4, (index) => chars[random.nextInt(chars.length)]).join();
      final part2 = List.generate(4, (index) => chars[random.nextInt(chars.length)]).join();
      return '$part1-$part2';
    });
  }

  /// Saves the 2FA settings to Firestore (ONLY accessible by the user themselves).
  Future<void> enable2FA({
    required String userId,
    required String secret,
    required List<String> recoveryCodes,
  }) async {
    await _firestore
        .collection('users')
        .doc(userId)
        .collection('security')
        .doc('2fa')
        .set({
      'enabled': true,
      'secret': secret,
      'recoveryCodes': recoveryCodes,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Disables 2FA.
  Future<void> disable2FA(String userId) async {
    await _firestore
        .collection('users')
        .doc(userId)
        .collection('security')
        .doc('2fa')
        .delete();
  }

  /// Checks if 2FA is enabled for a user and returns the secret/recovery codes if it is.
  Future<Map<String, dynamic>?> get2FAData(String userId) async {
    final doc = await _firestore
        .collection('users')
        .doc(userId)
        .collection('security')
        .doc('2fa')
        .get();

    if (!doc.exists) return null;
    final data = doc.data();
    if (data == null || data['enabled'] != true) return null;
    
    return data;
  }
}
