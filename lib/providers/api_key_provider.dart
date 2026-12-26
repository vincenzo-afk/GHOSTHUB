import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../services/storage_service.dart';

/// Services that need an API key.
enum KeyedService {
  gmail(
    storageKey: AppConfig.gmailKeyKey,
    label: 'Gmailnator',
    title: 'Gmail API key',
    help: 'Subscribe to Gmailnator on RapidAPI, which has a free plan, and '
        'paste your X-RapidAPI-Key here.',
    website: 'https://rapidapi.com/johndevz/api/gmailnator',
  ),
  smsPool(
    storageKey: AppConfig.smsPoolKeyKey,
    label: 'SMSPool',
    title: 'SMSPool API key',
    help: 'Create an SMSPool account, add money to its balance, and paste the '
        'API key from your settings there.',
    website: 'https://www.smspool.net/my/settings',
  ),
  smsCode(
    storageKey: AppConfig.smsCodeKeyKey,
    label: 'SMSCode',
    title: 'SMSCode API key',
    help: 'Create an SMSCode account, add money to its balance, and paste the '
        'API token from your account page there.',
    website: 'https://smscode.gg/account',
  );

  final String storageKey;

  /// Name of the service.
  final String label;
  final String title;
  final String help;
  final String website;

  /// Whether everyone uses the key, and so the account, of the project.
  bool get isShared => AppConfig.builtInKey(storageKey) != null;

  const KeyedService({
    required this.storageKey,
    required this.label,
    required this.title,
    required this.help,
    required this.website,
  });
}

/// The API key for a service, or null when there is none.
class ApiKeyNotifier extends StateNotifier<String?> {
  final KeyedService service;
  bool _changed = false;

  ApiKeyNotifier(this.service)
      : super(AppConfig.builtInKey(service.storageKey)) {
    _load();
  }

  Future<void> _load() async {
    try {
      final key = await StorageService.getApiKey(service.storageKey);
      if (mounted && !_changed) state = key;
    } catch (_) {
      // Without storage there is no key.
    }
  }

  /// Stores [key]; an empty one removes it. Throws when storage fails.
  Future<void> set(String key) async {
    final trimmed = key.trim();
    final value = trimmed.isEmpty ? null : trimmed;
    _changed = true;
    await StorageService.storeApiKey(service.storageKey, value);
    if (mounted) state = value;
  }
}

final apiKeyProvider =
    StateNotifierProvider.family<ApiKeyNotifier, String?, KeyedService>(
  (ref, service) => ApiKeyNotifier(service),
);
