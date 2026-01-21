/// 持久化操作队列
///
/// 职责：
/// - 接收 Processor 产生的 PersistenceAction
/// - 批量执行数据库操作
/// - 保证事务原子性（全成功或全失败）
/// - 保证幂等性（重复消息不重复插入）
///
/// 架构位置：
/// ```
/// Processor.process() → ProcessResult(events, actions)
///                                        ↓
///                            PersistenceQueue.enqueue(actions)
///                                        ↓
///                            DAO.execute() → Database
/// ```
///
/// 使用示例：
/// ```dart
/// final queue = PersistenceQueue(db, presenceCache);
///
/// // 处理消息后入队
/// final result = processor.process(stanza);
/// await queue.enqueue(result.actions);
/// ```
library;

import 'dart:async';
import 'dart:collection';

import 'package:drift/drift.dart';

import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/app_database.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/messages_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/roster_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/groups_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/retracted_originals_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversation_sync_meta_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/mam_sync_tasks_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/vcards_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/muc_invitations_dao.dart';
import 'package:arise_edx/features/im_v2/data/mappers/message_mapper.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/presence_cache.dart';
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'package:arise_edx/features/im_v2/domain/utils/message_format_parser.dart';
import 'package:arise_edx/features/im_v2/domain/entities/group.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
// TODO(hzy): 暂时禁用角色变更系统消息，uuid 暂不需要
// import 'package:uuid/uuid.dart';
// const _uuid = Uuid();

/// 持久化操作队列
class PersistenceQueue {
  final AppDatabase _db;
  final MessagesDao _messagesDao;
  final ConversationsDao _conversationsDao;
  final RosterDao _rosterDao;
  final GroupsDao _groupsDao;
  final RetractedOriginalsDao _retractedOriginalsDao;
  final ConversationSyncMetaDao? _syncMetaDao;
  final MamSyncTasksDao? _mamSyncTasksDao;
  final VCardsDao _vcardsDao;
  final MucInvitationsDao _mucInvitationsDao;
  final PresenceCache _presenceCache;
  final EventBus? _eventBus;
  final ImMetricsCollector? _metrics;
  final ImConfig _config;

  /// 待处理的操作队列
  final Queue<PersistenceAction> _queue = Queue();

  /// 当前处理任务的 Completer（用于同步锁）
  Completer<void>? _processingCompleter;

  /// 背压：队列有空间时通知
  Completer<void>? _spaceAvailable;

  /// 背压处理常量
  static const int maxQueueSize = 100;

  /// 数据库是否可用
  /// 当检测到数据库关闭错误时设为 false，防止继续操作
  bool _isDatabaseAvailable = true;

  /// 🔧 Phase R24: 是否正在关闭（优雅关闭模式）
  /// 关闭阶段只接受关键操作，丢弃可恢复操作
  bool _isShuttingDown = false;

  PersistenceQueue({
    required AppDatabase db,
    required MessagesDao messagesDao,
    required ConversationsDao conversationsDao,
    required RosterDao rosterDao,
    required GroupsDao groupsDao,
    required RetractedOriginalsDao retractedOriginalsDao,
    required VCardsDao vcardsDao,
    required MucInvitationsDao mucInvitationsDao,
    required PresenceCache presenceCache,
    ConversationSyncMetaDao? syncMetaDao,
    MamSyncTasksDao? mamSyncTasksDao,
    EventBus? eventBus,
    ImMetricsCollector? metrics,
    ImConfig? config,
  }) : _db = db,
       _messagesDao = messagesDao,
       _conversationsDao = conversationsDao,
       _rosterDao = rosterDao,
       _groupsDao = groupsDao,
       _retractedOriginalsDao = retractedOriginalsDao,
       _vcardsDao = vcardsDao,
       _mucInvitationsDao = mucInvitationsDao,
       _syncMetaDao = syncMetaDao,
       _mamSyncTasksDao = mamSyncTasksDao,
       _presenceCache = presenceCache,
       _eventBus = eventBus,
       _metrics = metrics,
       _config = config ?? const ImConfig();

  /// 为 ImModuleManager 创建 PersistenceQueue
  ///
  /// 自动从 AppDatabase 创建所有必需的 DAO
  /// 用于 ImModuleManager 内部，不依赖 Riverpod Provider
  ///
  /// [db] AppDatabase 实例
  /// [eventBus] 事件总线（可选，用于发送事件）
  /// [config] IM 配置（可选）
  factory PersistenceQueue.forImModule({
    required AppDatabase db,
    EventBus? eventBus,
    ImConfig? config,
  }) {
    return PersistenceQueue(
      db: db,
      messagesDao: MessagesDao(db),
      conversationsDao: ConversationsDao(db),
      rosterDao: RosterDao(db),
      groupsDao: GroupsDao(db),
      retractedOriginalsDao: RetractedOriginalsDao(db),
      vcardsDao: VCardsDao(db),
      mucInvitationsDao: MucInvitationsDao(db),
      presenceCache: PresenceCache(),
      syncMetaDao: ConversationSyncMetaDao(db),
      mamSyncTasksDao: MamSyncTasksDao(db),
      eventBus: eventBus,
      config: config,
    );
  }

  /// 入队操作
  ///
  /// 将一组 PersistenceAction 加入队列并开始处理。
  /// 多次调用会累积操作，按顺序执行。
  /// 使用 Completer 锁确保并发安全。
  /// 背压机制：队列满时等待，防止内存溢出。
  /// 超时保护：等待超时后抛出 TimeoutException。
  Future<void> enqueue(List<PersistenceAction> actions) async {
    imLog('📦 enqueue 被调用，${actions.length} 个操作', tag: 'PersistenceQueue');
    for (final action in actions) {
      imLog('   - ${action.runtimeType}', tag: 'PersistenceQueue');
    }
    if (actions.isEmpty) return;

    // 数据库不可用时静默返回，防止抛出异常
    if (!_isDatabaseAvailable) {
      imLogWarn('数据库不可用，跳过 ${actions.length} 个操作', tag: 'PersistenceQueue');
      return;
    }

    // 背压：队列满时精准等待（事件驱动，不轮询）
    // 超时保护：防止无限期阻塞
    final timeout = Duration(seconds: _config.enqueueTimeoutSec);
    while (_queue.length + actions.length > maxQueueSize) {
      imLogWarn(
        '队列已满 (${_queue.length}/$maxQueueSize)，等待处理...',
        tag: 'PersistenceQueue',
      );
      _spaceAvailable ??= Completer<void>();

      try {
        await _spaceAvailable!.future.timeout(
          timeout,
          onTimeout: () {
            throw TimeoutException(
              'PersistenceQueue.enqueue() 超时：队列已满 '
              '($_queue.length/$maxQueueSize)，等待超过 ${timeout.inSeconds}s',
              timeout,
            );
          },
        );
      } catch (e) {
        // 超时或其他错误，清理 Completer 后重新抛出
        _spaceAvailable = null;
        rethrow;
      }
    }

    _queue.addAll(actions);

    // 如果已有处理任务在运行，等待它完成
    if (_processingCompleter != null) {
      await _processingCompleter!.future;
    }

    // 开始新的处理任务
    await _processQueue();
  }

  /// 是否已调度处理
  bool _processScheduled = false;

  /// 非阻塞入队（用于 MAM 和实时收到的消息）
  ///
  /// 将操作加入队列，使用 microtask 调度批量处理。
  /// 不等待处理完成，立即返回。
  /// 多条消息快速入队时，会合并到一个事务中处理。
  ///
  /// 注意：
  /// - 不保证返回时已持久化
  /// - App 退出前需调用 [flush] 确保队列清空
  /// - 发送消息仍应使用阻塞的 [enqueue]
  ///
  /// 🔧 Phase R24: 关闭阶段只接受关键操作
  void enqueueAsync(List<PersistenceAction> actions) {
    if (actions.isEmpty) return;

    // 数据库不可用时静默返回
    if (!_isDatabaseAvailable) {
      imLogWarn('数据库不可用，跳过异步入队 ${actions.length} 个操作', tag: 'PersistenceQueue');
      return;
    }

    // 🔧 Phase R24: 关闭阶段过滤非关键操作
    if (_isShuttingDown) {
      final criticalActions = actions.where((a) => a.isCritical).toList();
      if (criticalActions.isEmpty) {
        imLog(
          '关闭阶段：丢弃 ${actions.length} 个可恢复操作',
          tag: 'PersistenceQueue',
        );
        return;
      }
      imLog(
        '关闭阶段：接受 ${criticalActions.length}/${actions.length} 个关键操作',
        tag: 'PersistenceQueue',
      );
      _queue.addAll(criticalActions);
      _scheduleProcess();
      return;
    }

    _queue.addAll(actions);
    _scheduleProcess();
  }

  /// 调度处理（使用 microtask 合并多次入队）
  void _scheduleProcess() {
    if (_processScheduled) return;
    _processScheduled = true;

    // 使用 microtask 让多次 enqueueAsync 合并
    Future.microtask(() async {
      _processScheduled = false;
      await _processQueue();
    });
  }

  /// 当前队列长度
  int get queueLength => _queue.length;

  /// 处理队列
  ///
  /// 在数据库事务中执行所有待处理的操作。
  /// 如果任何操作失败，整个事务回滚。
  Future<void> _processQueue() async {
    if (_processingCompleter != null || _queue.isEmpty) return;

    // 数据库不可用时清空队列并返回
    if (!_isDatabaseAvailable) {
      imLogWarn('数据库不可用，清空 ${_queue.length} 个待处理操作', tag: 'PersistenceQueue');
      _queue.clear();
      return;
    }

    // 创建新的锁
    _processingCompleter = Completer<void>();

    final watch = _metrics?.startOperation('persistence_batch');

    // 记录队列深度
    _metrics?.recordQueueDepth(_queue.length);

    try {
      // 在事务中执行所有操作
      await _db.transaction(() async {
        while (_queue.isNotEmpty) {
          final action = _queue.removeFirst();
          await _executeAction(action);
        }
      });

      // 埋点成功
      if (watch != null) {
        _metrics!.endOperation('persistence_batch', watch);
      }
    } catch (e, stack) {
      // 检测数据库关闭错误，标记为不可用
      final errorStr = e.toString().toLowerCase();
      if (_isDatabaseClosedError(errorStr)) {
        _isDatabaseAvailable = false;
        imLogWarn('检测到数据库已关闭，标记为不可用', tag: 'PersistenceQueue');

        // 🔧 Phase R24: 发送数据库不可用事件，通知上层进行恢复
        _eventBus?.emit(
          SystemError(
            source: 'PersistenceQueue.database',
            error: Exception(
              '数据库不可用：${e.toString()}。'
              '可能原因：用户切换、重连竞态、应用后台被杀、数据库迁移失败。'
              '已清空 ${_queue.length} 个待处理操作。'
              '待处理操作数: ${_queue.length}',
            ),
            stackTrace: stack,
            severity: ErrorSeverity.error,
            recoverable: true,
          ),
        );

        // 清空队列，防止后续继续尝试
        _queue.clear();
        // 数据库关闭错误不向外传播，静默处理
      } else {
        // 埋点失败
        if (watch != null) {
          _metrics!.endOperation(
            'persistence_batch',
            watch,
            success: false,
            errorType: e.runtimeType.toString(),
          );
        }

        imLogError('处理队列错误: $e', tag: 'PersistenceQueue', error: e, stackTrace: stack);

        // 发送错误事件（如果 EventBus 可用）
        _eventBus?.emit(
          SystemError(
            source: 'PersistenceQueue',
            error: e,
            stackTrace: stack,
            severity: ErrorSeverity.error,
            recoverable: true, // 下次 enqueue 会重试
          ),
        );
      }

      // 事务失败，队列中剩余的操作会在下次 enqueue 时重试
    } finally {
      // 释放处理锁
      _processingCompleter!.complete();
      _processingCompleter = null;

      // 通知有空间可用（唤醒等待的 enqueue）
      if (_spaceAvailable != null && !_spaceAvailable!.isCompleted) {
        _spaceAvailable!.complete();
        _spaceAvailable = null;
      }
    }
  }

  /// 是否正在处理
  bool get isProcessing => _processingCompleter != null;

  /// 执行单个操作
  ///
  /// 根据 action 类型调用对应的 DAO 方法
  Future<void> _executeAction(PersistenceAction action) async {
    switch (action) {
      // ===== 消息相关 =====
      case SaveMessage(:final message):
        imLog('📥 SaveMessage: id=${message.id}, stanzaId=${message.stanzaId}, fromJid=${message.fromJid}', tag: 'PersistenceQueue');
        // Phase R19: 丰富回复消息的引用信息（接收方需要从数据库查找原消息内容）
        final enrichedMessage = await _enrichReplyInfoIfNeeded(message);
        await _saveMessage(enrichedMessage);

      case SaveMessageWithUnread(:final message, :final conversationBareJid):
        imLog('📥 SaveMessageWithUnread: id=${message.id}, stanzaId=${message.stanzaId}, conversation=$conversationBareJid', tag: 'PersistenceQueue');
        // Phase R19: 丰富回复消息的引用信息（接收方需要从数据库查找原消息内容）
        final enrichedMessage = await _enrichReplyInfoIfNeeded(message);
        await _saveMessageWithUnread(enrichedMessage, conversationBareJid);

      case UpdateMessageStatus(
        :final messageId,
        :final newStatus,
        :final errorMessage,
      ):
        if (errorMessage != null) {
          await _messagesDao.updateMessageStatusWithError(
            messageId,
            newStatus.name,
            errorMessage,
          );
        } else {
          await _messagesDao.updateMessageStatus(messageId, newStatus.name);
        }

      case MarkMessageAsRead(:final messageId):
        await _messagesDao.markMessageAsRead(messageId);

      case MarkConversationAsRead(conversationBareJid: final rawBareJid):
        // 规范化 JID 为小写
        final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);
        await _messagesDao.markConversationAsRead(conversationBareJid);
        await _conversationsDao.resetUnreadCount(conversationBareJid);

      case UpdateMessageContent(
        :final messageId,
        :final newBody,
        :final editedAt,
      ):
        imLog('📝 执行 UpdateMessageContent: $messageId', tag: 'PersistenceQueue');
        await _messagesDao.updateMessageContent(messageId, newBody, editedAt);
        imLog('📝 数据库已更新，newBody=${newBody.substring(0, newBody.length.clamp(0, 20))}...', tag: 'PersistenceQueue');
        // 🔧 修复：编辑消息后需要同步更新会话列表的最后消息预览
        await _updateConversationLastMessageIfNeeded(messageId);

      case UpdateMessageMedia(
        :final messageId,
        :final fileUrl,
        :final thumbnailUrl,
      ):
        imLog('📸 执行 UpdateMessageMedia: $messageId -> $fileUrl', tag: 'PersistenceQueue');
        await _messagesDao.updateMessageMedia(messageId, fileUrl, thumbnailUrl);

      case RetractMessage(:final messageId):
        imLog('🚫 执行 RetractMessage: $messageId', tag: 'PersistenceQueue');
        // 1. 检查是否已保存原内容（避免 XMPP echo 覆盖）
        final existingOriginal = await _retractedOriginalsDao.getOriginal(messageId);
        if (existingOriginal == null) {
          // 首次撤回：保存原内容到 RetractedOriginals 表（用于"重新编辑"）
          final originalMessage = await _messagesDao.getById(messageId);
          if (originalMessage != null && originalMessage.body.isNotEmpty) {
            await _retractedOriginalsDao.saveOriginal(messageId, originalMessage.body);
            imLog('🚫 原内容已保存到 RetractedOriginals', tag: 'PersistenceQueue');
          }
        } else {
          imLog('🚫 跳过保存（原内容已存在，避免 echo 覆盖）', tag: 'PersistenceQueue');
        }
        // 2. 标记消息为已撤回
        await _messagesDao.markMessageAsRetracted(messageId);
        imLog('🚫 数据库已更新，isRetracted=true', tag: 'PersistenceQueue');
        // 🔧 修复：撤回消息后需要同步更新会话列表的最后消息预览
        await _updateConversationLastMessageIfNeeded(messageId);

      case DeleteMessage(:final messageId):
        // 🔧 修复：删除消息后需要同步更新会话列表的最后消息预览
        // 必须在删除前获取消息信息，因为删除后消息不存在了
        await _updateConversationLastMessageAfterDelete(messageId);
        await _messagesDao.deleteMessage(messageId);

      case DeleteConversationMessages(conversationBareJid: final rawBareJid):
        // 规范化 JID 为小写
        final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);
        imLog('🗑️ 执行 DeleteConversationMessages: $conversationBareJid', tag: 'PersistenceQueue');
        await _messagesDao.deleteConversationMessages(conversationBareJid);

      // ===== 会话相关 =====
      case UpdateConversationMetadata(
        conversationBareJid: final rawBareJid,
        :final lastMessagePreview,
        :final lastMessageTime,
        :final unreadCount,
      ):
        // 规范化 JID 为小写，确保与其他来源的 JID 一致
        final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);
        imLog('📝 UpdateConversationMetadata: jid=$conversationBareJid, preview=$lastMessagePreview, time=$lastMessageTime', tag: 'PersistenceQueue');
        if (lastMessagePreview != null && lastMessageTime != null) {
          await _conversationsDao.updateLastMessage(
            conversationBareJid,
            lastMessagePreview,
            lastMessageTime.millisecondsSinceEpoch,
          );
          imLogSuccess('会话元数据已更新: $conversationBareJid', tag: 'PersistenceQueue');
        } else {
          imLogWarn('跳过更新（preview或time为null）', tag: 'PersistenceQueue');
        }
        if (unreadCount != null) {
          await _conversationsDao.setUnreadCount(conversationBareJid, unreadCount);
        }

      case IncrementUnreadCount(conversationBareJid: final rawBareJid, :final delta):
        // 原子操作，使用 delta 参数
        // 规范化 JID 为小写
        final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);
        imLog('📝 IncrementUnreadCount: $conversationBareJid (+$delta)', tag: 'PersistenceQueue');
        await _conversationsDao.incrementUnreadCount(conversationBareJid, delta: delta);

      case DeleteConversation(conversationBareJid: final rawBareJid):
        // 规范化 JID 为小写
        final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);
        imLog('🗑️ 执行 DeleteConversation: $conversationBareJid', tag: 'PersistenceQueue');
        await _messagesDao.deleteConversationMessages(conversationBareJid);
        await _conversationsDao.deleteConversation(conversationBareJid);

        // 清理 MAM 同步数据（会话删除时清理）
        if (_mamSyncTasksDao != null) {
          final cancelledCount = await _mamSyncTasksDao.cancelAllForConversation(conversationBareJid);
          final deletedCount = await _mamSyncTasksDao.deleteAllForConversation(conversationBareJid);
          if (cancelledCount > 0 || deletedCount > 0) {
            imLog('🗑️ 清理 MAM 同步任务: 取消=$cancelledCount, 删除=$deletedCount', tag: 'PersistenceQueue');
          }
        }
        if (_syncMetaDao != null) {
          await _syncMetaDao.reset(conversationBareJid);
          imLog('🗑️ 清理同步元数据', tag: 'PersistenceQueue');
        }

      case UpsertConversation(conversationBareJid: final rawBareJid, :final displayName):
        // 确保会话存在（原子操作）
        // 使用 InsertMode.insertOrIgnore：如果不存在则创建，已存在则忽略
        // 规范化 JID 为小写，确保与其他来源的 JID 一致
        final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);
        imLog('📝 执行 UpsertConversation: jid=$conversationBareJid, name=$displayName', tag: 'PersistenceQueue');
        await _conversationsDao.ensureExists(conversationBareJid);
        imLogSuccess('会话已确保存在', tag: 'PersistenceQueue');

      // ===== 在线状态相关 =====
      case SavePresence(:final presence):
        // 在线状态保存到内存缓存，不持久化
        _presenceCache.update(presence);

      case DeletePresence(:final userBareJid):
        _presenceCache.remove(userBareJid);

      // ===== 联系人相关 =====
      case SaveRosterItem(:final item):
        // ⭐ 规范化 JID 为小写
        final normalizedJid = JidHelper.normalizeBareJid(item.contactBareJid);
        // v7: 使用 Roster 表存储好友关系（v18 重命名：ImRoster -> Roster）
        // v18: uid 字段已移除，用户信息统一使用 ImContacts 表
        await _rosterDao.upsert(
          RosterCompanion(
            bareJid: Value(normalizedJid),
            subscription: Value(item.subscription),
            rosterGroups: Value(item.groups.join(',')),
          ),
        );

        // ⭐ 为单聊联系人创建会话（确保 Roster 同步后会话列表显示）
        // 仅当订阅状态允许双向通信时创建（both 或 to）
        if (!JidHelper.isGroupJid(normalizedJid) &&
            (item.subscription == 'both' || item.subscription == 'to')) {
          await _conversationsDao.ensureExists(normalizedJid);
          imLog('📝 从 Roster 创建会话: $normalizedJid (subscription=${item.subscription})',
              tag: 'PersistenceQueue');
        }

      case DeleteRosterItem(:final contactBareJid):
        await _rosterDao.deleteByBareJid(contactBareJid);

      // v12: UpdateRosterItemName 已废弃，保留 case 以兼容旧代码
      case UpdateRosterItemName(:final contactBareJid, :final name):
        imLog('⚠️ UpdateRosterItemName 已废弃: $contactBareJid', tag: 'PersistenceQueue');

      // ===== 群聊相关 =====
      case SaveGroupInfo(:final info):
        // 规范化 JID 为小写，确保与消息来源的 JID 一致
        final roomBareJid = JidHelper.normalizeBareJid(info.roomBareJid);
        imLog('📁 保存群组信息: jid=$roomBareJid, name=${info.name}', tag: 'PersistenceQueue');
        // ⭐ 使用带 name 保护逻辑的方法
        // - INSERT 时：如果 name 为 null，使用 localpart 作为 fallback
        // - UPDATE 时：只有 name 有值才更新，避免覆盖已有群名
        // v18: classId 已迁移到 ApiGroups 表，通过 API 同步写入
        await _groupsDao.upsertGroupWithNameFallback(
          roomBareJid,
          name: info.name,
          subject: info.subject,
          description: info.description,
        );

      case SaveGroupMember(:final member):
        // ⭐ 规范化 JID
        final groupBareJid = JidHelper.normalizeBareJid(member.roomBareJid);
        // 对于匿名成员，memberBareJid 可能包含 resource（room@conference/nickname）
        // 保留完整 JID 以便区分同名成员（此时命名为 occupantJid 更准确，但为一致性仍用 memberBareJid）
        final memberBareJid = member.isAnonymous
            ? member.memberBareJid.toLowerCase()
            : JidHelper.normalizeBareJid(member.memberBareJid);

        // 跳过群 JID 本身（不是用户）
        if (JidHelper.equalsBareJid(memberBareJid, groupBareJid)) {
          imLogWarn('跳过群 JID 作为成员: $memberBareJid', tag: 'PersistenceQueue');
          break;
        }

        // ⭐ v2.7.1: 根据数据来源决定持久化策略
        // - Presence: XMPP 在线状态（设置 isOnline=true，无 uid）
        // - Affiliations: XMPP 成员列表（保持 isOnline 不变，无 uid）
        // - BusinessApi: 业务 API（完整信息，有 uid，完整更新）

        GroupMembersCompanion companion;

        switch (member.source) {
          case GroupMemberSource.businessApi:
            // 业务 API 来源：完整更新（包括 joinedAt）
            // v13: nickname 字段已删除，改用 ImUserCache.nickname
            // v18: uid, businessRole 字段已移至 ApiGroupMembers 表
            companion = GroupMembersCompanion(
              roomBareJid: Value(groupBareJid),
              memberJid: Value(memberBareJid),
              role: Value(member.affiliation), // IM 群角色
              isAnonymous: Value(member.isAnonymous),
              joinedAt: member.joinedAt != null ? Value(member.joinedAt) : const Value.absent(),
              leftAt: member.leftAt != null ? Value(member.leftAt) : const Value.absent(),
              // 业务 API 不提供在线状态，保持现有状态
              isOnline: const Value.absent(),
            );
            await _groupsDao.upsertMemberSelective(companion);
            imLog('📥 保存 BusinessApi 成员: $memberBareJid (groupRole=${member.affiliation})', tag: 'PersistenceQueue');
            break;

          case GroupMemberSource.affiliations:
            // Affiliations 查询：仅更新 IM 群角色
            // v13: nickname 字段已删除，改用 ImUserCache.nickname
            companion = GroupMembersCompanion(
              roomBareJid: Value(groupBareJid),
              memberJid: Value(memberBareJid),
              role: Value(member.affiliation), // 更新 IM 群角色
              isAnonymous: Value(member.isAnonymous),
              // Affiliations 来源不设置 isOnline, uid, joinedAt, businessRole（保持现有值）
              isOnline: const Value.absent(),
            );
            await _groupsDao.upsertMemberSelective(companion);
            imLog('📥 保存 Affiliations 成员: $memberBareJid (groupRole=${member.affiliation})', tag: 'PersistenceQueue');
            break;

          case GroupMemberSource.presence:
            // Presence 来源：更新在线状态和 IM 群角色
            // v13: nickname 字段已删除，改用 ImUserCache.nickname
            // ⭐ v2.7.2 修复：改用 upsertMemberSelective，避免覆盖业务 API 已保存的 uid
            companion = GroupMembersCompanion(
              roomBareJid: Value(groupBareJid),
              memberJid: Value(memberBareJid),
              role: Value(member.affiliation), // 更新 IM 群角色
              isAnonymous: Value(member.isAnonymous),
              isOnline: const Value(true), // Presence 表示在线
              // Presence 来源不覆盖 uid, joinedAt, businessRole（保持现有值）
            );
            // ⭐ v2.7.2: 使用 upsertMemberSelective 而非 upsertMember
            // upsertMember 使用 InsertMode.replace 会覆盖整条记录，导致 uid 丢失
            // upsertMemberSelective 使用 DoUpdate 只更新指定字段，保留已有的 uid
            await _groupsDao.upsertMemberSelective(companion);
            imLog('📥 保存 Presence 成员: $memberBareJid (groupRole=${member.affiliation}, online)', tag: 'PersistenceQueue');
            break;
        }

      case UpdateGroupMyRole(roomBareJid: final rawRoomBareJid, :final myRole, :final myNickname):
        // 更新自己在群聊中的角色（收到 self-presence 时调用）
        final roomBareJid = JidHelper.normalizeBareJid(rawRoomBareJid);

        // 获取当前群信息，检查角色是否变化
        final currentGroup = await _groupsDao.getGroup(roomBareJid);
        final oldRole = GroupRole.fromString(currentGroup?.myRole);
        final newRole = GroupRole.fromString(myRole);

        // 🔍 调试：输出角色更新前的状态
        imLog(
          '🔍 UpdateGroupMyRole: room=$roomBareJid, '
          'oldRole=${currentGroup?.myRole}($oldRole), newRole=$myRole($newRole), '
          'currentIsJoined=${currentGroup?.isJoined}',
          tag: 'PersistenceQueue',
        );

        // 更新角色
        await _groupsDao.markGroupJoined(roomBareJid, myNickname, myRole);
        imLogSuccess('✅ 更新群角色完成: $roomBareJid, role=$myRole, nickname=$myNickname', tag: 'PersistenceQueue');

        // 确保会话条目存在（首次加入群时创建）
        // 使用 InsertOrIgnore，已存在则跳过
        await _conversationsDao.ensureExists(roomBareJid);
        imLog('📁 确保群会话存在: $roomBareJid', tag: 'PersistenceQueue');

        // TODO(hzy): 暂时禁用角色变更系统消息，后续根据产品需求决定是否启用
        // 如果角色变化，生成系统消息
        // if (currentGroup != null && oldRole != newRole) {
        //   final message = _createRoleChangeMessage(
        //     roomBareJid: roomBareJid,
        //     oldRole: oldRole,
        //     newRole: newRole,
        //   );
        //   if (message != null) {
        //     await _saveMessage(message);
        //     imLog('💬 生成角色变更系统消息: ${message.body}', tag: 'PersistenceQueue');
        //   }
        // }

      case DeleteGroupMember(roomBareJid: final rawRoomBareJid, memberBareJid: final rawMemberBareJid):
        // ⭐ 规范化 JID（与 SaveGroupMember 保持一致）
        // roomBareJid/memberBareJid 来自 action 参数，可能未规范化
        final roomBareJid = JidHelper.normalizeBareJid(rawRoomBareJid);
        final memberBareJid = JidHelper.normalizeBareJid(rawMemberBareJid);
        await _groupsDao.deleteMember(roomBareJid, memberBareJid);

      case SetGroupMemberOffline(roomBareJid: final rawRoomBareJid, memberBareJid: final rawMemberBareJid):
        // ⭐ Phase 27: 处理 Presence unavailable
        // 设置成员离线，如果是临时访客则软删除（保留历史记录）
        final roomBareJid = JidHelper.normalizeBareJid(rawRoomBareJid);
        final memberBareJid = JidHelper.normalizeBareJid(rawMemberBareJid);

        final affiliation = await _groupsDao.setMemberOffline(roomBareJid, memberBareJid);
        if (affiliation == 'none' || affiliation == null) {
          // v9 改进：临时访客使用软删除（标记 leftAt），保留历史消息昵称显示
          await _groupsDao.markMemberLeft(roomBareJid, memberBareJid);
          imLog('📤 临时访客退群(软删除): $memberBareJid (affiliation=none)', tag: 'PersistenceQueue');
        } else {
          // 永久成员（owner/admin/member）只设置离线
          imLog('📴 成员离线: $memberBareJid (affiliation=$affiliation)', tag: 'PersistenceQueue');
        }

      case DeleteGroup(roomBareJid: final rawRoomBareJid):
        // ⭐ 规范化 JID
        final roomBareJid = JidHelper.normalizeBareJid(rawRoomBareJid);
        await _groupsDao.deleteGroup(roomBareJid);

      case UpdateGroupSubject(roomBareJid: final rawRoomBareJid, :final subject):
        // 更新群主题（公告）
        final roomBareJid = JidHelper.normalizeBareJid(rawRoomBareJid);
        imLog('📝 更新群主题: jid=$roomBareJid, subject=$subject', tag: 'PersistenceQueue');
        await _groupsDao.updateSubject(roomBareJid, subject);

      case UpdateGroupMemberNickname(
        roomBareJid: final rawRoomBareJid,
        memberBareJid: final rawMemberBareJid,
        :final newNickname,
      ):
        // v19: 更新群成员昵称（MUC 昵称变更 presence）
        final roomBareJid = JidHelper.normalizeBareJid(rawRoomBareJid);
        final memberBareJid = JidHelper.normalizeBareJid(rawMemberBareJid);
        imLog('🏷️ 更新群成员昵称: room=$roomBareJid, member=$memberBareJid, nick=$newNickname',
            tag: 'PersistenceQueue');
        await _groupsDao.updateMemberNickname(roomBareJid, memberBareJid, newNickname);

      // ===== MUC 邀请相关 =====
      case SaveMucInvitation(:final invitation):
        // v19: 保存 MUC 邀请
        imLog('📨 保存 MUC 邀请: room=${invitation.roomBareJid}, from=${invitation.inviterJid}',
            tag: 'PersistenceQueue');
        await _mucInvitationsDao.upsert(
          roomBareJid: invitation.roomBareJid,
          inviterJid: invitation.inviterJid,
          reason: invitation.reason,
          password: invitation.password,
        );

      case DeleteMucInvitation(:final roomBareJid):
        // v19: 删除 MUC 邀请（接受或拒绝后）
        imLog('🗑️ 删除 MUC 邀请: room=$roomBareJid', tag: 'PersistenceQueue');
        await _mucInvitationsDao.deleteByRoomJid(roomBareJid);

      // ===== VCard 相关 =====
      case SaveVCard(:final vcard):
        // v19: 保存 VCard 信息
        imLog('📇 保存 VCard: jid=${vcard.bareJid}, nickname=${vcard.nickname}',
            tag: 'PersistenceQueue');
        await _vcardsDao.upsertVCard(
          bareJid: vcard.bareJid,
          nickname: vcard.nickname,
          fullName: vcard.fullName,
          avatar: vcard.avatarHash,
        );

      // ===== MAM 同步相关 =====
      case RecordOnlineStanzaId(conversationBareJid: final rawBareJid, :final stanzaId):
        // 记录在线接收的消息 stanzaId，用于 Gap Detection
        final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);
        await _syncMetaDao?.updateOnlineStanzaId(
          conversationBareJid,
          stanzaId,
          DateTime.now().toUtc(),
        );

      // ===== 批量操作 =====
      case BatchActions(:final actions):
        // 递归执行批量操作中的每个 action
        // 添加错误上下文，记录是哪个 action 失败
        for (var i = 0; i < actions.length; i++) {
          final batchAction = actions[i];
          try {
            await _executeAction(batchAction);
          } catch (e) {
            // 记录失败的具体 action，然后重新抛出
            imLogError('BatchActions[$i] 失败: $batchAction', tag: 'PersistenceQueue', error: e);
            rethrow;
          }
        }
    }
  }

  /// 保存消息（幂等）
  ///
  /// 先检查消息是否已存在，避免重复插入
  /// 返回 true 表示消息是新的并成功保存，false 表示消息已存在
  Future<bool> _saveMessage(ImMessage message) async {
    // Phase 6: 直接使用 insertMessage 的返回值（基于 stanzaId 去重）
    // - 返回 true: 消息是新插入的
    // - 返回 false: 消息已存在（通过 stanzaId 去重），只更新了状态
    final companion = MessageMapper.toCompanion(message);
    final isNewMessage = await _messagesDao.insertMessage(companion);

    if (isNewMessage) {
      imLogSuccess('保存消息 - ${message.id}', tag: 'PersistenceQueue');
    } else {
      imLogWarn('消息已存在，跳过 - ${message.id} (stanzaId: ${message.stanzaId})', tag: 'PersistenceQueue');
    }

    return isNewMessage;
  }

  /// 保存消息并增加未读数（原子操作）
  ///
  /// 解决 MAM 同步时未读数重复增加的问题：
  /// - 先检查消息是否已存在
  /// - 只有消息是新的（成功保存）时才增加未读数
  /// - 自己发送的消息不增加未读数
  Future<void> _saveMessageWithUnread(
    ImMessage message,
    String conversationBareJid,
  ) async {
    // 尝试保存消息，返回是否是新消息
    final isNewMessage = await _saveMessage(message);

    // 自己发送的消息不增加未读数
    if (message.isSentByMe) {
      imLog('📤 自己发送的消息，跳过增加未读数 - ${message.id}', tag: 'PersistenceQueue');
      return;
    }

    // 只有新消息才增加未读数
    if (isNewMessage) {
      final normalizedBareJid = JidHelper.normalizeBareJid(conversationBareJid);
      imLog('📝 新消息，增加未读数 - $normalizedBareJid', tag: 'PersistenceQueue');
      await _conversationsDao.incrementUnreadCount(normalizedBareJid);
    } else {
      imLogWarn('消息已存在，跳过增加未读数 - ${message.id}', tag: 'PersistenceQueue');
    }
  }

  /// 更新会话的最后消息预览（如果需要）
  ///
  /// 用于消息编辑/撤回后，同步更新会话列表显示的最后消息预览。
  /// 只有当被修改的消息是会话的最后一条消息时才更新。
  ///
  /// [messageId] 被修改的消息 ID
  Future<void> _updateConversationLastMessageIfNeeded(String messageId) async {
    try {
      // 1. 获取被修改的消息
      final message = await _messagesDao.getById(messageId);
      if (message == null) {
        imLogWarn('消息不存在，跳过更新会话: $messageId', tag: 'PersistenceQueue');
        return;
      }

      // 2. 计算 conversationBareJid
      // - 群聊: 找到 conference JID（fromJid 或 toJid 中包含 conference 的那个）
      // - 单聊: 使用对方的 JID（发送=toJid，接收=fromJid）
      final String rawBareJid;
      if (message.type == 'groupchat') {
        // 群聊消息：找到包含 conference 的 JID
        // - 自己发送：toJid 是群聊房间，fromJid 是自己
        // - 收到消息：fromJid 是群聊房间/昵称，toJid 可能为空或是房间
        // 🔧 修复：先检查 JID 是否为空，避免 ArgumentError
        final fromBareJid = message.fromJid.isNotEmpty
            ? JidHelper.toBareJid(message.fromJid)
            : '';
        final toBareJid = message.toJid.isNotEmpty
            ? JidHelper.toBareJid(message.toJid)
            : '';

        if (toBareJid.isNotEmpty && JidHelper.isGroupJid(toBareJid)) {
          rawBareJid = toBareJid;
        } else if (fromBareJid.isNotEmpty && JidHelper.isGroupJid(fromBareJid)) {
          rawBareJid = fromBareJid;
        } else if (toBareJid.isNotEmpty) {
          rawBareJid = toBareJid;
        } else {
          rawBareJid = fromBareJid;
        }
      } else {
        rawBareJid = message.isSentByMe
            ? JidHelper.toBareJid(message.toJid)
            : JidHelper.toBareJid(message.fromJid);
      }
      final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);

      // 3. 获取该会话的最后一条消息
      final lastMessage = await _messagesDao.getLastMessage(conversationBareJid);
      if (lastMessage == null) {
        imLogWarn('会话无消息，跳过更新: $conversationBareJid', tag: 'PersistenceQueue');
        return;
      }

      // 4. 只有当被修改的消息是最后一条消息时才更新
      if (lastMessage.id != messageId) {
        imLog('ℹ️ 被修改的消息不是最后一条，跳过更新 (被修改=$messageId, 最后=${lastMessage.id})', tag: 'PersistenceQueue');
        return;
      }

      // 5. 计算显示文本（考虑撤回状态）
      final String displayBody;
      if (lastMessage.isRetracted) {
        displayBody = lastMessage.isSentByMe ? '你撤回了一条消息' : '对方撤回了一条消息';
      } else {
        displayBody = lastMessage.body;
      }

      // 6. 更新会话的最后消息预览
      // force=true：撤回/编辑后 body 变了但 timestamp 不变，需要强制更新
      imLogSuccess('更新会话最后消息预览: $conversationBareJid', tag: 'PersistenceQueue');
      await _conversationsDao.updateLastMessage(
        conversationBareJid,
        displayBody,
        lastMessage.timestamp,
        force: true,
      );
    } catch (e, stack) {
      // 更新失败不应影响主流程，只记录日志
      imLogError('更新会话最后消息预览失败', tag: 'PersistenceQueue', error: e, stackTrace: stack);
    }
  }

  /// 删除消息后更新会话的最后消息预览
  ///
  /// 🔧 P0 修复：删除消息后需要同步更新会话列表显示的最后消息预览。
  ///
  /// 与 [_updateConversationLastMessageIfNeeded] 的区别：
  /// - 必须在删除前调用（删除后消息不存在了）
  /// - 需要查询"下一条"消息作为新的 lastMessage
  ///
  /// [messageId] 即将被删除的消息 ID
  Future<void> _updateConversationLastMessageAfterDelete(String messageId) async {
    try {
      // 1. 获取即将被删除的消息（必须在删除前获取）
      final message = await _messagesDao.getById(messageId);
      if (message == null) {
        imLogWarn('消息不存在，跳过更新会话: $messageId', tag: 'PersistenceQueue');
        return;
      }

      // 2. 计算 conversationBareJid
      // - 群聊: 找到 conference JID（fromJid 或 toJid 中包含 conference 的那个）
      // - 单聊: 使用对方的 JID（发送=toJid，接收=fromJid）
      final String rawBareJid;
      if (message.type == 'groupchat') {
        // 群聊消息：找到包含 conference 的 JID
        // 🔧 修复：先检查 JID 是否为空，避免 ArgumentError
        final fromBareJid = message.fromJid.isNotEmpty
            ? JidHelper.toBareJid(message.fromJid)
            : '';
        final toBareJid = message.toJid.isNotEmpty
            ? JidHelper.toBareJid(message.toJid)
            : '';

        if (toBareJid.isNotEmpty && JidHelper.isGroupJid(toBareJid)) {
          rawBareJid = toBareJid;
        } else if (fromBareJid.isNotEmpty && JidHelper.isGroupJid(fromBareJid)) {
          rawBareJid = fromBareJid;
        } else if (toBareJid.isNotEmpty) {
          rawBareJid = toBareJid;
        } else {
          rawBareJid = fromBareJid;
        }
      } else {
        rawBareJid = message.isSentByMe
            ? JidHelper.toBareJid(message.toJid)
            : JidHelper.toBareJid(message.fromJid);
      }
      final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);

      // 3. 获取该会话的最后一条消息
      final lastMessage = await _messagesDao.getLastMessage(conversationBareJid);
      if (lastMessage == null) {
        imLogWarn('会话无消息，跳过更新: $conversationBareJid', tag: 'PersistenceQueue');
        return;
      }

      // 4. 只有当被删除的消息是最后一条消息时才需要更新
      if (lastMessage.id != messageId) {
        imLog('ℹ️ 被删除的消息不是最后一条，跳过更新 (被删除=$messageId, 最后=${lastMessage.id})', tag: 'PersistenceQueue');
        return;
      }

      // 5. 查询新的最后一条消息（排除即将被删除的消息）
      final newLastMessage = await _messagesDao.getSecondLastMessage(conversationBareJid, messageId);

      if (newLastMessage == null) {
        // 删除后会话将没有消息，清空 lastMessage
        imLogSuccess('删除后会话无消息，清空最后消息预览: $conversationBareJid', tag: 'PersistenceQueue');
        await _conversationsDao.updateLastMessage(conversationBareJid, '', 0, force: true);
      } else {
        // 6. 计算显示文本（考虑撤回状态）
        final String displayBody;
        if (newLastMessage.isRetracted) {
          displayBody = newLastMessage.isSentByMe ? '你撤回了一条消息' : '对方撤回了一条消息';
        } else {
          displayBody = newLastMessage.body;
        }

        // 7. 更新会话的最后消息预览（force=true 跳过时间戳比较，因为需要用更旧的消息更新）
        imLogSuccess('删除后更新会话最后消息预览: $conversationBareJid', tag: 'PersistenceQueue');
        await _conversationsDao.updateLastMessage(
          conversationBareJid,
          displayBody,
          newLastMessage.timestamp,
          force: true,
        );
      }
    } catch (e, stack) {
      // 更新失败不应影响主流程，只记录日志
      imLogError('删除后更新会话最后消息预览失败', tag: 'PersistenceQueue', error: e, stackTrace: stack);
    }
  }

  /// 准备关闭：过滤队列，只保留关键操作
  ///
  /// 🔧 Phase R24: 优雅关闭 - 两阶段关闭的第一阶段
  ///
  /// 作用：
  /// 1. 进入关闭模式，后续 enqueueAsync 只接受关键操作
  /// 2. 过滤当前队列，丢弃可恢复操作
  /// 3. 快速处理剩余的关键操作
  ///
  /// 使用场景：
  /// - 用户登出
  /// - 用户切换
  /// - 应用退出前
  ///
  /// 数据保证：
  /// - 关键操作（用户发送、本地操作）完整写入
  /// - 可恢复操作（接收消息、状态更新）通过 MAM 或重连恢复
  Future<void> prepareShutdown() async {
    if (_isShuttingDown) return; // 避免重复调用

    _isShuttingDown = true;
    imLog('进入关闭模式，开始过滤队列', tag: 'PersistenceQueue');

    // 等待当前处理完成
    if (_processingCompleter != null) {
      await _processingCompleter!.future;
    }

    // 过滤队列：只保留关键操作
    final originalCount = _queue.length;
    final criticalActions = _queue.where((action) => action.isCritical).toList();
    final droppedCount = originalCount - criticalActions.length;

    _queue.clear();
    _queue.addAll(criticalActions);

    imLogSuccess(
      '关闭准备完成：保留 ${criticalActions.length} 个关键操作，'
      '丢弃 $droppedCount 个可恢复操作',
      tag: 'PersistenceQueue',
    );

    // 发送统计事件
    if (droppedCount > 0 || criticalActions.isNotEmpty) {
      _eventBus?.emit(
        SystemError(
          source: 'PersistenceQueue.shutdown',
          error: Exception(
            '关闭准备：$droppedCount 个可恢复操作被丢弃，'
            '${criticalActions.length} 个关键操作将写入'
            '（droppedCount=$droppedCount, criticalCount=${criticalActions.length}）',
          ),
          severity: ErrorSeverity.info,
          recoverable: true,
        ),
      );
    }

    // 快速处理关键操作（最多等待 5 秒）
    if (_queue.isNotEmpty) {
      imLog('快速处理 ${_queue.length} 个关键操作', tag: 'PersistenceQueue');
      await _processQueue().timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          imLogWarn(
            '关键操作处理超时，剩余 ${_queue.length} 个操作未完成',
            tag: 'PersistenceQueue',
          );
        },
      );
    }
  }

  /// 等待队列处理完成
  ///
  /// 用于测试和关闭应用时确保所有操作已完成
  Future<void> flush() async {
    // 等待当前处理完成
    if (_processingCompleter != null) {
      await _processingCompleter!.future;
    }

    // 如果还有待处理的操作，触发处理
    if (_queue.isNotEmpty) {
      await _processQueue();
    }
  }

  /// 获取待处理操作数量
  int get pendingCount => _queue.length;

  /// 清空队列（不执行任何操作）
  ///
  /// 用于快速断开时丢弃队列中的操作。
  /// 丢失的数据可以通过重连后 MAM 恢复。
  void clear() {
    final count = _queue.length;
    if (count > 0) {
      _queue.clear();
      imLog('🗑️ 清空队列，丢弃 $count 个操作', tag: 'PersistenceQueue');
    }

    // 唤醒等待入队的调用方
    if (_spaceAvailable != null && !_spaceAvailable!.isCompleted) {
      _spaceAvailable!.complete();
      _spaceAvailable = null;
    }
  }

  /// 数据库是否可用
  bool get isDatabaseAvailable => _isDatabaseAvailable;

  /// 重置数据库可用状态
  ///
  /// 当数据库重新打开时调用此方法，恢复队列功能。
  /// 通常在以下场景调用：
  /// - ImModuleManager.initialize(): 数据库初始化完成
  /// - 重连成功：连接恢复后数据库可用
  /// - 用户切换：新用户数据库初始化完成
  ///
  /// 🔧 Phase R24: 自动恢复机制，解决数据库不可用后无法恢复的问题
  void resetDatabaseAvailability() {
    if (!_isDatabaseAvailable) {
      _isDatabaseAvailable = true;
      imLogSuccess(
        '✅ 数据库可用状态已恢复，持久化队列可以继续工作',
        tag: 'PersistenceQueue',
      );

      // 发送恢复事件（可选，用于监控）
      _eventBus?.emit(
        SystemError(
          source: 'PersistenceQueue.database',
          error: Exception('数据库已恢复可用状态（recovered=true）'),
          severity: ErrorSeverity.info,
          recoverable: true,
        ),
      );
    } else {
      imLog('数据库状态正常，无需重置', tag: 'PersistenceQueue');
    }
  }

  /// 释放资源
  ///
  /// Phase R19: 确保所有 Completer 被正确完成，防止调用方永久阻塞
  void dispose() {
    imLog('释放资源...', tag: 'PersistenceQueue');

    // 🔧 Phase R24: 重置状态标志，阻止新操作入队
    _isDatabaseAvailable = false;
    _isShuttingDown = false;

    // 清空待处理队列
    _queue.clear();

    // 完成 _spaceAvailable，唤醒等待入队的调用方
    if (_spaceAvailable != null && !_spaceAvailable!.isCompleted) {
      _spaceAvailable!.complete();
      _spaceAvailable = null;
    }

    // 注意：_processingCompleter 由 _processQueue 自己管理，不需要手动完成
    // 当数据库不可用时，_processQueue 会快速退出并 complete

    imLogSuccess('资源已释放', tag: 'PersistenceQueue');
  }

  /// 检测是否为数据库关闭错误
  ///
  /// 匹配常见的数据库关闭错误消息：
  /// - "Can't re-open a database after closing it"
  /// - "after closing"
  /// - "database is closed"
  /// - "数据库未初始化"
  bool _isDatabaseClosedError(String errorStr) {
    return errorStr.contains('re-open') ||
        errorStr.contains('after closing') ||
        errorStr.contains('database is closed') ||
        errorStr.contains('数据库未初始化') ||
        errorStr.contains('not initialized');
  }

  // TODO(hzy): 暂时禁用角色变更系统消息，当前业务不关心此功能
  // 后续如需启用，取消以下注释即可
  //
  // /// 创建角色变更系统消息
  // ///
  // /// 根据角色变化生成对应的提示消息，返回 null 表示无需生成消息
  // ///
  // /// ⭐ Phase 27: 如果 oldRole 是 unknown，不生成消息（首次设置角色，非真正变更）
  // ImMessage? _createRoleChangeMessage({
  //   required String roomBareJid,
  //   required GroupRole oldRole,
  //   required GroupRole newRole,
  // }) {
  //   // ⭐ 如果旧角色是 unknown（未设置），这是首次获取角色，不是角色变更
  //   if (oldRole.isUnknown) {
  //     imLog(
  //       '⏭️ 跳过角色变更消息：oldRole=unknown（首次设置）, newRole=$newRole',
  //       tag: 'PersistenceQueue',
  //     );
  //     return null;
  //   }
  //
  //   String? messageBody;
  //
  //   // 根据角色变化生成不同的消息
  //   if (oldRole == GroupRole.visitor && newRole == GroupRole.member) {
  //     messageBody = '您已被批准为群成员';
  //   } else if (oldRole == GroupRole.member && newRole == GroupRole.admin) {
  //     messageBody = '您已被设为管理员';
  //   } else if (oldRole == GroupRole.admin && newRole == GroupRole.owner) {
  //     messageBody = '您已成为群主';
  //   } else if (oldRole == GroupRole.member && newRole == GroupRole.owner) {
  //     messageBody = '您已成为群主';
  //   } else if (oldRole == GroupRole.admin && newRole == GroupRole.member) {
  //     messageBody = '您的管理员身份已被撤销';
  //   } else if (oldRole == GroupRole.owner && newRole == GroupRole.admin) {
  //     messageBody = '群主已转让，您已成为管理员';
  //   } else if (oldRole == GroupRole.owner && newRole == GroupRole.member) {
  //     messageBody = '群主已转让，您已成为普通成员';
  //   } else if (newRole == GroupRole.visitor) {
  //     messageBody = '您已成为访客，无法发言';
  //   }
  //
  //   if (messageBody == null) return null;
  //
  //   return ImMessage(
  //     id: _uuid.v4(),
  //     fromJid: roomBareJid,
  //     toJid: roomBareJid,
  //     body: messageBody,
  //     timestamp: DateTime.now(),
  //     type: 'groupchat',
  //     contentType: MessageContentType.system,
  //     status: MessageStatus.sent,
  //   );
  // }

  /// 丰富回复消息的引用信息
  ///
  /// Phase R19: 解决接收方看不到引用样式的问题
  ///
  /// XEP-0461 只传输 replyToId（被引用消息的 ID），不传输内容。
  /// 接收方需要从本地数据库查找原消息，填充 replyToBody 和 replyToSenderName。
  ///
  /// 返回：丰富后的消息（如果需要），或原消息（如果不需要丰富）
  Future<ImMessage> _enrichReplyInfoIfNeeded(ImMessage message) async {
    // 不是回复消息，直接返回
    if (message.reply == null) return message;

    // 已经有引用内容，不需要丰富（发送方本地的消息）
    if (message.reply!.replyToBody != null &&
        message.reply!.replyToBody!.isNotEmpty) {
      return message;
    }

    // 从数据库查找原消息
    final originalMessage = await _messagesDao.getById(message.reply!.replyToId);
    if (originalMessage == null) {
      imLogWarn(
        '引用的原消息不存在: ${message.reply!.replyToId}',
        tag: 'PersistenceQueue',
      );
      return message;
    }

    // 构建丰富后的回复信息
    // 发送者名称：优先用昵称，否则用 JID 的 localpart
    final senderName = originalMessage.senderNickname ??
        JidHelper.parseJid(originalMessage.fromJid).jidLocalpart ??
        originalMessage.fromJid;

    // 🔧 修复：根据消息类型生成友好的预览文本，而不是直接使用原始 body
    final replyBody = _getReplyPreviewBody(originalMessage);

    final enrichedReplyInfo = MessageReplyInfo(
      replyToId: message.reply!.replyToId,
      replyToJid: message.reply!.replyToJid ?? originalMessage.fromJid,
      replyToBody: replyBody,
      replyToSenderName: senderName,
    );

    // 返回带有丰富回复信息的新消息
    return message.copyWith(reply: enrichedReplyInfo);
  }

  /// 根据消息类型生成回复预览文本
  ///
  /// 对于媒体消息返回友好的描述（如 [图片]），而不是原始 URL
  /// 接受 Drift 生成的 Message 类型（数据库模型）
  String _getReplyPreviewBody(Message message) {
    // 撤回消息
    if (message.isRetracted) {
      return message.isSentByMe ? '你撤回了一条消息' : '对方撤回了一条消息';
    }

    // 根据内容类型返回友好描述
    // contentType 在数据库中是 String 类型
    switch (message.contentType) {
      case 'image':
        return '[图片]';
      case 'file':
        return '[文件]';
      case 'audio':
        return '[语音]';
      case 'video':
        return '[视频]';
      case 'system':
        return '[系统消息]';
      case 'text':
      default:
        // 文本消息：截断长文本
        // 🔧 修复：转换为纯文本，避免暴露 @提及中的 bareJid
        // 原始消息格式如 @[张三](user1@server) 需要转换为 @张三
        final body = ImMessageFormatParser.getPlainText(message.body);
        if (body.length > 100) {
          return '${body.substring(0, 100)}...';
        }
        return body;
    }
  }
}
