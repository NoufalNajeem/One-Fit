import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Small secrets (the USDA API key) kept out of the normal app database.
///
/// On Android they are encrypted with a key held in the Android Keystore
/// (AES-GCM, key wrapped with RSA-OAEP); on iPhone they go in the Keychain.
/// Other apps cannot read them, they are not part of "Export data", and the
/// backup rules keep them out of Google Drive backups.
///
/// Where the secure store is missing (widget tests, desktop) values live in
/// memory only for that run, so nothing secret is ever written in plain text.
class SecretStore {
  SecretStore._();

  static final SecretStore instance = SecretStore._();

  static const FlutterSecureStorage _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  final Map<String, String> _memory = {};

  Future<String?> read(String key) async {
    try {
      return await _secure.read(key: key);
    } catch (_) {
      return _memory[key];
    }
  }

  Future<void> write(String key, String value) async {
    try {
      await _secure.write(key: key, value: value);
    } catch (_) {
      _memory[key] = value;
    }
  }

  Future<void> delete(String key) async {
    _memory.remove(key);
    try {
      await _secure.delete(key: key);
    } catch (_) {}
  }
}
