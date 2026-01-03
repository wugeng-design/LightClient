/// IM数据库表定义
///
/// 使用Drift定义数据库表结构

import 'package:drift/drift.dart';

/// Messages表 - 消息记录
///
/// 索引说明（在 app_database.dart _createIndexes() 中手动创建）：
/// - idx_messages_conversation: 会话内消息查询（分页）
/// - idx_messages_from: 发送者消息查询
/// - idx_messages_timestamp: 时间排序查询
/// - idx_messages_is_read: 未读消息查询
/// - idx_messages_type_timestamp: 按类型和时间查询
class Messages extends Table {
  // 主键：消息ID
  TextColumn get id => text()();

  // 发送者JID
  TextColumn get fromJid => text()();

  // 接收者JID（单聊）或群JID（群聊）
  TextColumn get toJid => text()();

  // 消息内容
  TextColumn get body => text()();

  // 消息类型：'chat', 'groupchat', 'normal'
  TextColumn get type => text().withDefault(const Constant('chat'))();

  // 时间戳（毫秒）
  IntColumn get timestamp => integer()();

  // 是否已读
  BoolColumn get isRead => boolean().withDefault(const Constant(false))();

  // 是否由我发送
  BoolColumn get isSentByMe => boolean().withDefault(const Constant(false))();

  // 消息状态：'sending', 'sent', 'delivered', 'read', 'failed'
  TextColumn get status => text().withDefault(const Constant('sent'))();

  // 错误信息（发送失败时）
  TextColumn get errorMessage => text().nullable()();

  // 发送者昵称（群组消息中使用）
  TextColumn get senderNickname => text().nullable()();

  // 消息内容类型：'text', 'image', 'file', 'audio', 'video'
  TextColumn get contentType => text().withDefault(const Constant('text'))();

  // 文件URL（用于图片、文件、音频、视频消息）
  TextColumn get fileUrl => text().nullable()();

  // 文件名（原始文件名）
  TextColumn get fileName => text().nullable()();

  // 文件大小（字节）
  IntColumn get fileSize => integer().nullable()();

  // MIME类型（如：image/jpeg, application/pdf, audio/mp3）
  TextColumn get mimeType => text().nullable()();

  // 缩略图URL（可选，用于图片/视频预览）
  TextColumn get thumbnailUrl => text().nullable()();

  // 媒体宽度（像素，用于图片/视频）
  IntColumn get mediaWidth => integer().nullable()();

  // 媒体高度（像素，用于图片/视频）
  IntColumn get mediaHeight => integer().nullable()();

  // 媒体时长（毫秒，用于音频/视频）
  IntColumn get mediaDuration => integer().nullable()();

  // 音频波形数据（JSON数组字符串，用于音频可视化）
  TextColumn get audioWaveform => text().nullable()();

  // 是否是编辑后的消息
  BoolColumn get isEdited => boolean().withDefault(const Constant(false))();

  // 原始消息ID（如果是编辑后的消息）
  TextColumn get originalMessageId => text().nullable()();

  // 是否已被撤回
  BoolColumn get isRetracted => boolean().withDefault(const Constant(false))();

  // 最后编辑时间（毫秒时间戳）
  IntColumn get lastEditedAt => integer().nullable()();

  // 回复的消息ID（XEP-0461: Message Replies）
  TextColumn get replyToId => text().nullable()();

  // 回复消息的内容摘要（用于显示）
  TextColumn get replyToBody => text().nullable()();

  // 回复消息的发送者名称（用于显示）
  TextColumn get replyToSenderName => text().nullable()();

  // MAM stanza-id（用于历史消息分页，仅 MAM 返回的消息有此字段）
  // XEP-0359: Unique and Stable Stanza IDs
  TextColumn get stanzaId => text().nullable()();

  // stanza-id 的 'by' 属性（生成 stanza-id 的实体地址）
  // XEP-0359: stanza-id 的唯一性在 (id, by) 元组范围内保证
  // Phase 6 改进: 记录 'by' 属性，支持更严格的去重
  TextColumn get stanzaIdBy => text().nullable()();

  // 创建时间（本地记录时间）
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  // 是否已本地删除（软删除，防止 MAM 重新拉取后再次显示）
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  // 重试次数（用于自动重发失败消息）
  // v2.8: 新增字段，记录消息发送失败后的重试次数
  IntColumn get retryCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// ImUserCache 表 - 用户信息缓存（所有用户共用）
///
/// v7 重构：从 ImUserProfiles 简化而来
/// - 移除 subscription, rosterGroups（这些是关系数据，移到 ImRoster）
/// - 职责：只存储用户详情（昵称、头像、性别）
///
/// 数据来源：
/// - 通讯录 API：同步联系人信息
/// - 班级成员 API：同步群成员信息
///
/// 使用场景：
/// - 消息显示发送者头像和昵称
/// - 联系人列表展示（JOIN ImRoster）
/// - 群成员列表展示（JOIN GroupMembers）
/// - @提及选择
///
/// 索引说明（在 app_database.dart _createIndexes() 中手动创建）：
/// - idx_im_user_cache_uid: 通过 uid 关联业务系统
/// - idx_im_user_cache_updated: 增量同步查询
class ImUserCache extends Table {
  // 主键：用户的 bareJid（格式：{uid}@{domain}）
  TextColumn get bareJid => text()();

  // 业务系统用户 ID
  IntColumn get uid => integer().nullable()();

  // 用户昵称
  TextColumn get nickname => text().nullable()();

  // 头像 URL
  TextColumn get avatar => text().nullable()();

  // 性别：0=未知, 1=男, 2=女
  IntColumn get gender => integer().nullable()();

  // 最后更新时间（用于增量同步）
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bareJid};
}

/// ImRoster 表 - XMPP 好友关系（通讯录）
///
/// v7 重构：从 Contacts 重命名并明确职责
/// - 职责：只存储 XMPP Roster 关系（订阅状态、分组）
/// - 用户详情通过 JOIN ImUserCache 获取
///
/// 数据来源：
/// - XMPP Roster 同步
/// - 通讯录 API 同步
///
/// 使用场景：
/// - 判断是否能看到对方在线状态（subscription）
/// - 通讯录分组显示（rosterGroups）
///
/// 索引说明：
/// - idx_im_roster_uid: 通过 uid 关联
/// - idx_im_roster_subscription: 按订阅状态查询
class ImRoster extends Table {
  // 主键：用户的 bareJid（格式：{uid}@{domain}）
  TextColumn get bareJid => text()();

  // 业务系统用户 ID
  IntColumn get uid => integer().nullable()();

  // XMPP 订阅状态：'both', 'to', 'from', 'none'
  TextColumn get subscription => text().nullable()();

  // XMPP 分组（JSON数组字符串）
  TextColumn get rosterGroups => text().withDefault(const Constant('[]'))();

  // 最后更新时间（用于增量同步）
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bareJid};
}

/// Conversations表 - 会话元数据
class Conversations extends Table {
  // 主键：会话的 bareJid（单聊为对方 userBareJid，群聊为 roomBareJid）
  TextColumn get bareJid => text()();

  // 最后一条消息内容
  TextColumn get lastMessageBody => text().withDefault(const Constant(''))();

  // 最后一条消息时间戳（UI 显示、会话排序用）
  IntColumn get lastMessageTimestamp => integer().withDefault(const Constant(0))();

  // 未读消息数量
  IntColumn get unreadCount => integer().withDefault(const Constant(0))();

  // 是否置顶
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();

  // 是否静音
  BoolColumn get isMuted => boolean().withDefault(const Constant(false))();

  // 草稿消息
  TextColumn get draft => text().withDefault(const Constant(''))();

  // 最后更新时间
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bareJid};
}

/// Groups表 - 群组基本信息
class Groups extends Table {
  // 主键：群组的 roomBareJid（如 room@conference.example.com）
  TextColumn get roomBareJid => text()();

  // XMPP 侧群组名称（来自 Bookmarks、disco#info）
  // v2.7.1: 重命名 name → xmppName，与 businessName 区分
  TextColumn get xmppName => text()();

  // 群组描述
  TextColumn get description => text().nullable()();

  // 群组主题（可动态变更）
  TextColumn get subject => text().nullable()();

  // 我在群组中的昵称
  TextColumn get myNickname => text().nullable()();

  // 我在群组中的角色：'owner', 'admin', 'member', 'visitor'
  TextColumn get myRole => text().nullable()();

  // 是否已加入
  BoolColumn get isJoined => boolean().withDefault(const Constant(false))();

  // 群组创建时间
  DateTimeColumn get createdAt => dateTime().nullable()();

  // 最后活跃时间（最后一条消息）
  DateTimeColumn get lastActiveAt => dateTime().nullable()();

  // 本地同步时间
  DateTimeColumn get syncedAt => dateTime().withDefault(currentDateAndTime)();

  // === v5 新增：业务 API 集成 ===

  // 业务系统班级 ID（用于调用 /api/v1/classes/{classId}/members）
  // 非班级群此字段为 null
  // v11: 改为 IntColumn，与业务系统 int 类型保持一致
  IntColumn get classId => integer().nullable()();

  // 成员列表上次同步时间（Unix 时间戳，秒）
  // 用于判断是否需要刷新成员（默认 0 表示从未同步）
  IntColumn get memberSyncTime => integer().withDefault(const Constant(0))();

  // === v2.7 新增：业务名称分离 ===

  /// 业务侧名称（从 /api/v1/classes 获取）
  ///
  /// 与 name 字段分离，避免 XMPP 数据覆盖业务数据
  /// - 只能由业务 API 写入（/api/v1/classes）
  /// - 优先级高于 name 字段
  /// - 非班级群此字段为 null
  /// - 显示时：businessName ?? name
  TextColumn get businessName => text().nullable()();

  @override
  Set<Column> get primaryKey => {roomBareJid};
}

/// GroupMembers 表 - 群组成员关系
///
/// v7 重构：明确双数据源合并策略
///
/// ## 数据来源（双来源）
///
/// 1. **业务 API** (`/api/v1/classes/{id}/members`)
///    - 返回：uid, nickname, avatar, role
///    - 特点：完整用户信息，包含离线成员
///    - 写入：
///      - ImUserCache: nickname, avatar（用户详情）
///      - GroupMembers: uid, role（成员关系）
///
/// 2. **XMPP MUC Presence**
///    - 返回：occupantJid, nickname, role, affiliation
///    - 特点：实时在线状态，可能无 uid（匿名群）
///    - 写入：
///      - GroupMembers: isOnline, nickname（更新在线状态）
///
/// ## 合并策略
///
/// - 通过 memberJid（bareJid）关联两个来源
/// - 业务 API 提供用户详情 → ImUserCache
/// - XMPP Presence 提供在线状态 → GroupMembers.isOnline
/// - 查询时 LEFT JOIN ImUserCache 获取完整信息
///
/// ## 数据来源判断
///
/// - `uid != null` → 来自业务 API（能关联业务用户）
/// - `uid == null && isAnonymous == true` → 来自 XMPP（匿名群成员）
///
class GroupMembers extends Table {
  // 所属群组的 roomBareJid
  TextColumn get roomBareJid => text()();

  // 成员 JID
  // - 非匿名群：用户的 bareJid（如 123@domain.com）
  // - 匿名群：occupant fullJid（如 room@conference/nickname）
  TextColumn get memberJid => text()();

  // 业务系统用户 ID
  // - 有值：来自业务 API，可关联 ImUserCache 获取详情
  // - null：来自 XMPP（匿名成员）或业务 API 未返回
  IntColumn get uid => integer().nullable()();

  // v2.7.1: 删除 nickname 字段
  // - 原因：防止暴露技术 ID（如 bareJid localpart）
  // - 替代：使用 ImUserCache.nickname（业务 API 数据）
  // - 显示：nickname 不存在时 UI 留空，不 fallback 到 JID

  // IM 群角色（XMPP affiliation）：'owner', 'admin', 'member', 'visitor'
  // - 来源：XMPP MUC
  // - 用途：判断群内权限（踢人、禁言等）
  TextColumn get role => text()();

  // v2.7.1: 业务角色（业务系统定义）
  // - 来源：业务 API (/api/v1/classes/{id}/members)
  // - 值域：student, teacher, seniorTeacher, classMonitor
  // - 用途：显示成员身份标签（如"班主任"、"班长"）
  TextColumn get businessRole => text().nullable()();

  // 是否在线（由 XMPP presence 更新）
  BoolColumn get isOnline => boolean().withDefault(const Constant(false))();

  // 是否为匿名成员
  // - true：半匿名群中无法获取真实 JID 的成员
  // - false：非匿名群成员或已通过业务 API 关联
  BoolColumn get isAnonymous => boolean().withDefault(const Constant(false))();

  // 加入时间
  DateTimeColumn get joinedAt => dateTime().nullable()();

  // v9 新增：退群时间（软删除标记）
  // - null：仍在群中
  // - 有值：已退群，保留历史消息显示用
  // 注意：退群成员不会从表中删除，便于历史消息昵称解析
  DateTimeColumn get leftAt => dateTime().nullable()();

  // v7 重要说明：
  // - 用户详情（nickname, avatar, gender）通过 memberJid JOIN ImUserCache 获取
  // - 显示优先级：ImUserCache.nickname > batch-jid API > 本表 nickname（已废弃）
  // - ⚠️ 禁止 XMPP 数据写入 nickname（防止 ID 透出，如 "user123"）
  //
  // v2.7.1 角色说明：
  // - businessRole：业务身份（student/teacher），用于显示标签
  // - role：IM 群权限（owner/admin/member），用于权限判断

  @override
  Set<Column> get primaryKey => {roomBareJid, memberJid};
}

/// UploadTasks表 - 媒体上传任务
///
/// 用于实现媒体消息的乐观更新：
/// 1. 用户选择文件后立即创建消息和上传任务
/// 2. 消息气泡立即显示（用 localFilePath 显示本地预览）
/// 3. 后台处理压缩和上传
/// 4. 上传成功后删除任务，失败后保留供重试
///
/// 生命周期：用户选择文件 → 上传完成（删除）/ 失败（保留）
///
/// 索引说明（在 app_database.dart _createIndexes() 中手动创建）：
/// - idx_upload_tasks_status: 按状态查询
class UploadTasks extends Table {
  // 主键：消息 ID（客户端生成的 UUID，与 Messages.id 关联）
  // 注意：这不是 MAM stanzaId，那是服务器分配的
  TextColumn get messageId => text()();

  // 会话 JID（用于恢复时找到目标会话）
  TextColumn get conversationBareJid => text()();

  // 本地文件路径（用于重试、显示预览）
  TextColumn get localFilePath => text()();

  // 内容类型：'image', 'video', 'file'
  TextColumn get contentType => text()();

  // 文件总大小（字节）
  IntColumn get totalBytes => integer()();

  // 上传状态：'pending', 'processing', 'uploading', 'completed', 'failed'
  TextColumn get status => text().withDefault(const Constant('pending'))();

  // 上传进度 0.0 - 1.0（Phase 1 用于显示，Phase 2 用于断点续传）
  RealColumn get progress => real().withDefault(const Constant(0.0))();

  // 错误信息（失败时记录原因）
  TextColumn get errorMessage => text().nullable()();

  // 创建时间
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  // 最后更新时间
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  // === Phase 2 预留字段（断点续传）===
  // 已上传字节数
  IntColumn get uploadedBytes => integer().withDefault(const Constant(0))();

  // 服务端上传会话ID（用于断点续传）
  TextColumn get uploadSessionId => text().nullable()();

  @override
  Set<Column> get primaryKey => {messageId};
}

/// RetractedOriginals表 - 撤回消息的原始内容（临时存储）
///
/// 用于"重新编辑"功能，仅保存5分钟内撤回的消息原文。
/// 这是一个临时表，数据会在5分钟后自动清理。
class RetractedOriginals extends Table {
  // 主键：消息ID
  TextColumn get messageId => text()();

  // 撤回前的原始消息内容
  TextColumn get originalBody => text()();

  // 撤回时间（毫秒时间戳）
  IntColumn get retractedAt => integer()();

  @override
  Set<Column> get primaryKey => {messageId};
}

/// MamSyncTasks表 - MAM 同步任务
///
/// 用于实现 MAM 完整性同步：
/// - 每次应用启动创建新的时间片任务
/// - 支持中断恢复（记录分页游标）
/// - 任务相互隔离，互不干扰
///
/// 索引说明（在 app_database.dart _createIndexes() 中手动创建）：
/// - idx_mam_sync_tasks_conversation: 按会话查询
/// - idx_mam_sync_tasks_status: 按状态查询
class MamSyncTasks extends Table {
  /// 自增主键
  IntColumn get id => integer().autoIncrement()();

  /// 目标会话 JID (bareJid)
  TextColumn get conversationBareJid => text()();

  // ═══════════════════════════════════════════════════════════════════════════
  // Phase R12: 任务范围定义（stanzaId 优先，时间作为备选）
  // ═══════════════════════════════════════════════════════════════════════════

  /// 范围起点 stanzaId
  /// - null: 从服务器最早消息开始（首次同步）
  /// - 有值: 从该 stanzaId 之后开始（增量同步）
  TextColumn get startStanzaId => text().nullable()();

  /// 范围终点 stanzaId
  /// - null: 到服务器最新消息（开放式范围）
  /// - 有值: 到该 stanzaId 为止（闭合范围）
  TextColumn get endStanzaId => text().nullable()();

  /// 同步范围开始时间（UTC）- 作为时间过滤备选
  /// 当 stanzaId 不可用时使用
  DateTimeColumn get rangeStartTime => dateTime()();

  /// 同步范围结束时间（UTC）- 作为时间过滤备选
  DateTimeColumn get rangeEndTime => dateTime()();

  // ═══════════════════════════════════════════════════════════════════════════
  // 同步进度追踪
  // ═══════════════════════════════════════════════════════════════════════════

  /// 当前分页游标（stanzaId）
  /// 用于中断续传：记录已同步到哪条消息
  TextColumn get currentCursor => text().nullable()();

  /// 分页方向
  /// - true: 正向分页（afterId，从旧到新）
  /// - false: 反向分页（beforeId，从新到旧）
  BoolColumn get isForward => boolean().withDefault(const Constant(false))();

  /// 已同步消息数
  IntColumn get syncedCount => integer().withDefault(const Constant(0))();

  /// 最大同步条数（可选）
  /// - null: 无限制，同步到范围终点
  /// - 有值: 达到条数限制后停止
  IntColumn get maxCount => integer().nullable()();

  // ═══════════════════════════════════════════════════════════════════════════
  // 状态和元数据
  // ═══════════════════════════════════════════════════════════════════════════

  /// 任务状态: pending, in_progress, completed, failed
  TextColumn get status => text().withDefault(const Constant('pending'))();

  /// 创建时间
  DateTimeColumn get createdAt => dateTime()();

  /// 最后更新时间
  DateTimeColumn get updatedAt => dateTime()();

  /// 失败原因
  TextColumn get errorMessage => text().nullable()();

  // ═══════════════════════════════════════════════════════════════════════════
  // 兼容性字段（旧版本迁移，后续可删除）
  // ═══════════════════════════════════════════════════════════════════════════

  /// @deprecated 使用 currentCursor 代替
  /// 保留用于数据库迁移兼容
  TextColumn get pagingBeforeId => text().nullable()();
}

/// ConversationSyncMeta表 - 会话同步元数据
///
/// 分离同步状态与会话元数据：
/// - lastSyncedUntil: 新任务的起点
/// - lastOnlineStanzaId: 用于 Gap Detection
/// - currentSyncCursor: 中断恢复支持（Phase 1）
class ConversationSyncMeta extends Table {
  /// 会话 JID (主键)
  TextColumn get conversationBareJid => text()();

  // ═══════════════════════════════════════════════════════════════════════════
  // MAM 同步锚点
  // ═══════════════════════════════════════════════════════════════════════════

  /// 最后完成同步的时间点（UTC）
  /// 新任务的 rangeStartTime 从这里读取
  DateTimeColumn get lastSyncedUntil => dateTime().nullable()();

  // ═══════════════════════════════════════════════════════════════════════════
  // 实时消息锚点（Gap Detection）
  // ═══════════════════════════════════════════════════════════════════════════

  /// 在线时最后收到的 stanzaId (用于 gap detection)
  TextColumn get lastOnlineStanzaId => text().nullable()();

  /// 在线时最后收到消息的时间戳（UTC）
  DateTimeColumn get lastOnlineTimestamp => dateTime().nullable()();

  // ═══════════════════════════════════════════════════════════════════════════
  // ⭐ Phase 1: 中断恢复支持
  // ═══════════════════════════════════════════════════════════════════════════

  /// 当前同步游标（stanzaId）
  /// 用于中断续传：记录已同步到哪条消息
  TextColumn get currentSyncCursor => text().nullable()();

  /// 当前批次起点时间（UTC）
  /// 记录当前正在同步的时间段起点
  DateTimeColumn get currentSyncRangeStart => dateTime().nullable()();

  /// 当前批次终点时间（UTC）
  /// 记录当前正在同步的时间段终点
  DateTimeColumn get currentSyncRangeEnd => dateTime().nullable()();

  /// 当前已同步消息数
  /// 用于进度显示和断点恢复
  IntColumn get currentSyncedCount => integer().withDefault(const Constant(0))();

  /// 是否正在同步中
  /// 用于防止重复同步和检测异常中断
  BoolColumn get isSyncInProgress => boolean().withDefault(const Constant(false))();

  // ═══════════════════════════════════════════════════════════════════════════
  // ⭐ Phase 3: MAM Catchup 增强
  // ═══════════════════════════════════════════════════════════════════════════

  /// 服务器是否还有更多历史消息
  ///
  /// 场景：MAM Catchup 达到上限时设为 true
  /// - true: 还有更多消息在服务器，UI 显示 "加载更多"
  /// - false: 已同步完所有消息
  ///
  /// 更新时机：
  /// - MAM 页返回 complete=true 且消息数为 0 → false
  /// - 达到 Catchup 上限（天数或消息数）→ true
  ///
  /// 参考：Conversations 项目 conversation.setHasMessagesLeftOnServer()
  BoolColumn get hasMessagesLeftOnServer => boolean().withDefault(const Constant(false))();

  /// Catchup 锚点（MamReference 序列化）
  ///
  /// 格式："{timestamp}" 或 "{timestamp}:{stanzaId}"
  ///
  /// 用于 Catchup 同步的起始位置，表示：
  /// - 本地已同步到的位置
  /// - 下次 Catchup 的 afterId/start
  ///
  /// 与 lastOnlineStanzaId 区别：
  /// - mamReferenceCatchup: Catchup 同步锚点（用于离线后补齐）
  /// - lastOnlineStanzaId: 实时消息锚点（用于 Gap Detection）
  ///
  /// 参考：Conversations 项目 mamReferenceCatchup
  TextColumn get mamReferenceCatchup => text().nullable()();

  /// Always 锚点（MamReference 序列化）
  ///
  /// 格式："{timestamp}" 或 "{timestamp}:{stanzaId}"
  ///
  /// 记录服务器最新消息位置，用于：
  /// - 判断是否有新消息需要同步
  /// - 计算同步范围
  ///
  /// 参考：Conversations 项目 mamReferenceAlways
  TextColumn get mamReferenceAlways => text().nullable()();

  // ═══════════════════════════════════════════════════════════════════════════
  // 其他
  // ═══════════════════════════════════════════════════════════════════════════

  /// 是否启用同步 (默认 true)
  BoolColumn get syncEnabled => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {conversationBareJid};
}
