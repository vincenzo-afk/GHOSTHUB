import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/update_provider.dart';

/// Offers a new version; takes no space when there is none.
class UpdateCard extends ConsumerWidget {
  const UpdateCard({super.key});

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
          if (update.notes.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              update.notes,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: foreground),
            ),
          ],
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
            FilledButton(
              onPressed: () => ref.read(updateProvider.notifier).install(),
              style: FilledButton.styleFrom(
                backgroundColor: foreground,
                foregroundColor: theme.colorScheme.inverseSurface,
              ),
              child: const Text('Update now'),
            ),
        ],
      ),
    );
  }
}
