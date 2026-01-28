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
  // 上传成功后更新为远程URL
  TextColumn get fileUrl => text().nullable()();

  // 本地文件路径（用于发送的媒体消息）
  // 上传成功后保留，用于优先从本地加载（服务器处理可能有延迟）
  TextColumn get localFilePath => text().nullable()();

  // 文件名（原始文件名）
  TextColumn get fileName => text().nullable()();

  // 文件大小（字节）
  IntColumn get fileSize => integer().nullable()();

  // MIME类型（如：image/jpeg, application/pdf, audio/mp3）
  TextColumn get mimeType => text().nullable()();

  // 缩略图URL（可选，用于图片/视频预览）
  TextColumn get thumbnailUrl => text().nullable()();

  // 本地缩略图路径（发送视频时生成的缩略图）
  TextColumn get localThumbnailPath => text().nullable()();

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

/// VCards 表 - XMPP vCard 用户信息（纯 XMPP 数据）
///
/// ## 设计原则：纯 XMPP 数据
///
/// 本表只存储 XMPP vCard 协议数据（XEP-0054），
/// 不存储任何业务字段（uid, businessRole）。
///
/// ## 数据来源
///
/// - XMPP vCard (XEP-0054)：头像、昵称、全名等
/// - vCard 更新通知
///
/// ## 字段来源（参考 XEP-0054）
///
/// - nickname: vCard NICKNAME 字段
/// - fullName: vCard FN 字段
/// - avatar: vCard PHOTO（哈希或 URL）
///
/// ## 使用场景
///
/// - 消息显示发送者头像和昵称
/// - 联系人详情展示
/// - 用户资料卡片
///
/// ## 与业务数据的关联
///
/// 通过 bareJid JOIN [ApiUsers] 获取业务数据（uid, name, role）
/// 通过 bareJid JOIN [ApiGroupMembers] 获取群内业务数据
///
/// ## 永久保留策略
///
/// 此表数据永久保留，不随成员离群删除。
/// 历史消息需要显示发送者头像和昵称。
///
/// ## 索引说明（在 app_database.dart 中创建）
///
/// - idx_vcards_updated: 增量同步查询
class VCards extends Table {
  /// 主键：用户的 bareJid（格式：user@domain）
  TextColumn get bareJid => text()();

  /// 昵称（vCard NICKNAME）
  ///
  /// 用户设置的昵称，与 Roster.name（roster 自定义名称）独立
  TextColumn get nickname => text().nullable()();

  /// 全名（vCard FN）
  ///
  /// 完整的显示名称
  TextColumn get fullName => text().nullable()();

  /// 头像（vCard PHOTO）
  ///
  /// 存储头像的哈希值或 URL
  /// - 哈希值：通过 presence 中的 photo hash 获取，用于判断是否需要更新
  /// - URL：直接的图片地址
  TextColumn get avatar => text().nullable()();

  /// 最后更新时间
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bareJid};
}

/// Roster 表 - XMPP 好友关系（纯 XMPP 数据）
///
/// ## 设计原则：纯 XMPP 数据
///
/// 本表只存储 XMPP Roster 协议数据（XEP-0144），
/// 不存储任何业务字段（uid 等）。
///
/// ## 数据来源
///
/// - XMPP Roster 同步（roster push/get）
/// - 订阅请求处理
///
/// ## 字段来源（参考 XEP-0144）
///
/// - subscription: none, to, from, both
/// - name: roster 中设置的名称
/// - groups: roster 分组
///
/// ## 使用场景
///
/// - 判断是否能看到对方在线状态（subscription）
/// - 通讯录分组显示（rosterGroups）
/// - 联系人列表展示
///
/// ## 与业务数据的关联
///
/// 通过 bareJid JOIN [ApiUsers] 获取业务数据（uid, businessRole）
/// 通过 bareJid JOIN [VCards] 获取用户详情（nickname, avatar）
///
/// ## 索引说明（在 app_database.dart 中创建）
///
/// - idx_roster_subscription: 按订阅状态查询
/// - idx_roster_updated: 增量同步查询
class Roster extends Table {
  /// 主键：用户的 bareJid（格式：user@domain）
  TextColumn get bareJid => text()();

  /// XMPP 订阅状态
  ///
  /// XEP-0144 定义的订阅状态：
  /// - none: 无订阅关系
  /// - to: 我订阅了对方（能看到对方在线状态）
  /// - from: 对方订阅了我（对方能看到我的在线状态）
  /// - both: 双向订阅
  TextColumn get subscription => text().withDefault(const Constant('none'))();

  /// Roster 中设置的名称
  ///
  /// 用户在 Roster 中为联系人设置的自定义名称
  /// 与 VCards.nickname（vCard 昵称）独立
  TextColumn get name => text().nullable()();

  /// XMPP 分组（JSON 数组字符串）
  ///
  /// Roster 分组，如 ["同事", "朋友"]
  TextColumn get rosterGroups => text().withDefault(const Constant('[]'))();

  /// 最后更新时间（用于增量同步）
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

  /// 隐藏时间（用户左滑删除）
  ///
  /// - null: 会话正常显示
  /// - 有值: 会话被隐藏，收到晚于此时间的新消息后自动取消隐藏
  ///
  /// 设计目的：
  /// - 持久化隐藏状态（App 重启后仍然有效）
  /// - 只有新消息才会让会话重新显示（避免旧消息/MAM 同步触发）
  DateTimeColumn get hiddenAt => dateTime().nullable()();

  // 最后更新时间
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bareJid};
}

/// Groups表 - 群组基本信息
class Groups extends Table {
  // 主键：群组的 roomBareJid（如 room@conference.example.com）
  TextColumn get roomBareJid => text()();

  // 群组名称（来自 XMPP Bookmarks、disco#info）
  // v2.10: 恢复为 name（Groups 表为纯 XMPP 数据，无需前缀区分）
  // 业务群名存储在 ApiGroups.title
  TextColumn get name => text()();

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

  // v18: 移除业务字段，迁移到 ApiGroups 表
  // - classId → ApiGroups.classId
  // - memberSyncTime → ApiGroups.memberVersion
  // - businessName → ApiGroups.title

  @override
  Set<Column> get primaryKey => {roomBareJid};
}

/// GroupMembers 表 - XMPP 群组成员（纯 XMPP 数据）
///
/// ## 设计原则：纯 XMPP 数据
///
/// 本表只存储 XMPP MUC 协议数据，不存储任何业务字段。
/// 业务数据（uid, businessRole）存储在 [ApiGroupMembers] 表中。
///
/// ## 数据来源
///
/// - XMPP MUC Presence（加入群时收到的成员列表）
/// - XMPP MUC Admin（获取 affiliation 列表）
///
/// ## 字段来源（参考 XEP-0045）
///
/// - affiliation: owner, admin, member, none, outcast
/// - role: moderator, participant, visitor, none
/// - nick: 群内昵称（presence 中的 resource）
///
/// ## 与业务表的关联
///
/// 通过 memberJid JOIN [ApiGroupMembers] 获取业务数据（uid, businessRole）
/// 通过 memberJid JOIN [VCards] 获取用户详情（nickname, avatar）
///
class GroupMembers extends Table {
  /// 所属群组的 roomBareJid
  TextColumn get roomBareJid => text()();

  /// 成员 JID
  ///
  /// - 非匿名群：用户的 bareJid（如 123@domain.com）
  /// - 匿名群：occupant fullJid（如 room@conference/nickname）
  TextColumn get memberJid => text()();

  /// XMPP Affiliation（群身份）
  ///
  /// XEP-0045 定义的持久身份：
  /// - owner: 群主
  /// - admin: 管理员
  /// - member: 成员（仅限成员群）
  /// - none: 无特殊身份
  /// - outcast: 被踢出
  TextColumn get affiliation => text().withDefault(const Constant('none'))();

  /// XMPP Role（会话角色）
  ///
  /// XEP-0045 定义的临时角色：
  /// - moderator: 主持人（可踢人、禁言）
  /// - participant: 参与者（可发言）
  /// - visitor: 访客（只能看）
  /// - none: 不在房间
  TextColumn get role => text().withDefault(const Constant('none'))();

  /// 群内昵称（XMPP presence 中的 resource）
  ///
  /// 来自 MUC presence，可能是：
  /// - 用户设置的昵称
  /// - 服务器分配的昵称
  TextColumn get nick => text().nullable()();

  /// 是否在线（由 XMPP presence 更新）
  BoolColumn get isOnline => boolean().withDefault(const Constant(false))();

  /// 是否为匿名成员
  ///
  /// - true：半匿名群中无法获取真实 JID 的成员
  /// - false：非匿名群成员（可获取真实 JID）
  BoolColumn get isAnonymous => boolean().withDefault(const Constant(false))();

  /// 加入时间（presence 首次出现时间）
  DateTimeColumn get joinedAt => dateTime().nullable()();

  /// 离开时间（presence unavailable 时间）
  ///
  /// - null：仍在群中或在线
  /// - 有值：已离开群
  DateTimeColumn get leftAt => dateTime().nullable()();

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
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// 最后更新时间
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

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

// ═══════════════════════════════════════════════════════════════════════════
// 业务 API 数据表（与 XMPP 表独立，双数据源并存）
// ═══════════════════════════════════════════════════════════════════════════

/// ApiGroups 表 - 业务 API 群列表
///
/// ## 设计原则：双表并存
///
/// 与 [Groups] 表（XMPP 数据）完全独立，通过 roomBareJid 关联但数据不覆盖。
///
/// ## 数据来源
///
/// - GET /api/groups（或类似群列表接口）
/// - 返回：title, memberVersion, communityId, myBusinessRole 等
///
/// ## 与 XMPP Groups 表的区别
///
/// | 字段 | ApiGroups（业务） | Groups（XMPP） |
/// |------|------------------|----------------|
/// | 群名 | title | name |
/// | 角色 | myBusinessRole | myRole |
/// | 成员版本 | memberVersion | - |
/// | 社群 | communityId | - |
///
/// ## 使用场景
///
/// - 会话列表显示（业务优先模式）
/// - 权限判断（myBusinessRole）
/// - 社群分组
/// - 增量同步（memberVersion）
///
/// ## 索引（在 app_database.dart 中创建）
///
/// - idx_api_groups_community: 按社群分组查询
/// - idx_api_groups_status: 按状态过滤
class ApiGroups extends Table {
  /// 主键：群组的 roomBareJid（与 Groups 表关联）
  TextColumn get roomBareJid => text()();

  /// 业务会话 ID（v2 API 返回的 id 字段）
  ///
  /// 用于调用 v2 API（如获取成员 /conversations/:id/members）
  /// 避免每次都调用 by-jid 接口获取
  IntColumn get conversationId => integer().nullable()();

  /// 群标题（业务 API 返回）
  ///
  /// 与 Groups.name 独立，互不覆盖
  TextColumn get title => text()();

  /// 社群 ID（分组用）
  ///
  /// 用于会话列表按社群分组显示
  /// API 返回 int 类型，0 或 null 表示非社区群
  IntColumn get communityId => integer().nullable()();

  /// 社群名称
  TextColumn get communityName => text().nullable()();

  /// 成员版本号（API 返回的服务器版本）
  ///
  /// 存储 API 返回的 memberVersion，用于判断是否需要同步：
  /// - 与 syncedMemberVersion 对比决定是否需要拉取成员
  IntColumn get memberVersion => integer().withDefault(const Constant(0))();

  /// 已同步的成员版本号（本地同步完成后记录）
  ///
  /// 成员同步成功后更新此字段，用于判断是否需要重新同步：
  /// - syncedMemberVersion == null → 从未同步过，需要同步
  /// - memberVersion > syncedMemberVersion → 版本有更新，需要同步
  /// - memberVersion <= syncedMemberVersion → 已是最新，跳过
  IntColumn get syncedMemberVersion => integer().nullable()();

  /// 我在群中的业务角色
  ///
  /// 值域：admin, teacher, student, member
  ///
  /// 与 Groups.myRole（XMPP affiliation）独立
  /// 用于权限判断（发起单聊、管理群等）
  TextColumn get myBusinessRole => text().withDefault(const Constant('member'))();

  /// 群状态
  ///
  /// - active: 在业务列表中，正常显示
  /// - frozen: 不在列表但有历史消息，只读显示
  /// - hidden: 不在列表且无历史消息，不显示
  TextColumn get status => text().withDefault(const Constant('active'))();

  /// 班级 ID（v18 从 Groups 表迁移）
  ///
  /// - 有值：班级群，可调用 /api/v1/classes/{classId}/members 获取成员
  /// - null：普通群
  IntColumn get classId => integer().nullable()();

  /// 额外数据（JSON 格式）
  ///
  /// 存储业务 API 返回的其他字段，便于扩展
  TextColumn get extra => text().nullable()();

  /// 最后同步时间
  DateTimeColumn get syncedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {roomBareJid};
}

/// ApiGroupMembers 表 - 业务 API 群成员
///
/// ## 设计原则：双表并存
///
/// 与 [GroupMembers] 表（XMPP 数据）完全独立，通过 (roomBareJid, memberJid) 关联。
///
/// ## 数据来源
///
/// - GET /api/groups/{bareJid}/members（普通群）
/// - GET /api/classes/{classId}/members（班级群）
///
/// ## 与 XMPP GroupMembers 表的区别
///
/// | 字段 | ApiGroupMembers（业务） | GroupMembers（XMPP） |
/// |------|------------------------|----------------------|
/// | 角色 | businessRole | affiliation/role |
/// | 在线 | - | isOnline |
/// | 活跃 | isActive | leftAt |
///
/// ## 成员信息获取
///
/// 用户详情（nickname, avatar）通过 memberJid JOIN [VCards] 获取。
/// 本表只存储群内关系数据，不存储用户详情。
///
/// ## 软删除策略
///
/// 成员离开群后：
/// - isActive = false（标记为非活跃）
/// - 不从表中删除（保留历史记录）
/// - VCards 中的信息永久保留（历史消息需要）
///
/// ## 索引（在 app_database.dart 中创建）
///
/// - idx_api_group_members_room: 按群查询成员
/// - idx_api_group_members_active: 过滤活跃成员
class ApiGroupMembers extends Table {
  /// 所属群组的 roomBareJid
  TextColumn get roomBareJid => text()();

  /// 成员的 bareJid
  ///
  /// 通过此字段 JOIN VCards 获取用户详情
  TextColumn get memberJid => text()();

  /// 业务系统用户 ID
  ///
  /// 用于关联业务系统，可能为 null（未关联时）
  IntColumn get uid => integer().nullable()();

  /// 业务角色
  ///
  /// 成员在群中的业务角色，与 XMPP affiliation 独立。
  /// 值域：admin, teacher, student, member
  ///
  /// 用途：
  /// - 权限判断（发起单聊、管理群等）
  /// - 成员列表分组显示
  TextColumn get businessRole => text().withDefault(const Constant('member'))();

  /// 加入时间（业务 API 返回）
  DateTimeColumn get joinedAt => dateTime().nullable()();

  /// 是否仍在成员列表中（API 返回的当前成员）
  ///
  /// - true: 当前有效成员，显示在成员列表
  /// - false: 已移除，不显示但保留记录（历史消息需要）
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  /// 最后同步时间
  DateTimeColumn get syncedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {roomBareJid, memberJid};
}

/// MucInvitations 表 - MUC 群组邀请（待处理）
///
/// ## 设计原则：XMPP 数据完整性
///
/// 存储收到的 MUC 邀请，防止重连后丢失未处理的邀请。
///
/// ## 数据来源
///
/// - XEP-0249: Direct MUC Invitations
/// - XEP-0045: Mediated Invitations (message with x element)
///
/// ## 生命周期
///
/// - 收到邀请时插入
/// - 用户接受或拒绝后删除
/// - 邀请过期后可清理（可选）
class MucInvitations extends Table {
  /// 自增主键
  IntColumn get id => integer().autoIncrement()();

  /// 群聊房间 JID（邀请目标）
  TextColumn get roomBareJid => text()();

  /// 邀请者 JID（发送邀请的人）
  TextColumn get inviterJid => text()();

  /// 邀请原因（可选）
  TextColumn get reason => text().nullable()();

  /// 房间密码（如果需要）
  TextColumn get password => text().nullable()();

  /// 收到时间
  DateTimeColumn get receivedAt => dateTime().withDefault(currentDateAndTime)();

  /// 状态：pending, accepted, declined
  TextColumn get status => text().withDefault(const Constant('pending'))();
}

/// ApiUsers 表 - 业务 API 用户信息
///
/// ## 设计原则：业务用户数据
///
/// 存储从业务 API 获取的用户信息，与 XMPP 数据（VCards, Roster）独立。
///
/// ## 数据来源
///
/// - GET /api/users/{uid}（用户详情）
/// - GET /api/contacts（通讯录）
/// - GET /api/groups/{bareJid}/members（群成员中的用户信息）
///
/// ## 与 XMPP 表的区别
///
/// | 字段 | ApiUsers（业务） | VCards（XMPP） | Roster（XMPP） |
/// |------|-----------------|----------------|----------------|
/// | 昵称 | name | nickname | name |
/// | 头像 | avatar | avatar | - |
/// | 角色 | role | - | - |
/// | 关系 | - | - | subscription |
///
/// ## 使用场景
///
/// - 显示业务侧用户名称和头像
/// - 判断用户业务角色（老师/学生/管理员）
/// - 用户资料展示
///
/// ## 与 XMPP 数据的关联
///
/// 通过 bareJid 关联 VCards 和 Roster。
/// 显示优先级：业务数据 > XMPP 数据
///
/// ## 索引（在 app_database.dart 中创建）
///
/// - idx_api_users_uid: 通过业务 uid 查询
/// - idx_api_users_updated: 增量同步查询
class ApiUsers extends Table {
  /// 主键：用户的 bareJid（格式：user@domain）
  ///
  /// 与 VCards、Roster 表通过此字段关联
  TextColumn get bareJid => text()();

  /// 业务系统用户 ID
  ///
  /// 用于关联业务系统的其他数据
  IntColumn get uid => integer().nullable()();

  /// 业务侧用户名称
  ///
  /// 从业务 API 获取，与 VCards.nickname 独立
  TextColumn get name => text().nullable()();

  /// 业务侧头像 URL
  ///
  /// 从业务 API 获取，与 VCards.avatar 独立
  TextColumn get avatar => text().nullable()();

  /// 业务角色
  ///
  /// 用户在业务系统中的全局角色。
  /// 值域：admin, teacher, student
  ///
  /// 注意：与 ApiGroupMembers.businessRole 不同：
  /// - ApiUsers.role: 全局角色（用户在系统中的身份）
  /// - ApiGroupMembers.businessRole: 群内角色（用户在特定群中的身份）
  TextColumn get role => text().nullable()();

  /// 性别
  ///
  /// 值域：male, female, unknown
  TextColumn get gender => text().nullable()();

  /// 用户状态
  ///
  /// 值域：
  /// - active: 正常用户（默认）
  /// - invalid: 无效用户（API 查询不到，可能已被删除）
  ///
  /// 标记逻辑：
  /// - 同步群成员后仍查不到该用户 → 标记为 invalid
  /// - 任何途径（class/group/contact）成功获取到用户信息 → 自动恢复为 active
  ///
  /// 用途：
  /// - 避免对无效用户重复触发同步请求
  /// - 全局生效，该用户在所有群都不会再触发同步
  TextColumn get status => text().withDefault(const Constant('active'))();

  /// 是否是系统账号
  ///
  /// 系统账号（如"系统通知"）没有真实的用户 ID（uid=0）
  /// 用于区分普通用户和系统账号
  BoolColumn get isSystemAccount =>
      boolean().withDefault(const Constant(false))();

  /// 最后更新时间
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bareJid};
}
