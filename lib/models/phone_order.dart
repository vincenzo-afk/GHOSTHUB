/// A country or website that numbers can be ordered for.
class PhoneOption {
  final String id;
  final String name;

  const PhoneOption({required this.id, required this.name});

  factory PhoneOption.fromJson(Map<String, dynamic> json) =>
      PhoneOption(id: json['id'] as String, name: json['name'] as String);

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

/// The price of a number before it is ordered.
class PhoneQuote {
  /// What the service needs to place the order.
  final String productId;
  final PhoneOption country;
  final PhoneOption service;

  /// The most the number may cost, in US cents.
  final int maxCents;

  const PhoneQuote({
    required this.productId,
    required this.country,
    required this.service,
    required this.maxCents,
  });

  /// The limit as a decimal number of dollars, such as "0.24".
  String get maxPrice => (maxCents / 100).toStringAsFixed(2);

  String get title => '${service.name}, ${country.name}';
}

enum PhoneOrderStatus { waiting, received, ended }

/// A temporary phone number and the text message it received.
class PhoneOrder {
  final String id;

  /// International number including the leading plus sign.
  final String number;
  final String title;
  final PhoneOrderStatus status;
  final String? code;
  final String? message;
  final DateTime? expiresAt;

  const PhoneOrder({
    required this.id,
    required this.number,
    required this.title,
    required this.status,
    this.code,
    this.message,
    this.expiresAt,
  });

  bool get isWaiting => status == PhoneOrderStatus.waiting;

  PhoneOrder withTitle(String title) => PhoneOrder(
        id: id,
        number: number,
        title: title,
        status: status,
        code: code,
        message: message,
        expiresAt: expiresAt,
      );
}
