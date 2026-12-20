import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class EncryptedPayload {
  final String ciphertextB64;
  final String nonceB64;
  final String macB64;
  final String senderPubKeyB64;
  final int version;

  const EncryptedPayload({
    required this.ciphertextB64,
    required this.nonceB64,
    required this.macB64,
    required this.senderPubKeyB64,
    this.version = 1,
  });

  Map<String, dynamic> toMessageColumns() => {
        'body': null, // Plaintext NEVER leaves device
        'is_encrypted': true,
        'encryption_version': version,
        'ciphertext_b64': ciphertextB64,
        'nonce_b64': nonceB64,
        'mac_b64': macB64,
        'sender_pub_key_b64': senderPubKeyB64,
      };
}

/// Manages X25519 device identity keys in Android Keystore via FlutterSecureStorage
/// and encrypts/decrypts Secret Chat messages with AES-256-GCM before touching Supabase.
class E2eeService {
  static const _privKeySlot = 'gnz_e2ee_x25519_priv_v1';
  static const _pubKeySlot = 'gnz_e2ee_x25519_pub_v1';
  static const _deviceIdSlot = 'gnz_e2ee_device_id';

  final _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  final _x25519 = X25519();
  final _aesGcm = AesGcm.with256bits();
  final _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  final SupabaseClient _supabase = Supabase.instance.client;

  /// Generates or loads this device's X25519 keypair from secure hardware storage
  /// and publishes only the public key to Supabase.
  Future<String> ensureIdentityKeyRegistered(String userId) async {
    String? deviceId = await _storage.read(key: _deviceIdSlot);
    if (deviceId == null) {
      final rand = Random.secure();
      deviceId = base64Url.encode(List<int>.generate(16, (_) => rand.nextInt(256)));
      await _storage.write(key: _deviceIdSlot, value: deviceId);
    }

    String? privB64 = await _storage.read(key: _privKeySlot);
    String? pubB64 = await _storage.read(key: _pubKeySlot);

    if (privB64 == null || pubB64 == null) {
      final keyPair = await _x25519.newKeyPair();
      final privBytes = await keyPair.extractPrivateKeyBytes();
      final pubKey = await keyPair.extractPublicKey();
      privB64 = base64Encode(privBytes);
      pubB64 = base64Encode(pubKey.bytes);
      await _storage.write(key: _privKeySlot, value: privB64);
      await _storage.write(key: _pubKeySlot, value: pubB64);
    }

    final fingerprint = _computeFingerprint(pubB64);

    await _supabase.from('device_identity_keys').upsert({
      'user_id': userId,
      'device_id': deviceId,
      'algorithm': 'X25519',
      'public_key_b64': pubB64,
      'key_fingerprint': fingerprint,
      'rotated_at': DateTime.now().toIso8601String(),
    }, onConflict: 'user_id,device_id');

    return pubB64;
  }

  /// Derives a unique 256-bit AES session key using X25519 ECDH + HKDF-SHA256.
  Future<SecretKey> _deriveSessionKey({
    required String peerPublicKeyB64,
    required String chatId,
  }) async {
    final privB64 = await _storage.read(key: _privKeySlot);
    if (privB64 == null) {
      throw StateError('Local X25519 private key missing from secure storage');
    }

    final localPriv = base64Decode(privB64);
    final localPub = base64Decode((await _storage.read(key: _pubKeySlot))!);
    final localKeyPair = SimpleKeyPairData(
      localPriv,
      publicKey: SimplePublicKey(localPub, type: KeyPairType.x25519),
      type: KeyPairType.x25519,
    );

    final peerPub = SimplePublicKey(base64Decode(peerPublicKeyB64), type: KeyPairType.x25519);
    final sharedSecret = await _x25519.sharedSecretKey(
      keyPair: localKeyPair,
      remotePublicKey: peerPub,
    );

    return _hkdf.deriveKey(
      secretKey: sharedSecret,
      nonce: utf8.encode('gnz-e2ee-v1'),
      info: utf8.encode('secret-chat:$chatId'),
    );
  }

  /// Encrypts plaintext locally using AES-256-GCM before sending to Supabase.
  Future<EncryptedPayload> encryptForChat({
    required String plaintext,
    required String chatId,
    required String peerPublicKeyB64,
  }) async {
    final sessionKey = await _deriveSessionKey(
      peerPublicKeyB64: peerPublicKeyB64,
      chatId: chatId,
    );
    final nonce = _aesGcm.newNonce();
    final secretBox = await _aesGcm.encrypt(
      utf8.encode(plaintext),
      secretKey: sessionKey,
      nonce: nonce,
      aad: utf8.encode(chatId),
    );
    final myPub = (await _storage.read(key: _pubKeySlot))!;

    return EncryptedPayload(
      ciphertextB64: base64Encode(secretBox.cipherText),
      nonceB64: base64Encode(secretBox.nonce),
      macB64: base64Encode(secretBox.mac.bytes),
      senderPubKeyB64: myPub,
    );
  }

  /// Decrypts an incoming AES-256-GCM Secret Chat payload using the peer's public key.
  Future<String> decryptFromChat({
    required String chatId,
    required String peerPublicKeyB64,
    required String ciphertextB64,
    required String nonceB64,
    required String macB64,
  }) async {
    final sessionKey = await _deriveSessionKey(
      peerPublicKeyB64: peerPublicKeyB64,
      chatId: chatId,
    );
    final secretBox = SecretBox(
      base64Decode(ciphertextB64),
      nonce: base64Decode(nonceB64),
      mac: Mac(base64Decode(macB64)),
    );
    final clearBytes = await _aesGcm.decrypt(
      secretBox,
      secretKey: sessionKey,
      aad: utf8.encode(chatId),
    );
    return utf8.decode(clearBytes);
  }

  /// Computes a human-verifiable 60-digit Safety Number from both public keys.
  Future<String> computeSafetyNumber(String peerPublicKeyB64) async {
    final myPub = await _storage.read(key: _pubKeySlot) ?? '';
    final ordered = [myPub, peerPublicKeyB64]..sort();
    final digest = crypto.sha256.convert(utf8.encode(ordered.join(':'))).bytes;
    final buf = StringBuffer();
    for (int i = 0; i < 12; i++) {
      final chunk = ((digest[i * 2] << 8) | digest[i * 2 + 1]) % 100000;
      buf.write(chunk.toString().padLeft(5, '0'));
      if (i < 11) buf.write(i % 4 == 3 ? '\n' : ' ');
    }
    return buf.toString();
  }

  Future<String?> fetchPeerPublicKey(String peerUserId) async {
    final row = await _supabase
        .from('device_identity_keys')
        .select('public_key_b64')
        .eq('user_id', peerUserId)
        .order('rotated_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row?['public_key_b64'] as String?;
  }

  String _computeFingerprint(String pubKeyB64) {
    final hash = crypto.sha256.convert(utf8.encode(pubKeyB64)).toString();
    return hash.substring(0, 16).toUpperCase();
  }
}
