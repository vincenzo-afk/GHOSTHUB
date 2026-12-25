import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/utils/text_tools.dart';

void main() {
  group('findVerificationCode', () {
    const found = {
      'Your verification code is 123456': '123456',
      'Use 4821 as your one-time password': '4821',
      'G-code: 123 456 expires in 10 minutes': '123456',
      'Your OTP: AB12CD': 'AB12CD',
      'In 2024 we changed things. Your code: 998877': '998877',
      'Your code is 55667. Call 18005551234 for help.': '55667',
    };
    found.forEach((text, code) {
      test('"$text"', () => expect(findVerificationCode(text), code));
    });

    for (final text in [
      'Order 123456 has shipped',
      r'Use promo code to save $5000',
      'Copyright 2025. Never share your password.',
      'Reset your password at https://example.com/123456',
      '',
    ]) {
      test('none in "$text"', () => expect(findVerificationCode(text), isNull));
    }
  });

  test('htmlToText drops markup, styles and scripts', () {
    const html = '<style>p{color:red}</style><p>Hi &amp; bye</p>'
        '<script>x()</script><div>Next&nbsp;line &#8364;5</div>';
    expect(htmlToText(html), 'Hi & bye\nNext line €5');
  });

  group('extractLinks', () {
    test('reads HTML links once each and skips other schemes', () {
      const html = '<a class="b" href="https://a.example/?x=1&amp;y=2">A</a>'
          "<a href='http://b.example/'>B</a><a href=\"mailto:x@y.z\">M</a>"
          '<a href="javascript:alert(1)">J</a>'
          '<a href="https://a.example/?x=1&amp;y=2">again</a>';
      expect(
        extractLinks(html: html, text: '').map((link) => '$link'),
        ['https://a.example/?x=1&y=2', 'http://b.example/'],
      );
    });

    test('reads plain text links without trailing punctuation', () {
      expect(
        extractLinks(html: '', text: 'Go to https://a.example/verify.')
            .single
            .toString(),
        'https://a.example/verify',
      );
    });
  });

  test('decodeEntities leaves unknown and invalid entities alone', () {
    expect(decodeEntities('&bogus; &#xD800; &#0;'), '&bogus; &#xD800; &#0;');
  });
}
