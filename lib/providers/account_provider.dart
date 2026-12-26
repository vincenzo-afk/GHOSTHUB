import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../models/account.dart';
import '../models/mail_session.dart';
import '../services/api_client.dart';
import '../services/storage_service.dart';
import '../utils/gmail_variations.dart';

class AccountState {
  static const _unset = Object();

  /// The inbox currently shown.
  final Account? account;

  /// Every saved inbox, newest first.
  final List<MailSession> inboxes;
  final bool isLoading;

  /// Whether saved inboxes are still being read at startup.
  final bool isRestoring;
  final String? error;

  const AccountState({
    this.account,
    this.inboxes = const [],
    this.isLoading = false,
    this.isRestoring = false,
    this.error,
  });

  MailSession? get activeInbox {
    for (final inbox in inboxes) {
      if (inbox.id == account?.id) return inbox;
    }
    return null;
  }

  AccountState copyWith({
    Object? account = _unset,
    List<MailSession>? inboxes,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return AccountState(
      account: identical(account, _unset) ? this.account : account as Account?,
      inboxes: inboxes ?? this.inboxes,
      isLoading: isLoading ?? this.isLoading,
      error: identical(error, _unset) ? this.error : error as String?,
    );
  }
}

class AccountNotifier extends StateNotifier<AccountState> {
  final ApiClient _apiClient;

  AccountNotifier(this._apiClient) : super(const AccountState());

  /// Creates an inbox and makes it the active one.
  Future<bool> createAccount({String? username}) =>
      _create(() => _apiClient.createInbox(username: username));

  /// Creates a temporary Gmail address and makes it the active inbox.
  Future<bool> createGmail(GmailStyle style) =>
      _create(() => _apiClient.createGmailInbox(style));

  Future<bool> _create(Future<MailSession> Function() request) async {
    if (state.isLoading) return false;
    if (state.inboxes.length >= AppConfig.maxInboxes) {
      state = state.copyWith(
        error: 'You can keep up to ${AppConfig.maxInboxes} inboxes. '
            'Delete one to create another.',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, error: null);
    try {
      final session = await request();
      if (!mounted) return false;
      _activate(session, [
        session,
        for (final inbox in state.inboxes)
          if (inbox.id != session.id) inbox,
      ]);
      await _save();
      return true;
    } catch (e) {
      // Existing inboxes are unaffected by a failed creation.
      if (mounted) {
        state = state.copyWith(isLoading: false, error: describeError(e));
      }
      return false;
    }
  }

  /// Restores saved inboxes. This needs no network, so the app opens instantly
  /// and keeps its inboxes while offline.
  Future<void> loadStoredAccount() async {
    if (state.isLoading) return;
    state = const AccountState(isLoading: true, isRestoring: true);
    try {
      final inboxes = await StorageService.getInboxes();
      final activeId = await StorageService.getActiveInboxId();
      if (!mounted) return;
      if (inboxes.isEmpty) {
        state = const AccountState();
        return;
      }
      _activate(
        inboxes.firstWhere(
          (inbox) => inbox.id == activeId,
          orElse: () => inboxes.first,
        ),
        inboxes,
      );
    } catch (_) {
      if (mounted) {
        state = const AccountState(
          error: 'Saved inboxes could not be read on this device.',
        );
      }
    }
  }

  /// Switches to another saved inbox.
  Future<void> selectInbox(String id) async {
    if (state.isLoading || id == state.account?.id) return;
    for (final inbox in state.inboxes) {
      if (inbox.id == id) {
        _activate(inbox, state.inboxes);
        await _save();
        return;
      }
    }
  }

  /// Names an inbox; an empty [label] removes the name.
  Future<void> renameInbox(String id, String label) async {
    state = state.copyWith(
      inboxes: [
        for (final inbox in state.inboxes)
          inbox.id == id ? inbox.withLabel(label.trim()) : inbox,
      ],
    );
    await _save();
  }

  /// Deletes the active inbox and activates the next saved one.
  Future<void> deleteAccount() async {
    final active = state.activeInbox;
    if (active != null) await deleteInbox(active);
  }

  /// Deletes a saved inbox. The active one stays open unless it is deleted.
  Future<void> deleteInbox(MailSession inbox) async {
    if (state.isLoading) return;
    state = state.copyWith(isLoading: true, error: null);
    try {
      await _apiClient.deleteInbox(inbox);
      if (!mounted) return;
      final remaining = [
        for (final other in state.inboxes)
          if (other.id != inbox.id) other,
      ];
      if (inbox.id == state.account?.id) {
        _activate(remaining.firstOrNull, remaining);
      } else {
        state = state.copyWith(isLoading: false, inboxes: remaining);
      }
      await _save();
    } catch (e) {
      if (mounted) {
        state = state.copyWith(isLoading: false, error: describeError(e));
      }
    }
  }

  /// All inboxes with their credentials, as text for [importInboxes].
  String exportInboxes() => json.encode({
        'ghosthub': 1,
        'inboxes': [for (final inbox in state.inboxes) inbox.toJson()],
      });

  /// Adds the inboxes of a backup and returns how many were new.
  /// Throws an [ApiException] when [backup] is not usable.
  Future<int> importInboxes(String backup) async {
    final List<MailSession> restored;
    try {
      final data = json.decode(backup.trim()) as Map<String, dynamic>;
      if (data['ghosthub'] != 1) throw const FormatException();
      restored = [
        for (final item in data['inboxes'] as List)
          MailSession.fromJson(item as Map<String, dynamic>),
      ];
    } catch (_) {
      throw const ApiException('This is not a Ghosthub backup.');
    }

    final known = {for (final inbox in state.inboxes) inbox.id};
    final added = [
      for (final inbox in restored)
        if (inbox.id.isNotEmpty &&
            inbox.address.contains('@') &&
            known.add(inbox.id))
          inbox,
    ];
    if (added.isEmpty) return 0;
    if (state.inboxes.length + added.length > AppConfig.maxInboxes) {
      throw const ApiException(
        'You can keep up to ${AppConfig.maxInboxes} inboxes. '
        'Delete some before you restore this backup.',
      );
    }
    _activate(state.activeInbox ?? added.first, [...state.inboxes, ...added]);
    await _save();
    return added.length;
  }

  /// Deletes every inbox. Inboxes the server could not delete are kept, so
  /// that they can be tried again; returns whether none are left.
  Future<bool> deleteAllInboxes() async {
    if (state.isLoading) return false;
    state = state.copyWith(isLoading: true, error: null);
    final kept = <MailSession>[];
    for (final inbox in state.inboxes) {
      try {
        await _apiClient.deleteInbox(inbox);
      } catch (_) {
        kept.add(inbox);
      }
    }
    if (!mounted) return false;
    _activate(kept.firstOrNull, kept);
    await _save();
    return kept.isEmpty;
  }

  /// Deletes the inboxes that are older than the user wants to keep them, and
  /// returns how many. Inboxes with a label are kept.
  Future<int> deleteOldInboxes({DateTime? now}) async {
    final int days;
    try {
      days = await StorageService.getAutoDeleteDays();
    } catch (_) {
      return 0;
    }
    if (days == 0 || !mounted || state.isLoading) return 0;
    final limit = (now ?? DateTime.now()).subtract(Duration(days: days));

    final deleted = <String>{};
    for (final inbox in state.inboxes) {
      final createdAt = inbox.account.createdAt;
      // Without a known date the age is unknown.
      final isDated = createdAt.millisecondsSinceEpoch > 0;
      if (inbox.label.isNotEmpty || !isDated || createdAt.isAfter(limit)) {
        continue;
      }
      try {
        await _apiClient.deleteInbox(inbox);
        deleted.add(inbox.id);
      } catch (_) {
        // Tried again the next time.
      }
      if (!mounted) return 0;
    }
    if (deleted.isEmpty) return 0;

    // The inboxes may have changed in the meantime.
    final remaining = [
      for (final inbox in state.inboxes)
        if (!deleted.contains(inbox.id)) inbox,
    ];
    if (deleted.contains(state.account?.id)) {
      _activate(remaining.firstOrNull, remaining);
    } else {
      state = state.copyWith(inboxes: remaining);
    }
    await _save();
    return deleted.length;
  }

  void _activate(MailSession? session, List<MailSession> inboxes) {
    // The client must point at the new inbox before listeners start loading.
    _apiClient.useSession(session);
    state = AccountState(account: session?.account, inboxes: inboxes);
  }

  Future<void> _save() async {
    try {
      await StorageService.storeInboxes(state.inboxes, state.account?.id);
    } catch (_) {
      if (mounted) {
        state = state.copyWith(
          error: 'This change could not be saved and will be lost '
              'when the app closes.',
        );
      }
    }
  }

  void clearError() {
    state = state.copyWith(error: null);
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient();
  ref.onDispose(client.dispose);
  return client;
});

final accountProvider = StateNotifierProvider<AccountNotifier, AccountState>(
  (ref) => AccountNotifier(ref.watch(apiClientProvider)),
);
