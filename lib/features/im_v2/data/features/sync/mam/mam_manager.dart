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
import 'package:arise_edx/features/im_v2/data/features/groups/room_join_state_tracker.dart';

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

  /// 🔧 恢复未完成的同步任务
  ///
  /// 重连后调用，恢复因断网而中断的 pending/inProgress 任务
  /// 返回恢复的任务数量
  Future<int> resumePendingTasks();

  /// 🔧 恢复等待群加入的 MAM 任务
  ///
  /// 应用启动时调用，检查持久化的 pending_muc_join 任务
  /// 如果群已加入，激活执行；否则继续等待
  /// 返回恢复的任务数量
  Future<int> restorePendingMucJoinTasks();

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

  /// 群聊加入成功处理
  ///
  /// 当收到 self-presence 确认加入群聊时调用：
  /// 1. 标记房间为已加入状态
  /// 2. 执行待处理的 MAM 请求
  /// 3. 重置同步元数据
  Future<void> onRoomJoined(String roomJid);

  /// 群聊重入处理（兼容旧接口）
  ///
  /// 重置同步起点，取消所有未完成任务
  @Deprecated('Use onRoomJoined instead')
  Future<void> onRejoinedRoom(String roomJid);

  /// 会话删除时清理同步数据
  Future<void> onConversationDeleted(String bareJid);

  // ============ 待处理队列管理 ============

  /// 清空待处理的群聊 MAM 队列
  ///
  /// 在连接断开时调用
  void clearPendingMucMam();

  /// 移除指定群的待处理 MAM 请求
  ///
  /// 在群加入失败时调用，避免永远等待
  void removePendingMucMam(String roomJid);

  /// 获取待处理的群聊 MAM 数量
  int get pendingMucMamCount;

  /// 释放资源
  void dispose();
}

// ============================================================================
// 数据类
// ============================================================================

/// MAM 请求状态
enum MamRequestStatus {
  /// 请求成功完成
  success,

  /// 请求失败
  failure,

  /// 请求已加入待处理队列（等待群加入后执行）
  pending,
}

/// MAM 请求结果
class MamRequestResult {
  /// 请求状态
  final MamRequestStatus status;

  /// 是否成功（兼容旧代码）
  bool get success => status == MamRequestStatus.success;

  /// 是否待处理
  bool get isPending => status == MamRequestStatus.pending;

  /// 会话 JID
  final String jid;

  /// 是否增量同步（使用 afterId）
  final bool isIncremental;

  /// 错误信息（失败时）
  final String? error;

  const MamRequestResult._({
    required this.status,
    required this.jid,
    required this.isIncremental,
    this.error,
  });

  factory MamRequestResult.success({
    required String jid,
    required bool isIncremental,
  }) {
    return MamRequestResult._(
      status: MamRequestStatus.success,
      jid: jid,
      isIncremental: isIncremental,
    );
  }

  factory MamRequestResult.failure({
    required String jid,
    required String error,
  }) {
    return MamRequestResult._(
      status: MamRequestStatus.failure,
      jid: jid,
      isIncremental: false,
      error: error,
    );
  }

  /// 请求已加入待处理队列
  ///
  /// 当群聊未加入时，MAM 请求会入队等待
  factory MamRequestResult.pending({
    required String jid,
  }) {
    return MamRequestResult._(
      status: MamRequestStatus.pending,
      jid: jid,
      isIncremental: false,
    );
  }
}

/// MAM 批量拉取结果
class MamBatchResult {
  /// 成功的会话数
  final int successCount;

  /// 失败的会话数
  final int failureCount;

  /// 待处理的会话数（等待群加入）
  final int pendingCount;

  /// 单聊请求数
  final int chatCount;

  /// 群聊请求数
  final int mucCount;

  /// 耗时
  final Duration duration;

  const MamBatchResult({
    required this.successCount,
    required this.failureCount,
    this.pendingCount = 0,
    required this.chatCount,
    required this.mucCount,
    required this.duration,
  });

  /// 总请求数
  int get totalCount => successCount + failureCount + pendingCount;

  /// 是否全部成功
  bool get allSucceeded => failureCount == 0 && pendingCount == 0 && successCount > 0;

  @override
  String toString() =>
      'MamBatchResult(success: $successCount, fail: $failureCount, pending: $pendingCount, chat: $chatCount, muc: $mucCount)';
}

/// 待处理的群聊 MAM 请求
class _PendingMucMamRequest {
  final int? max;
  final String? afterId;
  final String? beforeId;
  final DateTime createdAt;

  _PendingMucMamRequest({
    this.max,
    this.afterId,
    this.beforeId,
  }) : createdAt = DateTime.now();

  /// 是否已超时（默认 2 分钟）
  bool isExpired([Duration timeout = const Duration(minutes: 2)]) {
    return DateTime.now().difference(createdAt) > timeout;
  }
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
  final RoomJoinStateTracker _roomStateTracker;

  // ============ 扩展依赖（完整性同步）============
  final MamSyncTasksDao _tasksDao;
  final ConversationsDao _conversationsDao;
  final MessagesDao _messagesDao;
  final GroupsDao _groupsDao;
  final RosterDao _rosterDao;
  final NetworkInfo? _networkInfo;

  /// 数据库刷新回调
  final Future<void> Function()? _flushCallback;

  /// XMPP 连接状态检查回调
  ///
  /// 用于在 MAM 请求前检查连接是否可用，避免在断开/重连时发送请求导致错误
  final bool Function()? _isConnectionAvailable;

  // ============ 内部组件 ============
  late final MamTaskExecutor _taskExecutor;
  late final MamGapDetector _gapDetector;

  // ============ 状态 ============
  /// 是否正在运行完整性同步
  bool _isRunning = false;

  /// 是否已 dispose
  bool _isDisposed = false;

  /// 待处理的群聊 MAM 请求队列
  /// Key: roomBareJid, Value: 请求参数
  final Map<String, _PendingMucMamRequest> _pendingMucMam = {};

  /// 是否网络可用
  bool _isNetworkAvailable = true;

  /// 是否因网络问题暂停
  bool _isPausedForNetwork = false;

  /// 是否正在恢复待处理任务（防止并发调用）
  bool _isResumingPendingTasks = false;

  // ===========================================================================
  // 🔧 优化: 任务执行去重窗口
  // ===========================================================================

  /// 最后一次执行待处理任务的时间
  DateTime? _lastExecutePendingTasksTime;

  /// 任务执行去重窗口（3 秒内的重复调用会被忽略）
  static const _taskExecutionDedupeWindow = Duration(seconds: 3);

  /// 去重窗口内被跳过的调用计数（用于日志）
  int _skippedExecutionCount = 0;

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
    required RoomJoinStateTracker roomStateTracker,
    required MamSyncTasksDao tasksDao,
    required ConversationsDao conversationsDao,
    required MessagesDao messagesDao,
    required GroupsDao groupsDao,
    required RosterDao rosterDao,
    NetworkInfo? networkInfo,
    Future<void> Function()? flushCallback,
    bool Function()? isConnectionAvailable,
  })  : _sendCoordinator = sendCoordinator,
        _syncMetaDao = syncMetaDao,
        _config = config,
        _eventBus = eventBus,
        _roomStateTracker = roomStateTracker,
        _tasksDao = tasksDao,
        _conversationsDao = conversationsDao,
        _messagesDao = messagesDao,
        _groupsDao = groupsDao,
        _rosterDao = rosterDao,
        _networkInfo = networkInfo,
        _flushCallback = flushCallback,
        _isConnectionAvailable = isConnectionAvailable {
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
      conversationsDao: _conversationsDao,
      config: _config,
      checkNetworkAvailable: _checkNetworkAvailable,
      checkConnectionAvailable: _checkConnectionAvailable,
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

  /// 检查 XMPP 连接是否可用
  ///
  /// 用于在发送 MAM 请求前检查，避免在断开/重连时发送请求导致 StateError
  bool _checkConnectionAvailable() {
    if (_isConnectionAvailable == null) return true;
    return _isConnectionAvailable();
  }

  /// 执行待处理的任务
  ///
  /// 🔧 优化: 添加去重窗口，3 秒内的重复调用会被忽略
  /// 避免快速连续触发导致的重复执行
  Future<void> _executePendingTasks() async {
    // 🔧 优化: 去重窗口检查
    final now = DateTime.now();
    final lastExecution = _lastExecutePendingTasksTime;
    if (lastExecution != null) {
      final elapsed = now.difference(lastExecution);
      if (elapsed < _taskExecutionDedupeWindow) {
        _skippedExecutionCount++;
        imLog(
          '🔄 任务执行去重: 距上次执行 ${elapsed.inMilliseconds}ms < ${_taskExecutionDedupeWindow.inSeconds}s，跳过 '
          '(累计跳过: $_skippedExecutionCount)',
          tag: _tag,
        );
        return;
      }
    }

    final pendingTasks = await _tasksDao.getAllPendingTasks();
    if (pendingTasks.isEmpty) return;

    // 更新最后执行时间
    _lastExecutePendingTasksTime = now;
    // 重置跳过计数
    if (_skippedExecutionCount > 0) {
      imLog('🔄 去重窗口内跳过了 $_skippedExecutionCount 次重复调用', tag: _tag);
      _skippedExecutionCount = 0;
    }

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

    // 🔧 修复：在发送请求前检查 XMPP 连接状态
    // 避免在断开/重连时发送请求导致 StateError("未连接到 XMPP 服务器")
    if (!_checkConnectionAvailable()) {
      imLogWarn(
        '⏸️ 单聊MAM请求跳过: XMPP 未连接 (jid=$normalizedJid)',
        tag: _tag,
      );
      return MamRequestResult.failure(
        jid: normalizedJid,
        error: 'XMPP 连接不可用',
      );
    }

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

    imLog(
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
      '📥 requestMucMam 入口\n'
      '   jid: $normalizedJid\n'
      '   afterId: $afterId\n'
      '   beforeId: $beforeId\n'
      '   max: $max\n'
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━',
      tag: _tag,
    );

    // 🔧 修复：在发送请求前检查 XMPP 连接状态
    if (!_checkConnectionAvailable()) {
      imLogWarn(
        '⏸️ 群聊MAM请求跳过: XMPP 未连接 (jid=$normalizedJid)',
        tag: _tag,
      );
      return MamRequestResult.failure(
        jid: normalizedJid,
        error: 'XMPP 连接不可用',
      );
    }

    // 检查房间是否已加入
    final isJoined = _roomStateTracker.isRoomJoined(normalizedJid);
    imLog('📥 群 $normalizedJid 加入状态检查: isJoined=$isJoined', tag: _tag);

    if (!isJoined) {
      // 🔧 修复：检查是否已存在待处理任务，避免重复创建
      final existingTask = await _tasksDao.getPendingMucJoinTask(normalizedJid);
      if (existingTask != null) {
        imLog(
          '⏳ 群 $normalizedJid 已有待处理任务 (id=${existingTask.id})，跳过重复创建',
          tag: _tag,
        );
        // 更新内存队列（以防内存队列被清空）
        _pendingMucMam[normalizedJid] = _PendingMucMamRequest(
          max: max,
          afterId: afterId,
          beforeId: beforeId,
        );
        return MamRequestResult.pending(jid: normalizedJid);
      }

      // 持久化到数据库，避免应用重启后丢失
      await _tasksDao.createPendingMucJoinTask(
        roomBareJid: normalizedJid,
        max: max,
        afterId: afterId,
        beforeId: beforeId,
      );

      // 同时保留内存队列用于快速查找（群加入时优先检查）
      _pendingMucMam[normalizedJid] = _PendingMucMamRequest(
        max: max,
        afterId: afterId,
        beforeId: beforeId,
      );
      imLog(
        '⏳ 群 $normalizedJid 未加入，MAM 请求已持久化到数据库\n'
        '   MamManager.hashCode: $hashCode\n'
        '   队列大小: ${_pendingMucMam.length}\n'
        '   队列内容: ${_pendingMucMam.keys.toList()}',
        tag: _tag,
      );
      return MamRequestResult.pending(jid: normalizedJid);
    }

    // 已加入，执行实际请求
    imLog('📥 群 $normalizedJid 已加入，开始执行 MAM 请求', tag: _tag);
    return _doRequestMucMam(
      normalizedJid,
      max: max,
      afterId: afterId,
      beforeId: beforeId,
    );
  }

  /// 执行实际的群聊 MAM 请求
  Future<MamRequestResult> _doRequestMucMam(
    String normalizedJid, {
    int? max,
    String? afterId,
    String? beforeId,
  }) async {
    final isIncremental = afterId != null && afterId.isNotEmpty;

    imLog(
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
      '📤 _doRequestMucMam 开始\n'
      '   jid: $normalizedJid\n'
      '   afterId: $afterId\n'
      '   beforeId: $beforeId\n'
      '   max: $max\n'
      '   isIncremental: $isIncremental\n'
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━',
      tag: _tag,
    );

    // 🔧 修复：在发送请求前检查 XMPP 连接状态（可能从待处理队列恢复调用）
    if (!_checkConnectionAvailable()) {
      imLogWarn(
        '⏸️ 群聊MAM请求跳过: XMPP 未连接 (jid=$normalizedJid)',
        tag: _tag,
      );
      return MamRequestResult.failure(
        jid: normalizedJid,
        error: 'XMPP 连接不可用',
      );
    }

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
    imLog(
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
      '📥 fetchForConversations 开始\n'
      '   MamManager.hashCode: $hashCode\n'
      '   会话数: ${jids.length}\n'
      '   priority: $priority\n'
      '   已加入房间数: ${_roomStateTracker.joinedRoomCount}\n'
      '   已加入房间: ${_roomStateTracker.joinedRooms}\n'
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━',
      tag: _tag,
    );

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

    imLog(
      '   单聊: ${chatJids.length} 个\n'
      '   群聊: ${mucJids.length} 个\n'
      '   群聊 JIDs: $mucJids',
      tag: _tag,
    );

    // 优先会话用更高的并发数
    final batchSize = priority ? 10 : _config.mamBatchConcurrency;
    final delayMs = priority ? 50 : _config.mamBatchDelayMs;

    int successCount = 0;
    int failureCount = 0;
    int pendingCount = 0;

    // 单聊和群聊并发拉取
    final chatFuture = _batchFetch(chatJids, batchSize, delayMs, _fetchChatMam, token);
    final mucFuture = _batchFetchMuc(mucJids, batchSize, delayMs, token);

    final results = await Future.wait([chatFuture, mucFuture]);

    // 单聊结果
    final chatResult = results[0] as (int, int);
    successCount += chatResult.$1;
    failureCount += chatResult.$2;

    // 群聊结果（包含 pending）
    final mucResult = results[1] as (int, int, int);
    successCount += mucResult.$1;
    failureCount += mucResult.$2;
    pendingCount += mucResult.$3;

    // 等待数据库写入完成
    await _flushCallback?.call();

    stopwatch.stop();

    final result = MamBatchResult(
      successCount: successCount,
      failureCount: failureCount,
      pendingCount: pendingCount,
      chatCount: chatJids.length,
      mucCount: mucJids.length,
      duration: stopwatch.elapsed,
    );

    imLogSuccess('📥 批量 MAM 完成: $result (${stopwatch.elapsedMilliseconds}ms)',
        tag: _tag);

    return result;
  }

  /// 批量拉取（带并发控制）- 用于单聊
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

  /// 批量拉取群聊 MAM（带并发控制）
  ///
  /// 返回三元组：(成功数, 失败数, 待处理数)
  Future<(int success, int fail, int pending)> _batchFetchMuc(
    List<String> jids,
    int batchSize,
    int delayMs,
    CancellationToken token,
  ) async {
    int success = 0;
    int fail = 0;
    int pending = 0;

    for (var i = 0; i < jids.length; i += batchSize) {
      token.throwIfCancelled();

      final batch = jids.skip(i).take(batchSize).toList();
      final results = await Future.wait(
        batch.map((jid) => _fetchMucMam(jid, token)),
      );

      for (final status in results) {
        switch (status) {
          case MamRequestStatus.success:
            success++;
            break;
          case MamRequestStatus.failure:
            fail++;
            break;
          case MamRequestStatus.pending:
            pending++;
            break;
        }
      }

      // 批次间延迟
      if (i + batchSize < jids.length) {
        await Future.delayed(Duration(milliseconds: delayMs));
      }
    }

    return (success, fail, pending);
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
  ///
  /// 返回值：
  /// - `MamRequestStatus.success` - 成功
  /// - `MamRequestStatus.pending` - 等待群加入
  /// - `MamRequestStatus.failure` - 失败
  Future<MamRequestStatus> _fetchMucMam(
      String mucBareJid, CancellationToken token) async {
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

      return result.status;
    } on CancelledException {
      rethrow;
    } catch (e) {
      return MamRequestStatus.failure;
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

  @override
  Future<int> resumePendingTasks() async {
    // 🔧 防止并发调用
    if (_isResumingPendingTasks) {
      imLog('📋 已有恢复任务在执行中，跳过', tag: _tag);
      return 0;
    }

    _isResumingPendingTasks = true;

    // 🔧 修复：重连后恢复因断网而中断的任务
    // 场景：断网时任务状态为 inProgress，重连后需要继续执行
    try {
      final pendingTasks = await _tasksDao.getAllPendingTasks();
      if (pendingTasks.isEmpty) {
        imLog('📋 无待恢复的 MAM 任务', tag: _tag);
        return 0;
      }

      imLog('📋 发现 ${pendingTasks.length} 个待恢复的 MAM 任务', tag: _tag);

      // 将 inProgress 任务重置为 pending，让执行器重新调度
      int resetCount = 0;
      for (final task in pendingTasks) {
        if (task.status == 'in_progress') {
          await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.pending);
          resetCount++;
          imLog(
            '   ↻ 重置任务 ${task.id}: ${task.conversationBareJid} (inProgress → pending)',
            tag: _tag,
          );
        }
      }

      if (resetCount > 0) {
        imLog('📋 已重置 $resetCount 个中断的任务为 pending', tag: _tag);
      }

      // 执行待恢复的任务
      final tasksToExecute = await _tasksDao.getAllPendingTasks();
      if (tasksToExecute.isNotEmpty) {
        imLog('▶️ 开始执行 ${tasksToExecute.length} 个待恢复任务...', tag: _tag);
        await _taskExecutor.executeTasks(tasksToExecute);
      }

      return pendingTasks.length;
    } catch (e, stack) {
      imLogError('恢复待处理任务失败', tag: _tag, error: e, stackTrace: stack);
      return 0;
    } finally {
      _isResumingPendingTasks = false;
    }
  }

  @override
  Future<int> restorePendingMucJoinTasks() async {
    try {
      // 1. 清理过期任务（默认 10 分钟超时）
      final cleanedCount = await _tasksDao.cleanupExpiredPendingMucJoinTasks();
      if (cleanedCount > 0) {
        imLog('🧹 清理了 $cleanedCount 个过期的待群加入任务', tag: _tag);
      }

      // 2. 获取剩余的待处理任务
      final pendingTasks = await _tasksDao.getPendingMucJoinTasks();
      if (pendingTasks.isEmpty) {
        imLog('📋 无待群加入的 MAM 任务需要恢复', tag: _tag);
        return 0;
      }

      imLog('📋 发现 ${pendingTasks.length} 个待群加入的 MAM 任务', tag: _tag);

      // 3. 检查这些群是否已加入
      int activatedCount = 0;
      for (final task in pendingTasks) {
        final isJoined = _roomStateTracker.isRoomJoined(task.conversationBareJid);
        if (isJoined) {
          // 群已加入，激活任务
          await _tasksDao.activatePendingMucJoinTask(task.id);
          activatedCount++;
          imLog('   ✅ ${task.conversationBareJid} 已加入，激活任务 ${task.id}', tag: _tag);
        } else {
          // 🔧 修复：添加超时诊断日志
          final taskAge = DateTime.now().toUtc().difference(task.createdAt);
          const timeoutDuration = Duration(minutes: 10);
          final remaining = timeoutDuration - taskAge;
          imLog(
            '   ⏳ ${task.conversationBareJid} 未加入，继续等待\n'
            '      任务创建时间: ${task.createdAt}\n'
            '      已等待: ${taskAge.inMinutes}分${taskAge.inSeconds % 60}秒\n'
            '      剩余超时: ${remaining.isNegative ? "已超时" : "${remaining.inMinutes}分${remaining.inSeconds % 60}秒"}',
            tag: _tag,
          );
        }
      }

      // 4. 执行已激活的任务
      if (activatedCount > 0) {
        imLog('▶️ 开始执行 $activatedCount 个已激活的任务...', tag: _tag);
        await _executePendingTasks();
      }

      return pendingTasks.length;
    } catch (e, stack) {
      imLogError('恢复待群加入任务失败', tag: _tag, error: e, stackTrace: stack);
      return 0;
    }
  }

  /// 初始化同步元数据
  ///
  /// 🔧 修复：使用消息时间戳而非会话 updatedAt
  /// 覆盖安装场景下，updatedAt 可能是会话创建时间或置顶操作时间，
  /// 而非最后消息的实际时间戳，导致无法正确拉取历史消息。
  Future<void> _initializeSyncMeta() async {
    final existingMeta = await _syncMetaDao.getAllEnabled();
    if (existingMeta.isNotEmpty) {
      imLog('📊 已有 ${existingMeta.length} 个同步元数据', tag: _tag);
      return;
    }

    imLog('📊 初始化同步元数据...', tag: _tag);
    final conversations = await _conversationsDao.getAllConversations();

    // 🔧 修复：使用消息时间戳而非会话 updatedAt
    final conversationData = <({String conversationBareJid, DateTime updatedAt})>[];

    for (final c in conversations) {
      DateTime syncStartTime;

      // 优先使用最后一条消息的时间戳
      final lastMessage = await _messagesDao.getLastMessage(c.bareJid);
      if (lastMessage != null) {
        syncStartTime = DateTime.fromMillisecondsSinceEpoch(
          lastMessage.timestamp,
          isUtc: true,
        );
        imLog('📊 会话 ${c.bareJid}: 使用消息时间戳 $syncStartTime', tag: _tag);
      } else if (c.lastMessageTimestamp > 0) {
        // 回退：使用会话中记录的最后消息时间戳
        syncStartTime = DateTime.fromMillisecondsSinceEpoch(
          c.lastMessageTimestamp,
          isUtc: true,
        );
        imLog('📊 会话 ${c.bareJid}: 使用会话记录时间戳 $syncStartTime', tag: _tag);
      } else {
        // 最终回退：使用当前时间减去 1 天（新会话）
        syncStartTime = DateTime.now().toUtc().subtract(const Duration(days: 1));
        imLog('📊 会话 ${c.bareJid}: 新会话，从1天前开始', tag: _tag);
      }

      conversationData.add((
        conversationBareJid: c.bareJid,
        updatedAt: syncStartTime,
      ));
    }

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

    // 过滤空 JID（数据异常时可能出现空字符串）
    allJids.removeWhere((jid) => jid.isEmpty);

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
  Future<void> onRoomJoined(String roomJid) async {
    final roomBareJid = JidHelper.normalizeBareJid(roomJid);
    imLog(
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
      '✅ onRoomJoined 被调用\n'
      '   MamManager.hashCode: $hashCode\n'
      '   roomJid: $roomJid\n'
      '   normalized: $roomBareJid\n'
      '   待处理队列: ${_pendingMucMam.length} 个\n'
      '   待处理 JIDs: ${_pendingMucMam.keys.toList()}\n'
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━',
      tag: _tag,
    );

    // 1. 标记房间已加入
    _roomStateTracker.markRoomJoined(roomBareJid);
    imLog('   → 已标记房间加入状态', tag: _tag);

    // 2. 清理过期的待处理请求
    _cleanupExpiredPendingMam();

    // 3. 🔧 修复：优先检查持久化的待处理任务（数据库）
    final pendingTask = await _tasksDao.getPendingMucJoinTask(roomBareJid);
    if (pendingTask != null) {
      imLog(
        '🔄 群 $roomBareJid 有持久化的待处理 MAM 任务 (id=${pendingTask.id})，激活执行\n'
        '   startStanzaId: ${pendingTask.startStanzaId}\n'
        '   endStanzaId: ${pendingTask.endStanzaId}\n'
        '   maxCount: ${pendingTask.maxCount}',
        tag: _tag,
      );

      // 激活任务（改为 pending 状态）
      await _tasksDao.activatePendingMucJoinTask(pendingTask.id);

      // 同时清理内存队列
      _pendingMucMam.remove(roomBareJid);

      // 触发任务执行
      _executePendingTasks();
    } else {
      // 4. 检查内存队列（兼容旧逻辑 / 未持久化的请求）
      final memoryPending = _pendingMucMam.remove(roomBareJid);
      if (memoryPending != null) {
        imLog(
          '🔄 群 $roomBareJid 内存队列有待处理 MAM 请求，开始执行\n'
          '   afterId: ${memoryPending.afterId}\n'
          '   beforeId: ${memoryPending.beforeId}\n'
          '   max: ${memoryPending.max}',
          tag: _tag,
        );

        // 异步执行 MAM 请求，不阻塞当前流程
        _doRequestMucMam(
          roomBareJid,
          max: memoryPending.max,
          afterId: memoryPending.afterId,
          beforeId: memoryPending.beforeId,
        ).then((result) {
          if (result.success) {
            imLogSuccess('🔄 待处理 MAM 完成: $roomBareJid', tag: _tag);
          } else {
            imLogWarn('🔄 待处理 MAM 失败: $roomBareJid - ${result.error}', tag: _tag);
          }
        });
      } else {
        imLog('   → 该群无待处理的 MAM 请求', tag: _tag);
      }
    }

    // 5. 重置同步元数据
    await _tasksDao.cancelAllForConversation(roomBareJid);
    await _syncMetaDao.reset(roomBareJid);
    await _syncMetaDao.updateLastSyncedUntil(roomBareJid, DateTime.now().toUtc());
    imLog('   → 已重置同步元数据', tag: _tag);
  }

  @override
  @Deprecated('Use onRoomJoined instead')
  Future<void> onRejoinedRoom(String roomJid) async {
    // 兼容旧代码，委托给 onRoomJoined
    await onRoomJoined(roomJid);
  }

  @override
  Future<void> onConversationDeleted(String rawBareJid) async {
    final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);
    imLog('🗑️ 清理会话同步数据 $conversationBareJid', tag: _tag);

    try {
      // 清理待处理队列（内存）
      _pendingMucMam.remove(conversationBareJid);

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

      // 🔧 修复：明确删除 pending_muc_join 状态的任务
      final pendingMucJoinDeleted =
          await _tasksDao.deletePendingMucJoinTask(conversationBareJid);
      if (pendingMucJoinDeleted > 0) {
        imLog('🗑️ 删除 $pendingMucJoinDeleted 个待群加入任务', tag: _tag);
      }

      await _syncMetaDao.reset(conversationBareJid);
      imLog('🗑️ 已清理同步元数据', tag: _tag);
    } catch (e) {
      imLogWarn('⚠️ 清理会话同步数据失败', tag: _tag, error: e);
    }
  }

  // ===========================================================================
  // 待处理队列管理
  // ===========================================================================

  @override
  void clearPendingMucMam() {
    final count = _pendingMucMam.length;
    if (count > 0) {
      final jids = _pendingMucMam.keys.toList();
      _pendingMucMam.clear();

      // 🔧 修复：同步清理数据库中的待处理任务
      Future(() async {
        try {
          int dbClearedCount = 0;
          for (final jid in jids) {
            dbClearedCount += await _tasksDao.deletePendingMucJoinTask(jid);
          }
          if (dbClearedCount > 0) {
            imLog('🧹 已清理数据库中的 $dbClearedCount 个待群加入任务', tag: _tag);
          }
        } catch (e) {
          imLogWarn('清理数据库待处理任务失败: $e', tag: _tag);
        }
      });

      imLogWarn(
        '🧹 clearPendingMucMam 被调用！\n'
        '   MamManager.hashCode: $hashCode\n'
        '   清空 $count 个待处理请求\n'
        '   被清空的 JIDs: $jids',
        tag: _tag,
      );
    }
  }

  @override
  void removePendingMucMam(String roomJid) {
    final normalizedJid = JidHelper.normalizeBareJid(roomJid);
    final removed = _pendingMucMam.remove(normalizedJid);

    // 🔧 修复：同时清理数据库中的待处理任务
    Future(() async {
      try {
        final dbDeleted = await _tasksDao.deletePendingMucJoinTask(normalizedJid);
        if (dbDeleted > 0) {
          imLog('🧹 已清理数据库中的 $dbDeleted 个待群加入任务: $normalizedJid', tag: _tag);
        }
      } catch (e) {
        imLogWarn('清理数据库待处理任务失败: $e', tag: _tag);
      }
    });

    if (removed != null) {
      imLogWarn(
        '🧹 removePendingMucMam 被调用！\n'
        '   MamManager.hashCode: $hashCode\n'
        '   移除: $normalizedJid\n'
        '   剩余队列: ${_pendingMucMam.length} 个',
        tag: _tag,
      );
    }
  }

  @override
  int get pendingMucMamCount => _pendingMucMam.length;

  /// 清理过期的待处理请求
  void _cleanupExpiredPendingMam() {
    final expiredJids = <String>[];
    for (final entry in _pendingMucMam.entries) {
      if (entry.value.isExpired()) {
        expiredJids.add(entry.key);
      }
    }
    for (final jid in expiredJids) {
      _pendingMucMam.remove(jid);
      imLogWarn('⏱️ 待处理 MAM 请求超时: $jid', tag: _tag);
    }
  }

  // ===========================================================================
  // 资源清理
  // ===========================================================================

  @override
  void dispose() {
    _isDisposed = true;
    _isRunning = false;

    // 清空待处理队列
    _pendingMucMam.clear();

    _networkSubscription?.cancel();
    _networkDebounceTimer?.cancel();

    _taskExecutor.dispose();
    _gapDetector.dispose();

    imLog('MamManager disposed', tag: _tag);
  }
}
