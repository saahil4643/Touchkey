import 'dart:ui';

enum GestureType {
  tap,
  longPress,
  swipe,
  hold;

  String get label {
    switch (this) {
      case GestureType.tap:
        return 'Tap';
      case GestureType.longPress:
        return 'Long Press';
      case GestureType.swipe:
        return 'Swipe';
      case GestureType.hold:
        return 'Hold';
    }
  }

  static GestureType fromString(String? value) {
    switch (value) {
      case 'longPress':
        return GestureType.longPress;
      case 'swipe':
        return GestureType.swipe;
      case 'hold':
        return GestureType.hold;
      case 'tap':
      default:
        return GestureType.tap;
    }
  }
}

class KeyMapping {
  final String id;
  final String actionName;
  final String keyCode;
  final GestureType gestureType;
  final double x;
  final double y;
  final double endX;
  final double endY;
  final double size;
  final int durationMs;
  final bool enabled;
  final bool requireShift;
  final bool requireCtrl;
  final bool requireAlt;

  const KeyMapping({
    required this.id,
    required this.actionName,
    required this.keyCode,
    this.gestureType = GestureType.tap,
    required this.x,
    required this.y,
    double? endX,
    double? endY,
    this.size = 48.0,
    this.durationMs = 80,
    this.enabled = true,
    this.requireShift = false,
    this.requireCtrl = false,
    this.requireAlt = false,
  })  : endX = endX ?? x,
        endY = endY ?? y;

  Offset toScreenOffset(Size screenSize) {
    return Offset(
      (x.clamp(0.0, 1.0)) * screenSize.width,
      (y.clamp(0.0, 1.0)) * screenSize.height,
    );
  }

  Offset toEndScreenOffset(Size screenSize) {
    return Offset(
      (endX.clamp(0.0, 1.0)) * screenSize.width,
      (endY.clamp(0.0, 1.0)) * screenSize.height,
    );
  }

  static Offset normalizeOffset(Offset position, Size screenSize) {
    if (screenSize.width <= 0 || screenSize.height <= 0) {
      return const Offset(0.5, 0.5);
    }
    return Offset(
      (position.dx / screenSize.width).clamp(0.0, 1.0),
      (position.dy / screenSize.height).clamp(0.0, 1.0),
    );
  }

  String? validate() {
    if (actionName.trim().isEmpty) {
      return 'Action name cannot be empty.';
    }
    if (keyCode.trim().isEmpty) {
      return 'Key or mouse button must be assigned.';
    }
    if (x < 0.0 || x > 1.0 || y < 0.0 || y > 1.0) {
      return 'Coordinates must be between 0.0 and 1.0.';
    }
    if (gestureType == GestureType.swipe &&
        (endX < 0.0 || endX > 1.0 || endY < 0.0 || endY > 1.0)) {
      return 'Swipe end coordinates must be between 0.0 and 1.0.';
    }
    if (durationMs < 20 || durationMs > 5000) {
      return 'Duration must be between 20 ms and 5000 ms.';
    }
    if (size < 24.0 || size > 120.0) {
      return 'Marker size must be between 24 dp and 120 dp.';
    }
    return null;
  }

  KeyMapping copyWith({
    String? id,
    String? actionName,
    String? keyCode,
    GestureType? gestureType,
    double? x,
    double? y,
    double? endX,
    double? endY,
    double? size,
    int? durationMs,
    bool? enabled,
    bool? requireShift,
    bool? requireCtrl,
    bool? requireAlt,
  }) {
    return KeyMapping(
      id: id ?? this.id,
      actionName: actionName ?? this.actionName,
      keyCode: keyCode ?? this.keyCode,
      gestureType: gestureType ?? this.gestureType,
      x: x ?? this.x,
      y: y ?? this.y,
      endX: endX ?? this.endX,
      endY: endY ?? this.endY,
      size: size ?? this.size,
      durationMs: durationMs ?? this.durationMs,
      enabled: enabled ?? this.enabled,
      requireShift: requireShift ?? this.requireShift,
      requireCtrl: requireCtrl ?? this.requireCtrl,
      requireAlt: requireAlt ?? this.requireAlt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'actionName': actionName,
        'keyCode': keyCode.toUpperCase(),
        'gestureType': gestureType.name,
        'x': x,
        'y': y,
        'endX': endX,
        'endY': endY,
        'size': size,
        'durationMs': durationMs,
        'enabled': enabled,
        'requireShift': requireShift,
        'requireCtrl': requireCtrl,
        'requireAlt': requireAlt,
      };

  factory KeyMapping.fromJson(Map<String, dynamic> json) {
    final x = (json['x'] as num?)?.toDouble() ?? 0.5;
    final y = (json['y'] as num?)?.toDouble() ?? 0.5;
    return KeyMapping(
      id: json['id'] as String? ?? 'map_${DateTime.now().microsecondsSinceEpoch}',
      actionName: json['actionName'] as String? ?? 'Action',
      keyCode: (json['keyCode'] as String? ?? '').toUpperCase(),
      gestureType: GestureType.fromString(json['gestureType'] as String?),
      x: x.clamp(0.0, 1.0),
      y: y.clamp(0.0, 1.0),
      endX: ((json['endX'] as num?)?.toDouble() ?? x).clamp(0.0, 1.0),
      endY: ((json['endY'] as num?)?.toDouble() ?? y).clamp(0.0, 1.0),
      size: ((json['size'] as num?)?.toDouble() ?? 48.0).clamp(24.0, 120.0),
      durationMs: ((json['durationMs'] as num?)?.toInt() ?? 80).clamp(20, 5000),
      enabled: json['enabled'] as bool? ?? true,
      requireShift: json['requireShift'] as bool? ?? false,
      requireCtrl: json['requireCtrl'] as bool? ?? false,
      requireAlt: json['requireAlt'] as bool? ?? false,
    );
  }

  String get displayKey {
    final parts = <String>[];
    if (requireCtrl) parts.add('CTRL');
    if (requireShift) parts.add('SHIFT');
    if (requireAlt) parts.add('ALT');
    parts.add(keyCode.replaceAll('MOUSE_', 'MOUSE '));
    return parts.join(' + ');
  }
}
