/// Application configuration constants
class AppConfig {
  static const String baseUrl = 'https://api.mail.tm';
  static const String fallbackBaseUrl = 'https://api.guerrillamail.com/ajax.php';

  static const String gmailHost = 'gmailnator.p.rapidapi.com';
  static const String freeNumberHost = 'onlinesim.io';
  static const int maxFreeNumbers = 3;

  /// Messages kept for each number.
  static const int maxFreeSms = 100;

  /// Countries tried to find a free number that still receives messages.
  static const int freeNumberAttempts = 5;
  static const Duration freeNumberFreshness = Duration(days: 2);

  /// The service answers from a cache for 5 seconds.
  static const Duration freeNumberPollingInterval = Duration(seconds: 8);
  static const Duration freeNumberPollingTime = Duration(minutes: 30);

  /// GitHub repository whose releases feed the in-app updater.
  static const String updateRepository = 'vincenzo-afk/GHOSTHUB';
  static const String updateAssetName = 'GhostHub.apk';

  static const int defaultPollingInterval = 15; // seconds
  static const int minPollingInterval = 5;
  static const int maxPollingInterval = 300;
  static const int minOtherInboxesInterval = 60;
  static const int maxInboxes = 10;
  static const int maxSavedMessages = 50;

  /// Choices for deleting old inboxes, in days; 0 keeps them.
  static const List<int> autoDeleteChoices = [0, 1, 7, 30];

  /// How long the address screen offers the newest verification code.
  static const Duration recentCodeAge = Duration(hours: 1);

  /// Names of the tabs, one of which the app can open with.
  static const List<String> tabs = ['Address', 'Inbox', 'Phone', 'Settings'];

  static const int minPinLength = 4;
  static const int maxPinLength = 8;

  /// Wrong PINs before the next try has to wait for [pinPause].
  static const int pinAttempts = 5;
  static const Duration pinPause = Duration(seconds: 30);

  /// How long the app may be hidden before it asks for the PIN again.
  static const Duration lockDelay = Duration(minutes: 1);

  static const int maxRetryAttempts = 2;
  static const Duration timeoutDuration = Duration(seconds: 15);

  /// How long the primary service may take to create an inbox before the
  /// fallback service is used instead.
  static const Duration primaryCreateTimeout = Duration(seconds: 12);

  // Exponential backoff settings
  static const Duration initialBackoff = Duration(seconds: 1);
  static const double backoffMultiplier = 2.0;

  // Storage keys
  static const String inboxesKey = 'inboxes';
  static const String activeInboxKey = 'active_inbox';
  static const String pollingEnabledKey = 'polling_enabled';
  static const String pollingIntervalKey = 'polling_interval';
  static const String themeModeKey = 'theme_mode';
  static const String loadImagesKey = 'load_remote_images';
  static const String pinKey = 'app_pin';
  static const String autoCopyCodesKey = 'auto_copy_codes';
  static const String autoCopyKey = 'auto_copy_address';
  static const String autoDeleteKey = 'auto_delete_days';
  static const String textScaleKey = 'message_text_scale';
  static const String savedMessagesKey = 'saved_messages';
  static const String blockedSendersKey = 'blocked_senders';
  static const String gmailKeyKey = 'gmail_api_key';
  static const String gmailMarksKey = 'gmail_marks';
  static const String freeNumbersKey = 'free_numbers';
  static const String startTabKey = 'start_tab';
  static const String hideScreenKey = 'hide_screen';

  /// Written by versions before 2.1.0, which offered paid numbers.
  static const List<String> paidNumberKeys = [
    'phone_titles',
    'smspool_api_key',
    'smscode_api_key',
  ];

  /// API keys of the project, by storage key. Release builds receive them from
  /// repository secrets; other builds have none and ask the user instead.
  static Map<String, String> builtInKeys = const {
    gmailKeyKey: String.fromEnvironment('GMAILNATOR_KEY'),
  };

  static String? builtInKey(String storageKey) {
    final key = builtInKeys[storageKey] ?? '';
    return key.isEmpty ? null : key;
  }

  static const double minTextScale = 0.8;
  static const double maxTextScale = 1.8;

  // Single-account keys written by version 1.0.0, read once for migration.
  static const String tokenKey = 'auth_token';
  static const String accountIdKey = 'account_id';
  static const String emailKey = 'email_address';
  static const String passwordKey = 'account_password';
}
