import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/phone_order.dart';
import '../providers/api_key_provider.dart';
import '../providers/phone_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/api_key_dialog.dart';
import '../widgets/ui_helpers.dart';

/// Gets a random phone number and shows the messages it receives.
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
      onHide: () => ref.read(phoneProvider.notifier).setForeground(false),
      onShow: () => ref.read(phoneProvider.notifier).setForeground(true),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _announce(PhoneState? previous, PhoneState next) {
    final waiting = {
      for (final order in previous?.orders ?? const <PhoneOrder>[])
        if (order.isWaiting) order.number,
    };
    for (final order in next.orders) {
      if (order.status != PhoneOrderStatus.received ||
          !waiting.contains(order.number)) {
        continue;
      }
      final code = order.code;
      if (code != null && ref.read(settingsProvider).autoCopyCodes) {
        copyText(context, code, 'Code $code copied');
      } else {
        showMessage(context, 'New SMS for ${order.number}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(phoneProvider, _announce);
    final state = ref.watch(phoneProvider);
    final notifier = ref.read(phoneProvider.notifier);
    final hasKey = ref.watch(apiKeyProvider(KeyedService.smsCode)) != null ||
        ref.watch(apiKeyProvider(KeyedService.smsPool)) != null;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    // Older numbers matter only for what they received.
    final orders = [
      for (final (index, order) in state.orders.indexed)
        if (index == 0 ||
            order.isWaiting ||
            order.status == PhoneOrderStatus.received)
          order,
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Phone number'),
        actions: [
          if (orders.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh',
              onPressed: state.isLoading ? null : notifier.refresh,
            ),
        ],
      ),
      body: Column(
        children: [
          if (state.error != null)
            ErrorBanner(message: state.error!, onDismiss: notifier.clearError),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final order in orders) _NumberCard(order: order),
                if (orders.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Column(
                      children: [
                        const Icon(Icons.sms_outlined, size: 64),
                        const SizedBox(height: 16),
                        Text(
                          'Get a random phone number and read its SMS here.',
                          textAlign: TextAlign.center,
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                if (hasKey)
                  FilledButton(
                    onPressed: state.isOrdering ? null : notifier.generate,
                    child: Text(
                      state.isOrdering
                          ? 'Please wait...'
                          : orders.isEmpty
                              ? 'Get a phone number'
                              : 'New phone number',
                    ),
                  )
                else
                  FilledButton(
                    onPressed: () =>
                        editApiKey(context, ref, KeyedService.smsCode),
                    child: const Text('Add your API key'),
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
  final PhoneOrder order;

  const _NumberCard({required this.order});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final code = order.code;
    final message = order.message;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 20),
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
                  order.number,
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.copy, size: 20),
                tooltip: 'Copy number',
                onPressed: () =>
                    copyText(context, order.number, '${order.number} copied'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (order.status != PhoneOrderStatus.received)
            Text(
              order.isWaiting
                  ? 'Waiting for an SMS...'
                  : 'No SMS arrived, and this number has ended.',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          if (code != null) CodeButton(code: code),
          if (message != null) ...[
            if (code != null) const SizedBox(height: 12),
            SelectableText(message),
          ],
        ],
      ),
    );
  }
}
