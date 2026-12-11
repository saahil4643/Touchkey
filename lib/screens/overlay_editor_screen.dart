import 'package:flutter/material.dart';
import '../models/key_mapping.dart';
import '../services/mapping_service.dart';
import '../services/native_bridge.dart';
import '../services/profile_service.dart';
import '../widgets/controller_preview.dart';
import '../widgets/gaming_button.dart';

class OverlayEditorScreen extends StatefulWidget {
  final NativeBridge nativeBridge;
  final MappingService mappingService;
  final ProfileService profileService;

  const OverlayEditorScreen({
    super.key,
    required this.nativeBridge,
    required this.mappingService,
    required this.profileService,
  });

  @override
  State<OverlayEditorScreen> createState() => _OverlayEditorScreenState();
}

class _OverlayEditorScreenState extends State<OverlayEditorScreen> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.mappingService, widget.profileService]),
      builder: (context, _) {
        final mappings = widget.mappingService.mappings;
        final settings = widget.profileService.settings;
        final selected = mappings.cast<KeyMapping?>().firstWhere(
              (m) => m?.id == _selectedId,
              orElse: () => mappings.isNotEmpty ? mappings.first : null,
            );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Overlay Layout Editor'),
            actions: [
              TextButton.icon(
                onPressed: () async {
                  await widget.nativeBridge.refreshOverlay();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Overlay layout saved & synced.')),
                    );
                  }
                },
                icon: const Icon(Icons.save_rounded),
                label: const Text('Save'),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ControllerPreview(
                mappings: mappings,
                selectedMappingId: selected?.id,
                interactive: true,
                opacity: settings.overlayOpacity,
                globalButtonSize: settings.buttonSize,
                onSelectMapping: (id) => setState(() => _selectedId = id),
                onMoveMapping: (id, nx, ny) {
                  setState(() => _selectedId = id);
                  widget.mappingService.updateCoordinates(id, nx, ny);
                },
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: GamingButton(
                      label: 'Add Marker',
                      icon: Icons.add_circle_outline_rounded,
                      onPressed: _addQuickMarker,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GamingButton(
                      label: 'Sync Overlay',
                      icon: Icons.sync_rounded,
                      outlined: true,
                      onPressed: () async {
                        await widget.nativeBridge.refreshOverlay();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Live overlay updated.')),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (selected != null) _buildSelectedEditor(selected),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSelectedEditor(KeyMapping selected) {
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
                Text(
                  'Selected: ${selected.actionName} (${selected.displayKey})',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const Spacer(),
                Text(
                  '(${selected.x.toStringAsFixed(2)}, ${selected.y.toStringAsFixed(2)})',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    color: Color(0xFF00E5FF),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Marker Size: ${selected.size.round()} dp'),
            Slider(
              value: selected.size.clamp(24.0, 120.0),
              min: 24,
              max: 120,
              divisions: 24,
              label: '${selected.size.round()} dp',
              onChanged: (val) {
                widget.mappingService.updateMapping(
                  selected.copyWith(size: val),
                );
              },
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        await widget.nativeBridge.testGesture(
                          x: selected.x,
                          y: selected.y,
                          gestureType: selected.gestureType.name,
                          endX: selected.endX,
                          endY: selected.endY,
                        );
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Test failed: $e')),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.touch_app_rounded),
                    label: const Text('Test Position'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addQuickMarker() async {
    final idx = widget.mappingService.mappings.length + 1;
    final candidateKeys = ['E', 'Q', 'G', 'C', 'V', 'X', 'Z', '1', '2', '3'];
    final used = widget.mappingService.mappings.map((m) => m.keyCode).toSet();
    final key = candidateKeys.firstWhere(
      (k) => !used.contains(k),
      orElse: () => 'K$idx',
    );
    final marker = KeyMapping(
      id: 'map_${DateTime.now().microsecondsSinceEpoch}',
      actionName: 'Action $idx',
      keyCode: key,
      x: 0.5,
      y: 0.5,
      size: 48,
    );
    final err = await widget.mappingService.addMapping(marker);
    if (err == null) {
      setState(() => _selectedId = marker.id);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }
}
