import 'package:flutter/material.dart';
import '../models/key_mapping.dart';

class MappingTile extends StatelessWidget {
  final KeyMapping mapping;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onTest;
  final VoidCallback? onDelete;

  const MappingTile({
    super.key,
    required this.mapping,
    required this.onToggle,
    required this.onEdit,
    required this.onTest,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = mapping.enabled
        ? const Color(0xFF00E5FF)
        : theme.colorScheme.onSurfaceVariant;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      color: const Color(0xFF151C28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: mapping.enabled
              ? const Color(0xFF00E5FF).withValues(alpha: 0.25)
              : Colors.white10,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 68),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accent.withValues(alpha: 0.5)),
                ),
                child: Text(
                  mapping.displayKey,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mapping.actionName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: mapping.enabled ? Colors.white : Colors.white54,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${mapping.gestureType.label} • (${mapping.x.toStringAsFixed(2)}, ${mapping.y.toStringAsFixed(2)}) • ${mapping.durationMs}ms',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Test gesture',
                icon: const Icon(Icons.play_arrow_rounded, color: Color(0xFF00E676)),
                onPressed: mapping.enabled ? onTest : null,
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Delete mapping',
                  icon: const Icon(Icons.delete_outline, color: Color(0xFFFF5252), size: 20),
                  onPressed: onDelete,
                ),
              Switch(
                value: mapping.enabled,
                onChanged: onToggle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
