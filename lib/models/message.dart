/// Represents an email message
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
  final String text;
  final String html;
  final bool hasAttachments;
  final List<MessageAttachment> attachments;
  final int size;
  final String downloadUrl;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Message({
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
      id: json['id']?.toString() ?? '',
      accountId: json['accountId']?.toString() ?? '',
      msgid: json['msgid']?.toString() ?? '',
      from: MessageAddress.fromJson((json['from'] as Map<String, dynamic>?) ??
          {'address': 'unknown@example.com', 'name': 'Unknown'}),
      to: (json['to'] as List<dynamic>?)
              ?.map((e) => MessageAddress.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      cc: (json['cc'] as List<dynamic>?)
              ?.map((e) => MessageAddress.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      bcc: (json['bcc'] as List<dynamic>?)
              ?.map((e) => MessageAddress.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      subject: json['subject'] as String,
      seen: json['seen'] as bool,
      flagged: json['flagged'] as bool,
      isDeleted: json['isDeleted'] as bool,
      verifications: (json['verifications'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      retention: json['retention'] as bool,
      retentionDate: DateTime.parse(json['retentionDate'] as String),
      text: json['text'] as String? ?? '',
      html: json['html'] as String? ?? '',
      hasAttachments: json['hasAttachments'] as bool,
      attachments: (json['attachments'] as List<dynamic>?)
              ?.map(
                (e) => MessageAttachment.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          [],
      size: json['size'] as int,
      downloadUrl: json['downloadUrl'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  /// Returns a preview of the message content (first 100 characters)
  String get preview {
    final content =
        text.isNotEmpty ? text : html.replaceAll(RegExp(r'<[^>]*>'), '');
    return content.length > 100 ? '${content.substring(0, 100)}...' : content;
  }

  /// Returns the sender's name or email if name is not available
  String get senderName =>
      from.name?.isNotEmpty == true ? from.name! : from.address;

  /// Returns the sender's initials for avatar display
  String get senderInitials {
    if (from.name?.isNotEmpty == true) {
      final parts = from.name!.split(' ');
      return parts
          .map((p) => p.isNotEmpty ? p[0].toUpperCase() : '')
          .take(2)
          .join();
    }
    return from.address.substring(0, 2).toUpperCase();
  }

  @override
  String toString() =>
      'Message(id: $id, subject: $subject, from: ${from.address})';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Message && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

/// Represents an email address with optional name
class MessageAddress {
  final String address;
  final String? name;

  const MessageAddress({required this.address, this.name});

  factory MessageAddress.fromJson(Map<String, dynamic> json) {
    return MessageAddress(
      address: json['address'] as String,
      name: json['name'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {'address': address, if (name != null) 'name': name};
  }

  @override
  String toString() => name != null ? '$name <$address>' : address;
}

/// Represents a message attachment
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
      id: json['id'] as String,
      filename: json['filename'] as String,
      contentType: json['contentType'] as String,
      disposition: json['disposition'] as String,
      transferEncoding: json['transferEncoding'] as String,
      related: json['related'] as bool,
      size: json['size'] as int,
      downloadUrl: json['downloadUrl'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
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
}
