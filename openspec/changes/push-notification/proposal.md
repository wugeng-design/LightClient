# Change: 推送系统

> 范围: 纯前端
> 优先级: P0
> 更新: 2026-01-08
> 状态: 基础功能已完成

## Why

支持 iOS/Android 推送消息处理，包括上下线通知触发推送。

## What Changes (前端)

### 功能组成
```
├─ iOS APNs (原生实现，不依赖 Firebase)
├─ Android 极光推送 (国内用户)
├─ Android FCM (海外用户)
├─ 地区自动检测
├─ Token 注册与重试机制
└─ 通知权限引导
```

### 已完成任务

**推送 SDK 集成** ✅
- iOS APNs 原生实现 (MethodChannel)
- Android 极光 SDK 集成
- Android FCM 集成
- 地区自动检测 (国内/海外)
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

**用户体验** ✅
- 通知权限引导弹窗
- 静默权限请求
- iOS 冷启动闪退修复

### 待完成
- 完整的集成测试
- 多设备测试
- 真机验证

## 技术实现

### 推送通道策略
| 平台 | 地区 | 推送通道 |
|------|------|----------|
| iOS | 全球 | APNs |
| Android | 中国大陆 | 极光推送 |
| Android | 海外 | FCM |

### 关键文件
- `lib/features/im_v2/data/services/push/` - 推送服务实现
- `lib/features/im_v2/presentation/services/push_initializer.dart` - 初始化器
- `ios/Runner/AppDelegate.swift` - iOS 原生代码

## Dependencies (后端/其他端)

- [x] 极光推送账号配置
- [x] APNs Auth Key 配置
- [x] FCM 配置
- [x] 推送服务后端 API

## Owner

- **负责人**: Daniel (前端)
