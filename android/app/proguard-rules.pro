# ==============================================================================
# HIGH-EFFICIENCY PROGUARD & R8 OPTIMIZATION RULES FOR WRITTELLE
# ==============================================================================

# 1. Bytecode Shrinking, Inlining & Obfuscation Repackaging
-repackageclasses ''
-allowaccessmodification
-optimizationpasses 5

# 2. General Keep Rules for Native JNI & Annotations
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
-keep @androidx.annotation.Keep class * { *; }
-keep class * {
    @androidx.annotation.Keep <fields>;
    @androidx.annotation.Keep <methods>;
}

-keepclasseswithmembernames class * {
    native <methods>;
}

# 3. Flutter Engine & Generated Plugin Registrant
-keep class io.flutter.embedding.engine.FlutterJNI { *; }
-keep class * implements io.flutter.embedding.engine.plugins.FlutterPlugin { *; }
-keep class * implements io.flutter.embedding.engine.plugins.activity.ActivityAware { *; }
-keep class * implements io.flutter.plugin.common.PluginRegistry$PluginRegistrantCallback { *; }
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }

# 4. Google Sign-In & Play Services Authentication
-keep class com.google.android.gms.auth.api.signin.GoogleSignInAccount { *; }
-keep class com.google.android.gms.auth.api.signin.GoogleSignInOptions { *; }
-keep class com.google.android.gms.auth.api.signin.GoogleSignInOptions$Builder { *; }
-keep class com.google.android.gms.auth.api.signin.internal.SignInConfiguration { *; }
-keep class com.google.android.gms.common.api.Scope { *; }
-keep class com.google.android.gms.common.api.Status { *; }
-keep class com.google.android.gms.common.api.GoogleApiActivity { *; }

# 5. Image Picker & FileProvider
-keep class androidx.core.content.FileProvider { *; }
-keep class io.flutter.plugins.imagepicker.ImagePickerPlugin { *; }
-keep class io.flutter.plugins.imagepicker.ImagePickerFileProvider { *; }

# 6. Share Plus
-keep class dev.fluttercommunity.plus.share.** { *; }

# 7. Strip Debug Logs in Release DEX Bytecode
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int d(...);
    public static int i(...);
}

# 8. Suppress Non-Fatal Lint / Compile Warnings
-dontwarn io.flutter.**
-dontwarn com.google.android.gms.**
-dontwarn androidx.**
