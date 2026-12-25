import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/saved_messages_provider.dart';
import '../widgets/empty_state_widget.dart';
import '../widgets/message_list_item.dart';
import 'message_detail_screen.dart';

class SavedMessagesScreen extends ConsumerWidget {
  const SavedMessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = ref.watch(savedMessagesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Saved messages')),
      body: messages.isEmpty
          ? const EmptyStateWidget(
              icon: Icons.bookmark_border,
              title: 'No saved messages',
              subtitle: 'Open a message and tap the bookmark to keep it on '
                  'this device, even after its inbox is gone.',
            )
          : ListView.separated(
              itemCount: messages.length,
              separatorBuilder: (_, __) => const Divider(),
              itemBuilder: (_, index) => MessageListItem(
                message: messages[index].withSeen(true),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MessageDetailScreen(
                      message: messages[index],
                      isSavedCopy: true,
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
