/// Application configuration constants
class AppConfig {
  static const String baseUrl = 'https://api.mail.tm';
  static const int defaultPollingInterval = 15; // seconds
  static const int maxRetryAttempts = 3;
  static const Duration timeoutDuration = Duration(seconds: 30);

  // Exponential backoff settings
  static const Duration initialBackoff = Duration(seconds: 2);
  static const double backoffMultiplier = 2.0;
  static const Duration maxBackoff = Duration(minutes: 5);

  // Storage keys
  static const String tokenKey = 'auth_token';
  static const String accountIdKey = 'account_id';
  static const String emailKey = 'email_address';
  static const String passwordKey = 'account_password';
  static const String pollingEnabledKey = 'polling_enabled';
  static const String pollingIntervalKey = 'polling_interval';

  // Mock mode (for testing when API is unavailable)
  static const bool enableMockMode = false;
}
