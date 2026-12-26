import '../utils/text_tools.dart';

/// A text message that a free number received.
class FreeSms {
  final int id;
  final String sender;
  final String text;
  final String? code;
  final DateTime? createdAt;

  const FreeSms({
    required this.id,
    required this.sender,
    required this.text,
    this.code,
    this.createdAt,
  });

  factory FreeSms.fromJson(Map<dynamic, dynamic> json) {
    final text = decodeEntities('${json['text'] ?? ''}').trim();
    // The service guesses codes too, also in languages this app cannot read.
    final guess = '${json['code'] ?? ''}'.replaceAll('-', '');
    return FreeSms(
      id: int.tryParse('${json['id']}') ?? 0,
      sender: '${json['in_number'] ?? ''}'.trim(),
      text: text,
      code: findVerificationCode(text) ??
          (RegExp(r'^\d{4,8}$').hasMatch(guess) ? guess : null),
      createdAt: DateTime.tryParse('${json['created_at']}')?.toLocal(),
    );
  }

  /// Reads what [toJson] wrote.
  factory FreeSms.fromStorage(Map<String, dynamic> json) => FreeSms(
        id: json['id'] as int,
        sender: json['sender'] as String,
        text: json['text'] as String,
        code: json['code'] as String?,
        createdAt: DateTime.tryParse('${json['createdAt']}'),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'sender': sender,
        'text': text,
        'code': code,
        'createdAt': createdAt?.toIso8601String(),
      };
}

/// A public phone number that the user took, with what it received since.
class FreeNumber {
  final int country;

  /// The number without the country code, as the service knows it.
  final String number;

  /// The international number including the leading plus sign.
  final String fullNumber;

  /// The newest message when the number was taken. Older ones were meant for
  /// other people and are not shown.
  final int sinceId;
  final DateTime takenAt;

  /// Newest first.
  final List<FreeSms> messages;

  /// Whether the service has withdrawn the number.
  final bool isGone;

  const FreeNumber({
    required this.country,
    required this.number,
    required this.fullNumber,
    required this.sinceId,
    required this.takenAt,
    this.messages = const [],
    this.isGone = false,
  });

  FreeNumber copyWith({List<FreeSms>? messages, bool? isGone}) => FreeNumber(
        country: country,
        number: number,
        fullNumber: fullNumber,
        sinceId: sinceId,
        takenAt: takenAt,
        messages: messages ?? this.messages,
        isGone: isGone ?? this.isGone,
      );

  factory FreeNumber.fromJson(Map<String, dynamic> json) => FreeNumber(
        country: json['country'] as int,
        number: json['number'] as String,
        fullNumber: json['fullNumber'] as String,
        sinceId: json['sinceId'] as int,
        takenAt: DateTime.parse(json['takenAt'] as String),
        messages: [
          for (final sms in json['messages'] as List? ?? const [])
            FreeSms.fromStorage(sms as Map<String, dynamic>),
        ],
      );

  Map<String, dynamic> toJson() => {
        'country': country,
        'number': number,
        'fullNumber': fullNumber,
        'sinceId': sinceId,
        'takenAt': takenAt.toIso8601String(),
        'messages': [for (final sms in messages) sms.toJson()],
      };
}
