import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/providers/settings_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('settings survive a restart and can be reset', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final notifier = SettingsNotifier();
    await notifier.setPollingEnabled(false);
    await notifier.setPollingInterval(60);
    await notifier.setThemeMode(ThemeMode.dark);
    await notifier.setLoadImages(true);
    await notifier.setAutoCopy(true);
    await notifier.setAutoCopyCodes(true);
    await notifier.setTextScale(1.4);
    await notifier.setAutoDeleteDays(7);
    await notifier.setStartTab(2);
    await notifier.setHideScreen(true);

    final restarted = SettingsNotifier();
    await pumpEventQueue();
    expect(restarted.state.pollingEnabled, isFalse);
    expect(restarted.state.pollingInterval, 60);
    expect(restarted.state.themeMode, ThemeMode.dark);
    expect(restarted.state.loadImages, isTrue);
    expect(restarted.state.autoCopy, isTrue);
    expect(restarted.state.autoCopyCodes, isTrue);
    expect(restarted.state.textScale, 1.4);
    expect(restarted.state.autoDeleteDays, 7);
    expect(restarted.state.startTab, 2);
    expect(restarted.state.hideScreen, isTrue);

    await restarted.resetToDefaults();
    expect(restarted.state.pollingEnabled, isTrue);
    expect(restarted.state.autoDeleteDays, 0);
    expect(restarted.state.startTab, 0);
    expect(restarted.state.hideScreen, isFalse);
    expect(restarted.state.autoCopyCodes, isFalse);
    expect(restarted.state.textScale, 1);
  });

  test('damaged stored values fall back to valid ones', () async {
    FlutterSecureStorage.setMockInitialValues({
      'polling_interval': '99999',
      'theme_mode': 'pink',
      'message_text_scale': 'huge',
      'auto_delete_days': '-3',
      'start_tab': '9',
    });
    final notifier = SettingsNotifier();
    await pumpEventQueue();
    expect(notifier.state.pollingInterval, 300);
    expect(notifier.state.themeMode, ThemeMode.system);
    expect(notifier.state.autoDeleteDays, 0);
    expect(notifier.state.startTab, 3);
    expect(notifier.state.textScale, 1);
  });

  test('rejects an interval outside the allowed range', () {
    FlutterSecureStorage.setMockInitialValues({});
    expect(() => SettingsNotifier().setPollingInterval(1), throwsRangeError);
  });
}
