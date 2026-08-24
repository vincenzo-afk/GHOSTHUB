import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/account.dart';
import '../services/api_client.dart';
import '../services/storage_service.dart';

class AccountState {
  final Account? account;
  final bool isLoading;
  final String? error;

  const AccountState({this.account, this.isLoading = false, this.error});

  AccountState copyWith({Account? account, bool? isLoading, String? error}) {
    return AccountState(
      account: account ?? this.account,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class AccountNotifier extends StateNotifier<AccountState> {
  final ApiClient _apiClient;

  AccountNotifier(this._apiClient) : super(const AccountState());

  Future<void> createAccount() async {
    state = state.copyWith(isLoading: true);
    try {
      final email = await _apiClient.generateRandomEmail();
      final password = _apiClient.generateRandomPassword();
      final account = await _apiClient.createAccount(email, password);
      await _apiClient.authenticate(email, password);
      await Future.wait([
        StorageService.storeAccountId(account.id),
        StorageService.storeEmail(email),
        StorageService.storePassword(password),
        StorageService.storeToken(_apiClient.authToken!),
      ]);
      state = state.copyWith(account: account, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> loadStoredAccount() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final accountId = await StorageService.getAccountId();
      final email = await StorageService.getEmail();
      final password = await StorageService.getPassword();
      final storedToken = await StorageService.getToken();

      if (accountId == null || email == null || password == null) {
        _apiClient.setAuthToken(null);
        state = state.copyWith(isLoading: false);
        return;
      }

      Account account;
      try {
        if (storedToken != null) {
          _apiClient.setAuthToken(storedToken);
        }
        account = await _apiClient.getAccount(accountId);
      } catch (_) {
        // The saved JWT may have expired. Re-authenticate with the credentials
        // kept in secure storage before giving up on the mailbox.
        final refreshedToken = await _apiClient.authenticate(email, password);
        await StorageService.storeToken(refreshedToken);
        account = await _apiClient.getAccount(accountId);
      }

      state = state.copyWith(account: account, isLoading: false, error: null);
    } catch (e) {
      await StorageService.clearAccountData();
      _apiClient.setAuthToken(null);
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> refreshAccount() async {
    if (state.account == null) return;
    state = state.copyWith(isLoading: true);
    try {
      final account = await _apiClient.getAccount(state.account!.id);
      state = state.copyWith(account: account, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> deleteAccount() async {
    if (state.account == null) return;
    state = state.copyWith(isLoading: true);
    try {
      await _apiClient.deleteAccount(state.account!.id);
      await StorageService.clearAccountData();
      state = const AccountState();
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void clearError() {
    state = state.copyWith();
  }
}

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

final accountProvider = StateNotifierProvider<AccountNotifier, AccountState>(
  (ref) {
    final apiClient = ref.watch(apiClientProvider);
    return AccountNotifier(apiClient);
  },
);
