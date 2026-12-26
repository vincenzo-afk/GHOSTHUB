import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/storage_service.dart';

/// Lower-case addresses and domains, such as example.com, whose messages are
/// hidden in every inbox.
class BlockedSendersNotifier extends StateNotifier<Set<String>> {
  late final Future<void> _loaded = _load();

  BlockedSendersNotifier() : super(const {}) {
    _loaded;
  }

  Future<void> _load() async {
    try {
      final addresses = await StorageService.getBlockedSenders();
      if (mounted && addresses.isNotEmpty) state = addresses;
    } catch (_) {
      // Nothing is blocked when storage is unavailable.
    }
  }

  Future<void> block(String address) async {
    await _loaded;
    await _store({...state, address.trim().toLowerCase()});
  }

  Future<void> unblock(String address) async {
    await _loaded;
    await _store({...state}..remove(address));
  }

  Future<void> _store(Set<String> addresses) async {
    if (!mounted) return;
    state = addresses;
    try {
      await StorageService.storeBlockedSenders(addresses);
    } catch (_) {
      // The change still applies until the app closes.
    }
  }
}

final blockedSendersProvider =
    StateNotifierProvider<BlockedSendersNotifier, Set<String>>(
  (ref) => BlockedSendersNotifier(),
);
