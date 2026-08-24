/// Represents an available mail.tm domain.
class Domain {
  final String id;
  final String domain;
  final bool isActive;
  final bool isPrivate;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Domain({
    required this.id,
    required this.domain,
    required this.isActive,
    required this.isPrivate,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Domain.fromJson(Map<String, dynamic> json) {
    return Domain(
      id: _domainString(json['id']),
      domain: _domainString(json['domain']),
      isActive: _domainBool(json['isActive'], defaultValue: true),
      isPrivate: _domainBool(json['isPrivate']),
      createdAt: _domainDate(json['createdAt']),
      updatedAt: _domainDate(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'domain': domain,
        'isActive': isActive,
        'isPrivate': isPrivate,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  @override
  String toString() => 'Domain(id: $id, domain: $domain, isActive: $isActive)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Domain && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

String _domainString(dynamic value) => value?.toString() ?? '';

bool _domainBool(dynamic value, {bool defaultValue = false}) {
  if (value == null) return defaultValue;
  if (value is bool) return value;
  return value.toString().toLowerCase() == 'true';
}

DateTime _domainDate(dynamic value) =>
    DateTime.tryParse(value?.toString() ?? '') ??
    DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
