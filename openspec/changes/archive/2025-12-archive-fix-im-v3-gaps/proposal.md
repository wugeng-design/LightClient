# Change: 修复 IM v3 功能缺口

## Why

IM v3 代码走查发现多处功能缺失或未实现：
1. 连接成功后无数据初始化（Roster/Bookmarks/MAM 同步）
2. 媒体消息发送完全未实现
3. 群聊邀请代码被注释、解散群抛异常

**影响**：
- 重装应用/切换账号后会话列表为空
- 用户无法发送图片
- 创建群聊无法添加初始成员

## What Changes

### Phase 17: 数据初始化 (P0)
- 新增 `DataSyncCoordinator` 协调连接后数据同步
- 新增 `requestRoster()` 拉取联系人
- 新增 `requestBookmarks()` 拉取群聊列表
- 新增 `syncRecentMessages()` 增量/全量 MAM 同步

### Phase 18: 群聊管理修复 (P0)
- 修复 `inviteMembers` 调用（取消注释）
- 实现 `disbandGroup()` 解散群

### Phase 19: 媒体消息 (P1)
- 集成 `image_picker` 选择图片
- 对接 `upload/temp` API 上传图片
- 实现 `ImageMessageSender` 发送图片消息
- 实现 `ImageMessageBubble` 显示图片

## Impact

- **Affected specs**: `specs/im/spec.md`
- **Affected code**:
  - `lib/features/im_v2/data/datasources/xmpp_connection.dart`
  - `lib/features/im_v2/presentation/providers/coordinator_providers.dart`
  - `lib/features/im_v2/data/repositories/group_repository_impl.dart`
  - `lib/features/im_v2/presentation/widgets/attachment_panel.dart`
  - `lib/features/im_v2/domain/usecases/image_message_sender.dart`
- **工作量预估**: 28 小时
- **Breaking changes**: 无
