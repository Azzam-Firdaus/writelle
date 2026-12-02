import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:writtle/core/utils/writtle_image_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(WrittleImagePicker.resetForTesting);

  group('WrittleImagePicker System Photo Picker Tests', () {
    test('WrittleImagePicker.initialize configures useAndroidPhotoPicker correctly', () {
      final mockAndroidPlatform = ImagePickerAndroid();
      ImagePickerPlatform.instance = mockAndroidPlatform;

      expect(mockAndroidPlatform.useAndroidPhotoPicker, isFalse);

      // Trigger initialization
      WrittleImagePicker.initialize();

      expect(mockAndroidPlatform.useAndroidPhotoPicker, isTrue);
    });

    test('WrittleImagePicker.initialize is idempotent and safe to call repeatedly', () {
      final platform = ImagePickerAndroid();
      ImagePickerPlatform.instance = platform;

      WrittleImagePicker.initialize();
      expect(platform.useAndroidPhotoPicker, isTrue);

      // The one-time guard must keep subsequent calls harmless.
      expect(() => WrittleImagePicker.initialize(), returnsNormally);
      expect(platform.useAndroidPhotoPicker, isTrue);
    });
  });
}
