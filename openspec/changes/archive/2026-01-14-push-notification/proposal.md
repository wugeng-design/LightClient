# Change: 推送系统

> 范围: 纯前端
> 优先级: P0
> 更新: 2026-01-14
> 状态: ✅ 已完成

## Why

支持 iOS/Android 推送消息处理，包括上下线通知触发推送。

## What Changes (前端)

### 功能组成
```
├─ iOS/macOS APNs (原生实现，不依赖 Firebase)
├─ Android Pushy (MQTT 协议，国内外均可用)
├─ Token 注册与重试机制
└─ 通知权限引导
```

### 已完成任务

**推送 SDK 集成** ✅
- iOS/macOS APNs 原生实现 (MethodChannel)
- Android Pushy SDK 集成 (替代 FCM/JPush)
- Token 上报到服务端
- Token 变化自动更新
- 注册失败自动重试 (指数退避)

**推送消息处理** ✅
- 前台推送接收
- 后台推送接收
- 应用杀死状态推送
- 推送消息解析

**推送交互** ✅
- 通知点击跳转
- 跳转目标路由解析
- 深度链接处理
- 系统通知弹窗显示
- 通知已读状态标记

**用户体验** ✅
- 通知权限引导弹窗
- 静默权限请求
- iOS 冷启动闪退修复

**Android 原生配置** ✅
- AndroidManifest.xml Pushy 组件配置
- ProGuard 混淆规则
- 电池优化权限

## 技术实现

### 推送通道策略
| 平台 | 推送通道 | 说明 |
|------|----------|------|
| iOS | APNs | Apple Push Notification service |
| macOS | APNs | 与 iOS 共用 |
| Android | Pushy | MQTT 协议，国内外均可用 |

### 为什么选择 Pushy？

| 特性 | Pushy | FCM | JPush |
|------|-------|-----|-------|
| 依赖 Google 服务 | ❌ 不依赖 | ✅ 依赖 | ❌ 不依赖 |
| 国内可用性 | ✅ 可用 | ❌ 不可用 | ✅ 可用 |
| 海外可用性 | ✅ 可用 | ✅ 可用 | ⚠️ 不稳定 |
| 统一方案 | ✅ 一套代码 | ❌ 需要区分地区 | ❌ 需要区分地区 |

### 关键文件
- `lib/features/im_v2/data/services/push/` - 推送服务实现
- `lib/features/im_v2/presentation/services/push_initializer.dart` - 初始化器
- `ios/Runner/AppDelegate.swift` - iOS 原生代码
- `android/app/src/main/AndroidManifest.xml` - Android Pushy 配置
- `android/app/proguard-rules.pro` - ProGuard 规则

### 技术文档
- `docs/knowledge/modules/push/push_system.md` - 完整技术文档

## Dependencies (后端/其他端)

- [x] Pushy 账号配置 (App ID: 69671a85e5ab0cc758910959)
- [x] APNs Auth Key 配置
- [x] 推送服务后端 API

## Owner

- **负责人**: Daniel (前端)
