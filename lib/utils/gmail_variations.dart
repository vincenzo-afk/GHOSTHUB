import 'dart:math';

/// How a Gmail address is varied without changing who receives its mail.
enum GmailStyle { dots, plus }

final _gmail = RegExp(
  r'^([a-z0-9.]+)(?:\+[^@\s]*)?@((?:gmail|googlemail)\.com)$',
);

/// Whether [address] is a Gmail address that can be varied.
bool isGmailAddress(String address) =>
    _gmail.hasMatch(address.trim().toLowerCase());

/// Up to [count] different spellings of a Gmail [address] that all reach the
/// same inbox, or none when it is not a Gmail address.
List<String> gmailVariations(
  String address, {
  required GmailStyle style,
  int count = 10,
  Random? random,
}) {
  final match = _gmail.firstMatch(address.trim().toLowerCase());
  if (match == null) return const [];
  final name = match[1]!.replaceAll('.', '');
  final domain = match[2]!;
  if (name.isEmpty) return const [];
  final source = random ?? Random.secure();

  final results = <String>{};
  if (style == GmailStyle.plus) {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    while (results.length < count) {
      final tag = [
        for (var i = 0; i < 6; i++) chars[source.nextInt(chars.length)],
      ].join();
      results.add('$name+$tag@$domain');
    }
    return results.toList();
  }

  // One optional dot between any two letters, but at least one in all.
  final gaps = name.length - 1;
  final possible = gaps >= 20 ? count : min(count, (1 << gaps) - 1);
  while (results.length < possible) {
    final spelled = StringBuffer(name[0]);
    for (var i = 1; i < name.length; i++) {
      if (source.nextInt(3) == 0) spelled.write('.');
      spelled.write(name[i]);
    }
    if (spelled.length > name.length) results.add('$spelled@$domain');
  }
  return results.toList();
}
