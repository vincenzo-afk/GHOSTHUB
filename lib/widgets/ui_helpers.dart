import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/text_tools.dart';

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<void> copyText(BuildContext context, String text, String done) async {
  await Clipboard.setData(ClipboardData(text: text));
  await HapticFeedback.selectionClick();
  if (context.mounted) showMessage(context, done);
}

/// Asks before a destructive action. Returns true when confirmed.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Shows where a link from a message really leads before opening it.
/// [label] is the text of the link in the message.
Future<void> openLink(
  BuildContext context,
  String? url, {
  String label = '',
}) async {
  final uri = Uri.tryParse(url?.trim() ?? '');
  if (uri == null || !const {'http', 'https', 'mailto'}.contains(uri.scheme)) {
    return;
  }
  final chosen = await showDialog<Uri>(
    context: context,
    builder: (_) => _LinkDialog(uri: uri, label: label),
  );
  if (chosen == null) return;

  var opened = false;
  try {
    opened = await launchUrl(chosen, mode: LaunchMode.externalApplication);
  } catch (_) {
    // Reported below.
  }
  if (!opened && context.mounted) {
    showMessage(context, 'No app could open this link.');
  }
}

class _LinkDialog extends StatefulWidget {
  final Uri uri;
  final String label;

  const _LinkDialog({required this.uri, required this.label});

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final Uri _clean = withoutTracking(widget.uri);
  bool _removeTracking = true;

  @override
  Widget build(BuildContext context) {
    final uri = _removeTracking ? _clean : widget.uri;
    return AlertDialog(
      title: Text(uri.host.isEmpty ? 'Open link?' : 'Open ${uri.host}?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText('$uri'),
            for (final warning in linkWarnings(uri, label: widget.label))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        warning,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            if (_clean != widget.uri)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Remove tracking'),
                subtitle: const Text('Turn off if the page does not work'),
                value: _removeTracking,
                onChanged: (value) => setState(() => _removeTracking = value),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: '$uri'));
            Navigator.pop(context);
          },
          child: const Text('Copy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, uri),
          child: const Text('Open'),
        ),
      ],
    );
  }
}

/// Text that depends on the current time and refreshes itself.
class LiveText extends StatefulWidget {
  final String Function() build;
  final TextStyle? style;

  const LiveText(this.build, {super.key, this.style});

  @override
  State<LiveText> createState() => _LiveTextState();
}

class _LiveTextState extends State<LiveText> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Text(widget.build(), style: widget.style);
}

/// Short age such as "5m ago", or the date for older times.
String formatAge(DateTime date) {
  final age = DateTime.now().difference(date);
  if (age.inMinutes < 1) return 'Just now';
  if (age.inHours < 1) return '${age.inMinutes}m ago';
  if (age.inDays < 1) return '${age.inHours}h ago';
  if (age.inDays < 7) return '${age.inDays}d ago';
  return '${date.year}-${'${date.month}'.padLeft(2, '0')}-'
      '${'${date.day}'.padLeft(2, '0')}';
}

/// Remaining time such as "Expires in 34 min".
String formatExpiry(DateTime date) {
  final left = date.difference(DateTime.now());
  if (left.isNegative) return 'Expired';
  if (left.inMinutes < 1) return 'Expires in under a minute';
  if (left.inHours < 1) return 'Expires in ${left.inMinutes} min';
  if (left.inDays < 1) return 'Expires in ${left.inHours} h';
  return 'Expires in ${left.inDays} d';
}

String formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Inline error with a dismiss action.
class ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;

  const ErrorBanner({super.key, required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.inverseSurface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: colors.onInverseSurface, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: colors.onInverseSurface),
              ),
            ),
            TextButton(
              onPressed: onDismiss,
              style: TextButton.styleFrom(
                foregroundColor: colors.onInverseSurface,
              ),
              child: const Text('Dismiss'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Outlined button that copies a verification code.
class CodeButton extends StatelessWidget {
  final String code;

  const CodeButton({super.key, required this.code});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () => copyText(context, code, 'Code $code copied'),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      icon: const Icon(Icons.copy, size: 16),
      label: Text(
        code,
        semanticsLabel: 'Copy code $code',
        style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 2),
      ),
    );
  }
}
