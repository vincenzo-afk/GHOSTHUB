import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/settings_provider.dart';
import '../config/app_config.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late ValueNotifier<double> _sliderValueNotifier;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    final initialValue = ref.read(settingsProvider).pollingInterval.toDouble();
    _sliderValueNotifier = ValueNotifier(initialValue);
  }

  @override
  void dispose() {
    _sliderValueNotifier.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _handleSliderChange(double value) {
    _sliderValueNotifier.value = value;
  }

  void _handleSliderChangeEnd(double value) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) {
        ref.read(settingsProvider.notifier).setPollingInterval(value.round());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: [
          TextButton(
            onPressed: () => _showResetConfirmation(context, ref),
            child: const Text('Reset'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Auto-refresh settings
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Auto-refresh',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 16),

                  // Enable/disable auto-refresh
                  SwitchListTile(
                    title: const Text('Enable auto-refresh'),
                    subtitle: const Text(
                      'Automatically check for new messages',
                    ),
                    value: settings.pollingEnabled,
                    onChanged: (bool value) {
                      ref
                          .read(settingsProvider.notifier)
                          .setPollingEnabled(value);
                    },
                  ),

                  // Refresh interval
                  if (settings.pollingEnabled) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Refresh interval: ${settings.pollingInterval} seconds',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 8),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        overlayShape: SliderComponentShape.noOverlay,
                        trackShape: const RectangularSliderTrackShape(),
                        trackHeight: 4.0,
                        thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 10.0),
                        tickMarkShape:
                            const RoundSliderTickMarkShape(tickMarkRadius: 2.0),
                      ),
                      child: ValueListenableBuilder<double>(
                        valueListenable: _sliderValueNotifier,
                        builder: (context, sliderValue, _) {
                          return Slider(
                            value: sliderValue,
                            min: 5.0,
                            max: 300.0,
                            divisions: 59,
                            label: '${sliderValue.round()}s',
                            onChanged: _handleSliderChange,
                            onChangeEnd: _handleSliderChangeEnd,
                          );
                        },
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '5s',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Text(
                          '5m',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _getIntervalDescription(settings.pollingInterval),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurface.withOpacity(0.7),
                          ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // App information
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'About',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 16),
                  _buildInfoRow(context, 'App Name', 'Ghosthub'),
                  _buildInfoRow(context, 'Version', '1.0.0'),
                  _buildInfoRow(context, 'API Service', 'mail.tm'),
                  _buildInfoRow(context, 'Base URL', AppConfig.baseUrl),
                  const SizedBox(height: 16),
                  Text(
                    'Ghosthub is a temporary email generator that uses disposable email services to protect your privacy.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withOpacity(0.7),
                        ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Advanced settings
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Advanced',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 16),

                  _buildInfoRow(
                    context,
                    'Max Retry Attempts',
                    '${AppConfig.maxRetryAttempts}',
                  ),
                  _buildInfoRow(
                    context,
                    'Request Timeout',
                    '${AppConfig.timeoutDuration.inSeconds}s',
                  ),
                  _buildInfoRow(
                    context,
                    'Initial Backoff',
                    '${AppConfig.initialBackoff.inSeconds}s',
                  ),
                  _buildInfoRow(
                    context,
                    'Max Backoff',
                    '${AppConfig.maxBackoff.inMinutes}m',
                  ),

                  const SizedBox(height: 16),

                  // Mock mode toggle (for development/testing)
                  SwitchListTile(
                    title: const Text('Mock Mode'),
                    subtitle: const Text(
                      'Use mock data when API is unavailable (for testing)',
                    ),
                    value: settings.mockMode,
                    onChanged: (bool value) {
                      ref.read(settingsProvider.notifier).setMockMode(value);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            value
                                ? 'Mock mode enabled - restart app to take effect'
                                : 'Mock mode disabled',
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 32),

          // Reset button
          Center(
            child: OutlinedButton.icon(
              onPressed: () => _showResetConfirmation(context, ref),
              icon: const Icon(Icons.restore),
              label: const Text('Reset to Defaults'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }

  String _getIntervalDescription(int seconds) {
    if (seconds <= 10) {
      return 'Very frequent - may consume more battery and data';
    } else if (seconds <= 30) {
      return 'Frequent - good for active monitoring';
    } else if (seconds <= 60) {
      return 'Moderate - balanced performance and battery';
    } else if (seconds <= 180) {
      return 'Relaxed - better battery life';
    } else {
      return 'Infrequent - minimal battery impact';
    }
  }

  void _showResetConfirmation(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Settings'),
        content: const Text(
          'Are you sure you want to reset all settings to their default values? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await ref.read(settingsProvider.notifier).resetToDefaults();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Settings reset to defaults')),
                );
              }
            },
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }
}
