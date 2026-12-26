import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/message.dart';
import '../providers/account_provider.dart';
import '../providers/messages_provider.dart';
import '../providers/saved_messages_provider.dart';
import '../services/api_exception.dart';
import '../widgets/empty_state_widget.dart';
import '../widgets/message_list_item.dart';
import '../widgets/ui_helpers.dart';
import 'message_detail_screen.dart';
import 'saved_messages_screen.dart';

class MailboxScreen extends ConsumerStatefulWidget {
  final VoidCallback? onCreateInbox;

  const MailboxScreen({super.key, this.onCreateInbox});

  @override
  ConsumerState<MailboxScreen> createState() => MailboxScreenState();
}

class MailboxScreenState extends ConsumerState<MailboxScreen> {
  final _search = TextEditingController();
  bool _unreadOnly = false;
  bool _codesOnly = false;
  bool _filesOnly = false;
  bool _oldestFirst = false;

  /// Messages picked for a bulk action; not empty while selecting.
  final Set<String> _selected = {};

  /// Ends the selection and reports whether there was one.
  bool clearSelection() {
    if (_selected.isEmpty) return false;
    setState(_selected.clear);
    return true;
  }

  void _toggle(String id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  Future<void> _deleteSelected() async {
    final ids = _selected.toList();
    final confirmed = await confirm(
      context,
      title:
          ids.length == 1
              ? 'Delete message?'
              : 'Delete ${ids.length} messages?',
      message: 'This cannot be undone.',
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    setState(_selected.clear);
    final deleted = await ref
        .read(messagesProvider.notifier)
        .deleteMessages(ids);
    if (!deleted && mounted) {
      showMessage(context, 'Some messages could not be deleted.');
    }
  }

  /// Keeps the selected messages on the device.
  Future<void> _saveSelected(List<Message> visible) async {
    final ids = [
      for (final message in visible)
        if (_selected.contains(message.id)) message.id,
    ];
    setState(_selected.clear);
    final messages = ref.read(messagesProvider.notifier);
    final saved = ref.read(savedMessagesProvider.notifier);
    var count = 0;
    String? error;
    // The newest is saved last, because the last one is listed first.
    for (final id in ids.reversed) {
      final message = await messages.getMessage(id);
      if (!mounted) return;
      if (message == null) {
        error = 'Some messages could not be saved.';
        continue;
      }
      try {
        await saved.save(message);
        count++;
      } catch (e) {
        error = describeError(e);
        break;
      }
    }
    if (!mounted) return;
    showMessage(
      context,
      error ??
          (count == 1
              ? 'Saved on this device'
              : '$count messages saved on this device'),
    );
  }

  AppBar _buildSelectionBar(List<Message> visible) => AppBar(
    leading: IconButton(
      icon: const Icon(Icons.close),
      tooltip: 'Cancel selection',
      onPressed: () => setState(_selected.clear),
    ),
    title: Text('${_selected.length} selected'),
    actions: [
      IconButton(
        icon: const Icon(Icons.select_all),
        tooltip: 'Select all',
        onPressed:
            () => setState(
              () => _selected.addAll([for (final m in visible) m.id]),
            ),
      ),
      IconButton(
        icon: const Icon(Icons.bookmark_add_outlined),
        tooltip: 'Save selected',
        onPressed: () => _saveSelected(visible),
      ),
      IconButton(
        icon: const Icon(Icons.mark_email_read_outlined),
        tooltip: 'Mark as read',
        onPressed: () {
          ref.read(messagesProvider.notifier).markAsSeen({..._selected});
          setState(_selected.clear);
        },
      ),
      IconButton(
        icon: const Icon(Icons.delete_outline),
        tooltip: 'Delete selected',
        onPressed: _deleteSelected,
      ),
    ],
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() => ref.read(messagesProvider.notifier).refresh();

  Future<void> _empty() async {
    final confirmed = await confirm(
      context,
      title: 'Empty inbox?',
      message: 'All messages in this inbox are deleted for good.',
      action: 'Delete all',
    );
    if (!confirmed) return;
    final emptied =
        await ref.read(messagesProvider.notifier).deleteAllMessages();
    if (!emptied && mounted) {
      showMessage(context, 'Some messages could not be deleted.');
    }
  }

  Future<void> _deleteRead(List<String> ids) async {
    final confirmed = await confirm(
      context,
      title: 'Delete read messages?',
      message:
          ids.length == 1
              ? '1 message is deleted for good.'
              : '${ids.length} messages are deleted for good.',
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    final deleted = await ref
        .read(messagesProvider.notifier)
        .deleteMessages(ids);
    if (!deleted && mounted) {
      showMessage(context, 'Some messages could not be deleted.');
    }
  }

  List<Message> _filter(List<Message> messages) {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty && !_unreadOnly && !_codesOnly && !_filesOnly) {
      return messages;
    }
    return [
      for (final message in messages)
        if ((!_unreadOnly || !message.seen) &&
            (!_codesOnly || message.verificationCode != null) &&
            (!_filesOnly || message.hasAttachments) &&
            (query.isEmpty || message.matches(query)))
          message,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(messagesProvider);
    final address = ref.watch(
      accountProvider.select((s) => s.account?.address),
    );
    final hasUnread = ref.watch(unreadCountProvider) > 0;

    // A search belongs to the inbox it was typed in.
    ref.listen(accountProvider.select((s) => s.account?.id), (_, __) {
      setState(() {
        _search.clear();
        _unreadOnly = false;
        _codesOnly = false;
        _filesOnly = false;
        _selected.clear();
      });
    });
    // Only messages on the screen may be part of a bulk action.
    final visible = _filter(state.messages);
    _selected.retainAll({for (final message in visible) message.id});

    return Scaffold(
      appBar:
          _selected.isNotEmpty
              ? _buildSelectionBar(visible)
              : AppBar(
                title: const Text('Inbox'),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.bookmarks_outlined),
                    tooltip: 'Saved messages',
                    onPressed:
                        () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const SavedMessagesScreen(),
                          ),
                        ),
                  ),
                  if (hasUnread)
                    IconButton(
                      icon: const Icon(Icons.done_all),
                      tooltip: 'Mark all as read',
                      onPressed:
                          ref.read(messagesProvider.notifier).markAllAsSeen,
                    ),
                  if (address != null)
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Refresh',
                      onPressed: state.isRefreshing ? null : _refresh,
                    ),
                  if (state.messages.isNotEmpty)
                    PopupMenuButton<VoidCallback>(
                      icon: const Icon(Icons.delete_sweep_outlined),
                      tooltip: 'Delete messages',
                      onSelected: (action) => action(),
                      itemBuilder: (_) {
                        final read = [
                          for (final message in state.messages)
                            if (message.seen) message.id,
                        ];
                        return [
                          PopupMenuItem(
                            enabled: read.isNotEmpty,
                            value: () => _deleteRead(read),
                            child: const Text('Delete read messages'),
                          ),
                          PopupMenuItem(
                            value: _empty,
                            child: const Text('Empty inbox'),
                          ),
                        ];
                      },
                    ),
                ],
                bottom:
                    state.isRefreshing
                        ? const PreferredSize(
                          preferredSize: Size.fromHeight(2),
                          child: LinearProgressIndicator(minHeight: 2),
                        )
                        : null,
              ),
      body:
          address == null
              ? EmptyStateWidget(
                icon: Icons.alternate_email,
                title: 'No active inbox',
                subtitle: 'Create a temporary address to start receiving mail.',
                actionText: 'Create an address',
                actionIcon: Icons.add,
                onAction: widget.onCreateInbox,
              )
              : _buildInbox(state, address),
    );
  }

  Widget _buildInbox(MessagesState state, String address) {
    if (state.messages.isEmpty) {
      if (state.error != null) {
        return EmptyStateWidget(
          icon: Icons.error_outline,
          title: 'Could not load messages',
          subtitle: state.error,
          actionText: 'Retry',
          onAction: () {
            ref.read(messagesProvider.notifier)
              ..clearError()
              ..loadMessages();
          },
        );
      }
      if (state.isLoading) {
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Loading messages...'),
            ],
          ),
        );
      }
    }

    final filtered = _filter(state.messages);
    final messages = _oldestFirst ? filtered.reversed.toList() : filtered;
    return Column(
      children: [
        if (state.error != null)
          ErrorBanner(
            message: state.error!,
            onDismiss: ref.read(messagesProvider.notifier).clearError,
          ),
        if (state.messages.isNotEmpty) _buildFilters(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child:
                messages.isEmpty
                    ? _buildEmpty(
                      isFiltered: state.messages.isNotEmpty,
                      address,
                    )
                    : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: messages.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (_, index) => _buildItem(messages[index]),
                    ),
          ),
        ),
        if (state.lastUpdated != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: LiveText(
              () => 'Last updated: ${formatAge(state.lastUpdated!)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search messages',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon:
                  _search.text.isEmpty
                      ? null
                      : IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        tooltip: 'Clear search',
                        onPressed: () => setState(_search.clear),
                      ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: const Text('Unread'),
                selected: _unreadOnly,
                onSelected: (value) => setState(() => _unreadOnly = value),
              ),
              FilterChip(
                label: const Text('With code'),
                selected: _codesOnly,
                onSelected: (value) => setState(() => _codesOnly = value),
              ),
              FilterChip(
                label: const Text('With files'),
                selected: _filesOnly,
                onSelected: (value) => setState(() => _filesOnly = value),
              ),
              FilterChip(
                label: const Text('Oldest first'),
                selected: _oldestFirst,
                onSelected: (value) => setState(() => _oldestFirst = value),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Scrollable, so that pull-to-refresh also works without messages.
  Widget _buildEmpty(String address, {required bool isFiltered}) {
    return LayoutBuilder(
      builder:
          (_, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: constraints.maxHeight,
              child:
                  isFiltered
                      ? const EmptyStateWidget(
                        icon: Icons.search_off,
                        title: 'No matching messages',
                      )
                      : EmptyStateWidget(
                        icon: Icons.mail_outline,
                        title: 'No messages yet',
                        subtitle: 'Mail sent to $address appears here.',
                        actionText: 'Copy address',
                        actionIcon: Icons.copy,
                        onAction:
                            () => copyText(context, address, 'Address copied'),
                      ),
            ),
          ),
    );
  }

  Widget _buildItem(Message message) {
    final colors = Theme.of(context).colorScheme;
    return Dismissible(
      key: ValueKey(message.id),
      direction:
          _selected.isEmpty
              ? DismissDirection.endToStart
              : DismissDirection.none,
      background: ColoredBox(
        color: colors.inverseSurface,
        child: Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 24),
            child: Icon(Icons.delete_outline, color: colors.onInverseSurface),
          ),
        ),
      ),
      confirmDismiss:
          (_) => confirm(
            context,
            title: 'Delete message?',
            message: message.subject,
            action: 'Delete',
          ),
      onDismissed: (_) async {
        final deleted = await ref
            .read(messagesProvider.notifier)
            .deleteMessage(message.id);
        if (!deleted && mounted) {
          showMessage(context, 'The message could not be deleted.');
        }
      },
      child: MessageListItem(
        message: message,
        isSelected: _selected.contains(message.id),
        onLongPress: () => _toggle(message.id),
        onTap:
            () =>
                _selected.isNotEmpty
                    ? _toggle(message.id)
                    : Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => MessageDetailScreen(message: message),
                      ),
                    ),
      ),
    );
  }
}
