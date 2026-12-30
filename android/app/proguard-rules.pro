# 墨荆 Android Release R8 保留规则
# Flutter 引擎、插件注册与原生入口由各自 consumer rules 保留；
# 这里补齐应用入口、JNI/FFI、常用插件与序列化相关类，避免 Release 运行时崩溃。

# ---- 应用入口 ----
-keep class com.mojing.app.** { *; }
-keep class com.mojing.app.MainActivity { *; }

# ---- Flutter 引擎与插件 ----
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }

# ---- JNI / FFI 桥接（热更 Rust 核心 libmojing_ffi、jni / jni_flutter）----
-keep class com.github.dart_lang.jni.** { *; }
-keep class com.github.dart_lang.jni_flutter.** { *; }
-keep class * implements io.flutter.plugin.common.MethodChannel$MethodCallHandler { *; }
-keepclasseswithmembernames class * {
    native <methods>;
}
-keep class **.mojing_ffi.** { *; }
-keep class **.MojingFfi** { *; }

# ---- 本地存储 / 打开链接 / 版本信息 ----
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keep class io.flutter.plugins.urllauncher.** { *; }
-keep class dev.fluttercommunity.plus.packageinfo.** { *; }
-keep class dev.fluttercommunity.plus.connectivity.** { *; }

# ---- 音频与媒体 ----
-keep class com.ryanheise.just_audio.** { *; }
-keep class com.ryanheise.audio_session.** { *; }
-keep class com.google.android.exoplayer2.** { *; }
-keep class androidx.media.** { *; }
-keep class androidx.media3.** { *; }

# ---- 选图 ----
-keep class io.flutter.plugins.imagepicker.** { *; }

# ---- 常用序列化 / 注解 / 反射元数据 ----
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod, Exceptions
-keepattributes SourceFile, LineNumberTable
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}
-keep @androidx.annotation.Keep class * { *; }
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}

# Flutter / Play Core 拆分安装在部分构建链路上可能被引用，缺类时不视为错误
-dontwarn io.flutter.embedding.**
-dontwarn com.google.android.play.core.**
-dontwarn com.ryanheise.**
-dontwarn com.github.dart_lang.jni.**
