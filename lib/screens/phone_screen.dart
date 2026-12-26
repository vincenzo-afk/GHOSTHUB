import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/phone_order.dart';
import '../providers/api_key_provider.dart';
import '../providers/phone_provider.dart';
import '../services/api_exception.dart';
import '../services/phone_client.dart';
import '../services/storage_service.dart';
import '../widgets/api_key_dialog.dart';
import '../widgets/ui_helpers.dart';

/// Rents temporary phone numbers and shows the messages they receive.
class PhoneScreen extends ConsumerStatefulWidget {
  const PhoneScreen({super.key});

  @override
  ConsumerState<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends ConsumerState<PhoneScreen> {
  static const _services = [KeyedService.smsPool, KeyedService.smsCode];

  late final AppLifecycleListener _lifecycle;
  KeyedService _provider = _services.first;

  PhoneOption? _country;
  PhoneOption? _service;
  PhoneQuote? _quote;
  bool _isQuoting = false;

  /// The same number at the other service, when that is the better offer.
  PhoneQuote? _otherQuote;

  KeyedService get _otherProvider =>
      _services.firstWhere((service) => service != _provider);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => _setForeground(false),
      onShow: () => _setForeground(true),
    );
    _restoreChoice();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _setForeground(bool inForeground) {
    for (final service in _services) {
      ref.read(phoneProvider(service).notifier).setForeground(inForeground);
    }
  }

  void _selectProvider(KeyedService provider) {
    setState(() {
      _provider = provider;
      _country = null;
      _service = null;
      _quote = null;
      _otherQuote = null;
      _isQuoting = false;
    });
    _restoreChoice();
  }

  /// Fills in the country and website used last. The price is asked for when
  /// the user wants it, so that opening the app sends nothing.
  Future<void> _restoreChoice() async {
    final provider = _provider;
    try {
      final choice = await StorageService.getPhoneChoice(provider.name);
      if (choice == null ||
          !mounted ||
          provider != _provider ||
          _country != null) {
        return;
      }
      final (country, service) = choice;
      setState(() {
        _country = country;
        _service = service;
      });
    } catch (_) {
      // The user chooses again.
    }
  }

  Future<void> _rememberChoice(
    PhoneOption country,
    PhoneOption service,
  ) async {
    try {
      await StorageService.storePhoneChoice(_provider.name, country, service);
    } catch (_) {
      // Only a convenience.
    }
  }

  Future<PhoneOption?> _pick(
    String title,
    Future<List<PhoneOption>> Function() load,
  ) =>
      showModalBottomSheet<PhoneOption>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _OptionPicker(title: title, load: load),
      );

  Future<void> _pickCountry() async {
    final client = ref.read(phoneClientProvider(_provider));
    final country = await _pick('Country', client.getCountries);
    if (country == null || !mounted) return;
    setState(() {
      _country = country;
      // What is available depends on the country.
      _service = null;
      _quote = null;
      _otherQuote = null;
    });
  }

  Future<void> _pickService() async {
    final client = ref.read(phoneClientProvider(_provider));
    final country = _country!;
    final service =
        await _pick('App or website', () => client.getServices(country));
    if (service == null || !mounted) return;
    setState(() => _service = service);
    unawaited(_rememberChoice(country, service));
    await _loadQuote();
  }

  Future<void> _loadQuote() async {
    final provider = _provider;
    final country = _country!;
    final service = _service!;
    setState(() {
      _quote = null;
      _otherQuote = null;
      _isQuoting = true;
    });
    PhoneQuote? quote;
    Object? error;
    try {
      quote = await ref
          .read(phoneClientProvider(provider))
          .getQuote(country, service);
    } catch (e) {
      error = e;
    }
    // The choice may have changed in the meantime.
    if (!mounted ||
        provider != _provider ||
        country != _country ||
        service != _service) {
      return;
    }
    setState(() {
      _quote = quote;
      _isQuoting = false;
    });
    if (error != null) showMessage(context, describeError(error));
    await _compare(country, service, quote);
  }

  /// Looks for a better price at the other service.
  Future<void> _compare(
    PhoneOption country,
    PhoneOption service,
    PhoneQuote? quote,
  ) async {
    if (ref.read(apiKeyProvider(_otherProvider)) == null) return;
    PhoneQuote? other;
    try {
      other = await findSameQuote(
        ref.read(phoneClientProvider(_otherProvider)),
        country,
        service,
      );
    } catch (_) {
      // Only an extra; the chosen service still works.
    }
    if (other == null ||
        !mounted ||
        country != _country ||
        service != _service ||
        (quote != null && quote.maxCents <= other.maxCents)) {
      return;
    }
    setState(() => _otherQuote = other);
  }

  void _switchToOther(PhoneQuote quote) {
    setState(() {
      _provider = _otherProvider;
      _country = quote.country;
      _service = quote.service;
      _quote = quote;
      _otherQuote = null;
      _isQuoting = false;
    });
    unawaited(_rememberChoice(quote.country, quote.service));
  }

  Future<void> _order(PhoneQuote quote) async {
    final confirmed = await confirm(
      context,
      title: 'Get this number?',
      message: '${quote.title}\n\nUp to \$${quote.maxPrice} is paid from the '
          '${_provider.label} balance. If no message arrives in time, '
          '${_provider.label} returns it.',
      action: 'Pay and get number',
    );
    if (!confirmed || !mounted) return;
    final order = await ref.read(phoneProvider(_provider).notifier).order(quote);
    if (order != null && mounted) {
      await copyText(context, order.number, '${order.number} copied');
    }
  }

  Future<void> _cancel(PhoneOrder order) async {
    final confirmed = await confirm(
      context,
      title: 'Cancel this number?',
      message: 'The price is returned, and messages to ${order.number} no '
          'longer reach you.',
      action: 'Cancel number',
    );
    if (!confirmed || !mounted) return;
    final cancelled =
        await ref.read(phoneProvider(_provider).notifier).cancel(order);
    if (cancelled && mounted) showMessage(context, 'Number cancelled');
  }

  void _announce(PhoneState? previous, PhoneState next) {
    final waiting = {
      for (final order in previous?.orders ?? const <PhoneOrder>[])
        if (order.isWaiting) order.id,
    };
    for (final order in next.orders) {
      if (order.status == PhoneOrderStatus.received &&
          waiting.contains(order.id)) {
        showMessage(context, 'New SMS for ${order.number}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    for (final service in _services) {
      ref.listen(phoneProvider(service), _announce);
    }
    final hasKey = ref.watch(apiKeyProvider(_provider)) != null;
    final state = ref.watch(phoneProvider(_provider));
    final notifier = ref.read(phoneProvider(_provider).notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Phone numbers'),
        actions: [
          if (hasKey)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh',
              onPressed: state.isLoading ? null : notifier.refresh,
            ),
        ],
      ),
      body: Column(
        children: [
          if (state.error != null)
            ErrorBanner(message: state.error!, onDismiss: notifier.clearError),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SegmentedButton<KeyedService>(
                  segments: [
                    for (final service in _services)
                      ButtonSegment(value: service, label: Text(service.label)),
                  ],
                  selected: {_provider},
                  showSelectedIcon: false,
                  onSelectionChanged: (services) =>
                      _selectProvider(services.first),
                ),
                const SizedBox(height: 24),
                if (hasKey) ..._buildOrders(state) else ..._buildIntro(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  TextStyle? get _heading => Theme.of(context)
      .textTheme
      .titleMedium
      ?.copyWith(fontWeight: FontWeight.w700);

  TextStyle? get _muted => Theme.of(context)
      .textTheme
      .bodyMedium
      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  List<Widget> _buildIntro() => [
        Text('Receive SMS on a temporary number', style: _heading),
        const SizedBox(height: 8),
        Text(
          'Numbers are rented from ${_provider.label} and paid from your own '
          'balance there. Add the API key of your account to start.',
          style: _muted,
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => editApiKey(context, ref, _provider),
          child: const Text('Add your API key'),
        ),
      ];

  List<Widget> _buildOrders(PhoneState state) {
    final quote = _quote;
    final otherQuote = _otherQuote;
    return [
      if (!_provider.isShared) ...[
        Text(
          state.balance == null ? 'Balance' : 'Balance: \$${state.balance}',
          style: _heading,
        ),
        const SizedBox(height: 8),
      ],
      _ChoiceTile(
        label: 'Country',
        value: _country?.name,
        onTap: _pickCountry,
      ),
      _ChoiceTile(
        label: 'App or website',
        value: _service?.name,
        onTap: _country == null ? null : _pickService,
      ),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: state.isOrdering || _isQuoting || _service == null
            ? null
            : quote == null
                ? _loadQuote
                : () => _order(quote),
        child: Text(
          state.isOrdering || _isQuoting
              ? 'Please wait...'
              : quote == null
                  ? 'Check the price'
                  : 'Get a number for up to \$${quote.maxPrice}',
        ),
      ),
      if (otherQuote != null) ...[
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed:
              state.isOrdering ? null : () => _switchToOther(otherQuote),
          child: Text(
            '${quote == null ? 'Available' : 'Cheaper'} at '
            '${_otherProvider.label}: up to \$${otherQuote.maxPrice}',
          ),
        ),
      ],
      const SizedBox(height: 8),
      Text(
        'Numbers are reused by others later. Do not use one for an account '
        'you want to keep.',
        style: _muted,
      ),
      const SizedBox(height: 24),
      Text('My numbers', style: _heading),
      if (state.orders.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            state.isLoading
                ? 'Loading...'
                : 'Numbers you get and their messages appear here.',
            style: _muted,
          ),
        ),
      for (final order in state.orders)
        _OrderCard(order: order, onCancel: () => _cancel(order)),
    ];
  }
}

class _ChoiceTile extends StatelessWidget {
  final String label;
  final String? value;
  final VoidCallback? onTap;

  const _ChoiceTile({required this.label, required this.value, this.onTap});

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        enabled: onTap != null,
        title: Text(label),
        subtitle: Text(value ?? 'Choose'),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
}

class _OrderCard extends StatelessWidget {
  final PhoneOrder order;
  final VoidCallback onCancel;

  const _OrderCard({required this.order, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final code = order.code;
    final message = order.message;
    final expiresAt = order.expiresAt;

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.number,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.copy, size: 18),
                tooltip: 'Copy number',
                onPressed: () =>
                    copyText(context, order.number, '${order.number} copied'),
              ),
            ],
          ),
          if (order.title.isNotEmpty) Text(order.title, style: muted),
          if (order.isWaiting) ...[
            Text('Waiting for an SMS', style: muted),
            if (expiresAt != null)
              LiveText(() => formatExpiry(expiresAt), style: muted),
            TextButton(onPressed: onCancel, child: const Text('Cancel number')),
          ],
          if (order.status == PhoneOrderStatus.ended)
            Text('Ended without an SMS', style: muted),
          if (code != null) ...[
            const SizedBox(height: 8),
            CodeButton(code: code),
          ],
          if (message != null) ...[
            const SizedBox(height: 8),
            SelectableText(message),
          ],
        ],
      ),
    );
  }
}

/// Searchable list of countries or websites.
class _OptionPicker extends StatefulWidget {
  final String title;
  final Future<List<PhoneOption>> Function() load;

  const _OptionPicker({required this.title, required this.load});

  @override
  State<_OptionPicker> createState() => _OptionPickerState();
}

class _OptionPickerState extends State<_OptionPicker> {
  late Future<List<PhoneOption>> _options = widget.load();
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                autocorrect: false,
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: widget.title,
                  prefixIcon: const Icon(Icons.search, size: 20),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder(
                future: _options,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(describeError(snapshot.error!)),
                          TextButton(
                            onPressed: () => setState(() {
                              _options = widget.load();
                            }),
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    );
                  }
                  final matches = [
                    for (final option in snapshot.data!)
                      if (option.name.toLowerCase().contains(_query)) option,
                  ];
                  if (matches.isEmpty) {
                    return const Center(child: Text('Nothing found'));
                  }
                  return ListView.builder(
                    itemCount: matches.length,
                    itemBuilder: (context, index) => ListTile(
                      title: Text(matches[index].name),
                      onTap: () => Navigator.pop(context, matches[index]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
