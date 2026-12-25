import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../models/message.dart';
import '../services/api_exception.dart';
import '../services/storage_service.dart';

/// Messages kept on this device after the mail service deletes them.
class SavedMessagesNotifier extends StateNotifier<List<Message>> {
  late final Future<void> _loaded = _load();
  bool _readable = false;

  SavedMessagesNotifier() : super(const []) {
    _loaded;
  }

  Future<void> _load() async {
    try {
      final messages = await StorageService.getSavedMessages();
      _readable = true;
      if (mounted) state = messages;
    } catch (_) {
      // Saving is refused below, so that unreadable data is not overwritten.
    }
  }

  /// Saves a fully loaded message at [index], by default as the first one.
  /// Throws an [ApiException] when it cannot.
  Future<void> save(Message message, {int index = 0}) async {
    await _loaded;
    if (state.any((saved) => saved.key == message.key)) return;
    if (state.length >= AppConfig.maxSavedMessages) {
      throw const ApiException(
        'You can save up to ${AppConfig.maxSavedMessages} messages. '
        'Remove one first.',
      );
    }
    await _store([...state]..insert(index.clamp(0, state.length), message));
  }

  Future<void> remove(Message message) async {
    await _loaded;
    await _store([
      for (final saved in state)
        if (saved.key != message.key) saved,
    ]);
  }

  Future<void> _store(List<Message> messages) async {
    final previous = state;
    state = messages;
    try {
      if (!_readable) throw StateError('Saved messages are unreadable');
      await StorageService.storeSavedMessages(messages);
    } catch (_) {
      if (mounted) state = previous;
      throw const ApiException('This could not be saved on this device.');
    }
  }
}

final savedMessagesProvider =
    StateNotifierProvider<SavedMessagesNotifier, List<Message>>(
  (ref) => SavedMessagesNotifier(),
);
