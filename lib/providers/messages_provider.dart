import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/message.dart';
import '../services/api_client.dart';

import 'account_provider.dart';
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

/// Provider for managing messages state
class MessagesNotifier extends StateNotifier<MessagesState> {
  final ApiClient _apiClient;
  final Ref _ref;
  Timer? _pollingTimer;
  Future<void>? _refreshFuture;
  bool _isPolling = false;
  bool _settingsListenerRegistered = false;
  bool _accountListenerRegistered = false;

  MessagesNotifier(this._apiClient, this._ref) : super(const MessagesState()) {
    _registerAccountListener();
    _startPolling();
  }

  void _registerAccountListener() {
    if (_accountListenerRegistered) return;
    _accountListenerRegistered = true;
    _ref.listen<AccountState>(accountProvider, (previous, next) {
      final previousId = previous?.account?.id;
      final nextId = next.account?.id;
      if ((previousId != null && previousId != nextId) ||
          (previousId != null && nextId == null)) {
        state = const MessagesState();
      }
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _isPolling = false;
    super.dispose();
  }

  /// Loads messages from the API
  Future<void> loadMessages({bool isRefresh = false}) async {
    // Don't proceed if no account is available
    final accountState = _ref.read(accountProvider);
    if (accountState.account == null) {
      state = state.copyWith(
        messages: const [],
        lastUpdated: null,
        error: 'No active account found',
        isLoading: false,
        isRefreshing: false,
      );
      return;
    }

    if (isRefresh) {
      state = state.copyWith(isRefreshing: true);
    } else {
      state = state.copyWith(isLoading: true);
    }

    try {
      final messages = await _apiClient.getMessages();

      if (messages.isEmpty) {
        state = state.copyWith(
          messages: [],
          isLoading: false,
          isRefreshing: false,
          lastUpdated: DateTime.now(),
          error: null, // Clear any previous errors
        );
        return;
      }

      // Sort messages by creation date (newest first)
      messages.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      state = state.copyWith(
        messages: messages,
        isLoading: false,
        isRefreshing: false,
        lastUpdated: DateTime.now(),
        error: null, // Clear any previous errors
      );
    } catch (e) {
      // Handle specific API errors
      if (e.toString().contains('Account not found') ||
          e.toString().contains('Account has been deleted')) {
        // Account issues - clear the messages and notify user
        state = state.copyWith(
          messages: [],
          isLoading: false,
          isRefreshing: false,
          error: 'Account not available. Please generate a new email.',
        );

        // Trigger account refresh to clear invalid state
        _ref.read(accountProvider.notifier).loadStoredAccount();
      } else {
        // Other errors
        state = state.copyWith(
          isLoading: false,
          isRefreshing: false,
          error: e.toString(),
        );
      }
    }
  }

  /// Gets a specific message by ID with full details
  Future<Message?> getMessage(String messageId) async {
    Message? cachedMessage;
    for (final message in state.messages) {
      if (message.id == messageId) {
        cachedMessage = message;
        break;
      }
    }

    try {
      // Always request the detail resource: list responses may only contain a
      // preview, and a message can be opened from a deep link or restored state
      // before it has been loaded into the list cache.
      final freshMessage = await _apiClient.getMessage(messageId);
      final updatedMessages = [
        for (final message in state.messages)
          if (message.id == messageId) freshMessage else message,
      ];

      state = state.copyWith(
        messages: updatedMessages,
        error: null,
      );

      return freshMessage;
    } catch (e) {
      // Keep a cached preview usable during transient API failures.
      if (cachedMessage != null) {
        state = state.copyWith(error: null);
        return cachedMessage;
      }

      state = state.copyWith(
        error: e is ApiException ? e.toString() : 'Failed to load message: $e',
      );
      return null;
    }
  }

  /// Marks a message as seen
  Future<void> markMessageAsSeen(String messageId) async {
    try {
      final updatedMessage = await _apiClient.markMessageAsSeen(messageId);

      // Update the message in the current list
      final updatedMessages = state.messages.map((m) {
        return m.id == messageId ? updatedMessage : m;
      }).toList();

      state = state.copyWith(messages: updatedMessages);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  /// Deletes a message and reports whether the server operation succeeded.
  Future<bool> deleteMessage(String messageId) async {
    try {
      await _apiClient.deleteMessage(messageId);

      final updatedMessages =
          state.messages.where((m) => m.id != messageId).toList();
      state = state.copyWith(messages: updatedMessages, error: null);
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }

  /// Starts automatic polling for new messages
  void _startPolling() {
    _pollingTimer?.cancel();

    // Register this listener once; each settings update only replaces the
    // existing timer rather than creating another listener.
    if (!_settingsListenerRegistered) {
      _settingsListenerRegistered = true;
      _ref.listen<SettingsState>(settingsProvider, (previous, next) {
        if (previous?.pollingEnabled != next.pollingEnabled ||
            previous?.pollingInterval != next.pollingInterval) {
          _startPolling();
        }
      });
    }

    final settings = _ref.read(settingsProvider);

    if (!settings.pollingEnabled) {
      _isPolling = false;
      return;
    }

    final interval = Duration(seconds: settings.pollingInterval);

    _pollingTimer = Timer.periodic(interval, (_) async {
      if (_isPolling || state.isLoading || state.isRefreshing) {
        return;
      }

      final accountState = _ref.read(accountProvider);
      if (accountState.account == null) {
        return;
      }

      _isPolling = true;
      try {
        await loadMessages(isRefresh: true);
      } finally {
        _isPolling = false;
      }
    });
  }

  /// Manually refreshes messages. Concurrent callers share one request so
  /// pull-to-refresh and the app-bar action cannot race each other.
  Future<void> refresh() {
    final activeRefresh = _refreshFuture;
    if (activeRefresh != null) {
      return activeRefresh;
    }

    if (_isPolling || state.isRefreshing) {
      return Future<void>.value();
    }

    final operation = _performRefresh();
    late Future<void> trackedRefresh;
    trackedRefresh = operation.whenComplete(() {
      if (identical(_refreshFuture, trackedRefresh)) {
        _refreshFuture = null;
      }
    });
    _refreshFuture = trackedRefresh;
    return trackedRefresh;
  }

  Future<void> _performRefresh() async {
    state = state.copyWith(error: null);
    final accountState = _ref.read(accountProvider);
    if (accountState.account == null || accountState.isLoading) {
      const error = ApiException('No active account available');
      state = state.copyWith(error: error.toString());
      throw error;
    }

    await loadMessages(isRefresh: true);
    if (state.error != null) {
      throw ApiException(state.error!);
    }
  }

  /// Clears any error state
  void clearError() {
    state = state.copyWith(error: null);
  }

  /// Gets unread message count
  int get unreadCount => state.messages.where((m) => !m.seen).length;

  /// Checks if there are new messages since last check
  bool get hasNewMessages {
    if (state.lastUpdated == null) return false;
    return state.messages.any(
      (m) => m.createdAt.isAfter(state.lastUpdated!) && !m.seen,
    );
  }
}

/// Provider for the messages state
final messagesProvider = StateNotifierProvider<MessagesNotifier, MessagesState>(
  (ref) {
    final apiClient = ref.watch(apiClientProvider);
    return MessagesNotifier(apiClient, ref);
  },
);

/// Provider for unread message count
final unreadCountProvider = Provider<int>((ref) {
  final messages = ref.watch(messagesProvider);
  return messages.messages.where((m) => !m.seen).length;
});
