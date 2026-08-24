import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';
import '../providers/messages_provider.dart';
import '../providers/account_provider.dart';
import '../widgets/message_list_item.dart';
import '../widgets/error_widget.dart';
import '../widgets/empty_state_widget.dart';
import 'message_detail_screen.dart';

class MailboxScreen extends ConsumerStatefulWidget {
  const MailboxScreen({super.key});

  @override
  ConsumerState<MailboxScreen> createState() => _MailboxScreenState();
}

class _MailboxScreenState extends ConsumerState<MailboxScreen> {
  final RefreshController _refreshController =
      RefreshController();

  @override
  void initState() {
    super.initState();
    // Load messages on screen initialization
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final messagesState = ref.read(messagesProvider);
      if (messagesState.messages.isEmpty &&
          messagesState.lastUpdated == null &&
          messagesState.error == null) {
        ref.read(messagesProvider.notifier).loadMessages();
      }
    });
  }

  @override
  void dispose() {
    _refreshController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messagesState = ref.watch(messagesProvider);
    final accountState = ref.watch(accountProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mailbox'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: messagesState.isRefreshing ? null : _refreshFromAction,
          ),
        ],
      ),
      body: _buildBody(messagesState, accountState),
    );
  }

  Widget _buildBody(MessagesState messagesState, AccountState accountState) {
    // Show error if no account is available
    if (accountState.account == null) {
      return CustomErrorWidget(
        message: 'No active email account found',
        actionText: 'Go Back',
        actionIcon: Icons.arrow_back,
        onAction: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        },
      );
    }

    // Show error state
    if (messagesState.error != null && messagesState.messages.isEmpty) {
      return CustomErrorWidget(
        message: messagesState.error!,
        actionText: 'Retry',
        onAction: () {
          ref.read(messagesProvider.notifier).clearError();
          ref.read(messagesProvider.notifier).loadMessages();
        },
      );
    }

    // Show loading state on initial load
    if (messagesState.isLoading && messagesState.messages.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading messages...'),
          ],
        ),
      );
    }

    // Show empty state
    if (messagesState.messages.isEmpty) {
      return Column(
        children: [
          Expanded(
            child: EmptyStateWidget(
              icon: Icons.mail_outline,
              title: 'No messages yet',
              subtitle:
                  'Your inbox is empty. Messages will appear here when they arrive.',
              actionText: 'Refresh',
              onAction: _refreshFromAction,
            ),
          ),
          if (messagesState.lastUpdated != null)
            _buildLastUpdated(messagesState.lastUpdated!),
        ],
      );
    }

    // Show messages list
    return Column(
      children: [
        // Error banner (if error exists but we have cached messages)
        if (messagesState.error != null)
          Container(
            width: double.infinity,
            color: Colors.red.shade50,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Icon(Icons.error_outline, color: Colors.red.shade700, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    messagesState.error!,
                    style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    ref.read(messagesProvider.notifier).clearError();
                  },
                  child: const Text('Dismiss', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),

        // Messages list
        Expanded(
          child: SmartRefresher(
            controller: _refreshController,
            onRefresh: _onRefresh,
            header: const WaterDropHeader(),
            child: ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: messagesState.messages.length,
              itemBuilder: (context, index) {
                final message = messagesState.messages[index];
                return MessageListItem(
                  message: message,
                  onTap: () => _navigateToMessageDetail(message.id),
                );
              },
            ),
          ),
        ),

        // Last updated indicator
        if (messagesState.lastUpdated != null)
          _buildLastUpdated(messagesState.lastUpdated!),
      ],
    );
  }

  Future<void> _onRefresh() async {
    try {
      await ref.read(messagesProvider.notifier).refresh();
      _refreshController.refreshCompleted();
    } catch (_) {
      _refreshController.refreshFailed();
    }
  }

  Future<void> _refreshFromAction() async {
    try {
      await ref.read(messagesProvider.notifier).refresh();
    } catch (_) {
      // The provider exposes the error banner; no refresher is attached here.
    }
  }

  Widget _buildLastUpdated(DateTime lastUpdated) {
    return Container(
      padding: const EdgeInsets.all(8),
      child: Text(
        'Last updated: ${_formatLastUpdated(lastUpdated)}',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6),
            ),
      ),
    );
  }

  void _navigateToMessageDetail(String messageId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => MessageDetailScreen(messageId: messageId),
      ),
    );
  }

  String _formatLastUpdated(DateTime lastUpdated) {
    final now = DateTime.now();
    final difference = now.difference(lastUpdated);

    if (difference.inSeconds < 30) {
      return 'Just now';
    } else if (difference.inMinutes < 1) {
      return '${difference.inSeconds}s ago';
    } else if (difference.inHours < 1) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inDays < 1) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }
}
