/// A number that can be ordered.
class PhoneOffer {
  /// What the service needs to place the order.
  final String productId;

  /// The most the number may cost, in US cents.
  final int maxCents;

  const PhoneOffer({required this.productId, required this.maxCents});

  /// The limit as a decimal number of dollars, such as "0.24".
  String get maxPrice => (maxCents / 100).toStringAsFixed(2);
}

enum PhoneOrderStatus { waiting, received, ended }

/// A temporary phone number and the text message it received.
class PhoneOrder {
  final String id;

  /// International number including the leading plus sign.
  final String number;
  final PhoneOrderStatus status;
  final String? code;
  final String? message;
  final DateTime? expiresAt;

  const PhoneOrder({
    required this.id,
    required this.number,
    required this.status,
    this.code,
    this.message,
    this.expiresAt,
  });

  /// Whether a message can still arrive. The service normally reports the end,
  /// so its time only counts when that did not happen.
  bool get isWaiting =>
      status == PhoneOrderStatus.waiting &&
      !(expiresAt?.add(const Duration(minutes: 2)).isBefore(DateTime.now()) ??
          false);
}
