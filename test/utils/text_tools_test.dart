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

  group('findConfirmLink', () {
    String? find(String html, [String text = '']) =>
        findConfirmLink(html: html, text: text)?.toString();

    test('goes by what a link says', () {
      expect(
        find('<a href="https://a.example/">Home</a>'
            '<a class="b" href="https://t.example/c/9?a=1&amp;b=2" id="x">'
            '<b>Verify</b> your email</a>'),
        'https://t.example/c/9?a=1&b=2',
      );
    });

    test('goes by the address in plain text', () {
      expect(
        find('', 'Open https://a.example/verify-email?token=abc to finish.'),
        'https://a.example/verify-email?token=abc',
      );
    });

    test('ignores other links', () {
      expect(
        find('<a href="https://a.example/u">Confirm unsubscribe</a>'
            '<a href="https://a.example/unsubscribe/confirm">Leave</a>'
            '<a href="javascript:x()">Verify</a>'
            '<a href="https://a.example/shop">Shop now</a>'),
        isNull,
      );
    });
  });

  group('linkWarnings', () {
    List<String> warnings(String link, [String label = '']) =>
        linkWarnings(Uri.parse(link), label: label);

    test('finds text that names another website', () {
      expect(
        warnings('https://evil.example/x', 'https://www.bank.com/login').single,
        'The message shows bank.com, but this link opens evil.example.',
      );
      for (final (link, label) in [
        ('https://www.bank.com/a', 'bank.com'),
        ('https://mail.bank.com/a', 'BANK.com/a'),
        ('https://bank.com/', 'www.bank.com'),
        ('https://files.example/1', 'invoice.pdf'),
        ('https://bank.com/', 'Sign in. Now'),
      ]) {
        expect(warnings(link, label), isEmpty, reason: '$link $label');
      }
    });

    test('finds unusual addresses', () {
      expect(warnings('https://bank.com@evil.example/').single, contains('@'));
      expect(warnings('https://xn--pple-43d.com').single, contains('imitate'));
      expect(warnings('https://\u0430pple.com').single, contains('imitate'));
      expect(warnings('https://192.168.0.1/a').single, contains('number'));
      expect(warnings('http://a.example').single, contains('not encrypted'));
      expect(warnings('mailto:a@b.example'), isEmpty);
    });
  });

  group('withoutTracking', () {
    const cases = {
      'https://a.example/p?utm_source=x&utm_medium=y': 'https://a.example/p',
      'https://a.example/p?id=1&fbclid=z&t=a%2Bb#top':
          'https://a.example/p?id=1&t=a%2Bb#top',
      'https://a.example/verify?token=a==&email=x%40y.z':
          'https://a.example/verify?token=a==&email=x%40y.z',
      'https://a.example/p': 'https://a.example/p',
    };
    cases.forEach((link, clean) {
      test(link, () => expect('${withoutTracking(Uri.parse(link))}', clean));
    });
  });

  test('parseChangelog reads versions and changes', () {
    const text = '# Changelog\n\nIntro\n- not a change\n\n'
        '## 2.0.0\r\n\n- One\r\n- Two\n\n## 1.0.0\n\n- Old\n';
    final versions = parseChangelog(text);
    expect(versions.map((version) => version.$1), ['2.0.0', '1.0.0']);
    expect(versions.first.$2, ['One', 'Two']);
  });

  test('decodeEntities leaves unknown and invalid entities alone', () {
    expect(decodeEntities('&bogus; &#xD800; &#0;'), '&bogus; &#xD800; &#0;');
  });
}
