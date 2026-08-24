import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config/app_config.dart';

/// Service for secure storage of sensitive data
class StorageService {
  static const _storage = FlutterSecureStorage();

  /// Stores the authentication token
  static Future<void> storeToken(String token) async {
    await _storage.write(key: AppConfig.tokenKey, value: token);
  }

  /// Retrieves the authentication token
  static Future<String?> getToken() async {
    return await _storage.read(key: AppConfig.tokenKey);
  }

  /// Stores the account ID
  static Future<void> storeAccountId(String accountId) async {
    await _storage.write(key: AppConfig.accountIdKey, value: accountId);
  }

  /// Retrieves the account ID
  static Future<String?> getAccountId() async {
    return await _storage.read(key: AppConfig.accountIdKey);
  }

  /// Stores the email address
  static Future<void> storeEmail(String email) async {
    await _storage.write(key: AppConfig.emailKey, value: email);
  }

  /// Retrieves the email address
  static Future<String?> getEmail() async {
    return await _storage.read(key: AppConfig.emailKey);
  }

  /// Stores the account password
  static Future<void> storePassword(String password) async {
    await _storage.write(key: AppConfig.passwordKey, value: password);
  }

  /// Retrieves the account password
  static Future<String?> getPassword() async {
    return await _storage.read(key: AppConfig.passwordKey);
  }

  /// Stores polling enabled setting
  static Future<void> storePollingEnabled(bool enabled) async {
    await _storage.write(
        key: AppConfig.pollingEnabledKey, value: enabled.toString());
  }

  /// Retrieves polling enabled setting
  static Future<bool> getPollingEnabled() async {
    final value = await _storage.read(key: AppConfig.pollingEnabledKey);
    return value == null ? true : value == 'true';
  }

  /// Stores polling interval setting
  static Future<void> storePollingInterval(int interval) async {
    await _storage.write(
        key: AppConfig.pollingIntervalKey, value: interval.toString());
  }

  /// Retrieves polling interval setting
  static Future<int> getPollingInterval() async {
    final value = int.tryParse(
      await _storage.read(key: AppConfig.pollingIntervalKey) ?? '',
    );
    if (value == null) return AppConfig.defaultPollingInterval;
    return value.clamp(5, 300).toInt();
  }

  /// Clears all stored data
  static Future<void> clearAll() async {
    await _storage.deleteAll();
  }

  /// Clears only account-related data
  static Future<void> clearAccountData() async {
    await Future.wait([
      _storage.delete(key: AppConfig.tokenKey),
      _storage.delete(key: AppConfig.accountIdKey),
      _storage.delete(key: AppConfig.emailKey),
      _storage.delete(key: AppConfig.passwordKey),
    ]);
  }
}
