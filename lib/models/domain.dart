/// Represents an available email domain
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
      id: json['id'] as String,
      domain: json['domain'] as String,
      isActive: json['isActive'] as bool,
      isPrivate: json['isPrivate'] as bool,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'domain': domain,
      'isActive': isActive,
      'isPrivate': isPrivate,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  @override
  String toString() => 'Domain(id: $id, domain: $domain, isActive: $isActive)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Domain && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
