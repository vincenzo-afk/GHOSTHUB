import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:clipboard/clipboard.dart';
import 'package:intl/intl.dart';
import '../providers/messages_provider.dart';
import '../models/message.dart';
import '../services/api_client.dart';

class MessageDetailScreen extends ConsumerStatefulWidget {
  final String messageId;

  const MessageDetailScreen({super.key, required this.messageId});

  @override
  ConsumerState<MessageDetailScreen> createState() =>
      _MessageDetailScreenState();
}

class _MessageDetailScreenState extends ConsumerState<MessageDetailScreen> {
  bool _isLoading = true;
  Message? _message;
  bool _showHeaders = false;
  bool _showHtml = true;

  @override
  void initState() {
    super.initState();
    _loadMessage();
  }

  Future<void> _loadMessage() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _message = null; // Reset message while loading
    });

    try {
      // First try to get the message from the provider's state
      final messageState = ref.read(messagesProvider);
      final cachedMessage = messageState.messages.firstWhere(
        (m) => m.id == widget.messageId,
        orElse: () => throw const ApiException('Message not in cache'),
      );

      // Set cached message immediately while we load fresh data
      setState(() {
        _message = cachedMessage;
      });

      // Try to get fresh message data
      final freshMessage = await ref
          .read(messagesProvider.notifier)
          .getMessage(widget.messageId);

      if (!mounted) return;

      if (freshMessage != null) {
        setState(() {
          _message = freshMessage;
          _isLoading = false;
        });

        // Mark as seen if not already
        if (!freshMessage.seen) {
          await ref
              .read(messagesProvider.notifier)
              .markMessageAsSeen(widget.messageId);
        }
      } else if (_message == null) {
        // Only show error if we don't have cached data
        setState(() {
          _isLoading = false;
          // Message will remain null, showing error state
        });
        _showError('Failed to load message details.');
      }
    } catch (e) {
      print('Error loading message: $e');
      if (!mounted) return;

      setState(() {
        _isLoading = false;
      });

      if (_message == null) {
        // Only show error if we don't have any message data
        _showError('Failed to load message: ${e.toString()}');
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        action: SnackBarAction(
          label: 'Retry',
          onPressed: () {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
            _loadMessage();
          },
        ),
        duration: const Duration(seconds: 10),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Message'),
        actions: [
          if (_message != null) ...[
            PopupMenuButton<String>(
              onSelected: _handleMenuAction,
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'copy_subject',
                  child: Row(
                    children: [
                      Icon(Icons.copy),
                      SizedBox(width: 8),
                      Text('Copy Subject'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'copy_sender',
                  child: Row(
                    children: [
                      Icon(Icons.copy),
                      SizedBox(width: 8),
                      Text('Copy Sender'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'copy_content',
                  child: Row(
                    children: [
                      Icon(Icons.copy),
                      SizedBox(width: 8),
                      Text('Copy Content'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'toggle_headers',
                  child: Row(
                    children: [
                      Icon(
                        _showHeaders ? Icons.visibility_off : Icons.visibility,
                      ),
                      const SizedBox(width: 8),
                      Text(_showHeaders ? 'Hide Headers' : 'Show Headers'),
                    ],
                  ),
                ),
                if (_message!.html.isNotEmpty)
                  PopupMenuItem(
                    value: 'toggle_format',
                    child: Row(
                      children: [
                        Icon(_showHtml ? Icons.code_off : Icons.code),
                        const SizedBox(width: 8),
                        Text(_showHtml ? 'Plain Text' : 'HTML'),
                      ],
                    ),
                  ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete, color: Colors.red),
                      SizedBox(width: 8),
                      Text(
                        'Delete Message',
                        style: TextStyle(color: Colors.red),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading message...'),
          ],
        ),
      );
    }

    if (_message == null) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text('Message not found or failed to load'),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Message header
          _buildMessageHeader(),

          const SizedBox(height: 24),

          // Headers (if shown)
          if (_showHeaders) ...[_buildHeaders(), const SizedBox(height: 24)],

          // Attachments (if any)
          if (_message!.hasAttachments) ...[
            _buildAttachments(),
            const SizedBox(height: 24),
          ],

          // Content format toggle
          if (_message!.html.isNotEmpty && _message!.text.isNotEmpty)
            _buildFormatToggle(),

          // Message content
          _buildMessageContent(),
        ],
      ),
    );
  }

  Widget _buildMessageHeader() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Subject
            Text(
              _message!.subject.isEmpty ? '(No Subject)' : _message!.subject,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
            ),

            const SizedBox(height: 16),

            // From
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  child: Text(
                    _message!.senderInitials,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _message!.senderName,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w500),
                      ),
                      Text(
                        _message!.from.address,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurface.withOpacity(0.7),
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Recipients and date
            _buildRecipientRow('To', _message!.to),
            if (_message!.cc.isNotEmpty) _buildRecipientRow('CC', _message!.cc),
            if (_message!.bcc.isNotEmpty)
              _buildRecipientRow('BCC', _message!.bcc),

            const Divider(),

            // Date and size
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  DateFormat(
                    'MMM d, y \'at\' h:mm a',
                  ).format(_message!.createdAt),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  _formatSize(_message!.size),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecipientRow(String label, List<MessageAddress> addresses) {
    if (addresses.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 32,
            child: Text(
              '$label:',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(
              addresses.map((addr) => addr.toString()).join(', '),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaders() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Message Headers',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeaderRow('Message-ID', _message!.msgid),
                  _buildHeaderRow(
                    'Date',
                    _message!.createdAt.toIso8601String(),
                  ),
                  _buildHeaderRow('Size', _formatSize(_message!.size)),
                  if (_message!.verifications.isNotEmpty)
                    _buildHeaderRow(
                      'Verifications',
                      _message!.verifications.join(', '),
                    ),
                  _buildHeaderRow('Flagged', _message!.flagged ? 'Yes' : 'No'),
                  _buildHeaderRow('Seen', _message!.seen ? 'Yes' : 'No'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttachments() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Attachments (${_message!.attachments.length})',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            ...(_message!.attachments.map(
              (attachment) => Card(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: ListTile(
                  leading: const Icon(Icons.attach_file),
                  title: Text(attachment.filename),
                  subtitle: Text(
                    '${attachment.contentType} • ${_formatSize(attachment.size)}',
                  ),
                  trailing: const Icon(Icons.download),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Attachment download not implemented in demo',
                        ),
                      ),
                    );
                  },
                ),
              ),
            )),
          ],
        ),
      ),
    );
  }

  Widget _buildFormatToggle() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SegmentedButton<bool>(
        segments: const [
          ButtonSegment<bool>(
            value: false,
            label: Text('Plain Text'),
            icon: Icon(Icons.text_fields),
          ),
          ButtonSegment<bool>(
            value: true,
            label: Text('HTML'),
            icon: Icon(Icons.code),
          ),
        ],
        selected: {_showHtml},
        onSelectionChanged: (Set<bool> selected) {
          setState(() {
            _showHtml = selected.first;
          });
        },
      ),
    );
  }

  Widget _buildMessageContent() {
    final content = _showHtml && _message!.html.isNotEmpty
        ? _message!.html
        : _message!.text;

    if (content.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: Text('No content available')),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Message Content',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline.withOpacity(0.3),
                ),
              ),
              child: _showHtml && _message!.html.isNotEmpty
                  ? Html(
                      data: _message!.html,
                      style: {
                        'body': Style(
                          margin: Margins.zero,
                          padding: HtmlPaddings.zero,
                        ),
                      },
                    )
                  : SelectableText(
                      content,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleMenuAction(String action) {
    switch (action) {
      case 'copy_subject':
        _copyToClipboard(_message!.subject, 'Subject copied');
        break;
      case 'copy_sender':
        _copyToClipboard(_message!.from.address, 'Sender copied');
        break;
      case 'copy_content':
        final content =
            _message!.text.isNotEmpty ? _message!.text : _message!.html;
        _copyToClipboard(content, 'Content copied');
        break;
      case 'toggle_headers':
        setState(() {
          _showHeaders = !_showHeaders;
        });
        break;
      case 'toggle_format':
        setState(() {
          _showHtml = !_showHtml;
        });
        break;
      case 'delete':
        _showDeleteConfirmation();
        break;
    }
  }

  Future<void> _copyToClipboard(String text, String message) async {
    await FlutterClipboard.copy(text);
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _showDeleteConfirmation() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Message'),
        content: const Text('Are you sure you want to delete this message?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await ref
                  .read(messagesProvider.notifier)
                  .deleteMessage(widget.messageId);
              if (mounted) {
                Navigator.of(context).pop();
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
