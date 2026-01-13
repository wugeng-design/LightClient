# Android 后台推送通知问题解决方案

## 🔍 问题描述

**现象**：
- ✅ 应用在前台时能立即收到推送通知
- ❌ 应用在后台时收不到推送通知
- ❌ 应用被杀死后收不到推送通知
- ⚠️ 回到前台后，后台的推送才"补发"过来

**根本原因**：
Android 系统（特别是国产手机）为了省电，会限制后台应用的活动，包括推送通知的接收。

---

## 📱 解决方案

### 方案 1: 用户手动设置（最简单但需要用户配合）

引导用户在手机设置中为你的应用设置白名单：

#### 小米 (MIUI)
1. 设置 → 应用设置 → 应用管理 → Light
2. 省电策略 → 无限制
3. 自启动 → 开启
4. 后台弹出界面 → 允许

#### 华为 (EMUI/HarmonyOS)
1. 设置 → 应用 → 应用启动管理 → Light
2. 手动管理 → 全部开启（自动启动、允许后台活动、允许后台弹出）

#### OPPO/OnePlus (ColorOS)
1. 设置 → 电池 → 应用耗电管理 → Light → 允许后台运行
2. 设置 → 应用管理 → Light → 电池 → 允许后台运行

#### vivo (OriginOS/FuntouchOS)
1. 设置 → 电池 → 后台高耗电 → Light → 允许
2. 设置 → 更多设置 → 权限管理 → 自启动 → Light → 开启

---

### 方案 2: 代码层面优化（推荐实施）

#### 2.1 添加后台保活权限

在 `AndroidManifest.xml` 中添加：

```xml
<!-- 后台推送相关权限 -->
<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" />
<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC" />
```

#### 2.2 请求忽略电池优化

创建一个引导页面，请求用户允许应用忽略电池优化：

```dart
// lib/core/services/battery_optimization_service.dart
import 'package:flutter/services.dart';

class BatteryOptimizationService {
  static const MethodChannel _channel =
      MethodChannel('com.light.app/battery_optimization');

  /// 检查是否忽略电池优化
  static Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      final result = await _channel.invokeMethod<bool>('isIgnoring');
      return result ?? false;
    } catch (e) {
      return false;
    }
  }

  /// 请求忽略电池优化
  static Future<bool> requestIgnoreBatteryOptimizations() async {
    try {
      final result = await _channel.invokeMethod<bool>('requestIgnore');
      return result ?? false;
    } catch (e) {
      return false;
    }
  }

  /// 显示引导对话框
  static Future<void> showGuidanceDialog(BuildContext context) async {
    final isIgnoring = await isIgnoringBatteryOptimizations();
    if (isIgnoring) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('开启推送通知'),
        content: const Text(
          '为了确保您能及时收到消息通知，请允许应用在后台运行。\n\n'
          '这不会消耗过多电量，只是让系统允许应用接收推送通知。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('稍后'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await requestIgnoreBatteryOptimizations();
            },
            child: const Text('去设置'),
          ),
        ],
      ),
    );
  }
}
```

原生 Android 实现（需要创建）：

```kotlin
// android/app/src/main/kotlin/com/light/app/BatteryOptimizationChannel.kt
package com.light.app

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class BatteryOptimizationChannel(
    private val context: Context,
    flutterEngine: FlutterEngine
) {
    companion object {
        private const val CHANNEL = "com.light.app/battery_optimization"
    }

    init {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isIgnoring" -> {
                        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(context.packageName))
                    }
                    "requestIgnore" -> {
                        try {
                            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                            intent.data = Uri.parse("package:${context.packageName}")
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            context.startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
```

#### 2.3 配置极光推送的厂商通道

极光推送支持各大厂商的推送通道（小米、华为、OPPO、vivo 等），这些通道是系统级的，不受应用后台限制。

在 `android/app/build.gradle` 中添加厂商通道依赖：

```gradle
dependencies {
    // 极光推送厂商通道（根据需要选择）
    implementation 'cn.jiguang.sdk.plugin:xiaomi:5.2.2'  // 小米
    implementation 'cn.jiguang.sdk.plugin:huawei:5.2.2'  // 华为
    implementation 'cn.jiguang.sdk.plugin:oppo:5.2.2'    // OPPO
    implementation 'cn.jiguang.sdk.plugin:vivo:5.2.2'    // vivo
    implementation 'cn.jiguang.sdk.plugin:meizu:5.2.2'   // 魅族
}
```

然后在极光开发者平台配置各厂商的推送参数（AppId、AppKey、AppSecret）。

---

### 方案 3: 使用前台服务（适用于特定场景）

如果你的应用需要长时间后台接收推送（如即时通讯应用），可以使用前台服务保活：

```dart
// 启动前台服务
void startForegroundService() {
  // 通过 MethodChannel 调用原生代码启动前台服务
  // 前台服务会在状态栏显示一个持续的通知
}
```

**注意**：前台服务会显示一个"正在运行"的通知，用户体验不如厂商通道好。

---

## 🎯 推荐实施顺序

### 第一阶段：快速验证（测试环境）
1. ✅ **手动设置白名单**（5分钟）
   - 在测试设备上手动将应用加入白名单
   - 验证后台推送是否正常

### 第二阶段：集成厂商通道（生产环境）
2. ✅ **集成厂商推送通道**（1-2天）
   - 在极光开发者平台申请各厂商推送权限
   - 集成厂商通道 SDK
   - 配置推送参数
   - **这是最有效的解决方案！**

### 第三阶段：用户引导（增强体验）
3. ✅ **实现电池优化引导**（半天）
   - 添加引导页面
   - 在首次登录或重要功能页面提示用户
   - 提供跳转到系统设置的快捷入口

---

## 🔧 调试技巧

### 验证后台推送是否正常

#### 测试步骤：
1. 打开应用并登录
2. 按 Home 键将应用切到后台
3. 等待 5 秒
4. 从服务端发送推送通知
5. 观察是否立即收到通知（而不是回到前台才收到）

#### 日志检查：
```bash
# 查看极光推送连接状态
adb logcat | grep "jpush\|极光"

# 查看系统推送服务
adb logcat | grep "FirebaseMessaging\|PushService"
```

### 常见问题排查

#### Q1: 添加白名单后还是收不到？
- 检查是否真的添加成功（在系统设置中确认）
- 重启应用
- 检查极光连接状态日志

#### Q2: 不同手机厂商效果不一样？
- 这是正常的，每个厂商的限制策略不同
- **集成厂商通道是最根本的解决方案**

#### Q3: 有些推送能收到，有些收不到？
- 可能是推送优先级问题
- 高优先级推送更容易穿透后台限制
- 在服务端设置推送为高优先级

---

## 📊 效果对比

| 方案 | 实施难度 | 效果 | 用户体验 | 适用场景 |
|------|---------|------|---------|---------|
| 手动白名单 | ⭐ 简单 | ⭐⭐⭐ 好 | ⭐⭐ 需要用户操作 | 测试验证 |
| 厂商通道 | ⭐⭐⭐ 中等 | ⭐⭐⭐⭐⭐ 优秀 | ⭐⭐⭐⭐⭐ 无感知 | **生产环境推荐** |
| 前台服务 | ⭐⭐ 较简单 | ⭐⭐⭐⭐ 很好 | ⭐⭐ 有通知常驻 | IM 类应用 |
| 电池优化引导 | ⭐⭐ 较简单 | ⭐⭐⭐ 中等 | ⭐⭐⭐ 一次性操作 | 辅助方案 |

---

## 🚀 立即行动

### 最快的测试方法（5分钟）：
1. 打开测试设备的设置
2. 找到"电池"或"省电"设置
3. 将 Light 应用添加到"不受限制"或"白名单"
4. 测试后台推送

### 长期解决方案（推荐）：
联系极光推送技术支持，申请并配置厂商推送通道。这是业界标准做法，微信、QQ 等应用都是这样实现的。
