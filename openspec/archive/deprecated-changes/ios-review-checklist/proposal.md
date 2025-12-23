# iOS App Store 审核自查报告

> 生成时间: 2024-12-22
> 应用名称: Arise Edx
> 版本: 1.0.0

---

## 一、审核风险总览

| 级别 | 数量 | 说明 |
|------|------|------|
| 高风险 | 2 | 必须修复，否则会被拒 |
| 中风险 | 2 | 建议修复，可能影响审核 |
| 低风险 | 0 | 已通过或无需处理 |

---

## 二、高风险项目（必须修复）

### 2.1 账号删除功能缺失

**审核条款**: Guideline 5.1.1 (Data Collection and Storage)

> 自 2022 年 6 月 30 日起，所有支持账号创建的应用必须提供账号删除功能。

**当前状态**:
- `profile_page.dart` 中无账号删除入口
- 无删除账号的 API 调用
- 无删除确认流程

**影响**: 直接拒审

**修复方案**: 见 [3.1 节](#31-实现账号删除功能)

---

### 2.2 隐私政策缺失

**审核条款**: Guideline 5.1.1 (Privacy Policy)

> 所有应用必须在 App 和 App Store Connect 中包含隐私政策链接。

**当前状态**:
- 应用内无隐私政策页面或链接
- `about_page.dart` 无相关入口

**影响**: 直接拒审

**修复方案**: 见 [3.2 节](#32-添加隐私政策)

---

## 三、中风险项目（建议修复）

### 3.1 权限描述未本地化

**审核条款**: Guideline 2.1 (App Completeness)

**当前状态** (`ios/Runner/Info.plist`):
```xml
<key>NSCameraUsageDescription</key>
<string>Camera access is required to take photos and videos</string>
<key>NSMicrophoneUsageDescription</key>
<string>Microphone access is required to record audio for videos</string>
```

**问题**: 权限描述为英文，中国区用户体验差，可能被拒

**修复方案**: 见 [3.3 节](#33-本地化权限描述)

---

### 3.2 关于页面文案不完整

**当前状态** (`about_page.dart:81`):
```dart
child: Text(
  '真实文案待提供', // TODO: 替换为正式文案
```

**问题**: 应用信息不完整，可能被视为未完成

**修复方案**: 替换为正式的应用介绍文案

---

## 四、已通过检查项

| 检查项 | 状态 | 说明 |
|--------|------|------|
| 第三方登录 | ✅ 通过 | 仅邮箱登录，无需 Sign in with Apple |
| 支付功能 | ✅ 通过 | 未发现应用内支付代码 |
| 后台模式 | ✅ 通过 | 未声明特殊后台模式 |
| 广告追踪 (IDFA) | ✅ 通过 | 未使用广告追踪 |
| 加密声明 | ✅ 通过 | `ITSAppUsesNonExemptEncryption: false` |
| 相机权限 | ✅ 通过 | 已声明 `NSCameraUsageDescription` |
| 麦克风权限 | ✅ 通过 | 已声明 `NSMicrophoneUsageDescription` |
| 相册权限 | ✅ 通过 | 已声明 `NSPhotoLibraryUsageDescription` |

---

## 五、UGC 内容合规检查

应用包含 IM 即时通讯功能，用户可发送：
- 文字消息
- 图片
- 视频
- 文件

**Guideline 1.2 (User Generated Content)** 要求:

| 要求 | 当前状态 | 建议 |
|------|----------|------|
| 内容过滤/审核 | 需确认后端 | 确保有敏感词过滤 |
| 举报机制 | 未发现 | 建议添加消息举报功能 |
| 屏蔽用户 | 未发现 | 建议添加屏蔽用户功能 |
| 用户协议 | 未发现 | 需添加用户协议链接 |

---

## 六、未来功能注意事项

### 6.1 如果添加第三方登录

若后续集成微信、Google、Facebook 等第三方登录：

**必须**: 同时实现 Sign in with Apple (Guideline 4.8)

需要:
1. 添加 `sign_in_with_apple` 依赖
2. 配置 iOS entitlements
3. App Store Connect 配置

### 6.2 如果添加付费课程

若后续添加付费内容：

**必须**: 使用 Apple In-App Purchase (Guideline 3.1.1)

不能:
- 使用微信支付/支付宝直接购买数字内容
- 引导用户到外部网站购买

### 6.3 如果添加推送通知

若后续添加远程推送：

需要:
1. 配置 APNs 证书
2. 添加 `NSUserNotificationUsageDescription`
3. 处理通知权限请求时机

---

## 七、App Store Connect 配置清单

提交审核前需在 App Store Connect 完成：

- [ ] 隐私政策 URL
- [ ] 支持 URL
- [ ] 联系邮箱
- [ ] 年龄分级（建议 4+，无限制内容）
- [ ] App 预览截图（各尺寸）
- [ ] App 描述（中英文）
- [ ] 关键词
- [ ] 版本说明
- [ ] 审核备注（如有测试账号需提供）

---

## 八、测试账号准备

审核时可能需要提供测试账号：

```
类型: 学员账号
邮箱: walk@126.com
密码: 123456
```

> 确保此账号可正常登录并体验主要功能

