import 'dart:async';
import 'package:flutter/services.dart';

class NativeStatus {
  final bool accessibilityEnabled;
  final bool accessibilityRunning;
  final bool overlayPermission;
  final bool overlayRunning;
  final bool controllerActive;
  final bool pcBridgeConnected;
  final int pcBridgePort;
  final int androidSdk;
  final String androidRelease;
  final int screenWidth;
  final int screenHeight;

  const NativeStatus({
    this.accessibilityEnabled = false,
    this.accessibilityRunning = false,
    this.overlayPermission = false,
    this.overlayRunning = false,
    this.controllerActive = false,
    this.pcBridgeConnected = false,
    this.pcBridgePort = 27185,
    this.androidSdk = 28,
    this.androidRelease = '9',
    this.screenWidth = 1080,
    this.screenHeight = 2160,
  });

  factory NativeStatus.fromMap(Map<dynamic, dynamic> map) {
    return NativeStatus(
      accessibilityEnabled: map['accessibilityEnabled'] as bool? ?? false,
      accessibilityRunning: map['accessibilityRunning'] as bool? ?? false,
      overlayPermission: map['overlayPermission'] as bool? ?? false,
      overlayRunning: map['overlayRunning'] as bool? ?? false,
      controllerActive: map['controllerActive'] as bool? ?? false,
      pcBridgeConnected: map['pcBridgeConnected'] as bool? ?? false,
      pcBridgePort: (map['pcBridgePort'] as num?)?.toInt() ?? 27185,
      androidSdk: (map['androidSdk'] as num?)?.toInt() ?? 28,
      androidRelease: map['androidRelease'] as String? ?? '9',
      screenWidth: (map['screenWidth'] as num?)?.toInt() ?? 1080,
      screenHeight: (map['screenHeight'] as num?)?.toInt() ?? 2160,
    );
  }
}

class NativeBridge {
  static const String methodChannelName = 'com.touchkey.app/control';
  static const String eventChannelName = 'com.touchkey.app/events';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  Stream<Map<String, dynamic>>? _cachedEventStream;

  NativeBridge({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  })  : _methodChannel = methodChannel ?? const MethodChannel(methodChannelName),
        _eventChannel = eventChannel ?? const EventChannel(eventChannelName);

  Stream<Map<String, dynamic>> get events {
    _cachedEventStream ??= _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => Map<String, dynamic>.from(event as Map));
    return _cachedEventStream!;
  }

  Future<NativeStatus> getStatus() async {
    final result = await _methodChannel.invokeMapMethod<dynamic, dynamic>('getStatus');
    if (result == null) return const NativeStatus();
    return NativeStatus.fromMap(result);
  }

  Future<bool> openAccessibilitySettings() async {
    return await _methodChannel.invokeMethod<bool>('openAccessibilitySettings') ?? false;
  }

  Future<bool> requestOverlayPermission() async {
    return await _methodChannel.invokeMethod<bool>('requestOverlayPermission') ?? false;
  }

  Future<bool> startController() async {
    return await _methodChannel.invokeMethod<bool>('startController') ?? false;
  }

  Future<bool> stopController() async {
    return await _methodChannel.invokeMethod<bool>('stopController') ?? false;
  }

  Future<bool> refreshOverlay() async {
    return await _methodChannel.invokeMethod<bool>('refreshOverlay') ?? false;
  }

  Future<bool> saveProfiles(String json) async {
    return await _methodChannel.invokeMethod<bool>('saveProfiles', {'json': json}) ?? false;
  }

  Future<String?> loadProfiles() async {
    return await _methodChannel.invokeMethod<String>('loadProfiles');
  }

  Future<bool> saveActiveProfileId(String profileId) async {
    return await _methodChannel.invokeMethod<bool>(
          'saveActiveProfileId',
          {'profileId': profileId},
        ) ??
        false;
  }

  Future<String?> loadActiveProfileId() async {
    return await _methodChannel.invokeMethod<String>('loadActiveProfileId');
  }

  Future<bool> saveSettings(String json) async {
    return await _methodChannel.invokeMethod<bool>('saveSettings', {'json': json}) ?? false;
  }

  Future<String?> loadSettings() async {
    return await _methodChannel.invokeMethod<String>('loadSettings');
  }

  Future<bool> simulateKey(String keyCode, {String action = 'tap'}) async {
    return await _methodChannel.invokeMethod<bool>(
          'simulateKey',
          {'keyCode': keyCode, 'action': action},
        ) ??
        false;
  }

  Future<Map<String, dynamic>> testGesture({
    required double x,
    required double y,
    String gestureType = 'tap',
    double? endX,
    double? endY,
  }) async {
    final result = await _methodChannel.invokeMapMethod<String, dynamic>(
      'testGesture',
      {
        'x': x,
        'y': y,
        'gestureType': gestureType,
        'endX': endX ?? x,
        'endY': endY ?? y,
      },
    );
    return result ?? const {'ok': false, 'status': 'unknown'};
  }

  Future<Map<String, dynamic>> getAppVersion() async {
    final result = await _methodChannel.invokeMapMethod<String, dynamic>('getAppVersion');
    return result ?? const {'versionName': '1.0.0', 'versionCode': 1};
  }

  Future<Map<String, dynamic>> checkForUpdate() async {
    final result = await _methodChannel.invokeMapMethod<String, dynamic>('checkForUpdate');
    return result ?? const {'hasUpdate': false};
  }

  Future<Map<String, dynamic>> downloadAndInstallUpdate(String downloadUrl) async {
    final result = await _methodChannel.invokeMapMethod<String, dynamic>(
      'downloadAndInstallUpdate',
      {'downloadUrl': downloadUrl},
    );
    return result ?? const {'status': 'unknown'};
  }

  Future<Map<String, dynamic>> installDownloadedUpdate() async {
    final result = await _methodChannel.invokeMapMethod<String, dynamic>(
      'installDownloadedUpdate',
    );
    return result ?? const {'status': 'unknown'};
  }
}
