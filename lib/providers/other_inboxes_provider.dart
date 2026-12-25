import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../services/api_client.dart';
import 'account_provider.dart';
import 'blocked_senders_provider.dart';
import 'settings_provider.dart';

/// Number of unread messages by inbox id, for the inboxes that are not open.
/// An inbox that has not been checked yet has no entry.
class OtherInboxesNotifier extends StateNotifier<Map<String, int>> {
  final ApiClient _apiClient;
  final Ref _ref;

  Timer? _timer;
  bool _inForeground = true;
  bool _isChecking = false;
  bool _checkAgain = false;

  OtherInboxesNotifier(this._apiClient, this._ref) : super(const {}) {
    _ref.listen<(String?, String)>(
      accountProvider.select(
        (s) => (s.account?.id, s.inboxes.map((inbox) => inbox.id).join('\n')),
      ),
      (_, __) => _restart(),
    );
    _ref.listen<(bool, int)>(
      settingsProvider.select((s) => (s.pollingEnabled, s.pollingInterval)),
      (_, __) => _restart(),
    );
    _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Pauses the checks while the app is hidden.
  void setForeground(bool inForeground) {
    if (_inForeground == inForeground) return;
    _inForeground = inForeground;
    _restart();
  }

  Iterable<String> get _otherIds {
    final account = _ref.read(accountProvider);
    return [
      for (final inbox in account.inboxes)
        if (inbox.id != account.account?.id && !inbox.isCheckedManually)
          inbox.id,
    ];
  }

  void _restart() {
    _timer?.cancel();
    final ids = _otherIds.toSet();
    if (state.keys.any((id) => !ids.contains(id))) {
      state = {
        for (final entry in state.entries)
          if (ids.contains(entry.key)) entry.key: entry.value,
      };
    }

    final settings = _ref.read(settingsProvider);
    if (ids.isEmpty || !_inForeground || !settings.pollingEnabled) return;
    _timer = Timer.periodic(
      Duration(
        seconds: max(
          settings.pollingInterval,
          AppConfig.minOtherInboxesInterval,
        ),
      ),
      (_) => check(),
    );
    check();
  }

  /// Checks every inbox that is not open.
  Future<void> check() async {
    if (_isChecking) {
      _checkAgain = true;
      return;
    }
    _isChecking = true;
    do {
      _checkAgain = false;
      // One at a time, to stay within the service's rate limit.
      for (final id in _otherIds) {
        await _checkInbox(id);
        if (!mounted) return;
        if (!_inForeground || _checkAgain) break;
      }
    } while (_checkAgain && _inForeground);
    _isChecking = false;
  }

  Future<void> _checkInbox(String id) async {
    final inbox = _ref
        .read(accountProvider)
        .inboxes
        .where((inbox) => inbox.id == id)
        .firstOrNull;
    if (inbox == null) return;
    try {
      final messages = await _apiClient.getRecentMessages(inbox);
      // The inbox may have been opened or deleted in the meantime.
      if (!mounted || !_otherIds.contains(id)) return;
      final blocked = _ref.read(blockedSendersProvider);
      final unread = messages
          .where((message) => !message.seen && !message.isFromAny(blocked))
          .length;
      if (state[id] != unread) state = {...state, id: unread};
    } catch (_) {
      // Shown when the inbox is opened; the next check tries again.
    }
  }
}

final otherInboxesProvider =
    StateNotifierProvider<OtherInboxesNotifier, Map<String, int>>(
  (ref) => OtherInboxesNotifier(ref.watch(apiClientProvider), ref),
);
