import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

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

  // -- Caches ----------------------------------------------------------------
  //
  // Deriving a shared secret needs (a) our private key from secure storage and
  // (b) the peer's public key from Firestore, then an ECDH operation. Without
  // caching, rendering a 30-message thread cost 30 secure-storage reads, 30
  // Firestore document reads and 30 ECDH derivations -- repeated in full every
  // time the snapshot stream emitted. These caches are static so they survive
  // the short-lived EncryptionService instances that callers create per call.

  static final Map<String, SimpleKeyPair> _keyPairCache = {};
  static final Map<String, SimplePublicKey> _publicKeyCache = {};
  static final Map<String, SecretKey> _sharedSecretCache = {};

  /// Drops every cached key. Call on sign-out so the next account starts clean.
  static void clearCaches() {
    _keyPairCache.clear();
    _publicKeyCache.clear();
    _sharedSecretCache.clear();
  }

  /// Derives (and memoises) the ECDH shared secret between [currentUserId]
  /// and [peerId]. Returns null when either key is unavailable.
  Future<SecretKey?> _sharedSecretFor({
    required String currentUserId,
    required String peerId,
  }) async {
    final cacheKey = '$currentUserId|$peerId';
    final cached = _sharedSecretCache[cacheKey];
    if (cached != null) return cached;

    // Any failure here means "no shared secret available", which callers
    // already handle: encryptMessage returns null and the message is sent
    // unencrypted, exactly as when the peer has never published a key.
    //
    // This used to throw straight out of sendMessage. Platform key stores are
    // the flakiest dependency in the app — a device where secure storage is
    // unavailable could not send messages at all, with no indication why.
    // Refusing to deliver someone's message is worse than delivering it with
    // transport encryption only.
    try {
      final ourKeyPair = await _getLocalKeyPair(currentUserId);
      if (ourKeyPair == null) return null;

      final peerPublicKey = await getPublicKey(peerId);
      if (peerPublicKey == null) return null;

      final secret = await _keyExchangeAlgorithm.sharedSecretKey(
        keyPair: ourKeyPair,
        remotePublicKey: peerPublicKey,
      );
      _sharedSecretCache[cacheKey] = secret;
      return secret;
    } catch (e) {
      debugPrint('[E2EE] Key exchange unavailable ($e); sending unencrypted.');
      return null;
    }
  }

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

    // 5. Rotating our identity invalidates every secret derived from the old
    //    one, so drop the caches rather than serving stale keys.
    clearCaches();
    _keyPairCache[userId] = keyPair;
    _publicKeyCache[userId] = publicKey;
  }

  /// Retrieves the local private key for the given user.
  Future<SimpleKeyPair?> _getLocalKeyPair(String userId) async {
    final cached = _keyPairCache[userId];
    if (cached != null) return cached;

    final privateKeyBase64 =
        await _secureStorage.read(key: '${_privateKeyStorageKey}_$userId');
    if (privateKeyBase64 == null) return null;

    final privateKeyBytes = base64Decode(privateKeyBase64);

    // To construct a SimpleKeyPair, we need the public key too.
    final keyPair =
        await _keyExchangeAlgorithm.newKeyPairFromSeed(privateKeyBytes);
    _keyPairCache[userId] = keyPair;
    return keyPair;
  }

  /// Fetches a user's public key from Firestore.
  Future<SimplePublicKey?> getPublicKey(String userId) async {
    final cached = _publicKeyCache[userId];
    if (cached != null) return cached;

    final doc = await _firestore.collection('public_keys').doc(userId).get();
    // A missing key is a normal state (the peer has not signed in on any device
    // yet), so it is deliberately not cached -- they may publish one at any
    // moment and we want to pick it up.
    if (!doc.exists) return null;

    final data = doc.data();
    if (data == null || data['publicKey'] == null) return null;

    final publicKeyBytes = base64Decode(data['publicKey'] as String);
    final publicKey = SimplePublicKey(publicKeyBytes, type: KeyPairType.x25519);
    _publicKeyCache[userId] = publicKey;
    return publicKey;
  }

  /// Encrypts a plaintext message for a specific recipient.
  /// Returns a map containing the ciphertext and nonce (IV), both base64 encoded.
  Future<Map<String, String>?> encryptMessage({
    required String plaintext,
    required String currentUserId,
    required String recipientId,
  }) async {
    // 1-3. Derive (or reuse) the ECDH shared secret with the recipient.
    //      Null means either we or the recipient have no published keys yet;
    //      the caller then falls back to sending the message unencrypted.
    final sharedSecret = await _sharedSecretFor(
      currentUserId: currentUserId,
      peerId: recipientId,
    );
    if (sharedSecret == null) return null;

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
      // 1-3. Derive (or reuse) the ECDH shared secret with the sender.
      final sharedSecret = await _sharedSecretFor(
        currentUserId: currentUserId,
        peerId: senderId,
      );
      if (sharedSecret == null) return null;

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
    if (_keyPairCache.containsKey(userId)) return true;
    final key = await _secureStorage.read(key: '${_privateKeyStorageKey}_$userId');
    return key != null;
  }

  /// Deletes local keys (e.g. on logout)
  Future<void> deleteKeys(String userId) async {
    await _secureStorage.delete(key: '${_privateKeyStorageKey}_$userId');
    clearCaches();
  }
}
