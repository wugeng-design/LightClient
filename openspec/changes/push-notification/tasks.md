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
- [x] deviceId 使用 SharedPreferences 缓存（卸载重装会生成新 ID）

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
- [x] 通知权限引导弹窗（**用户登录时**请求，非首次安装时）
- [x] 静默权限请求（无 context 时）
- [x] 权限状态检查
- [x] iOS 冷启动闪退修复（移除 Keychain 依赖）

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

### Android
- 极光 AppKey: `c1b5a8ca873592d19dded846`
- FCM: `google-services.json` 已配置
- compileSdk: 36

### Android 推送注意事项

**国产定制系统限制**：
- MIUI、Flyme、EMUI 等定制系统可能限制后台推送
- 用户需在系统设置中：
  - 将 App 加入"自启动"白名单
  - 关闭"省电模式"对 App 的限制
  - 在"后台管理"中允许 App 后台运行

**通知渠道 (Android 8.0+)**：
- Android 8.0 及以上需要设置通知渠道才能显示通知
- 极光 SDK 会自动创建默认渠道
- 如需自定义渠道，参考极光文档配置

**通知权限**：
- 用户可能手动禁用了推送通知权限
- App 中可引导用户到系统设置开启权限
- 使用 `NotificationPermissionService.requestPermissionWithGuide()` 显示引导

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
- **原因**: `FlutterSecureStorage` 使用 Keychain，冷启动时可能不可访问
- **修复**: 移除 Keychain 依赖，deviceId 仅用 SharedPreferences 缓存

---

## 设计说明

### 通知权限请求时机
- **时机**: 用户登录成功后（`onUserLogin`）
- **原因**:
  - 登录后才需要推送功能
  - 在用户明确需要时请求，转化率更高
  - 符合 Apple 最佳实践（不在启动时立即请求）

### deviceId 策略
- **存储**: 仅 SharedPreferences（不用 Keychain/Keystore）
- **生命周期**:
  - 退登再登录 → 同一 deviceId
  - 卸载重装 → 新 deviceId
- **原因**: 符合用户隐私预期，卸载=数据清除
- **生成保证**: deviceId 必定非空（接口必填字段）
  ```
  获取优先级：
  1. SharedPreferences 缓存 → 有值直接返回
  2. 系统设备 ID:
     - iOS: identifierForVendor（极少为空）
     - Android: androidId（某些 ROM 可能为空）
  3. UUID 回退（保底方案，永不为空）
  ```

| 平台 | 系统 ID | 可能为空？ | 回退方案 |
|------|---------|-----------|---------|
| iOS | `identifierForVendor` | 极少 | UUID ✅ |
| Android | `androidId` | 可能 | UUID ✅ |

---

## 归档前检查

在执行 `openspec archive push-notification` 前，必须：
- [x] ✅ Phase 1-4 功能任务已完成
- [ ] ⏳ Phase 5 测试任务已完成
- [ ] ⏳ CI 测试通过
- [ ] ⏳ 真机测试通过 (iOS + Android)
