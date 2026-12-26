import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../services/storage_service.dart';

/// State class for app settings
class SettingsState {
  final bool pollingEnabled;
  final int pollingInterval;
  final ThemeMode themeMode;

  /// Whether remote images in messages load without asking. Off by default,
  /// because senders use them to track when a message is opened.
  final bool loadImages;

  /// Whether a new address is copied as soon as it exists.
  final bool autoCopy;

  /// Whether a verification code is copied when it arrives.
  final bool autoCopyCodes;

  /// Size of message text relative to the system text size.
  final double textScale;

  /// Age in days at which inboxes without a label are deleted; 0 keeps them.
  final int autoDeleteDays;

  /// Index of the tab that the app opens with.
  final int startTab;

  /// Whether recent apps and screenshots show nothing of the app.
  final bool hideScreen;

  const SettingsState({
    this.pollingEnabled = true,
    this.pollingInterval = AppConfig.defaultPollingInterval,
    this.themeMode = ThemeMode.system,
    this.loadImages = false,
    this.autoCopy = false,
    this.autoCopyCodes = false,
    this.textScale = 1,
    this.autoDeleteDays = 0,
    this.startTab = 0,
    this.hideScreen = false,
  });

  SettingsState copyWith({
    bool? pollingEnabled,
    int? pollingInterval,
    ThemeMode? themeMode,
    bool? loadImages,
    bool? autoCopy,
    bool? autoCopyCodes,
    double? textScale,
    int? autoDeleteDays,
    int? startTab,
    bool? hideScreen,
  }) {
    return SettingsState(
      pollingEnabled: pollingEnabled ?? this.pollingEnabled,
      pollingInterval: pollingInterval ?? this.pollingInterval,
      themeMode: themeMode ?? this.themeMode,
      loadImages: loadImages ?? this.loadImages,
      autoCopy: autoCopy ?? this.autoCopy,
      autoCopyCodes: autoCopyCodes ?? this.autoCopyCodes,
      textScale: textScale ?? this.textScale,
      autoDeleteDays: autoDeleteDays ?? this.autoDeleteDays,
      startTab: startTab ?? this.startTab,
      hideScreen: hideScreen ?? this.hideScreen,
    );
  }
}

/// Provider for managing app settings
class SettingsNotifier extends StateNotifier<SettingsState> {
  bool _changed = false;

  SettingsNotifier() : super(const SettingsState()) {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final hideScreen = await StorageService.getHideScreen();
      final (
        enabled,
        interval,
        theme,
        images,
        autoCopy,
        autoCopyCodes,
        textScale,
        autoDeleteDays,
        startTab,
      ) = await (
        StorageService.getPollingEnabled(),
        StorageService.getPollingInterval(),
        StorageService.getThemeMode(),
        StorageService.getLoadImages(),
        StorageService.getAutoCopy(),
        StorageService.getAutoCopyCodes(),
        StorageService.getTextScale(),
        StorageService.getAutoDeleteDays(),
        StorageService.getStartTab(),
      ).wait;
      // A change made while loading is newer than what was stored.
      if (!mounted || _changed) return;
      state = SettingsState(
        pollingEnabled: enabled,
        pollingInterval: interval,
        themeMode: theme,
        loadImages: images,
        autoCopy: autoCopy,
        autoCopyCodes: autoCopyCodes,
        textScale: textScale,
        autoDeleteDays: autoDeleteDays,
        startTab: startTab,
        hideScreen: hideScreen,
      );
    } catch (_) {
      // Defaults stay in use when storage is unavailable.
    }
  }

  Future<void> setPollingEnabled(bool enabled) => _apply(
        state.copyWith(pollingEnabled: enabled),
        () => StorageService.storePollingEnabled(enabled),
      );

  Future<void> setPollingInterval(int interval) {
    RangeError.checkValueInInterval(
      interval,
      AppConfig.minPollingInterval,
      AppConfig.maxPollingInterval,
      'interval',
    );
    return _apply(
      state.copyWith(pollingInterval: interval),
      () => StorageService.storePollingInterval(interval),
    );
  }

  Future<void> setThemeMode(ThemeMode mode) => _apply(
        state.copyWith(themeMode: mode),
        () => StorageService.storeThemeMode(mode),
      );

  Future<void> setLoadImages(bool enabled) => _apply(
        state.copyWith(loadImages: enabled),
        () => StorageService.storeLoadImages(enabled),
      );

  Future<void> setAutoCopy(bool enabled) => _apply(
        state.copyWith(autoCopy: enabled),
        () => StorageService.storeAutoCopy(enabled),
      );

  Future<void> setAutoCopyCodes(bool enabled) => _apply(
        state.copyWith(autoCopyCodes: enabled),
        () => StorageService.storeAutoCopyCodes(enabled),
      );

  Future<void> setTextScale(double scale) => _apply(
        state.copyWith(textScale: scale),
        () => StorageService.storeTextScale(scale),
      );

  Future<void> setAutoDeleteDays(int days) => _apply(
        state.copyWith(autoDeleteDays: days),
        () => StorageService.storeAutoDeleteDays(days),
      );

  Future<void> setStartTab(int tab) => _apply(
        state.copyWith(startTab: tab),
        () => StorageService.storeStartTab(tab),
      );

  Future<void> setHideScreen(bool enabled) => _apply(
        state.copyWith(hideScreen: enabled),
        () => StorageService.storeHideScreen(enabled),
      );

  /// Resets all settings to defaults
  Future<void> resetToDefaults() async {
    const defaults = SettingsState();
    await setPollingEnabled(defaults.pollingEnabled);
    await setPollingInterval(defaults.pollingInterval);
    await setThemeMode(defaults.themeMode);
    await setLoadImages(defaults.loadImages);
    await setAutoCopy(defaults.autoCopy);
    await setAutoCopyCodes(defaults.autoCopyCodes);
    await setTextScale(defaults.textScale);
    await setAutoDeleteDays(defaults.autoDeleteDays);
    await setStartTab(defaults.startTab);
    await setHideScreen(defaults.hideScreen);
  }

  Future<void> _apply(SettingsState next, Future<void> Function() save) async {
    _changed = true;
    state = next;
    try {
      await save();
    } catch (_) {
      // Keep the in-memory value usable if local persistence is unavailable.
    }
  }
}

/// Provider for the settings state
final settingsProvider = StateNotifierProvider<SettingsNotifier, SettingsState>(
  (ref) => SettingsNotifier(),
);
