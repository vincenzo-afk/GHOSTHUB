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
  /// Balance in dollars as sent by the service, or null while unknown.
  final String? balance;
  final List<PhoneOrder> orders;
  final bool isLoading;
  final bool isOrdering;
  final String? error;

  const PhoneState({
    this.balance,
    this.orders = const [],
    this.isLoading = false,
    this.isOrdering = false,
    this.error,
  });

  /// Keeps everything but the error, which belongs to one action.
  PhoneState copyWith({
    String? balance,
    List<PhoneOrder>? orders,
    bool? isLoading,
    bool? isOrdering,
    String? error,
  }) =>
      PhoneState(
        balance: balance ?? this.balance,
        orders: orders ?? this.orders,
        isLoading: isLoading ?? this.isLoading,
        isOrdering: isOrdering ?? this.isOrdering,
        error: error,
      );
}

/// The numbers a user rented from one phone service.
class PhoneNotifier extends StateNotifier<PhoneState> {
  final PhoneClient _client;
  final KeyedService _service;

  Timer? _timer;
  bool _inForeground = true;

  /// Orders made since the app was opened.
  final Set<String> _orderedIds = {};

  /// Keys of orders whose outcome is unknown, by what was ordered.
  final Map<String, String> _openOrderKeys = {};

  PhoneNotifier(this._client, this._service) : super(const PhoneState());

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Loads the balance and the numbers with their messages.
  Future<void> refresh() async {
    if (!mounted || state.isLoading) return;
    state = state.copyWith(isLoading: true);
    try {
      final balance = await _client.getBalance();
      final orders = await _loadOrders();
      if (!mounted) return;
      state = state.copyWith(balance: balance, orders: orders, isLoading: false);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, error: describeError(e));
    }
    _schedule();
  }

  Future<List<PhoneOrder>> _loadOrders() async {
    final orders = await _client.getOrders();
    final titles = await _titles();
    return [
      for (final order in orders)
        // Others order from a shared account too, and their messages are
        // none of this user's business.
        if (!_service.isShared ||
            _orderedIds.contains(order.id) ||
            titles.containsKey('${_service.name}/${order.id}'))
          order.withTitle(
            titles['${_service.name}/${order.id}'] ?? order.title,
          ),
    ];
  }

  static Future<Map<String, String>> _titles() async {
    try {
      return await StorageService.getPhoneTitles();
    } catch (_) {
      return const {};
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
        final orders = await _loadOrders();
        if (mounted) {
          state = state.copyWith(orders: orders, error: state.error);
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

  /// Orders and pays for a number. Returns it, or null after a failure.
  Future<PhoneOrder?> order(PhoneQuote quote) async {
    if (state.isOrdering) return null;
    state = state.copyWith(isOrdering: true);
    // The body has to match when a key is used again.
    final subject = '${quote.productId}/${quote.country.id}/${quote.maxCents}';
    final key = _openOrderKeys.putIfAbsent(subject, _newKey);
    try {
      final order = await _client.order(quote, key);
      _openOrderKeys.remove(subject);
      _orderedIds.add(order.id);
      await _rememberTitle(order);
      if (!mounted) return order;
      state = state.copyWith(
        isOrdering: false,
        orders: [
          order,
          for (final other in state.orders)
            if (other.id != order.id) other,
        ],
      );
      unawaited(refresh());
      return order;
    } on OrderUncertainException catch (e) {
      if (!mounted) return null;
      await refresh();
      if (mounted) state = state.copyWith(isOrdering: false, error: e.message);
    } catch (e) {
      _openOrderKeys.remove(subject);
      if (mounted) {
        state = state.copyWith(isOrdering: false, error: describeError(e));
      }
    }
    return null;
  }

  Future<void> _rememberTitle(PhoneOrder order) async {
    try {
      final titles = {
        ...await _titles(),
        '${_service.name}/${order.id}': order.title,
      };
      while (titles.length > AppConfig.maxPhoneTitles) {
        titles.remove(titles.keys.first);
      }
      await StorageService.storePhoneTitles(titles);
    } catch (_) {
      // The number is still shown, without what it was ordered for.
    }
  }

  /// Gives a number back. Returns whether the service accepted that.
  Future<bool> cancel(PhoneOrder order) async {
    try {
      await _client.cancel(order);
    } catch (e) {
      if (mounted) state = state.copyWith(error: describeError(e));
      return false;
    }
    await refresh();
    return true;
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

final phoneClientProvider = Provider.family<PhoneClient, KeyedService>(
  (ref, service) {
    final httpClient = ref.watch(phoneHttpClientProvider);
    return service == KeyedService.smsCode
        ? SmsCodeClient(httpClient)
        : SmsPoolClient(httpClient);
  },
);

/// Starts over when the user changes the key of the service.
final phoneProvider =
    StateNotifierProvider.family<PhoneNotifier, PhoneState, KeyedService>(
  (ref, service) {
    final key = ref.watch(apiKeyProvider(service));
    final notifier =
        PhoneNotifier(ref.watch(phoneClientProvider(service)), service);
    if (key != null) Future.microtask(notifier.refresh);
    return notifier;
  },
);
