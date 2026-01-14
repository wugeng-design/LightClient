# 推送通知调试指南

## 🔍 调试步骤

### 1. 安装新版本 APK
```bash
flutter build apk --debug
flutter install
```

### 2. 打开应用并触发推送

发送测试推送（服务端）：
```json
{
  "title": "系统维护通知",
  "alert": "系统将于今晚维护",
  "extras": {
    "type": "system_notification",
    "notificationId": "39",
    "category": "announcement",
    "priority": 2
  }
}
```

### 3. 在 Talker 日志中查看输出

点击推送通知后，在应用内查看 Talker 日志（通常在设置或调试页面），查找以下关键日志：

#### ✅ 期望看到的日志流程：

```
1. 📬 极光通知点击: {...}
   → 确认极光收到了点击事件

2. 📬 解析后的消息: title=系统维护通知, data={type: system_notification, ...}
   → 确认消息被正确解析，包含 type 字段

3. ═════════════════════════════════════════════════════════════
   📬 收到推送通知
   ───────────────────────────────────────────────────────────
   标题: 系统维护通知
   内容: 系统将于今晚维护
   ───────────────────────────────────────────────────────────
   📦 extras 数据:
     type: system_notification
     notificationId: 39
     category: announcement
     priority: 2
   ───────────────────────────────────────────────────────────
   通知类型: system_notification
   ═══════════════════════════════════════════════════════════
   → 确认推送导航处理器收到了详细信息

4. 处理系统通知: 39 (分类: announcement)
   → 确认进入系统通知处理逻辑

5. 🔍 准备显示系统通知弹窗
   → 确认开始显示弹窗流程

6. 🔍 _navigatorKey: GlobalObjectKey<NavigatorState>#xxxxx
   → 确认 navigatorKey 不为 null

7. 🔍 _navigatorKey?.currentContext: MaterialApp
   → 确认 context 可用

8. ✅ Context 已获取，准备显示弹窗
   → 确认即将显示弹窗

9. 弹窗标题: 系统维护通知
   弹窗内容: 系统将于今晚维护
   优先级原始值: 2 (类型: int)
   优先级字符串: 2
   → 确认弹窗数据准备完成
```

### 4. 问题排查

#### ❌ 如果在步骤 1 就失败了：
**问题**: 极光没有收到点击事件
**检查**:
- 确认极光推送服务已正确初始化
- 查看极光连接状态日志

#### ❌ 如果步骤 2 的 data 为空：
**问题**: 消息解析失败
**原因**: extras 数据不在 `cn.jpush.android.EXTRA` 或 `extras` 字段中
**解决**: 检查服务端发送的原始消息格式

#### ❌ 如果步骤 3 的 type 为 unknown：
**问题**: extras 中没有 type 字段
**解决**: 确认服务端正确设置了 type 字段

#### ❌ 如果步骤 7 显示 context 为 null：
**问题**: navigatorKey 没有关联到 MaterialApp
**检查**:
- 确认 app.dart 中 MaterialApp 使用了正确的 navigatorKey
- 确认推送初始化时传入了正确的 navigatorKey

#### ❌ 如果到步骤 9 还是没弹窗：
**问题**: showDialog 调用失败
**检查**:
- 查看是否有异常日志
- 确认当前页面允许显示弹窗

## 🐛 常见问题

### 问题 1: navigatorKey?.currentContext 为 null
**可能原因**:
1. MaterialApp 还未构建完成
2. navigatorKey 没有正确传递给 GoRouter
3. 延迟时间不够（当前是 300ms）

**解决方案**:
增加延迟时间或等待 MaterialApp 构建完成：
```dart
Future.delayed(const Duration(milliseconds: 500), () {
  _showSystemNotificationDialog(message);
});
```

### 问题 2: 弹窗闪现即消失
**可能原因**: 路由跳转与弹窗显示冲突

**解决方案**: 调整跳转和弹窗的时序

### 问题 3: priority 类型不匹配
**已修复**: 现在会自动将 int 转为 String

## 📱 测试建议

1. **先测试聊天消息通知**（更简单，不涉及弹窗）：
   ```json
   {
     "type": "chat_message",
     "conversationId": "123",
     "senderName": "测试"
   }
   ```
   期望行为: 切换到消息 Tab

2. **再测试系统通知**：
   确认聊天消息通知能正常工作后，再测试系统通知弹窗

3. **检查 Talker 日志**：
   在应用内找到 Talker 日志查看器，过滤 `📬` emoji 可以快速定位推送相关日志
