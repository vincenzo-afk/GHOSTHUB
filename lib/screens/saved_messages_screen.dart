import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/message.dart';
import '../providers/saved_messages_provider.dart';
import '../services/api_exception.dart';
import '../widgets/empty_state_widget.dart';
import '../widgets/message_list_item.dart';
import '../widgets/ui_helpers.dart';
import 'message_detail_screen.dart';

class SavedMessagesScreen extends ConsumerStatefulWidget {
  const SavedMessagesScreen({super.key});

  @override
  ConsumerState<SavedMessagesScreen> createState() =>
      _SavedMessagesScreenState();
}

class _SavedMessagesScreenState extends ConsumerState<SavedMessagesScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _remove(Message message) async {
    final notifier = ref.read(savedMessagesProvider.notifier);
    final index = ref
        .read(savedMessagesProvider)
        .indexWhere((saved) => saved.key == message.key);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await notifier.remove(message);
    } catch (e) {
      if (mounted) showMessage(context, describeError(e));
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Removed from saved messages'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              try {
                await notifier.save(message, index: index);
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(content: Text(describeError(e))),
                );
              }
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(savedMessagesProvider);
    final query = _search.text.trim().toLowerCase();
    final messages = [
      for (final message in saved)
        if (query.isEmpty || message.matches(query)) message,
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Saved messages')),
      body: saved.isEmpty && query.isEmpty
          ? const EmptyStateWidget(
              icon: Icons.bookmark_border,
              title: 'No saved messages',
              subtitle: 'Open a message and tap the bookmark to keep it on '
                  'this device, even after its inbox is gone.',
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search saved messages',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close, size: 20),
                              tooltip: 'Clear search',
                              onPressed: () => setState(_search.clear),
                            ),
                    ),
                  ),
                ),
                Expanded(
                  child: messages.isEmpty
                      ? const EmptyStateWidget(
                          icon: Icons.search_off,
                          title: 'No matching messages',
                        )
                      : ListView.separated(
                          itemCount: messages.length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (_, index) => _buildItem(messages[index]),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildItem(Message message) {
    final colors = Theme.of(context).colorScheme;
    return Dismissible(
      key: ValueKey(message.key),
      direction: DismissDirection.endToStart,
      background: ColoredBox(
        color: colors.inverseSurface,
        child: Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 24),
            child: Icon(
              Icons.bookmark_remove_outlined,
              color: colors.onInverseSurface,
            ),
          ),
        ),
      ),
      onDismissed: (_) => _remove(message),
      child: MessageListItem(
        message: message.withSeen(true),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                MessageDetailScreen(message: message, isSavedCopy: true),
          ),
        ),
      ),
    );
  }
}
