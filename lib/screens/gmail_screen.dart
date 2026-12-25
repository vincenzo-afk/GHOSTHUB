import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/account_provider.dart';
import '../providers/api_key_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/gmail_variations.dart';
import '../widgets/api_key_dialog.dart';
import '../widgets/ui_helpers.dart';

/// Creates temporary Gmail addresses, and spells the user's own in new ways.
class GmailScreen extends ConsumerStatefulWidget {
  const GmailScreen({super.key});

  @override
  ConsumerState<GmailScreen> createState() => _GmailScreenState();
}

class _GmailScreenState extends ConsumerState<GmailScreen> {
  final _ownAddress = TextEditingController();
  GmailStyle _style = GmailStyle.dots;
  List<String> _variations = const [];

  @override
  void dispose() {
    _ownAddress.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final notifier = ref.read(accountProvider.notifier);
    if (!await notifier.createGmail(_style) || !mounted) return;
    final address = ref.read(accountProvider).account?.address ?? '';
    if (ref.read(settingsProvider).autoCopy) {
      await copyText(context, address, 'Address copied');
    } else {
      showMessage(context, 'Created $address');
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _vary() => setState(
        () => _variations = gmailVariations(_ownAddress.text, style: _style),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final heading =
        theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700);
    final hasKey = ref.watch(apiKeyProvider(KeyedService.gmail)) != null;
    final account = ref.watch(accountProvider);
    final isOwnValid = isGmailAddress(_ownAddress.text);

    return Scaffold(
      appBar: AppBar(title: const Text('Gmail generator')),
      body: Column(
        children: [
          if (account.error != null)
            ErrorBanner(
              message: account.error!,
              onDismiss: ref.read(accountProvider.notifier).clearError,
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SegmentedButton<GmailStyle>(
                  segments: const [
                    ButtonSegment(
                      value: GmailStyle.dots,
                      label: Text('na.me@'),
                    ),
                    ButtonSegment(
                      value: GmailStyle.plus,
                      label: Text('name+tag@'),
                    ),
                  ],
                  selected: {_style},
                  showSelectedIcon: false,
                  onSelectionChanged: (styles) => setState(() {
                    _style = styles.first;
                    if (_variations.isNotEmpty) {
                      _variations =
                          gmailVariations(_ownAddress.text, style: _style);
                    }
                  }),
                ),
                const SizedBox(height: 24),
                Text('Temporary Gmail address', style: heading),
                const SizedBox(height: 8),
                Text(
                  'Read its mail in your inbox here. The address belongs to a '
                  'shared account, so never use it for anything sensitive.',
                  style: muted,
                ),
                const SizedBox(height: 12),
                if (hasKey)
                  FilledButton(
                    onPressed: account.isLoading ? null : _create,
                    child: Text(
                      account.isLoading ? 'Please wait...' : 'Create address',
                    ),
                  )
                else
                  FilledButton(
                    onPressed: () =>
                        editApiKey(context, ref, KeyedService.gmail),
                    child: const Text('Add your API key'),
                  ),
                const SizedBox(height: 32),
                Text('Variations of your own Gmail', style: heading),
                const SizedBox(height: 8),
                Text(
                  'All of them arrive in your normal Gmail inbox. Use a '
                  'different one per website to see who shares your address. '
                  'Nothing you type here leaves this device.',
                  style: muted,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _ownAddress,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  onChanged: (_) => setState(() => _variations = const []),
                  decoration: InputDecoration(
                    hintText: 'you@gmail.com',
                    errorText: _ownAddress.text.contains('@gmail.com') &&
                            !isOwnValid
                        ? 'This is not a Gmail address.'
                        : null,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: isOwnValid ? _vary : null,
                  child: Text(
                    _variations.isEmpty ? 'Show variations' : 'Show others',
                  ),
                ),
                for (final address in _variations)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(address),
                    trailing: const Icon(Icons.copy, size: 18),
                    onTap: () => copyText(context, address, 'Address copied'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
