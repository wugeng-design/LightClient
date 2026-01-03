/// MAM 同步管理器
///
/// MAM 完整性同步系统的核心组件
/// 职责：
/// - 创建和管理时间片同步任务
/// - 执行反向分页同步
/// - 处理任务队列和并发控制
/// - 与 DataSyncCoordinator 集成
/// - 失败任务重试（指数退避）
/// - 网络状态感知（断网暂停）
///
/// Phase 3 优化（MAM 去重方案）：
/// - 分段同步：长时间离线 (>7天) 自动分段，每段 7 天
/// - 断点续传：使用 ConversationSyncMeta 记录进度，支持中断恢复
/// - 进度追踪：实时更新 currentSyncCursor/currentSyncedCount
library;

import 'dart:async';
import 'dart:math' show min;

import 'package:arise_edx/features/im_v2/core/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/domain/models/mam_reference.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/mam_sync_tasks_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/conversation_sync_meta_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/messages_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/groups_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/im_roster_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/app_database.dart' show MamSyncTask;
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/core/http/network_info.dart';
import 'send_coordinator.dart';

/// MAM 同步管理器
///
/// 实现时间片隔离的 MAM 完整性同步：
/// - 每次启动创建新的时间片任务
/// - 支持中断恢复（分页游标持久化）
/// - 任务队列管理和并发控制
/// - 失败任务重试（指数退避）
/// - 网络状态感知（断网暂停）
///
/// Phase 3 增强：
/// - 智能分段：离线 >7天 自动分段同步（每段 7 天），降低单次压力
/// - 双重进度追踪：MamSyncTask + ConversationSyncMeta 同步记录
/// - 中断友好：网络断开/应用关闭后可从 currentSyncCursor 恢复
class MamSyncManager {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final MamSyncTasksDao _tasksDao;
  final ConversationSyncMetaDao _syncMetaDao;
  final ConversationsDao _conversationsDao;
  final MessagesDao _messagesDao;
  final GroupsDao _groupsDao;
  final ImRosterDao _imRosterDao;
  final ImConfig _config;

  /// 网络状态服务（可选）
  final NetworkInfo? _networkInfo;

  /// 数据库写入刷新回调
  final Future<void> Function()? _flushCallback;

  /// 正在执行的任务（预留：用于任务取消支持）
  // ignore: unused_field
  final _activeTasks = <int, Completer<void>>{};

  /// MAM 响应等待器：queryId → Completer
  final _mamResponseCompleters = <String, Completer<MamPageResult>>{};

  /// 事件订阅
  StreamSubscription<IMEvent>? _mamEventSubscription;

  /// 网络状态订阅
  StreamSubscription<NetworkStatus>? _networkSubscription;

  /// 是否正在运行
  bool _isRunning = false;

  /// Phase R19: 是否已 dispose
  /// 用于延时任务执行前检查，避免在无效状态下执行
  bool _isDisposed = false;

  /// 是否网络可用
  bool _isNetworkAvailable = true;

  /// 是否因网络问题暂停
  bool _isPausedForNetwork = false;

  /// 是否正在进行 Gap Detection（防止并发调用）
  bool _isCheckingGaps = false;

  /// 初始同步是否已完成（由 DataSyncCompleted 事件触发）
  ///
  /// 在初始同步完成前，Gap Detection 会被跳过
  /// 避免与 Roster/Bookmarks/首屏 MAM 竞争服务器资源
  bool _initialSyncCompleted = false;

  /// DataSyncCompleted 事件订阅
  StreamSubscription<IMEvent>? _dataSyncCompletedSubscription;

  /// 任务重试计数（内存管理，避免数据库迁移）
  /// key: taskId, value: retryCount
  final _retryCountMap = <int, int>{};

  /// 最大重试次数
  static const _maxRetryCount = 3;

  /// 基础重试延迟（毫秒）
  static const _baseRetryDelayMs = 1000;

  MamSyncManager({
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
    required MamSyncTasksDao tasksDao,
    required ConversationSyncMetaDao syncMetaDao,
    required ConversationsDao conversationsDao,
    required MessagesDao messagesDao,
    required GroupsDao groupsDao,
    required ImRosterDao imRosterDao,
    required ImConfig config,
    NetworkInfo? networkInfo,
    Future<void> Function()? flushCallback,
  })  : _sendCoordinator = sendCoordinator,
        _eventBus = eventBus,
        _tasksDao = tasksDao,
        _syncMetaDao = syncMetaDao,
        _conversationsDao = conversationsDao,
        _messagesDao = messagesDao,
        _groupsDao = groupsDao,
        _imRosterDao = imRosterDao,
        _config = config,
        _networkInfo = networkInfo,
        _flushCallback = flushCallback {
    _subscribeToEvents();
    _subscribeToNetworkStatus();
  }

  /// MAM Metadata 响应等待器
  final _metadataCompleters = <String?, Completer<MamMetadataResult>>{};

  /// Gap Detection 定时器
  Timer? _gapCheckTimer;

  /// Gap Detection 间隔（前台时每 5 分钟）
  static const _gapCheckInterval = Duration(minutes: 5);

  /// 订阅 MAM 相关事件
  void _subscribeToEvents() {
    _mamEventSubscription = _eventBus.on<MamPageCompleted>().listen((event) {
      final completer = _mamResponseCompleters.remove(event.queryId);
      if (completer != null && !completer.isCompleted) {
        completer.complete(MamPageResult(
          complete: event.complete,
          lastStanzaId: event.lastStanzaId,
          firstStanzaId: event.firstStanzaId,
          messageCount: event.messageCount,
        ));
      }
    });

    // 订阅 MAM Metadata 响应
    _eventBus.on<MamMetadataReceived>().listen((event) {
      // 使用 conversationBareJid 作为 key（单聊为 null）
      final completer = _metadataCompleters.remove(event.conversationBareJid);
      if (completer != null && !completer.isCompleted) {
        completer.complete(MamMetadataResult(
          latestStanzaId: event.latestStanzaId,
          latestTimestamp: event.latestTimestamp,
          isEmpty: event.isEmpty,
        ));
      }
    });

    // 订阅 DataSyncCompleted 事件（初始同步完成后才允许 Gap Detection）
    _dataSyncCompletedSubscription =
        _eventBus.on<DataSyncCompleted>().listen((event) {
      if (!event.mamPending) {
        // 初始同步完全完成（包括 MAM）
        _initialSyncCompleted = true;
        imLog('🔍 初始同步完成，Gap Detection 已就绪');
      }
    });
  }

  /// 网络状态防抖定时器
  Timer? _networkDebounceTimer;

  /// 网络状态防抖延迟（避免短暂断开误触发）
  static const _networkDebounceDelay = Duration(milliseconds: 500);

  /// 订阅网络状态变化
  ///
  /// 使用防抖处理避免网络状态抖动（macOS 上常见）
  void _subscribeToNetworkStatus() {
    if (_networkInfo == null) return;

    _networkSubscription = _networkInfo.networkStatusStream.listen((status) {
      // 取消之前的防抖定时器
      _networkDebounceTimer?.cancel();

      // 延迟处理，避免短暂抖动
      _networkDebounceTimer = Timer(_networkDebounceDelay, () {
        // Phase R19: 执行前检查状态
        if (_isDisposed) return;

        final wasAvailable = _isNetworkAvailable;
        _isNetworkAvailable = (status == NetworkStatus.connected);

        if (!wasAvailable && _isNetworkAvailable) {
          // 网络恢复：尝试恢复暂停的同步
          imLog('🌐 网络恢复，尝试恢复同步...');
          _onNetworkRestored();
        } else if (wasAvailable && !_isNetworkAvailable) {
          // 网络断开：标记暂停
          imLog('🌐 网络断开，暂停同步');
          _isPausedForNetwork = true;
        }
      });
    });
  }

  /// 网络恢复时的处理
  Future<void> _onNetworkRestored() async {
    if (!_isPausedForNetwork) return;

    _isPausedForNetwork = false;

    // 如果有待处理的失败任务，尝试重新执行
    final failedTasks = await _tasksDao.getFailedTasksForRetry();
    if (failedTasks.isNotEmpty) {
      imLog('🌐 网络恢复，重试 ${failedTasks.length} 个失败任务');
      _executePendingTasks();
    }
  }

  /// 检查网络是否可用
  Future<bool> _checkNetworkAvailable() async {
    if (_networkInfo == null) return true; // 无网络服务时默认可用
    return await _networkInfo.isConnected;
  }

  /// 启动同步（在 session_start 后调用）
  ///
  /// 流程：
  /// 1. 恢复未完成的任务
  /// 2. 为每个会话创建新的时间片任务
  /// 3. 执行任务队列
  Future<void> startSync() async {
    if (_isRunning) {
      imLogWarn(' 同步已在进行中');
      return;
    }

    _isRunning = true;
    imLog('🔄 开始 MAM 完整性同步...');

    try {
      // 1. 初始化同步元数据（首次运行时）
      await _initializeSyncMeta();

      // 2. 创建新的时间片任务
      await _createTimeSliceTasks();

      // 3. 获取所有待处理任务
      final pendingTasks = await _tasksDao.getAllPendingTasks();
      imLog('🔄 找到 ${pendingTasks.length} 个待处理任务');

      // 4. 执行任务（并发控制）
      await _executeTasks(pendingTasks);

      // 5. 等待数据库写入完成（带超时保护）
      if (_flushCallback != null) {
        await _flushCallback().timeout(
          const Duration(seconds: 30),
          onTimeout: () {
            imLogWarn(' flush 超时，继续执行');
          },
        );
      }

      imLogSuccess(' MAM 同步完成');

      // 6. 启动 Gap Detection 定时器
      startGapDetection();

      // 7. 懒删除：清理 7 天前已完成的任务
      final deletedCount = await _tasksDao.cleanupOldTasks();
      if (deletedCount > 0) {
        imLog('🗑️ 清理了 $deletedCount 个旧任务');
      }
    } catch (e, stack) {
      imLogError(' MAM 同步失败 - $e');
      _eventBus.emit(SystemError(
        source: 'MamSyncManager',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
    } finally {
      _isRunning = false;
    }
  }

  /// 初始化同步元数据
  ///
  /// 首次运行时，从现有会话初始化 ConversationSyncMeta
  Future<void> _initializeSyncMeta() async {
    final existingMeta = await _syncMetaDao.getAllEnabled();
    if (existingMeta.isNotEmpty) {
      imLog('📊 已有 ${existingMeta.length} 个同步元数据');
      return;
    }

    imLog('📊 初始化同步元数据...');

    // 从会话表初始化
    final conversations = await _conversationsDao.getAllConversations();
    final conversationData = conversations.map((c) => (
          conversationBareJid: c.bareJid,
          updatedAt: c.updatedAt,
        )).toList();

    await _syncMetaDao.initFromConversations(conversationData);
    imLog('📊 初始化了 ${conversationData.length} 个同步元数据');
  }

  /// 创建新的时间片任务
  ///
  /// Phase 3 优化：分段同步策略
  /// - 短时间离线：单任务
  /// - 长时间离线 (> 7天)：分段任务（每段 7 天）
  /// - 支持断点续传（ConversationSyncMeta）
  Future<void> _createTimeSliceTasks() async {
    final now = DateTime.now().toUtc();

    // 获取所有会话 JID
    final allJids = <String>{};

    // 联系人（好友关系）
    final rosters = await _imRosterDao.getAll();
    allJids.addAll(rosters.map((r) => r.bareJid));

    // 群组
    final groups = await _groupsDao.getAllGroups();
    allJids.addAll(groups.map((g) => g.roomBareJid));

    // 本地会话
    final conversations = await _conversationsDao.getAllConversations();
    allJids.addAll(conversations.map((c) => c.bareJid));

    imLog('🔄 需要同步 ${allJids.length} 个会话');

    // 为每个会话创建任务
    for (final rawBareJid in allJids) {
      final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);

      // 确保同步元数据存在
      await _syncMetaDao.ensureExists(conversationBareJid);

      // 获取同步起点
      final meta = await _syncMetaDao.get(conversationBareJid);

      // ⭐ Phase 3: 检查是否有未完成的分段同步
      if (meta != null && meta.isSyncInProgress) {
        // 有进行中的同步，检查是否需要恢复或创建新段
        await _handleInProgressSync(meta, now);
        continue;
      }

      final lastSyncedUntil = meta?.lastSyncedUntil;

      // 智能判断同步起点
      DateTime rangeStartTime;
      if (lastSyncedUntil != null) {
        rangeStartTime = lastSyncedUntil;
      } else {
        // 查询本地最后消息
        final lastMessage = await _messagesDao.getLastMessage(conversationBareJid);
        if (lastMessage != null) {
          rangeStartTime = DateTime.fromMillisecondsSinceEpoch(lastMessage.timestamp, isUtc: true);
          imLog('📌 会话 $conversationBareJid 有本地消息，从 $rangeStartTime 开始同步');
        } else {
          // 无本地消息，从一天前开始（避免拉取太多历史）
          rangeStartTime = now.subtract(const Duration(days: 1));
          imLog('📌 会话 $conversationBareJid 无本地消息，从 1 天前开始同步');
        }
      }

      // Phase R11.2: 检查是否已有未完成的任务
      final existingTask = await _tasksDao.getPendingTask(conversationBareJid);
      if (existingTask != null) {
        imLog('🔄 会话 $conversationBareJid 已有未完成任务 '
            '(rangeEnd: ${existingTask.rangeEndTime})');

        // 检查是否需要创建补充任务
        final gapStart = existingTask.rangeEndTime;
        if (gapStart.isBefore(now)) {
          await _tasksDao.createTask(
            conversationBareJid: conversationBareJid,
            rangeStartTime: gapStart,
            rangeEndTime: now,
          );
          imLog('📌 创建补充任务覆盖 $gapStart ~ $now', tag: 'MAM');
        }
        continue;
      }

      // 如果 rangeStartTime 就是当前时间（或之后），跳过
      if (!rangeStartTime.isBefore(now)) {
        continue;
      }

      // ⭐ Phase 3: 判断是否需要分段同步
      final duration = now.difference(rangeStartTime);
      if (_shouldUseSegmentedSync(duration)) {
        // 长时间离线，创建分段任务
        await _createSegmentedTasks(conversationBareJid, rangeStartTime, now);
      } else {
        // 短时间离线，单任务
        await _tasksDao.createTask(
          conversationBareJid: conversationBareJid,
          rangeStartTime: rangeStartTime,
          rangeEndTime: now,
        );
      }
    }
  }

  /// Phase 3: 判断是否需要分段同步
  ///
  /// 策略：离线时间 > mamCatchupDays，使用分段同步
  bool _shouldUseSegmentedSync(Duration offlineDuration) {
    return offlineDuration.inDays > _config.mamCatchupDays;
  }

  /// Phase 3: 获取 Catchup 起始时间（考虑 Catchup 天数上限）
  ///
  /// 返回 [MamReference] 包含调整后的时间和可能的 stanzaId
  ///
  /// 策略参考 Conversations:
  /// ```java
  /// final MamReference relevant = MamReference.max(
  ///     mamReferenceCatchup,
  ///     MamReference.max(
  ///         conversation.getLastClearHistory(),
  ///         conversation.getLastMessageReceived()
  ///     )
  /// );
  /// long startCatchup = Math.max(
  ///     relevant.getTimestamp(),
  ///     System.currentTimeMillis() - Config.MAM_MAX_CATCHUP
  /// );
  /// ```
  Future<MamReference> _getCatchupStartReference(
    String conversationBareJid,
    DateTime lastSyncedUntil,
  ) async {
    final now = DateTime.now().toUtc();

    // 计算最远可 Catchup 的时间（Catchup 天数上限）
    final maxCatchupStart = now.subtract(Duration(days: _config.mamCatchupDays));

    // 获取会话元数据中的 Catchup 锚点
    final meta = await _syncMetaDao.get(conversationBareJid);
    final catchupAttr = meta?.mamReferenceCatchup;
    final catchupRef = MamReference.fromAttribute(catchupAttr);

    // 获取本地最后消息时间
    final lastMessage = await _messagesDao.getLastMessage(conversationBareJid);
    final lastMessageRef = lastMessage != null
        ? MamReference(
            timestamp: lastMessage.timestamp,
            stanzaId: lastMessage.stanzaId,
          )
        : null;

    // 合并多个锚点，取最新的
    MamReference? relevantRef = MamReference.max(
      catchupRef.isZero ? null : catchupRef,
      lastMessageRef,
    );

    // 如果有 lastSyncedUntil，也加入比较
    relevantRef = MamReference.max(
      relevantRef,
      MamReference.fromDateTime(lastSyncedUntil),
    );

    // 应用 Catchup 天数上限
    final maxCatchupMs = maxCatchupStart.millisecondsSinceEpoch;
    if (relevantRef == null || relevantRef.timestamp < maxCatchupMs) {
      // 超出 Catchup 上限，使用上限时间（丢弃 stanzaId）
      imLog('⚠️ 会话 $conversationBareJid 超出 Catchup 上限 '
          '(${_config.mamCatchupDays} 天)，截断到 $maxCatchupStart');
      return MamReference(timestamp: maxCatchupMs);
    }

    return relevantRef;
  }

  /// Phase 3: 创建分段同步任务
  ///
  /// 将长时间范围拆分为多个小段（每段 7 天）
  /// - 避免单次同步消息过多
  /// - 降低去重查询压力
  /// - 支持增量推进
  Future<void> _createSegmentedTasks(
    String conversationBareJid,
    DateTime rangeStart,
    DateTime rangeEnd,
  ) async {
    const segmentDuration = Duration(days: 7);
    final totalDays = rangeEnd.difference(rangeStart).inDays;

    imLog('📊 会话 $conversationBareJid 离线 $totalDays 天，使用分段同步（每段 7 天）');

    // 计算需要多少个段
    var currentStart = rangeStart;
    var segmentIndex = 0;

    while (currentStart.isBefore(rangeEnd)) {
      final currentEnd = currentStart.add(segmentDuration);
      final actualEnd = currentEnd.isAfter(rangeEnd) ? rangeEnd : currentEnd;

      // 创建分段任务
      await _tasksDao.createTask(
        conversationBareJid: conversationBareJid,
        rangeStartTime: currentStart,
        rangeEndTime: actualEnd,
      );

      imLog('📌 创建分段 ${segmentIndex + 1}: ${currentStart.toIso8601String()} → ${actualEnd.toIso8601String()}');

      currentStart = actualEnd;
      segmentIndex++;
    }

    // 标记开始分段同步（记录第一段范围到 meta）
    await _syncMetaDao.startSegmentedSync(
      conversationBareJid,
      rangeStart: rangeStart,
      rangeEnd: rangeStart.add(segmentDuration),
    );
  }

  /// Phase 3: 处理进行中的同步
  ///
  /// 如果 ConversationSyncMeta 标记为 isSyncInProgress：
  /// - 检查是否有对应的 Task
  /// - 有 Task：继续执行
  /// - 无 Task 但有 currentSyncCursor：恢复任务
  /// - 检查是否需要创建下一段
  Future<void> _handleInProgressSync(dynamic meta, DateTime now) async {
    final conversationBareJid = meta.conversationBareJid as String;

    imLog('🔄 会话 $conversationBareJid 有进行中的同步');

    // 检查是否有未完成的任务
    final existingTask = await _tasksDao.getPendingTask(conversationBareJid);
    if (existingTask != null) {
      // 有任务，继续执行（由 _executeTasks 处理）
      imLog('🔄 找到对应任务，将继续执行');

      // 检查是否需要创建下一段（当前段快结束时）
      final gapStart = existingTask.rangeEndTime;
      if (gapStart.isBefore(now)) {
        await _tasksDao.createTask(
          conversationBareJid: conversationBareJid,
          rangeStartTime: gapStart,
          rangeEndTime: now,
        );
        imLog('📌 创建下一段任务覆盖 $gapStart ~ $now');
      }
      return;
    }

    // 无任务但有 currentSyncCursor，说明任务被意外删除或清理了
    // 恢复任务（使用 meta 记录的范围）
    if (meta.currentSyncCursor != null && meta.currentSyncRangeEnd != null) {
      imLog('🔄 恢复中断的同步任务');
      await _tasksDao.createTask(
        conversationBareJid: conversationBareJid,
        rangeStartTime: meta.currentSyncRangeStart ?? meta.lastSyncedUntil ?? now.subtract(const Duration(days: 1)),
        rangeEndTime: meta.currentSyncRangeEnd!,
      );
    } else {
      // 无有效状态，重置同步状态
      imLogWarn('⚠️ 会话 $conversationBareJid 同步状态异常，重置');
      await _syncMetaDao.resetSyncProgress(conversationBareJid);
    }
  }

  /// 执行任务队列
  ///
  /// 并发控制：同时执行不超过 N 个任务
  Future<void> _executeTasks(List<MamSyncTask> tasks) async {
    const maxConcurrent = 3;
    final taskQueue = List<MamSyncTask>.from(tasks);

    // 使用简单的顺序执行（避免复杂的并发追踪问题）
    // TODO: 如果需要并发优化，可以使用 Pool 模式
    final batches = <List<MamSyncTask>>[];
    for (var i = 0; i < taskQueue.length; i += maxConcurrent) {
      batches.add(taskQueue.sublist(
        i,
        i + maxConcurrent > taskQueue.length ? taskQueue.length : i + maxConcurrent,
      ));
    }

    for (final batch in batches) {
      // 并发执行一批任务
      await Future.wait(batch.map((task) => _executeTask(task)));
    }
  }

  /// 执行单个同步任务（带重试和网络检查）
  ///
  /// Phase R12: 使用 stanzaId 范围和双向分页
  /// - 任务有 startStanzaId/endStanzaId: 使用 stanzaId 范围
  /// - 任务有 currentCursor: 继续未完成的分页
  /// - isForward: 决定分页方向
  ///
  /// 重试机制：
  /// - 失败时使用指数退避重试（最多 3 次）
  /// - 网络不可用时暂停
  Future<void> _executeTask(MamSyncTask task) async {
    imLog('🔄 执行任务 ${task.id} (${task.conversationBareJid})');

    // 检查网络状态
    if (!await _checkNetworkAvailable()) {
      imLogWarn(' 网络不可用，跳过任务 ${task.id}');
      _isPausedForNetwork = true;
      return;
    }

    try {
      await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.inProgress);

      // Phase R12: 分页策略决策
      //
      // 决策优先级：
      // 1. 有 currentCursor → 继续未完成的分页（方向由 isForward 决定）
      // 2. 无 currentCursor 但有 startStanzaId → 新任务，使用任务定义的方向
      // 3. 兼容旧任务：有 pagingBeforeId → 继续反向分页
      // 4. 都没有 → 根据 lastOnlineStanzaId 决定
      //
      // ⚠️ 关键：有未完成的分页必须先完成，防止空洞

      final hasPendingPagination = (task.currentCursor != null && task.currentCursor!.isNotEmpty) ||
          (task.pagingBeforeId != null && task.pagingBeforeId!.isNotEmpty);

      if (hasPendingPagination) {
        // 情况 1: 继续未完成的分页
        final cursor = task.currentCursor ?? task.pagingBeforeId;
        if (task.isForward) {
          imLog('🔄 继续未完成的正向分页 (afterId: $cursor)', tag: 'MAM');
          await _executeForwardPaginationWithCursor(task, cursor!);
        } else {
          imLog('🔄 继续未完成的反向分页 (beforeId: $cursor)', tag: 'MAM');
          await _executeBackwardPagination(task);
        }
      } else if (task.startStanzaId != null || task.endStanzaId != null) {
        // 情况 2: 新任务，使用任务定义的 stanzaId 范围和方向
        if (task.isForward) {
          await _executeForwardPaginationWithCursor(task, task.startStanzaId!);
        } else {
          await _executeBackwardPagination(task);
        }
      } else {
        // 情况 3: 兼容旧逻辑，根据 lastOnlineStanzaId 决定
        final meta = await _syncMetaDao.get(task.conversationBareJid);
        final lastOnlineStanzaId = meta?.lastOnlineStanzaId;

        if (lastOnlineStanzaId != null && lastOnlineStanzaId.isNotEmpty) {
          // 增量同步：使用正向分页（只获取新消息）
          await _executeForwardPagination(task, lastOnlineStanzaId);
        } else {
          // 首次同步：使用反向分页（从最新往历史）
          await _executeBackwardPagination(task);
        }
      }
    } catch (e) {
      await _handleTaskFailure(task, e);
    }
  }

  /// 正向分页（增量同步）- 兼容旧代码
  ///
  /// 使用 afterId 从上次同步位置开始，只获取新消息
  /// 优势：不会获取重复消息，性能更好
  Future<void> _executeForwardPagination(MamSyncTask task, String afterId) async {
    await _executeForwardPaginationWithCursor(task, afterId);
  }

  /// 正向分页（Phase R12 + Phase 3）
  ///
  /// 使用 currentCursor 作为 afterId，支持 stanzaId 范围限制
  /// Phase 3 增强:
  /// - 更新 ConversationSyncMeta 进度
  /// - 检查 Catchup 消息数上限
  /// - 更新 hasMessagesLeftOnServer 状态
  Future<void> _executeForwardPaginationWithCursor(MamSyncTask task, String afterId) async {
    imLog('🔄 正向增量同步 (afterId: $afterId)', tag: 'MAM');

    String? currentAfterId = afterId;
    String? latestStanzaId; // 记录最新的 stanzaId
    DateTime? latestTimestamp; // 记录最新的时间戳
    bool complete = false;
    bool reachedMessageLimit = false; // Phase 3: 是否达到消息数上限
    int totalSynced = task.syncedCount;

    while (!complete) {
      // 每次分页前检查网络
      if (!await _checkNetworkAvailable()) {
        imLogWarn(' 网络断开，暂停任务 ${task.id}');
        _isPausedForNetwork = true;
        await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.pending);
        // ⭐ Phase 3: 保存断点到 meta
        await _syncMetaDao.updateSyncProgress(
          task.conversationBareJid,
          cursor: currentAfterId,
          syncedCount: totalSynced,
        );
        return;
      }

      // 发送 MAM 查询（正向）
      final result = await _queryMamPage(
        conversationBareJid: task.conversationBareJid,
        afterId: currentAfterId,
        rangeStart: task.rangeStartTime,
        rangeEnd: task.rangeEndTime,
      );

      // 更新进度
      totalSynced += result.messageCount;

      // 正向分页：使用 lastStanzaId 作为下一页的 afterId
      if (result.lastStanzaId != null) {
        currentAfterId = result.lastStanzaId;
        latestStanzaId = result.lastStanzaId; // 记录最新的
        latestTimestamp = DateTime.now().toUtc(); // 使用当前时间（消息可能没有时间戳）
      }

      // Phase R12: 更新任务进度
      await _tasksDao.updateProgress(
        task.id,
        currentCursor: currentAfterId,
        syncedCount: totalSynced,
      );

      // ⭐ Phase 3: 同步更新 meta 进度（断点续传）
      await _syncMetaDao.updateSyncProgress(
        task.conversationBareJid,
        cursor: currentAfterId,
        syncedCount: totalSynced,
      );

      // ⭐ Phase 3: 检查消息数上限
      if (totalSynced >= _config.mamCatchupMaxMessages) {
        reachedMessageLimit = true;
        imLog('⚠️ 任务 ${task.id} 达到消息数上限 '
            '(${_config.mamCatchupMaxMessages} 条)，停止同步', tag: 'MAM');
        complete = true;
      }
      // Phase R12: 检查是否到达 endStanzaId
      else if (task.endStanzaId != null && currentAfterId == task.endStanzaId) {
        complete = true;
        imLog('🔄 到达任务 endStanzaId: ${task.endStanzaId}', tag: 'MAM');
      } else {
        // 检查是否完成
        complete = result.complete || result.messageCount == 0;
      }

      imLog('🔄 任务 ${task.id} 进度: $totalSynced 条, complete=$complete');
    }

    // 任务完成
    _retryCountMap.remove(task.id);
    await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.completed);

    // ⭐ Phase 3: 更新 Catchup 完成状态
    // 使用 MamReference 记录锚点
    final catchupRef = latestStanzaId != null
        ? MamReference(
            timestamp: latestTimestamp?.millisecondsSinceEpoch ??
                       DateTime.now().toUtc().millisecondsSinceEpoch,
            stanzaId: latestStanzaId,
          )
        : null;

    await _syncMetaDao.completeCatchup(
      task.conversationBareJid,
      hasMessagesLeft: reachedMessageLimit, // 达到上限表示还有更多
      catchupReference: catchupRef?.toAttribute(),
      syncedUntil: task.rangeEndTime,
    );

    // Phase R11: 更新 lastOnlineStanzaId 到最新同步的消息
    if (latestStanzaId != null) {
      await _syncMetaDao.updateOnlineStanzaId(
        task.conversationBareJid,
        latestStanzaId,
        task.rangeEndTime,
      );
      imLog('📌 更新 lastOnlineStanzaId: $latestStanzaId', tag: 'MAM');
    }

    if (reachedMessageLimit) {
      imLogSuccess(' 任务 ${task.id} 达到上限停止, 共 $totalSynced 条消息 '
          '(hasMessagesLeftOnServer=true)');
    } else {
      imLogSuccess(' 任务 ${task.id} 完成 (增量), 共 $totalSynced 条新消息');
    }
  }

  /// 反向分页（首次同步 + Phase 3）
  ///
  /// 使用 beforeId 从最新消息开始，向历史分页
  /// Phase R12: 支持 stanzaId 范围限制
  /// Phase 3 增强:
  /// - 更新 ConversationSyncMeta 进度
  /// - 检查 Catchup 消息数上限
  /// - 更新 hasMessagesLeftOnServer 状态
  Future<void> _executeBackwardPagination(MamSyncTask task) async {
    imLog('🔄 反向全量同步 (首次)', tag: 'MAM');

    // Phase R12: 优先使用 currentCursor，兼容旧的 pagingBeforeId
    String? beforeId = task.currentCursor ?? task.pagingBeforeId;
    String? firstPageLastStanzaId; // 记录第一页的最新消息 stanzaId
    DateTime? firstPageTimestamp; // 记录第一页的时间戳
    bool isFirstPage = (beforeId == null || beforeId.isEmpty);
    bool complete = false;
    bool reachedMessageLimit = false; // Phase 3: 是否达到消息数上限
    int totalSynced = task.syncedCount;

    while (!complete) {
      // 每次分页前检查网络
      if (!await _checkNetworkAvailable()) {
        imLogWarn(' 网络断开，暂停任务 ${task.id}');
        _isPausedForNetwork = true;
        await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.pending);
        // ⭐ Phase 3: 保存断点到 meta
        await _syncMetaDao.updateSyncProgress(
          task.conversationBareJid,
          cursor: beforeId,
          syncedCount: totalSynced,
        );
        return;
      }

      // 发送 MAM 查询（反向）
      final result = await _queryMamPage(
        conversationBareJid: task.conversationBareJid,
        beforeId: beforeId,
        rangeStart: task.rangeStartTime,
        rangeEnd: task.rangeEndTime,
      );

      // 更新进度
      totalSynced += result.messageCount;
      beforeId = result.lastStanzaId;

      // Phase R11: 记录第一页的第一条消息（即服务器最新消息）的 stanzaId
      if (isFirstPage && result.firstStanzaId != null) {
        firstPageLastStanzaId = result.firstStanzaId;
        firstPageTimestamp = DateTime.now().toUtc();
        isFirstPage = false;
      }

      // Phase R12: 更新任务进度
      await _tasksDao.updateProgress(
        task.id,
        currentCursor: beforeId,
        syncedCount: totalSynced,
      );

      // ⭐ Phase 3: 同步更新 meta 进度（断点续传）
      await _syncMetaDao.updateSyncProgress(
        task.conversationBareJid,
        cursor: beforeId,
        syncedCount: totalSynced,
      );

      // ⭐ Phase 3: 检查消息数上限
      if (totalSynced >= _config.mamCatchupMaxMessages) {
        reachedMessageLimit = true;
        imLog('⚠️ 任务 ${task.id} 达到消息数上限 '
            '(${_config.mamCatchupMaxMessages} 条)，停止同步', tag: 'MAM');
        complete = true;
      }
      // Phase R12: 检查是否到达 startStanzaId（反向分页的终点）
      else if (task.startStanzaId != null && beforeId == task.startStanzaId) {
        complete = true;
        imLog('🔄 到达任务 startStanzaId: ${task.startStanzaId}', tag: 'MAM');
      } else {
        // 检查是否完成
        complete = result.complete || result.messageCount == 0;
      }

      imLog('🔄 任务 ${task.id} 进度: $totalSynced 条, complete=$complete');
    }

    // 任务完成
    _retryCountMap.remove(task.id);
    await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.completed);

    // ⭐ Phase 3: 更新 Catchup 完成状态
    // 使用 MamReference 记录锚点（第一页的最新消息）
    final catchupRef = firstPageLastStanzaId != null
        ? MamReference(
            timestamp: firstPageTimestamp?.millisecondsSinceEpoch ??
                       DateTime.now().toUtc().millisecondsSinceEpoch,
            stanzaId: firstPageLastStanzaId,
          )
        : null;

    await _syncMetaDao.completeCatchup(
      task.conversationBareJid,
      hasMessagesLeft: reachedMessageLimit, // 达到上限表示还有更多
      catchupReference: catchupRef?.toAttribute(),
      syncedUntil: task.rangeEndTime,
    );

    // Phase R11: 首次同步完成后，设置 lastOnlineStanzaId
    if (firstPageLastStanzaId != null) {
      await _syncMetaDao.updateOnlineStanzaId(
        task.conversationBareJid,
        firstPageLastStanzaId,
        task.rangeEndTime,
      );
      imLog('📌 设置初始 lastOnlineStanzaId: $firstPageLastStanzaId', tag: 'MAM');
    }

    if (reachedMessageLimit) {
      imLogSuccess(' 任务 ${task.id} 达到上限停止, 共 $totalSynced 条消息 '
          '(hasMessagesLeftOnServer=true)');
    } else {
      imLogSuccess(' 任务 ${task.id} 完成 (全量), 共 $totalSynced 条消息');
    }
  }

  /// 处理任务失败（带重试逻辑）
  Future<void> _handleTaskFailure(MamSyncTask task, Object error) async {
    final retryCount = _retryCountMap[task.id] ?? 0;

    if (retryCount < _maxRetryCount) {
      // 计算指数退避延迟
      final delayMs = _baseRetryDelayMs * (1 << retryCount); // 1s, 2s, 4s
      final cappedDelayMs = min(delayMs, 10000); // 最大 10 秒

      imLogWarn(' 任务 ${task.id} 失败，'
          '${cappedDelayMs}ms 后重试 (${retryCount + 1}/$_maxRetryCount) - $error');

      _retryCountMap[task.id] = retryCount + 1;

      // 等待后重试
      await Future.delayed(Duration(milliseconds: cappedDelayMs));

      // Phase R19: 延时后检查状态
      if (_isDisposed) return;

      // 检查网络后重试
      if (await _checkNetworkAvailable()) {
        await _tasksDao.resetTaskForRetry(task.id);
        // 重新获取任务（可能有进度更新）
        final updatedTask = await _tasksDao.getPendingTask(task.conversationBareJid);
        if (updatedTask != null) {
          await _executeTask(updatedTask);
        }
      } else {
        imLogWarn(' 网络不可用，暂停重试');
        _isPausedForNetwork = true;
        await _tasksDao.updateStatus(
          task.id,
          MamSyncTaskStatus.failed,
          errorMessage: 'Network unavailable: $error',
        );
      }
    } else {
      // 达到最大重试次数
      imLogError(' 任务 ${task.id} 达到最大重试次数，标记为失败 - $error');
      _retryCountMap.remove(task.id);
      await _tasksDao.updateStatus(
        task.id,
        MamSyncTaskStatus.failed,
        errorMessage: 'Max retries exceeded: $error',
      );
    }
  }

  /// 查询 MAM 一页
  ///
  /// Phase R11: 支持正向和反向分页
  /// - [beforeId]: 反向分页游标（从最新往历史，首次同步用）
  /// - [afterId]: 正向分页游标（从旧往新，增量同步用）
  ///
  /// 返回页面结果（complete, lastStanzaId, messageCount）
  Future<MamPageResult> _queryMamPage({
    required String conversationBareJid,
    String? beforeId,
    String? afterId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) async {
    final queryId = 'mam_${DateTime.now().millisecondsSinceEpoch}';
    final completer = Completer<MamPageResult>();
    _mamResponseCompleters[queryId] = completer;

    // 判断分页方向
    final isForward = afterId != null;
    final pagingInfo = isForward ? 'afterId: $afterId' : 'beforeId: ${beforeId ?? "最新"}';
    imLog('📤 MAM 查询 ($conversationBareJid) - $pagingInfo', tag: 'MAM');

    try {
      // 判断是单聊还是群聊
      final isMuc = JidHelper.isGroupJid(conversationBareJid);

      if (isMuc) {
        await _sendCoordinator.requestMucMamHistory(
          mucBareJid: conversationBareJid,
          after: rangeStart,
          before: rangeEnd,
          max: _config.mamInitialSyncLimit,
          beforeId: isForward ? null : (beforeId ?? ''),
          afterId: isForward ? afterId : null,
        );
      } else {
        await _sendCoordinator.requestMamHistory(
          with_: conversationBareJid,
          after: rangeStart,
          before: rangeEnd,
          max: _config.mamInitialSyncLimit,
          beforeId: isForward ? null : (beforeId ?? ''),
          afterId: isForward ? afterId : null,
        );
      }

      // 等待响应（超时抛异常，由上层重试机制处理）
      final result = await completer.future.timeout(
        Duration(milliseconds: _config.syncResponseWaitMs * 2),
        onTimeout: () {
          imLogWarn(' MAM 查询超时 ($conversationBareJid)');
          // 抛出异常而非返回 complete: true
          // 上层 _executeTask 会捕获并触发重试机制
          throw TimeoutException('MAM query timeout for $conversationBareJid');
        },
      );

      return result;
    } finally {
      _mamResponseCompleters.remove(queryId);
    }
  }

  /// 群聊重入处理
  ///
  /// 被踢后重新加入群聊时调用，重置同步起点
  Future<void> onRejoinedRoom(String roomJid) async {
    final roomBareJid = JidHelper.normalizeBareJid(roomJid);
    imLog('🔄 群聊重入 - $roomBareJid');

    // 取消未完成的任务
    await _tasksDao.cancelAllForConversation(roomBareJid);

    // 重置同步元数据
    await _syncMetaDao.reset(roomBareJid);

    // 设置新的同步起点为当前时间
    await _syncMetaDao.updateLastSyncedUntil(
      roomBareJid,
      DateTime.now().toUtc(),
    );
  }

  // ===========================================================================
  // Gap Detection
  // ===========================================================================

  /// 启动 Gap Detection 定时器
  ///
  /// 在初始同步完成后调用，定期检查消息空洞
  void startGapDetection() {
    _gapCheckTimer?.cancel();
    _gapCheckTimer = Timer.periodic(_gapCheckInterval, (_) {
      checkForGaps();
    });
    imLog('🔍 Gap Detection 已启动 (每 ${_gapCheckInterval.inMinutes} 分钟)');
  }

  /// 停止 Gap Detection 定时器
  ///
  /// 断开连接时调用，重置状态以便重连后重新同步
  void stopGapDetection() {
    _gapCheckTimer?.cancel();
    _gapCheckTimer = null;
    _initialSyncCompleted = false; // 重置，等待下次 DataSyncCompleted
    imLog('🔍 Gap Detection 已停止');
  }

  /// 应用切到前台时触发 Gap Detection
  ///
  /// 由 AppLifecycleObserver 调用
  Future<void> onAppResumed() async {
    imLog('🔍 应用切到前台，检查消息空洞...');
    await checkForGaps();
  }

  /// 检查消息空洞
  ///
  /// 流程：
  /// 1. 获取所有会话的同步元数据
  /// 2. 对每个会话查询服务器 MAM Metadata（**批量限流**）
  /// 3. 比较 lastOnlineStanzaId 与服务器最新 stanzaId
  /// 4. 如果不匹配，创建补全任务
  ///
  /// **限流机制**：
  /// - 使用 `mamBatchConcurrency` 控制并发数（默认 5）
  /// - 使用 `mamBatchDelayMs` 控制批次间延迟（默认 200ms）
  /// - Circuit Breaker：连续失败 5 次后停止检查
  Future<void> checkForGaps() async {
    // 防止并发调用
    if (_isCheckingGaps) {
      imLogWarn(' Gap Detection 正在进行中，跳过重复调用');
      return;
    }

    if (_isRunning) {
      imLogWarn(' 同步正在进行中，跳过 Gap Detection');
      return;
    }

    // 等待初始同步完成（Roster/Bookmarks/首屏 MAM）
    if (!_initialSyncCompleted) {
      imLogWarn(' 初始同步未完成，跳过 Gap Detection');
      return;
    }

    _isCheckingGaps = true;
    imLog('🔍 开始检查消息空洞...');

    try {
      // 获取所有需要检查的会话
      final metaList = await _syncMetaDao.getAllEnabled();
      if (metaList.isEmpty) {
        imLog('🔍 没有需要检查的会话');
        return;
      }

      int gapsFound = 0;
      int consecutiveFailures = 0;
      const maxConsecutiveFailures = 5; // Circuit breaker 阈值

      // 使用配置的限流参数
      final batchSize = _config.mamBatchConcurrency;
      final delayMs = _config.mamBatchDelayMs;

      imLog('🔍 检查 ${metaList.length} 个会话 '
          '(batch=$batchSize, delay=${delayMs}ms)');

      // 批量处理
      for (var i = 0; i < metaList.length; i += batchSize) {
        // Phase R19: 状态检查
        if (_isDisposed) break;

        // Circuit breaker 检查
        if (consecutiveFailures >= maxConsecutiveFailures) {
          imLogWarn(' 连续失败 $maxConsecutiveFailures 次，停止 Gap Detection');
          break;
        }

        final batch = metaList.skip(i).take(batchSize).toList();

        // 并发执行当前批次
        final results = await Future.wait(
          batch.map((meta) => _checkConversationGapSafe(meta.conversationBareJid)),
        );

        // 统计结果
        for (final result in results) {
          if (result == true) {
            // 发现空洞
            gapsFound++;
            consecutiveFailures = 0;
          } else if (result == null) {
            // 查询失败
            consecutiveFailures++;
          } else {
            // 无空洞
            consecutiveFailures = 0;
          }
        }

        // 批次间延迟（最后一批不延迟）
        if (i + batchSize < metaList.length) {
          await Future.delayed(Duration(milliseconds: delayMs));
        }
      }

      if (gapsFound > 0) {
        imLog('🔍 发现 $gapsFound 个会话有消息空洞，触发补全同步');
        // 执行补全同步
        await _executePendingTasks();
      } else {
        imLog('🔍 没有发现消息空洞');
      }
    } catch (e) {
      imLogError(' Gap Detection 失败 - $e');
    } finally {
      _isCheckingGaps = false;
    }
  }

  /// 检查单个会话空洞（安全版本，捕获异常）
  ///
  /// 返回值：
  /// - `true`: 发现空洞
  /// - `false`: 无空洞
  /// - `null`: 查询失败
  Future<bool?> _checkConversationGapSafe(String conversationBareJid) async {
    try {
      return await _checkConversationGap(conversationBareJid);
    } catch (e) {
      imLogWarn(' Gap 检查失败 ($conversationBareJid): $e');
      return null;
    }
  }

  /// 检查单个会话是否有空洞
  ///
  /// 返回 true 表示有空洞（已创建补全任务）
  ///
  /// **注意**：MUC 房间跳过 MAM Metadata 查询
  /// - ejabberd 的 mod_muc_mam 不支持 MAM Metadata（返回 service-unavailable）
  /// - MUC 房间使用其他机制检测空洞（如 lastOnlineStanzaId 对比）
  Future<bool> _checkConversationGap(String conversationBareJid) async {
    try {
      // ⭐ 跳过 MUC 房间的 MAM Metadata 查询
      // ejabberd mod_muc_mam 不支持 MAM Metadata，会返回 service-unavailable
      if (JidHelper.isGroupJid(conversationBareJid)) {
        // MUC 房间暂时跳过 Gap Detection
        // TODO: 可以使用 MAM Query with max=1 获取最新消息来检测空洞
        return false;
      }

      // 获取本地最后在线 stanzaId
      final meta = await _syncMetaDao.get(conversationBareJid);
      final localStanzaId = meta?.lastOnlineStanzaId;

      // 查询服务器 MAM Metadata（仅单聊）
      final serverMetadata = await _queryMamMetadata(conversationBareJid);
      if (serverMetadata.isEmpty) {
        // 服务器 archive 为空，无需检查
        return false;
      }

      final serverStanzaId = serverMetadata.latestStanzaId;
      if (serverStanzaId == null) {
        return false;
      }

      // 比较：如果本地没有记录，或者与服务器不匹配，说明有空洞
      if (localStanzaId == null || localStanzaId != serverStanzaId) {
        imLog('🔍 会话 $conversationBareJid 有空洞 '
            '(本地: $localStanzaId, 服务器: $serverStanzaId)');

        // 创建补全任务
        await _createGapFillTask(
          conversationBareJid,
          serverMetadata.latestTimestamp ?? DateTime.now().toUtc(),
        );
        return true;
      }

      return false;
    } catch (e) {
      imLogWarn(' 检查会话 $conversationBareJid 空洞失败 - $e');
      return false;
    }
  }

  /// 查询 MAM Metadata
  Future<MamMetadataResult> _queryMamMetadata(String conversationBareJid) async {
    final completer = Completer<MamMetadataResult>();
    final isMuc = JidHelper.isGroupJid(conversationBareJid);

    // 使用 conversationBareJid 作为 key（单聊使用 null）
    final key = isMuc ? conversationBareJid : null;
    _metadataCompleters[key] = completer;

    try {
      if (isMuc) {
        await _sendCoordinator.requestMucMamMetadata(mucBareJid: conversationBareJid);
      } else {
        await _sendCoordinator.requestMamMetadata();
      }

      // 等待响应（使用 MAM Metadata 专用超时，默认 5 秒）
      final result = await completer.future.timeout(
        Duration(milliseconds: _config.mamMetadataTimeoutMs),
        onTimeout: () {
          imLogWarn(' MAM Metadata 查询超时 ($conversationBareJid) '
              '[timeout=${_config.mamMetadataTimeoutMs}ms]');
          return const MamMetadataResult(isEmpty: true);
        },
      );

      return result;
    } finally {
      _metadataCompleters.remove(key);
    }
  }

  /// 创建 Gap 补全任务
  Future<void> _createGapFillTask(String rawBareJid, DateTime serverLatestTime) async {
    final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);

    // 检查是否已有未完成的任务
    final existingTask = await _tasksDao.getPendingTask(conversationBareJid);
    if (existingTask != null) {
      imLog('🔍 会话 $conversationBareJid 已有未完成任务');
      return;
    }

    // 获取同步起点
    final meta = await _syncMetaDao.get(conversationBareJid);
    final lastSyncedUntil = meta?.lastSyncedUntil ?? serverLatestTime.subtract(const Duration(days: 1));

    // 创建任务
    await _tasksDao.createTask(
      conversationBareJid: conversationBareJid,
      rangeStartTime: lastSyncedUntil,
      rangeEndTime: serverLatestTime,
    );

    imLog('🔍 创建补全任务 $conversationBareJid '
        '($lastSyncedUntil → $serverLatestTime)');
  }

  /// 执行待处理的任务
  Future<void> _executePendingTasks() async {
    final pendingTasks = await _tasksDao.getAllPendingTasks();
    if (pendingTasks.isEmpty) return;

    _isRunning = true;
    try {
      await _executeTasks(pendingTasks);
      if (_flushCallback != null) {
        await _flushCallback();
      }
    } finally {
      _isRunning = false;
    }
  }

  // ===========================================================================
  // 会话删除清理
  // ===========================================================================

  /// 会话删除时清理同步数据
  ///
  /// 在 PersistenceQueue 处理 DeleteConversation 时调用
  /// 职责：
  /// - 取消该会话的所有同步任务
  /// - 清理同步元数据
  Future<void> onConversationDeleted(String rawBareJid) async {
    final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);
    imLog('🗑️ 清理会话同步数据 $conversationBareJid');

    try {
      // 1. 取消所有未完成的任务
      final cancelledCount = await _tasksDao.cancelAllForConversation(conversationBareJid);
      if (cancelledCount > 0) {
        imLog('🗑️ 取消 $cancelledCount 个同步任务');
      }

      // 2. 删除所有同步任务（包括已完成的）
      final deletedCount = await _tasksDao.deleteAllForConversation(conversationBareJid);
      if (deletedCount > 0) {
        imLog('🗑️ 删除 $deletedCount 个同步任务');
      }

      // 3. 清理同步元数据
      await _syncMetaDao.reset(conversationBareJid);
      imLog('🗑️ 已清理同步元数据');

      // 4. 清理内存中的重试计数
      _retryCountMap.removeWhere((taskId, _) {
        // 这里无法直接判断 taskId 对应的 conversationBareJid
        // 但由于任务已被取消/删除，下次执行时会自然清理
        return false;
      });
    } catch (e) {
      imLogWarn(' 清理会话同步数据失败 - $e');
    }
  }

  /// 清理资源
  void dispose() {
    // Phase R19: 标记已 dispose，阻止延时任务执行
    _isDisposed = true;
    _isRunning = false;

    _mamEventSubscription?.cancel();
    _networkSubscription?.cancel();
    _dataSyncCompletedSubscription?.cancel();
    _networkDebounceTimer?.cancel();
    _gapCheckTimer?.cancel();

    // Phase R19: 完成所有等待中的 Completer，防止调用方永久阻塞
    for (final completer in _mamResponseCompleters.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('MamSyncManager disposed'));
      }
    }
    _mamResponseCompleters.clear();

    for (final completer in _metadataCompleters.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('MamSyncManager disposed'));
      }
    }
    _metadataCompleters.clear();

    _retryCountMap.clear();
  }
}

/// MAM 分页结果
class MamPageResult {
  /// 是否完成（没有更多消息）
  final bool complete;

  /// 最后一条消息的 stanzaId（用于下一页查询）
  final String? lastStanzaId;

  /// 第一条消息的 stanzaId（用于反向分页时记录最新消息）
  /// Phase R11: 反向分页时，第一页的第一条是服务器最新消息
  final String? firstStanzaId;

  /// 本页消息数量
  final int messageCount;

  const MamPageResult({
    required this.complete,
    this.lastStanzaId,
    this.firstStanzaId,
    this.messageCount = 0,
  });
}

/// MAM Metadata 结果
class MamMetadataResult {
  /// 服务器最新消息的 stanzaId
  final String? latestStanzaId;

  /// 服务器最新消息的时间戳
  final DateTime? latestTimestamp;

  /// archive 是否为空
  final bool isEmpty;

  const MamMetadataResult({
    this.latestStanzaId,
    this.latestTimestamp,
    this.isEmpty = false,
  });
}
