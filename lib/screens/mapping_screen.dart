import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/key_mapping.dart';
import '../services/mapping_service.dart';
import '../services/native_bridge.dart';
import '../services/profile_service.dart';
import '../widgets/mapping_tile.dart';

class MappingScreen extends StatelessWidget {
  final NativeBridge nativeBridge;
  final MappingService mappingService;
  final ProfileService profileService;

  const MappingScreen({
    super.key,
    required this.nativeBridge,
    required this.mappingService,
    required this.profileService,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: mappingService,
      builder: (context, _) {
        final mappings = mappingService.mappings;
        return Scaffold(
          appBar: AppBar(
            title: Text('Mappings • ${profileService.activeProfile.name}'),
            actions: [
              IconButton(
                tooltip: 'Reset to default layout',
                icon: const Icon(Icons.restart_alt_rounded),
                onPressed: () => _confirmReset(context),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openMappingEditor(context, null),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add Mapping'),
          ),
          body: mappings.isEmpty
              ? const Center(
                  child: Text(
                    'No mappings configured. Tap "Add Mapping" to create one.',
                    style: TextStyle(color: Colors.white60),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
                  itemCount: mappings.length,
                  itemBuilder: (context, index) {
                    final m = mappings[index];
                    return MappingTile(
                      mapping: m,
                      onToggle: (val) => mappingService.toggleMapping(m.id, val),
                      onEdit: () => _openMappingEditor(context, m),
                      onTest: () => _testMapping(context, m),
                      onDelete: () => mappingService.deleteMapping(m.id),
                    );
                  },
                ),
        );
      },
    );
  }

  Future<void> _testMapping(BuildContext context, KeyMapping m) async {
    try {
      final res = await nativeBridge.testGesture(
        x: m.x,
        y: m.y,
        gestureType: m.gestureType.name,
        endX: m.endX,
        endY: m.endY,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Test ${m.actionName} (${m.gestureType.label}): ${res['status']}',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Test failed: $e')),
        );
      }
    }
  }

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Layout?'),
        content: const Text(
          'Restore the default Free Fire key mappings (W, A, S, D, SPACE, R, F, Left/Right Mouse)?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await mappingService.resetToDefault();
    }
  }

  Future<void> _openMappingEditor(
    BuildContext context,
    KeyMapping? existing,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141B26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _MappingEditorSheet(
        existing: existing,
        onSave: (mapping) async {
          final err = existing == null
              ? await mappingService.addMapping(mapping)
              : await mappingService.updateMapping(mapping);
          if (err != null && ctx.mounted) {
            ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(err)));
            return false;
          }
          return true;
        },
      ),
    );
  }
}

class _MappingEditorSheet extends StatefulWidget {
  final KeyMapping? existing;
  final Future<bool> Function(KeyMapping mapping) onSave;

  const _MappingEditorSheet({
    required this.existing,
    required this.onSave,
  });

  @override
  State<_MappingEditorSheet> createState() => _MappingEditorSheetState();
}

class _MappingEditorSheetState extends State<_MappingEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _keyCtrl;
  late final TextEditingController _xCtrl;
  late final TextEditingController _yCtrl;
  late final TextEditingController _endXCtrl;
  late final TextEditingController _endYCtrl;
  late final TextEditingController _durationCtrl;

  late GestureType _gestureType;
  late bool _requireShift;
  late bool _requireCtrl;
  late bool _requireAlt;
  bool _capturingKey = false;
  final FocusNode _captureFocusNode = FocusNode();

  static const _quickKeys = [
    'W', 'A', 'S', 'D', 'SPACE', 'R', 'F', 'E', 'Q', 'C', 'TAB',
    'MOUSE_LEFT', 'MOUSE_RIGHT', 'MOUSE_MIDDLE',
  ];

  @override
  void initState() {
    super.initState();
    final m = widget.existing;
    _nameCtrl = TextEditingController(text: m?.actionName ?? '');
    _keyCtrl = TextEditingController(text: m?.keyCode ?? 'W');
    _xCtrl = TextEditingController(text: (m?.x ?? 0.5).toStringAsFixed(2));
    _yCtrl = TextEditingController(text: (m?.y ?? 0.5).toStringAsFixed(2));
    _endXCtrl = TextEditingController(text: (m?.endX ?? 0.5).toStringAsFixed(2));
    _endYCtrl = TextEditingController(text: (m?.endY ?? 0.35).toStringAsFixed(2));
    _durationCtrl = TextEditingController(text: '${m?.durationMs ?? 80}');
    _gestureType = m?.gestureType ?? GestureType.tap;
    _requireShift = m?.requireShift ?? false;
    _requireCtrl = m?.requireCtrl ?? false;
    _requireAlt = m?.requireAlt ?? false;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _keyCtrl.dispose();
    _xCtrl.dispose();
    _yCtrl.dispose();
    _endXCtrl.dispose();
    _endYCtrl.dispose();
    _durationCtrl.dispose();
    _captureFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.existing == null ? 'New Key Mapping' : 'Edit Key Mapping',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Action Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _keyCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Assigned Key / Mouse Button',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                KeyboardListener(
                  focusNode: _captureFocusNode,
                  onKeyEvent: (event) {
                    if (!_capturingKey || event is! KeyDownEvent) return;
                    final label = event.logicalKey.keyLabel.trim().toUpperCase();
                    if (label.isNotEmpty) {
                      setState(() {
                        _keyCtrl.text = label == ' ' ? 'SPACE' : label;
                        _capturingKey = false;
                      });
                    }
                  },
                  child: OutlinedButton.icon(
                    onPressed: () {
                      setState(() => _capturingKey = !_capturingKey);
                      if (_capturingKey) {
                        _captureFocusNode.requestFocus();
                      }
                    },
                    icon: Icon(
                      _capturingKey ? Icons.keyboard_hide : Icons.keyboard,
                      size: 18,
                    ),
                    label: Text(_capturingKey ? 'Press Key...' : 'Capture'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: _quickKeys
                  .map(
                    (k) => ActionChip(
                      label: Text(
                        k.replaceAll('MOUSE_', 'M_'),
                        style: const TextStyle(fontSize: 11),
                      ),
                      onPressed: () => setState(() => _keyCtrl.text = k),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<GestureType>(
              initialValue: _gestureType,
              decoration: const InputDecoration(
                labelText: 'Gesture Type',
                border: OutlineInputBorder(),
              ),
              items: GestureType.values
                  .map((g) => DropdownMenuItem(value: g, child: Text(g.label)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _gestureType = val);
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _xCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'X (0.0 - 1.0)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _yCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Y (0.0 - 1.0)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _durationCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Duration (ms)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            if (_gestureType == GestureType.swipe) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _endXCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Swipe End X',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _endYCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Swipe End Y',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('Shift'),
                  selected: _requireShift,
                  onSelected: (v) => setState(() => _requireShift = v),
                ),
                FilterChip(
                  label: const Text('Ctrl'),
                  selected: _requireCtrl,
                  onSelected: (v) => setState(() => _requireCtrl = v),
                ),
                FilterChip(
                  label: const Text('Alt'),
                  selected: _requireAlt,
                  onSelected: (v) => setState(() => _requireAlt = v),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  final x = double.tryParse(_xCtrl.text) ?? -1;
                  final y = double.tryParse(_yCtrl.text) ?? -1;
                  final endX = double.tryParse(_endXCtrl.text) ?? x;
                  final endY = double.tryParse(_endYCtrl.text) ?? y;
                  final duration = int.tryParse(_durationCtrl.text) ?? 80;

                  final mapping = (widget.existing ??
                          KeyMapping(
                            id: 'map_${DateTime.now().microsecondsSinceEpoch}',
                            actionName: '',
                            keyCode: '',
                            x: 0.5,
                            y: 0.5,
                          ))
                      .copyWith(
                    actionName: _nameCtrl.text.trim(),
                    keyCode: _keyCtrl.text.trim().toUpperCase(),
                    gestureType: _gestureType,
                    x: x,
                    y: y,
                    endX: endX,
                    endY: endY,
                    durationMs: duration,
                  );

                  final finalMapping = KeyMapping(
                    id: mapping.id,
                    actionName: mapping.actionName,
                    keyCode: mapping.keyCode,
                    gestureType: mapping.gestureType,
                    x: mapping.x,
                    y: mapping.y,
                    endX: mapping.endX,
                    endY: mapping.endY,
                    size: mapping.size,
                    durationMs: mapping.durationMs,
                    enabled: mapping.enabled,
                    requireShift: _requireShift,
                    requireCtrl: _requireCtrl,
                    requireAlt: _requireAlt,
                  );

                  final ok = await widget.onSave(finalMapping);
                  if (ok && context.mounted) {
                    Navigator.pop(context);
                  }
                },
                child: const Text('Save Mapping'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
