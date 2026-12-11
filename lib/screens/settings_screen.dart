import 'package:flutter/material.dart';
import '../services/native_bridge.dart';
import '../services/profile_service.dart';
import '../services/update_service.dart';

class SettingsScreen extends StatefulWidget {
  final NativeBridge nativeBridge;
  final ProfileService profileService;
  final UpdateService? updateService;

  const SettingsScreen({
    super.key,
    required this.nativeBridge,
    required this.profileService,
    this.updateService,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  NativeStatus _status = const NativeStatus();
  late final UpdateService _updateService;
  late final bool _ownsUpdateService;

  @override
  void initState() {
    super.initState();
    _ownsUpdateService = widget.updateService == null;
    _updateService = widget.updateService ?? UpdateService(widget.nativeBridge);
    _updateService.loadCurrentVersion();
    _loadStatus();
  }

  @override
  void dispose() {
    if (_ownsUpdateService) {
      _updateService.dispose();
    }
    super.dispose();
  }

  Future<void> _loadStatus() async {
    try {
      final status = await widget.nativeBridge.getStatus();
      if (mounted) setState(() => _status = status);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.profileService,
      builder: (context, _) {
        final settings = widget.profileService.settings;

        return Scaffold(
          appBar: AppBar(title: const Text('Controller Settings')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: const Color(0xFF151C28),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Input Source',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      const SizedBox(height: 10),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'physical', label: Text('Physical')),
                          ButtonSegment(value: 'scrcpy', label: Text('scrcpy PC')),
                          ButtonSegment(value: 'both', label: Text('Both')),
                        ],
                        selected: {settings.inputSource},
                        onSelectionChanged: (selected) {
                          widget.profileService.updateSettings(
                            settings.copyWith(inputSource: selected.first),
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Overlay Opacity: ${(settings.overlayOpacity * 100).round()}%',
                      ),
                      Slider(
                        value: settings.overlayOpacity,
                        min: 0.15,
                        max: 1.0,
                        divisions: 17,
                        onChanged: (v) {
                          widget.profileService.updateSettings(
                            settings.copyWith(overlayOpacity: v),
                          );
                        },
                      ),
                      Text('Default Button Size: ${settings.buttonSize.round()} dp'),
                      Slider(
                        value: settings.buttonSize,
                        min: 28,
                        max: 96,
                        divisions: 17,
                        onChanged: (v) {
                          widget.profileService.updateSettings(
                            settings.copyWith(buttonSize: v),
                          );
                        },
                      ),
                      Text(
                        'Mouse Sensitivity: ${settings.mouseSensitivity.toStringAsFixed(2)}×',
                      ),
                      Slider(
                        value: settings.mouseSensitivity,
                        min: 0.2,
                        max: 3.0,
                        divisions: 28,
                        onChanged: (v) {
                          widget.profileService.updateSettings(
                            settings.copyWith(mouseSensitivity: v),
                          );
                        },
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Show Control Markers on Overlay'),
                        value: settings.showTargetMarkers,
                        onChanged: (v) {
                          widget.profileService.updateSettings(
                            settings.copyWith(showTargetMarkers: v),
                          );
                        },
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Auto-start Overlay on Device Boot'),
                        value: settings.autoStartOnBoot,
                        onChanged: (v) {
                          widget.profileService.updateSettings(
                            settings.copyWith(autoStartOnBoot: v),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _buildUpdateCard(),
              const SizedBox(height: 14),
              Card(
                color: const Color(0xFF151C28),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        _status.accessibilityEnabled
                            ? Icons.check_circle
                            : Icons.warning_amber_rounded,
                        color: _status.accessibilityEnabled
                            ? const Color(0xFF00E676)
                            : const Color(0xFFFFAB40),
                      ),
                      title: const Text('Accessibility Service'),
                      subtitle: Text(
                        _status.accessibilityRunning
                            ? 'Active'
                            : 'Tap to open Android Accessibility settings',
                      ),
                      onTap: () => widget.nativeBridge.openAccessibilitySettings(),
                    ),
                    const Divider(height: 1, color: Colors.white10),
                    ListTile(
                      leading: Icon(
                        _status.overlayPermission
                            ? Icons.check_circle
                            : Icons.warning_amber_rounded,
                        color: _status.overlayPermission
                            ? const Color(0xFF00E676)
                            : const Color(0xFFFFAB40),
                      ),
                      title: const Text('Overlay Permission'),
                      subtitle: Text(
                        _status.overlayPermission
                            ? 'Granted'
                            : 'Tap to grant SYSTEM_ALERT_WINDOW',
                      ),
                      onTap: () => widget.nativeBridge.requestOverlayPermission(),
                    ),
                    const Divider(height: 1, color: Colors.white10),
                    ListTile(
                      leading: Icon(
                        _status.pcBridgeConnected ? Icons.usb : Icons.usb_off,
                        color: const Color(0xFF00E5FF),
                      ),
                      title: const Text('scrcpy PC Bridge Status'),
                      subtitle: Text(
                        _status.pcBridgeConnected
                            ? 'Connected on 127.0.0.1:${_status.pcBridgePort}'
                            : 'Listening when controller is active (port ${_status.pcBridgePort})',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _buildUpdateCard(),
              const SizedBox(height: 14),
              Card(
                color: const Color(0xFF151C28),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Android Platform Notes (Stock Android 9+)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      SizedBox(height: 6),
                      Text(
                        '• AccessibilityService.dispatchGesture cancels an in-progress gesture when a new gesture starts, so simultaneous multi-touch is not supported without root.\n'
                        '• Physical keyboard interception via AccessibilityService works for hardware keyboards while the service is active, though system/IME shortcuts remain owned by Android.\n'
                        '• For laptop play over scrcpy, run the included Python PC bridge over ADB forward.',
                        style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildUpdateCard() {
    return ListenableBuilder(
      listenable: _updateService,
      builder: (context, _) {
        final st = _updateService.state;
        final info = _updateService.updateInfo;
        return Card(
          color: const Color(0xFF151C28),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.system_update_rounded, color: Color(0xFF00E5FF)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'App Updates (v${_updateService.currentVersion})',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                    TextButton(
                      onPressed: st == UpdateState.checking || st == UpdateState.downloading
                          ? null
                          : () => _updateService.checkForUpdate(),
                      child: Text(st == UpdateState.checking ? 'Checking...' : 'Check'),
                    ),
                  ],
                ),
                if (_updateService.statusMessage.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    _updateService.statusMessage,
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ],
                if (st == UpdateState.downloading) ...[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: _updateService.progress),
                ],
                if (st == UpdateState.available && info != null) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => _updateService.downloadAndInstall(),
                    icon: const Icon(Icons.download_rounded),
                    label: Text('Download & Install v${info.latestVersion}'),
                  ),
                ] else if (st == UpdateState.permissionRequired ||
                    st == UpdateState.readyToInstall) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => _updateService.retryInstall(),
                    icon: const Icon(Icons.install_mobile_rounded),
                    label: const Text('Install Downloaded APK'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
