# Pushy 推送服务 - 防止代码混淆 (按官方文档配置)
-dontwarn me.pushy.**
-keep class me.pushy.** { *; }

# AndroidX 和 Support Library 核心组件
-keep class androidx.core.app.** { *; }
-keep class android.support.v4.app.** { *; }
