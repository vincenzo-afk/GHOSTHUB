import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/api_key_provider.dart';
import 'ui_helpers.dart';

/// Lets the user add, replace or remove the API key of [service].
Future<void> editApiKey(
  BuildContext context,
  WidgetRef ref,
  KeyedService service,
) async {
  final hasKey = ref.read(apiKeyProvider(service)) != null;
  final key = await showDialog<String>(
    context: context,
    builder: (_) => _ApiKeyDialog(service: service, hasKey: hasKey),
  );
  if (key == null) return;
  String result;
  try {
    await ref.read(apiKeyProvider(service).notifier).set(key);
    result = key.isEmpty ? 'Key removed' : 'Key saved on this device';
  } catch (_) {
    result = 'The key could not be saved on this device.';
  }
  if (context.mounted) showMessage(context, result);
}

class _ApiKeyDialog extends StatefulWidget {
  final KeyedService service;
  final bool hasKey;

  const _ApiKeyDialog({required this.service, required this.hasKey});

  @override
  State<_ApiKeyDialog> createState() => _ApiKeyDialogState();
}

class _ApiKeyDialogState extends State<_ApiKeyDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.service.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.service.help),
              const SizedBox(height: 8),
              const Text('The key is kept in the secure storage of this device.'),
              TextButton(
                onPressed: () => openLink(context, widget.service.website),
                child: const Text('Get a key'),
              ),
              TextField(
                controller: _controller,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: widget.hasKey ? 'Paste a new key' : 'Paste your key',
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (widget.hasKey)
            TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('Remove'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _controller.text.trim().isEmpty
                ? null
                : () => Navigator.pop(context, _controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      );
}
