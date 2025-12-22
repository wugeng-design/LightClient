# 多平台应用商店审核要求对比

> 适用于 AriseEdx 教育应用

---

## 一、平台审核要求对比

| 要求项 | iOS (App Store) | Android (Google Play) | macOS (Mac App Store) | Windows (Microsoft Store) |
|--------|-----------------|----------------------|----------------------|---------------------------|
| **账号删除** | 必须 | 必须 (2024起) | 必须 | 建议 |
| **隐私政策** | 必须 | 必须 | 必须 | 必须 |
| **第三方登录→平台登录** | 必须 Apple | 不强制 | 必须 Apple | 不强制 |
| **应用内购买限制** | 必须 IAP | 可用第三方支付 | 必须 IAP | 可用第三方支付 |
| **权限描述本地化** | 强烈建议 | 建议 | 强烈建议 | 不需要 |
| **内容分级** | 自评 | 自评问卷 | 自评 | IARC 问卷 |
| **审核周期** | 1-3 天 | 几小时-7天 | 1-3 天 | 1-3 天 |

---

## 二、各平台详细要求

### 2.1 iOS App Store

**严格程度**: ★★★★★

| 分类 | 要求 | AriseEdx 状态 |
|------|------|---------------|
| 账号删除 | Guideline 5.1.1 必须 | ❌ 需添加 |
| 隐私政策 | 必须在 App 和 ASC 提供 | ❌ 需添加 |
| Sign in with Apple | 有第三方登录时必须 | ✅ 当前仅邮箱登录 |
| IAP | 数字内容/服务必须使用 | ✅ 无支付功能 |
| 权限说明 | Info.plist 必须声明 | ✅ 已配置 |
| 后台模式 | 必须真实使用 | ✅ 未使用 |
| IDFA/ATT | 使用需声明 | ✅ 未使用 |

### 2.2 Google Play (Android)

**严格程度**: ★★★★☆

| 分类 | 要求 | AriseEdx 状态 |
|------|------|---------------|
| 账号删除 | 2024年起必须 | ❌ 需添加 |
| 隐私政策 | 必须提供链接 | ❌ 需添加 |
| 数据安全声明 | 必须在 Console 填写 | ⚠️ 待填写 |
| 目标 API 级别 | 必须 ≥ 34 (Android 14) | ⚠️ 需检查 |
| 权限声明 | AndroidManifest.xml | ✅ Flutter 自动处理 |
| 64位支持 | 必须 | ✅ Flutter 默认支持 |
| 内容分级 | IARC 问卷 | ⚠️ 待填写 |

**Google Play 特殊要求**:
```xml
<!-- android/app/src/main/AndroidManifest.xml -->
<!-- 需检查的权限 -->
<uses-permission android:name="android.permission.CAMERA" />
<uses-permission android:name="android.permission.RECORD_AUDIO" />
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" />
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" />
```

### 2.3 Mac App Store (macOS)

**严格程度**: ★★★★★ (与 iOS 相同)

| 分类 | 要求 | AriseEdx 状态 |
|------|------|---------------|
| 账号删除 | 必须 | ❌ 需添加 |
| 隐私政策 | 必须 | ❌ 需添加 |
| Sandbox | 必须启用 App Sandbox | ⚠️ 需配置 |
| Hardened Runtime | 必须启用 | ⚠️ 需配置 |
| 公证 (Notarization) | 必须 | ⚠️ 需配置 |
| Sign in with Apple | 有第三方登录时必须 | ✅ 当前仅邮箱登录 |

**macOS 额外配置**:
```
macos/Runner/DebugProfile.entitlements
macos/Runner/Release.entitlements

需配置:
- com.apple.security.app-sandbox = true
- com.apple.security.network.client = true (网络访问)
- com.apple.security.files.user-selected.read-write = true (文件访问)
```

### 2.4 Microsoft Store (Windows)

**严格程度**: ★★★☆☆

| 分类 | 要求 | AriseEdx 状态 |
|------|------|---------------|
| 账号删除 | 建议但不强制 | ❌ 建议添加 |
| 隐私政策 | 必须提供链接 | ❌ 需添加 |
| 年龄分级 | IARC 问卷 | ⚠️ 待填写 |
| MSIX 打包 | 必须 | ⚠️ 需配置 |
| 64位支持 | 必须 | ✅ Flutter 支持 |

---

## 三、跨平台共通修复项

以下功能**所有平台都需要**，建议统一实现：

### 3.1 账号删除功能

```dart
// 所有平台通用
// lib/features/profile/presentation/pages/profile_page.dart
ProfileSettingItem(
  icon: Icons.delete_forever_outlined,
  title: l10n.deleteAccount,
  iconColor: Colors.red,
  onTap: () => ProfileDialogs.showDeleteAccountDialog(context, ref, l10n),
),
```

### 3.2 隐私政策页面

```dart
// 所有平台通用
// lib/features/profile/presentation/pages/privacy_policy_page.dart
```

### 3.3 用户协议页面

```dart
// 所有平台通用
// lib/features/profile/presentation/pages/user_agreement_page.dart
```

---

## 四、平台特定配置

### 4.1 iOS 特定

**文件**: `ios/Runner/Info.plist`
```xml
<!-- 权限描述 -->
<key>NSCameraUsageDescription</key>
<string>Camera access is required...</string>
```

**文件**: `ios/Runner/zh-Hans.lproj/InfoPlist.strings`
```
NSCameraUsageDescription = "需要访问相机...";
```

### 4.2 Android 特定

**文件**: `android/app/build.gradle`
```gradle
android {
    defaultConfig {
        targetSdkVersion 34  // 必须 >= 34
    }
}
```

**文件**: `android/app/src/main/AndroidManifest.xml`
```xml
<!-- 可选：如果需要前台服务 -->
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
```

### 4.3 macOS 特定

**文件**: `macos/Runner/Release.entitlements`
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "...">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.network.client</key>
    <true/>
    <key>com.apple.security.files.user-selected.read-write</key>
    <true/>
</dict>
</plist>
```

### 4.4 Windows 特定

**MSIX 打包配置** - 使用 `msix` 包：
```yaml
# pubspec.yaml
dev_dependencies:
  msix: ^3.16.0

# 配置
msix_config:
  display_name: Arise Edx
  publisher_display_name: Your Company
  identity_name: com.company.ariseedx
  msix_version: 1.0.0.0
  capabilities: internetClient
```

---

## 五、审核时间线建议

| 阶段 | 任务 | 预估时间 |
|------|------|----------|
| 1 | 实现账号删除 + 隐私政策（通用） | 1 天 |
| 2 | iOS 权限本地化 | 0.5 天 |
| 3 | Android 检查 targetSdk + 数据安全声明 | 0.5 天 |
| 4 | macOS entitlements 配置 | 0.5 天 |
| 5 | Windows MSIX 打包配置 | 0.5 天 |
| 6 | 各平台商店信息填写 | 1 天 |

**总计**: 约 4 天

---

## 六、各商店提交清单

### App Store Connect (iOS/macOS)

- [ ] 隐私政策 URL
- [ ] 支持 URL
- [ ] 营销 URL (可选)
- [ ] 联系邮箱
- [ ] App 截图 (各尺寸)
- [ ] App 描述
- [ ] 关键词
- [ ] 版本说明
- [ ] 年龄分级
- [ ] App 预览视频 (可选)
- [ ] 审核备注 + 测试账号

### Google Play Console (Android)

- [ ] 隐私政策 URL
- [ ] 数据安全声明（详细问卷）
- [ ] 内容分级 (IARC)
- [ ] 目标受众和内容
- [ ] App 截图
- [ ] 功能图
- [ ] 宣传视频 (可选)
- [ ] 简短描述 (80字)
- [ ] 完整描述
- [ ] 版本说明
- [ ] 联系邮箱

### Microsoft Partner Center (Windows)

- [ ] 隐私政策 URL
- [ ] 支持 URL
- [ ] 年龄分级 (IARC)
- [ ] App 截图
- [ ] 描述
- [ ] 版本说明
- [ ] 系统要求

---

## 七、中国特殊要求

如果在中国大陆发布：

| 平台 | 额外要求 |
|------|----------|
| iOS (中国区) | 无额外要求 |
| 华为应用市场 | 软著证书、ICP备案、隐私政策 |
| 小米应用商店 | 软著证书、开发者资质 |
| OPPO/VIVO | 类似华为 |
| 应用宝 | 软著证书、隐私政策 |

**建议**: 先完成 iOS + Google Play，再处理国内安卓市场。

---

## 八、优先级建议

```
第一优先级 (阻塞发布):
├── 账号删除功能 (iOS/Android 强制)
└── 隐私政策页面 (所有平台)

第二优先级 (影响审核):
├── iOS 权限本地化
├── Android targetSdk >= 34
└── 用户协议页面

第三优先级 (提升体验):
├── 关于页面完善
├── macOS sandbox 配置
└── Windows MSIX 配置
```
