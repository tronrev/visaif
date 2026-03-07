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

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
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

      // High pixel ratio (4.0) for OCR clarity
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
      body: Column(
        children: [
          const SizedBox(height: 40),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'USE TWO FINGERS TO ROTATE AND ZOOM',
              style: TextStyle(
                color: Colors.white38,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 40),

          // Main interactive area
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: AspectRatio(
                  key: _aspectRatioKey,
                  aspectRatio: 1.42, // ISO ID-3 passport ratio
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: RepaintBoundary(
                      key: _repaintKey,
                        child: InteractiveViewer(
                          transformationController: _transformController,
                          minScale: 0.1,
                          maxScale: 10.0,
                          boundaryMargin: const EdgeInsets.all(double.infinity),
                          // Enable rotation within the Matrix4 via gesture
                          // By setting rotationEnabled to true, InteractiveViewer handles 
                          // the focal point math internally, which feels much more natural.
                          // But to keep precise control over the rotation and zoom feel,
                          // we'll use our own rotation tracker if needed.
                          // However, standard InteractiveViewer with panEnabled/scaleEnabled usually 
                          // doesn't handle rotation well. We use Transform.rotate wrapping the Image
                          // but the focal point of the rotate must match.
                          rotationEnabled: true, // Enable rotation directly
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
          // Bottom hint
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'Important: Align the 2 MRZ lines to the bottom of the frame',
              style: TextStyle(color: Colors.white54, fontSize: 11),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
