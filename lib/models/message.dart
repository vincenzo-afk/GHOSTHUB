import '../utils/text_tools.dart';

/// Represents an email message.
class Message {
  final String id;
  final String accountId;
  final String msgid;
  final MessageAddress from;
  final List<MessageAddress> to;
  final List<MessageAddress> cc;
  final List<MessageAddress> bcc;
  final String subject;
  final bool seen;
  final bool flagged;
  final bool isDeleted;
  final List<String> verifications;
  final bool retention;
  final DateTime retentionDate;
  /// Short excerpt supplied by the message list, which omits the bodies.
  final String intro;
  final String text;
  final String html;
  final bool hasAttachments;
  final List<MessageAttachment> attachments;
  final int size;
  final String downloadUrl;
  final DateTime createdAt;
  final DateTime updatedAt;

  Message({
    required this.id,
    required this.accountId,
    required this.msgid,
    required this.from,
    required this.to,
    required this.cc,
    required this.bcc,
    required this.subject,
    required this.seen,
    required this.flagged,
    required this.isDeleted,
    required this.verifications,
    required this.retention,
    required this.retentionDate,
    this.intro = '',
    required this.text,
    required this.html,
    required this.hasAttachments,
    required this.attachments,
    required this.size,
    required this.downloadUrl,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: _string(json['id']),
      accountId: _string(json['accountId']),
      msgid: _string(json['msgid']),
      from: MessageAddress.fromJson(_map(json['from'])),
      to: _addresses(json['to']),
      cc: _addresses(json['cc']),
      bcc: _addresses(json['bcc']),
      subject: _string(json['subject'], fallback: '(No subject)'),
      seen: _bool(json['seen']),
      flagged: _bool(json['flagged']),
      isDeleted: _bool(json['isDeleted']),
      verifications: _strings(json['verifications']),
      retention: _bool(json['retention']),
      retentionDate: _date(json['retentionDate']),
      intro: _string(json['intro']),
      text: _string(json['text']),
      html: _html(json['html']),
      hasAttachments: _bool(json['hasAttachments']),
      attachments: _attachments(json['attachments']),
      size: _int(json['size']),
      downloadUrl: _string(json['downloadUrl']),
      createdAt: _date(json['createdAt']),
      updatedAt: _date(json['updatedAt']),
    );
  }

  /// Whether [blocked] has the address of the sender or its domain, given in
  /// lower case.
  bool isFromAny(Set<String> blocked) {
    final address = from.address.trim().toLowerCase();
    return blocked.contains(address) ||
        blocked.contains(address.substring(address.lastIndexOf('@') + 1));
  }

  /// Whether the subject, sender or preview contains [query], given in lower
  /// case.
  bool matches(String query) =>
      subject.toLowerCase().contains(query) ||
      preview.toLowerCase().contains(query) ||
      from.toString().toLowerCase().contains(query);

  /// Identifies this message among those of all inboxes.
  String get key => '$accountId/$id';

  /// The parts needed to show the message again without the mail service.
  Map<String, dynamic> toJson() => {
        'id': id,
        'accountId': accountId,
        'msgid': msgid,
        'from': from.toJson(),
        'to': [for (final address in to) address.toJson()],
        'cc': [for (final address in cc) address.toJson()],
        'bcc': [for (final address in bcc) address.toJson()],
        'subject': subject,
        'seen': seen,
        'intro': intro,
        'text': text,
        'html': html,
        'size': size,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  /// Returns this message with a different read state.
  Message withSeen(bool seen) => Message(
        id: id,
        accountId: accountId,
        msgid: msgid,
        from: from,
        to: to,
        cc: cc,
        bcc: bcc,
        subject: subject,
        seen: seen,
        flagged: flagged,
        isDeleted: isDeleted,
        verifications: verifications,
        retention: retention,
        retentionDate: retentionDate,
        intro: intro,
        text: text,
        html: html,
        hasAttachments: hasAttachments,
        attachments: attachments,
        size: size,
        downloadUrl: downloadUrl,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  /// Body as plain text, derived from the HTML part when there is no text part.
  late final String plainText = text.isNotEmpty ? text : htmlToText(html);

  // Computed once per message so that scrolling the list does no text work.
  late final String preview = singleLine(intro.isNotEmpty ? intro : plainText);

  /// Verification code found in the subject or body, if there is one.
  late final String? verificationCode = findVerificationCode(
    '$subject\n${plainText.isNotEmpty ? plainText : intro}',
  );

  String get senderName => from.name?.isNotEmpty == true ? from.name! : from.address;

  String get senderInitials {
    if (from.name?.trim().isNotEmpty == true) {
      final parts = from.name!.trim().split(RegExp(r'\s+'));
      return parts
          .take(2)
          .map((part) => String.fromCharCode(part.runes.first).toUpperCase())
          .join();
    }
    final address = from.address.trim();
    if (address.isEmpty) return '?';
    return address.substring(0, address.length >= 2 ? 2 : 1).toUpperCase();
  }

  @override
  String toString() => 'Message(id: $id, subject: $subject, from: ${from.address})';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Message && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

class MessageAddress {
  final String address;
  final String? name;

  const MessageAddress({required this.address, this.name});

  factory MessageAddress.fromJson(Map<String, dynamic> json) {
    final name = json['name']?.toString();
    return MessageAddress(
      address: _string(json['address']),
      name: name?.isEmpty == true ? null : name,
    );
  }

  Map<String, dynamic> toJson() => {
        'address': address,
        if (name != null) 'name': name,
      };

  @override
  String toString() => name != null ? '$name <$address>' : address;
}

class MessageAttachment {
  final String id;
  final String filename;
  final String contentType;
  final String disposition;
  final String transferEncoding;
  final bool related;
  final int size;
  final String downloadUrl;

  const MessageAttachment({
    required this.id,
    required this.filename,
    required this.contentType,
    required this.disposition,
    required this.transferEncoding,
    required this.related,
    required this.size,
    required this.downloadUrl,
  });

  factory MessageAttachment.fromJson(Map<String, dynamic> json) {
    return MessageAttachment(
      id: _string(json['id']),
      filename: _string(json['filename'], fallback: 'Attachment'),
      contentType: _string(json['contentType'], fallback: 'application/octet-stream'),
      disposition: _string(json['disposition']),
      transferEncoding: _string(json['transferEncoding']),
      related: _bool(json['related']),
      size: _int(json['size']),
      downloadUrl: _string(json['downloadUrl']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'filename': filename,
        'contentType': contentType,
        'disposition': disposition,
        'transferEncoding': transferEncoding,
        'related': related,
        'size': size,
        'downloadUrl': downloadUrl,
      };
}

String _string(dynamic value, {String fallback = ''}) {
  final result = value?.toString();
  return result == null || result.isEmpty ? fallback : result;
}

/// The API sends HTML bodies as a list of parts.
String _html(dynamic value) =>
    value is List ? value.map((part) => part.toString()).join('\n') : _string(value);

bool _bool(dynamic value) {
  if (value is bool) return value;
  if (value is String) return value.toLowerCase() == 'true';
  if (value is num) return value != 0;
  return false;
}

int _int(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

DateTime _date(dynamic value) {
  if (value is DateTime) return value;
  final parsed = DateTime.tryParse(value?.toString() ?? '');
  return parsed?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

Map<String, dynamic> _map(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return const {};
}

List<MessageAddress> _addresses(dynamic value) {
  if (value is! List) return const [];
  return value
      .whereType<Map>()
      .map((item) => MessageAddress.fromJson(_map(item)))
      .toList();
}

List<MessageAttachment> _attachments(dynamic value) {
  if (value is! List) return const [];
  return value
      .whereType<Map>()
      .map((item) => MessageAttachment.fromJson(_map(item)))
      .toList();
}

List<String> _strings(dynamic value) {
  if (value is! List) return const [];
  return value.map((item) => item.toString()).toList();
}
