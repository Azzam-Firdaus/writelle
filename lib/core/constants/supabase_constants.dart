/// Supabase public configuration constants.
/// Ref: docs/technical/DATABASE_AND_API.md and docs/technical/IMPLEMENTATION_AND_TESTING.md (SEC-04)
abstract class SupabaseConstants {
  /// Base project URL (without /rest/v1/ suffix for SDK compatibility)
  static const String supabaseUrl = 'https://wjnnfumpdlllzurjbgza.supabase.co';

  /// Public publishable key (safe to include in client builds)
  /// NEVER place service_role secret here.
  static const String supabasePublishableKey = 'sb_publishable_myIyUeEbSYzF72j1Fwge-w_AKR0TQlz';

  /// Web Client ID from Google Cloud Console for Native Google Sign-In
  static const String googleWebClientId =
      '1011167162168-pvsmi6s2jq24uvfigp4ordfo2tvj97qh.apps.googleusercontent.com';
}
