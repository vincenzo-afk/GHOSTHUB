import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/account.dart';
import '../services/api_client.dart';
import '../services/storage_service.dart';

class AccountState {
  static const _unset = Object();

  final Account? account;
  final bool isLoading;
  final String? error;

  const AccountState({this.account, this.isLoading = false, this.error});

  AccountState copyWith({
    Object? account = _unset,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return AccountState(
      account: identical(account, _unset) ? this.account : account as Account?,
      isLoading: isLoading ?? this.isLoading,
      error: identical(error, _unset) ? this.error : error as String?,
    );
  }
}

class AccountNotifier extends StateNotifier<AccountState> {
  final ApiClient _apiClient;

  AccountNotifier(this._apiClient) : super(const AccountState());

  Future<void> createAccount() async {
    state = state.copyWith(isLoading: true, error: null);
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
      await StorageService.clearAccountData();
      _apiClient.setAuthToken(null);
      state = state.copyWith(
        account: null,
        isLoading: false,
        error: e.toString(),
      );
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
        state = state.copyWith(account: null, isLoading: false, error: null);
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
      state = state.copyWith(account: null, isLoading: false, error: e.toString());
    }
  }

  Future<void> refreshAccount() async {
    final account = state.account;
    if (account == null) return;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final refreshedAccount = await _apiClient.getAccount(account.id);
      state = state.copyWith(
        account: refreshedAccount,
        isLoading: false,
        error: null,
      );
    } catch (e) {
      if (e is ApiException && (e.statusCode == 401 || e.statusCode == 404)) {
        await loadStoredAccount();
      } else {
        state = state.copyWith(isLoading: false, error: e.toString());
      }
    }
  }

  Future<void> deleteAccount() async {
    if (state.account == null) return;
    state = state.copyWith(isLoading: true, error: null);
    try {
      await _apiClient.deleteAccount(state.account!.id);
      await StorageService.clearAccountData();
      state = const AccountState();
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void clearError() {
    state = state.copyWith(error: null);
  }
}

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

final accountProvider = StateNotifierProvider<AccountNotifier, AccountState>(
  (ref) {
    final apiClient = ref.watch(apiClientProvider);
    return AccountNotifier(apiClient);
  },
);
