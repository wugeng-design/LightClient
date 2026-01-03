/// MAM 同步管理器
///
/// MAM 完整性同步系统的核心编排组件
///
/// 职责：
/// - 创建和管理时间片同步任务
/// - 协调 MamTaskExecutor 和 MamGapDetector
/// - 初始化同步元数据
/// - 网络状态感知
///
/// Phase 3 重构：
/// - 任务执行逻辑 → MamTaskExecutor
/// - Gap 检测逻辑 → MamGapDetector
/// - 本类保持 <500 行，专注编排
library;

import 'dart:async';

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
import 'mam_task_executor.dart';
import 'mam_gap_detector.dart';

/// MAM 同步管理器
///
/// 实现时间片隔离的 MAM 完整性同步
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
  final NetworkInfo? _networkInfo;
  final Future<void> Function()? _flushCallback;

  /// 任务执行器
  late final MamTaskExecutor _taskExecutor;

  /// Gap 检测器
  late final MamGapDetector _gapDetector;

  /// 网络状态订阅
  StreamSubscription<NetworkStatus>? _networkSubscription;

  /// 网络状态防抖定时器
  Timer? _networkDebounceTimer;
  static const _networkDebounceDelay = Duration(milliseconds: 500);

  /// 是否正在运行
  bool _isRunning = false;

  /// 是否已 dispose
  bool _isDisposed = false;

  /// 是否网络可用
  bool _isNetworkAvailable = true;

  /// 是否因网络问题暂停
  bool _isPausedForNetwork = false;

  /// 日志标签
  static const String _tag = 'MAM';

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
    _initializeComponents();
    _subscribeToNetworkStatus();
  }

  /// 初始化子组件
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

  // ===========================================================================
  // 网络状态管理
  // ===========================================================================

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

  // ===========================================================================
  // 同步入口
  // ===========================================================================

  /// 启动同步
  Future<void> startSync() async {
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

  // ===========================================================================
  // 同步元数据初始化
  // ===========================================================================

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

  // ===========================================================================
  // 时间片任务创建
  // ===========================================================================

  /// 创建新的时间片任务
  Future<void> _createTimeSliceTasks() async {
    final now = DateTime.now().toUtc();
    final allJids = <String>{};

    // 收集所有会话 JID
    final rosters = await _imRosterDao.getAll();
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
      if (_shouldUseSegmentedSync(duration)) {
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

  /// 判断是否需要分段同步
  bool _shouldUseSegmentedSync(Duration offlineDuration) {
    return offlineDuration.inDays > _config.mamCatchupDays;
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
    var segmentIndex = 0;

    while (currentStart.isBefore(rangeEnd)) {
      final currentEnd = currentStart.add(segmentDuration);
      final actualEnd = currentEnd.isAfter(rangeEnd) ? rangeEnd : currentEnd;

      await _tasksDao.createTask(
        conversationBareJid: conversationBareJid,
        rangeStartTime: currentStart,
        rangeEndTime: actualEnd,
      );

      currentStart = actualEnd;
      segmentIndex++;
    }

    await _syncMetaDao.startSegmentedSync(
      conversationBareJid,
      rangeStart: rangeStart,
      rangeEnd: rangeStart.add(segmentDuration),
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
  // Gap Detection 委托
  // ===========================================================================

  /// 启动 Gap Detection 定时器
  void startGapDetection() => _gapDetector.startGapDetection();

  /// 停止 Gap Detection 定时器
  void stopGapDetection() => _gapDetector.stopGapDetection();

  /// 检查消息空洞
  Future<GapDetectionResult> checkForGaps() => _gapDetector.checkForGaps();

  /// 应用切到前台时触发
  Future<void> onAppResumed() => _gapDetector.onAppResumed();

  // ===========================================================================
  // 会话管理
  // ===========================================================================

  /// 群聊重入处理
  Future<void> onRejoinedRoom(String roomJid) async {
    final roomBareJid = JidHelper.normalizeBareJid(roomJid);
    imLog('🔄 群聊重入 - $roomBareJid', tag: _tag);

    await _tasksDao.cancelAllForConversation(roomBareJid);
    await _syncMetaDao.reset(roomBareJid);
    await _syncMetaDao.updateLastSyncedUntil(roomBareJid, DateTime.now().toUtc());
  }

  /// 会话删除时清理同步数据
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

  /// 释放资源
  void dispose() {
    _isDisposed = true;
    _isRunning = false;

    _networkSubscription?.cancel();
    _networkDebounceTimer?.cancel();

    _taskExecutor.dispose();
    _gapDetector.dispose();

    imLog('MamSyncManager disposed', tag: _tag);
  }
}
