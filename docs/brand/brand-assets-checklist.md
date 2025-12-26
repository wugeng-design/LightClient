# Brand 资源替换清单

> 项目: AriseEdx
> 更新日期: 2025-12-24
> 用途: 甲方定制品牌时需替换的所有资源

---

## 一、Brand 图片资源

### 1.1 Flutter 通用资源 (assets/)

| 资源 | 路径 | 尺寸 | 说明 |
|------|------|------|------|
| 应用 Logo | `assets/images/splash/app_logo.png` | 建议 512x512 | 启动页显示 |
| 启动背景 | `assets/images/splash/splash_background.png` | 全屏 | 启动页背景 |
| 应用图标(深色) | `assets/images/icons/app_icon_dark.png` | 建议 1024x1024 | 深色主题图标 |
| 应用图标(浅色) | `assets/images/icons/app_icon_light.png` | 建议 1024x1024 | 浅色主题图标 |

### 1.2 iOS 平台 (ios/)

**App 图标** - `ios/Runner/Assets.xcassets/AppIcon.appiconset/`

| 文件名 | 尺寸 (px) | 用途 |
|--------|-----------|------|
| Icon-App-20x20@1x.png | 20x20 | iPad Notifications |
| Icon-App-20x20@2x.png | 40x40 | iPhone Notifications |
| Icon-App-20x20@3x.png | 60x60 | iPhone Notifications |
| Icon-App-29x29@1x.png | 29x29 | iPad Settings |
| Icon-App-29x29@2x.png | 58x58 | iPhone Settings |
| Icon-App-29x29@3x.png | 87x87 | iPhone Settings |
| Icon-App-40x40@1x.png | 40x40 | iPad Spotlight |
| Icon-App-40x40@2x.png | 80x80 | iPhone Spotlight |
| Icon-App-40x40@3x.png | 120x120 | iPhone Spotlight |
| Icon-App-50x50@1x.png | 50x50 | iPad Spotlight (legacy) |
| Icon-App-50x50@2x.png | 100x100 | iPad Spotlight (legacy) |
| Icon-App-57x57@1x.png | 57x57 | iPhone App (legacy) |
| Icon-App-57x57@2x.png | 114x114 | iPhone App (legacy) |
| Icon-App-60x60@2x.png | 120x120 | iPhone App |
| Icon-App-60x60@3x.png | 180x180 | iPhone App |
| Icon-App-72x72@1x.png | 72x72 | iPad App (legacy) |
| Icon-App-72x72@2x.png | 144x144 | iPad App (legacy) |
| Icon-App-76x76@1x.png | 76x76 | iPad App |
| Icon-App-76x76@2x.png | 152x152 | iPad App |
| Icon-App-83.5x83.5@2x.png | 167x167 | iPad Pro App |
| Icon-App-1024x1024@1x.png | 1024x1024 | App Store |

**启动图** - `ios/Runner/Assets.xcassets/LaunchImage.imageset/`

| 文件名 | 用途 |
|--------|------|
| LaunchImage.png | 1x 设备 |
| LaunchImage@2x.png | 2x 设备 |
| LaunchImage@3x.png | 3x 设备 |

### 1.3 macOS 平台 (macos/)

**App 图标** - `macos/Runner/Assets.xcassets/AppIcon.appiconset/`

| 文件名 | 尺寸 (px) |
|--------|-----------|
| app_icon_16.png | 16x16 |
| app_icon_32.png | 32x32 |
| app_icon_64.png | 64x64 |
| app_icon_128.png | 128x128 |
| app_icon_256.png | 256x256 |
| app_icon_512.png | 512x512 |
| app_icon_1024.png | 1024x1024 |

### 1.4 Android 平台 (android/)

**App 图标** - `android/app/src/main/res/`

| 文件夹 | 文件名 | 尺寸 (px) |
|--------|--------|-----------|
| mipmap-mdpi | ic_launcher.png | 48x48 |
| mipmap-hdpi | ic_launcher.png | 72x72 |
| mipmap-xhdpi | ic_launcher.png | 96x96 |
| mipmap-xxhdpi | ic_launcher.png | 144x144 |
| mipmap-xxxhdpi | ic_launcher.png | 192x192 |

> 注意: Android 还需要 `ic_launcher_round.png` 用于圆形图标（如需要）

### 1.5 Web 平台 (web/)

| 资源 | 路径 | 尺寸 | 说明 |
|------|------|------|------|
| Favicon | `web/favicon.png` | 32x32 或 16x16 | 浏览器标签图标 |
| Icons | `web/icons/` | 多种 | PWA 图标 |

### 1.6 Windows 平台 (windows/)

| 资源 | 路径 | 说明 |
|------|------|------|
| App 图标 | `windows/runner/resources/app_icon.ico` | ICO 格式，包含多尺寸 |

---

## 二、Brand 文本配置

### 2.1 应用信息 (lib/core/config/app_config.dart)

```dart
// 📍 搜索关键词: APP_INFO

/// [APP_INFO] 应用名称
static const String appName = 'Light';  // ← 修改为甲方品牌名

/// [APP_INFO] 应用短标语
static const String appTagline = '教育平台';  // ← 修改为甲方标语

/// [APP_INFO] 应用简介/Slogan
static const String appSlogan = '集"教学、管理、互动"于一体的闭环式教学平台';

/// [APP_INFO] 应用描述
static const String appDescription = '本系统构建一个集"教学、管理、互动"于一体的...';

/// [APP_INFO] 支持邮箱
static const String supportEmail = 'walkinlight.ai@gmail.com';  // ← 修改为甲方邮箱

/// [APP_INFO] 官网地址
static const String? websiteUrl = null;  // ← 添加甲方官网

/// [APP_INFO] 客服电话
static const String? supportPhone = null;  // ← 添加客服电话
```

### 2.2 iOS Bundle 信息 (ios/Runner/Info.plist)

```xml
<key>CFBundleDisplayName</key>
<string>Light</string>  <!-- ← 修改为甲方 App 名称 -->

<key>CFBundleName</key>
<string>Light</string>  <!-- ← 修改为甲方 App 名称 -->
```

### 2.3 macOS Bundle 信息 (macos/Runner/Info.plist)

```xml
<key>CFBundleDisplayName</key>
<string>Light</string>  <!-- ← 修改为甲方 App 名称 -->

<key>CFBundleName</key>
<string>Light</string>  <!-- ← 修改为甲方 App 名称 -->
```

### 2.4 Android App 名称 (android/app/src/main/AndroidManifest.xml)

```xml
<application
    android:label="Light"  <!-- ← 修改为甲方 App 名称 -->
    ...>
```

### 2.5 Web 标题 (web/index.html)

```html
<title>Light</title>  <!-- ← 修改为甲方 App 名称 -->
```

---

## 三、服务器地址配置

### 3.1 环境配置 (lib/core/config/environment_config.dart)

```dart
/// 业务 API 服务器地址
static String get apiBaseUrl {
  switch (current) {
    case Environment.development:
      return 'https://114.55.60.47:7799';     // ← 开发环境
    case Environment.staging:
      return 'https://114.55.60.47:9933';     // ← 预发环境
    case Environment.production:
      return 'https://xxx.xxx.xxx';           // ← 正式环境 (TODO)
  }
}

/// XMPP 服务器域名
static String get xmppDomain {
  switch (current) {
    case Environment.development:
      return '114.55.60.47';                  // ← 开发环境
    case Environment.staging:
      return '114.55.60.47';                  // ← 预发环境
    case Environment.production:
      return 'xxx.xxx.xxx';                   // ← 正式环境 (TODO)
  }
}
```

### 3.2 需配置的地址清单

| 配置项 | 当前值 | 正式环境值 |
|--------|--------|------------|
| API Base URL | https://114.55.60.47:7799 | ⏳ 待配置 |
| CDN Base URL | (同 API) | ⏳ 待配置 |
| Upload Service URL | (同 API) | ⏳ 待配置 |
| XMPP Domain | 114.55.60.47 | ⏳ 待配置 |
| XMPP TCP Port | 5222 | ⏳ 待确认 |
| XMPP WebSocket Port | 5280/5443 | ⏳ 待确认 |

---

## 四、协议文本内容

### 4.1 服务端协议 API

| API | 说明 | 状态 |
|-----|------|------|
| `GET /api/v1/agreement/user` | 用户协议 HTML 内容 | ⏳ 待替换 |
| `GET /api/v1/agreement/privacy` | 隐私政策 HTML 内容 | ⏳ 待替换 |

### 4.2 协议内容要求

| 项目 | 要求 | 说明 |
|------|------|------|
| 格式 | HTML | 服务端返回 HTML，App 使用 WebView 渲染 |
| 语言 | 中文/英文 | 根据需要提供多语言版本 |
| 版本号 | 如 1.0.0 | 用于检测协议更新 |
| 生效日期 | 如 2025-01-01 | 协议生效时间 |

### 4.3 甲方需提供

- [ ] 《用户协议》正式文本（Word/HTML 均可）
- [ ] 《隐私政策》正式文本（Word/HTML 均可）
- [ ] 协议版本号
- [ ] 公司法律主体名称
- [ ] 联系方式（邮箱/电话）

---

## 五、替换流程建议

### 5.1 图标替换工具

推荐使用自动化工具生成各尺寸图标：

1. **flutter_launcher_icons** (推荐)
   ```yaml
   # pubspec.yaml
   dev_dependencies:
     flutter_launcher_icons: ^0.14.3

   flutter_launcher_icons:
     android: true
     ios: true
     image_path: "assets/icon/icon.png"  # 提供 1024x1024 原图
   ```
   ```bash
   flutter pub run flutter_launcher_icons
   ```

2. **在线工具**
   - [App Icon Generator](https://appicon.co/)
   - [MakeAppIcon](https://makeappicon.com/)

### 5.2 替换步骤

1. **准备原始素材**
   - 应用图标: 1024x1024 PNG (无透明背景)
   - 启动 Logo: 512x512 PNG (透明背景可选)
   - 启动背景: 全屏尺寸 PNG

2. **生成各尺寸图标**
   ```bash
   flutter pub run flutter_launcher_icons
   ```

3. **手动替换启动图**
   - iOS: `ios/Runner/Assets.xcassets/LaunchImage.imageset/`
   - Flutter: `assets/images/splash/`

4. **修改文本配置**
   - `lib/core/config/app_config.dart`
   - 各平台 Info.plist / AndroidManifest.xml

5. **配置服务器地址**
   - `lib/core/config/environment_config.dart`

6. **Clean Build**
   ```bash
   flutter clean
   flutter pub get
   flutter build ios
   flutter build apk
   ```

---

## 六、应用商店配置

### 6.1 甲方需提供的账号

| 账号 | 费用 | 说明 |
|------|------|------|
| Apple Developer | $99/年 | iOS/macOS 上架必需 |
| Google Play Console | $25 一次性 | Android 上架必需 |

### 6.2 应用商店素材

| 素材 | iOS 规格 | Android 规格 |
|------|----------|--------------|
| 应用截图 | 6.7"/6.5"/5.5" iPhone + iPad | 手机 + 平板 |
| 应用图标 | 1024x1024 | 512x512 |
| 功能图 | 1024x500 (可选) | 1024x500 |
| 预览视频 | 可选 | 可选 |
| 应用简介 | 4000 字符 | 4000 字符 |
| 简短描述 | - | 80 字符 |
| 关键词 | 100 字符 | 无 |

### 6.3 必填 URL

| URL | 用途 | 状态 |
|-----|------|------|
| 隐私政策 URL | App Store / Google Play 必填 | ⏳ |
| 技术支持 URL | App Store 必填 | ⏳ |
| 营销 URL | 可选 | ⏳ |

---

## 七、验证清单

| 平台 | 验证项 | 状态 |
|------|--------|------|
| iOS | App 图标显示正确 | ⏳ |
| iOS | 启动画面显示正确 | ⏳ |
| iOS | App 名称显示正确 | ⏳ |
| Android | App 图标显示正确 | ⏳ |
| Android | 启动画面显示正确 | ⏳ |
| Android | App 名称显示正确 | ⏳ |
| macOS | App 图标显示正确 | ⏳ |
| Web | Favicon 显示正确 | ⏳ |
| App 内 | 关于页面信息正确 | ⏳ |
| App 内 | 侧边栏品牌显示正确 | ⏳ |

---

**备注**：
- ✅ 已完成
- ⏳ 待完成
- 图标建议提供 PNG 格式，1024x1024 分辨率
- 正式上架前必须替换所有占位资源
