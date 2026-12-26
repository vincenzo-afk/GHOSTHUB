import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/free_number.dart';
import '../providers/free_number_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/ui_helpers.dart';

/// Gets random free phone numbers and shows the messages each of them receives.
class PhoneScreen extends ConsumerStatefulWidget {
  const PhoneScreen({super.key});

  @override
  ConsumerState<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends ConsumerState<PhoneScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => ref.read(freeNumberProvider.notifier).setForeground(false),
      onShow: () => ref.read(freeNumberProvider.notifier).setForeground(true),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _announce(FreeNumberState? previous, FreeNumberState next) {
    final arrivals = newFreeSms(previous, next);
    if (arrivals.isEmpty) return;
    final (number, sms) = arrivals.first;
    if (sms.code != null && ref.read(settingsProvider).autoCopyCodes) {
      copyText(context, sms.code!, 'Code ${sms.code} copied');
    } else {
      showMessage(context, 'New SMS for ${number.fullNumber}');
    }
  }

  Future<void> _remove(FreeNumber number) async {
    final confirmed = await confirm(
      context,
      title: 'Remove this number?',
      message: '${number.fullNumber} and its messages disappear from the app.',
      action: 'Remove',
    );
    if (confirmed && mounted) {
      await ref.read(freeNumberProvider.notifier).remove(number);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(freeNumberProvider, _announce);
    final state = ref.watch(freeNumberProvider);
    final notifier = ref.read(freeNumberProvider.notifier);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Phone numbers'),
        actions: [
          if (state.numbers.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh',
              onPressed: notifier.refresh,
            ),
        ],
      ),
      body: Column(
        children: [
          if (state.error != null)
            ErrorBanner(
              message: state.error!,
              onDismiss: notifier.clearError,
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FilledButton(
                  onPressed: state.isSearching ? null : notifier.take,
                  child: Text(
                    state.isSearching ? 'Please wait...' : 'Get a free number',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Anyone can read the SMS of these numbers. Do not use them '
                  'for anything important.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                for (final number in state.numbers)
                  _NumberCard(
                    number: number.fullNumber,
                    onRemove: () => _remove(number),
                    status: number.isGone
                        ? 'This number is no longer available.'
                        : number.messages.isEmpty
                            ? 'Waiting for an SMS...'
                            : null,
                    messages: [
                      for (final sms in number.messages)
                        _Sms(
                          text: sms.text,
                          code: sms.code,
                          sender: sms.sender,
                          date: sms.createdAt,
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A number with its inbox.
class _NumberCard extends StatelessWidget {
  final String number;
  final String? status;
  final List<_Sms> messages;
  final VoidCallback onRemove;

  const _NumberCard({
    required this.number,
    required this.status,
    required this.messages,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 20),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outline),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  number,
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.copy, size: 20),
                tooltip: 'Copy number',
                onPressed: () => copyText(context, number, '$number copied'),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                tooltip: 'Remove number',
                onPressed: onRemove,
              ),
            ],
          ),
          if (status != null) ...[
            const SizedBox(height: 8),
            Text(
              status!,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ],
          for (final (index, message) in messages.indexed) ...[
            if (index > 0)
              const Padding(
                padding: EdgeInsets.only(top: 16, right: 12),
                child: Divider(),
              ),
            const SizedBox(height: 12),
            message,
          ],
        ],
      ),
    );
  }
}

/// One text message in the inbox of a number.
class _Sms extends StatelessWidget {
  final String text;
  final String? code;
  final String sender;
  final DateTime? date;

  const _Sms({
    required this.text,
    required this.code,
    required this.sender,
    required this.date,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = this.date;
    final style = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (sender.isNotEmpty || date != null) ...[
          Row(
            children: [
              Expanded(child: Text(sender, style: style)),
              if (date != null)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: LiveText(() => formatAge(date), style: style),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (code != null) ...[
          CodeButton(code: code!),
          if (text.isNotEmpty) const SizedBox(height: 8),
        ],
        if (text.isNotEmpty) SelectableText(text),
      ],
    );
  }
}
