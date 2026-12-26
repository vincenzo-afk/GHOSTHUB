import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/utils/sign_up_details.dart';

void main() {
  test('makes up adults with a usable username', () {
    final now = DateTime(2026, 12, 26);
    final usernames = <String>{};
    for (var i = 0; i < 500; i++) {
      final details = SignUpDetails.random(now: now);
      usernames.add(details.username);
      expect(details.username, matches(r'^[a-z]+\d{4}$'));
      expect(details.fullName, contains(' '));
      expect(details.birthDate.isBefore(DateTime(2005, 12, 27)), isTrue);
      expect(details.birthDate.isAfter(DateTime(1965)), isTrue);
    }
    expect(usernames.length, greaterThan(450));
  });

  test('passwords contain every allowed kind of character', () {
    for (var length = 8; length <= 32; length++) {
      final password = randomPassword(length: length);
      expect(password, hasLength(length));
      for (final kind in ['[a-z]', '[A-Z]', '[0-9]', r'[!@#$%^&*]']) {
        expect(password, contains(RegExp(kind)));
      }
      expect(
        randomPassword(length: length, symbols: false),
        matches('^[a-zA-Z0-9]{$length}\$'),
      );
    }
  });
}
