import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/message.dart';
import '../providers/account_provider.dart';
import '../providers/messages_provider.dart';
import '../providers/other_inboxes_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/update_provider.dart';
import '../widgets/ui_helpers.dart';
import 'home_screen.dart';
import 'mailbox_screen.dart';
import 'message_detail_screen.dart';
import 'phone_screen.dart';
import 'settings_screen.dart';

/// Hosts the main tabs and reacts to the app entering the background.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  late final AppLifecycleListener _lifecycle;
  final _mailbox = GlobalKey<MailboxScreenState>();
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        ref.read(messagesProvider.notifier).setForeground(false);
        ref.read(otherInboxesProvider.notifier).setForeground(false);
      },
      onShow: () {
        ref.read(messagesProvider.notifier).setForeground(true);
        ref.read(otherInboxesProvider.notifier).setForeground(true);
        ref.read(updateProvider.notifier).checkInBackground();
        _deleteOldInboxes();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(accountProvider.notifier)
          .loadStoredAccount()
          .then((_) => _deleteOldInboxes());
      ref.read(updateProvider.notifier).checkInBackground();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _deleteOldInboxes() async {
    if (!mounted) return;
    final count = await ref.read(accountProvider.notifier).deleteOldInboxes();
    if (count == 0 || !mounted) return;
    showMessage(
      context,
      count == 1 ? '1 old inbox deleted' : '$count old inboxes deleted',
    );
  }

  void _select(int tab) => setState(() => _tab = tab);

  void _announce(List<Message> arrivals) {
    final newest = arrivals.first;
    final code = ref.read(settingsProvider).autoCopyCodes
        ? arrivals
            .map((message) => message.verificationCode)
            .nonNulls
            .firstOrNull
        : null;
    if (code != null) Clipboard.setData(ClipboardData(text: code));
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            code != null
                ? 'Code $code copied'
                : arrivals.length == 1
                ? '${newest.senderName}: ${newest.subject}'
                : '${arrivals.length} new messages',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () {
              if (!mounted) return;
              final navigator = Navigator.of(context)
                ..popUntil((route) => route.isFirst);
              _select(1);
              if (arrivals.length == 1) {
                navigator.push(
                  MaterialPageRoute<void>(
                    builder: (_) => MessageDetailScreen(message: newest),
                  ),
                );
              }
            },
          ),
        ),
      );
  }

  /// Announces new mail in an inbox that is not open.
  void _announceOther(String inboxId) {
    final inbox = ref
        .read(accountProvider)
        .inboxes
        .where((inbox) => inbox.id == inboxId)
        .firstOrNull;
    if (inbox == null) return;
    final name = inbox.label.isEmpty ? inbox.address : inbox.label;
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'New mail in $name',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () {
              if (!mounted) return;
              Navigator.of(context).popUntil((route) => route.isFirst);
              ref.read(accountProvider.notifier).selectInbox(inboxId);
              _select(1);
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(unreadCountProvider);
    ref.listen(otherInboxesProvider, (previous, next) {
      for (final MapEntry(key: id, value: count) in next.entries) {
        // The first check of an inbox only shows what was already there.
        final known = previous?[id];
        if (known != null && count > known) _announceOther(id);
      }
    });
    ref.listen(messagesProvider, (previous, next) {
      final arrivals = newArrivals(previous, next);
      if (arrivals.isNotEmpty) _announce(arrivals);
    });

    Widget inboxIcon(IconData icon) => Badge.count(
      count: unread,
      isLabelVisible: unread > 0,
      child: Icon(icon),
    );

    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Back leaves the selection in the inbox before it leaves the inbox.
        if (_tab == 1 && (_mailbox.currentState?.clearSelection() ?? false)) {
          return;
        }
        _select(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            HomeScreen(onOpenInbox: () => _select(1)),
            MailboxScreen(key: _mailbox, onCreateInbox: () => _select(0)),
            const PhoneScreen(),
            const SettingsScreen(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _select,
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.alternate_email),
              label: 'Address',
            ),
            NavigationDestination(
              icon: inboxIcon(Icons.inbox_outlined),
              selectedIcon: inboxIcon(Icons.inbox),
              label: 'Inbox',
            ),
            const NavigationDestination(
              icon: Icon(Icons.sms_outlined),
              selectedIcon: Icon(Icons.sms),
              label: 'Phone',
            ),
            const NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
