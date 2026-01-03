/// 数据同步协调器
///
/// 职责：
/// - 协调连接成功后的数据同步流程
/// - 管理 Roster、Bookmarks、MAM 的同步顺序
/// - 提供同步状态供 UI 展示
///
/// 架构位置：
/// ```
/// session_start → DataSyncCoordinator.startSync()
///                        ↓
///         ┌──────────────┼──────────────┐
///         ↓              ↓              ↓
///     Roster         Bookmarks        MAM
///     Request        Request       (per conversation)
///         ↓              ↓              ↓
///     IQProcessor    IQProcessor    Messages
///         ↓              ↓              ↓
///     Contacts DB    Groups DB     Messages DB
/// ```
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/core/im_metrics.dart';
import 'package:drift/drift.dart' show Value;
import 'package:arise_edx/features/im_v2/data/database/app_database.dart' show Conversation, Group, GroupsCompanion, ImUserCacheCompanion;
import 'package:arise_edx/features/im_v2/data/database/daos/im_roster_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/conversation_sync_meta_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/groups_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/im_user_cache_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/retracted_originals_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/messages_dao.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:whixp/whixp.dart' show BookmarksManager, ConferenceBookmark;
import 'package:arise_edx/shared/domain/repositories/class_repository.dart';
import 'send_coordinator.dart';
import 'mam_sync_manager.dart';
import '../mappers/message_mapper.dart';

/// 同步状态
enum SyncStatus {
  idle,
  syncing,
  completed,
  failed,
}

/// 同步进度
class SyncProgress {
  final SyncStatus status;
  final String? currentStep;
  final int completedSteps;
  final int totalSteps;
  final String? errorMessage;

  const SyncProgress({
    this.status = SyncStatus.idle,
    this.currentStep,
    this.completedSteps = 0,
    this.totalSteps = 3,
    this.errorMessage,
  });

  SyncProgress copyWith({
    SyncStatus? status,
    String? currentStep,
    int? completedSteps,
    int? totalSteps,
    String? errorMessage,
  }) {
    return SyncProgress(
      status: status ?? this.status,
      currentStep: currentStep ?? this.currentStep,
      completedSteps: completedSteps ?? this.completedSteps,
      totalSteps: totalSteps ?? this.totalSteps,
      errorMessage: errorMessage,
    );
  }

  bool get isCompleted => status == SyncStatus.completed;
  bool get isSyncing => status == SyncStatus.syncing;
  double get progress => totalSteps > 0 ? completedSteps / totalSteps : 0;
}

/// 数据同步协调器
class DataSyncCoordinator {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final ImRosterDao _imRosterDao;
  final ConversationsDao _conversationsDao;
  final ConversationSyncMetaDao _syncMetaDao;
  final GroupsDao _groupsDao;
  // v7: 用户缓存 DAO（必需）
  final ImUserCacheDao _imUserCacheDao;
  final ImConfig _config;

  /// 用于等待数据库写入完成的回调
  /// 由外部注入，通常是 ReceiveCoordinator.flush
  final Future<void> Function()? _flushCallback;

  /// 当前用户 JID（用于加入 MUC 房间时作为昵称）
  final String? _currentUserBareJid;

  /// Phase 24: 撤回消息原文 DAO（用于定期清理过期记录）
  final RetractedOriginalsDao? _retractedOriginalsDao;

  /// v2.8: 消息 DAO（用于查询失败消息进行自动重试）
  final MessagesDao? _messagesDao;

  /// MAM 完整性同步管理器
  ///
  /// 负责实现时间片隔离的 MAM 同步
  /// 如果为 null，则使用旧的简单同步逻辑
  final MamSyncManager? _mamSyncManager;

  /// Phase 5: 初始化性能收集器
  final InitPerformanceCollector? _perfCollector;

  /// 班级 JID 获取器
  ///
  /// 从业务 API (/api/v1/classes) 获取当前用户的班级列表
  /// 返回班级的 classId、classBareJid 和 name
  ///
  /// 用途：
  /// 1. 补全 Bookmarks 可能缺失的班级群聊
  /// 2. 建立 classId ↔ classBareJid 映射，用于后续调用成员 API
  ///
  /// v11: classId 改为 int 类型，与业务系统保持一致
  final Future<List<({int classId, String classBareJid, String name})>> Function()? _classJidsFetcher;

  /// 班级成员获取器
  ///
  /// 从业务 API (/api/v1/classes/{classId}/members) 获取班级成员列表
  /// 返回所有成员信息（包含 bareJid, nickname, avatar, role）
  ///
  /// v11: classId 参数改为 int 类型，与业务系统保持一致
  final Future<List<({String memberBareJid, int uid, String nickname, String? avatar, String role})>> Function(int classId)? _classMembersFetcher;

  /// v2.7: 班级信息仓库
  ///
  /// 用于发现新 classId 时检查缓存并触发刷新
  final ClassRepository? _classRepository;

  /// v2.7: 用户信息服务
  ///
  /// 用于批量获取单聊用户信息
  final Future<void> Function(List<String> bareJids)? _batchEnsureUsersInfo;

  /// 同步进度流
  final _progressController = StreamController<SyncProgress>.broadcast();
  Stream<SyncProgress> get progressStream => _progressController.stream;

  SyncProgress _currentProgress = const SyncProgress();
  SyncProgress get currentProgress => _currentProgress;

  /// Phase 6: 是否已被 dispose
  ///
  /// 用于后台任务检查，避免访问已释放的资源
  bool _isDisposed = false;

  /// 后台同步任务 Future
  ///
  /// Phase R9: 用于 dispose 时等待任务完成
  Future<void>? _backgroundSyncFuture;

  /// 会话列表缓存
  ///
  /// Phase R9: 避免同步周期内多次查询数据库
  /// 在 _runBackgroundSync 开始时加载，同步结束时清空
  List<Conversation>? _conversationsCache;

  DataSyncCoordinator({
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
    required ImRosterDao imRosterDao,
    required ConversationsDao conversationsDao,
    required ConversationSyncMetaDao syncMetaDao,
    required GroupsDao groupsDao,
    required ImConfig config,
    // v7: ImUserCacheDao 必需
    required ImUserCacheDao imUserCacheDao,
    Future<void> Function()? flushCallback,
    String? currentUserBareJid,
    RetractedOriginalsDao? retractedOriginalsDao,
    // v2.8: 消息 DAO（用于自动重试失败消息）
    MessagesDao? messagesDao,
    MamSyncManager? mamSyncManager,
    InitPerformanceCollector? perfCollector,
    // v11: classId 改为 int 类型
    Future<List<({int classId, String classBareJid, String name})>> Function()? classJidsFetcher,
    Future<List<({String memberBareJid, int uid, String nickname, String? avatar, String role})>> Function(int classId)? classMembersFetcher,
    // v2.7: 班级信息仓库（用于缓存检查和刷新）
    ClassRepository? classRepository,
    // v2.7: 批量获取用户信息（用于单聊用户信息同步）
    Future<void> Function(List<String> bareJids)? batchEnsureUsersInfo,
  })  : _sendCoordinator = sendCoordinator,
        _eventBus = eventBus,
        _imRosterDao = imRosterDao,
        _conversationsDao = conversationsDao,
        _syncMetaDao = syncMetaDao,
        _groupsDao = groupsDao,
        _imUserCacheDao = imUserCacheDao,
        _config = config,
        _flushCallback = flushCallback,
        _currentUserBareJid = currentUserBareJid,
        _retractedOriginalsDao = retractedOriginalsDao,
        _messagesDao = messagesDao,
        _mamSyncManager = mamSyncManager,
        _perfCollector = perfCollector,
        _classJidsFetcher = classJidsFetcher,
        _classMembersFetcher = classMembersFetcher,
        _classRepository = classRepository,
        _batchEnsureUsersInfo = batchEnsureUsersInfo;

  /// 首屏优先会话数量
  static const int _firstScreenLimit = 10;

  /// 停止当前同步
  ///
  /// 断开连接时调用，停止所有后台任务
  /// 与 dispose() 不同，stopSync() 不会关闭 StreamController
  /// 这样重新连接时可以继续使用
  ///
  /// Phase R10: 解决"断开连接后仍有请求"的问题
  /// 🔧 P1 修复：改为 async，等待后台任务完成后再返回
  Future<void> stopSync() async {
    if (_isDisposed) {
      imLog('已停止，无需再次停止', tag: 'DataSync');
      return;
    }

    imLog('🛑 停止后台同步...', tag: 'DataSync');
    _isDisposed = true;

    // 🔧 P1 修复：等待后台同步任务完成，避免断开后仍有请求
    final bgFuture = _backgroundSyncFuture;
    if (bgFuture != null) {
      imLog('   等待后台任务完成...', tag: 'DataSync');
      try {
        await bgFuture;
      } catch (e) {
        // 忽略错误，后台任务可能因为 _isDisposed 提前退出
        imLogWarn('   后台任务已中断: $e', tag: 'DataSync');
      }
    }

    // 清理缓存
    _conversationsCache = null;
    _processedConversationJids.clear();

    // 重置进度状态
    _updateProgress(const SyncProgress(
      status: SyncStatus.idle,
      currentStep: null,
      completedSteps: 0,
    ));

    imLogSuccess('后台同步已停止', tag: 'DataSync');
  }

  /// 已处理的会话 JID（用于去重）
  final Set<String> _processedConversationJids = {};

  /// 开始数据同步
  ///
  /// 新架构：首屏优先 + 渐进刷新
  ///
  /// 1. 立即返回（不阻塞启动）
  /// 2. 首屏优先：置顶 + 最近 N 条会话优先拉取 MAM
  /// 3. 后台并行：Roster + Bookmarks 同步
  /// 4. 新老合并：发现新会话后与历史会话合并排序，分批拉取 MAM
  ///
  /// 核心理念：连接成功 = 启动成功，用户首屏可见会话优先刷新
  Future<void> startSync() async {
    if (_currentProgress.isSyncing) {
      imLogWarn('同步已在进行中', tag: 'DataSync');
      return;
    }

    imLog('🚀 启动后台同步（首屏优先模式）...', tag: 'DataSync');

    // 重置状态（允许从 stopSync 后重新启动）
    _isDisposed = false;
    _processedConversationJids.clear();

    _updateProgress(const SyncProgress(
      status: SyncStatus.syncing,
      currentStep: '首屏刷新',
      completedSteps: 0,
      totalSteps: 3,
    ));

    // 标记初始化成功（连接成功 = 启动成功）
    _perfCollector?.endInit(success: true);

    // 发送同步开始事件（UI 可以显示本地数据）
    _eventBus.emit(DataSyncCompleted(mamPending: true));

    // 后台清理过期撤回原文
    _cleanupExpiredRetractedOriginals();

    // 全部后台执行，不阻塞 startSync 返回
    _runBackgroundSync();
  }

  /// 同步特定班级群的成员
  ///
  /// 用于新加入班级群时立即同步成员信息：
  /// 1. 调用业务 API 获取班级成员
  /// 2. 保存成员到 GroupMembers 表
  /// 3. 保存用户信息到 ImUserCache 表
  /// 4. 更新群组的 memberSyncTime
  ///
  /// [roomBareJid] 群组的 bareJid
  /// [classId] 班级 ID（v11: int 类型）
  ///
  /// 返回同步的成员数量，失败返回 0
  Future<int> syncClassGroupMembers(String roomBareJid, int classId) async {
    final membersFetcher = _classMembersFetcher;
    if (membersFetcher == null) {
      imLogWarn('👥 未配置 classMembersFetcher，无法同步班级群成员', tag: 'DataSync');
      return 0;
    }

    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    imLog('👥 同步班级群成员: $normalizedRoomJid (classId=$classId)', tag: 'DataSync');

    try {
      // 1. 调用业务 API 获取成员
      final members = await membersFetcher(classId);

      if (members.isEmpty) {
        imLog('👥 班级群成员列表为空: $normalizedRoomJid', tag: 'DataSync');
        return 0;
      }

      // 2. 保存成员到 GroupMembers 表 + ImUserCache 表
      await _saveGroupMembers(normalizedRoomJid, members);

      // 3. 更新群组的 memberSyncTime
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      await _groupsDao.updateMemberSyncTime(normalizedRoomJid, now);

      imLogSuccess('👥 班级群成员同步完成: $normalizedRoomJid (${members.length} 个成员)', tag: 'DataSync');
      return members.length;
    } catch (e) {
      imLogWarn('👥 班级群成员同步失败: $normalizedRoomJid - $e', tag: 'DataSync');
      return 0;
    }
  }

  /// 后台执行完整同步流程
  ///
  /// 流程：
  /// 1. 首屏会话优先拉取 MAM（置顶 + 最近 N 条）
  /// 2. 同时启动 Roster + Bookmarks 同步
  /// 3. 发现新会话后与剩余历史会话合并，分批拉取 MAM
  void _runBackgroundSync() {
    imLog('🔄 _runBackgroundSync 开始，_isDisposed=$_isDisposed', tag: 'DataSync');
    _backgroundSyncFuture = Future(() async {
      imLog('🔄 Future 开始执行，_isDisposed=$_isDisposed', tag: 'DataSync');
      if (_isDisposed) {
        imLogWarn('🔄 _isDisposed=true，提前返回', tag: 'DataSync');
        return;
      }

      try {
        // === 阶段 1: 首屏优先 ===
        imLog('📱 阶段1: 首屏会话优先刷新...', tag: 'DataSync');
        _perfCollector?.startPhase(InitPhase.mamSync);

        final firstScreenJids = await _getFirstScreenConversationJids();
        if (firstScreenJids.isNotEmpty) {
          imLog('📱 首屏会话: ${firstScreenJids.length} 个', tag: 'DataSync');
          await _fetchMamForConversations(firstScreenJids, priority: true);
          _processedConversationJids.addAll(firstScreenJids);
        }

        if (_isDisposed) return;

        // === 阶段 2: 后台同步 Roster + Bookmarks（与剩余 MAM 并行） ===
        imLog('🔄 阶段2: 后台同步 Roster + Bookmarks...', tag: 'DataSync');
        _updateProgress(_currentProgress.copyWith(
          currentStep: 'Roster + Bookmarks',
          completedSteps: 1,
        ));

        _perfCollector?.startPhase(InitPhase.rosterSync);
        _perfCollector?.startPhase(InitPhase.bookmarksSync);

        // 并行执行：Roster + Bookmarks + 剩余历史会话 MAM
        final newConversationJids = <String>{};

        await Future.wait([
          // Roster 同步（不等待事件，直接发请求）
          _syncRosterQuick().then((newJids) {
            _perfCollector?.endPhase(InitPhase.rosterSync);
            newConversationJids.addAll(newJids);
          }),
          // Bookmarks 同步 + 加入群聊
          _syncBookmarksQuick().then((newJids) {
            _perfCollector?.endPhase(InitPhase.bookmarksSync);
            newConversationJids.addAll(newJids);
          }),
          // 同时拉取剩余历史会话的 MAM
          _fetchRemainingHistoricalMam(),
        ]);

        if (_isDisposed) return;

        // === 阶段 3: 新会话 MAM ===
        // 过滤掉已处理的会话
        final trulyNewJids = newConversationJids
            .where((jid) => !_processedConversationJids.contains(jid))
            .toList();

        if (trulyNewJids.isNotEmpty) {
          imLog('🆕 阶段3: 发现 ${trulyNewJids.length} 个新会话，拉取 MAM...', tag: 'DataSync');
          await _fetchMamForConversations(trulyNewJids, priority: false);
        }

        _perfCollector?.endPhase(InitPhase.mamSync);

        // === 阶段 4: 后台同步班级群成员 ===
        // 不阻塞主流程，异步执行
        _syncGroupMembersBackground();

        // === 阶段 5: 自动重试失败消息 ===
        // v2.8: 连接恢复后自动重发之前发送失败的消息
        _retryFailedMessagesBackground();

        // 完成
        _updateProgress(_currentProgress.copyWith(
          status: SyncStatus.completed,
          currentStep: null,
          completedSteps: 3,
        ));

        imLogSuccess('✅ 后台同步全部完成', tag: 'DataSync');
        _eventBus.emit(DataSyncCompleted(mamPending: false));

      } catch (e, stack) {
        if (_isDisposed) return;

        imLogError('后台同步失败', tag: 'DataSync', error: e, stackTrace: stack);
        _updateProgress(_currentProgress.copyWith(
          status: SyncStatus.failed,
          errorMessage: e.toString(),
        ));

        _eventBus.emit(SystemError(
          source: 'DataSyncCoordinator',
          error: e,
          stackTrace: stack,
          severity: ErrorSeverity.warning,
          recoverable: true,
        ));
      } finally {
        // Phase R9: 同步结束，清空会话缓存
        _clearConversationsCache();
      }
    });
  }

  /// 获取首屏会话 JID 列表
  ///
  /// 优先级：置顶会话 > 最近消息的会话
  /// 限制：最多 [_firstScreenLimit] 个
  Future<List<String>> _getFirstScreenConversationJids() async {
    imLog('📱 _getFirstScreenConversationJids 开始', tag: 'DataSync');
    try {
      final conversations = await _getConversationsCached();
      imLog('🔍 数据库查询到 ${conversations.length} 个会话', tag: 'DataSync');
      if (conversations.isEmpty) {
        imLog('⚠️ 数据库没有会话，跳过首屏 MAM 同步', tag: 'DataSync');
        return [];
      }

      // 按优先级排序：置顶优先，然后按最后消息时间
      final sorted = conversations.toList()
        ..sort((a, b) {
          // 置顶优先
          if (a.isPinned && !b.isPinned) return -1;
          if (!a.isPinned && b.isPinned) return 1;
          // 然后按时间倒序（lastMessageTimestamp 是 int）
          return b.lastMessageTimestamp.compareTo(a.lastMessageTimestamp);
        });

      return sorted
          .take(_firstScreenLimit)
          .map((c) => c.bareJid)
          .toList();
    } catch (e) {
      imLogWarn('获取首屏会话失败: $e', tag: 'DataSync');
      return [];
    }
  }

  /// 快速 Roster 同步（事件驱动）
  ///
  /// 返回新发现的联系人 JID 列表（与本地去重后）
  ///
  /// 流程：
  /// 1. 发送 Roster 请求
  /// 2. 等待 RosterSyncCompleted 事件（由 IQProcessor 发送）
  /// 3. 查询数据库获取联系人列表
  Future<Set<String>> _syncRosterQuick() async {
    imLog('📥 请求 Roster...', tag: 'DataSync');

    // Phase R19: 使用 try-finally 确保 subscription 被取消
    final completer = Completer<void>();
    StreamSubscription<RosterSyncCompleted>? subscription;

    try {
      // 先订阅事件，再发送请求，避免竞态
      subscription = _eventBus.on<RosterSyncCompleted>().listen((event) {
        imLog('📥 收到 RosterSyncCompleted (${event.contactCount} 个联系人)', tag: 'DataSync');
        if (!completer.isCompleted) {
          completer.complete();
        }
      });

      // 发送请求
      await _sendCoordinator.requestRoster();

      // 等待事件（带超时保护）
      await completer.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          imLogWarn('Roster 同步超时', tag: 'DataSync');
        },
      );

      // 等待数据库写入完成
      await _flushCallback?.call();

      // 获取所有好友关系，与已处理列表去重
      final rosters = await _imRosterDao.getAll();
      final newJids = <String>{};

      for (final roster in rosters) {
        if (!_processedConversationJids.contains(roster.bareJid)) {
          newJids.add(roster.bareJid);
        }
      }

      imLogSuccess('Roster 完成: ${rosters.length} 个联系人，${newJids.length} 个新', tag: 'DataSync');
      return newJids;
    } catch (e) {
      imLogWarn('Roster 同步失败: $e', tag: 'DataSync');
      return {};
    } finally {
      // Phase R19: 确保 subscription 被取消，防止泄漏
      await subscription?.cancel();
    }
  }

  /// 快速 Bookmarks 同步
  ///
  /// 返回新发现的群聊 JID 列表（与本地去重后）
  ///
  /// 流程：
  /// 1. 获取 Bookmarks 数据（使用 whixp 高层 API）
  /// 2. ⭐ 保存到数据库（Groups 表 + Conversations 表）
  /// 3. 班级发现：调用业务 API 获取班级列表，补全缺失的书签
  /// 4. 加入群聊
  /// 5. 返回新发现的群组 JID
  ///
  /// ⭐ Phase R15 修复：
  /// - 原问题：whixp 高层 API 不触发 stanza handler，书签数据未保存
  /// - 解决方案：手动获取数据并保存到数据库
  Future<Set<String>> _syncBookmarksQuick() async {
    imLog('📥 请求 Bookmarks...', tag: 'DataSync');

    try {
      // ⭐ Phase R15: 直接获取书签数据（而非等待事件）
      // whixp 高层 API 直接返回结果，不触发 stanza handler
      final bookmarks = await _sendCoordinator.getBookmarks();
      imLog('📥 获取到 ${bookmarks.length} 个 Bookmarks', tag: 'DataSync');

      // ⭐ Phase R15: 手动保存到数据库
      // 这是关键修复：原来数据只获取但未持久化
      await _saveBookmarksToDatabase(bookmarks);

      // 发送同步完成事件（供其他组件监听）
      _eventBus.emit(BookmarksSyncCompleted(bookmarks.length));

      // === 班级发现：补全缺失的群聊书签 ===
      await _discoverAndAddClassBookmarks();

      // 加入群聊
      await _joinBookmarkedRooms();

      // 获取所有群组，与已处理列表去重
      final groups = await _groupsDao.getAllGroups();
      final newJids = <String>{};

      for (final group in groups) {
        if (!_processedConversationJids.contains(group.roomBareJid)) {
          newJids.add(group.roomBareJid);
        }
      }

      // v2.7 优化：批量获取单聊用户信息
      await _batchEnsureChatUsersInfo();

      imLogSuccess('Bookmarks 完成: ${groups.length} 个群组，${newJids.length} 个新', tag: 'DataSync');
      return newJids;
    } catch (e) {
      imLogWarn('Bookmarks 同步失败: $e', tag: 'DataSync');
      return {};
    }
  }

  /// 保存 Bookmarks 到数据库
  ///
  /// ⭐ Phase R15: 关键修复方法
  /// 将 whixp 高层 API 返回的书签数据保存到：
  /// 1. Groups 表 - 群组基本信息
  /// 2. Conversations 表 - 创建会话条目（用于会话列表显示）
  Future<void> _saveBookmarksToDatabase(List<ConferenceBookmark> bookmarks) async {
    if (bookmarks.isEmpty) {
      imLog('📥 无 Bookmarks 需要保存', tag: 'DataSync');
      return;
    }

    imLog('📥 保存 ${bookmarks.length} 个 Bookmarks 到数据库...', tag: 'DataSync');

    // 批量构建 GroupsCompanion 和会话 JID 列表
    final groupCompanions = <GroupsCompanion>[];
    final conversationJids = <String>[];

    for (final bookmark in bookmarks) {
      final roomBareJid = JidHelper.normalizeBareJid(bookmark.jid);

      // v2.7.3 修复：xmppName 是 NOT NULL 字段，必须提供值
      // - 优先使用 bookmark.name（XMPP 侧群名）
      // - 如果为空，使用空字符串作为占位符（后续由 businessName 或 disco#info 更新）
      final xmppName = (bookmark.name != null && bookmark.name!.isNotEmpty)
          ? bookmark.name!
          : '';

      groupCompanions.add(GroupsCompanion(
        roomBareJid: Value(roomBareJid),
        xmppName: Value(xmppName),
        // autojoin 作为是否已加入的初始值（实际加入状态由 Presence 更新）
        syncedAt: Value(DateTime.now()),
      ));

      conversationJids.add(roomBareJid);
    }

    // v2.7.3 优化：批量创建会话（只触发一次 Stream 更新，避免 UI 闪烁）
    await _conversationsDao.ensureExistsBatch(conversationJids);

    // 批量保存群组
    await _groupsDao.insertGroups(groupCompanions);

    imLogSuccess('📥 已保存 ${bookmarks.length} 个 Bookmarks 到数据库', tag: 'DataSync');
  }

  /// 班级发现：从业务 API 获取班级列表，补全缺失的书签并保存 classId 映射
  ///
  /// 场景：用户通过 Affiliation 被添加到群聊，但 Bookmarks 未同步
  /// 解决：调用 /api/v1/classes 获取班级信息，与本地群组对比，添加缺失的书签
  ///
  /// 流程：
  /// 1. 调用 _classJidsFetcher 获取班级列表（含 classId）
  /// 2. 获取本地已有的群组 JID
  /// 3. 找出缺失的班级 JID，添加书签
  /// 4. 为所有班级群保存 classId 映射（用于后续调用成员 API）
  Future<void> _discoverAndAddClassBookmarks() async {
    final fetcher = _classJidsFetcher;
    if (fetcher == null) {
      imLog('📚 班级发现：未配置 classJidsFetcher，跳过', tag: 'DataSync');
      return;
    }

    try {
      imLog('📚 班级发现：开始获取班级列表...', tag: 'DataSync');

      // 1. 获取班级列表（含 classId）
      final classes = await fetcher();
      if (classes.isEmpty) {
        imLog('📚 班级发现：无班级', tag: 'DataSync');
        return;
      }
      imLog('📚 班级发现：获取到 ${classes.length} 个班级', tag: 'DataSync');

      // 2. 获取本地已有的群组 JID（已规范化为小写）
      final existingGroups = await _groupsDao.getAllGroups();
      final existingJids = existingGroups.map((g) => g.roomBareJid.toLowerCase()).toSet();

      // 3. 找出缺失的班级，添加书签
      final missingClasses = classes.where((c) {
        final normalizedJid = c.classBareJid.toLowerCase();
        return !existingJids.contains(normalizedJid);
      }).toList();

      if (missingClasses.isNotEmpty) {
        imLog('📚 班级发现：${missingClasses.length} 个班级需要添加书签', tag: 'DataSync');

        for (final classInfo in missingClasses) {
          try {
            final normalizedJid = JidHelper.normalizeBareJid(classInfo.classBareJid);
            final bookmark = ConferenceBookmark(
              jid: normalizedJid,
              name: classInfo.name,
              autojoin: true,
            );
            await BookmarksManager.addBookmarkSafe(bookmark);

            // ⭐ v2.7.1 修复：同时保存到本地数据库
            // 原问题：只添加到 XMPP 书签，没有写入本地数据库
            // 导致后续保存 classId 时群组不存在，被跳过
            await _groupsDao.upsertGroup(GroupsCompanion(
              roomBareJid: Value(normalizedJid),
              xmppName: Value(classInfo.name),
              classId: Value(classInfo.classId),  // 直接设置 classId
              businessName: Value(classInfo.name),
              syncedAt: Value(DateTime.now()),
            ));
            await _conversationsDao.ensureExists(normalizedJid);

            imLog('📚 已添加班级书签并保存到数据库: ${classInfo.name} (classId=${classInfo.classId})', tag: 'DataSync');
          } catch (e) {
            imLogWarn('📚 添加班级书签失败 (${classInfo.name}): $e', tag: 'DataSync');
          }
        }
      } else {
        imLog('📚 班级发现：所有班级已在书签中', tag: 'DataSync');
      }

      // 4. 为所有班级群保存 classId 映射（不论是否新增）
      imLog('📚 保存 classId 映射...', tag: 'DataSync');

      // ⭐ 诊断日志 4: 检查数据库中现有的群组（复用上面的 existingGroups）
      imLog(
        '🔍 [诊断] 数据库现有群组数: ${existingGroups.length}',
        tag: 'DataSync',
      );

      int successCount = 0;
      int failedCount = 0;
      int notFoundCount = 0;

      for (final classInfo in classes) {
        try {
          final normalizedJid = JidHelper.normalizeBareJid(classInfo.classBareJid);

          // ⭐ 诊断日志 5: 准备保存的数据
          imLog(
            '🔍 [诊断] 准备保存 classId: jid=$normalizedJid, classId=${classInfo.classId}',
            tag: 'DataSync',
          );

          // 检查群组是否存在
          final existingGroup = await _groupsDao.getGroup(normalizedJid);
          if (existingGroup == null) {
            imLogWarn(
              '⚠️ [诊断] 群组不存在于数据库: $normalizedJid',
              tag: 'DataSync',
            );
            notFoundCount++;
            continue;
          }

          // 执行更新：同时更新 classId 和业务侧群组名称
          // ⚠️ v2.7 变更：使用 businessName 而非 name，避免覆盖 XMPP 侧数据
          await _groupsDao.updateGroup(
            normalizedJid,
            GroupsCompanion(
              classId: Value(classInfo.classId),
              businessName: Value(classInfo.name), // 写入业务侧名称
            ),
          );

          // ⭐ 诊断日志 6: 验证保存结果（classId + businessName）
          final updatedGroup = await _groupsDao.getGroup(normalizedJid);
          if (updatedGroup?.classId == classInfo.classId && updatedGroup?.businessName == classInfo.name) {
            imLog(
              '✅ [诊断] 班级信息保存成功: $normalizedJid → classId=${updatedGroup?.classId}, businessName=${updatedGroup?.businessName}',
              tag: 'DataSync',
            );
            successCount++;
          } else {
            imLogWarn(
              '❌ [诊断] 班级信息保存失败: $normalizedJid\n'
              '  classId 期望=${classInfo.classId}, 实际=${updatedGroup?.classId}\n'
              '  businessName 期望=${classInfo.name}, 实际=${updatedGroup?.businessName}',
              tag: 'DataSync',
            );
            failedCount++;
          }
        } catch (e) {
          imLogWarn('❌ 保存 classId 异常 (${classInfo.classBareJid}): $e', tag: 'DataSync');
          failedCount++;
        }
      }

      // ⭐ 诊断日志 7: 总结保存结果
      imLog(
        '🔍 [诊断] classId 保存统计: 成功=$successCount, 失败=$failedCount, 群组不存在=$notFoundCount',
        tag: 'DataSync',
      );

      // v2.7 优化：批量检查班级信息缓存
      await _batchCheckAndRefreshClassInfoCache(
        classes.map((c) => c.classId).toList(),
      );

      imLogSuccess('📚 班级发现完成：${missingClasses.length} 个新书签，${classes.length} 个 classId 映射', tag: 'DataSync');
    } catch (e) {
      imLogWarn('📚 班级发现失败: $e', tag: 'DataSync');
      // 班级发现失败不影响正常 Bookmarks 同步流程
    }
  }

  /// 后台同步班级群成员
  ///
  /// 异步执行，不阻塞主同步流程
  /// 条件：
  /// - classId 不为空（是班级群）
  /// - 成员为空 或 memberSyncTime 超过 1 天
  ///
  /// 流程：
  /// 1. 获取需要同步成员的班级群列表
  /// 2. 逐个调用 /api/v1/classes/{classId}/members
  /// 3. 转换并保存成员到数据库
  /// 4. 更新 memberSyncTime
  void _syncGroupMembersBackground() {
    Future(() async {
      if (_isDisposed) return;

      final membersFetcher = _classMembersFetcher;
      if (membersFetcher == null) {
        imLog('👥 成员同步：未配置 classMembersFetcher，跳过', tag: 'DataSync');
        return;
      }

      try {
        imLog('👥 成员同步：开始后台同步班级群成员...', tag: 'DataSync');

        // 计算过期时间戳（从配置读取天数）
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final expirySeconds = _config.memberSyncExpiryDays * 86400; // 天数 * 86400 秒/天
        final expiryTimestamp = now - expirySeconds;

        // 获取需要同步的班级群
        final groupsNeedingSync = await _groupsDao.getGroupsNeedingMemberSync(expiryTimestamp);
        if (groupsNeedingSync.isEmpty) {
          imLog('👥 成员同步：无班级群需要同步成员', tag: 'DataSync');
          return;
        }

        imLog('👥 成员同步：${groupsNeedingSync.length} 个班级群需要同步成员', tag: 'DataSync');

        int successCount = 0;
        int failCount = 0;

        for (final group in groupsNeedingSync) {
          if (_isDisposed) break;

          final classId = group.classId;
          if (classId == null) continue;

          try {
            // 调用业务 API 获取成员
            final members = await membersFetcher(classId);

            if (members.isEmpty) {
              imLog('👥 成员同步：${group.xmppName} 成员列表为空', tag: 'DataSync');
              continue;
            }

            // 转换并保存成员
            await _saveGroupMembers(group.roomBareJid, members);

            // 更新同步时间
            await _groupsDao.updateMemberSyncTime(group.roomBareJid, now);

            successCount++;
            imLog('👥 成员同步：${group.xmppName} 同步完成 (${members.length} 个成员)', tag: 'DataSync');
          } catch (e) {
            failCount++;
            imLogWarn('👥 成员同步：${group.xmppName} 同步失败: $e', tag: 'DataSync');
            // 单个群失败不影响其他群
          }

          // 批次间短暂延迟，避免请求过于密集
          await Future.delayed(const Duration(milliseconds: 100));
        }

        imLogSuccess('👥 成员同步完成：成功 $successCount，失败 $failCount', tag: 'DataSync');
      } catch (e) {
        imLogWarn('👥 成员同步失败: $e', tag: 'DataSync');
      }
    });
  }

  /// v2.8: 后台重试失败消息
  ///
  /// 连接恢复后自动重发之前发送失败的消息
  /// 异步执行，不阻塞主同步流程
  ///
  /// 条件限制：
  /// - 消息状态为 failed
  /// - 是自己发送的消息 (isSentByMe)
  /// - 未被删除 (isDeleted = false)
  /// - 重试次数未达上限 (retryCount < maxMessageRetryCount)
  /// - 消息时间未过期 (< messageRetryExpireHours 小时)
  void _retryFailedMessagesBackground() {
    final messagesDao = _messagesDao;
    if (messagesDao == null) {
      imLog('📨 重试失败消息：未配置 messagesDao，跳过', tag: 'DataSync');
      return;
    }

    Future(() async {
      if (_isDisposed) return;

      try {
        imLog('📨 重试失败消息：开始检查...', tag: 'DataSync');

        // 查询可重试的失败消息
        final failedMessages = await messagesDao.getRetryableFailedMessages(
          maxRetryCount: _config.maxMessageRetryCount,
          expireHours: _config.messageRetryExpireHours,
          limit: 50, // 一次最多重试 50 条
        );

        if (failedMessages.isEmpty) {
          imLog('📨 重试失败消息：无需重试的消息', tag: 'DataSync');
          return;
        }

        imLog('📨 重试失败消息：发现 ${failedMessages.length} 条待重试', tag: 'DataSync');

        int successCount = 0;
        int failCount = 0;

        for (final message in failedMessages) {
          if (_isDisposed) break;

          try {
            // 1. 增加重试次数（在发送前增加，避免发送失败时重复计数）
            await messagesDao.incrementRetryCount(message.id);

            // 2. 转换为 Domain 实体
            final imMessage = MessageMapper.toDomain(message);

            // 3. 调用 SendCoordinator 重发
            await _sendCoordinator.resendMessage(imMessage);

            // 4. 发送成功，重置重试次数
            await messagesDao.resetRetryCount(message.id);

            successCount++;
            imLog('📨 重发成功: ${message.id}', tag: 'DataSync');
          } catch (e) {
            failCount++;
            imLogWarn('📨 重发失败: ${message.id} - $e', tag: 'DataSync');
            // 单条消息失败不影响其他消息
            // 重试次数已在发送前增加，下次同步会跳过达到上限的消息
          }

          // 批次间短暂延迟，避免发送过于密集
          await Future.delayed(const Duration(milliseconds: 200));
        }

        if (successCount > 0 || failCount > 0) {
          imLogSuccess('📨 重试失败消息完成：成功 $successCount，失败 $failCount', tag: 'DataSync');
        }
      } catch (e) {
        imLogWarn('📨 重试失败消息异常: $e', tag: 'DataSync');
      }
    });
  }

  /// 保存群成员到数据库
  ///
  /// ⭐ v2.7.2: 使用分源写入，只更新业务字段，不覆盖 XMPP 数据
  /// - INSERT：使用业务角色映射的初始 role
  /// - UPDATE：只更新 uid, businessRole，保留 XMPP 设置的 role, isOnline
  ///
  /// 同时保存用户信息到 ImUserCache 表（通讯录 + 群成员共用）
  Future<void> _saveGroupMembers(
    String roomBareJid,
    List<({String memberBareJid, int uid, String nickname, String? avatar, String role})> members,
  ) async {
    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    // 转换为 DAO 方法需要的格式
    final daoMembers = members.map((m) {
      final normalizedMemberJid = JidHelper.normalizeBareJid(m.memberBareJid);

      // v2.7.1: 业务角色 → IM 群角色映射（仅用于 INSERT 时的初始值）
      // seniorTeacher → owner, teacher → admin, 其他 → member
      final initialRole = _mapBusinessRoleToXmppRole(m.role);

      return (
        memberJid: normalizedMemberJid,
        uid: m.uid,
        businessRole: m.role,  // 保存原始业务角色
        initialRole: initialRole,  // INSERT 时的初始 XMPP 角色
      );
    }).toList();

    // ⭐ v2.7.2: 使用分源写入方法
    // - 新成员：创建记录，role 使用 initialRole
    // - 已存在：只更新 uid, businessRole，不覆盖 XMPP 的 role, isOnline
    await _groupsDao.upsertMembersFromBusinessApi(normalizedRoomJid, daoMembers);

    // v6: 同时保存用户信息到 ImUserCache（通讯录 + 群成员共用）
    await _saveUserProfiles(members);
  }

  /// 保存用户信息到 ImUserCache
  ///
  /// v7: 统一管理用户信息（通讯录 + 群成员共用）
  /// 用于消息显示发送者头像和昵称
  Future<void> _saveUserProfiles(
    List<({String memberBareJid, int uid, String nickname, String? avatar, String role})> members,
  ) async {
    try {
      final cacheEntries = members.map((m) {
        final normalizedJid = JidHelper.normalizeBareJid(m.memberBareJid);
        return ImUserCacheCompanion(
          bareJid: Value(normalizedJid),
          uid: Value(m.uid),
          nickname: Value(m.nickname),
          avatar: Value(m.avatar),
          // gender 暂时不从成员 API 获取
          updatedAt: Value(DateTime.now()),
        );
      }).toList();

      await _imUserCacheDao.batchUpsert(cacheEntries);
      imLog('👤 已保存 ${cacheEntries.length} 个用户信息到 ImUserCache', tag: 'DataSync');
    } catch (e) {
      imLogWarn('👤 保存用户信息到 ImUserCache 失败: $e', tag: 'DataSync');
      // 保存失败不影响主流程
    }
  }

  /// 业务角色映射到 XMPP 角色
  ///
  /// | 业务角色 | XMPP 角色 |
  /// |---------|----------|
  /// | seniorTeacher | owner |
  /// | teacher | admin |
  /// | classMonitor | member |
  /// | student | member |
  String _mapBusinessRoleToXmppRole(String businessRole) {
    switch (businessRole.toLowerCase()) {
      case 'seniorteacher':
        return 'owner';
      case 'teacher':
        return 'admin';
      case 'classmonitor':
      case 'student':
      default:
        return 'member';
    }
  }

  /// 拉取剩余历史会话的 MAM
  ///
  /// 跳过首屏已处理的会话
  Future<void> _fetchRemainingHistoricalMam() async {
    try {
      final conversations = await _getConversationsCached();

      // 过滤掉首屏已处理的
      final remaining = conversations
          .where((c) => !_processedConversationJids.contains(c.bareJid))
          .map((c) => c.bareJid)
          .toList();

      if (remaining.isEmpty) {
        imLog('📥 无剩余历史会话需要刷新', tag: 'DataSync');
        return;
      }

      imLog('📥 拉取 ${remaining.length} 个剩余历史会话 MAM...', tag: 'DataSync');
      await _fetchMamForConversations(remaining, priority: false);
      _processedConversationJids.addAll(remaining);
    } catch (e) {
      imLogWarn('拉取剩余历史 MAM 失败: $e', tag: 'DataSync');
    }
  }

  /// 为指定会话列表拉取 MAM
  ///
  /// [jids] 会话 JID 列表
  /// [priority] 是否优先（优先会话并发数更高）
  Future<void> _fetchMamForConversations(
    List<String> jids, {
    bool priority = false,
  }) async {
    if (jids.isEmpty) return;

    // 分离单聊和群聊
    final chatJids = <String>[];
    final mucJids = <String>[];

    for (final jid in jids) {
      if (_isMucBareJid(jid)) {
        mucJids.add(jid);
      } else {
        chatJids.add(jid);
      }
    }

    // 优先会话用更高的并发数
    final batchSize = priority ? 10 : _config.mamBatchConcurrency;
    final delayMs = priority ? 50 : _config.mamBatchDelayMs;

    // 单聊和群聊 MAM 并发拉取（而非串行）
    await Future.wait([
      // 单聊 MAM 批量拉取
      _batchFetchMam(chatJids, batchSize, delayMs, _requestChatMam),
      // 群聊 MAM 批量拉取
      _batchFetchMam(mucJids, batchSize, delayMs, _requestMucMam),
    ]);

    // 等待数据库写入完成
    final flushCallback = _flushCallback;
    if (flushCallback != null) {
      await flushCallback();
    }
  }

  /// 自动加入所有已收藏的 MUC 房间
  ///
  /// MUC 规范要求：
  /// - 必须发送 presence 到房间才能成为 occupant
  /// - 只有 occupant 才能发送消息、获取成员列表、查询 MAM
  ///
  /// Phase R14: 修复 MAM forbidden 错误
  /// - 所有群聊必须同步加入完成后，才能发送 MAM 请求
  /// - 原来普通群后台加入导致 MAM 请求在加入前发出，服务器返回 forbidden
  /// - 现在改为全部同步等待加入完成
  ///
  /// 昵称策略：
  /// - 使用当前用户 JID 的 localpart（如 test1@domain → test1）
  /// - 如果无法获取，使用 "user" 作为默认昵称
  Future<void> _joinBookmarkedRooms() async {
    imLog('🚪 开始自动加入群聊...', tag: 'DataSync');

    // 获取所有群组
    final groups = await _groupsDao.getAllGroups();
    if (groups.isEmpty) {
      imLog('🚪 没有需要加入的群聊', tag: 'DataSync');
      return;
    }

    // 获取昵称（从 JID 的 localpart 提取）
    final currentJid = _currentUserBareJid;
    final nickname = currentJid != null
        ? (JidHelper.getJidLocalpart(currentJid) ?? 'user')
        : 'user';

    // Phase R14: 分离置顶群和普通群
    // 置顶状态存储在 Conversations 表中，需要查询
    final pinnedConversationJids = await _getPinnedConversationJids();
    final pinnedGroups = <Group>[];
    final regularGroups = <Group>[];

    for (final group in groups) {
      if (pinnedConversationJids.contains(group.roomBareJid)) {
        pinnedGroups.add(group);
      } else {
        regularGroups.add(group);
      }
    }

    imLog('🚪 准备加入 ${groups.length} 个群聊（置顶: ${pinnedGroups.length}, 普通: ${regularGroups.length}），昵称: $nickname', tag: 'DataSync');

    // 置顶群：同步并发加入（阻塞等待）
    if (pinnedGroups.isNotEmpty) {
      imLog('🚪 同步加入 ${pinnedGroups.length} 个置顶群...', tag: 'DataSync');
      await _joinGroupsConcurrent(pinnedGroups, nickname, concurrent: 5);
      imLogSuccess('置顶群加入完成', tag: 'DataSync');
    }

    // Phase R14: 普通群也必须同步加入（等待完成）
    // 原因：MAM 查询需要先成为房间成员，否则服务器返回 forbidden
    if (regularGroups.isNotEmpty) {
      imLog('🚪 同步加入 ${regularGroups.length} 个普通群...', tag: 'DataSync');
      await _joinGroupsConcurrent(regularGroups, nickname, concurrent: 5);
      imLogSuccess('普通群加入完成', tag: 'DataSync');
    }

    // v2.8.1: 移除固定延迟，改用事件驱动
    // 每个群聊加入在 _joinSingleRoom 中等待 self-presence 确认
    imLogSuccess('自动加入群聊流程完成', tag: 'DataSync');
  }

  /// 获取所有置顶会话的 JID 列表
  ///
  /// 用于分离置顶群和普通群
  Future<Set<String>> _getPinnedConversationJids() async {
    try {
      final conversations = await _getConversationsCached();
      return conversations
          .where((c) => c.isPinned)
          .map((c) => c.bareJid)
          .toSet();
    } catch (e) {
      imLogWarn('获取置顶会话失败: $e', tag: 'DataSync');
      return <String>{};
    }
  }

  /// 并发加入群聊（等待服务器确认）
  ///
  /// [groups] 要加入的群组列表
  /// [nickname] 加入时使用的昵称
  /// [concurrent] 并发数（默认 5）
  ///
  /// v2.8.1: 使用事件驱动等待每个群聊的 self-presence 确认
  /// - 分批并发执行，控制服务器压力
  /// - 每个群聊等待 self-presence 事件确认加入成功
  /// - 单个群超时/失败不影响其他群
  Future<void> _joinGroupsConcurrent(
    List<Group> groups,
    String nickname, {
    int concurrent = 5,
  }) async {
    // Phase R18: 检查是否已停止
    if (_isDisposed) {
      imLog('同步已停止，跳过加入群聊', tag: 'DataSync');
      return;
    }

    imLogInfo('🚪 准备加入 ${groups.length} 个群聊, nickname=$nickname', tag: 'DataSync');
    for (final g in groups) {
      imLog('   📋 待加入: ${g.xmppName} (${g.roomBareJid})', tag: 'DataSync');
    }

    var successCount = 0;
    var failCount = 0;

    for (var i = 0; i < groups.length; i += concurrent) {
      // Phase R18: 每批次前检查是否已停止
      if (_isDisposed) {
        imLog('同步已停止，中断加入群聊流程', tag: 'DataSync');
        break;
      }

      final batch = groups.skip(i).take(concurrent).toList();
      final results = await Future.wait(
        batch.map((group) => _joinSingleRoom(group.roomBareJid, group.xmppName, nickname)),
      );

      // 统计结果
      for (final success in results) {
        if (success) {
          successCount++;
        } else {
          failCount++;
        }
      }

      // 批次间短暂延迟，避免服务器限流
      if (i + concurrent < groups.length) {
        await Future.delayed(const Duration(milliseconds: 50));
      }
    }

    imLog('🚪 群聊加入统计: 成功=$successCount, 超时/失败=$failCount', tag: 'DataSync');
  }

  /// 加入单个群聊房间并等待服务器确认
  ///
  /// v2.8.1: 使用事件驱动等待 self-presence 确认加入成功
  /// - 发送 presence 后等待 GroupEventReceived(memberJoined, isSelfPresence=true)
  /// - 超时时间 5 秒
  /// - 返回是否成功加入
  Future<bool> _joinSingleRoom(String roomBareJid, String name, String nickname) async {
    // Phase R18: 检查是否已停止
    if (_isDisposed) {
      return false;
    }

    imLog('🚪 正在加入群聊: $name ($roomBareJid) as $nickname', tag: 'DataSync');

    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final completer = Completer<bool>();
    StreamSubscription<GroupEventReceived>? subscription;

    try {
      // 订阅 GroupEventReceived 事件，等待 self-presence
      subscription = _eventBus.on<GroupEventReceived>().listen((event) {
        // 检查是否是目标房间的 memberJoined 事件且是 self-presence
        if (event.groupEventType == GroupEventType.memberJoined &&
            JidHelper.equalsBareJid(event.roomBareJid, normalizedRoomJid) &&
            event.data['isSelfPresence'] == true) {
          if (!completer.isCompleted) {
            completer.complete(true);
          }
        }
      });

      // 发送加入请求
      await _sendCoordinator.joinRoom(
        roomBareJid,
        nickname,
        maxHistoryStanzas: 0, // 不请求历史，MAM 同步会单独处理
      );

      // 等待确认或超时（5秒）
      final success = await completer.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          imLogWarn('⏱️ 加入群聊超时 ($roomBareJid)，继续执行', tag: 'DataSync');
          return false;
        },
      );

      if (success) {
        imLogSuccess('✅ 已确认加入群聊: $name ($roomBareJid)', tag: 'DataSync');
      }
      return success;
    } catch (e) {
      imLogWarn('❌ 加入群聊失败 ($roomBareJid): $e', tag: 'DataSync');
      if (!completer.isCompleted) {
        completer.complete(false);
      }
      return false;
    } finally {
      await subscription?.cancel();
    }
  }

  /// 判断 bareJid 是否是群聊 (MUC)
  ///
  /// 通过检查是否包含 conference 子域名判断
  bool _isMucBareJid(String bareJid) {
    return bareJid.contains('@conference.');
  }

  /// 请求单聊的 MAM 历史（增量同步）
  ///
  /// Phase R13: 最小重复同步优化
  /// - 有 lastOnlineStanzaId → 使用 afterId 只获取新消息（0 重复）
  /// - 无 lastOnlineStanzaId → 使用 beforeId 从最新开始（首次同步）
  ///
  /// 查询自己的 archive，使用 with 过滤对方 bareJid
  Future<void> _requestChatMam(String bareJid) async {
    try {
      final normalizedBareJid = JidHelper.normalizeBareJid(bareJid);

      // 查询本地同步状态
      final meta = await _syncMetaDao.get(normalizedBareJid);
      final lastStanzaId = meta?.lastOnlineStanzaId;

      if (lastStanzaId != null && lastStanzaId.isNotEmpty) {
        // 增量同步：只获取 lastStanzaId 之后的新消息
        imLog('📥 单聊增量MAM请求: jid=$normalizedBareJid, afterId=$lastStanzaId, max=${_config.mamInitialSyncLimit}', tag: 'DataSync');
        await _sendCoordinator.requestMamHistory(
          with_: normalizedBareJid,
          max: _config.mamInitialSyncLimit,
          afterId: lastStanzaId,
        );
        imLogSuccess('📤 单聊增量MAM请求已发送: $normalizedBareJid', tag: 'DataSync');
      } else {
        // 首次同步：从最新开始反向分页
        imLog('📥 单聊首次MAM请求: jid=$normalizedBareJid, beforeId=\'\', max=${_config.mamInitialSyncLimit}', tag: 'DataSync');
        await _sendCoordinator.requestMamHistory(
          with_: normalizedBareJid,
          max: _config.mamInitialSyncLimit,
          beforeId: '', // 空字符串表示从最新开始
        );
        imLogSuccess('📤 单聊首次MAM请求已发送: $normalizedBareJid', tag: 'DataSync');
      }
    } catch (e, stack) {
      imLogError('单聊 MAM 请求失败 ($bareJid)', tag: 'DataSync', error: e, stackTrace: stack);
      // 单个会话失败不阻塞其他会话
    }
  }

  /// 请求群聊 (MUC) 的 MAM 历史（增量同步）
  ///
  /// Phase R13: 最小重复同步优化
  /// - 有 lastOnlineStanzaId → 使用 afterId 只获取新消息（0 重复）
  /// - 无 lastOnlineStanzaId → 使用 beforeId 从最新开始（首次同步）
  ///
  /// v2.8.1: 重试机制作为安全网
  /// - 主要修复在 _joinSingleRoom 使用事件等待加入确认
  /// - 此处重试仅处理极端情况（如事件丢失）
  /// - forbidden 错误表示未成功加入群聊，重试 1 次
  ///
  /// 查询群聊房间的 archive，IQ 发送到群聊房间的 bareJid
  Future<void> _requestMucMam(String mucBareJid) async {
    final normalizedMucBareJid = JidHelper.normalizeBareJid(mucBareJid);
    const maxRetries = 1; // 主要修复已在 join 阶段，这里只做安全网

    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      try {
        // 查询本地同步状态
        final meta = await _syncMetaDao.get(normalizedMucBareJid);
        final lastStanzaId = meta?.lastOnlineStanzaId;

        if (lastStanzaId != null && lastStanzaId.isNotEmpty) {
          // 增量同步：只获取 lastStanzaId 之后的新消息
          imLog('📥 群聊增量MAM请求: jid=$normalizedMucBareJid, afterId=$lastStanzaId, max=${_config.mamInitialSyncLimit}${attempt > 0 ? ' (重试 $attempt)' : ''}', tag: 'DataSync');
          await _sendCoordinator.requestMucMamHistory(
            mucBareJid: normalizedMucBareJid,
            max: _config.mamInitialSyncLimit,
            afterId: lastStanzaId,
          );
          imLogSuccess('📤 群聊增量MAM请求已发送: $normalizedMucBareJid', tag: 'DataSync');
        } else {
          // 首次同步：从最新开始反向分页
          imLog('📥 群聊首次MAM请求: jid=$normalizedMucBareJid, beforeId=\'\', max=${_config.mamInitialSyncLimit}${attempt > 0 ? ' (重试 $attempt)' : ''}', tag: 'DataSync');
          await _sendCoordinator.requestMucMamHistory(
            mucBareJid: normalizedMucBareJid,
            max: _config.mamInitialSyncLimit,
            beforeId: '', // 空字符串表示从最新开始
          );
          imLogSuccess('📤 群聊首次MAM请求已发送: $normalizedMucBareJid', tag: 'DataSync');
        }
        // 成功，退出重试循环
        return;
      } catch (e, stack) {
        final isForbidden = e.toString().toLowerCase().contains('forbidden') ||
            e.toString().contains('403') ||
            e.toString().contains('not-allowed');

        if (isForbidden && attempt < maxRetries) {
          // forbidden 错误可能是因为还未加入群聊，等待后重试
          imLogWarn('群聊 MAM 请求被拒绝 ($mucBareJid)，等待 1s 后重试...', tag: 'DataSync');
          await Future.delayed(const Duration(seconds: 1));
          continue;
        }

        imLogError('群聊 MAM 请求失败 ($mucBareJid)${attempt > 0 ? ' (已重试 $attempt 次)' : ''}', tag: 'DataSync', error: e, stackTrace: stack);
        // 单个会话失败不阻塞其他会话
        return;
      }
    }
  }

  /// 批量拉取 MAM 历史（通用方法）
  ///
  /// [jids] JID 列表
  /// [batchSize] 每批并发数
  /// [delayMs] 批次间延迟
  /// [requestFn] 请求函数
  Future<void> _batchFetchMam(
    List<String> jids,
    int batchSize,
    int delayMs,
    Future<void> Function(String) requestFn,
  ) async {
    for (var i = 0; i < jids.length; i += batchSize) {
      if (_isDisposed) return;
      final batch = jids.skip(i).take(batchSize);
      await Future.wait(batch.map(requestFn));
      if (i + batchSize < jids.length) {
        await Future.delayed(Duration(milliseconds: delayMs));
      }
    }
  }

  void _updateProgress(SyncProgress progress) {
    _currentProgress = progress;
    _progressController.add(progress);
  }

  // ===========================================================================
  // Phase R9: 会话缓存管理
  // ===========================================================================

  /// 获取会话列表（优先使用缓存）
  ///
  /// 同一同步周期内只查询一次数据库
  Future<List<Conversation>> _getConversationsCached() async {
    imLog('🔍 _getConversationsCached: 缓存=${_conversationsCache?.length}', tag: 'DataSync');
    if (_conversationsCache != null) {
      return _conversationsCache!;
    }
    try {
      imLog('🔍 正在查询数据库...', tag: 'DataSync');
      _conversationsCache = await _conversationsDao.getAllConversations();
      imLog('🔍 数据库查询完成: ${_conversationsCache!.length} 条', tag: 'DataSync');
      return _conversationsCache!;
    } catch (e, stack) {
      imLogError('🔍 数据库查询失败', tag: 'DataSync', error: e, stackTrace: stack);
      rethrow;
    }
  }

  /// 清空会话缓存
  ///
  /// 在同步周期结束时调用
  void _clearConversationsCache() {
    _conversationsCache = null;
  }

  /// Phase 24: 清理过期的撤回消息原文
  ///
  /// Phase: 启动性能优化
  /// - 移到后台执行，不阻塞主同步流程
  /// - 清理失败不影响正常同步
  void _cleanupExpiredRetractedOriginals() {
    final dao = _retractedOriginalsDao;
    if (dao == null) return;

    // 后台执行，不阻塞主流程
    Future(() async {
      try {
        final deletedCount = await dao.cleanupExpired();
        if (deletedCount > 0) {
          imLog('🧹 清理了 $deletedCount 条过期的撤回原文', tag: 'DataSync');
        }
      } catch (e) {
        imLogWarn('清理撤回原文失败: $e', tag: 'DataSync');
        // 清理失败不影响正常同步
      }
    });
  }

  /// v2.7: 批量获取单聊用户信息
  ///
  /// 场景：应用首次启动或新增单聊时，批量获取所有单聊对方的用户信息
  /// 优化：一次性批量请求，避免多次单独请求
  ///
  /// 流程：
  /// 1. 获取所有会话
  /// 2. 过滤出单聊（非群聊）
  /// 3. 检查缓存，收集缺失的 bareJid
  /// 4. 批量请求用户信息
  Future<void> _batchEnsureChatUsersInfo() async {
    final batchFetcher = _batchEnsureUsersInfo;
    if (batchFetcher == null) {
      // 未配置批量获取器，跳过
      return;
    }

    try {
      // 1. 获取所有会话
      final conversations = await _conversationsDao.getAllConversations();
      if (conversations.isEmpty) {
        return;
      }

      // 2. 过滤出单聊（非群聊）
      final chatJids = <String>[];
      for (final conv in conversations) {
        final bareJid = conv.bareJid;
        // 使用 JidHelper 判断是否为群聊
        if (!JidHelper.isGroupJid(bareJid)) {
          chatJids.add(bareJid);
        }
      }

      if (chatJids.isEmpty) {
        imLog('✅ [v2.7] 无单聊会话，跳过用户信息同步', tag: 'DataSync');
        return;
      }

      // 3. 检查缓存，收集缺失的 bareJid
      final missingJids = <String>[];
      for (final bareJid in chatJids) {
        final cached = await _imUserCacheDao.getByBareJid(bareJid);
        if (cached == null) {
          missingJids.add(bareJid);
        }
      }

      if (missingJids.isEmpty) {
        imLog(
          '✅ [v2.7] 所有单聊用户已在缓存中 (${chatJids.length} 个)',
          tag: 'DataSync',
        );
        return;
      }

      imLog(
        '🔄 [v2.7] 批量获取 ${missingJids.length} 个单聊用户信息',
        tag: 'DataSync',
      );

      // 4. 批量请求用户信息（后台执行，不阻塞同步流程）
      batchFetcher(missingJids).then((_) {
        imLogSuccess(
          '✅ [v2.7] 单聊用户信息同步完成 (${missingJids.length} 个)',
          tag: 'DataSync',
        );
      }).catchError((e) {
        imLogWarn('⚠️ [v2.7] 单聊用户信息同步失败: $e', tag: 'DataSync');
      });
    } catch (e) {
      imLogWarn('⚠️ [v2.7] 批量获取单聊用户信息失败: $e', tag: 'DataSync');
      // 不影响主流程
    }
  }

  /// v2.7: 批量检查班级信息缓存，如果有缺失则触发一次性刷新
  ///
  /// 当发现新的 classId 列表时调用，批量检查缓存并统一刷新
  ///
  /// 场景：用户通过 Affiliation 被添加到新班级群，但班级信息缓存中没有这些班级
  /// 优化：收集所有缺失的 classId，一次性触发 forceRefresh（避免多次重复拉取）
  ///
  /// v11: classId 参数改为 int 类型
  Future<void> _batchCheckAndRefreshClassInfoCache(List<int> classIds) async {
    final repository = _classRepository;
    if (repository == null) {
      // 未配置 ClassRepository，跳过检查
      return;
    }

    if (classIds.isEmpty) {
      return;
    }

    try {
      // 批量检查缓存
      final missingIds = <int>[];
      for (final classId in classIds) {
        final hasCache = await repository.hasClassId(classId);
        if (!hasCache) {
          missingIds.add(classId);
        }
      }

      if (missingIds.isEmpty) {
        imLog(
          '✅ [v2.7] 所有 classId 已在缓存中 (${classIds.length} 个)',
          tag: 'DataSync',
        );
        return;
      }

      imLog(
        '🔄 [v2.7] 发现 ${missingIds.length} 个 classId 缺失缓存，触发全量刷新',
        tag: 'DataSync',
      );

      // 一次性触发全量刷新（后台执行，不阻塞同步流程）
      repository.forceRefresh().then((_) {
        imLogSuccess(
          '✅ [v2.7] 班级信息刷新完成（含 ${missingIds.length} 个新 classId）',
          tag: 'DataSync',
        );
      }).catchError((e) {
        imLogWarn('⚠️ [v2.7] 班级信息刷新失败: $e', tag: 'DataSync');
      });
    } catch (e) {
      imLogWarn('⚠️ [v2.7] 批量检查班级缓存失败: $e', tag: 'DataSync');
      // 不影响主流程
    }
  }

  /// 释放资源
  ///
  /// Phase R9: 等待后台任务完成后再关闭
  /// 这避免了 dispose 后后台任务仍在访问资源的问题
  Future<void> dispose() async {
    // 1. 标记已 dispose，阻止后台任务继续执行
    _isDisposed = true;

    // 2. 等待后台同步完成（带超时保护）
    final bgFuture = _backgroundSyncFuture;
    if (bgFuture != null) {
      try {
        await bgFuture.timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            imLogWarn('后台同步等待超时，强制关闭', tag: 'DataSync');
          },
        );
      } catch (_) {
        // 忽略错误，确保 dispose 完成
      }
    }

    // 3. 关闭资源
    _progressController.close();
  }
}
