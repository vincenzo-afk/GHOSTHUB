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

final _anchors = RegExp(
  r'''<a\b[^>]*?\bhref\s*=\s*(?:"([^"]*)"|'([^']*)')[^>]*>(.*?)</a\s*>''',
  caseSensitive: false,
  dotAll: true,
);
final _confirmWords = RegExp(
  r'\b(?:confirm|verify|activate|validate)\b',
  caseSensitive: false,
);
final _confirmPath = RegExp(
  r'(?:confirm|verif(?:y|ication)|activat(?:e|ion)|validate)',
  caseSensitive: false,
);
final _unwantedLink = RegExp(
  r'unsubscribe|opt[-_ ]?out|preferences|privacy|report|cancel',
  caseSensitive: false,
);

/// Finds the link that confirms an address or activates an account.
Uri? findConfirmLink({required String html, required String text}) {
  bool isWanted(String value) => !_unwantedLink.hasMatch(value);

  // What a link says is a better sign than its address, which is often only
  // a redirect.
  for (final match in _anchors.allMatches(html)) {
    final label = singleLine(htmlToText(match[3]!));
    final href = decodeEntities(match[1] ?? match[2]!).trim();
    final uri = Uri.tryParse(href);
    if (uri != null &&
        uri.host.isNotEmpty &&
        (uri.isScheme('https') || uri.isScheme('http')) &&
        label.length <= 60 &&
        !label.contains('://') &&
        _confirmWords.hasMatch(label) &&
        isWanted(label) &&
        isWanted(uri.path)) {
      return uri;
    }
  }
  for (final uri in extractLinks(html: html, text: text)) {
    if (_confirmPath.hasMatch(uri.path) && isWanted(uri.path)) return uri;
  }
  return null;
}

final _shownDomain = RegExp(
  r'^(?:https?://)?(?:www\.)?((?:[a-z0-9-]+\.)+[a-z]{2,})(?:[/?#:]\S*)?$',
);
final _fileName = RegExp(r'\.(?:pdf|docx?|xlsx?|zip|png|jpe?g|txt|html?)$');
final _ipAddress = RegExp(r'^(?:\d{1,3}\.){3}\d{1,3}$|:');

/// What looks suspicious about a link that a message shows as [label].
List<String> linkWarnings(Uri uri, {String label = ''}) {
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  if (host.isEmpty) return const [];
  final text = label.trim().toLowerCase();
  final shown =
      _fileName.hasMatch(text) ? null : _shownDomain.firstMatch(text)?[1];
  final isOther = shown != null &&
      shown != host &&
      !host.endsWith('.$shown') &&
      !shown.endsWith('.$host');
  return [
    if (isOther) 'The message shows $shown, but this link opens $host.',
    if (uri.userInfo.isNotEmpty)
      'The text before the @ is not the website. This link opens $host.',
    if (host.contains('xn--') || host.contains('%'))
      'The address uses letters that can imitate another website.',
    if (_ipAddress.hasMatch(host))
      'The address is a number instead of a name, which is unusual.',
    if (uri.isScheme('http'))
      'The page is not encrypted. Others could read what you enter.',
  ];
}

final _trackingParameter = RegExp(
  r'^(?:utm_\w+|mc_[ce]id|_hs(?:enc|mi)|hsctatracking|mkt_tok|fbclid|gclid|'
  r'dclid|gbraid|wbraid|msclkid|yclid|twclid|ttclid|igshid|vero_(?:id|conv)|'
  r'oly_(?:anon|enc)_id|_openstat)$',
  caseSensitive: false,
);

/// The same link without the parameters that only identify the reader.
Uri withoutTracking(Uri uri) {
  if (!uri.hasQuery) return uri;
  final parts = uri.query.split('&');
  final kept = [
    for (final part in parts)
      if (!_trackingParameter.hasMatch(part.split('=').first)) part,
  ];
  if (kept.length == parts.length) return uri;
  // Edited as text, so that everything else stays exactly as it was.
  final link = '$uri';
  final start = link.indexOf('?');
  return Uri.parse(
    '${link.substring(0, start)}'
    '${kept.isEmpty ? '' : '?${kept.join('&')}'}'
    '${uri.hasFragment ? '#${uri.fragment}' : ''}',
  );
}

/// Splits a changelog into its versions and the changes in each.
List<(String version, List<String> changes)> parseChangelog(String text) {
  final versions = <(String, List<String>)>[];
  for (final line in text.split('\n')) {
    if (line.startsWith('## ')) {
      versions.add((line.substring(3).trim(), []));
    } else if (line.startsWith('- ') && versions.isNotEmpty) {
      versions.last.$2.add(line.substring(2).trim());
    }
  }
  return versions;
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
