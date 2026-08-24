/// Represents a temporary email account
class Account {
  final String id;
  final String address;
  final int quota;
  final int used;
  final bool isDisabled;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Account({
    required this.id,
    required this.address,
    required this.quota,
    required this.used,
    required this.isDisabled,
    required this.isDeleted,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Account.fromJson(Map<String, dynamic> json) {
    return Account(
      id: json['id'] as String,
      address: json['address'] as String,
      quota: json['quota'] as int,
      used: json['used'] as int,
      isDisabled: json['isDisabled'] as bool,
      isDeleted: json['isDeleted'] as bool,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'address': address,
      'quota': quota,
      'used': used,
      'isDisabled': isDisabled,
      'isDeleted': isDeleted,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  /// Returns the username part of the email address
  String get username => address.split('@').first;

  /// Returns the domain part of the email address
  String get domain => address.split('@').last;

  /// Returns the quota usage as a percentage
  double get quotaUsagePercent => quota > 0 ? (used / quota) * 100 : 0.0;

  @override
  String toString() => 'Account(id: $id, address: $address)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Account && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
