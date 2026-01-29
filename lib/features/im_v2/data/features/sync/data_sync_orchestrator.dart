/// 数据同步编排器
///
/// 职责：
/// - 协调连接成功后的数据同步流程
/// - 管理同步阶段的执行顺序
/// - 提供同步状态供 UI 展示
/// - 支持取消操作
///
/// 架构位置：
/// ```
/// session_start → DataSyncOrchestrator.startSync()
///                        ↓
///         ┌──────────────┼──────────────┐
///         ↓              ↓              ↓
///    RosterManager  MucManager    MamManager
///         ↓              ↓              ↓
///    Contacts DB    Groups DB     Messages DB
/// ```
///
/// 与原 DataSyncCoordinator 的关系：
/// - 原 DataSyncCoordinator: 1691 行 God Class，包含所有同步逻辑
/// - 新 DataSyncOrchestrator: 薄编排层，仅负责流程协调
/// - 具体同步逻辑委托给各个 Manager
///
/// 设计原则：
/// - 单一职责：只负责编排，不负责具体同步逻辑
/// - 可取消：支持 CancellationToken 中断
/// - 可观察：提供同步进度流
/// 
/// TODO: MUC加入成功以后，应该需要自动获取MAM吧？ 未加入成功之前, 是不是不能mam会直接失败? 有做标志或什么来处理吗？
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/async/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_lifecycle_monitor.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/messages_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/retracted_originals_dao.dart';
import '../contacts/roster_manager.dart';
import '../groups/muc_manager.dart';
import 'mam/mam_manager.dart';
import 'class/class_sync_manager.dart';
import 'retry/retry_manager.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/groups_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/app_database.dart' show GroupsCompanion, Message;
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:drift/drift.dart' show Value;

// ============================================================================
// 同步状态
// ============================================================================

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
    this.totalSteps = 4,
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

// ============================================================================
// 数据同步编排器
// ============================================================================

/// 数据同步编排器
///
/// 协调各 Manager 完成数据同步流程
class DataSyncOrchestrator {
  // === Manager 依赖 ===
  final RosterManager _rosterManager;
  final MucManager _mucManager;
  final MamManager _mamManager;
  final ClassSyncManager _classSyncManager;
  final RetryManager _retryManager;

  // === 基础设施依赖 ===
  final EventBus _eventBus;
  final ConversationsDao _conversationsDao;
  final MessagesDao _messagesDao;
  final GroupsDao _groupsDao;
  final ImConfig _config;

  /// 获取当前用户 JID 的回调（用于加入 MUC 房间时作为昵称）
  ///
  /// 🔧 修复：改用回调方式获取 JID，避免 Provider 因 JID 变化而重建
  /// 断网时 JID 变为 null，但不应导致 Orchestrator 被销毁重建
  final String? Function()? _getCurrentUserBareJid;

  /// 撤回消息原文 DAO（用于定期清理过期记录）
  final RetractedOriginalsDao? _retractedOriginalsDao;

  /// 初始化性能收集器
  final InitPerformanceCollector? _perfCollector;

  /// 用户信息批量获取器
  final Future<void> Function(List<String> bareJids)? _batchEnsureUsersInfo;

  // === 状态管理 ===
  /// 同步进度流
  final _progressController = StreamController<SyncProgress>.broadcast();
  Stream<SyncProgress> get progressStream => _progressController.stream;

  SyncProgress _currentProgress = const SyncProgress();
  SyncProgress get currentProgress => _currentProgress;

  /// 是否已被 dispose
  bool _isDisposed = false;

  /// 当前取消令牌
  CancellationToken? _currentToken;

  /// 后台同步任务 Future
  Future<void>? _backgroundSyncFuture;

  /// 首屏优先会话数量
  static const int _firstScreenLimit = 10;

  /// 日志标签
  static const String _tag = 'DataSyncOrchestrator';

  DataSyncOrchestrator({
    required RosterManager rosterManager,
    required MucManager mucManager,
    required MamManager mamManager,
    required ClassSyncManager classSyncManager,
    required RetryManager retryManager,
    required EventBus eventBus,
    required ConversationsDao conversationsDao,
    required MessagesDao messagesDao,
    required GroupsDao groupsDao,
    required ImConfig config,
    String? Function()? getCurrentUserBareJid,
    RetractedOriginalsDao? retractedOriginalsDao,
    InitPerformanceCollector? perfCollector,
    Future<void> Function(List<String> bareJids)? batchEnsureUsersInfo,
  })  : _rosterManager = rosterManager,
        _mucManager = mucManager,
        _mamManager = mamManager,
        _classSyncManager = classSyncManager,
        _retryManager = retryManager,
        _eventBus = eventBus,
        _conversationsDao = conversationsDao,
        _messagesDao = messagesDao,
        _groupsDao = groupsDao,
        _config = config,
        _getCurrentUserBareJid = getCurrentUserBareJid,
        _retractedOriginalsDao = retractedOriginalsDao,
        _perfCollector = perfCollector,
        _batchEnsureUsersInfo = batchEnsureUsersInfo {
    // 注册到生命周期监控
    ImLifecycleMonitor.instance.registerComponent('DataSyncOrchestrator');
  }

  // ==========================================================================
  // 公共 API
  // ==========================================================================

  /// 开始数据同步
  ///
  /// 新架构：首屏优先 + 渐进刷新
  ///
  /// 1. 立即返回（不阻塞启动）
  /// 2. 首屏优先：置顶 + 最近 N 条会话优先拉取 MAM
  /// 3. 后台并行：Roster + Bookmarks 同步
  /// 4. 新老合并：发现新会话后与历史会话合并排序，分批拉取 MAM
  Future<void> startSync() async {
    if (_currentProgress.isSyncing) {
      imLogWarn('同步已在进行中', tag: _tag);
      return;
    }

    imLog('🚀 启动后台同步（首屏优先模式）...', tag: _tag);

    // 重置状态
    _isDisposed = false;
    _currentToken = CancellationToken();

    _updateProgress(const SyncProgress(
      status: SyncStatus.syncing,
      currentStep: '首屏刷新',
      completedSteps: 0,
      totalSteps: 4,
    ));

    // 标记初始化成功
    _perfCollector?.endInit(success: true);

    // 发送同步开始事件
    _eventBus.emit(DataSyncCompleted(mamPending: true));

    // 后台清理过期撤回原文
    _cleanupExpiredRetractedOriginals();

    // 🔧 修复：恢复因断网而中断的 MAM 任务
    // 场景：上次断网时有 inProgress 任务，重连后需要继续执行
    _resumePendingMamTasks();

    // 后台执行完整同步
    _runBackgroundSync();
  }

  /// 恢复因断网而中断的 MAM 任务
  void _resumePendingMamTasks() {
    Future(() async {
      try {
        // 1. 恢复因断网而中断的普通任务
        final resumedCount = await _mamManager.resumePendingTasks();
        if (resumedCount > 0) {
          imLog('📋 已恢复 $resumedCount 个中断的 MAM 任务', tag: _tag);
        }

        // 2. 🔧 恢复待群加入的 MAM 任务（应用重启后持久化恢复）
        final mucJoinCount = await _mamManager.restorePendingMucJoinTasks();
        if (mucJoinCount > 0) {
          imLog('📋 检查了 $mucJoinCount 个待群加入的 MAM 任务', tag: _tag);
        }
      } catch (e) {
        imLogWarn('恢复 MAM 任务失败: $e', tag: _tag);
      }
    });
  }

  /// 请求停止同步（非阻塞）
  ///
  /// 立即发送取消信号，不等待后台任务完成。
  /// 用于快速断开场景，后台任务会自行检测取消状态并退出。
  void requestStop() {
    if (_isDisposed) {
      imLog('已停止，忽略 requestStop', tag: _tag);
      return;
    }

    imLog('⚡ 请求停止同步（非阻塞）...', tag: _tag);
    _isDisposed = true;

    // 发送取消信号
    _currentToken?.cancel();

    // 重置进度状态（不等待后台任务）
    _updateProgress(const SyncProgress(
      status: SyncStatus.idle,
      currentStep: null,
      completedSteps: 0,
    ));

    ImLifecycleMonitor.instance.markComponentStopping('DataSyncOrchestrator');
    imLogSuccess('停止信号已发送，后台任务将自行退出', tag: _tag);
  }

  /// 停止当前同步（阻塞等待）
  ///
  /// 断开连接时调用，停止所有后台任务。
  /// 如需快速停止，使用 [requestStop]。
  ///
  /// P0-3 修复: 添加超时保护，避免永久阻塞
  Future<void> stopSync() async {
    if (_isDisposed) {
      imLog('已停止，无需再次停止', tag: _tag);
      return;
    }

    imLog('🛑 停止后台同步...', tag: _tag);
    _isDisposed = true;

    ImLifecycleMonitor.instance.markComponentStopping('DataSyncOrchestrator');

    // 取消当前同步任务
    _currentToken?.cancel();

    // P0-3: 等待后台任务完成（带超时保护）
    final bgFuture = _backgroundSyncFuture;
    if (bgFuture != null) {
      imLog('   等待后台任务完成...', tag: _tag);
      try {
        await bgFuture.timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            imLogWarn('   后台任务等待超时（10s），强制停止', tag: _tag);
          },
        );
      } catch (e) {
        imLogWarn('   后台任务已中断: $e', tag: _tag);
      }
    }

    // 重置 Manager 状态
    _rosterManager.resetSyncState();
    _mucManager.resetSyncState();

    // 停止 MAM 完整性同步
    _mamManager.stopFullSync();

    // 重置进度状态
    _updateProgress(const SyncProgress(
      status: SyncStatus.idle,
      currentStep: null,
      completedSteps: 0,
    ));

    imLogSuccess('后台同步已停止', tag: _tag);
  }

  /// 同步特定班级群的成员
  Future<int> syncClassGroupMembers(String roomBareJid, int classId) async {
    final token = CancellationToken();
    return _classSyncManager.syncClassGroupMembers(roomBareJid, classId, token);
  }

  /// 触发 MAM 任务执行
  ///
  /// 用于外部创建 MAM 任务后触发执行。
  /// 例如：SyncRepository.createMamSyncTask() 创建任务后调用此方法。
  void triggerMamTaskExecution() {
    imLog('🔄 触发 MAM 任务执行', tag: _tag);
    Future(() async {
      try {
        await _mamManager.resumePendingTasks();
      } catch (e) {
        imLogWarn('触发 MAM 任务执行失败: $e', tag: _tag);
      }
    });
  }

  /// 释放资源
  Future<void> dispose() async {
    _isDisposed = true;
    _currentToken?.cancel();

    // 等待后台同步完成
    final bgFuture = _backgroundSyncFuture;
    if (bgFuture != null) {
      try {
        await bgFuture.timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            imLogWarn('后台同步等待超时，强制关闭', tag: _tag);
          },
        );
      } catch (_) {}
    }

    // 释放 Managers
    _rosterManager.dispose();
    _mucManager.dispose();
    _mamManager.dispose();
    _classSyncManager.dispose();
    _retryManager.dispose();

    _progressController.close();

    // 从生命周期监控注销
    ImLifecycleMonitor.instance.unregisterComponent('DataSyncOrchestrator');
  }

  // ==========================================================================
  // 后台同步流程
  // ==========================================================================

  /// 后台执行完整同步流程
  void _runBackgroundSync() {
    imLog('🔄 _runBackgroundSync 开始', tag: _tag);

    _backgroundSyncFuture = Future(() async {
      final token = _currentToken!;

      if (_isDisposed || token.isCancelled) {
        imLogWarn('🔄 同步被取消，提前返回', tag: _tag);
        return;
      }

      try {
        // === 阶段 1: 首屏优先 ===
        await _phase1FirstScreen(token);
        if (_shouldAbort(token)) return;

        // === 阶段 2: Roster + Bookmarks 并行 ===
        await _phase2RosterAndBookmarks(token);
        if (_shouldAbort(token)) return;

        // === 阶段 3: 新会话 MAM ===
        await _phase3NewConversationsMam(token);
        if (_shouldAbort(token)) return;

        // === 阶段 4: 后台任务（不阻塞） ===
        _phase4BackgroundTasks(token);

        // === 修复：同步完成后批量修复 lastMessage ===
        await _repairEmptyLastMessages();

        // 完成
        _updateProgress(_currentProgress.copyWith(
          status: SyncStatus.completed,
          currentStep: null,
          completedSteps: 4,
        ));

        imLogSuccess('✅ 后台同步全部完成', tag: _tag);
        _eventBus.emit(DataSyncCompleted(mamPending: false));
      } on CancelledException {
        imLog('同步被取消', tag: _tag);
        _updateProgress(_currentProgress.copyWith(
          status: SyncStatus.idle,
          currentStep: null,
        ));
      } catch (e, stack) {
        if (_isDisposed) return;

        imLogError('后台同步失败', tag: _tag, error: e, stackTrace: stack);
        _updateProgress(_currentProgress.copyWith(
          status: SyncStatus.failed,
          errorMessage: e.toString(),
        ));

        _eventBus.emit(SystemError(
          source: 'DataSyncOrchestrator',
          error: e,
          stackTrace: stack,
          severity: ErrorSeverity.warning,
          recoverable: true,
        ));
      }
    });
  }

  /// 阶段 1: 首屏会话优先刷新
  Future<void> _phase1FirstScreen(CancellationToken token) async {
    imLog('📱 阶段1: 首屏会话优先刷新...', tag: _tag);
    _perfCollector?.startPhase(InitPhase.mamSync);

    final firstScreenJids = await _getFirstScreenConversationJids();
    if (firstScreenJids.isNotEmpty) {
      imLog('📱 首屏会话: ${firstScreenJids.length} 个', tag: _tag);

      final result = await _mamManager.fetchForConversations(
        firstScreenJids,
        token,
        priority: true,
      );

      imLog('📱 首屏 MAM 完成: $result', tag: _tag);
      _mucManager.markProcessedAll(firstScreenJids);
    }

    _updateProgress(_currentProgress.copyWith(
      currentStep: 'Roster + Bookmarks',
      completedSteps: 1,
    ));
  }

  /// 阶段 2: Roster + Bookmarks 并行同步
  Future<void> _phase2RosterAndBookmarks(CancellationToken token) async {
    imLog('🔄 阶段2: 后台同步 Roster + Bookmarks...', tag: _tag);

    _perfCollector?.startPhase(InitPhase.rosterSync);
    _perfCollector?.startPhase(InitPhase.bookmarksSync);

    // 并行执行
    final results = await Future.wait([
      // Roster 同步
      _rosterManager.syncRoster(token).then((result) {
        _perfCollector?.endPhase(InitPhase.rosterSync);
        return result;
      }),
      // Bookmarks 同步 + 加入群聊
      _syncBookmarksAndJoin(token).then((newJids) {
        _perfCollector?.endPhase(InitPhase.bookmarksSync);
        return newJids;
      }),
      // 同时拉取剩余历史会话的 MAM
      _fetchRemainingHistoricalMam(token),
    ]);

    final rosterResult = results[0] as RosterSyncResult;
    final newGroupJids = results[1] as Set<String>;

    imLog('🔄 Roster 结果: $rosterResult', tag: _tag);
    imLog('🔄 新发现群组: ${newGroupJids.length} 个', tag: _tag);

    // 批量获取单聊用户信息
    await _batchEnsureChatUsersInfo(token);

    _updateProgress(_currentProgress.copyWith(
      currentStep: '新会话 MAM',
      completedSteps: 2,
    ));
  }

  /// Bookmarks 同步 + 班级发现 + 加入群聊
  Future<Set<String>> _syncBookmarksAndJoin(CancellationToken token) async {
    // 1. 同步 Bookmarks
    final bookmarksResult = await _mucManager.syncBookmarks(token);
    if (!bookmarksResult.success) {
      return {};
    }

    token.throwIfCancelled();

    // 2. 班级发现
    // TODO: 暂时禁用，班级 API 返回空 classBareJid 且阻塞流程
    // await _classSyncManager.discoverAndSyncClasses(token);

    token.throwIfCancelled();

    // 3. 🔧 修复：从 Conversations 表补充缺失的 Groups
    // 场景：Bookmarks 返回 0 或班级 API 返回空时，确保本地群组记录存在
    final repairedCount = await _repairMissingGroups();
    if (repairedCount > 0) {
      imLog('🔧 从 Conversations 修复了 $repairedCount 个群组', tag: _tag);
    }

    token.throwIfCancelled();

    // 4. 加入群聊
    final groups = await _mucManager.getAllGroups();
    imLog('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━', tag: _tag);
    imLog('🔍 准备加入群聊', tag: _tag);
    imLog('   groups.length: ${groups.length}', tag: _tag);
    if (groups.isEmpty) {
      imLog('   ⚠️ 没有群组需要加入', tag: _tag);
      imLog('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━', tag: _tag);
    } else {
      final currentJid = _getCurrentUserBareJid?.call();
      imLog('   currentJid: $currentJid', tag: _tag);
      if (currentJid == null || currentJid.isEmpty) {
        imLog('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━', tag: _tag);
        throw StateError('无法加入群聊：当前用户 JID 为空，请检查连接状态');
      }

      final nickname = _extractLocalpart(currentJid);
      imLog('   nickname: $nickname', tag: _tag);
      if (nickname == null || nickname.isEmpty) {
        imLog('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━', tag: _tag);
        throw StateError('无法加入群聊：从 JID "$currentJid" 提取 localpart 失败');
      }

      for (final g in groups) {
        imLog('   → ${g.name} (${g.roomBareJid})', tag: _tag);
      }
      imLog('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━', tag: _tag);

      final joinResult = await _mucManager.joinGroups(
        groups,
        nickname,
        token,
        concurrent: 5,
      );

      imLog('🚪 群聊加入完成: $joinResult', tag: _tag);
    }

    // 返回新发现的群组 JID
    return await _mucManager.getNewGroupJids();
  }

  /// 阶段 3: 新会话 MAM 拉取
  Future<void> _phase3NewConversationsMam(CancellationToken token) async {
    // 获取所有新发现的会话（Roster + Bookmarks）
    final rosterJids = _rosterManager.getCachedRoster();
    final groupJids = await _mucManager.getNewGroupJids();

    // 合并并过滤已处理的
    final processedJids = <String>{};
    final allNewJids = <String>[];

    for (final entry in await rosterJids) {
      if (!processedJids.contains(entry.bareJid)) {
        allNewJids.add(entry.bareJid);
        processedJids.add(entry.bareJid);
      }
    }
    allNewJids.addAll(groupJids);

    if (allNewJids.isNotEmpty) {
      imLog('🆕 阶段3: 发现 ${allNewJids.length} 个新会话，拉取 MAM...', tag: _tag);
      await _mamManager.fetchForConversations(allNewJids, token, priority: false);
    }

    _perfCollector?.endPhase(InitPhase.mamSync);

    _updateProgress(_currentProgress.copyWith(
      currentStep: '后台任务',
      completedSteps: 3,
    ));
  }

  /// 阶段 4: 后台任务（不阻塞主流程）
  void _phase4BackgroundTasks(CancellationToken token) {
    // 班级成员同步（异步）
    _classSyncManager.syncGroupMembersBackground(token).then((result) {
      imLog('👥 成员同步完成: $result', tag: _tag);
    }).catchError((e) {
      imLogWarn('👥 成员同步失败: $e', tag: _tag);
    });

    // 待处理消息发送 + 失败消息重试（异步）
    // 包括：pendingSend 状态（上传完成未发送）+ failed 状态（发送失败可重试）
    _retryManager.retryAllPendingMessages(token).then((result) {
      if (result.hasSuccess || result.failCount > 0) {
        imLog('📨 消息处理完成: $result', tag: _tag);
      }
    }).catchError((e) {
      imLogWarn('📨 消息处理失败: $e', tag: _tag);
    });

    // MAM 完整性同步（时间片分段补全 + Gap Detection）
    _mamManager.startFullSync().then((_) {
      imLog('📚 MAM 完整性同步已启动', tag: _tag);
    }).catchError((e) {
      imLogWarn('📚 MAM 完整性同步启动失败: $e', tag: _tag);
    });
  }

  // ==========================================================================
  // 辅助方法
  // ==========================================================================

  /// 获取首屏会话 JID 列表
  Future<List<String>> _getFirstScreenConversationJids() async {
    try {
      final conversations = await _conversationsDao.getAllConversations();
      if (conversations.isEmpty) {
        imLog('⚠️ 数据库没有会话，跳过首屏 MAM 同步', tag: _tag);
        return [];
      }

      // 按优先级排序：置顶优先，然后按最后消息时间
      final sorted = conversations.toList()
        ..sort((a, b) {
          if (a.isPinned && !b.isPinned) return -1;
          if (!a.isPinned && b.isPinned) return 1;
          return b.lastMessageTimestamp.compareTo(a.lastMessageTimestamp);
        });

      return sorted.take(_firstScreenLimit).map((c) => c.bareJid).toList();
    } catch (e) {
      imLogWarn('获取首屏会话失败: $e', tag: _tag);
      return [];
    }
  }

  /// 拉取剩余历史会话的 MAM
  Future<void> _fetchRemainingHistoricalMam(CancellationToken token) async {
    try {
      final conversations = await _conversationsDao.getAllConversations();
      final firstScreenJids = await _getFirstScreenConversationJids();
      final firstScreenSet = firstScreenJids.toSet();

      // 过滤掉首屏已处理的
      final remaining = conversations
          .where((c) => !firstScreenSet.contains(c.bareJid))
          .map((c) => c.bareJid)
          .toList();

      if (remaining.isEmpty) {
        imLog('📥 无剩余历史会话需要刷新', tag: _tag);
        return;
      }

      imLog('📥 拉取 ${remaining.length} 个剩余历史会话 MAM...', tag: _tag);
      await _mamManager.fetchForConversations(remaining, token, priority: false);
    } catch (e) {
      imLogWarn('拉取剩余历史 MAM 失败: $e', tag: _tag);
    }
  }

  /// 批量获取单聊用户信息
  Future<void> _batchEnsureChatUsersInfo(CancellationToken token) async {
    final batchFetcher = _batchEnsureUsersInfo;
    if (batchFetcher == null) return;

    try {
      token.throwIfCancelled();

      final rosters = await _rosterManager.getCachedRoster();
      final bareJids = rosters.map((r) => r.bareJid).toList();

      if (bareJids.isNotEmpty) {
        imLog('🔄 批量获取 ${bareJids.length} 个单聊用户信息', tag: _tag);
        await batchFetcher(bareJids);
      }
    } catch (e) {
      if (e is! CancelledException) {
        imLogWarn('批量获取用户信息失败: $e', tag: _tag);
      }
    }
  }

  /// 清理过期的撤回消息原文
  void _cleanupExpiredRetractedOriginals() {
    final dao = _retractedOriginalsDao;
    if (dao == null) return;

    Future(() async {
      try {
        final deletedCount = await dao.cleanupExpired();
        if (deletedCount > 0) {
          imLog('🧹 清理了 $deletedCount 条过期的撤回原文', tag: _tag);
        }
      } catch (e) {
        imLogWarn('清理撤回原文失败: $e', tag: _tag);
      }
    });
  }

  /// 🔧 修复：批量修复空 lastMessage 的会话
  ///
  /// 场景：
  /// - Bookmarks 同步创建会话时 lastMessage 为空
  /// - MAM 同步消息后 lastMessage 元数据未正确更新
  /// - 用户进入聊天后看到消息但列表显示"暂无消息"
  ///
  /// 策略：
  /// 1. 获取所有会话
  /// 2. 筛选 lastMessage 为空或 lastMessageTimestamp == 0 的会话
  /// 3. 从 Messages 表查询每个会话的最新消息
  /// 4. 批量更新会话元数据
  Future<void> _repairEmptyLastMessages() async {
    try {
      final conversations = await _conversationsDao.getAllConversations();
      int repairedCount = 0;

      for (final conv in conversations) {
        // 检查是否需要修复：lastMessageBody 为空或时间戳为 0
        final needsRepair = (conv.lastMessageBody.isEmpty) ||
            (conv.lastMessageTimestamp == 0);

        if (!needsRepair) {
          continue;
        }

        // 查询该会话的最新消息
        final latestMessage = await _messagesDao.getLastMessage(conv.bareJid);
        if (latestMessage == null) {
          // 没有消息，无需修复
          continue;
        }

        // 生成 lastMessage 预览文本
        final preview = _generateMessagePreview(latestMessage);

        // 更新会话元数据（使用 force=true 跳过时间戳比较）
        await _conversationsDao.updateLastMessage(
          conv.bareJid,
          preview,
          latestMessage.timestamp,
          force: true,
        );

        repairedCount++;
      }

      if (repairedCount > 0) {
        imLogSuccess('🔧 已修复 $repairedCount 个会话的 lastMessage', tag: _tag);
      }
    } catch (e) {
      imLogWarn('修复 lastMessage 失败: $e', tag: _tag);
    }
  }

  /// 生成消息预览文本
  String _generateMessagePreview(Message message) {
    // 如果是媒体消息，显示类型标签
    if (message.fileUrl != null && message.fileUrl!.isNotEmpty) {
      final mimeType = message.mimeType ?? '';
      if (mimeType.startsWith('image/')) {
        return '[图片]';
      } else if (mimeType.startsWith('video/')) {
        return '[视频]';
      } else if (mimeType.startsWith('audio/')) {
        return '[语音]';
      } else {
        return '[文件]';
      }
    }

    // 文本消息：取前 50 个字符
    final body = message.body;
    if (body.length > 50) {
      return '${body.substring(0, 50)}...';
    }
    return body;
  }

  /// 检查是否应该中止
  bool _shouldAbort(CancellationToken token) {
    return _isDisposed || token.isCancelled;
  }

  /// 从 JID 提取 localpart
  String? _extractLocalpart(String jid) {
    final atIndex = jid.indexOf('@');
    if (atIndex > 0) {
      return jid.substring(0, atIndex);
    }
    return null;
  }

  /// 更新同步进度
  void _updateProgress(SyncProgress progress) {
    _currentProgress = progress;
    _progressController.add(progress);
  }

  // ==========================================================================
  // Groups 修复逻辑
  // ==========================================================================

  /// 从 Conversations 表修复缺失的 Groups
  ///
  /// 🔧 修复：当 Bookmarks 返回 0 或 班级 API 返回空时，
  /// 从 Conversations 表中的群聊会话反向填充 Groups 表。
  ///
  /// 场景：
  /// 1. 用户之前有群聊会话，但 Bookmarks 未正确保存到服务器
  /// 2. 班级 API 返回空的 classBareJid
  /// 3. 需要确保本地群组记录存在，以便后续加入群聊
  ///
  /// 调用时机：Phase 2 Bookmarks 同步后、加入群聊前
  Future<int> _repairMissingGroups() async {
    try {
      final conversations = await _conversationsDao.getAllConversations();
      int repairedCount = 0;

      for (final conv in conversations) {
        // 检查是否是群聊 JID
        if (!JidHelper.isGroupJid(conv.bareJid)) {
          continue;
        }

        // 检查 Groups 表中是否已存在
        final existingGroup = await _groupsDao.getGroup(conv.bareJid);
        if (existingGroup != null) {
          continue;
        }

        // Groups 表中不存在，从 Conversations 反向填充
        final groupName = JidHelper.getJidLocalpart(conv.bareJid) ?? conv.bareJid;
        await _groupsDao.upsertGroup(GroupsCompanion(
          roomBareJid: Value(conv.bareJid),
          // 使用 JID localpart 作为临时名称，后续由业务 API 更新
          name: Value(groupName),
          // 标记为未加入，等待后续 rejoin
          isJoined: const Value(false),
        ));

        repairedCount++;
        imLog('🔧 修复缺失群组: ${conv.bareJid} ($groupName)', tag: _tag);
      }

      if (repairedCount > 0) {
        imLogSuccess('✅ 修复了 $repairedCount 个缺失的群组', tag: _tag);
      }

      return repairedCount;
    } catch (e) {
      imLogWarn('修复缺失群组失败: $e', tag: _tag);
      return 0;
    }
  }
}
