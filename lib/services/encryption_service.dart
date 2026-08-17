import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Handles E2EE key generation, secure local storage, and message encryption/decryption.
class EncryptionService {
  EncryptionService({
    FlutterSecureStorage? secureStorage,
    FirebaseFirestore? firestore,
  })  : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FlutterSecureStorage _secureStorage;
  final FirebaseFirestore _firestore;

  static const String _privateKeyStorageKey = 'e2ee_private_key';

  // We use X25519 for Key Exchange and AES-GCM for Authenticated Encryption
  final _keyExchangeAlgorithm = X25519();
  final _encryptionAlgorithm = AesGcm.with256bits();

  /// Generates a new X25519 key pair, stores the private key locally,
  /// and publishes the public key to Firestore.
  Future<void> generateAndStoreKeys(String userId) async {
    // 1. Generate Key Pair
    final keyPair = await _keyExchangeAlgorithm.newKeyPair();
    
    // 2. Extract keys
    final privateKey = await keyPair.extractPrivateKeyBytes();
    final publicKey = await keyPair.extractPublicKey();

    // 3. Store Private Key Securely (Base64 encoded)
    await _secureStorage.write(
      key: '${_privateKeyStorageKey}_$userId',
      value: base64Encode(privateKey),
    );

    // 4. Publish Public Key to Firestore
    await _firestore.collection('public_keys').doc(userId).set({
      'publicKey': base64Encode(publicKey.bytes),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Retrieves the local private key for the given user.
  Future<SimpleKeyPair?> _getLocalKeyPair(String userId) async {
    final privateKeyBase64 = await _secureStorage.read(key: '${_privateKeyStorageKey}_$userId');
    if (privateKeyBase64 == null) return null;

    final privateKeyBytes = base64Decode(privateKeyBase64);
    
    // To construct a SimpleKeyPair, we need the public key too.
    final keyPair = await _keyExchangeAlgorithm.newKeyPairFromSeed(privateKeyBytes);
    return keyPair;
  }

  /// Fetches a user's public key from Firestore.
  Future<SimplePublicKey?> getPublicKey(String userId) async {
    final doc = await _firestore.collection('public_keys').doc(userId).get();
    if (!doc.exists) return null;

    final data = doc.data();
    if (data == null || data['publicKey'] == null) return null;

    final publicKeyBytes = base64Decode(data['publicKey'] as String);
    return SimplePublicKey(publicKeyBytes, type: KeyPairType.x25519);
  }

  /// Encrypts a plaintext message for a specific recipient.
  /// Returns a map containing the ciphertext and nonce (IV), both base64 encoded.
  Future<Map<String, String>?> encryptMessage({
    required String plaintext,
    required String currentUserId,
    required String recipientId,
  }) async {
    // 1. Get our local key pair
    final ourKeyPair = await _getLocalKeyPair(currentUserId);
    if (ourKeyPair == null) return null; // We don't have keys generated yet

    // 2. Get recipient's public key
    final recipientPublicKey = await getPublicKey(recipientId);
    if (recipientPublicKey == null) return null; // Recipient hasn't generated keys

    // 3. Perform ECDH to derive a shared secret
    final sharedSecret = await _keyExchangeAlgorithm.sharedSecretKey(
      keyPair: ourKeyPair,
      remotePublicKey: recipientPublicKey,
    );

    // 4. Encrypt the message using AES-GCM
    final secretBox = await _encryptionAlgorithm.encrypt(
      utf8.encode(plaintext),
      secretKey: sharedSecret,
    );

    // return ciphertext (which includes the MAC appended automatically by cryptography package)
    // and the nonce.
    return {
      'ciphertext': base64Encode(secretBox.cipherText),
      'nonce': base64Encode(secretBox.nonce),
      'mac': base64Encode(secretBox.mac.bytes),
    };
  }

  /// Decrypts a ciphertext message sent by a specific sender.
  Future<String?> decryptMessage({
    required String ciphertextBase64,
    required String nonceBase64,
    required String macBase64,
    required String currentUserId,
    required String senderId,
  }) async {
    try {
      // 1. Get our local key pair
      final ourKeyPair = await _getLocalKeyPair(currentUserId);
      if (ourKeyPair == null) return null;

      // 2. Get sender's public key
      final senderPublicKey = await getPublicKey(senderId);
      if (senderPublicKey == null) return null;

      // 3. Perform ECDH to derive the shared secret
      final sharedSecret = await _keyExchangeAlgorithm.sharedSecretKey(
        keyPair: ourKeyPair,
        remotePublicKey: senderPublicKey,
      );

      // 4. Decrypt
      final secretBox = SecretBox(
        base64Decode(ciphertextBase64),
        nonce: base64Decode(nonceBase64),
        mac: Mac(base64Decode(macBase64)),
      );

      final cleartextBytes = await _encryptionAlgorithm.decrypt(
        secretBox,
        secretKey: sharedSecret,
      );

      return utf8.decode(cleartextBytes);
    } catch (e) {
      // Decryption or authentication failed (MAC mismatch)
      return null;
    }
  }

  /// Checks if the current device has E2EE keys set up for the user.
  Future<bool> hasKeys(String userId) async {
    final key = await _secureStorage.read(key: '${_privateKeyStorageKey}_$userId');
    return key != null;
  }

  /// Deletes local keys (e.g. on logout)
  Future<void> deleteKeys(String userId) async {
    await _secureStorage.delete(key: '${_privateKeyStorageKey}_$userId');
  }
}
