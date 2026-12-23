# Keep Flutter plugin & reflection-sensitive classes safe under R8
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Keep Syncfusion PDF viewer native/JNI helpers
-keep class com.syncfusion.** { *; }
-dontwarn com.syncfusion.**

# Keep AndroidX / OkHttp / Gson / SQLite safely
-dontwarn okhttp3.**
-dontwarn okio.**
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
