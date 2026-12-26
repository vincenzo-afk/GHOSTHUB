import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../providers/account_provider.dart';
import '../utils/sign_up_details.dart';
import '../widgets/ui_helpers.dart';

/// Made-up details to paste into sign-up forms.
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  late SignUpDetails _details;
  late String _password;
  int _length = 16;
  bool _symbols = true;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  void _generate() {
    _details = SignUpDetails.random();
    _newPassword();
  }

  void _newPassword() =>
      _password = randomPassword(length: _length, symbols: _symbols);

  @override
  Widget build(BuildContext context) {
    final address = ref.watch(accountProvider.select((s) => s.account?.address));
    final fields = [
      ('Name', _details.fullName),
      if (address != null) ('Email', address),
      ('Username', _details.username),
      ('Password', _password),
      ('Date of birth', DateFormat('MMMM d, y').format(_details.birthDate)),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Sign-up details')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Made up on your device for websites that ask for more than they '
              'need. Nothing here is saved, so keep what you use. Do not use '
              'it where your real identity is required.',
            ),
            const SizedBox(height: 16),
            for (final (label, value) in fields)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(label),
                subtitle: Text(value),
                trailing: const Icon(Icons.copy, size: 18),
                onTap: () => copyText(context, value, '$label copied'),
              ),
            const SizedBox(height: 8),
            Text('Password length: $_length'),
            Slider(
              value: _length.toDouble(),
              min: 8,
              max: 32,
              divisions: 24,
              semanticFormatterCallback: (value) =>
                  '${value.round()} characters',
              onChanged: (value) => setState(() {
                if (value.round() == _length) return;
                _length = value.round();
                _newPassword();
              }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Symbols in the password'),
              subtitle: const Text('Turn off if a website refuses them'),
              value: _symbols,
              onChanged: (value) => setState(() {
                _symbols = value;
                _newPassword();
              }),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => setState(_generate),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('New details'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => copyText(
                context,
                [for (final (label, value) in fields) '$label: $value']
                    .join('\n'),
                'All details copied',
              ),
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copy all'),
            ),
          ],
        ),
      ),
    );
  }
}
