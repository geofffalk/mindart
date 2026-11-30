import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../utils/body_path_geometry.dart';

/// Animation widget for LOCATING meditation segments
/// Shows body outline with pulsing opacity, allows user to tap to select location
/// Displays growing circle at selected point
class LocatingAnimation extends StatefulWidget {
  /// Duration of the pulse animation cycle
  final Duration pulseDuration;
  
  /// Multiple body path coordinates to display (e.g., body_outer + body_inner)
  final List<List<Offset>> bodyPaths;
  
  /// Called when user taps to select a location
  final ValueChanged<Offset>? onLocationSelected;
  
  /// Color for the body outline
  final Color outlineColor;
  
  /// Color for the selection circle
  final Color circleColor;
  
  /// Canvas size hint for consistent scaling
  final Size? canvasSize;
  
  const LocatingAnimation({
    super.key,
    this.pulseDuration = const Duration(milliseconds: 1500),
    required this.bodyPaths,
    this.onLocationSelected,
    this.outlineColor = const Color(0xFF7CB342),
    this.circleColor = Colors.white,
    this.canvasSize,
  });

  @override
  State<LocatingAnimation> createState() => _LocatingAnimationState();
}

class _LocatingAnimationState extends State<LocatingAnimation>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late AnimationController _circleController;
  late Animation<double> _pulseAnimation;
  late Animation<double> _circleAnimation;
  
  Offset? _selectedLocation;
  
  @override
  void initState() {
    super.initState();
    
    // Pulse animation for body outline
    _pulseController = AnimationController(
      vsync: this,
      duration: widget.pulseDuration,
    );
    _pulseAnimation = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _pulseController.repeat(reverse: true);
    
    // Circle growth animation
    _circleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _circleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _circleController, curve: Curves.easeOut),
    );
  }
  
  @override
  void dispose() {
    _pulseController.dispose();
    _circleController.dispose();
    super.dispose();
  }
  
  void _handleTap(TapUpDetails details) {
    if (_selectedLocation != null) return; // Only allow one selection
    
    setState(() {
      _selectedLocation = details.localPosition;
    });
    
    // Stop pulsing and start circle growth
    _pulseController.stop();
    _pulseController.value = 1.0;
    _circleController.forward();
    
    widget.onLocationSelected?.call(_selectedLocation!);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapUp: _handleTap,
      child: AnimatedBuilder(
        animation: Listenable.merge([_pulseAnimation, _circleAnimation]),
        builder: (context, child) {
          return CustomPaint(
            painter: _LocatingPainter(
              bodyPaths: widget.bodyPaths,
              outlineColor: widget.outlineColor,
              circleColor: widget.circleColor,
              pulseOpacity: _selectedLocation == null ? _pulseAnimation.value : 1.0,
              selectedLocation: _selectedLocation,
              circleProgress: _circleAnimation.value,
            ),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _LocatingPainter extends CustomPainter {
  final List<List<Offset>> bodyPaths;
  final Color outlineColor;
  final Color circleColor;
  final double pulseOpacity;
  final Offset? selectedLocation;
  final double circleProgress;
  
  _LocatingPainter({
    required this.bodyPaths,
    required this.outlineColor,
    required this.circleColor,
    required this.pulseOpacity,
    this.selectedLocation,
    required this.circleProgress,
  });
  
  @override
  void paint(Canvas canvas, Size size) {
    if (bodyPaths.isEmpty) return;
    
    // Scale body path to canvas
    const originalWidth = 580.0;
    const originalHeight = 756.0;
    final scaleX = size.width / originalWidth;
    final scaleY = size.height / originalHeight;
    final scale = math.min(scaleX, scaleY);
    final offsetX = (size.width - originalWidth * scale) / 2;
    final offsetY = (size.height - originalHeight * scale) / 2;
    
    // Paper body + ink outline, gently pulsing until the user taps
    final mapping = FrameMapping(scale, Offset(offsetX, offsetY));
    final outline = Path();
    for (final bodyPath in bodyPaths) {
      for (final sp in splitSubpaths(bodyPath.map(mapping.map).toList())) {
        smoothPath(sp, into: outline);
      }
    }
    if (bodyPaths.isNotEmpty) {
      final body = Path();
      for (final sp in splitSubpaths(bodyPaths.first.map(mapping.map).toList())) {
        if (isClosedLoop(sp)) smoothPath(sp, closed: true, into: body);
      }
      canvas.drawPath(body, Paint()..color = const Color(0xFFFFFEFB).withValues(alpha: 0.92));
    }
    canvas.drawPath(
      outline,
      Paint()
        ..color = outlineColor.withValues(alpha: pulseOpacity * 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      outline,
      Paint()
        ..color = outlineColor.withValues(alpha: 0.35 + 0.6 * pulseOpacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    
    // Draw selection circle if location is selected
    if (selectedLocation != null && circleProgress > 0) {
      const circleRadius = 20.0;
      final radius = circleRadius * circleProgress;
      
      // Glow
      final circleGlowPaint = Paint()
        ..color = circleColor.withOpacity(0.5)
        ..style = PaintingStyle.fill
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      
      // Fill
      final circleFillPaint = Paint()
        ..color = circleColor.withOpacity(0.8)
        ..style = PaintingStyle.fill;
      
      canvas.drawCircle(selectedLocation!, radius * 1.5, circleGlowPaint);
      canvas.drawCircle(selectedLocation!, radius, circleFillPaint);
    }
  }
  
  @override
  bool shouldRepaint(covariant _LocatingPainter oldDelegate) {
    return oldDelegate.pulseOpacity != pulseOpacity ||
           oldDelegate.selectedLocation != selectedLocation ||
           oldDelegate.circleProgress != circleProgress;
  }
}
