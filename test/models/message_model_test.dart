import 'package:flutter_test/flutter_test.dart';

import 'package:ghosthub/models/message.dart';

void main() {
  test('Message.fromJson tolerates a partial payload', () {
    final message = Message.fromJson({
      'id': 'message-1',
      'from': <String, dynamic>{'address': 'a@example.com'},
      'subject': 'Partial message',
      'text': 'Body',
    });

    expect(message.id, 'message-1');
    expect(message.subject, 'Partial message');
    expect(message.text, 'Body');
    expect(message.to, isEmpty);
    expect(message.attachments, isEmpty);
  });

  test('senderInitials is safe for empty and one-character addresses', () {
    final emptyAddressMessage = Message.fromJson({
      'from': <String, dynamic>{'address': ''},
    });
    final shortAddressMessage = Message.fromJson({
      'from': <String, dynamic>{'address': 'a'},
    });

    expect(emptyAddressMessage.senderInitials, '?');
    expect(shortAddressMessage.senderInitials, 'A');
  });

  test('a block covers an address or a whole domain', () {
    final message = Message.fromJson({
      'id': '1',
      'from': {'address': 'News@Acme.com'},
    });
    expect(message.isFromAny({'news@acme.com'}), isTrue);
    expect(message.isFromAny({'acme.com'}), isTrue);
    expect(message.isFromAny({'other@acme.com', 'me.com'}), isFalse);
    expect(message.isFromAny({}), isFalse);
  });
}
