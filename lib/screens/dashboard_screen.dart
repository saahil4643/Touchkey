import 'dart:async';
import 'package:flutter/material.dart';
import '../services/mapping_service.dart';
import '../services/native_bridge.dart';
import '../services/profile_service.dart';
import '../services/update_service.dart';
import '../widgets/controller_preview.dart';
import '../widgets/gaming_button.dart';
import 'mapping_screen.dart';
import 'overlay_editor_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  final NativeBridge nativeBridge;
  final ProfileService profileService;
  final MappingService mappingService;
  final UpdateService? updateService;

  const DashboardScreen({
    super.key,
    required this.nativeBridge,
    required this.profileService,
    required this.mappingService,
    this.updateService,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  NativeStatus _status = const NativeStatus();
  StreamSubscription<Map<String, dynamic>>? _eventSub;
  final List<String> _recentEvents = [];
  bool _busy = false;
  late final UpdateService _updateService;
  late final bool _ownsUpdateService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsUpdateService = widget.updateService == null;
    _updateService = widget.updateService ?? UpdateService(widget.nativeBridge);
    _refreshStatus();
    _updateService.checkForUpdate(silent: true);
    _eventSub = widget.nativeBridge.events.listen(_handleNativeEvent);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _eventSub?.cancel();
    if (_ownsUpdateService) {
      _updateService.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatus();
      widget.profileService.load();
    }
  }

  void _handleNativeEvent(Map<String, dynamic> event) {
    final type = event['type']?.toString() ?? 'event';
    String? logLine;
    switch (type) {
      case 'input_event':
        final key = event['keyCode'];
        final action = event['action'];
        final mapped = event['mapped'] == true;
        final target = event['actionName'];
        logLine = mapped
            ? '[$action] $key -> $target'
            : '[$action] $key (unmapped)';
        break;
      case 'gesture_result':
        logLine = 'Gesture ${event['action']}: ${event['status']}';
        break;
      case 'mappings_updated':
        widget.profileService.load();
        logLine = 'Overlay mappings updated';
        break;
      case 'pc_bridge_state':
      case 'overlay_state':
      case 'accessibility_state':
      case 'controller_state':
        _refreshStatus();
        logLine = '$type updated';
        break;
      case 'error':
        logLine = 'Error: ${event['message']}';
        break;
    }

    if (logLine != null && mounted) {
      setState(() {
        _recentEvents.insert(0, logLine!);
        if (_recentEvents.length > 6) {
          _recentEvents.removeLast();
        }
      });
    }
  }

  Future<void> _refreshStatus() async {
    try {
      final status = await widget.nativeBridge.getStatus();
      if (mounted) {
        setState(() => _status = status);
      }
    } catch (_) {
      // Ignore if running in widget test without platform implementation.
    }
  }

  Future<void> _toggleController() async {
    setState(() => _busy = true);
    try {
      if (_status.controllerActive || _status.overlayRunning) {
        await widget.nativeBridge.stopController();
      } else {
        if (!_status.overlayPermission) {
          await widget.nativeBridge.requestOverlayPermission();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Grant "Display over other apps" permission first.'),
              ),
            );
          }
          return;
        }
        await widget.nativeBridge.startController();
      }
      await _refreshStatus();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to toggle controller: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeProfile = widget.profileService.activeProfile;
    final settings = widget.profileService.settings;
    final isRunning = _status.controllerActive || _status.overlayRunning;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF00E5FF).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF00E5FF)),
              ),
              child: const Icon(
                Icons.gamepad_rounded,
                color: Color(0xFF00E5FF),
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TouchKey',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                Text(
                  'Android Gaming Keymapper',
                  style: TextStyle(fontSize: 11, color: Colors.white60),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh status',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _refreshStatus,
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_rounded),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(
                    nativeBridge: widget.nativeBridge,
                    profileService: widget.profileService,
                    updateService: _updateService,
                  ),
                ),
              );
              _refreshStatus();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshStatus,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildUpdateBanner(),
            _buildStatusBanner(isRunning),
            const SizedBox(height: 14),
            _buildPermissionsCard(),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: GamingButton(
                    label: isRunning ? 'Stop Controller' : 'Start Controller',
                    icon: isRunning ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    accentColor: isRunning
                        ? const Color(0xFFFF5252)
                        : const Color(0xFF00E676),
                    isLoading: _busy,
                    onPressed: _toggleController,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GamingButton(
                    label: 'Configure Controls',
                    icon: Icons.tune_rounded,
                    outlined: true,
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => MappingScreen(
                            nativeBridge: widget.nativeBridge,
                            mappingService: widget.mappingService,
                            profileService: widget.profileService,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            GamingButton(
              label: 'Open Overlay Layout Editor',
              icon: Icons.layers_rounded,
              outlined: true,
              accentColor: const Color(0xFFB388FF),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => OverlayEditorScreen(
                      nativeBridge: widget.nativeBridge,
                      mappingService: widget.mappingService,
                      profileService: widget.profileService,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            _buildProfilesCard(activeProfile.name, activeProfile.mappings.length),
            const SizedBox(height: 14),
            ControllerPreview(
              mappings: activeProfile.mappings,
              opacity: settings.overlayOpacity,
              globalButtonSize: settings.buttonSize,
            ),
            const SizedBox(height: 14),
            _buildLiveLogCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildUpdateBanner() {
    return ListenableBuilder(
      listenable: _updateService,
      builder: (context, _) {
        final st = _updateService.state;
        if (st != UpdateState.available &&
            st != UpdateState.downloading &&
            st != UpdateState.permissionRequired &&
            st != UpdateState.readyToInstall) {
          return const SizedBox.shrink();
        }
        final info = _updateService.updateInfo;
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF13222E),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF00E5FF)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.system_update_rounded, color: Color(0xFF00E5FF)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      info != null
                          ? 'Update Available: v${info.latestVersion}'
                          : 'App Update',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                  ),
                  if (st == UpdateState.available)
                    FilledButton(
                      onPressed: () => _updateService.downloadAndInstall(),
                      child: const Text('Update Now'),
                    )
                  else if (st == UpdateState.permissionRequired ||
                      st == UpdateState.readyToInstall)
                    FilledButton(
                      onPressed: () => _updateService.retryInstall(),
                      child: const Text('Install APK'),
                    ),
                ],
              ),
              if (_updateService.statusMessage.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  _updateService.statusMessage,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
              if (st == UpdateState.downloading) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(value: _updateService.progress),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatusBanner(bool isRunning) {
    final pcConnected = _status.pcBridgeConnected;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF151C28),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isRunning
              ? const Color(0xFF00E676).withValues(alpha: 0.5)
              : Colors.white12,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isRunning
                      ? const Color(0xFF00E676)
                      : const Color(0xFFFFAB40),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isRunning
                      ? 'Controller Active & Listening'
                      : 'Controller Standby',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              Chip(
                label: Text(
                  'Android ${_status.androidRelease} (API ${_status.androidSdk})',
                  style: const TextStyle(fontSize: 11),
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                pcConnected ? Icons.usb_rounded : Icons.usb_off_rounded,
                size: 16,
                color: pcConnected ? const Color(0xFF00E5FF) : Colors.white54,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  pcConnected
                      ? 'scrcpy PC Bridge connected on 127.0.0.1:${_status.pcBridgePort}'
                      : 'PC Bridge idle (127.0.0.1:${_status.pcBridgePort}) • Screen ${_status.screenWidth}×${_status.screenHeight}',
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionsCard() {
    return Card(
      color: const Color(0xFF151C28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'System Permissions',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 10),
            _permissionRow(
              title: 'Accessibility Service',
              subtitle: _status.accessibilityRunning
                  ? 'Running — ready for touch dispatch'
                  : (_status.accessibilityEnabled
                      ? 'Enabled, waiting for service bind'
                      : 'Required for tap, swipe & hold gestures'),
              granted: _status.accessibilityEnabled,
              actionLabel: 'Open Settings',
              onAction: () => widget.nativeBridge.openAccessibilitySettings(),
            ),
            const Divider(height: 18, color: Colors.white10),
            _permissionRow(
              title: 'Floating Overlay (SYSTEM_ALERT_WINDOW)',
              subtitle: _status.overlayPermission
                  ? 'Granted — can draw controls over games'
                  : 'Required to show floating hub & markers',
              granted: _status.overlayPermission,
              actionLabel: 'Grant',
              onAction: () => widget.nativeBridge.requestOverlayPermission(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _permissionRow({
    required String title,
    required String subtitle,
    required bool granted,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return Row(
      children: [
        Icon(
          granted ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
          color: granted ? const Color(0xFF00E676) : const Color(0xFFFFAB40),
          size: 22,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12, color: Colors.white60),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: onAction,
          child: Text(actionLabel),
        ),
      ],
    );
  }

  Widget _buildProfilesCard(String activeName, int mappingCount) {
    final profiles = widget.profileService.profiles;
    return Card(
      color: const Color(0xFF151C28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.sports_esports_rounded,
                    color: Color(0xFF00E5FF), size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Game Profiles',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProfileScreen(
                          profileService: widget.profileService,
                        ),
                      ),
                    );
                  },
                  child: const Text('Manage'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: widget.profileService.activeProfile.id,
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF0E141F),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              items: profiles
                  .map(
                    (p) => DropdownMenuItem(
                      value: p.id,
                      child: Text('${p.name} (${p.mappings.length} keys)'),
                    ),
                  )
                  .toList(),
              onChanged: (id) {
                if (id != null) {
                  widget.profileService.setActiveProfile(id);
                }
              },
            ),
            const SizedBox(height: 6),
            Text(
              'Active: $activeName • $mappingCount configured mappings',
              style: const TextStyle(fontSize: 12, color: Colors.white60),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveLogCard() {
    return Card(
      color: const Color(0xFF151C28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Live Input & Gesture Activity',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 8),
            if (_recentEvents.isEmpty)
              const Text(
                'No events yet. Start the controller or press Test on a mapping.',
                style: TextStyle(fontSize: 12, color: Colors.white54),
              )
            else
              for (final line in _recentEvents)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    line,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: Color(0xFF80D8FF),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
