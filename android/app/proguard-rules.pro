# Keep app entry point and native MethodChannel registration
-keep class tj.samad.samad_app.MainActivity { *; }

# Keep WebView JavaScript bridge entry points called from JS
-keepattributes *Annotation*
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# Keep webview_flutter Pigeon/proxy callback classes intact under R8
-keep class io.flutter.plugins.webviewflutter.** { *; }

# Keep file open/share plugin classes referenced from intents/FileProvider
-keep class com.crazecoder.openfile.** { *; }
-keep class dev.fluttercommunity.plus.share.** { *; }

# Keep local_auth / AndroidX BiometricPrompt and app_links entry points intact under R8
-keep class androidx.biometric.** { *; }
-keep class io.flutter.plugins.localauth.** { *; }
-keep class com.llfbandit.app_links.** { *; }
