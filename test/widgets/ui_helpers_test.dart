import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/widgets/ui_helpers.dart';

void main() {
  DateTime inFuture(Duration left) =>
      DateTime.now().add(left + const Duration(seconds: 5));

  test('formatExpiry picks a readable unit', () {
    expect(formatExpiry(inFuture(const Duration(minutes: 34))),
        'Expires in 34 min');
    expect(formatExpiry(inFuture(const Duration(hours: 5))), 'Expires in 5 h');
    expect(formatExpiry(inFuture(const Duration(days: 6))), 'Expires in 6 d');
    expect(formatExpiry(inFuture(Duration.zero)), 'Expires in under a minute');
    expect(formatExpiry(DateTime(2020)), 'Expired');
  });

  test('formatSize picks a readable unit', () {
    expect(formatSize(512), '512 B');
    expect(formatSize(1536), '1.5 KB');
    expect(formatSize(3 * 1024 * 1024), '3.0 MB');
  });
}
