import 'dart:convert';
import 'key_mapping.dart';

class GameProfile {
  final String id;
  final String name;
  final String packageName;
  final List<KeyMapping> mappings;
  final String updatedAtIso;

  const GameProfile({
    required this.id,
    required this.name,
    this.packageName = '',
    required this.mappings,
    required this.updatedAtIso,
  });

  GameProfile copyWith({
    String? id,
    String? name,
    String? packageName,
    List<KeyMapping>? mappings,
    String? updatedAtIso,
  }) {
    return GameProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      packageName: packageName ?? this.packageName,
      mappings: mappings ?? this.mappings,
      updatedAtIso: updatedAtIso ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'packageName': packageName,
        'mappings': mappings.map((m) => m.toJson()).toList(),
        'updatedAtIso': updatedAtIso,
      };

  factory GameProfile.fromJson(Map<String, dynamic> json) {
    final rawMappings = json['mappings'] as List<dynamic>? ?? const [];
    return GameProfile(
      id: json['id'] as String? ?? 'profile_${DateTime.now().millisecondsSinceEpoch}',
      name: json['name'] as String? ?? 'Untitled Profile',
      packageName: json['packageName'] as String? ?? '',
      mappings: rawMappings
          .whereType<Map<String, dynamic>>()
          .map(KeyMapping.fromJson)
          .toList(),
      updatedAtIso: json['updatedAtIso'] as String? ?? DateTime.now().toIso8601String(),
    );
  }

  static String encodeList(List<GameProfile> profiles) {
    return jsonEncode(profiles.map((p) => p.toJson()).toList());
  }

  static List<GameProfile> decodeList(String jsonStr) {
    final decoded = jsonDecode(jsonStr) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(GameProfile.fromJson)
        .toList();
  }

  static List<KeyMapping> defaultFreeFireMappings() {
    return const [
      KeyMapping(
        id: 'ff_move_forward',
        actionName: 'Move forward',
        keyCode: 'W',
        gestureType: GestureType.swipe,
        x: 0.18,
        y: 0.70,
        endX: 0.18,
        endY: 0.54,
        durationMs: 260,
        size: 52,
      ),
      KeyMapping(
        id: 'ff_move_left',
        actionName: 'Move left',
        keyCode: 'A',
        gestureType: GestureType.swipe,
        x: 0.18,
        y: 0.70,
        endX: 0.10,
        endY: 0.70,
        durationMs: 260,
        size: 52,
      ),
      KeyMapping(
        id: 'ff_move_backward',
        actionName: 'Move backward',
        keyCode: 'S',
        gestureType: GestureType.swipe,
        x: 0.18,
        y: 0.70,
        endX: 0.18,
        endY: 0.85,
        durationMs: 260,
        size: 52,
      ),
      KeyMapping(
        id: 'ff_move_right',
        actionName: 'Move right',
        keyCode: 'D',
        gestureType: GestureType.swipe,
        x: 0.18,
        y: 0.70,
        endX: 0.26,
        endY: 0.70,
        durationMs: 260,
        size: 52,
      ),
      KeyMapping(
        id: 'ff_jump',
        actionName: 'Jump',
        keyCode: 'SPACE',
        gestureType: GestureType.tap,
        x: 0.90,
        y: 0.56,
        durationMs: 70,
        size: 50,
      ),
      KeyMapping(
        id: 'ff_reload',
        actionName: 'Reload',
        keyCode: 'R',
        gestureType: GestureType.tap,
        x: 0.79,
        y: 0.82,
        durationMs: 70,
        size: 46,
      ),
      KeyMapping(
        id: 'ff_interact',
        actionName: 'Interact',
        keyCode: 'F',
        gestureType: GestureType.tap,
        x: 0.68,
        y: 0.55,
        durationMs: 70,
        size: 46,
      ),
      KeyMapping(
        id: 'ff_fire',
        actionName: 'Fire',
        keyCode: 'MOUSE_LEFT',
        gestureType: GestureType.hold,
        x: 0.84,
        y: 0.72,
        durationMs: 120,
        size: 62,
      ),
      KeyMapping(
        id: 'ff_scope',
        actionName: 'Scope',
        keyCode: 'MOUSE_RIGHT',
        gestureType: GestureType.tap,
        x: 0.91,
        y: 0.38,
        durationMs: 70,
        size: 50,
      ),
    ];
  }

  factory GameProfile.defaultFreeFire() {
    return GameProfile(
      id: 'default_free_fire',
      name: 'Free Fire (Default)',
      packageName: 'com.dts.freefireth',
      mappings: defaultFreeFireMappings(),
      updatedAtIso: DateTime.now().toIso8601String(),
    );
  }
}

class ControllerSettings {
  final String inputSource; // 'physical', 'scrcpy', 'both'
  final double overlayOpacity;
  final double buttonSize;
  final double mouseSensitivity;
  final bool showTargetMarkers;
  final bool autoStartOnBoot;

  const ControllerSettings({
    this.inputSource = 'both',
    this.overlayOpacity = 0.75,
    this.buttonSize = 48.0,
    this.mouseSensitivity = 1.0,
    this.showTargetMarkers = true,
    this.autoStartOnBoot = false,
  });

  ControllerSettings copyWith({
    String? inputSource,
    double? overlayOpacity,
    double? buttonSize,
    double? mouseSensitivity,
    bool? showTargetMarkers,
    bool? autoStartOnBoot,
  }) {
    return ControllerSettings(
      inputSource: inputSource ?? this.inputSource,
      overlayOpacity: overlayOpacity ?? this.overlayOpacity,
      buttonSize: buttonSize ?? this.buttonSize,
      mouseSensitivity: mouseSensitivity ?? this.mouseSensitivity,
      showTargetMarkers: showTargetMarkers ?? this.showTargetMarkers,
      autoStartOnBoot: autoStartOnBoot ?? this.autoStartOnBoot,
    );
  }

  Map<String, dynamic> toJson() => {
        'inputSource': inputSource,
        'overlayOpacity': overlayOpacity,
        'buttonSize': buttonSize,
        'mouseSensitivity': mouseSensitivity,
        'showTargetMarkers': showTargetMarkers,
        'autoStartOnBoot': autoStartOnBoot,
      };

  factory ControllerSettings.fromJson(Map<String, dynamic> json) {
    return ControllerSettings(
      inputSource: json['inputSource'] as String? ?? 'both',
      overlayOpacity:
          ((json['overlayOpacity'] as num?)?.toDouble() ?? 0.75).clamp(0.15, 1.0),
      buttonSize:
          ((json['buttonSize'] as num?)?.toDouble() ?? 48.0).clamp(28.0, 96.0),
      mouseSensitivity:
          ((json['mouseSensitivity'] as num?)?.toDouble() ?? 1.0).clamp(0.2, 3.0),
      showTargetMarkers: json['showTargetMarkers'] as bool? ?? true,
      autoStartOnBoot: json['autoStartOnBoot'] as bool? ?? false,
    );
  }
}
