import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/core/theme/app_colors.dart';

void main() {
  testWidgets('Generate 1024x500 Feature Graphic for Google Play Store', (tester) async {
    final repaintKey = GlobalKey();

    tester.view.physicalSize = const Size(1024, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'serif'),
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: repaintKey,
              child: Container(
                width: 1024,
                height: 500,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF2C221E), // Deep espresso
                      Color(0xFF1E1714), // Dark obsidian brown
                      Color(0xFF140F0D), // Midnight shadow
                    ],
                  ),
                ),
                child: Stack(
                  children: [
                    // Vintage paper texture overlay accent circles
                    Positioned(
                      top: -120,
                      right: -80,
                      child: Container(
                        width: 380,
                        height: 380,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.burntSienna.withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: -150,
                      left: -100,
                      child: Container(
                        width: 440,
                        height: 440,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.canaryAccent.withValues(alpha: 0.08),
                        ),
                      ),
                    ),

                    // Subtle golden hairline frame
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(28.0),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppColors.canaryAccent.withValues(alpha: 0.25),
                              width: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Content Center
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 60.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Brand Icon with glowing emblem
                            Container(
                              width: 170,
                              height: 170,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF2A1F1B),
                                border: Border.all(
                                  color: AppColors.burntSienna.withValues(alpha: 0.6),
                                  width: 2.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.burntSienna.withValues(alpha: 0.35),
                                    blurRadius: 40,
                                    spreadRadius: 4,
                                  ),
                                ],
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.auto_stories_rounded,
                                  size: 88,
                                  color: Color(0xFFE8C8A2),
                                ),
                              ),
                            ),
                            const SizedBox(width: 50),

                            // Typography
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Small Kicker
                                  Row(
                                    children: [
                                      Container(
                                        width: 28,
                                        height: 1.5,
                                        color: AppColors.burntSienna,
                                      ),
                                      const SizedBox(width: 10),
                                      const Text(
                                        'A SANCTUARY FOR SOULFUL TALES',
                                        style: TextStyle(
                                          color: Color(0xFFE8C8A2),
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 2.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  // Main Brand Title
                                  const Text(
                                    'Writelle',
                                    style: TextStyle(
                                      color: Color(0xFFFAF7F2),
                                      fontSize: 66,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -1.0,
                                      height: 1.05,
                                    ),
                                  ),
                                  const SizedBox(height: 14),

                                  // Subtitle description
                                  const Text(
                                    'A quiet sanctuary crafted for mindful readers, soulful writers, and intimate reflections.',
                                    style: TextStyle(
                                      color: Color(0xFFD4C7B8),
                                      fontSize: 18,
                                      height: 1.4,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                  const SizedBox(height: 20),

                                  // Feature Highlights Chips
                                  Row(
                                    children: [
                                      _buildPill('Distraction-Free Reading'),
                                      const SizedBox(width: 10),
                                      _buildPill('Anonymous Chronicles'),
                                      const SizedBox(width: 10),
                                      _buildPill('Keepsakes Chest'),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final boundary = repaintKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final pngBytes = byteData!.buffer.asUint8List();

    final outputFile = File('assets/images/feature_graphic_1024x500.png');
    await outputFile.writeAsBytes(pngBytes);
    expect(outputFile.existsSync(), true);
    expect(pngBytes.lengthInBytes, greaterThan(1000));
  });
}

Widget _buildPill(String label) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: const Color(0xFFE8C8A2).withValues(alpha: 0.35),
        width: 1,
      ),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: Color(0xFFFAF7F2),
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}
