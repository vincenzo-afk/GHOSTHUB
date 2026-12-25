import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/account_provider.dart';
import '../providers/messages_provider.dart';
import '../providers/update_provider.dart';
import 'home_screen.dart';
import 'mailbox_screen.dart';
import 'settings_screen.dart';

/// Hosts the main tabs and reacts to the app entering the background.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  late final AppLifecycleListener _lifecycle;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => ref.read(messagesProvider.notifier).setForeground(false),
      onShow: () {
        ref.read(messagesProvider.notifier).setForeground(true);
        ref.read(updateProvider.notifier).checkInBackground();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(accountProvider.notifier).loadStoredAccount();
      ref.read(updateProvider.notifier).checkInBackground();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _select(int tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(unreadCountProvider);

    Widget inboxIcon(IconData icon) => Badge.count(
          count: unread,
          isLabelVisible: unread > 0,
          child: Icon(icon),
        );

    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            HomeScreen(onOpenInbox: () => _select(1)),
            MailboxScreen(onCreateInbox: () => _select(0)),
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
