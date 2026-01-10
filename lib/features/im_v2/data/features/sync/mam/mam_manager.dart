/// MAM 历史管理器
///
/// 统一的 MAM 消息同步入口，包含：
/// - MAM 历史请求（XEP-0313）
/// - 首屏消息加载（批量并发）
/// - 完整性同步（时间片分段）
/// - Gap Detection（事件驱动）
/// - 会话同步管理
///
/// 架构位置：
/// ```
/// DataSyncOrchestrator
///          ↓
/// MamManager
///   ├── fetchForConversations()  ← 首屏加载
///   ├── startFullSync()          ← 后台完整同步
///   └── checkForGaps()           ← Gap 检测
///          ↓
/// MamTaskExecutor + MamGapDetector（内部组件）
/// ```
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/async/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/module/send_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/features/sync/mam/mam_task_executor.dart';
import 'package:arise_edx/features/im_v2/data/features/sync/mam/mam_gap_detector.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversation_sync_meta_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/mam_sync_tasks_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/messages_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/groups_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/roster_dao.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/core/http/network_info.dart';

// 重新导出 Gap 检测相关类型
export 'package:arise_edx/features/im_v2/data/features/sync/mam/mam_gap_detector.dart'
    show GapDetectionResult;

// ============================================================================
// 抽象接口
// ============================================================================

/// MAM 历史管理器接口
///
/// 定义 MAM 请求执行的契约
abstract class MamManager {
  /// 请求单聊 MAM 历史
  ///
  /// [bareJid] 对方 JID
  /// [afterId] 增量同步：获取此 stanzaId 之后的消息
  /// [beforeId] 首次同步：获取此 stanzaId 之前的消息（空字符串表示最新）
  /// [max] 最大消息数
  Future<MamRequestResult> requestChatMam({
    required String bareJid,
    String? afterId,
    String? beforeId,
    int? max,
  });

  /// 请求群聊 MAM 历史
  ///
  /// [mucBareJid] 群聊 JID
  /// 其他参数同上
  Future<MamRequestResult> requestMucMam({
    required String mucBareJid,
    String? afterId,
    String? beforeId,
    int? max,
  });

  /// 批量拉取 MAM（首屏加载）
  ///
  /// 自动区分单聊和群聊，并发控制，增量同步
  ///
  /// [jids] 会话 JID 列表
  /// [token] 取消令牌
  /// [priority] 是否优先（影响并发数和延迟）
  Future<MamBatchResult> fetchForConversations(
    List<String> jids,
    CancellationToken token, {
    bool priority = false,
  });

  // ============ 完整性同步 API ============

  /// 启动完整性同步（后台任务）
  ///
  /// 执行时间片分段同步，适用于长时间离线后的消息补全
  Future<void> startFullSync();

  /// 停止完整性同步
  void stopFullSync();

  /// 是否正在进行完整性同步
  bool get isFullSyncRunning;

  // ============ Gap Detection API ============

  /// 检测消息空洞
  ///
  /// 事件驱动模式：比较本地与服务器的最新消息 ID，发现差异时创建补全任务
  Future<GapDetectionResult> checkForGaps();

  /// P1-2: 应用进入后台时记录时间
  void onAppPaused();

  /// 应用恢复时触发 Gap 检测
  Future<void> onAppResumed();

  /// P1-3: 请求暂停 MAM 任务执行
  void requestPauseExecution();

  /// P1-3: 恢复 MAM 任务执行
  void resumeExecution();

  /// P1-3: 保存当前任务进度
  Future<void> saveCurrentTaskProgress();

  /// 启动 Gap Detection（标记就绪）
  void startGapDetection();

  /// 停止 Gap Detection
  void stopGapDetection();

  // ============ 会话管理 API ============

  /// 群聊重入处理
  ///
  /// 重置同步起点，取消所有未完成任务
  Future<void> onRejoinedRoom(String roomJid);

  /// 会话删除时清理同步数据
  Future<void> onConversationDeleted(String bareJid);

  /// 释放资源
  void dispose();
}

// ============================================================================
// 数据类
// ============================================================================

/// MAM 请求结果
class MamRequestResult {
  /// 是否成功
  final bool success;

  /// 会话 JID
  final String jid;

  /// 是否增量同步（使用 afterId）
  final bool isIncremental;

  /// 错误信息（失败时）
  final String? error;

  const MamRequestResult._({
    required this.success,
    required this.jid,
    required this.isIncremental,
    this.error,
  });

  factory MamRequestResult.success({
    required String jid,
    required bool isIncremental,
  }) {
    return MamRequestResult._(
      success: true,
      jid: jid,
      isIncremental: isIncremental,
    );
  }

  factory MamRequestResult.failure({
    required String jid,
    required String error,
  }) {
    return MamRequestResult._(
      success: false,
      jid: jid,
      isIncremental: false,
      error: error,
    );
  }
}

/// MAM 批量拉取结果
class MamBatchResult {
  /// 成功的会话数
  final int successCount;

  /// 失败的会话数
  final int failureCount;

  /// 单聊请求数
  final int chatCount;

  /// 群聊请求数
  final int mucCount;

  /// 耗时
  final Duration duration;

  const MamBatchResult({
    required this.successCount,
    required this.failureCount,
    required this.chatCount,
    required this.mucCount,
    required this.duration,
  });

  /// 总请求数
  int get totalCount => successCount + failureCount;

  /// 是否全部成功
  bool get allSucceeded => failureCount == 0 && successCount > 0;

  @override
  String toString() =>
      'MamBatchResult(success: $successCount, fail: $failureCount, chat: $chatCount, muc: $mucCount)';
}

// ============================================================================
// 实现类
// ============================================================================

/// MAM 历史管理器实现
class MamManagerImpl implements MamManager {
  // ============ 核心依赖 ============
  final SendCoordinator _sendCoordinator;
  final ConversationSyncMetaDao _syncMetaDao;
  final ImConfig _config;
  final EventBus _eventBus;

  // ============ 扩展依赖（完整性同步）============
  final MamSyncTasksDao _tasksDao;
  final ConversationsDao _conversationsDao;
  final MessagesDao _messagesDao;
  final GroupsDao _groupsDao;
  final RosterDao _rosterDao;
  final NetworkInfo? _networkInfo;

  /// 数据库刷新回调
  final Future<void> Function()? _flushCallback;

  // ============ 内部组件 ============
  late final MamTaskExecutor _taskExecutor;
  late final MamGapDetector _gapDetector;

  // ============ 状态 ============
  /// 是否正在运行完整性同步
  bool _isRunning = false;

  /// 是否已 dispose
  bool _isDisposed = false;

  /// 是否网络可用
  bool _isNetworkAvailable = true;

  /// 是否因网络问题暂停
  bool _isPausedForNetwork = false;

  /// 网络状态订阅
  StreamSubscription<NetworkStatus>? _networkSubscription;

  /// 网络状态防抖定时器
  Timer? _networkDebounceTimer;
  static const _networkDebounceDelay = Duration(milliseconds: 500);

  /// 日志标签
  static const String _tag = 'MamManager';

  /// MUC MAM 请求失败重试次数
  static const int _mucRetryCount = 1;

  MamManagerImpl({
    required SendCoordinator sendCoordinator,
    required ConversationSyncMetaDao syncMetaDao,
    required ImConfig config,
    required EventBus eventBus,
    required MamSyncTasksDao tasksDao,
    required ConversationsDao conversationsDao,
    required MessagesDao messagesDao,
    required GroupsDao groupsDao,
    required RosterDao rosterDao,
    NetworkInfo? networkInfo,
    Future<void> Function()? flushCallback,
  })  : _sendCoordinator = sendCoordinator,
        _syncMetaDao = syncMetaDao,
        _config = config,
        _eventBus = eventBus,
        _tasksDao = tasksDao,
        _conversationsDao = conversationsDao,
        _messagesDao = messagesDao,
        _groupsDao = groupsDao,
        _rosterDao = rosterDao,
        _networkInfo = networkInfo,
        _flushCallback = flushCallback {
    _initializeComponents();
    _subscribeToNetworkStatus();
  }

  /// 初始化内部组件
  void _initializeComponents() {
    _taskExecutor = MamTaskExecutor(
      sendCoordinator: _sendCoordinator,
      eventBus: _eventBus,
      tasksDao: _tasksDao,
      syncMetaDao: _syncMetaDao,
      config: _config,
      checkNetworkAvailable: _checkNetworkAvailable,
      onNetworkPaused: (paused) => _isPausedForNetwork = paused,
      flushCallback: _flushCallback,
    );

    _gapDetector = MamGapDetector(
      sendCoordinator: _sendCoordinator,
      eventBus: _eventBus,
      tasksDao: _tasksDao,
      syncMetaDao: _syncMetaDao,
      config: _config,
      executePendingTasksCallback: _executePendingTasks,
      isSyncRunning: () => _isRunning,
    );
  }

  /// 订阅网络状态变化
  void _subscribeToNetworkStatus() {
    if (_networkInfo == null) return;

    _networkSubscription = _networkInfo.networkStatusStream.listen((status) {
      _networkDebounceTimer?.cancel();
      _networkDebounceTimer = Timer(_networkDebounceDelay, () {
        if (_isDisposed) return;

        final wasAvailable = _isNetworkAvailable;
        _isNetworkAvailable = (status == NetworkStatus.connected);

        if (!wasAvailable && _isNetworkAvailable) {
          imLog('🌐 网络恢复，尝试恢复同步...', tag: _tag);
          _onNetworkRestored();
        } else if (wasAvailable && !_isNetworkAvailable) {
          imLog('🌐 网络断开，暂停同步', tag: _tag);
          _isPausedForNetwork = true;
        }
      });
    });
  }

  /// 网络恢复时的处理
  Future<void> _onNetworkRestored() async {
    if (!_isPausedForNetwork) return;
    _isPausedForNetwork = false;

    final failedTasks = await _tasksDao.getFailedTasksForRetry();
    if (failedTasks.isNotEmpty) {
      imLog('🌐 网络恢复，重试 ${failedTasks.length} 个失败任务', tag: _tag);
      _executePendingTasks();
    }
  }

  /// 检查网络是否可用
  Future<bool> _checkNetworkAvailable() async {
    if (_networkInfo == null) return true;
    return await _networkInfo.isConnected;
  }

  /// 执行待处理的任务
  Future<void> _executePendingTasks() async {
    final pendingTasks = await _tasksDao.getAllPendingTasks();
    if (pendingTasks.isEmpty) return;

    _isRunning = true;
    try {
      await _taskExecutor.executeTasks(pendingTasks);
      await _flushCallback?.call();
    } finally {
      _isRunning = false;
    }
  }

  @override
  Future<MamRequestResult> requestChatMam({
    required String bareJid,
    String? afterId,
    String? beforeId,
    int? max,
  }) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    final isIncremental = afterId != null && afterId.isNotEmpty;

    try {
      imLog(
        '📥 单聊MAM请求: jid=$normalizedJid, ${isIncremental ? "afterId=$afterId" : "首次同步"}',
        tag: _tag,
      );

      await _sendCoordinator.requestMamHistory(
        with_: normalizedJid,
        max: max ?? _config.mamInitialSyncLimit,
        afterId: isIncremental ? afterId : null,
        beforeId: isIncremental ? null : (beforeId ?? ''),
      );

      return MamRequestResult.success(
        jid: normalizedJid,
        isIncremental: isIncremental,
      );
    } catch (e, stack) {
      imLogError('单聊 MAM 请求失败 ($normalizedJid)',
          tag: _tag, error: e, stackTrace: stack);
      return MamRequestResult.failure(
        jid: normalizedJid,
        error: e.toString(),
      );
    }
  }

  @override
  Future<MamRequestResult> requestMucMam({
    required String mucBareJid,
    String? afterId,
    String? beforeId,
    int? max,
  }) async {
    final normalizedJid = JidHelper.normalizeBareJid(mucBareJid);
    final isIncremental = afterId != null && afterId.isNotEmpty;

    for (var attempt = 0; attempt <= _mucRetryCount; attempt++) {
      try {
        imLog(
          '📥 群聊MAM请求: jid=$normalizedJid, ${isIncremental ? "afterId=$afterId" : "首次同步"}${attempt > 0 ? " (重试 $attempt)" : ""}',
          tag: _tag,
        );

        await _sendCoordinator.requestMucMamHistory(
          mucBareJid: normalizedJid,
          max: max ?? _config.mamInitialSyncLimit,
          afterId: isIncremental ? afterId : null,
          beforeId: isIncremental ? null : (beforeId ?? ''),
        );

        return MamRequestResult.success(
          jid: normalizedJid,
          isIncremental: isIncremental,
        );
      } catch (e, stack) {
        // 检查是否是权限错误，可以重试
        final isForbidden = e.toString().toLowerCase().contains('forbidden') ||
            e.toString().contains('403') ||
            e.toString().contains('not-allowed');

        if (isForbidden && attempt < _mucRetryCount) {
          imLogWarn('群聊 MAM 请求被拒绝 ($normalizedJid)，等待后重试...',
              tag: _tag);
          await Future.delayed(const Duration(seconds: 1));
          continue;
        }

        imLogError('群聊 MAM 请求失败 ($normalizedJid)',
            tag: _tag, error: e, stackTrace: stack);
        return MamRequestResult.failure(
          jid: normalizedJid,
          error: e.toString(),
        );
      }
    }

    // 不应该到达这里
    return MamRequestResult.failure(
      jid: normalizedJid,
      error: 'Unexpected error',
    );
  }

  @override
  Future<MamBatchResult> fetchForConversations(
    List<String> jids,
    CancellationToken token, {
    bool priority = false,
  }) async {
    if (jids.isEmpty) {
      return const MamBatchResult(
        successCount: 0,
        failureCount: 0,
        chatCount: 0,
        mucCount: 0,
        duration: Duration.zero,
      );
    }

    final stopwatch = Stopwatch()..start();
    imLog('📥 批量 MAM 开始: ${jids.length} 个会话', tag: _tag);

    // 分离单聊和群聊
    final chatJids = <String>[];
    final mucJids = <String>[];

    for (final jid in jids) {
      if (JidHelper.isGroupJid(jid)) {
        mucJids.add(jid);
      } else {
        chatJids.add(jid);
      }
    }

    // 优先会话用更高的并发数
    final batchSize = priority ? 10 : _config.mamBatchConcurrency;
    final delayMs = priority ? 50 : _config.mamBatchDelayMs;

    int successCount = 0;
    int failureCount = 0;

    // 单聊和群聊并发拉取
    final results = await Future.wait([
      _batchFetch(chatJids, batchSize, delayMs, _fetchChatMam, token),
      _batchFetch(mucJids, batchSize, delayMs, _fetchMucMam, token),
    ]);

    for (final result in results) {
      successCount += result.$1;
      failureCount += result.$2;
    }

    // 等待数据库写入完成
    await _flushCallback?.call();

    stopwatch.stop();

    final result = MamBatchResult(
      successCount: successCount,
      failureCount: failureCount,
      chatCount: chatJids.length,
      mucCount: mucJids.length,
      duration: stopwatch.elapsed,
    );

    imLogSuccess('📥 批量 MAM 完成: $result (${stopwatch.elapsedMilliseconds}ms)',
        tag: _tag);

    return result;
  }

  /// 批量拉取（带并发控制）
  Future<(int success, int fail)> _batchFetch(
    List<String> jids,
    int batchSize,
    int delayMs,
    Future<bool> Function(String, CancellationToken) fetchFn,
    CancellationToken token,
  ) async {
    int success = 0;
    int fail = 0;

    for (var i = 0; i < jids.length; i += batchSize) {
      token.throwIfCancelled();

      final batch = jids.skip(i).take(batchSize).toList();
      final results = await Future.wait(
        batch.map((jid) => fetchFn(jid, token)),
      );

      for (final r in results) {
        if (r) {
          success++;
        } else {
          fail++;
        }
      }

      // 批次间延迟
      if (i + batchSize < jids.length) {
        await Future.delayed(Duration(milliseconds: delayMs));
      }
    }

    return (success, fail);
  }

  /// 拉取单聊 MAM（使用增量策略）
  Future<bool> _fetchChatMam(String bareJid, CancellationToken token) async {
    try {
      token.throwIfCancelled();

      final normalizedJid = JidHelper.normalizeBareJid(bareJid);
      final meta = await _syncMetaDao.get(normalizedJid);
      final lastStanzaId = meta?.lastOnlineStanzaId;

      final result = await requestChatMam(
        bareJid: normalizedJid,
        afterId: (lastStanzaId?.isNotEmpty == true) ? lastStanzaId : null,
        beforeId: (lastStanzaId?.isNotEmpty != true) ? '' : null,
      );

      return result.success;
    } on CancelledException {
      rethrow;
    } catch (e) {
      return false;
    }
  }

  /// 拉取群聊 MAM（使用增量策略）
  Future<bool> _fetchMucMam(String mucBareJid, CancellationToken token) async {
    try {
      token.throwIfCancelled();

      final normalizedJid = JidHelper.normalizeBareJid(mucBareJid);
      final meta = await _syncMetaDao.get(normalizedJid);
      final lastStanzaId = meta?.lastOnlineStanzaId;

      final result = await requestMucMam(
        mucBareJid: normalizedJid,
        afterId: (lastStanzaId?.isNotEmpty == true) ? lastStanzaId : null,
        beforeId: (lastStanzaId?.isNotEmpty != true) ? '' : null,
      );

      return result.success;
    } on CancelledException {
      rethrow;
    } catch (e) {
      return false;
    }
  }

  // ===========================================================================
  // 完整性同步 API 实现
  // ===========================================================================

  @override
  bool get isFullSyncRunning => _isRunning;

  @override
  Future<void> startFullSync() async {
    if (_isRunning) {
      imLogWarn('⚠️ 同步已在进行中', tag: _tag);
      return;
    }

    _isRunning = true;
    imLog('🔄 开始 MAM 完整性同步...', tag: _tag);

    try {
      await _initializeSyncMeta();
      await _createTimeSliceTasks();

      final pendingTasks = await _tasksDao.getAllPendingTasks();
      imLog('🔄 找到 ${pendingTasks.length} 个待处理任务', tag: _tag);

      await _taskExecutor.executeTasks(pendingTasks);

      if (_flushCallback != null) {
        await _flushCallback().timeout(
          const Duration(seconds: 30),
          onTimeout: () => imLogWarn('⚠️ flush 超时，继续执行', tag: _tag),
        );
      }

      imLogSuccess('✅ MAM 同步完成', tag: _tag);
      _gapDetector.startGapDetection();

      final deletedCount = await _tasksDao.cleanupOldTasks();
      if (deletedCount > 0) {
        imLog('🗑️ 清理了 $deletedCount 个旧任务', tag: _tag);
      }
    } catch (e, stack) {
      imLogError('❌ MAM 同步失败', tag: _tag, error: e, stackTrace: stack);
      _eventBus.emit(SystemError(
        source: 'MamManager',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
    } finally {
      _isRunning = false;
    }
  }

  @override
  void stopFullSync() {
    _isRunning = false;
    _gapDetector.stopGapDetection();
    imLog('🔄 MAM 完整性同步已停止', tag: _tag);
  }

  /// 初始化同步元数据
  Future<void> _initializeSyncMeta() async {
    final existingMeta = await _syncMetaDao.getAllEnabled();
    if (existingMeta.isNotEmpty) {
      imLog('📊 已有 ${existingMeta.length} 个同步元数据', tag: _tag);
      return;
    }

    imLog('📊 初始化同步元数据...', tag: _tag);
    final conversations = await _conversationsDao.getAllConversations();
    final conversationData = conversations
        .map((c) => (conversationBareJid: c.bareJid, updatedAt: c.updatedAt))
        .toList();

    await _syncMetaDao.initFromConversations(conversationData);
    imLog('📊 初始化了 ${conversationData.length} 个同步元数据', tag: _tag);
  }

  /// 创建时间片任务
  Future<void> _createTimeSliceTasks() async {
    final now = DateTime.now().toUtc();
    final allJids = <String>{};

    // 收集所有会话 JID
    final rosters = await _rosterDao.getAll();
    allJids.addAll(rosters.map((r) => r.bareJid));

    final groups = await _groupsDao.getAllGroups();
    allJids.addAll(groups.map((g) => g.roomBareJid));

    final conversations = await _conversationsDao.getAllConversations();
    allJids.addAll(conversations.map((c) => c.bareJid));

    imLog('🔄 需要同步 ${allJids.length} 个会话', tag: _tag);

    for (final rawBareJid in allJids) {
      final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);
      await _syncMetaDao.ensureExists(conversationBareJid);
      final meta = await _syncMetaDao.get(conversationBareJid);

      // 检查进行中的同步
      if (meta != null && meta.isSyncInProgress) {
        await _handleInProgressSync(meta, now);
        continue;
      }

      final lastSyncedUntil = meta?.lastSyncedUntil;
      DateTime rangeStartTime;

      if (lastSyncedUntil != null) {
        rangeStartTime = lastSyncedUntil;
      } else {
        final lastMessage = await _messagesDao.getLastMessage(conversationBareJid);
        if (lastMessage != null) {
          rangeStartTime = DateTime.fromMillisecondsSinceEpoch(
              lastMessage.timestamp, isUtc: true);
        } else {
          rangeStartTime = now.subtract(const Duration(days: 1));
        }
      }

      // 检查是否已有未完成任务
      final existingTask = await _tasksDao.getPendingTask(conversationBareJid);
      if (existingTask != null) {
        final gapStart = existingTask.rangeEndTime;
        if (gapStart.isBefore(now)) {
          await _tasksDao.createTask(
            conversationBareJid: conversationBareJid,
            rangeStartTime: gapStart,
            rangeEndTime: now,
          );
        }
        continue;
      }

      if (!rangeStartTime.isBefore(now)) continue;

      // 判断是否需要分段同步
      final duration = now.difference(rangeStartTime);
      if (duration.inDays > _config.mamCatchupDays) {
        await _createSegmentedTasks(conversationBareJid, rangeStartTime, now);
      } else {
        await _tasksDao.createTask(
          conversationBareJid: conversationBareJid,
          rangeStartTime: rangeStartTime,
          rangeEndTime: now,
        );
      }
    }
  }

  /// 创建分段同步任务
  Future<void> _createSegmentedTasks(
    String conversationBareJid,
    DateTime rangeStart,
    DateTime rangeEnd,
  ) async {
    const segmentDuration = Duration(days: 7);
    final totalDays = rangeEnd.difference(rangeStart).inDays;

    imLog('📊 会话 $conversationBareJid 离线 $totalDays 天，使用分段同步', tag: _tag);

    var currentStart = rangeStart;

    while (currentStart.isBefore(rangeEnd)) {
      final currentEnd = currentStart.add(segmentDuration);
      final actualEnd = currentEnd.isAfter(rangeEnd) ? rangeEnd : currentEnd;

      await _tasksDao.createTask(
        conversationBareJid: conversationBareJid,
        rangeStartTime: currentStart,
        rangeEndTime: actualEnd,
      );

      currentStart = actualEnd;
    }

    // P1-1 修复: 使用实际的最终目标时间，而非第一段结束时间
    // 这样中断恢复时可以正确计算剩余任务
    await _syncMetaDao.startSegmentedSync(
      conversationBareJid,
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
    );
  }

  /// 处理进行中的同步
  Future<void> _handleInProgressSync(dynamic meta, DateTime now) async {
    final conversationBareJid = meta.conversationBareJid as String;
    imLog('🔄 会话 $conversationBareJid 有进行中的同步', tag: _tag);

    final existingTask = await _tasksDao.getPendingTask(conversationBareJid);
    if (existingTask != null) {
      final gapStart = existingTask.rangeEndTime;
      if (gapStart.isBefore(now)) {
        await _tasksDao.createTask(
          conversationBareJid: conversationBareJid,
          rangeStartTime: gapStart,
          rangeEndTime: now,
        );
      }
      return;
    }

    if (meta.currentSyncCursor != null && meta.currentSyncRangeEnd != null) {
      await _tasksDao.createTask(
        conversationBareJid: conversationBareJid,
        rangeStartTime: meta.currentSyncRangeStart ??
            meta.lastSyncedUntil ??
            now.subtract(const Duration(days: 1)),
        rangeEndTime: meta.currentSyncRangeEnd!,
      );
    } else {
      imLogWarn('⚠️ 会话 $conversationBareJid 同步状态异常，重置', tag: _tag);
      await _syncMetaDao.resetSyncProgress(conversationBareJid);
    }
  }

  // ===========================================================================
  // Gap Detection API 实现
  // ===========================================================================

  @override
  Future<GapDetectionResult> checkForGaps() => _gapDetector.checkForGaps();

  @override
  void onAppPaused() {
    _gapDetector.onAppPaused();
    // P1-3: 同时请求暂停任务执行
    _taskExecutor.requestPause();
  }

  @override
  Future<void> onAppResumed() async {
    // P1-3: 恢复任务执行
    _taskExecutor.resumeExecution();
    await _gapDetector.onAppResumed();
  }

  @override
  void requestPauseExecution() => _taskExecutor.requestPause();

  @override
  void resumeExecution() => _taskExecutor.resumeExecution();

  @override
  Future<void> saveCurrentTaskProgress() => _taskExecutor.saveCurrentProgress();

  @override
  void startGapDetection() => _gapDetector.startGapDetection();

  @override
  void stopGapDetection() => _gapDetector.stopGapDetection();

  // ===========================================================================
  // 会话管理 API 实现
  // ===========================================================================

  @override
  Future<void> onRejoinedRoom(String roomJid) async {
    final roomBareJid = JidHelper.normalizeBareJid(roomJid);
    imLog('🔄 群聊重入 - $roomBareJid', tag: _tag);

    await _tasksDao.cancelAllForConversation(roomBareJid);
    await _syncMetaDao.reset(roomBareJid);
    await _syncMetaDao.updateLastSyncedUntil(roomBareJid, DateTime.now().toUtc());
  }

  @override
  Future<void> onConversationDeleted(String rawBareJid) async {
    final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);
    imLog('🗑️ 清理会话同步数据 $conversationBareJid', tag: _tag);

    try {
      final cancelledCount =
          await _tasksDao.cancelAllForConversation(conversationBareJid);
      if (cancelledCount > 0) {
        imLog('🗑️ 取消 $cancelledCount 个同步任务', tag: _tag);
      }

      final deletedCount =
          await _tasksDao.deleteAllForConversation(conversationBareJid);
      if (deletedCount > 0) {
        imLog('🗑️ 删除 $deletedCount 个同步任务', tag: _tag);
      }

      await _syncMetaDao.reset(conversationBareJid);
      imLog('🗑️ 已清理同步元数据', tag: _tag);
    } catch (e) {
      imLogWarn('⚠️ 清理会话同步数据失败', tag: _tag, error: e);
    }
  }

  // ===========================================================================
  // 资源清理
  // ===========================================================================

  @override
  void dispose() {
    _isDisposed = true;
    _isRunning = false;

    _networkSubscription?.cancel();
    _networkDebounceTimer?.cancel();

    _taskExecutor.dispose();
    _gapDetector.dispose();

    imLog('MamManager disposed', tag: _tag);
  }
}
