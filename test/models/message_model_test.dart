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
}
