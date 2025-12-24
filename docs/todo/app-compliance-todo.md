# App 合规与功能待办清单

> 项目: AriseEdx
> 更新日期: 2025-12-24
> 状态: 进行中

---

## 一、用户协议与隐私政策

### 1.1 首次启动协议弹窗

| 任务 | 负责方 | 状态 | 说明 |
|------|--------|------|------|
| 协议弹窗 UI 组件 | 移动端 | ✅ 已完成 | 首次启动显示，必须同意才能使用 |
| 用户协议页面 | 移动端 | ✅ 已完成 | `/api/v1/agreement/user` 返回 HTML |
| 隐私政策页面 | 移动端 | ✅ 已完成 | `/api/v1/agreement/privacy` 返回 HTML |
| 本地存储同意状态 | 移动端 | ✅ 已完成 | SharedPreferences 持久化 |
| i18n 国际化 | 移动端 | ✅ 已完成 | 中/英文支持 |
| **用户协议正式内容** | 服务端 | ⏳ 待替换 | 替换为甲方正式协议文本 |
| **隐私政策正式内容** | 服务端 | ⏳ 待替换 | 替换为甲方正式隐私政策 |

### 1.2 协议同意记录上传

| 任务 | 负责方 | 状态 | 说明 |
|------|--------|------|------|
| `POST /api/v1/agreement/consent` | 服务端 | ⏳ 待开发 | 记录用户同意，详见 API 文档 |
| 数据库表 `user_consents` | 服务端 | ⏳ 待开发 | 存储同意记录 |
| 登录成功后调用上传 | 移动端 | ⏳ 待开发 | 等服务端 API 就绪 |
| 上传失败静默重试 | 移动端 | ⏳ 待开发 | 后台重试机制 |

### 1.3 协议版本更新检测

| 任务 | 负责方 | 状态 | 说明 |
|------|--------|------|------|
| `GET /api/v1/agreement/status` | 服务端 | ⏳ 待开发 | 检查是否需要重新同意 |
| 数据库表 `agreement_versions` | 服务端 | ⏳ 待开发 | 存储协议版本信息 |
| 协议版本管理后台 | 服务端 | ⏳ 待开发 | 更新协议时设置新版本 |
| 登录后检查协议状态 | 移动端 | ⏳ 待开发 | 版本过旧时重新弹窗 |

---

## 二、App 版本更新检测

### 2.1 强制更新 / 推荐更新

| 任务 | 负责方 | 状态 | 说明 |
|------|--------|------|------|
| `GET /api/v1/app/version` | 服务端 | ⏳ 待开发 | 返回最新版本信息 |
| 版本管理后台 | 服务端 | ⏳ 待开发 | 设置最新版本、强制更新版本 |
| 启动时检查版本 | 移动端 | ⏳ 待开发 | 比较本地版本与服务端 |
| 强制更新弹窗 | 移动端 | ⏳ 待开发 | 低于最低版本时强制跳转商店 |
| 推荐更新弹窗 | 移动端 | ⏳ 待开发 | 有新版本时可选更新 |

### 2.2 版本检测 API 设计

```http
GET /api/v1/app/version?platform=ios&current_version=1.0.0
```

```json
{
  "code": 0,
  "data": {
    "latest_version": "1.2.0",
    "min_version": "1.0.0",        // 低于此版本强制更新
    "update_required": false,      // 是否强制更新
    "update_recommended": true,    // 是否推荐更新
    "update_url": "https://apps.apple.com/app/xxx",
    "release_notes": "1. 修复已知问题\n2. 性能优化"
  }
}
```

---

## 三、权限描述本地化

### 3.1 iOS 权限描述

| 任务 | 负责方 | 状态 | 说明 |
|------|--------|------|------|
| `InfoPlist.strings` 英文 | 移动端 | ✅ 已完成 | Camera/Microphone/Photo |
| `InfoPlist.strings` 中文 | 移动端 | ✅ 已完成 | 相机/麦克风/照片库 |
| Xcode 项目本地化配置 | 移动端 | ✅ 已完成 | knownRegions 配置 |

### 3.2 验证步骤

| 任务 | 负责方 | 状态 | 说明 |
|------|--------|------|------|
| Clean Build 后测试 | 移动端 | ⏳ 待验证 | flutter clean && flutter build |
| 中文设备测试权限弹窗 | 移动端 | ⏳ 待验证 | 确认显示中文描述 |
| 英文设备测试权限弹窗 | 移动端 | ⏳ 待验证 | 确认显示英文描述 |

---

## 四、App Store 审核准备

### 4.1 隐私合规

| 任务 | 负责方 | 状态 | 说明 |
|------|--------|------|------|
| App Privacy 问卷填写 | 运营 | ⏳ 待完成 | App Store Connect 配置 |
| 隐私政策 URL | 运营 | ⏳ 待确认 | App Store 提交需要 |
| 数据收集说明 | 运营 | ⏳ 待完成 | 说明收集哪些用户数据 |

### 4.2 安全检查

| 任务 | 负责方 | 状态 | 说明 |
|------|--------|------|------|
| Debug 功能隐藏（审核模式） | 移动端 | ✅ 已完成 | APPLE_REVIEW_MODE 编译开关 |
| 安全日志拦截器 | 移动端 | ✅ 已完成 | 敏感信息脱敏 |
| 代码自查修复 | 移动端 | ✅ 已完成 | 审核风险点修复 |

### 4.3 证书与配置

| 任务 | 负责方 | 状态 | 说明 |
|------|--------|------|------|
| 正式服务器 HTTPS 证书 | 运维 | ⏳ 待配置 | 替换自签名证书 |
| CDN 配置 | 运维 | ⏳ 待配置 | 静态资源加速 |
| 海外服务器部署 | 运维 | ⏳ 待部署 | 如需海外用户 |

---

## 五、服务器地址配置

### 5.1 正式环境地址

> 📌 **当前值**: `light1.walkinlight.ai`（待甲方确认是否需要更换）

| 配置项 | 当前值 | 说明 |
|--------|--------|------|
| API Base URL | `https://light1.walkinlight.ai` (443) | ⏳ 待甲方确认 |
| CDN Base URL | (同 API) | ⏳ 待甲方确认 |
| Upload Service URL | (同 API) | ⏳ 待甲方确认 |
| XMPP Domain | `light1.walkinlight.ai` | ⏳ 待甲方确认 |
| XMPP TCP Port | 6222 | ⏳ 待甲方确认 |
| XMPP WSS Port | 6443 | ⏳ 待甲方确认 |
| 自签名证书 | 禁用 (使用正规证书) | ✅ |

**甲方需确认**：
- [ ] 是否使用 `light1.walkinlight.ai` 作为正式域名
- [ ] 或提供甲方自己的域名和端口配置

### 5.2 配置文件位置

| 配置项 | 文件路径 | 说明 |
|--------|----------|------|
| 服务器地址 | `lib/core/config/environment_config.dart` | 多环境切换 |
| 应用信息 | `lib/core/config/app_config.dart` | 品牌信息 |

---

## 六、品牌资源替换

### 6.1 品牌图片资源

| 资源 | 路径 | 状态 | 说明 |
|------|------|------|------|
| 应用 Logo | `assets/images/splash/app_logo.png` | ⏳ 待替换 | 启动页显示 |
| 启动背景 | `assets/images/splash/splash_background.png` | ⏳ 待替换 | 启动页背景 |
| 应用图标(深色) | `assets/images/icons/app_icon_dark.png` | ⏳ 待替换 | 深色主题 |
| 应用图标(浅色) | `assets/images/icons/app_icon_light.png` | ⏳ 待替换 | 浅色主题 |

### 6.2 平台图标

| 平台 | 路径 | 状态 | 说明 |
|------|------|------|------|
| iOS App 图标 | `ios/Runner/Assets.xcassets/AppIcon.appiconset/` | ⏳ 待替换 | 24 个尺寸 |
| iOS 启动图 | `ios/Runner/Assets.xcassets/LaunchImage.imageset/` | ⏳ 待替换 | 3 个尺寸 |
| macOS App 图标 | `macos/Runner/Assets.xcassets/AppIcon.appiconset/` | ⏳ 待替换 | 7 个尺寸 |
| Android 图标 | `android/app/src/main/res/mipmap-*/` | ⏳ 待替换 | 5 个尺寸 |
| Web Favicon | `web/favicon.png` | ⏳ 待替换 | 浏览器图标 |
| Windows 图标 | `windows/runner/resources/app_icon.ico` | ⏳ 待替换 | ICO 格式 |

### 6.3 品牌文本配置

| 配置项 | 当前值 | 位置 | 状态 |
|--------|--------|------|------|
| 应用名称 | Light | `app_config.dart` | ⏳ 待确认 |
| 应用标语 | 教育平台 | `app_config.dart` | ⏳ 待确认 |
| 支持邮箱 | walkinlight.ai@gmail.com | `app_config.dart` | ⏳ 待替换 |
| 官网地址 | null | `app_config.dart` | ⏳ 待配置 |
| 客服电话 | null | `app_config.dart` | ⏳ 待配置 |

### 6.4 平台名称配置

| 平台 | 配置文件 | 状态 |
|------|----------|------|
| iOS | `ios/Runner/Info.plist` (CFBundleDisplayName) | ⏳ 待确认 |
| macOS | `macos/Runner/Info.plist` (CFBundleDisplayName) | ⏳ 待确认 |
| Android | `android/app/src/main/AndroidManifest.xml` (android:label) | ⏳ 待确认 |
| Web | `web/index.html` (title) | ⏳ 待确认 |

> 📄 详细替换清单见: `docs/brand/brand-assets-checklist.md`

---

## 七、应用标识配置

### 7.1 Bundle ID / Package Name

> 📌 **当前值**: `ai.walkinlight.light1`（已统一，待甲方确认是否需要更换）

| 平台 | 当前值 | 说明 |
|------|--------|------|
| iOS | `ai.walkinlight.light1` | ⏳ 待甲方确认 |
| Android | `ai.walkinlight.light1` | ⏳ 待甲方确认 |
| macOS | `ai.walkinlight.light1` | ⏳ 待甲方确认 |
| macOS Entitlements | `ai.walkinlight.light1` | 需与 Bundle ID 一致 |
| patrol.yaml | `ai.walkinlight.light1` | 需与 Bundle ID 一致 |

**甲方需确认**：
- [ ] 是否使用 `ai.walkinlight.light1` 作为正式 Bundle ID
- [ ] 或提供甲方自己的域名反写格式（如 `com.company.appname`）

> ⚠️ **注意**: Bundle ID 一旦上架 App Store 后无法更改！

### 7.2 应用名称

> 📌 **当前值**: Light（已统一，待甲方确认是否需要更换）

| 位置 | 当前值 | 说明 |
|------|--------|------|
| `app_config.dart` | Light | ⏳ 待甲方确认 |
| iOS `Info.plist` | Light | ⏳ 待甲方确认 |
| Android `AndroidManifest.xml` | Light | ⏳ 待甲方确认 |
| `web/index.html` | Light | ⏳ 待甲方确认 |
| `web/manifest.json` | Light | ⏳ 待甲方确认 |
| `pubspec.yaml` | arise_edx | 内部包名，无需更改 |

**甲方需确认**：
- [ ] 应用名称是否使用 "Light"
- [ ] 或提供甲方自己的应用名称

### 7.3 应用描述

> 📌 **当前值**: "Light - 集教学、管理、互动于一体的闭环式教学平台"

| 位置 | 说明 |
|------|------|
| `pubspec.yaml` | ⏳ 待甲方确认 |
| `web/index.html` | ⏳ 待甲方确认 |
| `web/manifest.json` | ⏳ 待甲方确认 |

**甲方需确认**：
- [ ] 应用描述文案是否满足需求
- [ ] 或提供甲方自己的描述文案

---

## 八、应用商店配置

### 8.1 Apple 开发者账号

| 任务 | 负责方 | 状态 | 说明 |
|------|--------|------|------|
| Apple Developer 账号 | 甲方 | ⏳ 待确认 | 年费 $99 |
| App ID 注册 | 甲方/运维 | ⏳ 待配置 | Bundle ID 注册 |
| iOS 发布证书 | 甲方/运维 | ⏳ 待配置 | Distribution Certificate |
| iOS Provisioning Profile | 甲方/运维 | ⏳ 待配置 | App Store Profile |
| App Store Connect 创建应用 | 甲方/运营 | ⏳ 待创建 | 应用信息填写 |
| TestFlight 配置 | 甲方/运营 | ⏳ 待配置 | 内测分发 |

### 8.2 Google Play 开发者账号

| 任务 | 负责方 | 状态 | 说明 |
|------|--------|------|------|
| Google Play Console 账号 | 甲方 | ⏳ 待确认 | 一次性 $25 |
| Android Keystore 创建 | 移动端 | ⏳ 待创建 | 签名密钥 |
| Keystore 密码管理 | 甲方 | ⏳ 待确认 | 安全保存 |
| Google Play 创建应用 | 甲方/运营 | ⏳ 待创建 | 应用信息填写 |
| 内部测试轨道 | 甲方/运营 | ⏳ 待配置 | 内测分发 |

### 8.3 应用商店素材

| 素材 | 规格 | 负责方 | 状态 |
|------|------|--------|------|
| App 截图 (iPhone) | 6.7" / 6.5" / 5.5" | 甲方/运营 | ⏳ |
| App 截图 (iPad) | 12.9" / 11" | 甲方/运营 | ⏳ |
| App 预览视频 | 可选 | 甲方/运营 | ⏳ |
| 应用简介 | 4000 字符内 | 甲方/运营 | ⏳ |
| 关键词 | 100 字符内 | 甲方/运营 | ⏳ |
| 技术支持 URL | 必填 | 甲方 | ⏳ |
| 隐私政策 URL | 必填 | 甲方 | ⏳ |
| 营销 URL | 可选 | 甲方 | ⏳ |

---

## 九、优先级排序

### P0 - 上架必须

| 任务 | 负责方 | 预计工时 |
|------|--------|----------|
| ~~首次启动协议弹窗~~ | 移动端 | ✅ 已完成 |
| 用户协议正式内容 | 甲方提供 + 服务端 | 2h |
| 隐私政策正式内容 | 甲方提供 + 服务端 | 2h |
| `POST /agreement/consent` API | 服务端 | 4h |
| 正式 HTTPS 证书 | 运维 | 2h |
| 正式服务器地址确认 | 甲方确认 + 移动端 | 1h |
| 品牌图片资源替换 | 甲方提供 + 移动端 | 2h |
| 品牌文本配置 | 甲方确认 + 移动端 | 1h |
| Bundle ID 确认 | 甲方确认 + 移动端 | 1h |
| 应用名称确认 | 甲方确认 + 移动端 | 1h |
| **Apple Developer 账号** | 甲方 | - |
| **iOS 证书配置** | 甲方/运维 | 2h |
| **Android Keystore** | 移动端 | 1h |
| App Privacy 问卷 | 运营 | 1h |
| 应用商店素材 | 甲方/运营 | - |

### P1 - 上架后迭代

| 任务 | 负责方 | 预计工时 |
|------|--------|----------|
| `GET /agreement/status` API | 服务端 | 2h |
| 协议版本管理后台 | 服务端 | 4h |
| App 版本检测 API | 服务端 | 2h |
| 版本更新弹窗 | 移动端 | 4h |

### P2 - 后续优化

| 任务 | 负责方 | 预计工时 |
|------|--------|----------|
| 同意历史查询 API | 服务端 | 2h |
| 版本管理后台 | 服务端 | 4h |

---

## 十、文档索引

| 文档 | 路径 | 说明 |
|------|------|------|
| 协议同意 API | `docs/api/agreement-consent-api.md` | 接口规范 |
| 品牌资源清单 | `docs/brand/brand-assets-checklist.md` | 替换清单 |

---

## 十一、联系方式

| 角色 | 负责人 | 联系方式 |
|------|--------|----------|
| 移动端开发 | - | - |
| 服务端开发 | - | - |
| 运维 | - | - |
| 运营 | - | - |

---

**备注**：
- ✅ 已完成
- ⏳ 待开发/待完成
- ❌ 已取消/不需要
