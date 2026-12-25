import 'account.dart';

/// The service that receives mail for an inbox.
enum MailProvider { primary, fallback }

/// An inbox together with the credentials needed to read it.
class MailSession {
  final MailProvider provider;
  final Account account;
  final String password;
  final String? token;

  const MailSession({
    required this.provider,
    required this.account,
    this.password = '',
    this.token,
  });

  String get id => account.id;
  String get address => account.address;

  /// The fallback service only keeps messages for an hour.
  bool get isShortLived => provider == MailProvider.fallback;

  factory MailSession.fromJson(Map<String, dynamic> json) => MailSession(
        provider: json['provider'] == MailProvider.fallback.name
            ? MailProvider.fallback
            : MailProvider.primary,
        account: Account.fromJson(
          Map<String, dynamic>.from(json['account'] as Map),
        ),
        password: json['password']?.toString() ?? '',
        token: json['token']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'provider': provider.name,
        'account': account.toJson(),
        'password': password,
        if (token != null) 'token': token,
      };
}
