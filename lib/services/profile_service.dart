import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/game_profile.dart';
import 'native_bridge.dart';

class ProfileService extends ChangeNotifier {
  final NativeBridge _bridge;

  List<GameProfile> _profiles = [];
  String _activeProfileId = '';
  ControllerSettings _settings = const ControllerSettings();
  bool _loaded = false;

  ProfileService(this._bridge);

  List<GameProfile> get profiles => List.unmodifiable(_profiles);
  String get activeProfileId => _activeProfileId;
  ControllerSettings get settings => _settings;
  bool get isLoaded => _loaded;

  GameProfile get activeProfile {
    if (_profiles.isEmpty) {
      return GameProfile.defaultFreeFire();
    }
    return _profiles.firstWhere(
      (p) => p.id == _activeProfileId,
      orElse: () => _profiles.first,
    );
  }

  Future<void> load() async {
    try {
      final rawProfiles = await _bridge.loadProfiles();
      if (rawProfiles != null && rawProfiles.trim().isNotEmpty) {
        _profiles = GameProfile.decodeList(rawProfiles);
      }
    } catch (_) {
      _profiles = [];
    }

    if (_profiles.isEmpty) {
      _profiles = [GameProfile.defaultFreeFire()];
      await _persistProfiles();
    }

    try {
      final savedActiveId = await _bridge.loadActiveProfileId();
      if (savedActiveId != null &&
          _profiles.any((p) => p.id == savedActiveId)) {
        _activeProfileId = savedActiveId;
      } else {
        _activeProfileId = _profiles.first.id;
        await _bridge.saveActiveProfileId(_activeProfileId);
      }
    } catch (_) {
      _activeProfileId = _profiles.first.id;
    }

    try {
      final rawSettings = await _bridge.loadSettings();
      if (rawSettings != null && rawSettings.trim().isNotEmpty) {
        _settings = ControllerSettings.fromJson(
          jsonDecode(rawSettings) as Map<String, dynamic>,
        );
      }
    } catch (_) {
      _settings = const ControllerSettings();
    }

    _loaded = true;
    notifyListeners();
  }

  Future<void> setActiveProfile(String profileId) async {
    if (!_profiles.any((p) => p.id == profileId)) return;
    _activeProfileId = profileId;
    await _bridge.saveActiveProfileId(profileId);
    notifyListeners();
  }

  Future<GameProfile> createProfile({
    required String name,
    String packageName = '',
    bool copyFromFreeFire = true,
  }) async {
    final profile = GameProfile(
      id: 'profile_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      packageName: packageName.trim(),
      mappings: copyFromFreeFire ? GameProfile.defaultFreeFireMappings() : [],
      updatedAtIso: DateTime.now().toIso8601String(),
    );
    _profiles = [..._profiles, profile];
    _activeProfileId = profile.id;
    await _persistProfiles();
    await _bridge.saveActiveProfileId(_activeProfileId);
    notifyListeners();
    return profile;
  }

  Future<void> updateProfile(GameProfile updated) async {
    _profiles = _profiles.map((p) => p.id == updated.id ? updated : p).toList();
    await _persistProfiles();
    notifyListeners();
  }

  Future<bool> deleteProfile(String profileId) async {
    if (_profiles.length <= 1) return false;
    _profiles = _profiles.where((p) => p.id != profileId).toList();
    if (_activeProfileId == profileId) {
      _activeProfileId = _profiles.first.id;
      await _bridge.saveActiveProfileId(_activeProfileId);
    }
    await _persistProfiles();
    notifyListeners();
    return true;
  }

  Future<void> resetActiveProfileToDefault() async {
    final current = activeProfile;
    final reset = current.copyWith(
      mappings: GameProfile.defaultFreeFireMappings(),
    );
    await updateProfile(reset);
  }

  Future<void> updateSettings(ControllerSettings next) async {
    _settings = next;
    await _bridge.saveSettings(jsonEncode(next.toJson()));
    notifyListeners();
  }

  Future<void> _persistProfiles() async {
    await _bridge.saveProfiles(GameProfile.encodeList(_profiles));
  }
}
