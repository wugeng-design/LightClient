# im-notification 规格

> 版本: 1.0
> 更新: 2025-12-23
> 状态: Draft (部分实现)

消息通知系统规格，包括本地通知和远程推送。

---

## 1. 通知触发

### Requirement: 消息通知触发

系统 SHALL 在收到新消息时触发通知。

#### Scenario: 触发条件
- **GIVEN** 收到新消息
- **WHEN** 满足以下全部条件
  - 不是自己发送的消息
  - 不在当前聊天页面
  - 全局通知开关已开启
- **THEN** 触发消息通知

#### Scenario: 跳过条件
- **GIVEN** 收到新消息
- **WHEN** 是自己发送的消息
- **THEN** 不触发通知

#### Scenario: 当前会话跳过
- **GIVEN** 用户在某会话聊天页
- **WHEN** 收到该会话的新消息
- **THEN** 不触发通知（消息已可见）

---

## 2. 本地通知

### Requirement: 前台本地通知

系统 SHALL 在前台显示本地通知横幅。

#### Scenario: 单聊通知
- **GIVEN** 收到单聊消息
- **WHEN** 显示通知
- **THEN** 标题为发送者昵称
- **AND** 内容为消息文本（或"你收到一条新消息"）

#### Scenario: 群聊通知
- **GIVEN** 收到群聊消息
- **WHEN** 显示通知
- **THEN** 标题格式为 "发送者 @ 群名称"
- **AND** 内容为消息文本

#### Scenario: 通知点击
- **GIVEN** 用户点击通知
- **WHEN** 处理点击事件
- **THEN** 跳转到对应聊天页面
- **AND** 清除该会话的通知

---

### Requirement: 通知内容

系统 SHALL 支持通知内容预览控制。

#### Scenario: 预览开启
- **GIVEN** 消息预览设置为开启
- **WHEN** 显示通知
- **THEN** 显示消息实际内容

#### Scenario: 预览关闭
- **GIVEN** 消息预览设置为关闭
- **WHEN** 显示通知
- **THEN** 显示"你收到一条新消息"

---

## 3. 免打扰

### Requirement: 会话免打扰

系统 SHALL 支持会话级别的免打扰设置。

#### Scenario: 免打扰行为
- **GIVEN** 会话设置为免打扰
- **WHEN** 收到该会话消息
- **THEN** 不显示通知横幅
- **AND** 不播放声音
- **AND** 不触发震动
- **AND** 仍更新未读角标

#### Scenario: 正常模式行为
- **GIVEN** 会话未设置免打扰
- **WHEN** 收到该会话消息
- **THEN** 显示通知横幅
- **AND** 播放提示音（如已开启）
- **AND** 触发震动（如已开启）

---

## 4. 通知设置

### Requirement: 全局通知设置

系统 SHALL 提供全局通知设置。

#### Scenario: 设置项
- `enabled`: 通知总开关
- `soundEnabled`: 声音开关
- `vibrationEnabled`: 震动开关
- `previewEnabled`: 消息预览开关

#### Scenario: 设置存储
- **GIVEN** 用户修改设置
- **WHEN** 保存设置
- **THEN** 持久化到 SharedPreferences
- **AND** 立即生效

---

### Requirement: 会话通知设置

系统 SHALL 支持会话级别通知设置。

#### Scenario: 设置项
- `isMuted`: 免打扰开关
- `showPreview`: 消息预览（可选，覆盖全局）
- `customRingtone`: 自定义铃声（可选）

---

## 5. 通知管理

### Requirement: 通知清理

系统 SHALL 在适当时机清理通知。

#### Scenario: 进入会话清理
- **GIVEN** 用户进入某会话聊天页
- **WHEN** 页面打开
- **THEN** 清除该会话的所有通知

#### Scenario: 全部已读清理
- **GIVEN** 用户标记全部已读
- **WHEN** 执行标记
- **THEN** 清除所有消息通知

---

### Requirement: 应用角标

系统 SHALL 维护应用角标显示未读数。

#### Scenario: 角标更新
- **GIVEN** 未读消息数变化
- **WHEN** 消息到达或标记已读
- **THEN** 更新应用角标数字

---

## 6. 远程推送（Phase 2）

### Requirement: 后台推送

系统 SHALL 支持后台状态下的远程推送。

#### Scenario: 后台通知
- **GIVEN** 应用在后台
- **WHEN** 服务端发送推送
- **THEN** 系统显示推送通知
- **AND** 点击可唤起应用

#### Scenario: 杀死状态通知
- **GIVEN** 应用已杀死
- **WHEN** 服务端发送推送
- **THEN** 系统显示推送通知
- **AND** 点击可启动应用并跳转

---

### Requirement: 推送架构

系统 SHALL 使用以下推送架构：

#### Scenario: 推送链路
```
ejabberd (mod_push/XEP-0357)
    ↓
Push Server (可选中转)
    ↓
FCM (Android) / APNs (iOS)
    ↓
客户端系统通知
```

#### Scenario: Token 管理
- **GIVEN** 应用启动
- **WHEN** 获取推送 Token
- **THEN** 上传 Token 到服务端
- **AND** Token 变化时自动更新

---

## 7. 平台适配

### Requirement: Android 适配

系统 SHALL 正确适配 Android 通知。

#### Scenario: 通知渠道
- 创建 "IM 消息" 通知渠道
- 设置重要性为 HIGH
- 支持通知分组（groupKey）

---

### Requirement: iOS 适配

系统 SHALL 正确适配 iOS 通知。

#### Scenario: 权限请求
- 请求 Alert、Badge、Sound 权限
- 使用 threadIdentifier 分组会话通知

---

## 当前实现状态

| 功能 | 状态 | 说明 |
|------|------|------|
| isMuted 字段 | ✅ 存在 | 未使用 |
| 本地通知依赖 | ✅ 存在 | 未集成 |
| 通知触发逻辑 | ❌ 无 | 待实现 |
| 远程推送 | ❌ 无 | Phase 2 |
