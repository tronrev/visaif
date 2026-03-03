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
  bool _isCropping = false;

  // Interactive transform state
  final TransformationController _transformController =
      TransformationController();

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  Future<void> _onConfirm() async {
    setState(() => _isCropping = true);

    try {
      // Capture what's inside the repaint boundary
      final boundary = _repaintKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        _showError('Could not capture image');
        return;
      }

      final image = await boundary.toImage(pixelRatio: 3.0);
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
          // Instruction text
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              'Pinch to zoom, drag to position the passport page inside the frame',
              style: TextStyle(color: Colors.white70, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ),
          // Main interactive area
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1.42, // ISO ID-3 passport ratio
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: RepaintBoundary(
                    key: _repaintKey,
                    child: InteractiveViewer(
                      transformationController: _transformController,
                      minScale: 0.5,
                      maxScale: 5.0,
                      boundaryMargin: const EdgeInsets.all(double.infinity),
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
          // Bottom hint
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Make sure the MRZ lines at the bottom of the passport are visible',
              style: TextStyle(color: Colors.white54, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
