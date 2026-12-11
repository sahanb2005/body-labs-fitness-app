import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStore {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  // Fallback memory cache if WebCrypto/localStorage is restricted in an embedded webview
  static final Map<String, String> _memoryFallback = {};

  static const _kAccessToken = 'bl_access_token';
  static const _kRefreshToken = 'bl_refresh_token';
  static const _kApiBaseUrl = 'bl_api_base_url';

  Future<String?> _safeRead(String key) async {
    try {
      final value = await _storage.read(key: key).timeout(const Duration(seconds: 3));
      return value ?? _memoryFallback[key];
    } catch (_) {
      if (kIsWeb) {
        try {
          await _storage.delete(key: key);
        } catch (_) {}
      }
      return _memoryFallback[key];
    }
  }

  Future<void> _safeWrite(String key, String value) async {
    _memoryFallback[key] = value;
    try {
      await _storage.write(key: key, value: value).timeout(const Duration(seconds: 3));
    } catch (_) {
      // Keep in memory fallback on restricted webviews
    }
  }

  Future<void> _safeDelete(String key) async {
    _memoryFallback.remove(key);
    try {
      await _storage.delete(key: key).timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await Future.wait([
      _safeWrite(_kAccessToken, accessToken),
      _safeWrite(_kRefreshToken, refreshToken),
    ]);
  }

  Future<String?> getAccessToken() => _safeRead(_kAccessToken);
  Future<String?> getRefreshToken() => _safeRead(_kRefreshToken);

  Future<void> clearTokens() async {
    await Future.wait([
      _safeDelete(_kAccessToken),
      _safeDelete(_kRefreshToken),
    ]);
  }

  Future<void> saveBaseUrl(String url) => _safeWrite(_kApiBaseUrl, url);
  Future<String?> getBaseUrl() => _safeRead(_kApiBaseUrl);
}
