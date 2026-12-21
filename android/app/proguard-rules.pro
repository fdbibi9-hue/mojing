# 墨荆 release R8 保留规则（2.2.6+）
# Flutter 引擎、插件注册与原生入口由各自 consumer rules 保留；
# 这里仅保留应用入口与 Kotlin 协程/反射可能用到的元数据，避免误删。
-keep class com.mojing.app.MainActivity { *; }
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod
-dontwarn io.flutter.embedding.**
