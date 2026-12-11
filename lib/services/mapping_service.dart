import 'package:flutter/foundation.dart';
import '../models/key_mapping.dart';
import 'profile_service.dart';

class MappingService extends ChangeNotifier {
  final ProfileService _profileService;

  MappingService(this._profileService) {
    _profileService.addListener(_onProfileChanged);
  }

  void _onProfileChanged() {
    notifyListeners();
  }

  @override
  void dispose() {
    _profileService.removeListener(_onProfileChanged);
    super.dispose();
  }

  List<KeyMapping> get mappings => _profileService.activeProfile.mappings;

  String? validateMapping(KeyMapping mapping) {
    final baseError = mapping.validate();
    if (baseError != null) return baseError;

    final duplicate = mappings.any(
      (m) =>
          m.id != mapping.id &&
          m.enabled &&
          mapping.enabled &&
          m.keyCode.toUpperCase() == mapping.keyCode.toUpperCase() &&
          m.requireShift == mapping.requireShift &&
          m.requireCtrl == mapping.requireCtrl &&
          m.requireAlt == mapping.requireAlt,
    );
    if (duplicate) {
      return 'Key "${mapping.displayKey}" is already assigned to another enabled action.';
    }
    return null;
  }

  Future<String?> addMapping(KeyMapping mapping) async {
    final err = validateMapping(mapping);
    if (err != null) return err;
    final current = _profileService.activeProfile;
    final updated = current.copyWith(mappings: [...current.mappings, mapping]);
    await _profileService.updateProfile(updated);
    return null;
  }

  Future<String?> updateMapping(KeyMapping mapping) async {
    final err = validateMapping(mapping);
    if (err != null) return err;
    final current = _profileService.activeProfile;
    final updatedList = current.mappings
        .map((m) => m.id == mapping.id ? mapping : m)
        .toList();
    await _profileService.updateProfile(current.copyWith(mappings: updatedList));
    return null;
  }

  Future<void> updateCoordinates(String mappingId, double x, double y) async {
    final current = _profileService.activeProfile;
    final updatedList = current.mappings.map((m) {
      if (m.id != mappingId) return m;
      final dx = x - m.x;
      final dy = y - m.y;
      return m.copyWith(
        x: x.clamp(0.0, 1.0),
        y: y.clamp(0.0, 1.0),
        endX: (m.endX + dx).clamp(0.0, 1.0),
        endY: (m.endY + dy).clamp(0.0, 1.0),
      );
    }).toList();
    await _profileService.updateProfile(current.copyWith(mappings: updatedList));
  }

  Future<void> toggleMapping(String mappingId, bool enabled) async {
    final current = _profileService.activeProfile;
    final updatedList = current.mappings
        .map((m) => m.id == mappingId ? m.copyWith(enabled: enabled) : m)
        .toList();
    await _profileService.updateProfile(current.copyWith(mappings: updatedList));
  }

  Future<void> deleteMapping(String mappingId) async {
    final current = _profileService.activeProfile;
    final updatedList =
        current.mappings.where((m) => m.id != mappingId).toList();
    await _profileService.updateProfile(current.copyWith(mappings: updatedList));
  }

  Future<void> resetToDefault() async {
    await _profileService.resetActiveProfileToDefault();
  }
}
