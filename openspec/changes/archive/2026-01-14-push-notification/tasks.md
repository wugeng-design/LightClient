# 推送系统 - 前端任务

> 更新: 2026-01-14
> 范围: 纯前端
> 状态: ✅ 已完成

---

## Phase 1: 推送 SDK 集成 (P0) ✅

### iOS/macOS (APNs)
- [x] 原生 APNs 注册 (`AppDelegate.swift`)
- [x] Device Token 获取和回调
- [x] MethodChannel 通信 (`com.light.app/apns`)
- [x] Token 刷新监听
- [x] 前台/后台消息处理

### Android (Pushy)
- [x] Pushy SDK 集成 (替代 FCM/JPush)
- [x] Token 获取和回调
- [x] AndroidManifest.xml 配置
- [x] ProGuard 规则配置
- [x] 后台通知处理器

### Token 管理
- [x] Token 上报到服务端 (`/api/v2/notification-devices`)
- [x] Token 变化自动更新
- [x] 上报间隔控制 (24小时内不重复)
- [x] 注册失败自动重试 (指数退避: 2s → 4s → 8s)
- [x] deviceId 使用 SharedPreferences 缓存（卸载重装会生成新 ID）

## Phase 2: 推送消息处理 (P0) ✅
- [x] 前台推送接收
- [x] 后台推送接收
- [x] 应用杀死状态推送
- [x] 推送消息解析 (`PushMessage`)

## Phase 3: 推送交互 (P0) ✅
- [x] 通知点击跳转 (`PushNavigationHandler`)
- [x] 跳转目标路由解析
- [x] 深度链接处理
- [x] 系统通知弹窗显示
- [x] 通知已读状态标记 API

## Phase 4: 用户体验优化 (P1) ✅
- [x] 通知权限引导弹窗（**用户登录时**请求，非首次安装时）
- [x] 静默权限请求（无 context 时）
- [x] 权限状态检查
- [x] iOS 冷启动闪退修复（移除 Keychain 依赖）

## Phase 5: Android 原生配置 (P0) ✅
- [x] AndroidManifest.xml Pushy 组件配置
- [x] ProGuard 混淆规则
- [x] 电池优化权限 (`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`)
- [x] 精确闹钟权限 (`SCHEDULE_EXACT_ALARM`)

## Phase 6: 测试验证 ✅
- [x] 推送送达测试（前台/后台）
- [x] 点击跳转测试
- [x] iOS/Android 编译测试
- [x] 冷启动稳定性测试

---

## 实现架构

```
lib/features/im_v2/
├── data/
│   ├── datasources/
│   │   ├── notification_device_api.dart    # 设备注册 API
│   │   └── notification_api.dart           # 通知已读 API
│   ├── models/
│   │   └── notification_device_model.dart  # 请求/响应模型
│   └── services/push/
│       ├── push.dart                       # 导出文件
│       ├── push_channel.dart               # 推送通道枚举
│       ├── push_message.dart               # 消息模型
│       ├── push_notification_service.dart  # 服务抽象接口
│       ├── push_service_factory.dart       # 服务工厂
│       ├── apns_push_service.dart          # iOS/macOS APNs 实现
│       ├── pushy_push_service.dart         # Android Pushy 实现
│       └── notification_permission_service.dart  # 权限服务
└── presentation/
    ├── providers/
    │   └── push_providers.dart             # Riverpod Providers
    └── services/
        ├── push_initializer.dart           # 初始化器
        └── push_navigation_handler.dart    # 导航处理
```

---

## 关键配置

### iOS/macOS
- APNs Auth Key: 已配置
- Capabilities: Push Notifications ✅
- MethodChannel: `com.light.app/apns`

### Android (Pushy)
- Pushy App ID: `69671a85e5ab0cc758910959`
- AndroidManifest.xml: Pushy 组件已配置
- ProGuard: 混淆规则已配置

### Android 推送注意事项

**省电模式影响**：
- Android 系统为了延长电池续航，会限制后台应用
- Pushy 依赖 MQTT 长连接，省电模式可能中断连接
- 已添加 `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` 权限

**用户端设置指引**（按厂商）：
| 厂商 | 设置路径 |
|------|----------|
| 小米 | 设置 → 应用设置 → 应用管理 → Light → 省电策略 → 无限制 |
| 华为 | 设置 → 应用 → 应用启动管理 → Light → 手动管理 |
| OPPO | 设置 → 电池 → 耗电保护 → Light → 允许后台运行 |
| vivo | 设置 → 电池 → 后台高耗电 → Light → 允许 |
| 三星 | 设置 → 应用 → Light → 电池 → 不受限制 |

---

## Dependencies (非我方任务)

| 依赖项 | 负责方 | 状态 |
|--------|--------|------|
| Pushy 账号配置 | 运维 | ✅ 已完成 |
| APNs Auth Key | 运维 | ✅ 已完成 |
| 推送服务后端 | 后端 | ✅ 已完成 |

---

## 已修复问题

### iOS 冷启动闪退 (2026-01-08)
- **问题**: 杀死 App 后再次启动闪退
- **原因**: `FlutterSecureStorage` 使用 Keychain，冷启动时可能不可访问
- **修复**: 移除 Keychain 依赖，deviceId 仅用 SharedPreferences 缓存

### Android 推送收不到 (2026-01-13)
- **问题**: 服务端发送推送，客户端收不到
- **原因**: AndroidManifest.xml 缺少 Pushy SDK 组件配置
- **修复**: 按 Pushy 官方示例配置 Receiver 和 Service 组件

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

### 为什么用 Pushy 替代 FCM/JPush？
- **统一方案**: 一套代码，国内外均可用
- **不依赖 Google**: 无需 Google Play Services
- **稳定性**: MQTT 协议，连接更可靠

---

## 技术文档

- `docs/knowledge/modules/push/push_system.md` - 完整技术文档
- `docs/knowledge/modules/push/PUSH_SYSTEM_COMPLETENESS_REPORT.md` - iOS/macOS 完整性报告
- `docs/knowledge/modules/push/NOTIFICATION_READ_STATUS_FEATURE.md` - 通知已读功能
