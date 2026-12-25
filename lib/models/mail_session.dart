import 'account.dart';

/// The service that receives mail for an inbox.
enum MailProvider { primary, fallback, gmail }

/// An inbox together with the credentials needed to read it.
class MailSession {
  final MailProvider provider;
  final Account account;
  final String password;
  final String? token;

  /// Name given by the user, such as the website the address is used for.
  final String label;

  const MailSession({
    required this.provider,
    required this.account,
    this.password = '',
    this.token,
    this.label = '',
  });

  MailSession withLabel(String label) => MailSession(
        provider: provider,
        account: account,
        password: password,
        token: token,
        label: label,
      );

  String get id => account.id;
  String get address => account.address;

  /// The fallback service only keeps messages for an hour.
  bool get isShortLived => provider == MailProvider.fallback;

  bool get isGmail => provider == MailProvider.gmail;

  /// Whether mail is only checked when the user asks for it, because the
  /// service limits the number of requests per day.
  bool get isCheckedManually => isGmail;

  factory MailSession.fromJson(Map<String, dynamic> json) => MailSession(
        provider: MailProvider.values.asNameMap()[json['provider']] ??
            MailProvider.primary,
        account: Account.fromJson(
          Map<String, dynamic>.from(json['account'] as Map),
        ),
        password: json['password']?.toString() ?? '',
        token: json['token']?.toString(),
        label: json['label']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'provider': provider.name,
        'account': account.toJson(),
        'password': password,
        if (token != null) 'token': token,
        if (label.isNotEmpty) 'label': label,
      };
}
