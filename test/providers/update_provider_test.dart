import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/providers/update_provider.dart';
import 'package:ghosthub/services/update_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late int requests;
  late http.Response response;

  UpdateNotifier notifier() => UpdateNotifier(
        UpdateService(
          httpClient: MockClient((_) async {
            requests++;
            return response;
          }),
        ),
        () async => '1.0.0',
      );

  setUp(() => requests = 0);

  test('offers a newer release', () async {
    response = http.Response('{"tag_name":"v1.0.1"}', 200);
    final updates = notifier();
    await updates.check();
    expect(updates.state.status, UpdateStatus.available);
    expect(updates.state.update!.version, '1.0.1');
  });

  test('background checks are limited and fail silently', () async {
    final updates = notifier();
    response = http.Response('', 500);
    await updates.checkInBackground();
    expect(updates.state.status, UpdateStatus.idle);

    response = http.Response('{"tag_name":"v1.0.0"}', 200);
    await updates.checkInBackground();
    await updates.checkInBackground();
    expect(updates.state.status, UpdateStatus.upToDate);
    expect(requests, 2);
  });

  test('a failed manual check is reported', () async {
    response = http.Response('', 500);
    final updates = notifier();
    await updates.check();
    expect(updates.state.status, UpdateStatus.failed);
    expect(updates.state.error, isNotNull);
  });
}
