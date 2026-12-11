import 'package:flutter/material.dart';
import '../models/key_mapping.dart';

class ControllerPreview extends StatelessWidget {
  final List<KeyMapping> mappings;
  final String? selectedMappingId;
  final bool interactive;
  final double opacity;
  final double globalButtonSize;
  final ValueChanged<String>? onSelectMapping;
  final void Function(String mappingId, double nx, double ny)? onMoveMapping;

  const ControllerPreview({
    super.key,
    required this.mappings,
    this.selectedMappingId,
    this.interactive = false,
    this.opacity = 0.85,
    this.globalButtonSize = 48.0,
    this.onSelectMapping,
    this.onMoveMapping,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final scale = (width / 640.0).clamp(0.45, 1.2);

          return Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0C111B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF00E5FF).withValues(alpha: 0.35),
                width: 1.5,
              ),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0E1523), Color(0xFF131D2E)],
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Stack(
                children: [
                  CustomPaint(
                    size: Size(width, height),
                    painter: _GridPainter(),
                  ),
                  Center(
                    child: Text(
                      interactive
                          ? 'GAME SCREEN PREVIEW (DRAG MARKERS)'
                          : 'ACTIVE LAYOUT PREVIEW',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.14),
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  for (final m in mappings.where((e) => e.enabled))
                    _buildMarker(m, width, height, scale),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMarker(
    KeyMapping mapping,
    double width,
    double height,
    double scale,
  ) {
    final isSelected = mapping.id == selectedMappingId;
    final diameter = (mapping.size * (globalButtonSize / 48.0) * scale)
        .clamp(26.0, 76.0);
    final left = (mapping.x * width - diameter / 2).clamp(0.0, width - diameter);
    final top = (mapping.y * height - diameter / 2).clamp(0.0, height - diameter);

    final color = isSelected
        ? const Color(0xFF00E676)
        : const Color(0xFF00E5FF);

    return Positioned(
      left: left,
      top: top,
      width: diameter,
      height: diameter,
      child: GestureDetector(
        onTap: interactive ? () => onSelectMapping?.call(mapping.id) : null,
        onPanUpdate: interactive
            ? (details) {
                final newCenterX = left + diameter / 2 + details.delta.dx;
                final newCenterY = top + diameter / 2 + details.delta.dy;
                final nx = (newCenterX / width).clamp(0.0, 1.0);
                final ny = (newCenterY / height).clamp(0.0, 1.0);
                onMoveMapping?.call(mapping.id, nx, ny);
              }
            : null,
        child: Opacity(
          opacity: opacity.clamp(0.2, 1.0),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: isSelected ? 0.35 : 0.22),
              border: Border.all(
                color: color,
                width: isSelected ? 2.4 : 1.5,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.45),
                        blurRadius: 10,
                      )
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  mapping.keyCode.replaceAll('MOUSE_', 'M_'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 10,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;

    const cols = 8;
    const rows = 4;
    for (var i = 1; i < cols; i++) {
      final x = size.width * (i / cols);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var j = 1; j < rows; j++) {
      final y = size.height * (j / rows);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
