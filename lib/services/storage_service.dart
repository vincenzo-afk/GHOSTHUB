import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.dart';
import '../models/account.dart';
import '../models/free_number.dart';
import '../models/mail_session.dart';
import '../models/message.dart';

/// Service for secure storage of inboxes and preferences
class StorageService {
  static const _storage = FlutterSecureStorage();

  /// Stores all inboxes, credentials included
  static Future<void> storeInboxes(
    List<MailSession> inboxes,
    String? activeId,
  ) async {
    await _storage.write(
      key: AppConfig.inboxesKey,
      value: json.encode([for (final inbox in inboxes) inbox.toJson()]),
    );
    await _storage.write(key: AppConfig.activeInboxKey, value: activeId);
  }

  static Future<String?> getActiveInboxId() =>
      _storage.read(key: AppConfig.activeInboxKey);

  /// Retrieves saved inboxes, including one saved by version 1.0.0
  static Future<List<MailSession>> getInboxes() async {
    final value = await _storage.read(key: AppConfig.inboxesKey);
    if (value == null) return _migrateLegacyAccount();
    final decoded = json.decode(value) as List;
    return [
      for (final item in decoded)
        MailSession.fromJson(item as Map<String, dynamic>),
    ];
  }

  static Future<List<MailSession>> _migrateLegacyAccount() async {
    final [id, email, password, token] = await Future.wait([
      _storage.read(key: AppConfig.accountIdKey),
      _storage.read(key: AppConfig.emailKey),
      _storage.read(key: AppConfig.passwordKey),
      _storage.read(key: AppConfig.tokenKey),
    ]);
    if (id == null || email == null || password == null) return const [];

    final inboxes = [
      MailSession(
        provider: MailProvider.primary,
        account: Account.fromJson({'id': id, 'address': email}),
        password: password,
        token: token,
      ),
    ];
    await storeInboxes(inboxes, id);
    for (final key in const [
      AppConfig.accountIdKey,
      AppConfig.emailKey,
      AppConfig.passwordKey,
      AppConfig.tokenKey,
    ]) {
      await _storage.delete(key: key);
    }
    return inboxes;
  }

  static Future<void> storeBlockedSenders(Set<String> addresses) =>
      _storage.write(
        key: AppConfig.blockedSendersKey,
        value: json.encode(addresses.toList()),
      );

  static Future<Set<String>> getBlockedSenders() async {
    final value = await _storage.read(key: AppConfig.blockedSendersKey);
    return value == null
        ? const {}
        : {for (final address in json.decode(value) as List) '$address'};
  }

  /// The key built into the app, or else the one the user entered
  static Future<String?> getApiKey(String storageKey) async =>
      AppConfig.builtInKey(storageKey) ?? await _storage.read(key: storageKey);

  /// Stores an API key of the user; null removes it
  static Future<void> storeApiKey(String storageKey, String? value) =>
      _storage.write(key: storageKey, value: value);

  static Future<void> storeFreeNumbers(List<FreeNumber> numbers) =>
      _storage.write(
        key: AppConfig.freeNumbersKey,
        value: json.encode([for (final number in numbers) number.toJson()]),
      );

  static Future<List<FreeNumber>> getFreeNumbers() async {
    final value = await _storage.read(key: AppConfig.freeNumbersKey);
    return [
      if (value != null)
        for (final item in json.decode(value) as List)
          FreeNumber.fromJson(item as Map<String, dynamic>),
    ];
  }

  /// Removes what versions before 2.1.0 stored for paid numbers
  static Future<void> deletePaidNumberData() async {
    for (final key in AppConfig.paidNumberKeys) {
      await _storage.delete(key: key);
    }
  }

  /// Read and deleted messages of services that cannot remember them
  static Future<(List<String> seen, List<String> deleted)>
      getGmailMarks() async {
    final value = await _storage.read(key: AppConfig.gmailMarksKey);
    if (value == null) return (const <String>[], const <String>[]);
    final data = json.decode(value) as Map<String, dynamic>;
    return (
      List<String>.from(data['seen'] as List),
      List<String>.from(data['deleted'] as List),
    );
  }

  static Future<void> storeGmailMarks(
    Set<String> seen,
    Set<String> deleted,
  ) =>
      _storage.write(
        key: AppConfig.gmailMarksKey,
        value: json.encode({
          'seen': seen.toList(),
          'deleted': deleted.toList(),
        }),
      );

  static Future<void> storeSavedMessages(List<Message> messages) =>
      _storage.write(
        key: AppConfig.savedMessagesKey,
        value: json.encode([for (final message in messages) message.toJson()]),
      );

  static Future<List<Message>> getSavedMessages() async {
    final value = await _storage.read(key: AppConfig.savedMessagesKey);
    return [
      if (value != null)
        for (final item in json.decode(value) as List)
          Message.fromJson(item as Map<String, dynamic>),
    ];
  }

  static Future<void> storePollingEnabled(bool enabled) =>
      _storage.write(key: AppConfig.pollingEnabledKey, value: '$enabled');

  static Future<bool> getPollingEnabled() async =>
      await _storage.read(key: AppConfig.pollingEnabledKey) != 'false';

  static Future<void> storePollingInterval(int interval) =>
      _storage.write(key: AppConfig.pollingIntervalKey, value: '$interval');

  static Future<int> getPollingInterval() async {
    final value = int.tryParse(
      await _storage.read(key: AppConfig.pollingIntervalKey) ?? '',
    );
    return (value ?? AppConfig.defaultPollingInterval).clamp(
      AppConfig.minPollingInterval,
      AppConfig.maxPollingInterval,
    );
  }

  static Future<void> storeThemeMode(ThemeMode mode) =>
      _storage.write(key: AppConfig.themeModeKey, value: mode.name);

  static Future<ThemeMode> getThemeMode() async {
    final value = await _storage.read(key: AppConfig.themeModeKey);
    return ThemeMode.values.asNameMap()[value] ?? ThemeMode.system;
  }

  static Future<void> storeTextScale(double scale) =>
      _storage.write(key: AppConfig.textScaleKey, value: '$scale');

  static Future<double> getTextScale() async {
    final value = double.tryParse(
      await _storage.read(key: AppConfig.textScaleKey) ?? '',
    );
    return (value ?? 1).clamp(AppConfig.minTextScale, AppConfig.maxTextScale);
  }

  static Future<void> storeAutoDeleteDays(int days) =>
      _storage.write(key: AppConfig.autoDeleteKey, value: '$days');

  static Future<int> getAutoDeleteDays() async {
    final value = int.tryParse(
      await _storage.read(key: AppConfig.autoDeleteKey) ?? '',
    );
    // Anything unexpected must not delete an inbox.
    return AppConfig.autoDeleteChoices.contains(value) ? value! : 0;
  }

  static Future<String?> getPin() => _storage.read(key: AppConfig.pinKey);

  /// Stores the PIN of the app lock; null removes it
  static Future<void> storePin(String? pin) =>
      _storage.write(key: AppConfig.pinKey, value: pin);

  static Future<void> storeAutoCopyCodes(bool enabled) =>
      _storage.write(key: AppConfig.autoCopyCodesKey, value: '$enabled');

  static Future<bool> getAutoCopyCodes() async =>
      await _storage.read(key: AppConfig.autoCopyCodesKey) == 'true';

  static Future<void> storeAutoCopy(bool enabled) =>
      _storage.write(key: AppConfig.autoCopyKey, value: '$enabled');

  static Future<bool> getAutoCopy() async =>
      await _storage.read(key: AppConfig.autoCopyKey) == 'true';

  static Future<void> storeHideScreen(bool enabled) =>
      _storage.write(key: AppConfig.hideScreenKey, value: '$enabled');

  static Future<bool> getHideScreen() async =>
      await _storage.read(key: AppConfig.hideScreenKey) == 'true';

  static Future<void> storeStartTab(int tab) =>
      _storage.write(key: AppConfig.startTabKey, value: '$tab');

  static Future<int> getStartTab() async {
    final value = int.tryParse(
      await _storage.read(key: AppConfig.startTabKey) ?? '',
    );
    return (value ?? 0).clamp(0, AppConfig.tabs.length - 1);
  }

  static Future<void> storeLoadImages(bool enabled) =>
      _storage.write(key: AppConfig.loadImagesKey, value: '$enabled');

  static Future<bool> getLoadImages() async =>
      await _storage.read(key: AppConfig.loadImagesKey) == 'true';
}
