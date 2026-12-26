import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../models/message.dart';
import '../providers/account_provider.dart';
import '../providers/blocked_senders_provider.dart';
import '../providers/messages_provider.dart';
import '../providers/saved_messages_provider.dart';
import '../providers/settings_provider.dart';
import '../services/api_exception.dart';
import '../utils/text_tools.dart';
import '../widgets/empty_state_widget.dart';
import '../widgets/ui_helpers.dart';

enum _MenuAction {
  copyText,
  copySender,
  share,
  showLinks,
  toggleFormat,
  toggleHeaders,
  deleteSender,
  blockSender,
  blockDomain,
}

class MessageDetailScreen extends ConsumerStatefulWidget {
  /// The list entry, shown while the full message loads.
  final Message message;

  /// Whether [message] is a saved copy, shown without the mail service.
  final bool isSavedCopy;

  const MessageDetailScreen({
    super.key,
    required this.message,
    this.isSavedCopy = false,
  });

  @override
  ConsumerState<MessageDetailScreen> createState() =>
      _MessageDetailScreenState();
}

class _MessageDetailScreenState extends ConsumerState<MessageDetailScreen> {
  static final _imageTag = RegExp(r'<img\b', caseSensitive: false);
  static final _date = DateFormat("MMM d, y 'at' h:mm a");

  late Message _message = widget.message;
  bool _isLoading = true;
  bool _failed = false;
  bool _showHeaders = false;
  bool _showHtml = true;
  bool _hasImages = false;
  Uri? _confirmLink;
  late bool _loadImages = ref.read(settingsProvider).loadImages;
  String? _downloadingId;

  @override
  void initState() {
    super.initState();
    if (widget.isSavedCopy) {
      _isLoading = false;
      _inspect();
    } else {
      _load();
    }
  }

  void _inspect() {
    _hasImages = _message.html.contains(_imageTag);
    _confirmLink = findConfirmLink(html: _message.html, text: _message.text);
  }

  Future<void> _load() async {
    final notifier = ref.read(messagesProvider.notifier);
    final message = await notifier.getMessage(widget.message.id);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _failed = message == null;
      if (message != null) {
        _message = message;
        _inspect();
      }
    });
    if (message != null && !widget.message.seen) {
      await notifier.markMessageAsSeen(message.id);
    }
  }

  void _retry() {
    setState(() {
      _isLoading = true;
      _failed = false;
    });
    _load();
  }

  Future<void> _toggleSaved(bool isSaved) async {
    final notifier = ref.read(savedMessagesProvider.notifier);
    try {
      await (isSaved ? notifier.remove(_message) : notifier.save(_message));
      if (!mounted) return;
      showMessage(
        context,
        isSaved ? 'Removed from saved messages' : 'Saved on this device',
      );
    } catch (e) {
      if (mounted) showMessage(context, describeError(e));
    }
  }

  /// Domain of the sender, such as example.com.
  String get _domain =>
      _message.from.address.substring(_message.from.address.indexOf('@') + 1);

  /// Hides a sender, or everyone at a domain.
  Future<void> _block(String blocked) async {
    final isDomain = !blocked.contains('@');
    final confirmed = await confirm(
      context,
      title: isDomain ? 'Block everyone at $blocked?' : 'Block this sender?',
      message: 'Messages from ${isDomain ? 'any address at ' : ''}$blocked are '
          'hidden in all your inboxes. You can undo this in the settings.',
      action: 'Block',
    );
    if (!confirmed || !mounted) return;
    final notifier = ref.read(blockedSendersProvider.notifier);
    Navigator.of(context).pop();
    await notifier.block(blocked);
  }

  /// Messages of this sender in the open inbox.
  List<String> get _fromSender => [
        for (final message in ref.read(messagesProvider).messages)
          if (message.from.address == _message.from.address) message.id,
      ];

  Future<void> _deleteSender() async {
    final ids = _fromSender;
    final confirmed = await confirm(
      context,
      title: 'Delete ${ids.length} messages?',
      message: 'Everything from ${_message.from.address} in this inbox is '
          'deleted. This cannot be undone.',
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(messagesProvider.notifier);
    Navigator.of(context).pop();
    if (!await notifier.deleteMessages(ids)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Some messages could not be deleted.')),
      );
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirm(
      context,
      title: 'Delete message?',
      message: _message.subject,
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(messagesProvider.notifier);
    Navigator.of(context).pop();
    if (!await notifier.deleteMessage(_message.id)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('The message could not be deleted.')),
      );
    }
  }

  void _onMenu(_MenuAction action) {
    switch (action) {
      case _MenuAction.copyText:
        copyText(context, _message.plainText, 'Message copied');
      case _MenuAction.copySender:
        copyText(context, _message.from.address, 'Sender copied');
      case _MenuAction.share:
        _share();
      case _MenuAction.showLinks:
        _showLinks();
      case _MenuAction.toggleFormat:
        setState(() => _showHtml = !_showHtml);
      case _MenuAction.toggleHeaders:
        setState(() => _showHeaders = !_showHeaders);
      case _MenuAction.deleteSender:
        _deleteSender();
      case _MenuAction.blockSender:
        _block(_message.from.address);
      case _MenuAction.blockDomain:
        _block(_domain);
    }
  }

  void _showLinks() {
    final links = extractLinks(html: _message.html, text: _message.text);
    if (links.isEmpty) {
      showMessage(context, 'This message has no links.');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final link in links)
              ListTile(
                leading: const Icon(Icons.link),
                title: Text(link.host),
                subtitle: Text(
                  '$link',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () {
                  Navigator.pop(sheet);
                  openLink(context, '$link');
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _share() async {
    final box = context.findRenderObject()! as RenderBox;
    try {
      await SharePlus.instance.share(
        ShareParams(
          subject: _message.subject,
          text: '${_message.subject}\nFrom: ${_message.from}\n\n'
              '${_message.plainText}',
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) showMessage(context, 'Sharing is not available here.');
    }
  }

  Future<void> _download(MessageAttachment attachment) async {
    if (_downloadingId != null) return;
    setState(() => _downloadingId = attachment.id);
    try {
      final bytes =
          await ref.read(apiClientProvider).downloadAttachment(attachment);
      if (!mounted) return;
      final box = context.findRenderObject()! as RenderBox;
      // The share sheet lets the user save the file or open it in an app.
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: attachment.contentType)],
          fileNameOverrides: [
            attachment.filename.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_'),
          ],
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (e) {
      if (mounted) showMessage(context, describeError(e));
    } finally {
      if (mounted) setState(() => _downloadingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSaved = ref.watch(
      savedMessagesProvider.select(
        (saved) => saved.any((message) => message.key == _message.key),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isSavedCopy ? 'Saved message' : 'Message'),
        actions: [
          IconButton(
            icon: Icon(isSaved ? Icons.bookmark : Icons.bookmark_border),
            tooltip: isSaved ? 'Remove from saved' : 'Save message',
            onPressed:
                _isLoading || _failed ? null : () => _toggleSaved(isSaved),
          ),
          if (!widget.isSavedCopy)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete message',
              onPressed: _delete,
            ),
          PopupMenuButton<_MenuAction>(
            onSelected: _onMenu,
            itemBuilder: (_) => [
              if (_message.plainText.isNotEmpty)
                const PopupMenuItem(
                  value: _MenuAction.copyText,
                  child: Text('Copy message text'),
                ),
              const PopupMenuItem(
                value: _MenuAction.copySender,
                child: Text('Copy sender'),
              ),
              if (_message.plainText.isNotEmpty)
                const PopupMenuItem(
                  value: _MenuAction.share,
                  child: Text('Share message'),
                ),
              const PopupMenuItem(
                value: _MenuAction.showLinks,
                child: Text('Show links'),
              ),
              if (_message.html.isNotEmpty)
                PopupMenuItem(
                  value: _MenuAction.toggleFormat,
                  child: Text(
                    _showHtml ? 'Show as plain text' : 'Show formatted',
                  ),
                ),
              PopupMenuItem(
                value: _MenuAction.toggleHeaders,
                child: Text(_showHeaders ? 'Hide details' : 'Show details'),
              ),
              if (!widget.isSavedCopy && _fromSender.length > 1)
                const PopupMenuItem(
                  value: _MenuAction.deleteSender,
                  child: Text('Delete all from sender'),
                ),
              if (!widget.isSavedCopy && _message.from.address.isNotEmpty)
                const PopupMenuItem(
                  value: _MenuAction.blockSender,
                  child: Text('Block sender'),
                ),
              if (!widget.isSavedCopy && _message.from.address.contains('@'))
                PopupMenuItem(
                  value: _MenuAction.blockDomain,
                  child: Text('Block $_domain'),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ..._buildHeader(),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_failed)
              EmptyStateWidget(
                icon: Icons.error_outline,
                title: 'Could not load this message',
                subtitle: 'It may have expired, or you may be offline.',
                actionText: 'Retry',
                onAction: _retry,
              )
            else ...[
              ..._message.attachments.map(_buildAttachment),
              MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(
                    MediaQuery.textScalerOf(context).scale(1) *
                        ref.watch(settingsProvider.select((s) => s.textScale)),
                  ),
                ),
                child: _buildContent(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildHeader() {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final code = _message.verificationCode;
    final confirmLink = _confirmLink;

    String join(List<MessageAddress> addresses) => addresses.join(', ');

    return [
      SelectableText(
        _message.subject,
        style:
            theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          CircleAvatar(
            backgroundColor: theme.colorScheme.primary,
            foregroundColor: theme.colorScheme.onPrimary,
            child: Text(_message.senderInitials),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _message.senderName,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (_message.senderName != _message.from.address)
                  Text(_message.from.address, style: muted),
                Text(_date.format(_message.createdAt), style: muted),
                // List entries of some services carry no expiry date.
                if (_message.retentionDate.isAfter(_message.createdAt))
                  LiveText(
                    () => formatExpiry(_message.retentionDate),
                    style: muted,
                  ),
              ],
            ),
          ),
        ],
      ),
      if (code != null) ...[
        const SizedBox(height: 16),
        Row(
          children: [
            const Text('Your code'),
            const SizedBox(width: 12),
            CodeButton(code: code),
          ],
        ),
      ],
      if (confirmLink != null) ...[
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => openLink(context, '$confirmLink'),
          icon: const Icon(Icons.open_in_new, size: 18),
          label: Text(
            'Confirm at ${confirmLink.host}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
      if (_showHeaders) ...[
        const SizedBox(height: 16),
        for (final (label, value) in [
          ('To', join(_message.to)),
          ('Cc', join(_message.cc)),
          ('Bcc', join(_message.bcc)),
          ('Message ID', _message.msgid),
          ('Size', formatSize(_message.size)),
        ])
          if (value.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: SelectableText('$label: $value', style: muted),
            ),
      ],
    ];
  }

  Widget _buildAttachment(MessageAttachment attachment) {
    final canDownload = attachment.downloadUrl.isNotEmpty;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.attach_file),
      title: Text(
        attachment.filename,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(formatSize(attachment.size)),
      trailing: _downloadingId == attachment.id
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : canDownload
              ? const Icon(Icons.download)
              : null,
      onTap: canDownload ? () => _download(attachment) : null,
    );
  }

  Widget _buildContent() {
    if (!_showHtml || _message.html.isEmpty) {
      final text = _message.plainText;
      return SelectableText(text.isEmpty ? 'This message is empty.' : text);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_hasImages && !_loadImages)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Images are blocked to stop tracking.'),
                ),
                TextButton(
                  onPressed: () => setState(() => _loadImages = true),
                  child: const Text('Show images'),
                ),
              ],
            ),
          ),
        // Mail is written for a white page, also when the app is dark.
        Theme(
          data: ThemeData.light(),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFD9D9D9)),
            ),
            child: SelectionArea(
              child: Html(
                data: _message.html,
                doNotRenderTheseTags: _loadImages ? null : const {'img'},
                onLinkTap: (url, _, element) =>
                    openLink(context, url, label: element?.text ?? ''),
                style: {
                  'body': Style(
                    margin: Margins.zero,
                    padding: HtmlPaddings.zero,
                    color: Colors.black,
                  ),
                  'a': Style(
                    color: Colors.black,
                    textDecorationColor: Colors.black,
                  ),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
