import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

/// A published release that is newer than the running app.
class AppUpdate {
  final String version;
  final String notes;
  final Uri page;

  /// Android package, when the release contains a verifiable one.
  final Uri? apk;
  final String? sha256;

  const AppUpdate({
    required this.version,
    required this.notes,
    required this.page,
    this.apk,
    this.sha256,
  });
}

/// Looks for new versions in the project's GitHub releases.
class UpdateService {
  static final _digest = RegExp(r'^sha256:([0-9a-f]{64})$');

  final http.Client _httpClient;

  UpdateService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  /// Returns the latest release if it is newer than [currentVersion].
  Future<AppUpdate?> check(String currentVersion) async {
    const repository = AppConfig.updateRepository;
    final response = await _httpClient.get(
      Uri.parse('https://api.github.com/repos/$repository/releases/latest'),
      headers: const {'Accept': 'application/vnd.github+json'},
    ).timeout(AppConfig.timeoutDuration);
    if (response.statusCode == 404) return null; // Nothing released yet.
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}');
    }

    final data =
        json.decode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final version = data['tag_name'].toString().replaceFirst(RegExp('^v'), '');
    if (!isNewer(version, currentVersion)) return null;

    Uri? apk;
    String? sha256;
    for (final asset in (data['assets'] as List? ?? const [])) {
      if (asset is Map && asset['name'] == AppConfig.updateAssetName) {
        final url = Uri.tryParse(asset['browser_download_url'].toString());
        final digest = _digest.firstMatch(asset['digest'].toString());
        // Without a checksum the download could not be verified.
        if (url != null &&
            digest != null &&
            url.scheme == 'https' &&
            url.host == 'github.com' &&
            url.path.startsWith('/$repository/releases/download/')) {
          apk = url;
          sha256 = digest[1];
        }
      }
    }
    return AppUpdate(
      version: version,
      notes: data['body']?.toString().trim() ?? '',
      page: Uri.parse('https://github.com/$repository/releases/latest'),
      apk: apk,
      sha256: sha256,
    );
  }

  /// Whether [candidate] is a higher `major.minor.patch` than [current].
  static bool isNewer(String candidate, String current) {
    final a = _parse(candidate);
    final b = _parse(current);
    if (a == null || b == null) return false;
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  static List<int>? _parse(String version) {
    final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(version);
    if (match == null) return null;
    return [for (var i = 1; i <= 3; i++) int.parse(match[i]!)];
  }

  void dispose() => _httpClient.close();
}
