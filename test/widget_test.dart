import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:touchkey/main.dart';
import 'package:touchkey/models/game_profile.dart';
import 'package:touchkey/models/key_mapping.dart';
import 'package:touchkey/services/mapping_service.dart';
import 'package:touchkey/services/native_bridge.dart';
import 'package:touchkey/services/profile_service.dart';
import 'package:touchkey/services/update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('KeyMapping serialization & coordinate conversion', () {
    test('serializes and deserializes all fields accurately', () {
      const original = KeyMapping(
        id: 'm1',
        actionName: 'Fire',
        keyCode: 'MOUSE_LEFT',
        gestureType: GestureType.hold,
        x: 0.84,
        y: 0.72,
        endX: 0.84,
        endY: 0.72,
        size: 62,
        durationMs: 120,
        enabled: true,
        requireShift: true,
        requireCtrl: false,
        requireAlt: true,
      );

      final json = original.toJson();
      final decoded = KeyMapping.fromJson(json);

      expect(decoded.id, original.id);
      expect(decoded.actionName, original.actionName);
      expect(decoded.keyCode, 'MOUSE_LEFT');
      expect(decoded.gestureType, GestureType.hold);
      expect(decoded.x, closeTo(0.84, 0.0001));
      expect(decoded.y, closeTo(0.72, 0.0001));
      expect(decoded.size, 62);
      expect(decoded.durationMs, 120);
      expect(decoded.requireShift, isTrue);
      expect(decoded.requireCtrl, isFalse);
      expect(decoded.requireAlt, isTrue);
    });

    test('converts normalized coordinates to screen pixels and back', () {
      const mapping = KeyMapping(
        id: 'm_coord',
        actionName: 'Jump',
        keyCode: 'SPACE',
        x: 0.5,
        y: 0.25,
      );

      const motoG6Landscape = Size(2160, 1080);
      final px = mapping.toScreenOffset(motoG6Landscape);
      expect(px.dx, closeTo(1080.0, 0.01));
      expect(px.dy, closeTo(270.0, 0.01));

      final back = KeyMapping.normalizeOffset(px, motoG6Landscape);
      expect(back.dx, closeTo(0.5, 0.001));
      expect(back.dy, closeTo(0.25, 0.001));
    });
  });

  group('GameProfile & Mapping validation', () {
    test('default Free Fire profile contains all expected keys', () {
      final ff = GameProfile.defaultFreeFire();
      final keys = ff.mappings.map((m) => m.keyCode).toSet();
      expect(keys, containsAll(['W', 'A', 'S', 'D', 'SPACE', 'R', 'F', 'MOUSE_LEFT', 'MOUSE_RIGHT']));

      final encoded = GameProfile.encodeList([ff]);
      final decoded = GameProfile.decodeList(encoded);
      expect(decoded.length, 1);
      expect(decoded.first.name, 'Free Fire (Default)');
      expect(decoded.first.mappings.length, 9);
    });

    test('validates invalid fields and duplicate enabled keys', () async {
      const emptyName = KeyMapping(
        id: 'bad1',
        actionName: '',
        keyCode: 'W',
        x: 0.5,
        y: 0.5,
      );
      expect(emptyName.validate(), isNotNull);

      const outOfBounds = KeyMapping(
        id: 'bad2',
        actionName: 'Test',
        keyCode: 'E',
        x: 1.5,
        y: 0.5,
      );
      expect(outOfBounds.validate(), isNotNull);

      final bridge = NativeBridge();
      final profileService = ProfileService(bridge);
      final mappingService = MappingService(profileService);

      final duplicateW = KeyMapping(
        id: 'dup_w',
        actionName: 'Duplicate W',
        keyCode: 'W',
        x: 0.3,
        y: 0.3,
      );
      final err = await mappingService.addMapping(duplicateW);
      expect(err, contains('already assigned'));
    });
  });

  group('Flutter-to-Kotlin MethodChannel & Persistence', () {
    late Map<String, dynamic> fakePrefs;
    late List<MethodCall> recordedCalls;
    const channel = MethodChannel(NativeBridge.methodChannelName);

    setUp(() {
      fakePrefs = {};
      recordedCalls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        recordedCalls.add(call);
        switch (call.method) {
          case 'getStatus':
            return {
              'accessibilityEnabled': true,
              'accessibilityRunning': true,
              'overlayPermission': true,
              'overlayRunning': false,
              'controllerActive': false,
              'pcBridgeConnected': false,
              'pcBridgePort': 27185,
              'androidSdk': 28,
              'androidRelease': '9',
              'screenWidth': 1080,
              'screenHeight': 2160,
            };
          case 'saveProfiles':
            fakePrefs['profiles'] = (call.arguments as Map)['json'];
            return true;
          case 'loadProfiles':
            return fakePrefs['profiles'] as String?;
          case 'saveActiveProfileId':
            fakePrefs['activeId'] = (call.arguments as Map)['profileId'];
            return true;
          case 'loadActiveProfileId':
            return fakePrefs['activeId'] as String?;
          case 'saveSettings':
            fakePrefs['settings'] = (call.arguments as Map)['json'];
            return true;
          case 'loadSettings':
            return fakePrefs['settings'] as String?;
          case 'startController':
            return true;
          case 'simulateKey':
            return true;
          case 'testGesture':
            return {'ok': true, 'status': 'completed'};
          case 'getAppVersion':
            return {'versionName': '1.0.0', 'versionCode': 1};
          case 'checkForUpdate':
            return {
              'hasUpdate': true,
              'currentVersion': '1.0.0',
              'latestVersion': '1.0.2',
              'tagName': 'v1.0.2',
              'releaseNotes': 'Added auto-update',
              'downloadUrl': 'https://example.com/touchkey-v1.0.2-release.apk',
              'assetName': 'touchkey-v1.0.2-release.apk',
              'assetSize': 20000000,
            };
          case 'downloadAndInstallUpdate':
            return {'status': 'installer_launched', 'message': 'Opened installer'};
          default:
            return true;
        }
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('NativeBridge communicates status, controller start, and gesture test', () async {
      final bridge = NativeBridge(methodChannel: channel);
      final status = await bridge.getStatus();
      expect(status.accessibilityEnabled, isTrue);
      expect(status.androidSdk, 28);
      expect(status.screenWidth, 1080);

      expect(await bridge.startController(), isTrue);
      expect(await bridge.simulateKey('W'), isTrue);
      final gestureRes = await bridge.testGesture(x: 0.5, y: 0.5);
      expect(gestureRes['ok'], isTrue);
      expect(recordedCalls.map((c) => c.method), containsAll([
        'getStatus',
        'startController',
        'simulateKey',
        'testGesture',
      ]));
    });

    test('ProfileService persists profiles and settings across reloads', () async {
      final bridge = NativeBridge(methodChannel: channel);
      final service1 = ProfileService(bridge);
      await service1.load();
      expect(service1.profiles.length, 1);

      await service1.createProfile(name: 'PUBG Mobile', packageName: 'com.tencent.ig');
      await service1.updateSettings(
        const ControllerSettings(
          inputSource: 'scrcpy',
          overlayOpacity: 0.55,
          buttonSize: 64,
          mouseSensitivity: 1.5,
        ),
      );

      final service2 = ProfileService(bridge);
      await service2.load();
      expect(service2.profiles.length, 2);
      expect(service2.activeProfile.name, 'PUBG Mobile');
      expect(service2.settings.inputSource, 'scrcpy');
      expect(service2.settings.overlayOpacity, closeTo(0.55, 0.001));
      expect(jsonDecode(fakePrefs['settings'] as String)['buttonSize'], 64.0);
    });

    testWidgets('TouchKeyApp renders Dashboard with branding and controls', (tester) async {
      final bridge = NativeBridge(methodChannel: channel);
      final profileService = ProfileService(bridge);
      await profileService.load();
      final mappingService = MappingService(profileService);

      await tester.pumpWidget(
        TouchKeyApp(
          nativeBridge: bridge,
          profileService: profileService,
          mappingService: mappingService,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TouchKey'), findsOneWidget);
      expect(find.text('Update Available: v1.0.2'), findsOneWidget);
      expect(find.text('Start Controller'), findsOneWidget);
      expect(find.text('Configure Controls'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Game Profiles'), 200);
      expect(find.text('Game Profiles'), findsOneWidget);
    });

    test('UpdateService detects release update and launches installer', () async {
      final bridge = NativeBridge(methodChannel: channel);
      final updater = UpdateService(bridge);
      await updater.checkForUpdate();
      expect(updater.state, UpdateState.available);
      expect(updater.updateInfo?.latestVersion, '1.0.2');

      await updater.downloadAndInstall();
      expect(updater.state, UpdateState.readyToInstall);
      updater.dispose();
    });
  });
}
