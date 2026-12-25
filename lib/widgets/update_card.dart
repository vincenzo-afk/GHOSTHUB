import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/update_provider.dart';
import '../services/update_service.dart';

/// Offers a new version; takes no space when there is none.
class UpdateCard extends ConsumerWidget {
  const UpdateCard({super.key});

  void _showNotes(BuildContext context, AppUpdate update) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('New in version ${update.version}'),
        content: SingleChildScrollView(child: Text(update.notes)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateProvider);
    final update = state.update;
    if (update == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onInverseSurface;
    final downloading = state.status == UpdateStatus.downloading;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.inverseSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Version ${update.version} is available',
            style: theme.textTheme.titleMedium?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (state.error != null) ...[
            const SizedBox(height: 8),
            Text(
              state.error!,
              style: TextStyle(color: foreground, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 12),
          if (downloading) ...[
            LinearProgressIndicator(
              value: state.progress == 0 ? null : state.progress,
              color: foreground,
              backgroundColor: foreground.withValues(alpha: 0.25),
            ),
            const SizedBox(height: 8),
            Text(
              'Downloading ${(state.progress * 100).round()}%',
              style: theme.textTheme.bodySmall?.copyWith(color: foreground),
            ),
          ] else
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: () => ref.read(updateProvider.notifier).install(),
                  style: FilledButton.styleFrom(
                    backgroundColor: foreground,
                    foregroundColor: theme.colorScheme.inverseSurface,
                  ),
                  child: const Text('Update now'),
                ),
                if (update.notes.isNotEmpty)
                  TextButton(
                    onPressed: () => _showNotes(context, update),
                    style: TextButton.styleFrom(foregroundColor: foreground),
                    child: const Text("What's new"),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
