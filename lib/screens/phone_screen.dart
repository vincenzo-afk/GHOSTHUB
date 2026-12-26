import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/free_number.dart';
import '../models/phone_order.dart';
import '../providers/api_key_provider.dart';
import '../providers/free_number_provider.dart';
import '../providers/phone_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/ui_helpers.dart';

/// Gets random phone numbers and shows the messages each of them receives.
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
      onHide: () => _setForeground(false),
      onShow: () => _setForeground(true),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _setForeground(bool inForeground) {
    ref.read(phoneProvider.notifier).setForeground(inForeground);
    ref.read(freeNumberProvider.notifier).setForeground(inForeground);
  }

  void _announceSms(String number, String? code) {
    if (code != null && ref.read(settingsProvider).autoCopyCodes) {
      copyText(context, code, 'Code $code copied');
    } else {
      showMessage(context, 'New SMS for $number');
    }
  }

  void _onPrivate(PhoneState? previous, PhoneState next) {
    final waiting = {
      for (final order in previous?.orders ?? const <PhoneOrder>[])
        if (order.isWaiting) order.number,
    };
    for (final order in next.orders) {
      if (order.status == PhoneOrderStatus.received &&
          waiting.contains(order.number)) {
        _announceSms(order.number, order.code);
      }
    }
  }

  void _onFree(FreeNumberState? previous, FreeNumberState next) {
    final known = {
      for (final number in previous?.numbers ?? const <FreeNumber>[])
        number.fullNumber: number.messages.firstOrNull?.id ?? 0,
    };
    for (final number in next.numbers) {
      final newest = number.messages.firstOrNull;
      final last = known[number.fullNumber];
      if (newest != null && last != null && newest.id > last) {
        _announceSms(number.fullNumber, newest.code);
      }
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
    ref
      ..listen(phoneProvider, _onPrivate)
      ..listen(freeNumberProvider, _onFree);
    final free = ref.watch(freeNumberProvider);
    final freeNotifier = ref.read(freeNumberProvider.notifier);
    final private = ref.watch(phoneProvider);
    final privateNotifier = ref.read(phoneProvider.notifier);
    final hasPrivate = ref.watch(apiKeyProvider(KeyedService.smsCode)) != null ||
        ref.watch(apiKeyProvider(KeyedService.smsPool)) != null;
    final theme = Theme.of(context);

    // Older numbers matter only for what they received.
    final orders = [
      for (final (index, order) in private.orders.indexed)
        if (index == 0 ||
            order.isWaiting ||
            order.status == PhoneOrderStatus.received)
          order,
    ];
    final hasNumbers = orders.isNotEmpty || free.numbers.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Phone numbers'),
        actions: [
          if (hasNumbers)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh',
              onPressed: () {
                freeNotifier.refresh();
                privateNotifier.refresh();
              },
            ),
        ],
      ),
      body: Column(
        children: [
          if (free.error != null)
            ErrorBanner(
              message: free.error!,
              onDismiss: freeNotifier.clearError,
            ),
          if (private.error != null)
            ErrorBanner(
              message: private.error!,
              onDismiss: privateNotifier.clearError,
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FilledButton(
                  onPressed: free.isSearching ? null : freeNotifier.take,
                  child: Text(
                    free.isSearching ? 'Please wait...' : 'Get a free number',
                  ),
                ),
                if (hasPrivate) ...[
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed:
                        private.isOrdering ? null : privateNotifier.generate,
                    child: Text(
                      private.isOrdering
                          ? 'Please wait...'
                          : 'Get a private number',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Anyone can read the SMS of a free number. Do not use one '
                  'for anything important.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                for (final number in free.numbers)
                  _NumberCard(
                    number: number.fullNumber,
                    kind: 'Free',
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
                for (final order in orders)
                  _NumberCard(
                    number: order.number,
                    kind: 'Private',
                    status: order.isWaiting
                        ? 'Waiting for an SMS...'
                        : order.status == PhoneOrderStatus.received
                            ? null
                            : 'No SMS arrived, and this number has ended.',
                    messages: [
                      if (order.status == PhoneOrderStatus.received)
                        _Sms(text: order.message ?? '', code: order.code),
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
  final String kind;
  final String? status;
  final List<_Sms> messages;
  final VoidCallback? onRemove;

  const _NumberCard({
    required this.number,
    required this.kind,
    required this.status,
    required this.messages,
    this.onRemove,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                    SelectableText(
                      number,
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.copy, size: 20),
                tooltip: 'Copy number',
                onPressed: () => copyText(context, number, '$number copied'),
              ),
              if (onRemove != null)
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

  const _Sms({required this.text, this.code, this.sender = '', this.date});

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
