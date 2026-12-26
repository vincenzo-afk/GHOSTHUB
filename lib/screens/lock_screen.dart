import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../providers/lock_provider.dart';

/// Covers the whole app, open dialogs included, while it is locked.
class LockGate extends ConsumerStatefulWidget {
  final Widget child;

  const LockGate({super.key, required this.child});

  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => ref.read(lockProvider.notifier).onHide(),
      onShow: () => ref.read(lockProvider.notifier).onShow(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(lockProvider);
    final isCovered = !lock.isReady || lock.isLocked;
    return Stack(
      children: [
        // The app stays as it was, but nothing can reach it.
        ExcludeSemantics(
          excluding: isCovered,
          child: ExcludeFocus(
            excluding: isCovered,
            child: IgnorePointer(ignoring: isCovered, child: widget.child),
          ),
        ),
        if (isCovered)
          Positioned.fill(
            child: Material(
              child: lock.isLocked
                  ? PinPad(
                      title: 'Enter your PIN',
                      note: 'Forgot it? Clearing the data of Ghosthub in your '
                          'device settings removes the PIN and all inboxes.',
                      onSubmit: (pin) =>
                          ref.read(lockProvider.notifier).unlock(pin)
                              ? null
                              : 'Wrong PIN',
                    )
                  : const SizedBox.shrink(),
            ),
          ),
      ],
    );
  }
}

/// Lets the user choose a PIN; pops with it.
class NewPinScreen extends StatefulWidget {
  const NewPinScreen({super.key});

  @override
  State<NewPinScreen> createState() => _NewPinScreenState();
}

class _NewPinScreenState extends State<NewPinScreen> {
  String? _first;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('App lock')),
        body: PinPad(
          key: ValueKey(_first),
          title: _first == null ? 'Choose a PIN' : 'Enter it again',
          note: 'Use 4 to 8 digits. If you forget the PIN, you lose your '
              'inboxes.',
          onSubmit: (pin) {
            if (_first == null) {
              setState(() => _first = pin);
              return null;
            }
            if (pin != _first) return 'The PINs are different';
            Navigator.pop(context, pin);
            return null;
          },
        ),
      );
}

/// Asks for the current PIN; pops with true once it is right.
class ConfirmPinScreen extends ConsumerWidget {
  const ConfirmPinScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('App lock')),
        body: PinPad(
          title: 'Enter your PIN to turn it off',
          onSubmit: (pin) {
            if (!ref.read(lockProvider.notifier).isCorrect(pin)) {
              return 'Wrong PIN';
            }
            Navigator.pop(context, true);
            return null;
          },
        ),
      );
}

/// Number pad with its own keys, because the lock covers the keyboard's place.
class PinPad extends StatefulWidget {
  final String title;
  final String? note;

  /// Handles a PIN and returns what is wrong with it, or null.
  final String? Function(String pin) onSubmit;

  const PinPad({
    super.key,
    required this.title,
    this.note,
    required this.onSubmit,
  });

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';
  String? _error;
  int _failures = 0;
  Timer? _pause;

  bool get _isPaused => _pause?.isActive ?? false;

  @override
  void dispose() {
    _pause?.cancel();
    super.dispose();
  }

  void _press(String digit) {
    if (_pin.length >= AppConfig.maxPinLength) return;
    setState(() {
      _pin += digit;
      _error = null;
    });
  }

  void _submit() {
    final error = widget.onSubmit(_pin);
    if (!mounted) return;
    setState(() {
      _pin = '';
      _error = error;
      if (error == null) {
        _failures = 0;
      } else if (++_failures % AppConfig.pinAttempts == 0) {
        _error = 'Too many attempts. Wait '
            '${AppConfig.pinPause.inSeconds} seconds.';
        _pause = Timer(AppConfig.pinPause, () => setState(() => _error = null));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canType = !_isPaused;

    Widget key(Widget child, String label, VoidCallback? onPressed) => Padding(
          padding: const EdgeInsets.all(6),
          child: SizedBox(
            width: 76,
            height: 64,
            child: Semantics(
              label: label,
              button: true,
              excludeSemantics: true,
              onTap: onPressed,
              child: OutlinedButton(
                onPressed: onPressed,
                style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                child: child,
              ),
            ),
          ),
        );
    Widget digit(int value) => key(
          Text('$value', style: theme.textTheme.titleLarge),
          '$value',
          canType ? () => _press('$value') : null,
        );

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 40),
              const SizedBox(height: 16),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              Semantics(
                label: '${_pin.length} digits entered',
                excludeSemantics: true,
                child: Text(
                  _pin.isEmpty ? ' ' : '●' * _pin.length,
                  style: theme.textTheme.titleLarge?.copyWith(letterSpacing: 8),
                ),
              ),
              const SizedBox(height: 8),
              Semantics(liveRegion: true, child: Text(_error ?? ' ')),
              const SizedBox(height: 8),
              for (var row = 0; row < 3; row++)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 1; i <= 3; i++) digit(row * 3 + i),
                  ],
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  key(
                    const Icon(Icons.backspace_outlined),
                    'Delete digit',
                    _pin.isEmpty
                        ? null
                        : () => setState(
                              () => _pin = _pin.substring(0, _pin.length - 1),
                            ),
                  ),
                  digit(0),
                  key(
                    const Icon(Icons.check),
                    'Confirm',
                    canType && _pin.length >= AppConfig.minPinLength
                        ? _submit
                        : null,
                  ),
                ],
              ),
              if (widget.note != null) ...[
                const SizedBox(height: 24),
                Text(
                  widget.note!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
