import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/free_number_provider.dart';
import '../providers/messages_provider.dart';
import '../providers/saved_messages_provider.dart';
import '../widgets/empty_state_widget.dart';
import '../widgets/ui_helpers.dart';

typedef ReceivedCode = ({String code, String source, DateTime? date});

/// Every verification code the app has at hand, newest first.
final receivedCodesProvider = Provider<List<ReceivedCode>>((ref) {
  final messages = {
    // A saved copy of a message in the open inbox is listed once.
    for (final message in [
      ...ref.watch(messagesProvider.select((state) => state.messages)),
      ...ref.watch(savedMessagesProvider),
    ])
      message.key: message,
  };
  final numbers =
      ref.watch(freeNumberProvider.select((state) => state.numbers));
  final oldest = DateTime.fromMillisecondsSinceEpoch(0);
  return [
    for (final message in messages.values)
      if (message.verificationCode case final code?)
        (code: code, source: message.senderName, date: message.createdAt),
    for (final number in numbers)
      for (final sms in number.messages)
        if (sms.code case final code?)
          (
            code: code,
            source: sms.sender.isEmpty
                ? number.fullNumber
                : '${sms.sender} to ${number.fullNumber}',
            date: sms.createdAt,
          ),
  ]..sort((a, b) => (b.date ?? oldest).compareTo(a.date ?? oldest));
});

/// Lists the codes from mail and SMS in one place.
class CodesScreen extends ConsumerWidget {
  const CodesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final codes = ref.watch(receivedCodesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('My codes')),
      body: codes.isEmpty
          ? const EmptyStateWidget(
              icon: Icons.password,
              title: 'No codes yet',
              subtitle: 'Codes from the open inbox, your saved messages and '
                  'your phone numbers appear here.',
            )
          : ListView.separated(
              itemCount: codes.length,
              separatorBuilder: (_, __) => const Divider(),
              itemBuilder: (_, index) {
                final (:code, :source, :date) = codes[index];
                return ListTile(
                  title: Text(
                    source,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: date == null ? null : LiveText(() => formatAge(date)),
                  trailing: CodeButton(code: code),
                );
              },
            ),
    );
  }
}
