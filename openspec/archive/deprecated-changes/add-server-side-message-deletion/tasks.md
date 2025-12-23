# Tasks: Server-Side Message Deletion

## Phase 1: Investigation

- [ ] 确认 ejabberd 是否支持 XEP-0424 Message Retraction
- [ ] 调研 whixp 对 XEP-0424 的支持情况
- [ ] 与后端团队确认服务器端删除策略（物理删除/软删除）

## Phase 2: Protocol Implementation

- [ ] 如支持 XEP-0424：
  - [ ] 实现 `<apply-to>` + `<retract>` stanza 发送
  - [ ] 处理服务器响应和错误
- [ ] 如不支持 XEP-0424：
  - [ ] 设计自定义 IQ stanza
  - [ ] 与后端协调自定义协议实现

## Phase 3: Client Implementation

- [ ] 修改删除确认对话框，增加删除范围选项
- [ ] `MessageActionsProvider` 增加服务器删除方法
- [ ] 处理网络断开时的重试逻辑（可选加入 PersistenceQueue）

## Phase 4: Testing

- [ ] 单元测试：删除 stanza 构建
- [ ] 集成测试：跨设备删除同步
- [ ] 边界测试：网络断开后重连

## Notes

### 当前本地删除实现（方案A，已完成）
```dart
// messages_dao.dart
Future<void> deleteMessage(String messageId) async {
  await (update(messages)..where((m) => m.id.equals(messageId))).write(
    const MessagesCompanion(
      isDeleted: Value(true),
      body: Value(''),
      fileUrl: Value(null),
      // ... 清空所有内容字段
    ),
  );
}
```

### XEP-0424 示例 Stanza
```xml
<message type='chat' to='contact@example.com'>
  <apply-to xmlns='urn:xmpp:fasten:0' id='message-id-to-retract'>
    <retract xmlns='urn:xmpp:message-retract:0'/>
  </apply-to>
</message>
```
