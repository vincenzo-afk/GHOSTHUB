import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../services/storage_service.dart';

class LockState {
  /// Whether it is known if there is a PIN. Nothing is shown before.
  final bool isReady;
  final bool hasPin;
  final bool isLocked;

  const LockState({
    this.isReady = false,
    this.hasPin = false,
    this.isLocked = false,
  });
}

/// Keeps the app closed to others with a PIN, when the user sets one.
class LockNotifier extends StateNotifier<LockState> {
  String? _pin;
  DateTime? _hiddenAt;

  LockNotifier() : super(const LockState()) {
    _load();
  }

  Future<void> _load() async {
    try {
      _pin = await StorageService.getPin();
    } catch (_) {
      // The inboxes cannot be read either then.
    }
    if (mounted) _show(isLocked: _pin != null);
  }

  void _show({required bool isLocked}) => state =
      LockState(isReady: true, hasPin: _pin != null, isLocked: isLocked);

  /// Sets a PIN, or removes it with null. Throws when storage fails.
  Future<void> setPin(String? pin) async {
    await StorageService.storePin(pin);
    _pin = pin;
    if (mounted) _show(isLocked: false);
  }

  bool isCorrect(String pin) => pin == _pin;

  /// Opens the app if [pin] is right, and returns whether it was.
  bool unlock(String pin) {
    if (!isCorrect(pin)) return false;
    _show(isLocked: false);
    return true;
  }

  void onHide({DateTime? now}) => _hiddenAt = now ?? DateTime.now();

  /// Locks after a while, so that a short visit to another app to paste a code
  /// does not ask for the PIN each time.
  void onShow({DateTime? now}) {
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    if (_pin == null || state.isLocked || hiddenAt == null) return;
    final away = (now ?? DateTime.now()).difference(hiddenAt);
    // A clock that went backwards must not keep the app open.
    if (away.isNegative || away >= AppConfig.lockDelay) _show(isLocked: true);
  }
}

final lockProvider = StateNotifierProvider<LockNotifier, LockState>(
  (ref) => LockNotifier(),
);
