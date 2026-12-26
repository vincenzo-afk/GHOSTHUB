import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../providers/account_provider.dart';
import '../providers/api_key_provider.dart';
import '../providers/blocked_senders_provider.dart';
import '../providers/lock_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/update_provider.dart';
import '../services/api_exception.dart';
import '../widgets/api_key_dialog.dart';
import '../widgets/ui_helpers.dart';
import '../widgets/update_card.dart';
import 'lock_screen.dart';
import 'whats_new_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final keyedServices = [
      for (final service in KeyedService.values)
        if (!service.isShared) service,
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _Heading('Appearance'),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('System')),
              ButtonSegment(value: ThemeMode.light, label: Text('White')),
              ButtonSegment(value: ThemeMode.dark, label: Text('Black')),
            ],
            selected: {settings.themeMode},
            showSelectedIcon: false,
            onSelectionChanged: (modes) => notifier.setThemeMode(modes.first),
          ),
          const SizedBox(height: 16),
          Text('Message text size: ${(settings.textScale * 100).round()}%'),
          Slider(
            value: settings.textScale,
            min: AppConfig.minTextScale,
            max: AppConfig.maxTextScale,
            divisions: 10,
            semanticFormatterCallback: (value) => '${(value * 100).round()}%',
            onChanged: notifier.setTextScale,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Open the app on'),
            trailing: DropdownButton<int>(
              value: settings.startTab,
              underline: const SizedBox.shrink(),
              items: [
                for (final (index, name) in AppConfig.tabs.indexed)
                  DropdownMenuItem(value: index, child: Text(name)),
              ],
              onChanged: (tab) => notifier.setStartTab(tab!),
            ),
          ),
          const _Heading('Inbox'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Check for mail automatically'),
            subtitle: const Text('Pauses while the app is in the background'),
            value: settings.pollingEnabled,
            onChanged: notifier.setPollingEnabled,
          ),
          if (settings.pollingEnabled)
            _IntervalSlider(
              interval: settings.pollingInterval,
              onChanged: notifier.setPollingInterval,
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Always load images'),
            subtitle: const Text(
              'Images can tell senders when you open a message',
            ),
            value: settings.loadImages,
            onChanged: notifier.setLoadImages,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Copy new addresses'),
            subtitle: const Text('Ready to paste as soon as they are created'),
            value: settings.autoCopy,
            onChanged: notifier.setAutoCopy,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Copy new codes'),
            subtitle: const Text(
              'As soon as they arrive, replacing what you copied before',
            ),
            value: settings.autoCopyCodes,
            onChanged: notifier.setAutoCopyCodes,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Delete old inboxes'),
            subtitle: const Text('Inboxes with a label are kept'),
            trailing: DropdownButton<int>(
              value: settings.autoDeleteDays,
              underline: const SizedBox.shrink(),
              items: [
                for (final days in AppConfig.autoDeleteChoices)
                  DropdownMenuItem(value: days, child: Text(_ageLabel(days))),
              ],
              onChanged: (days) => _setAutoDelete(context, notifier, days!),
            ),
          ),
          const _BlockedSendersTile(),
          const _Heading('Security'),
          const _AppLockTile(),
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hide in recent apps'),
              subtitle: const Text(
                'Shows an empty window there and blocks screenshots',
              ),
              value: settings.hideScreen,
              onChanged: notifier.setHideScreen,
            ),
          if (keyedServices.isNotEmpty) ...[
            const _Heading('API keys'),
            const Text(
              'For Gmail addresses, from your own account.',
            ),
          ],
          for (final service in keyedServices)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(service.title),
              subtitle: Text(
                ref.watch(apiKeyProvider(service)) == null
                    ? 'Not set up'
                    : 'Saved on this device',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => editApiKey(context, ref, service),
            ),
          const _Heading('Backup'),
          const _BackupButtons(),
          const _Heading('Updates'),
          const UpdateCard(),
          const _UpdateTile(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text("What's new"),
            subtitle: const Text('Changes in each version'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const WhatsNewScreen()),
            ),
          ),
          const _Heading('About'),
          const Text(
            'Ghosthub gives you temporary email addresses so you can keep '
            'your real one private. Do not use them for banking, account '
            'recovery or anything sensitive.',
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () => _reset(context, notifier),
            icon: const Icon(Icons.restore),
            label: const Text('Reset settings'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: ref.watch(
              accountProvider.select((s) => s.inboxes.isEmpty || s.isLoading),
            )
                ? null
                : () => _deleteInboxes(context, ref),
            icon: const Icon(Icons.delete_forever_outlined),
            label: const Text('Delete all inboxes'),
          ),
        ],
      ),
    );
  }

  static String _ageLabel(int days) => switch (days) {
        0 => 'Never',
        1 => 'After 1 day',
        _ => 'After $days days',
      };

  Future<void> _setAutoDelete(
    BuildContext context,
    SettingsNotifier notifier,
    int days,
  ) async {
    if (days > 0) {
      final confirmed = await confirm(
        context,
        title: 'Delete old inboxes?',
        message: 'When you open the app, inboxes without a label that are '
            'older than ${days == 1 ? '1 day' : '$days days'} are deleted for '
            'good, with all their messages. This includes the ones you '
            'already have.',
        action: 'Turn on',
      );
      if (!confirmed) return;
    }
    await notifier.setAutoDeleteDays(days);
  }

  Future<void> _deleteInboxes(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirm(
      context,
      title: 'Delete all inboxes?',
      message: 'Every address and all their messages are removed for good. '
          'Messages you saved on this device are kept.',
      action: 'Delete all',
    );
    if (!confirmed) return;
    final deleted =
        await ref.read(accountProvider.notifier).deleteAllInboxes();
    if (context.mounted) {
      showMessage(
        context,
        deleted
            ? 'All inboxes deleted'
            : 'Some inboxes could not be deleted. Try again later.',
      );
    }
  }

  Future<void> _reset(BuildContext context, SettingsNotifier notifier) async {
    final confirmed = await confirm(
      context,
      title: 'Reset settings?',
      message: 'Your inboxes and messages are kept.',
      action: 'Reset',
    );
    if (!confirmed) return;
    await notifier.resetToDefaults();
    if (context.mounted) showMessage(context, 'Settings reset');
  }
}

class _Heading extends StatelessWidget {
  final String text;

  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 12),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      );
}

class _BackupButtons extends ConsumerWidget {
  const _BackupButtons();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasInboxes =
        ref.watch(accountProvider.select((s) => s.inboxes.isNotEmpty));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Move your inboxes to another device or a new install.'),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: hasInboxes ? () => _export(context, ref) : null,
                child: const Text('Copy backup'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _import(context, ref),
                child: const Text('Restore'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirm(
      context,
      title: 'Copy backup?',
      message: 'The backup contains the passwords of your inboxes. Anyone who '
          'gets it can read them. Saved messages are not included.',
      action: 'Copy',
    );
    if (!confirmed || !context.mounted) return;
    await copyText(
      context,
      ref.read(accountProvider.notifier).exportInboxes(),
      'Backup copied. Paste it somewhere safe.',
    );
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final backup = await showDialog<String>(
      context: context,
      builder: (_) => const _RestoreDialog(),
    );
    if (backup == null) return;
    String result;
    try {
      final count =
          await ref.read(accountProvider.notifier).importInboxes(backup);
      result = switch (count) {
        0 => 'You already have these inboxes.',
        1 => '1 inbox restored',
        _ => '$count inboxes restored',
      };
    } catch (e) {
      result = describeError(e);
    }
    if (context.mounted) showMessage(context, result);
  }
}

class _RestoreDialog extends StatefulWidget {
  const _RestoreDialog();

  @override
  State<_RestoreDialog> createState() => _RestoreDialogState();
}

class _RestoreDialogState extends State<_RestoreDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Restore inboxes'),
        content: TextField(
          controller: _controller,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(hintText: 'Paste your backup here'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _controller.text),
            child: const Text('Restore'),
          ),
        ],
      );
}

class _AppLockTile extends ConsumerWidget {
  const _AppLockTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('App lock'),
        subtitle: const Text(
          'Ask for a PIN when the app opens or was away for a minute',
        ),
        value: ref.watch(lockProvider.select((lock) => lock.hasPin)),
        onChanged: (enabled) => _set(context, ref, enabled: enabled),
      );

  Future<void> _set(
    BuildContext context,
    WidgetRef ref, {
    required bool enabled,
  }) async {
    final navigator = Navigator.of(context);
    String? pin;
    if (enabled) {
      pin = await navigator.push(
        MaterialPageRoute<String>(builder: (_) => const NewPinScreen()),
      );
      if (pin == null) return;
    } else {
      final confirmed = await navigator.push(
        MaterialPageRoute<bool>(builder: (_) => const ConfirmPinScreen()),
      );
      if (confirmed != true) return;
    }
    String result;
    try {
      await ref.read(lockProvider.notifier).setPin(pin);
      result = enabled ? 'App lock is on' : 'App lock is off';
    } catch (_) {
      result = 'This could not be saved on this device.';
    }
    if (context.mounted) showMessage(context, result);
  }
}

class _BlockedSendersTile extends ConsumerWidget {
  const _BlockedSendersTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(blockedSendersProvider.select((s) => s.length));
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Blocked senders'),
      subtitle: Text(count == 0 ? 'None' : '$count hidden from your inboxes'),
      trailing: count == 0 ? null : const Icon(Icons.chevron_right),
      onTap: count == 0 ? null : () => _show(context),
    );
  }

  void _show(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Consumer(
          builder: (_, ref, __) => ListView(
            shrinkWrap: true,
            children: [
              for (final address in ref.watch(blockedSendersProvider))
                ListTile(
                  title: Text(address),
                  trailing: TextButton(
                    onPressed: () => ref
                        .read(blockedSendersProvider.notifier)
                        .unblock(address),
                    child: const Text('Unblock'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpdateTile extends ConsumerWidget {
  const _UpdateTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider).valueOrNull;
    final state = ref.watch(updateProvider);
    final status = switch (state.status) {
      UpdateStatus.checking => 'Checking...',
      UpdateStatus.upToDate => 'You have the latest version',
      // The update card already shows errors about a known update.
      UpdateStatus.failed when state.update == null => state.error!,
      _ => null,
    };
    final isBusy = state.status == UpdateStatus.checking ||
        state.status == UpdateStatus.downloading;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(version == null ? 'Version' : 'Version $version'),
      subtitle: status == null ? null : Text(status),
      trailing: TextButton(
        onPressed:
            isBusy ? null : () => ref.read(updateProvider.notifier).check(),
        child: const Text('Check for updates'),
      ),
    );
  }
}

class _IntervalSlider extends StatefulWidget {
  final int interval;
  final ValueChanged<int> onChanged;

  const _IntervalSlider({required this.interval, required this.onChanged});

  @override
  State<_IntervalSlider> createState() => _IntervalSliderState();
}

class _IntervalSliderState extends State<_IntervalSlider> {
  /// Position while dragging; the setting changes when the drag ends.
  double? _dragged;

  @override
  Widget build(BuildContext context) {
    final value = _dragged ?? widget.interval.toDouble();
    final seconds = value.round();
    final label = seconds < 60
        ? '$seconds seconds'
        : seconds % 60 == 0
            ? '${seconds ~/ 60} min'
            : '${seconds ~/ 60} min ${seconds % 60} s';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Every $label'),
        Slider(
          value: value,
          min: AppConfig.minPollingInterval.toDouble(),
          max: AppConfig.maxPollingInterval.toDouble(),
          divisions:
              (AppConfig.maxPollingInterval - AppConfig.minPollingInterval) ~/ 5,
          semanticFormatterCallback: (value) => '${value.round()} seconds',
          onChanged: (value) => setState(() => _dragged = value),
          onChangeEnd: (value) {
            setState(() => _dragged = null);
            widget.onChanged(value.round());
          },
        ),
      ],
    );
  }
}
