/// Pure text helpers shared by the models and widgets.
library;

final _styleBlocks = RegExp(
  r'<(style|script|head|title)\b[^>]*>.*?</\1\s*>|<!--.*?-->',
  caseSensitive: false,
  dotAll: true,
);
final _lineBreakTags = RegExp(
  r'<br\s*/?>|</(?:p|div|tr|li|h[1-6]|table|blockquote)\s*>',
  caseSensitive: false,
);
final _tags = RegExp(r'<[^>]*>');
final _entity = RegExp(r'&(#x[0-9a-fA-F]{1,6}|#\d{1,7}|[a-zA-Z]{2,8});');
final _horizontalSpace = RegExp(r'[ \t\u00a0\u200b\u200c\u034f\ufeff]+');
final _lineEdges = RegExp(r' ?\n ?');
final _blankLines = RegExp(r'\s*\n\s*\n\s*');
final _whitespace = RegExp(r'\s+');

const _entities = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': ' ',
  'laquo': '«',
  'raquo': '»',
  'copy': '©',
  'reg': '®',
  'hellip': '…',
  'mdash': '—',
  'ndash': '–',
  'lsquo': '‘',
  'rsquo': '’',
  'ldquo': '“',
  'rdquo': '”',
  'bull': '•',
  'zwnj': '',
};

/// Decodes the HTML entities that commonly appear in mail.
String decodeEntities(String input) {
  if (!input.contains('&')) return input;
  return input.replaceAllMapped(_entity, (match) {
    final name = match[1]!;
    if (name.startsWith('#')) {
      final hex = name.startsWith('#x');
      final code = int.tryParse(name.substring(hex ? 2 : 1), radix: hex ? 16 : 10);
      final valid = code != null &&
          code > 0 &&
          code <= 0x10ffff &&
          (code < 0xd800 || code > 0xdfff);
      return valid ? String.fromCharCode(code) : match[0]!;
    }
    return _entities[name] ?? match[0]!;
  });
}

/// Converts HTML mail to readable plain text.
String htmlToText(String html) {
  final text = html
      .replaceAll(_styleBlocks, ' ')
      .replaceAll(_lineBreakTags, '\n')
      .replaceAll(_tags, '');
  return decodeEntities(text)
      .replaceAll(_horizontalSpace, ' ')
      .replaceAll(_lineEdges, '\n')
      .replaceAll(_blankLines, '\n\n')
      .trim();
}

final _hrefs = RegExp(
  r'''<a\b[^>]*?\bhref\s*=\s*(?:"([^"]*)"|'([^']*)')''',
  caseSensitive: false,
);
final _plainLinks = RegExp(r'''https?://[^\s<>"')\]]+''');

/// Web links in a message, without duplicates, in order of appearance.
List<Uri> extractLinks({required String html, required String text}) {
  final found = html.isNotEmpty
      ? _hrefs.allMatches(html).map((m) => decodeEntities(m[1] ?? m[2]!))
      : _plainLinks
          .allMatches(text)
          .map((m) => m[0]!.replaceFirst(RegExp(r'[.,;:!?]+$'), ''));
  return {
    for (final link in found)
      if (Uri.tryParse(link.trim()) case final uri?
          when uri.host.isNotEmpty &&
              (uri.isScheme('https') || uri.isScheme('http')))
        uri,
  }.toList();
}

/// Collapses whitespace so text fits on a single preview line.
String singleLine(String input, {int maxLength = 140}) {
  // Only a prefix is inspected, so long bodies stay cheap to preview.
  final head = input.length > maxLength * 4
      ? input.substring(0, maxLength * 4)
      : input;
  final line = head.replaceAll(_whitespace, ' ').trim();
  return line.length > maxLength ? '${line.substring(0, maxLength)}…' : line;
}

final _codeKeyword = RegExp(
  r'\b(?:codes?|otp|pin|passcode|password|verification|verify|one[- ]time|2fa)\b',
  caseSensitive: false,
);
final _codeCandidate = RegExp(
  r'(?<![\w.,#/$€£₹+&=:%@-])'
  r'(\d{3}[ -]\d{3}|\d{4,8}|(?=[A-Z0-9]*\d)(?=[A-Z0-9]*[A-Z])[A-Z0-9]{5,8})'
  r'(?![\w/%@-]|[.,:]\d)',
);
final _year = RegExp(r'^(?:19|20)\d\d$');

/// Finds a sign-in or verification code near a word that announces one.
String? findVerificationCode(String text) {
  final source = text.length > 4000 ? text.substring(0, 4000) : text;
  final keywords = _codeKeyword.allMatches(source).toList();
  if (keywords.isEmpty) return null;

  String? best;
  var bestDistance = 121;
  for (final match in _codeCandidate.allMatches(source)) {
    final value = match[1]!;
    if (_year.hasMatch(value)) continue;
    for (final keyword in keywords) {
      // Codes normally follow the keyword, so text before it counts double.
      final distance = match.start >= keyword.end
          ? match.start - keyword.end
          : (keyword.start - match.end) * 2;
      if (distance >= 0 && distance < bestDistance) {
        bestDistance = distance;
        best = value;
      }
    }
  }
  return best?.replaceAll(RegExp('[ -]'), '');
}
