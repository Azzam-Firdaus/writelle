import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Interactive modal sheet / dialog to crop images (16:9 for story covers, 1:1 for profile avatars).
class WrittleImageCropper extends StatefulWidget {
  final File imageFile;
  final double aspectRatio;
  final bool isCircle;
  final String? title;

  const WrittleImageCropper({
    super.key,
    required this.imageFile,
    this.aspectRatio = 16.0 / 9.0,
    this.isCircle = false,
    this.title,
  });

  /// Opens the crop dialog and returns the cropped [File], or `null` if cancelled.
  static Future<File?> crop(
    BuildContext context, {
    required File imageFile,
    double aspectRatio = 16.0 / 9.0,
    bool isCircle = false,
    String? title,
  }) {
    return Navigator.of(context).push<File>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (ctx) => WrittleImageCropper(
          imageFile: imageFile,
          aspectRatio: aspectRatio,
          isCircle: isCircle,
          title: title,
        ),
      ),
    );
  }

  @override
  State<WrittleImageCropper> createState() => _WrittleImageCropperState();
}

class _WrittleImageCropperState extends State<WrittleImageCropper> {
  final GlobalKey _cropKey = GlobalKey();
  final TransformationController _transformationController = TransformationController();
  bool _isProcessing = false;
  double? _imageWidth;
  double? _imageHeight;
  bool _isLoadingDimensions = true;
  bool _hasInitializedMatrix = false;

  @override
  void initState() {
    super.initState();
    _loadImageDimensions();
  }

  Future<void> _loadImageDimensions() async {
    try {
      final bytes = await widget.imageFile.readAsBytes();
      final decoded = await decodeImageFromList(bytes);
      if (mounted) {
        setState(() {
          _imageWidth = decoded.width.toDouble();
          _imageHeight = decoded.height.toDouble();
          _isLoadingDimensions = false;
        });
      }
    } catch (e) {
      debugPrint('[WrittleImageCropper] Error decoding image: $e');
      if (mounted) {
        setState(() => _isLoadingDimensions = false);
      }
    }
  }

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  void _resetZoom({
    required double childWidth,
    required double childHeight,
    required double cropWidth,
    required double cropHeight,
  }) {
    double initialX = 0.0;
    double initialY = 0.0;
    if (childHeight > cropHeight) {
      initialY = -(childHeight - cropHeight) / 2.0;
    } else if (childWidth > cropWidth) {
      initialX = -(childWidth - cropWidth) / 2.0;
    }
    _transformationController.value = Matrix4.identity()..setTranslationRaw(initialX, initialY, 0.0);
  }

  void _setFraming({
    required double childWidth,
    required double childHeight,
    required double cropWidth,
    required double cropHeight,
    required String position,
  }) {
    double initialX = 0.0;
    double initialY = 0.0;
    if (childHeight > cropHeight) {
      if (position == 'top') {
        initialY = 0.0;
      } else if (position == 'bottom') {
        initialY = -(childHeight - cropHeight);
      } else {
        initialY = -(childHeight - cropHeight) / 2.0;
      }
    } else if (childWidth > cropWidth) {
      if (position == 'left') {
        initialX = 0.0;
      } else if (position == 'right') {
        initialX = -(childWidth - cropWidth);
      } else {
        initialX = -(childWidth - cropWidth) / 2.0;
      }
    }
    _transformationController.value = Matrix4.identity()..setTranslationRaw(initialX, initialY, 0.0);
  }

  Future<void> _applyCrop() async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);

    try {
      final boundary = _cropKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        Navigator.of(context).pop(null);
        return;
      }

      // Render the repaint boundary at 3.0x pixel ratio for sharp cover quality
      final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);

      if (byteData == null) {
        if (mounted) Navigator.of(context).pop(null);
        return;
      }

      final buffer = byteData.buffer.asUint8List();
      final tempDir = Directory.systemTemp;
      final prefix = widget.aspectRatio == 1.0 ? 'writtle_avatar' : 'writtle_cover';
      final tempFilePath = '${tempDir.path}/${prefix}_${DateTime.now().millisecondsSinceEpoch}.png';
      final croppedFile = File(tempFilePath);
      await croppedFile.writeAsBytes(buffer);

      if (mounted) {
        Navigator.of(context).pop(croppedFile);
      }
    } catch (e) {
      debugPrint('[WrittleImageCropper] Error applying crop: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to crop cover: $e')),
        );
        Navigator.of(context).pop(null);
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final targetRatio = widget.aspectRatio;

    // Viewport constraints
    final double maxViewportWidth = mediaQuery.size.width - 32.0;
    final double maxViewportHeight = mediaQuery.size.height * 0.52;

    double cropWidth;
    double cropHeight;

    if (targetRatio >= 1.0) {
      cropWidth = maxViewportWidth;
      cropHeight = cropWidth / targetRatio;
      if (cropHeight > maxViewportHeight) {
        cropHeight = maxViewportHeight;
        cropWidth = cropHeight * targetRatio;
      }
    } else {
      cropHeight = maxViewportHeight;
      cropWidth = cropHeight * targetRatio;
      if (cropWidth > maxViewportWidth) {
        cropWidth = maxViewportWidth;
        cropHeight = cropWidth / targetRatio;
      }
    }

    final double imgW = _imageWidth ?? cropWidth;
    final double imgH = _imageHeight ?? cropHeight;
    final double imgRatio = imgW / imgH;

    double childWidth;
    double childHeight;

    if (imgRatio > targetRatio) {
      // Landscape wider than target ratio
      childHeight = cropHeight;
      childWidth = cropHeight * imgRatio;
    } else {
      // Portrait or square (taller than target ratio)
      childWidth = cropWidth;
      childHeight = cropWidth / imgRatio;
    }

    if (!_hasInitializedMatrix && !_isLoadingDimensions) {
      _hasInitializedMatrix = true;
      double initialX = 0.0;
      double initialY = 0.0;
      if (childHeight > cropHeight) {
        initialY = -(childHeight - cropHeight) / 2.0;
      } else if (childWidth > cropWidth) {
        initialX = -(childWidth - cropWidth) / 2.0;
      }
      _transformationController.value = Matrix4.identity()..setTranslationRaw(initialX, initialY, 0.0);
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(null),
        ),
        title: Text(
          widget.title ?? (widget.aspectRatio == 1.0 ? 'Crop Profile Photo (1:1)' : 'Crop Cover (16:9)'),
          style: AppTypography.storyHeading.copyWith(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: _isProcessing ? null : _applyCrop,
            child: _isProcessing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.burntSienna,
                    ),
                  )
                : Text(
                    'Apply',
                    style: AppTypography.uiBodyMedium.copyWith(
                      color: AppColors.burntSienna,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(),

            // 16:9 Viewport Crop Area
            Center(
              child: Container(
                width: cropWidth,
                height: cropHeight,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.85),
                      blurRadius: 20,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: ClipRect(
                  child: Stack(
                    children: [
                      // Interactive Pannable and Zoomable Image
                      RepaintBoundary(
                        key: _cropKey,
                        child: SizedBox(
                          width: cropWidth,
                          height: cropHeight,
                          child: _isLoadingDimensions
                              ? const Center(
                                  child: CircularProgressIndicator(color: AppColors.burntSienna),
                                )
                              : InteractiveViewer(
                                  transformationController: _transformationController,
                                  constrained: false,
                                  boundaryMargin: EdgeInsets.zero,
                                  minScale: 1.0,
                                  maxScale: 5.0,
                                  panEnabled: true,
                                  scaleEnabled: true,
                                  child: SizedBox(
                                    width: childWidth,
                                    height: childHeight,
                                    child: Image.file(
                                      widget.imageFile,
                                      fit: BoxFit.fill,
                                      width: childWidth,
                                      height: childHeight,
                                      errorBuilder: (context, error, stackTrace) => const Center(
                                        child: Icon(Icons.broken_image, color: Colors.white54, size: 48),
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                      ),

                      // Rule-of-Thirds Grid & Optional Circular Guide Overlay
                      IgnorePointer(
                        child: CustomPaint(
                          size: Size(cropWidth, cropHeight),
                          painter: _GridOverlayPainter(isCircle: widget.isCircle),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const Spacer(),

            // Framing quick shortcuts (Top/Center/Bottom for portrait, Left/Center/Right for landscape)
            if (childHeight > cropHeight + 20) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Framing:',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    const SizedBox(width: 8),
                    _buildFramingChip('Top', () => _setFraming(childWidth: childWidth, childHeight: childHeight, cropWidth: cropWidth, cropHeight: cropHeight, position: 'top')),
                    const SizedBox(width: 6),
                    _buildFramingChip('Center', () => _setFraming(childWidth: childWidth, childHeight: childHeight, cropWidth: cropWidth, cropHeight: cropHeight, position: 'center')),
                    const SizedBox(width: 6),
                    _buildFramingChip('Bottom', () => _setFraming(childWidth: childWidth, childHeight: childHeight, cropWidth: cropWidth, cropHeight: cropHeight, position: 'bottom')),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ] else if (childWidth > cropWidth + 20) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Framing:',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    const SizedBox(width: 8),
                    _buildFramingChip('Left', () => _setFraming(childWidth: childWidth, childHeight: childHeight, cropWidth: cropWidth, cropHeight: cropHeight, position: 'left')),
                    const SizedBox(width: 6),
                    _buildFramingChip('Center', () => _setFraming(childWidth: childWidth, childHeight: childHeight, cropWidth: cropWidth, cropHeight: cropHeight, position: 'center')),
                    const SizedBox(width: 6),
                    _buildFramingChip('Right', () => _setFraming(childWidth: childWidth, childHeight: childHeight, cropWidth: cropWidth, cropHeight: cropHeight, position: 'right')),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Bottom Instructions & Controls
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
              child: Row(
                children: [
                  const Icon(Icons.touch_app_outlined, color: Colors.white70, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Drag to adjust framing • Pinch to zoom',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.captionMeta.copyWith(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: () => _resetZoom(
                      childWidth: childWidth,
                      childHeight: childHeight,
                      cropWidth: cropWidth,
                      cropHeight: cropHeight,
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.refresh, size: 15, color: Colors.white70),
                    label: Text(
                      'Reset',
                      style: AppTypography.captionMeta.copyWith(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFramingChip(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.white24, width: 0.8),
        ),
        child: Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Draws subtle rule-of-thirds grid lines and optional circular avatar guide over the crop viewport
class _GridOverlayPainter extends CustomPainter {
  final bool isCircle;

  const _GridOverlayPainter({this.isCircle = false});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 1.0;

    // Vertical third lines
    final thirdWidth = size.width / 3.0;
    canvas.drawLine(Offset(thirdWidth, 0), Offset(thirdWidth, size.height), paint);
    canvas.drawLine(Offset(thirdWidth * 2, 0), Offset(thirdWidth * 2, size.height), paint);

    // Horizontal third lines
    final thirdHeight = size.height / 3.0;
    canvas.drawLine(Offset(0, thirdHeight), Offset(size.width, thirdHeight), paint);
    canvas.drawLine(Offset(0, thirdHeight * 2), Offset(size.width, thirdHeight * 2), paint);

    if (isCircle) {
      final circlePaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8;
      final center = Offset(size.width / 2.0, size.height / 2.0);
      final radius = (size.width < size.height ? size.width : size.height) / 2.0;
      canvas.drawCircle(center, radius, circlePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _GridOverlayPainter oldDelegate) => oldDelegate.isCircle != isCircle;
}
