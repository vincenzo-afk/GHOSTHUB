import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/utils/gmail_variations.dart';

void main() {
  test('dotted variations reach the same inbox', () {
    final results =
        gmailVariations('J.Doe99+old@Gmail.com ', style: GmailStyle.dots);
    expect(results, hasLength(10));
    expect(results.toSet(), hasLength(10));
    for (final address in results) {
      final [name, domain] = address.split('@');
      expect(domain, 'gmail.com');
      expect(name, contains('.'));
      expect(name.replaceAll('.', ''), 'jdoe99');
      expect(name, isNot(matches(r'^\.|\.$|\.\.')));
    }
  });

  test('tags are added after the name', () {
    final results =
        gmailVariations('jdoe@googlemail.com', style: GmailStyle.plus);
    expect(results.toSet(), hasLength(10));
    expect(
      results,
      everyElement(matches(r'^jdoe\+[a-z0-9]{6}@googlemail\.com$')),
    );
  });

  test('short names have fewer variations', () {
    expect(gmailVariations('ab@gmail.com', style: GmailStyle.dots), [
      'a.b@gmail.com',
    ]);
    expect(gmailVariations('a@gmail.com', style: GmailStyle.dots), isEmpty);
  });

  test('other addresses have none', () {
    for (final address in ['', 'jdoe', 'jdoe@example.com', '...@gmail.com']) {
      for (final style in GmailStyle.values) {
        expect(gmailVariations(address, style: style), isEmpty);
      }
    }
  });
}
