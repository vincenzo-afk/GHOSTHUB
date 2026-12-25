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

  /// Size of message text relative to the system text size.
  final double textScale;

  const SettingsState({
    this.pollingEnabled = true,
    this.pollingInterval = AppConfig.defaultPollingInterval,
    this.themeMode = ThemeMode.system,
    this.loadImages = false,
    this.autoCopy = false,
    this.textScale = 1,
  });

  SettingsState copyWith({
    bool? pollingEnabled,
    int? pollingInterval,
    ThemeMode? themeMode,
    bool? loadImages,
    bool? autoCopy,
    double? textScale,
  }) {
    return SettingsState(
      pollingEnabled: pollingEnabled ?? this.pollingEnabled,
      pollingInterval: pollingInterval ?? this.pollingInterval,
      themeMode: themeMode ?? this.themeMode,
      loadImages: loadImages ?? this.loadImages,
      autoCopy: autoCopy ?? this.autoCopy,
      textScale: textScale ?? this.textScale,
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
      final (enabled, interval, theme, images, autoCopy, textScale) = await (
        StorageService.getPollingEnabled(),
        StorageService.getPollingInterval(),
        StorageService.getThemeMode(),
        StorageService.getLoadImages(),
        StorageService.getAutoCopy(),
        StorageService.getTextScale(),
      ).wait;
      // A change made while loading is newer than what was stored.
      if (!mounted || _changed) return;
      state = SettingsState(
        pollingEnabled: enabled,
        pollingInterval: interval,
        themeMode: theme,
        loadImages: images,
        autoCopy: autoCopy,
        textScale: textScale,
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

  Future<void> setTextScale(double scale) => _apply(
        state.copyWith(textScale: scale),
        () => StorageService.storeTextScale(scale),
      );

  /// Resets all settings to defaults
  Future<void> resetToDefaults() async {
    const defaults = SettingsState();
    await setPollingEnabled(defaults.pollingEnabled);
    await setPollingInterval(defaults.pollingInterval);
    await setThemeMode(defaults.themeMode);
    await setLoadImages(defaults.loadImages);
    await setAutoCopy(defaults.autoCopy);
    await setTextScale(defaults.textScale);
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
