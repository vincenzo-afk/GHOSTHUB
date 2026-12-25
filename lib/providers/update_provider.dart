import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../services/update_service.dart';

enum UpdateStatus { idle, checking, upToDate, available, downloading, failed }

class UpdateState {
  final UpdateStatus status;
  final AppUpdate? update;

  /// Download progress from 0 to 1.
  final double progress;
  final String? error;

  const UpdateState({
    this.status = UpdateStatus.idle,
    this.update,
    this.progress = 0,
    this.error,
  });
}

/// Finds and installs new versions of the app.
class UpdateNotifier extends StateNotifier<UpdateState> {
  static const _checkInterval = Duration(hours: 6);

  final UpdateService _service;
  final Future<String> Function() _currentVersion;
  DateTime? _lastCheck;
  StreamSubscription<OtaEvent>? _download;

  UpdateNotifier(this._service, this._currentVersion)
      : super(const UpdateState());

  bool get _isBusy =>
      state.status == UpdateStatus.checking ||
      state.status == UpdateStatus.downloading;

  /// Checks in the background; failures stay silent and are retried later.
  Future<void> checkInBackground() async {
    final lastCheck = _lastCheck;
    if (kIsWeb || // A web build is always the deployed version.
        lastCheck != null &&
            DateTime.now().difference(lastCheck) < _checkInterval) {
      return;
    }
    await check(silent: true);
  }

  Future<void> check({bool silent = false}) async {
    if (_isBusy) return;
    final previous = state;
    if (!silent) state = const UpdateState(status: UpdateStatus.checking);
    try {
      final update = await _service.check(await _currentVersion());
      _lastCheck = DateTime.now();
      if (!mounted || state.status == UpdateStatus.downloading) return;
      state = update == null
          ? const UpdateState(status: UpdateStatus.upToDate)
          : UpdateState(status: UpdateStatus.available, update: update);
    } catch (_) {
      if (!mounted || silent) return;
      state = UpdateState(
        status: UpdateStatus.failed,
        update: previous.update,
        error: 'Could not check for updates. Try again later.',
      );
    }
  }

  /// Installs the update on Android and opens the download page elsewhere.
  Future<void> install() async {
    final update = state.update;
    if (update == null || _isBusy) return;

    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        update.apk == null) {
      await _openPage(update);
      return;
    }

    state = UpdateState(status: UpdateStatus.downloading, update: update);
    await _download?.cancel();
    try {
      _download = OtaUpdate()
          .execute(
            update.apk.toString(),
            destinationFilename: AppConfig.updateAssetName,
            sha256checksum: update.sha256,
          )
          .listen((event) => _onDownload(update, event));
    } catch (_) {
      _fail(update, 'The update could not be downloaded.');
    }
  }

  void _onDownload(AppUpdate update, OtaEvent event) {
    if (!mounted) return;
    switch (event.status) {
      case OtaStatus.DOWNLOADING:
        final percent = double.tryParse(event.value ?? '') ?? 0;
        state = UpdateState(
          status: UpdateStatus.downloading,
          update: update,
          progress: (percent / 100).clamp(0, 1),
        );
      case OtaStatus.INSTALLING:
        // Android shows its own installer; cancelling it returns here.
        state = UpdateState(status: UpdateStatus.available, update: update);
      case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
        _fail(update, 'Allow Ghosthub to install apps, then try again.');
      case OtaStatus.CHECKSUM_ERROR:
        _fail(update, 'The download was damaged. Please try again.');
      default:
        _fail(update, 'The update could not be downloaded.');
    }
  }

  Future<void> _openPage(AppUpdate update) async {
    var opened = false;
    try {
      opened = await launchUrl(
        update.page,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Reported below.
    }
    if (!opened) _fail(update, 'The download page could not be opened.');
  }

  void _fail(AppUpdate update, String error) {
    if (!mounted) return;
    state = UpdateState(
      status: UpdateStatus.failed,
      update: update,
      error: error,
    );
  }

  @override
  void dispose() {
    _download?.cancel();
    super.dispose();
  }
}

final appVersionProvider = FutureProvider<String>(
  (ref) async => (await PackageInfo.fromPlatform()).version,
);

final updateServiceProvider = Provider<UpdateService>((ref) {
  final service = UpdateService();
  ref.onDispose(service.dispose);
  return service;
});

final updateProvider = StateNotifierProvider<UpdateNotifier, UpdateState>(
  (ref) => UpdateNotifier(
    ref.watch(updateServiceProvider),
    () => ref.read(appVersionProvider.future),
  ),
);
