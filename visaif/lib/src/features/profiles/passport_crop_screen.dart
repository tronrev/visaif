import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A screen that lets the user zoom, pan, and rotate an image
/// so the passport page fits inside an ID-3 shaped cutout.
/// Returns the cropped image bytes via Navigator.pop.
class PassportCropScreen extends StatefulWidget {
  const PassportCropScreen({super.key, required this.imagePath});
  final String imagePath;

  @override
  State<PassportCropScreen> createState() => _PassportCropScreenState();
}

class _PassportCropScreenState extends State<PassportCropScreen> {
  final _repaintKey = GlobalKey();
  final _aspectRatioKey = GlobalKey();
  bool _isCropping = false;

  // Interactive transform state
  final TransformationController _transformController =
      TransformationController();

  // Rotation state in radians
  double _rotationAngle = 0.0;

  // Joystick internal state for persistence
  double _joystickAngle = 0.0;

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _onRotate(double deltaDx) {
    setState(() {
      // Sensitivity factor
      final step = -(deltaDx / 150.0);
      _rotationAngle += step;

      // Update joystick angle (pendulum effect)
      // We'll limit it to +/- 45 degrees for visual sanity
      _joystickAngle =
          (_joystickAngle + step * 2).clamp(-math.pi / 4, math.pi / 4);
    });
  }

  Future<void> _onConfirm() async {
    if (!mounted) return;
    setState(() => _isCropping = true);

    try {
      final boundary = _repaintKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        _showError('Could not capture image');
        return;
      }

      // Higher pixel ratio (4.0) for better OCR accuracy
      final image = await boundary.toImage(pixelRatio: 4.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        _showError('Could not encode image');
        return;
      }

      if (!mounted) return;
      Navigator.pop(context, byteData.buffer.asUint8List());
    } catch (e) {
      _showError('Crop failed: $e');
    } finally {
      if (mounted) setState(() => _isCropping = false);
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Align Passport'),
        actions: [
          TextButton.icon(
            onPressed: _isCropping ? null : _onConfirm,
            icon: _isCropping
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check, color: Colors.white),
            label: const Text('Scan', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              const SizedBox(height: 140), // Space for joystick

              // Main interactive area
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: AspectRatio(
                      key: _aspectRatioKey,
                      aspectRatio: 1.42, // ISO ID-3 passport ratio
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: RepaintBoundary(
                          key: _repaintKey,
                          child: Container(
                            color: Colors.grey[900],
                            child: InteractiveViewer(
                              transformationController: _transformController,
                              minScale: 0.1,
                              maxScale: 10.0,
                              boundaryMargin:
                                  const EdgeInsets.all(double.infinity),
                              child: Transform.rotate(
                                angle: _rotationAngle,
                                child: Image.file(
                                  File(widget.imagePath),
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Bottom hint
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Make sure the 2 MRZ lines at the bottom are visible',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),

          // Joystick Overlay
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _JoystickOverlay(
              joystickAngle: _joystickAngle,
              onRotate: _onRotate,
            ),
          ),
        ],
      ),
    );
  }
}

class _JoystickOverlay extends StatelessWidget {
  final double joystickAngle;
  final Function(double dx) onRotate;

  const _JoystickOverlay({
    required this.joystickAngle,
    required this.onRotate,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 15),
        const Text(
          'ROTATE IMAGE',
          style: TextStyle(
            color: Colors.white38,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: 5),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (details) => onRotate(details.delta.dx),
          child: CustomPaint(
            size: const Size(double.infinity, 120),
            painter: _JoystickPainter(
              angle: joystickAngle,
            ),
          ),
        ),
      ],
    );
  }
}

class _JoystickPainter extends CustomPainter {
  final double angle;

  _JoystickPainter({required this.angle});

  @override
  void paint(Canvas canvas, Size size) {
    final pivot = Offset(size.width / 2, 40);
    const armLength = 55.0;

    final paint = Paint()
      ..color = Colors.white54
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    // 1. Draw stylized "Chains" to corners
    final chainPaint = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1.0;

    // Convergence lines to suggest mechanical link to the frame
    canvas.drawLine(pivot, pivot + const Offset(-140, 180), chainPaint);
    canvas.drawLine(pivot, pivot + const Offset(140, 180), chainPaint);

    // 2. Draw Pivot (Gear style)
    canvas.drawCircle(pivot, 14, paint);
    canvas.drawCircle(pivot, 5, paint..style = PaintingStyle.fill);

    // 3. Draw Pendulum Arm
    final handlePos = pivot +
        Offset(
          math.sin(angle) * armLength,
          math.cos(angle) * armLength,
        );

    canvas.drawLine(
        pivot,
        handlePos,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);

    // 4. Draw Handle
    final handlePaint = Paint()..color = Colors.white;
    final handleRect =
        Rect.fromCenter(center: handlePos, width: 40, height: 18);
    canvas.drawRRect(
      RRect.fromRectAndRadius(handleRect, const Radius.circular(4)),
      handlePaint,
    );

    // Detail on handle
    final detailPaint = Paint()
      ..color = Colors.black26
      ..strokeWidth = 1;
    for (int i = -1; i <= 1; i++) {
      canvas.drawLine(
        handlePos + Offset(i * 7.0, -5),
        handlePos + Offset(i * 7.0, 5),
        detailPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _JoystickPainter oldDelegate) =>
      oldDelegate.angle != angle;
}
