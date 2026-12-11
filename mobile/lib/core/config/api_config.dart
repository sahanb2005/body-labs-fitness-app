import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

class ApiConfig {
  static const String _envOverride = String.fromEnvironment('API_BASE_URL');

  static String get defaultBaseUrl {
    if (_envOverride.isNotEmpty) return _envOverride;
    if (kIsWeb) return 'http://localhost:4000';
    try {
      if (Platform.isAndroid) {
        // Android emulator maps host localhost to 10.0.2.2
        return 'http://10.0.2.2:4000';
      }
    } catch (_) {}
    return 'http://localhost:4000';
  }
}
