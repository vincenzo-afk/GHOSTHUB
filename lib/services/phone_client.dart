import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/phone_order.dart';
import '../utils/text_tools.dart';
import 'api_exception.dart';
import 'storage_service.dart';

/// The answer to an order got lost, so the number may have been paid for.
/// Ordering again with the same key is safe; with another key it is not.
class OrderUncertainException extends ApiException {
  const OrderUncertainException()
      : super('The service did not confirm the order. Try again now: the '
            'same order is not paid twice.');
}

/// No number is left, or none at the wanted price.
class NoNumberException extends ApiException {
  const NoNumberException()
      : super('No number is available right now. Try again later.');
}

/// Rents temporary phone numbers.
abstract class PhoneClient {
  final http.Client _httpClient;
  final String _keyName;

  PhoneClient(this._httpClient, this._keyName);

  /// Numbers that can receive messages from any website, one per country.
  Future<List<PhoneOffer>> getOffers();

  /// Orders and pays for a number. Repeating a call with the same
  /// [idempotencyKey] never pays twice.
  Future<PhoneOrder> order(PhoneOffer offer, String idempotencyKey);

  /// Recent orders, newest first, with the messages they received.
  Future<List<PhoneOrder>> getOrders();
  Future<void> cancel(PhoneOrder order);

  Future<dynamic> _send(
    Uri uri,
    String method, {
    Object? Function(String key)? body,
    Map<String, String> headers = const {},
    bool isPurchase = false,
  }) async {
    final key = await StorageService.getApiKey(_keyName);
    if (key == null || key.isEmpty) {
      throw const ApiException('Add your API key first.');
    }
    final allHeaders = {'Authorization': 'Bearer $key', ...headers};

    // Only a purchase is repeated: its key makes that safe, and it matters to
    // know how it ended.
    for (var attempt = 0;; attempt++) {
      http.Response? response;
      try {
        response = await (method == 'POST'
                ? _httpClient.post(uri, headers: allHeaders, body: body?.call(key))
                : _httpClient.get(uri, headers: allHeaders))
            .timeout(AppConfig.timeoutDuration);
      } catch (_) {
        if (!isPurchase) {
          throw const ApiException(
            'Could not reach the service. Check your connection.',
          );
        }
      }

      final data = response == null ? null : _decode(response);
      final isUncertain = response == null ||
          response.statusCode >= 500 ||
          _isInProgress(data) ||
          response.statusCode == 200 && data == null;
      if (isPurchase && isUncertain) {
        if (attempt >= AppConfig.maxRetryAttempts) {
          throw const OrderUncertainException();
        }
        await Future<void>.delayed(AppConfig.initialBackoff * (attempt + 1));
        continue;
      }
      _check(response!.statusCode, data);
      return data;
    }
  }

  static dynamic _decode(http.Response response) {
    try {
      return json.decode(utf8.decode(response.bodyBytes, allowMalformed: true));
    } on FormatException {
      return null;
    }
  }

  static String _errorType(dynamic data) => data is Map
      ? '${data['type'] ?? (data['error'] is Map ? data['error']['code'] : '')}'
      : '';

  static bool _isInProgress(dynamic data) =>
      const {'IDEMPOTENCY_IN_PROGRESS', 'REQUEST_IN_PROGRESS'}
          .contains(_errorType(data));

  static void _check(int status, dynamic data) {
    final failed =
        data is Map && (data['success'] == 0 || data['success'] == false);
    if (status == 200 && data != null && !failed) return;

    final type = _errorType(data);
    final error = data is Map ? data['error'] : null;
    final detail = htmlToText(
      '${(data is Map ? data['message'] : null) ?? (error is Map ? error['message'] : null) ?? ''}',
    );
    if (type == 'OUT_OF_STOCK' || type == 'PRICE_NOT_FOUND') {
      throw const NoNumberException();
    }
    throw ApiException(
      switch (status) {
        _ when type.contains('BALANCE') || detail.contains('nsufficient bal') =>
          'There is no money left for new numbers right now.',
        401 || 403 => 'The service did not accept the API key.',
        429 => 'Too many requests. Wait a moment and try again.',
        >= 500 => 'The service is unavailable right now.',
        _ when detail.isNotEmpty => detail,
        _ => 'The request failed (HTTP $status).',
      },
      status,
    );
  }

  static List<Map<dynamic, dynamic>> _list(dynamic data) => data is List
      ? data.whereType<Map>().toList()
      : throw const ApiException('The service sent an invalid response.');

  /// The cheapest offer of each product, with its price rounded up to whole
  /// cents so that the limit covers it.
  static List<PhoneOffer> _offers(Iterable<(dynamic id, dynamic price)> items) {
    final cents = <String, int>{};
    for (final (id, price) in items) {
      final dollars = double.tryParse('$price');
      if (id == null || dollars == null || dollars <= 0) continue;
      final value = (dollars * 100 - 1e-6).ceil();
      cents.update('$id', (old) => value < old ? value : old,
          ifAbsent: () => value);
    }
    return [
      for (final MapEntry(key: id, value: price) in cents.entries)
        PhoneOffer(productId: id, maxCents: price),
    ];
  }

  static String _number(dynamic value) {
    final digits = '$value'.replaceAll(RegExp(r'\D'), '');
    return '+$digits';
  }

  static String? _text(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty || text == '0' ? null : text;
  }
}

class SmsPoolClient extends PhoneClient {
  SmsPoolClient(http.Client httpClient)
      : super(httpClient, AppConfig.smsPoolKeyKey);

  Future<dynamic> _post(
    String path, {
    Map<String, String> fields = const {},
    String? idempotencyKey,
  }) =>
      _send(
        Uri.https(AppConfig.smsPoolHost, path),
        'POST',
        body: (key) => {'key': key, ...fields},
        headers: {
          if (idempotencyKey != null) 'Idempotency-Key': idempotencyKey,
        },
        isPurchase: idempotencyKey != null,
      );

  @override
  Future<List<PhoneOffer>> getOffers() async {
    final data = await _post(
      '/request/pricing',
      fields: {'service': AppConfig.smsPoolAnyService},
    );
    return PhoneClient._offers([
      for (final item in PhoneClient._list(data))
        (item['country'], item['price']),
    ]);
  }

  @override
  Future<PhoneOrder> order(PhoneOffer offer, String idempotencyKey) async {
    final data = await _post(
      '/purchase/sms',
      fields: {
        'country': offer.productId,
        'service': AppConfig.smsPoolAnyService,
        'max_price': offer.maxPrice,
        'pricing_option': '0',
        'quantity': '1',
      },
      idempotencyKey: idempotencyKey,
    );
    if (data is! Map || data['order_id'] == null) {
      throw const OrderUncertainException();
    }
    return PhoneOrder(
      id: '${data['order_id']}',
      number: PhoneClient._number(data['number']),
      status: PhoneOrderStatus.waiting,
      expiresAt: _date(data['expiration']),
    );
  }

  @override
  Future<List<PhoneOrder>> getOrders() async {
    // Active orders come first and are more up to date than the history.
    final active = PhoneClient._list(await _post('/request/active'));
    final history = PhoneClient._list(
      await _post('/request/history', fields: {'start': '0', 'length': '100'}),
    );
    final orders = <String, PhoneOrder>{};
    for (final item in [...active, ...history]) {
      final order = _order(item);
      orders.putIfAbsent(order.id, () => order);
    }
    return orders.values.toList();
  }

  static PhoneOrder _order(Map<dynamic, dynamic> json) {
    final code = PhoneClient._text(json['code']);
    final message = PhoneClient._text(json['full_code']);
    return PhoneOrder(
      id: '${json['order_code']}',
      number: PhoneClient._number(json['phonenumber']),
      status: code != null || message != null
          ? PhoneOrderStatus.received
          : json['status'] == 'pending'
              ? PhoneOrderStatus.waiting
              : PhoneOrderStatus.ended,
      code: code,
      message: message,
      expiresAt: _date(json['expiry']),
    );
  }

  static DateTime? _date(dynamic seconds) {
    final value = int.tryParse('$seconds');
    return value == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(value * 1000);
  }

  @override
  Future<void> cancel(PhoneOrder order) =>
      _post('/sms/cancel', fields: {'orderid': order.id});
}

class SmsCodeClient extends PhoneClient {
  SmsCodeClient(http.Client httpClient)
      : super(httpClient, AppConfig.smsCodeKeyKey);

  Future<dynamic> _request(
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) async {
    final data = await _send(
      Uri.https(AppConfig.smsCodeHost, '/v2$path', query),
      body == null ? 'GET' : 'POST',
      body: body == null ? null : (_) => json.encode(body),
      headers: {
        if (body != null) 'Content-Type': 'application/json',
        if (idempotencyKey != null) 'Idempotency-Key': idempotencyKey,
      },
      isPurchase: idempotencyKey != null,
    );
    return data is Map ? data['data'] : null;
  }

  @override
  Future<List<PhoneOffer>> getOffers() async {
    final products = await _request(
      '/catalog/products',
      query: {
        'platform_id': AppConfig.smsCodeAnyService,
        'sort': 'price_asc',
        'limit': '100',
      },
    );
    return PhoneClient._offers([
      for (final item in PhoneClient._list(products))
        if (item['active'] != false &&
            (int.tryParse('${item['available']}') ?? 0) > 0)
          (
            item['catalog_product_id'],
            item['price'] is Map ? item['price']['amount'] : null,
          ),
    ]);
  }

  @override
  Future<PhoneOrder> order(PhoneOffer offer, String idempotencyKey) async {
    final data = await _request(
      '/orders/create',
      body: {
        'catalog_product_id': int.parse(offer.productId),
        'max_price': offer.maxPrice,
        'quantity': 1,
      },
      idempotencyKey: idempotencyKey,
    );
    final orders = data is Map ? data['orders'] : null;
    if (orders is! List || orders.firstOrNull is! Map) {
      throw const OrderUncertainException();
    }
    return _order(orders.first as Map);
  }

  @override
  Future<List<PhoneOrder>> getOrders() async => [
        for (final item in PhoneClient._list(
          await _request('/orders', query: {'limit': '100'}),
        ))
          _order(item),
      ];

  static PhoneOrder _order(Map<dynamic, dynamic> json) {
    final code = PhoneClient._text(json['otp_code']);
    final message = PhoneClient._text(
      json['otp_message_decoded'] ?? json['otp_message'],
    );
    return PhoneOrder(
      id: '${json['id']}',
      number: PhoneClient._number(json['phone_number']),
      status: code != null || message != null
          ? PhoneOrderStatus.received
          : json['status'] == 'ACTIVE'
              ? PhoneOrderStatus.waiting
              : PhoneOrderStatus.ended,
      code: code,
      message: message,
      expiresAt: DateTime.tryParse('${json['expires_at']}')?.toLocal(),
    );
  }

  @override
  Future<void> cancel(PhoneOrder order) =>
      _request('/orders/cancel', body: {'id': int.parse(order.id)});
}
