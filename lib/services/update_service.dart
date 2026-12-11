import 'dart:async';
import 'package:flutter/foundation.dart';
import 'native_bridge.dart';

enum UpdateState {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  permissionRequired,
  readyToInstall,
  error,
}

class UpdateInfo {
  final bool hasUpdate;
  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String releaseNotes;
  final String downloadUrl;
  final String assetName;
  final int assetSize;

  const UpdateInfo({
    required this.hasUpdate,
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.assetName,
    required this.assetSize,
  });

  factory UpdateInfo.fromMap(Map<String, dynamic> map) {
    return UpdateInfo(
      hasUpdate: map['hasUpdate'] as bool? ?? false,
      currentVersion: map['currentVersion'] as String? ?? '1.0.0',
      latestVersion: map['latestVersion'] as String? ?? '1.0.0',
      tagName: map['tagName'] as String? ?? '',
      releaseNotes: map['releaseNotes'] as String? ?? '',
      downloadUrl: map['downloadUrl'] as String? ?? '',
      assetName: map['assetName'] as String? ?? '',
      assetSize: (map['assetSize'] as num?)?.toInt() ?? 0,
    );
  }
}

class UpdateService extends ChangeNotifier {
  final NativeBridge _bridge;
  StreamSubscription<Map<String, dynamic>>? _eventSub;

  UpdateState _state = UpdateState.idle;
  String _currentVersion = '1.0.0';
  UpdateInfo? _updateInfo;
  double _progress = 0.0;
  String _statusMessage = '';

  UpdateService(this._bridge) {
    _eventSub = _bridge.events.listen((event) {
      if (event['type'] == 'update_progress') {
        final pct = (event['progress'] as num?)?.toInt() ?? -1;
        if (pct >= 0) {
          _progress = (pct / 100.0).clamp(0.0, 1.0);
          notifyListeners();
        }
      }
    });
  }

  UpdateState get state => _state;
  String get currentVersion => _currentVersion;
  UpdateInfo? get updateInfo => _updateInfo;
  double get progress => _progress;
  String get statusMessage => _statusMessage;

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }

  Future<void> loadCurrentVersion() async {
    try {
      final info = await _bridge.getAppVersion();
      _currentVersion = info['versionName'] as String? ?? '1.0.0';
      notifyListeners();
    } catch (_) {}
  }

  Future<void> checkForUpdate({bool silent = false}) async {
    if (_state == UpdateState.checking || _state == UpdateState.downloading) {
      return;
    }
    if (!silent) {
      _state = UpdateState.checking;
      _statusMessage = 'Checking GitHub releases...';
      notifyListeners();
    }

    try {
      final raw = await _bridge.checkForUpdate();
      final info = UpdateInfo.fromMap(raw);
      _currentVersion = info.currentVersion;
      _updateInfo = info;
      if (info.hasUpdate) {
        _state = UpdateState.available;
        _statusMessage = 'Update available: v${info.latestVersion}';
      } else {
        _state = silent ? UpdateState.idle : UpdateState.upToDate;
        _statusMessage = 'You are on the latest version (v${info.currentVersion}).';
      }
    } catch (e) {
      if (!silent) {
        _state = UpdateState.error;
        _statusMessage = 'Update check failed: $e';
      }
    }
    notifyListeners();
  }

  Future<void> downloadAndInstall() async {
    final url = _updateInfo?.downloadUrl ?? '';
    if (url.isEmpty) return;

    _state = UpdateState.downloading;
    _progress = 0.0;
    _statusMessage = 'Downloading ${_updateInfo?.assetName ?? 'update'}...';
    notifyListeners();

    try {
      final res = await _bridge.downloadAndInstallUpdate(url);
      final status = res['status'] as String? ?? '';
      final msg = res['message'] as String? ?? '';
      if (status == 'permission_required') {
        _state = UpdateState.permissionRequired;
        _statusMessage = msg;
      } else if (status == 'installer_launched') {
        _state = UpdateState.readyToInstall;
        _statusMessage = msg;
      } else {
        _state = UpdateState.error;
        _statusMessage = msg.isNotEmpty ? msg : 'Failed to launch installer.';
      }
    } catch (e) {
      _state = UpdateState.error;
      _statusMessage = 'Download failed: $e';
    }
    notifyListeners();
  }

  Future<void> retryInstall() async {
    try {
      final res = await _bridge.installDownloadedUpdate();
      final status = res['status'] as String? ?? '';
      final msg = res['message'] as String? ?? '';
      if (status == 'installer_launched') {
        _state = UpdateState.readyToInstall;
        _statusMessage = msg;
      } else if (status == 'permission_required') {
        _state = UpdateState.permissionRequired;
        _statusMessage = msg;
      } else {
        _state = UpdateState.error;
        _statusMessage = msg;
      }
    } catch (e) {
      _state = UpdateState.error;
      _statusMessage = 'Install failed: $e';
    }
    notifyListeners();
  }
}
