import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/text_tools.dart';

/// The changelog that is built into the app.
final changelogProvider =
    FutureProvider<String>((ref) => rootBundle.loadString('CHANGELOG.md'));

/// Lists what changed in each version.
class WhatsNewScreen extends ConsumerWidget {
  const WhatsNewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text("What's new")),
      body: ref.watch(changelogProvider).when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const Center(child: Text('Nothing to show')),
            data: (changelog) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final (version, changes) in parseChangelog(changelog)) ...[
                  Text(
                    'Version $version',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  for (final change in changes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('•  '),
                          Expanded(child: Text(change)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
    );
  }
}
