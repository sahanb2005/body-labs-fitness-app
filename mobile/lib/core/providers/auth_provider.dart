import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import '../network/api_client.dart';
import '../network/secure_storage.dart';

enum AuthStatus { loading, unauthenticated, authenticated }

class AuthState {
  final AuthStatus status;
  final AppUser? user;
  final List<BranchModel> ownedBranches;
  final ClientProfileModel? clientProfile;
  final String? selectedBranchId; // null = All branches for Owner
  final String? error;

  const AuthState({
    this.status = AuthStatus.loading,
    this.user,
    this.ownedBranches = const [],
    this.clientProfile,
    this.selectedBranchId,
    this.error,
  });

  AuthState copyWith({
    AuthStatus? status,
    AppUser? user,
    List<BranchModel>? ownedBranches,
    ClientProfileModel? clientProfile,
    String? selectedBranchId,
    bool clearSelectedBranch = false,
    String? error,
    bool clearError = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      ownedBranches: ownedBranches ?? this.ownedBranches,
      clientProfile: clientProfile ?? this.clientProfile,
      selectedBranchId:
          clearSelectedBranch ? null : (selectedBranchId ?? this.selectedBranchId),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  final ApiClient api;
  final SecureStore storage;

  AuthNotifier({required this.api, required this.storage}) : super(const AuthState()) {
    api.onSessionExpired = () {
      state = const AuthState(status: AuthStatus.unauthenticated);
    };
    bootstrap();
  }

  Future<void> bootstrap() async {
    state = state.copyWith(status: AuthStatus.loading, clearError: true);
    try {
      final savedUrl = await storage.getBaseUrl();
      if (savedUrl != null && savedUrl.isNotEmpty) {
        await api.updateBaseUrl(savedUrl);
      }

      final access = await storage.getAccessToken();
      if (access == null || access.isEmpty) {
        state = const AuthState(status: AuthStatus.unauthenticated);
        return;
      }

      api.setCachedAccessToken(access);
      await refreshMe().timeout(const Duration(seconds: 6));
    } catch (_) {
      await storage.clearTokens();
      api.setCachedAccessToken(null);
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> refreshMe() async {
    final res = await api.dio.get('/api/auth/me');
    final data = res.data as Map<String, dynamic>;
    final user = AppUser.fromJson(data['user'] as Map<String, dynamic>);
    final branches = ((data['ownedBranches'] as List?) ?? [])
        .map((e) => BranchModel.fromJson(e as Map<String, dynamic>))
        .toList();
    final clientProfile = data['clientProfile'] != null
        ? ClientProfileModel.fromJson(data['clientProfile'] as Map<String, dynamic>)
        : null;

    state = AuthState(
      status: AuthStatus.authenticated,
      user: user,
      ownedBranches: branches,
      clientProfile: clientProfile,
      selectedBranchId: state.selectedBranchId,
    );
  }

  Future<void> login(String identifier, String password) async {
    state = state.copyWith(clearError: true);
    try {
      final res = await api.dio.post(
        '/api/auth/login',
        data: {'identifier': identifier.trim(), 'password': password},
      );
      final data = res.data as Map<String, dynamic>;
      final accessToken = data['accessToken'] as String;
      final refreshToken = data['refreshToken'] as String;

      await storage.saveTokens(accessToken: accessToken, refreshToken: refreshToken);
      api.setCachedAccessToken(accessToken);

      final user = AppUser.fromJson(data['user'] as Map<String, dynamic>);
      final branches = ((data['ownedBranches'] as List?) ?? [])
          .map((e) => BranchModel.fromJson(e as Map<String, dynamic>))
          .toList();
      final clientProfile = data['clientProfile'] != null
          ? ClientProfileModel.fromJson(data['clientProfile'] as Map<String, dynamic>)
          : null;

      state = AuthState(
        status: AuthStatus.authenticated,
        user: user,
        ownedBranches: branches,
        clientProfile: clientProfile,
      );
    } catch (e) {
      throw ApiException(ApiClient.extractError(e));
    }
  }

  Future<void> registerOwner({
    required String fullName,
    required String username,
    required String password,
    String? email,
    String? phone,
    required String branchName,
    required String branchCode,
    required String branchAddress,
    required String branchPhone,
    required int defaultMonthlyFeeLkr,
  }) async {
    try {
      final res = await api.dio.post(
        '/api/auth/register-owner',
        data: {
          'fullName': fullName.trim(),
          'username': username.trim(),
          'password': password,
          if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
          'initialBranch': {
            'name': branchName.trim(),
            'code': branchCode.trim().toUpperCase(),
            'address': branchAddress.trim(),
            'phone': branchPhone.trim(),
            'defaultMonthlyFeeLkr': defaultMonthlyFeeLkr,
          },
        },
      );
      final data = res.data as Map<String, dynamic>;
      await storage.saveTokens(
        accessToken: data['accessToken'] as String,
        refreshToken: data['refreshToken'] as String,
      );
      api.setCachedAccessToken(data['accessToken'] as String);
      await refreshMe();
    } catch (e) {
      throw ApiException(ApiClient.extractError(e));
    }
  }

  Future<void> changePassword(String currentPassword, String newPassword) async {
    try {
      final res = await api.dio.post(
        '/api/auth/change-password',
        data: {
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        },
      );
      final data = res.data as Map<String, dynamic>;
      await storage.saveTokens(
        accessToken: data['accessToken'] as String,
        refreshToken: data['refreshToken'] as String,
      );
      api.setCachedAccessToken(data['accessToken'] as String);
      await refreshMe();
    } catch (e) {
      throw ApiException(ApiClient.extractError(e));
    }
  }

  void selectBranch(String? branchId) {
    state = state.copyWith(
      selectedBranchId: branchId,
      clearSelectedBranch: branchId == null,
    );
  }

  Future<void> logout() async {
    try {
      final refreshToken = await storage.getRefreshToken();
      if (refreshToken != null) {
        await api.dio.post('/api/auth/logout', data: {'refreshToken': refreshToken});
      }
    } catch (_) {}
    await storage.clearTokens();
    api.setCachedAccessToken(null);
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<void> deleteAccount(String password) async {
    try {
      await api.dio.delete('/api/auth/account', data: {'password': password});
      await storage.clearTokens();
      api.setCachedAccessToken(null);
      state = const AuthState(status: AuthStatus.unauthenticated);
    } catch (e) {
      throw ApiException(ApiClient.extractError(e));
    }
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final api = ref.watch(apiClientProvider);
  final storage = ref.watch(secureStoreProvider);
  return AuthNotifier(api: api, storage: storage);
});
