import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/api_config.dart';
import 'secure_storage.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiClient {
  final SecureStore storage;
  void Function()? onSessionExpired;
  late final Dio dio;
  String _baseUrl;
  String? _accessTokenCache;
  bool _isRefreshing = false;

  ApiClient({
    required this.storage,
    required String initialBaseUrl,
    this.onSessionExpired,
  }) : _baseUrl = initialBaseUrl {
    dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 65),
        receiveTimeout: const Duration(seconds: 65),
        headers: {'Accept': 'application/json'},
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          options.baseUrl = _baseUrl;
          final token = _accessTokenCache ?? await storage.getAccessToken();
          if (token != null && token.isNotEmpty) {
            _accessTokenCache = token;
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (err, handler) async {
          final isAuthEndpoint = err.requestOptions.path.contains('/api/auth/login') ||
              err.requestOptions.path.contains('/api/auth/refresh') ||
              err.requestOptions.path.contains('/api/auth/register-owner');

          if (err.response?.statusCode == 401 && !isAuthEndpoint && !_isRefreshing) {
            _isRefreshing = true;
            try {
              final refreshToken = await storage.getRefreshToken();
              if (refreshToken != null && refreshToken.isNotEmpty) {
                final refreshDio = Dio(BaseOptions(baseUrl: _baseUrl));
                final res = await refreshDio.post(
                  '/api/auth/refresh',
                  data: {'refreshToken': refreshToken},
                );
                final newAccess = res.data['accessToken'] as String;
                final newRefresh = res.data['refreshToken'] as String;
                await storage.saveTokens(accessToken: newAccess, refreshToken: newRefresh);
                _accessTokenCache = newAccess;

                final retryOpts = err.requestOptions;
                retryOpts.headers['Authorization'] = 'Bearer $newAccess';
                final retryResponse = await dio.fetch(retryOpts);
                _isRefreshing = false;
                return handler.resolve(retryResponse);
              }
            } catch (_) {
              await storage.clearTokens();
              _accessTokenCache = null;
              onSessionExpired?.call();
            } finally {
              _isRefreshing = false;
            }
          }
          handler.next(err);
        },
      ),
    );
  }

  String get baseUrl => _baseUrl;
  String? get cachedAccessToken => _accessTokenCache;

  void setCachedAccessToken(String? token) {
    _accessTokenCache = token;
  }

  Future<void> updateBaseUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    _baseUrl = cleaned;
    dio.options.baseUrl = cleaned;
    await storage.saveBaseUrl(cleaned);
  }

  String resolveMediaUrl(String? relativeOrFull) {
    if (relativeOrFull == null || relativeOrFull.isEmpty) return '';
    if (relativeOrFull.startsWith('http://') || relativeOrFull.startsWith('https://')) {
      return relativeOrFull;
    }
    return '$_baseUrl$relativeOrFull';
  }

  static String extractError(Object err) {
    if (err is ApiException) return err.message;
    if (err is DioException) {
      final data = err.response?.data;
      if (data is Map && data['error'] is String) {
        return data['error'] as String;
      }
      if (err.type == DioExceptionType.connectionTimeout ||
          err.type == DioExceptionType.receiveTimeout ||
          err.type == DioExceptionType.connectionError) {
        return 'Cannot reach Body Labs server (if free demo server is waking up, tap retry in a few seconds).';
      }
      return err.message ?? 'Network request failed';
    }
    return err.toString();
  }
}

final secureStoreProvider = Provider<SecureStore>((ref) => SecureStore());

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(secureStoreProvider);
  return ApiClient(
    storage: storage,
    initialBaseUrl: ApiConfig.defaultBaseUrl,
  );
});
