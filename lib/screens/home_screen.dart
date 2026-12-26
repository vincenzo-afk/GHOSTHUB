import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../models/mail_session.dart';
import '../providers/account_provider.dart';
import '../providers/messages_provider.dart';
import '../providers/other_inboxes_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/ui_helpers.dart';
import 'codes_screen.dart';
import 'gmail_screen.dart';
import 'sign_up_screen.dart';
import '../widgets/update_card.dart';

class HomeScreen extends ConsumerWidget {
  final VoidCallback onOpenInbox;

  const HomeScreen({super.key, required this.onOpenInbox});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(accountProvider);
    if (state.isRestoring) {
      // Avoids flashing the welcome screen before saved inboxes appear.
      return Scaffold(appBar: AppBar(title: const Text('Ghosthub')));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Ghosthub')),
      body: Column(
        children: [
          if (state.error != null)
            ErrorBanner(
              message: state.error!,
              onDismiss: ref.read(accountProvider.notifier).clearError,
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const UpdateCard(),
                if (state.account == null)
                  const _Welcome()
                else ...[
                  _AddressCard(onOpenInbox: onOpenInbox),
                  const SizedBox(height: 24),
                  const _InboxList(),
                ],
                const SizedBox(height: 24),
                const _CreateButtons(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Icon(
            Icons.mark_email_unread_outlined,
            size: 72,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 24),
          Text(
            'Welcome to Ghosthub',
            style: theme.textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            'Get a temporary email address and keep your real one private.',
            style: theme.textTheme.bodyLarge
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _AddressCard extends ConsumerWidget {
  final VoidCallback onOpenInbox;

  const _AddressCard({required this.onOpenInbox});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(accountProvider);
    final unread = ref.watch(unreadCountProvider);
    final codeMessage = ref.watch(recentCodeProvider);
    final address = state.account!.address;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outline),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  (state.activeInbox?.label ?? '').isEmpty
                      ? 'Your temporary address'
                      : state.activeInbox!.label,
                  style: muted,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.qr_code, size: 18),
                tooltip: 'Show QR code',
                onPressed: () => _showQr(context, address),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 18),
                tooltip: 'Label this inbox',
                onPressed: () => _rename(context, ref),
              ),
            ],
          ),
          SelectableText(
            address,
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (state.activeInbox?.isShortLived ?? false) ...[
            const SizedBox(height: 8),
            Text(
              'Messages in this inbox are kept for 1 hour. '
              'Anyone who knows the address can read them.',
              style: muted,
            ),
          ],
          if (state.activeInbox?.isGmail ?? false) ...[
            const SizedBox(height: 8),
            Text(
              'Refresh the inbox to check for mail. The number of checks per '
              'day is limited. Others may be able to read this inbox.',
              style: muted,
            ),
          ],
          if (codeMessage != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Code from ${codeMessage.senderName}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                CodeButton(code: codeMessage.verificationCode!),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => copyText(context, address, 'Address copied'),
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copy'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _share(context, address),
                  icon: const Icon(Icons.share, size: 18),
                  label: const Text('Share'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onOpenInbox,
            icon: const Icon(Icons.inbox_outlined, size: 18),
            label: Text(unread == 0 ? 'Open inbox' : 'Open inbox ($unread new)'),
          ),
          TextButton.icon(
            onPressed: state.isLoading ? null : () => _delete(context, ref),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('Delete this inbox'),
          ),
        ],
      ),
    );
  }

  Future<void> _share(BuildContext context, String address) async {
    final box = context.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: address,
          // iPads anchor the share sheet to this rectangle.
          sharePositionOrigin:
              box == null ? null : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (context.mounted) await copyText(context, address, 'Address copied');
    }
  }

  void _showQr(BuildContext context, String address) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Scan to use elsewhere'),
        content: SizedBox(
          width: 240,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Scanners expect dark modules on white, also in dark mode.
              QrImageView(
                data: address,
                size: 220,
                backgroundColor: Colors.white,
                semanticsLabel: 'QR code for $address',
              ),
              const SizedBox(height: 12),
              Text(address, textAlign: TextAlign.center),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final inbox = ref.read(accountProvider).activeInbox;
    if (inbox != null) await _labelInbox(context, ref, inbox);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirm(
      context,
      title: 'Delete inbox?',
      message: 'The address and all its messages are removed for good.',
      action: 'Delete',
    );
    if (confirmed) await ref.read(accountProvider.notifier).deleteAccount();
  }
}

Future<void> _labelInbox(
  BuildContext context,
  WidgetRef ref,
  MailSession inbox,
) async {
  final label = await showDialog<String>(
    context: context,
    builder: (_) => _LabelDialog(initial: inbox.label),
  );
  if (label != null) {
    await ref.read(accountProvider.notifier).renameInbox(inbox.id, label);
  }
}

enum _InboxAction { copy, label, delete }

/// Switches between saved inboxes; hidden while there is only one.
class _InboxList extends ConsumerWidget {
  const _InboxList();

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    MailSession inbox,
    _InboxAction action,
  ) async {
    switch (action) {
      case _InboxAction.copy:
        await copyText(context, inbox.address, 'Address copied');
      case _InboxAction.label:
        await _labelInbox(context, ref, inbox);
      case _InboxAction.delete:
        final confirmed = await confirm(
          context,
          title: 'Delete inbox?',
          message: '${inbox.address} and all its messages are removed for '
              'good.',
          action: 'Delete',
        );
        if (confirmed) {
          await ref.read(accountProvider.notifier).deleteInbox(inbox);
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(accountProvider);
    if (state.inboxes.length < 2) return const SizedBox.shrink();
    final unread = ref.watch(otherInboxesProvider);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'My inboxes',
          style:
              theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        for (final MailSession inbox in state.inboxes)
          ListTile(
            contentPadding: EdgeInsets.zero,
            selected: inbox.id == state.account?.id,
            leading: Icon(
              inbox.id == state.account?.id
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
            ),
            title: Text(
              inbox.label.isEmpty ? inbox.address : inbox.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: inbox.label.isEmpty
                ? null
                : Text(
                    inbox.address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if ((unread[inbox.id] ?? 0) > 0)
                  Text(
                    '${unread[inbox.id]} new',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                PopupMenuButton<_InboxAction>(
                  tooltip: 'Options for ${inbox.address}',
                  onSelected: (action) => _onAction(context, ref, inbox, action),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: _InboxAction.copy,
                      child: Text('Copy address'),
                    ),
                    PopupMenuItem(
                      value: _InboxAction.label,
                      child: Text('Change label'),
                    ),
                    PopupMenuItem(
                      value: _InboxAction.delete,
                      child: Text('Delete inbox'),
                    ),
                  ],
                ),
              ],
            ),
            onTap: () =>
                ref.read(accountProvider.notifier).selectInbox(inbox.id),
          ),
      ],
    );
  }
}

class _CreateButtons extends ConsumerWidget {
  const _CreateButtons();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoading = ref.watch(accountProvider.select((s) => s.isLoading));
    final hasInbox =
        ref.watch(accountProvider.select((s) => s.account != null));

    Future<void> createInbox({String? username}) async {
      final created = await ref
          .read(accountProvider.notifier)
          .createAccount(username: username);
      if (!created || !context.mounted || !ref.read(settingsProvider).autoCopy) {
        return;
      }
      final address = ref.read(accountProvider).account?.address;
      if (address != null) await copyText(context, address, 'Address copied');
    }

    final create = isLoading ? null : createInbox;
    final icon = isLoading
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.add, size: 18);
    final label = Text(
      isLoading
          ? 'Please wait...'
          : hasInbox
              ? 'New random address'
              : 'Generate Email',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasInbox)
          OutlinedButton.icon(onPressed: create, icon: icon, label: label)
        else
          FilledButton.icon(onPressed: create, icon: icon, label: label),
        const SizedBox(height: 8),
        TextButton(
          onPressed: isLoading
              ? null
              : () async {
                  final name = await showDialog<String>(
                    context: context,
                    builder: (_) => const _UsernameDialog(),
                  );
                  if (name != null) await createInbox(username: name);
                },
          child: const Text('Choose my own name'),
        ),
        TextButton(
          onPressed: isLoading
              ? null
              : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const GmailScreen(),
                    ),
                  ),
          child: const Text('Gmail generator'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const CodesScreen()),
          ),
          child: const Text('My codes'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SignUpScreen()),
          ),
          child: const Text('Sign-up details'),
        ),
        TextButton(
          onPressed: () => copyText(
            context,
            ref.read(apiClientProvider).generateRandomPassword(),
            'Strong password copied. Save it before you copy anything else.',
          ),
          child: const Text('Copy a strong password'),
        ),
      ],
    );
  }
}

class _LabelDialog extends StatefulWidget {
  final String initial;

  const _LabelDialog({required this.initial});

  @override
  State<_LabelDialog> createState() => _LabelDialogState();
}

class _LabelDialogState extends State<_LabelDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _controller.text);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Label this inbox'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 30,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'What is it for?'),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}

class _UsernameDialog extends StatefulWidget {
  const _UsernameDialog();

  @override
  State<_UsernameDialog> createState() => _UsernameDialogState();
}

class _UsernameDialogState extends State<_UsernameDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.pop(context, _controller.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Choose a name'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          autocorrect: false,
          maxLength: 24,
          inputFormatters: [
            TextInputFormatter.withFunction(
              (_, value) => value.copyWith(text: value.text.toLowerCase()),
            ),
            FilteringTextInputFormatter.allow(RegExp('[a-z0-9]')),
          ],
          decoration: const InputDecoration(
            hintText: 'letters and numbers',
            helperText: 'Hard-to-guess names are more private.',
          ),
          validator: (value) =>
              (value?.length ?? 0) < 5 ? 'Use at least 5 characters.' : null,
          onFieldSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Create')),
      ],
    );
  }
}
