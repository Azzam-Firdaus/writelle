import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/core/widgets/writtle_image_cropper.dart';

void main() {
  late File tempTestImage;

  setUpAll(() {
    final tempDir = Directory.systemTemp;
    tempTestImage = File('${tempDir.path}/test_crop_dummy.png');
    // Minimal 1x1 transparent PNG bytes
    tempTestImage.writeAsBytesSync([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
      0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
      0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
      0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
      0x42, 0x60, 0x82,
    ]);
  });

  tearDownAll(() {
    try {
      if (tempTestImage.existsSync()) {
        tempTestImage.deleteSync();
      }
    } catch (_) {}
  });

  testWidgets('WrittleImageCropper defaults to 16:9 story cover mode', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WrittleImageCropper(imageFile: tempTestImage),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Crop Cover (16:9)'), findsOneWidget);
    expect(find.text('Apply'), findsOneWidget);
  });

  testWidgets('WrittleImageCropper renders 1:1 profile photo mode with circular guide', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WrittleImageCropper(
          imageFile: tempTestImage,
          aspectRatio: 1.0,
          isCircle: true,
          title: 'Crop Profile Photo (1:1)',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Crop Profile Photo (1:1)'), findsOneWidget);
    expect(find.text('Apply'), findsOneWidget);
    expect(find.textContaining('Drag to adjust framing'), findsOneWidget);
  });
}
