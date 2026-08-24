/// Represents a temporary email account.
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
      id: _accountString(json['id']),
      address: _accountString(json['address'], fallback: 'unknown@example.com'),
      quota: _accountInt(json['quota']),
      used: _accountInt(json['used']),
      isDisabled: _accountBool(json['isDisabled']),
      isDeleted: _accountBool(json['isDeleted']),
      createdAt: _accountDate(json['createdAt']),
      updatedAt: _accountDate(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'address': address,
        'quota': quota,
        'used': used,
        'isDisabled': isDisabled,
        'isDeleted': isDeleted,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  String get username => address.split('@').first;
  String get domain => address.contains('@') ? address.split('@').last : '';
  double get quotaUsagePercent => quota > 0 ? (used / quota) * 100 : 0.0;

  @override
  String toString() => 'Account(id: $id, address: $address)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Account && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

String _accountString(dynamic value, {String fallback = ''}) {
  final result = value?.toString();
  return result == null || result.isEmpty ? fallback : result;
}

int _accountInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

bool _accountBool(dynamic value) {
  if (value is bool) return value;
  return value?.toString().toLowerCase() == 'true';
}

DateTime _accountDate(dynamic value) {
  if (value is DateTime) return value;
  return DateTime.tryParse(value?.toString() ?? '') ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}
