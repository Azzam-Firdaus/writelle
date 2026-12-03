/// Single source of truth for the app identity shown in Settings and About.
///
/// Keep these values in sync with `version:` in `pubspec.yaml`.
class AppInfo {
  const AppInfo._();

  static const String name = 'Writelle';
  static const String tagline = 'Sanctuary of Words';
  static const String version = '1.0.4';
  static const String buildNumber = '5';

  /// Public, shareable legal page hosted outside the app bundle.
  static const String publicPrivacyPolicyUrl =
      'https://writelle.pages.dev/privacy_policy';
}
