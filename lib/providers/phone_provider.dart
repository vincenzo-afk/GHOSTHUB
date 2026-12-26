import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/phone_order.dart';
import '../services/api_exception.dart';
import '../services/phone_client.dart';
import '../services/storage_service.dart';
import 'api_key_provider.dart';

class PhoneState {
  /// The numbers ordered on this device, newest first.
  final List<PhoneOrder> orders;
  final bool isLoading;
  final bool isOrdering;
  final String? error;

  const PhoneState({
    this.orders = const [],
    this.isLoading = false,
    this.isOrdering = false,
    this.error,
  });

  /// Keeps everything but the error, which belongs to one action.
  PhoneState copyWith({
    List<PhoneOrder>? orders,
    bool? isLoading,
    bool? isOrdering,
    String? error,
  }) =>
      PhoneState(
        orders: orders ?? this.orders,
        isLoading: isLoading ?? this.isLoading,
        isOrdering: isOrdering ?? this.isOrdering,
        error: error,
      );
}

typedef _Pending = ({String service, PhoneOffer offer, String key});

/// Gets temporary phone numbers and the messages they receive.
class PhoneNotifier extends StateNotifier<PhoneState> {
  /// The usable services by name, in the order they are tried.
  final Map<String, PhoneClient> _clients;
  final Random _random;

  Timer? _timer;
  bool _inForeground = true;

  /// Orders made on this device as "service/order id", oldest first, with
  /// what is known about them. Others order from the same account, and their
  /// messages are none of this user's business.
  final Map<String, PhoneOrder?> _own = {};
  late final Future<void> _restored = _restore();

  /// An order whose outcome is unknown. It is repeated before another one is
  /// made, so that nothing is paid twice.
  _Pending? _pending;

  PhoneNotifier(this._clients, {Random? random})
      : _random = random ?? Random.secure(),
        super(const PhoneState());

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _restore() async {
    try {
      for (final id in await StorageService.getPhoneOrders()) {
        _own.putIfAbsent(id, () => null);
      }
    } catch (_) {
      // Only the numbers of this session are shown then.
    }
  }

  Future<void> _save() async {
    while (_own.length > AppConfig.maxPhoneNumbers) {
      _own.remove(_own.keys.first);
    }
    try {
      await StorageService.storePhoneOrders(_own.keys.toList());
    } catch (_) {
      // The number still works until the app closes.
    }
  }

  List<PhoneOrder> get _orders => _own.values.nonNulls.toList().reversed.toList();

  /// Loads the messages of the numbers.
  Future<void> refresh() async {
    if (!mounted || state.isLoading) return;
    state = state.copyWith(isLoading: true, error: state.error);
    String? error;
    try {
      await _load();
    } catch (e) {
      error = describeError(e);
    }
    if (!mounted) return;
    state = state.copyWith(orders: _orders, isLoading: false, error: error);
    _schedule();
  }

  Future<void> _load() async {
    await _restored;
    for (final MapEntry(key: service, value: client) in _clients.entries) {
      if (!_own.keys.any((id) => id.startsWith('$service/'))) continue;
      for (final order in await client.getOrders()) {
        final id = '$service/${order.id}';
        if (_own.containsKey(id)) _own[id] = order;
      }
    }
  }

  /// Checks for messages for as long as a number is waiting for one.
  void _schedule() {
    _timer?.cancel();
    if (!mounted ||
        !_inForeground ||
        !state.orders.any((order) => order.isWaiting)) {
      return;
    }
    _timer = Timer(AppConfig.phonePollingInterval, () async {
      try {
        await _load();
        if (mounted) {
          state = state.copyWith(orders: _orders, error: state.error);
        }
      } catch (_) {
        // The next check tries again.
      }
      _schedule();
    });
  }

  void setForeground(bool inForeground) {
    if (_inForeground == inForeground) return;
    _inForeground = inForeground;
    if (!inForeground) {
      _timer?.cancel();
    } else if (state.orders.any((order) => order.isWaiting)) {
      refresh();
    }
  }

  /// Gets a new random number. Returns it, or null after a failure.
  Future<PhoneOrder?> generate() async {
    if (state.isOrdering) return null;
    state = state.copyWith(isOrdering: true);
    await _restored;
    final replaced = [
      for (final MapEntry(key: id, value: order) in _own.entries)
        if (order != null && order.isWaiting) id,
    ];

    final (String, PhoneOrder) result;
    try {
      result = await _order();
    } catch (e) {
      if (mounted) {
        state = state.copyWith(isOrdering: false, error: describeError(e));
      }
      return null;
    }
    final (service, order) = result;
    _own['$service/${order.id}'] = order;
    await _save();
    if (!mounted) return order;
    state = state.copyWith(isOrdering: false, orders: _orders);
    _schedule();
    unawaited(_giveBack(replaced));
    return order;
  }

  Future<(String, PhoneOrder)> _order() async {
    final pending = _pending;
    if (pending != null) {
      try {
        return await _send(pending);
      } on OrderUncertainException {
        rethrow;
      } catch (_) {
        // It was refused, so nothing was paid.
      }
    }

    Object error = const NoNumberException();
    for (final MapEntry(key: service, value: client) in _clients.entries) {
      try {
        final offers = [
          for (final offer in await client.getOffers())
            if (offer.maxCents <= AppConfig.maxPhoneCents) offer,
        ]..shuffle(_random);
        for (final offer in offers.take(AppConfig.phoneAttempts)) {
          try {
            return await _send((service: service, offer: offer, key: _newKey()));
          } on NoNumberException {
            // Another country may have one.
          }
        }
      } on OrderUncertainException {
        rethrow;
      } catch (e) {
        // The other service may still work.
        error = e;
      }
    }
    throw error;
  }

  Future<(String, PhoneOrder)> _send(_Pending order) async {
    _pending = order;
    try {
      final number =
          await _clients[order.service]!.order(order.offer, order.key);
      _pending = null;
      return (order.service, number);
    } on OrderUncertainException {
      rethrow;
    } catch (_) {
      _pending = null;
      rethrow;
    }
  }

  /// Returns numbers that were replaced before they received a message, so
  /// that they are not paid for.
  Future<void> _giveBack(List<String> ids) async {
    for (final id in ids) {
      final order = _own[id];
      if (order == null) continue;
      try {
        await _clients[id.split('/').first]!.cancel(order);
      } catch (_) {
        // The services refuse this at first; the number then ends by itself.
        continue;
      }
      _own.remove(id);
    }
    await _save();
    if (mounted) state = state.copyWith(orders: _orders, error: state.error);
  }

  void clearError() => state = state.copyWith();

  static String _newKey() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 32; i++) random.nextInt(16).toRadixString(16),
    ].join();
  }
}

final phoneHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final phoneProvider = StateNotifierProvider<PhoneNotifier, PhoneState>((ref) {
  final httpClient = ref.watch(phoneHttpClientProvider);
  // SMSCode comes first because its numbers cost less.
  final notifier = PhoneNotifier({
    if (ref.watch(apiKeyProvider(KeyedService.smsCode)) != null)
      KeyedService.smsCode.name: SmsCodeClient(httpClient),
    if (ref.watch(apiKeyProvider(KeyedService.smsPool)) != null)
      KeyedService.smsPool.name: SmsPoolClient(httpClient),
  });
  Future.microtask(notifier.refresh);
  return notifier;
});
