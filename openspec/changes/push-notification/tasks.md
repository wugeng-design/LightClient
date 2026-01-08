# 推送系统 - 前端任务

> 更新: 2026-01-08
> 范围: 纯前端
> 状态: 基础功能已完成，待集成测试

---

## Phase 1: 推送 SDK 集成 (P0) ✅

### iOS (APNs)
- [x] 原生 APNs 注册 (`AppDelegate.swift`)
- [x] Device Token 获取和回调
- [x] MethodChannel 通信 (`com.light.app/apns`)
- [x] Token 刷新监听
- [x] 前台/后台消息处理

### Android (极光 + FCM)
- [x] 极光 SDK 集成 (国内用户)
- [x] FCM 集成 (海外用户)
- [x] 地区自动检测 (`RegionDetector`)
- [x] Token 获取和回调
- [x] Topic 订阅持久化 (FCM)

### Token 管理
- [x] Token 上报到服务端 (`/api/v2/notification-devices`)
- [x] Token 变化自动更新
- [x] 上报间隔控制 (24小时内不重复)
- [x] 注册失败自动重试 (指数退避: 2s → 4s → 8s)
- [x] deviceId 持久化 (Keychain/Keystore + SharedPreferences 双重备份)

## Phase 2: 推送消息处理 (P0) ✅
- [x] 前台推送接收
- [x] 后台推送接收
- [x] 应用杀死状态推送 (iOS 原生处理)
- [x] 推送消息解析 (`PushMessage`)

## Phase 3: 推送交互 (P0) ✅
- [x] 通知点击跳转 (`PushNavigationHandler`)
- [x] 跳转目标路由解析
- [x] 深度链接处理

## Phase 4: 用户体验优化 (P1) ✅
- [x] 通知权限引导弹窗 (首次登录时)
- [x] 静默权限请求
- [x] 权限状态检查
- [x] iOS 冷启动闪退修复 (Keychain 访问级别优化)

## Phase 5: 测试 (进行中)
- [ ] 推送送达测试（前台/后台/杀死）
- [ ] 点击跳转测试
- [ ] 多设备测试
- [ ] iOS/Android 兼容测试
- [ ] 冷启动稳定性测试

---

## 实现架构

```
lib/features/im_v2/
├── data/
│   ├── datasources/
│   │   └── notification_device_api.dart    # API 调用
│   ├── models/
│   │   └── notification_device_model.dart  # 请求/响应模型
│   └── services/push/
│       ├── push.dart                       # 导出文件
│       ├── push_channel.dart               # 推送通道枚举
│       ├── push_message.dart               # 消息模型
│       ├── push_notification_service.dart  # 服务抽象接口
│       ├── push_service_factory.dart       # 服务工厂
│       ├── apns_push_service.dart          # iOS APNs 实现
│       ├── fcm_push_service.dart           # Android FCM 实现
│       ├── jpush_service.dart              # Android 极光实现
│       ├── region_detector.dart            # 地区检测
│       ├── local_notification_service_impl.dart  # 本地通知
│       └── notification_permission_service.dart  # 权限服务
└── presentation/
    ├── providers/
    │   └── push_providers.dart             # Riverpod Providers
    └── services/
        ├── push_initializer.dart           # 初始化器
        ├── push_navigation_handler.dart    # 导航处理
        └── push_usage_example.dart         # 使用示例
```

---

## 关键配置

### iOS
- APNs Auth Key: 已配置
- Capabilities: Push Notifications ✅
- Keychain Accessibility: `first_unlock_this_device`

### Android
- 极光 AppKey: `c1b5a8ca873592d19dded846`
- FCM: `google-services.json` 已配置
- compileSdk: 36

---

## Dependencies (非我方任务)

| 依赖项 | 负责方 | 状态 |
|--------|--------|------|
| 极光账号配置 | 运维 | ✅ 已完成 |
| APNs Auth Key | 运维 | ✅ 已完成 |
| FCM 配置 | 运维 | ✅ 已完成 |
| 推送服务后端 | 后端 | ✅ 已完成 |

---

## 已修复问题

### iOS 冷启动闪退 (2026-01-08)
- **问题**: 杀死 App 后再次启动闪退
- **原因**: `FlutterSecureStorage` 使用 `first_unlock` 访问级别，设备锁定时 Keychain 不可访问
- **修复**: 改为 `first_unlock_this_device`，设备首次解锁后即可访问

---

## 归档前检查

在执行 `openspec archive push-notification` 前，必须：
- [x] ✅ Phase 1-4 功能任务已完成
- [ ] ⏳ Phase 5 测试任务已完成
- [ ] ⏳ CI 测试通过
- [ ] ⏳ 真机测试通过 (iOS + Android)
