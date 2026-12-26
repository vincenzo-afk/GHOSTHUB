import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../models/message.dart';
import '../services/api_client.dart';
import 'account_provider.dart';
import 'blocked_senders_provider.dart';
import 'settings_provider.dart';

/// State class for messages management
class MessagesState {
  static const _unset = Object();

  final List<Message> messages;
  final bool isLoading;
  final bool isRefreshing;
  final String? error;
  final DateTime? lastUpdated;

  const MessagesState({
    this.messages = const [],
    this.isLoading = false,
    this.isRefreshing = false,
    this.error,
    this.lastUpdated,
  });

  MessagesState copyWith({
    List<Message>? messages,
    bool? isLoading,
    bool? isRefreshing,
    Object? error = _unset,
    Object? lastUpdated = _unset,
  }) {
    return MessagesState(
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      error: identical(error, _unset) ? this.error : error as String?,
      lastUpdated: identical(lastUpdated, _unset)
          ? this.lastUpdated
          : lastUpdated as DateTime?,
    );
  }
}

/// Unread messages that a refresh added since the [previous] state.
List<Message> newArrivals(MessagesState? previous, MessagesState next) {
  // The first load only shows what was already there, and a list change
  // without a refresh is a local one, such as an undone delete.
  if (previous?.lastUpdated == null ||
      previous!.lastUpdated == next.lastUpdated ||
      identical(previous.messages, next.messages)) {
    return const [];
  }
  final known = {for (final message in previous.messages) message.id};
  return [
    for (final message in next.messages)
      if (!message.seen && !known.contains(message.id)) message,
  ];
}

/// Provider for managing messages state
class MessagesNotifier extends StateNotifier<MessagesState> {
  final ApiClient _apiClient;
  final Ref _ref;

  Timer? _pollingTimer;
  bool _inForeground = true;

  /// The running list request and the inbox it belongs to.
  Future<void>? _activeLoad;
  String? _activeLoadInbox;

  /// Opened messages, so that reopening one is instant.
  final Map<String, Message> _details = {};

  // Local changes that the next list response may not reflect yet.
  final Set<String> _seenIds = {};
  final Set<String> _deletedIds = {};

  MessagesNotifier(this._apiClient, this._ref) : super(const MessagesState()) {
    _ref.listen<String?>(
      accountProvider.select((account) => account.account?.id),
      (previous, next) {
        if (previous == next) return;
        _details.clear();
        _seenIds.clear();
        _deletedIds.clear();
        state = const MessagesState();
        if (next != null) loadMessages();
      },
    );
    _ref.listen<Set<String>>(blockedSendersProvider, (previous, next) {
      final messages = [
        for (final message in state.messages)
          if (!message.isFromAny(next)) message,
      ];
      if (messages.length != state.messages.length) {
        state = state.copyWith(messages: messages);
      }
      // Messages of a sender who was unblocked have to be fetched again.
      final unblocked = previous?.any((a) => !next.contains(a)) ?? false;
      if (unblocked && _inboxId != null) loadMessages(silent: true);
    });
    _ref.listen<(bool, int)>(
      settingsProvider.select((s) => (s.pollingEnabled, s.pollingInterval)),
      (_, __) => _startPolling(),
    );
    _startPolling();
  }

  String? get _inboxId => _ref.read(accountProvider).account?.id;

  bool get _isCheckedManually =>
      _ref.read(accountProvider).activeInbox?.isCheckedManually ?? false;

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  /// Loads messages. Concurrent callers for one inbox share one request.
  Future<void> loadMessages({bool isRefresh = false, bool silent = false}) {
    final inboxId = _inboxId;
    if (inboxId == null) {
      state = const MessagesState(error: 'No active inbox');
      return Future.value();
    }

    if (!silent) {
      state = isRefresh
          ? state.copyWith(isRefreshing: true)
          : state.copyWith(isLoading: true);
    }

    final activeLoad = _activeLoad;
    if (activeLoad != null && _activeLoadInbox == inboxId) return activeLoad;

    late final Future<void> load;
    load = _load(inboxId).whenComplete(() {
      if (identical(_activeLoad, load)) _activeLoad = null;
    });
    _activeLoadInbox = inboxId;
    return _activeLoad = load;
  }

  Future<void> _load(String inboxId) async {
    try {
      final loaded = await _apiClient.getMessages();
      if (!mounted || inboxId != _inboxId) return;

      final blocked = _ref.read(blockedSendersProvider);
      final messages = [
        for (final message in loaded)
          if (!_deletedIds.contains(message.id) && !message.isFromAny(blocked))
            _seenIds.contains(message.id) && !message.seen
                ? message.withSeen(true)
                : message,
      ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

      state = MessagesState(
        // Reusing an unchanged list keeps polling from rebuilding the inbox.
        messages: _isUnchanged(messages) ? state.messages : messages,
        lastUpdated: DateTime.now(),
      );
    } catch (e) {
      if (!mounted || inboxId != _inboxId) return;
      state = state.copyWith(
        isLoading: false,
        isRefreshing: false,
        error: describeError(e),
      );
    }
  }

  bool _isUnchanged(List<Message> next) =>
      // Message equality compares ids only.
      listEquals(next, state.messages) &&
      Iterable<int>.generate(next.length)
          .every((i) => next[i].seen == state.messages[i].seen);

  /// Manually refreshes messages; failures are reported through the state.
  Future<void> refresh() => loadMessages(isRefresh: true);

  /// Gets a message with its full body, or null when it cannot be loaded.
  Future<Message?> getMessage(String messageId) async {
    final opened = _details[messageId];
    if (opened != null) return opened;

    final inboxId = _inboxId;
    try {
      // List responses only contain an excerpt.
      final message = await _apiClient.getMessage(messageId);
      if (mounted && inboxId == _inboxId) _details[messageId] = message;
      return message;
    } catch (_) {
      return null;
    }
  }

  /// Marks a message as seen
  Future<void> markMessageAsSeen(String messageId) async {
    _seenIds.add(messageId);
    state = state.copyWith(
      messages: [
        for (final message in state.messages)
          message.id == messageId ? message.withSeen(true) : message,
      ],
    );
    try {
      await _apiClient.markMessageAsSeen(messageId);
    } catch (_) {
      // The message stays read locally; the user has nothing to act on.
    }
  }

  /// Marks every message in the inbox as seen
  Future<void> markAllAsSeen() =>
      markAsSeen({for (final message in state.messages) message.id});

  /// Marks several messages as seen
  Future<void> markAsSeen(Set<String> ids) async {
    final inboxId = _inboxId;
    final unread = [
      for (final message in state.messages)
        if (!message.seen && ids.contains(message.id)) message.id,
    ];
    if (unread.isEmpty) return;

    _seenIds.addAll(unread);
    state = state.copyWith(
      messages: [
        for (final message in state.messages)
          ids.contains(message.id) ? message.withSeen(true) : message,
      ],
    );
    // One at a time, to stay within the service's rate limit.
    for (final id in unread) {
      if (!mounted || inboxId != _inboxId) return;
      try {
        await _apiClient.markMessageAsSeen(id);
      } catch (_) {
        return;
      }
    }
  }

  /// Deletes a message and reports whether the server operation succeeded.
  /// The message disappears at once and returns if the deletion fails.
  Future<bool> deleteMessage(String messageId) async {
    final inboxId = _inboxId;
    final removed =
        state.messages.where((message) => message.id == messageId).toList();
    _deletedIds.add(messageId);
    state = state.copyWith(
      messages: [
        for (final message in state.messages)
          if (message.id != messageId) message,
      ],
    );
    try {
      await _apiClient.deleteMessage(messageId);
      _details.remove(messageId);
      return true;
    } catch (_) {
      if (mounted && inboxId == _inboxId) {
        _deletedIds.remove(messageId);
        state = state.copyWith(
          messages: [...state.messages, ...removed]
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
        );
      }
      return false;
    }
  }

  /// Deletes every message and reports whether all of them could be deleted.
  Future<bool> deleteAllMessages() =>
      deleteMessages([for (final message in state.messages) message.id]);

  /// Deletes several messages, stopping at the first failure.
  Future<bool> deleteMessages(List<String> ids) async {
    final inboxId = _inboxId;
    // One at a time, to stay within the service's rate limit.
    for (final id in ids) {
      if (!mounted || inboxId != _inboxId) return false;
      if (!await deleteMessage(id)) return false;
    }
    return true;
  }

  /// Pauses polling while the app is hidden, and catches up when it returns.
  void setForeground(bool inForeground) {
    if (_inForeground == inForeground) return;
    _inForeground = inForeground;
    _startPolling();
    if (inForeground && _inboxId != null && !_isCheckedManually) {
      loadMessages(silent: true);
    }
  }

  void _startPolling() {
    _pollingTimer?.cancel();
    final settings = _ref.read(settingsProvider);
    if (!settings.pollingEnabled || !_inForeground) return;

    _pollingTimer = Timer.periodic(
      Duration(seconds: settings.pollingInterval),
      (_) {
        if (_inboxId != null && _activeLoad == null && !_isCheckedManually) {
          loadMessages(silent: true);
        }
      },
    );
  }

  /// Clears any error state
  void clearError() {
    state = state.copyWith(error: null);
  }
}

/// Provider for the messages state
final messagesProvider = StateNotifierProvider<MessagesNotifier, MessagesState>(
  (ref) => MessagesNotifier(ref.watch(apiClientProvider), ref),
);

/// The newest message of the open inbox with a verification code, while the
/// code is recent enough to be useful.
final recentCodeProvider = Provider<Message?>((ref) {
  final messages =
      ref.watch(messagesProvider.select((state) => state.messages));
  final limit = DateTime.now().subtract(AppConfig.recentCodeAge);
  Message? newest;
  for (final message in messages) {
    if (message.createdAt.isAfter(newest?.createdAt ?? limit) &&
        message.verificationCode != null) {
      newest = message;
    }
  }
  return newest;
});

/// Provider for unread message count
final unreadCountProvider = Provider<int>((ref) {
  final messages =
      ref.watch(messagesProvider.select((state) => state.messages));
  return messages.where((message) => !message.seen).length;
});
