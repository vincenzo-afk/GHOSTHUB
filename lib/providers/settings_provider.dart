import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/storage_service.dart';
import '../config/app_config.dart';

/// State class for app settings
class SettingsState {
  final bool pollingEnabled;
  final int pollingInterval;
  final bool mockMode;

  const SettingsState({
    this.pollingEnabled = true,
    this.pollingInterval = AppConfig.defaultPollingInterval,
    this.mockMode = AppConfig.enableMockMode,
  });

  SettingsState copyWith({
    bool? pollingEnabled,
    int? pollingInterval,
    bool? mockMode,
  }) {
    return SettingsState(
      pollingEnabled: pollingEnabled ?? this.pollingEnabled,
      pollingInterval: pollingInterval ?? this.pollingInterval,
      mockMode: mockMode ?? this.mockMode,
    );
  }
}

/// Provider for managing app settings
class SettingsNotifier extends StateNotifier<SettingsState> {
  Timer? _debounceTimer;

  SettingsNotifier() : super(const SettingsState()) {
    _loadSettings();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }

  /// Loads settings from storage
  Future<void> _loadSettings() async {
    try {
      final pollingEnabled = await StorageService.getPollingEnabled();
      final pollingInterval = await StorageService.getPollingInterval();

      state = state.copyWith(
        pollingEnabled: pollingEnabled,
        pollingInterval: pollingInterval,
      );
    } catch (e) {
      // Use default values if loading fails
    }
  }

  /// Updates polling enabled setting
  Future<void> setPollingEnabled(bool enabled) async {
    try {
      await StorageService.storePollingEnabled(enabled);
      state = state.copyWith(pollingEnabled: enabled);
    } catch (e) {
      // Handle error if needed
    }
  }

  /// Updates polling interval setting with debouncing
  Future<void> setPollingInterval(int interval) async {
    if (interval < 5 || interval > 300) {
      throw ArgumentError('Polling interval must be between 5 and 300 seconds');
    }

    // Update state immediately for smooth UI
    state = state.copyWith(pollingInterval: interval);

    // Cancel previous timer if it exists
    _debounceTimer?.cancel();

    // Debounce the storage operation
    _debounceTimer = Timer(const Duration(milliseconds: 500), () async {
      try {
        await StorageService.storePollingInterval(interval);
      } catch (e) {
        // Handle error if needed
      }
    });
  }

  /// Toggles mock mode (for testing)
  void setMockMode(bool enabled) {
    state = state.copyWith(mockMode: enabled);
  }

  /// Resets all settings to defaults
  Future<void> resetToDefaults() async {
    await setPollingEnabled(true);
    await setPollingInterval(AppConfig.defaultPollingInterval);
    setMockMode(AppConfig.enableMockMode);
  }
}

/// Provider for the settings state
final settingsProvider = StateNotifierProvider<SettingsNotifier, SettingsState>(
  (ref) {
    return SettingsNotifier();
  },
);
