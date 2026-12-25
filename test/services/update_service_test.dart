import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/services/update_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('isNewer compares versions numerically', () {
    expect(UpdateService.isNewer('1.10.0', '1.9.9'), isTrue);
    expect(UpdateService.isNewer('2.0.0', '1.9.9'), isTrue);
    expect(UpdateService.isNewer('1.1.0', '1.1.0'), isFalse);
    expect(UpdateService.isNewer('1.0.9', '1.1.0'), isFalse);
    expect(UpdateService.isNewer('nightly', '1.1.0'), isFalse);
  });

  UpdateService service({
    String url = 'https://github.com/vincenzo-afk/GHOSTHUB/releases/download/'
        'v2.0.0/GhostHub.apk',
    String? digest,
    int status = 200,
  }) =>
      UpdateService(
        httpClient: MockClient(
          (_) async => http.Response(
            json.encode({
              'tag_name': 'v2.0.0',
              'body': 'Notes',
              'assets': [
                {
                  'name': 'GhostHub.apk',
                  'browser_download_url': url,
                  'digest': digest ?? 'sha256:${'a' * 64}',
                },
              ],
            }),
            status,
          ),
        ),
      );

  test('returns the package and checksum of a newer release', () async {
    final update = await service().check('1.0.0');
    expect(update!.version, '2.0.0');
    expect(update.apk!.path, endsWith('GhostHub.apk'));
    expect(update.sha256, 'a' * 64);
  });

  test('ignores packages from elsewhere or without a checksum', () async {
    final foreign =
        await service(url: 'https://evil.example/GhostHub.apk').check('1.0.0');
    expect(foreign!.apk, isNull);
    final unverified = await service(digest: '').check('1.0.0');
    expect(unverified!.apk, isNull);
  });

  test('reports nothing when current or unreleased', () async {
    expect(await service().check('2.0.0'), isNull);
    expect(await service(status: 404).check('1.0.0'), isNull);
  });
}
