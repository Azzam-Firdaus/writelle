import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

/// Centralized utility for picking and cropping images across the Writelle application.
/// Strictly enforces the privacy-preserving Android System Photo Picker (MediaStore.ACTION_PICK_IMAGES)
/// as the primary selection mechanism, requiring ZERO storage permissions on modern Android versions,
/// while providing automated system fallbacks for older devices.
class WrittleImagePicker {
  static final ImagePicker _picker = ImagePicker();
  static bool _initialized = false;

  /// Resets the one-time initialization guard.
  ///
  /// Test-only helper so suites can verify the first-run configuration
  /// deterministically regardless of test ordering.
  @visibleForTesting
  static void resetForTesting() {
    _initialized = false;
  }

  /// Globally initializes and prioritizes the Android System Photo Picker.
  static void initialize() {
    if (_initialized) return;
    try {
      final ImagePickerPlatform platform = ImagePickerPlatform.instance;
      if (platform is ImagePickerAndroid) {
        platform.useAndroidPhotoPicker = true;
        debugPrint('[WrittleImagePicker] Android System Photo Picker activated successfully (useAndroidPhotoPicker = true).');
      }
    } catch (e) {
      debugPrint('[WrittleImagePicker] Notice during photo picker initialization: $e');
    }
    _initialized = true;
  }

  /// Picks an image from the system photo picker without requesting broad gallery permissions.
  /// Returns `null` if user cancels or dismisses the selection.
  static Future<XFile?> pickImage({
    double? maxWidth = 2400,
    double? maxHeight = 2400,
    int? imageQuality = 90,
  }) async {
    initialize();
    try {
      return await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        imageQuality: imageQuality,
      );
    } catch (e) {
      debugPrint('[WrittleImagePicker] Image pick error: $e');
      return null;
    }
  }

}
