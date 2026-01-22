/// MAM 任务执行器
///
/// MamManager 的内部组件，负责执行 MAM 同步任务：
/// - 正向分页（增量同步）
/// - 反向分页（首次同步）
/// - 任务失败处理
/// - MAM 查询封装
///
/// 架构：MamManager 内部组合 MamGapDetector + MamTaskExecutor
library;

import 'dart:async';
import 'dart:math' show min;

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/domain/models/mam_reference.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/mam_sync_tasks_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversation_sync_meta_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/app_database.dart' show MamSyncTask;
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import '../../../module/send_coordinator.dart';

// ============================================================================
// 数据类
// ============================================================================

/// MAM 分页查询结果
///
/// ⚠️ 命名说明（与 RSM 规范相反，源自 IQProcessor 的设计）:
/// - [firstStanzaId] = resultSet.last = **newest**（用于 Forward paging 的 afterId）
/// - [lastStanzaId] = resultSet.first = **oldest**（用于 Reverse paging 的 beforeId）
class MamPageResult {
  /// 页面最新消息的 stanzaId（实际来自 resultSet.last）
  ///
  /// Forward paging 时用作下一页的 afterId
  final String? firstStanzaId;

  /// 页面最旧消息的 stanzaId（实际来自 resultSet.first）
  ///
  /// Reverse paging 时用作下一页的 beforeId
  final String? lastStanzaId;

  /// 消息数量
  final int messageCount;

  /// 是否完成（无更多消息）
  final bool complete;

  const MamPageResult({
    this.firstStanzaId,
    this.lastStanzaId,
    required this.messageCount,
    required this.complete,
  });

  @override
  String toString() =>
      'MamPageResult(first: $firstStanzaId, last: $lastStanzaId, count: $messageCount, complete: $complete)';
}

/// MAM 查询异常
///
/// 当服务器返回 MAM 错误响应时抛出（如 item-not-found）
class MamQueryException implements Exception {
  /// 错误条件（如 item-not-found, not-allowed）
  final String errorCondition;

  /// 错误描述文本
  final String? errorText;

  /// 会话 JID
  final String? conversationBareJid;

  const MamQueryException({
    required this.errorCondition,
    this.errorText,
    this.conversationBareJid,
  });

  /// 房间是否不存在
  bool get isRoomNotFound => errorCondition == 'item-not-found';

  /// 是否为不可恢复的错误（不应重试）
  ///
  /// 包含以下情况：
  /// - item-not-found: 房间不存在
  /// - forbidden: 无权限访问
  /// - not-allowed: 操作不允许
  /// - undefined-condition + "does not exist": 房间不存在的另一种表示
  bool get isUnrecoverable {
    // 明确的不可恢复条件
    if (errorCondition == 'item-not-found' ||
        errorCondition == 'forbidden' ||
        errorCondition == 'not-allowed') {
      return true;
    }

    // undefined-condition 需要检查 errorText
    if (errorCondition == 'undefined-condition') {
      final text = errorText?.toLowerCase() ?? '';
      if (text.contains('does not exist') ||
          text.contains('not found') ||
          text.contains('no such')) {
        return true;
      }
    }

    return false;
  }

  @override
  String toString() =>
      'MamQueryException($errorCondition: $errorText, jid: $conversationBareJid)';
}

// ============================================================================
// MAM 任务执行器
// ============================================================================

/// MAM 任务执行器
///
/// 负责执行单个 MAM 同步任务的完整流程
class MamTaskExecutor {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final MamSyncTasksDao _tasksDao;
  final ConversationSyncMetaDao _syncMetaDao;
  final ConversationsDao _conversationsDao;
  final ImConfig _config;
  final Future<void> Function()? _flushCallback;

  /// 网络检查回调
  final Future<bool> Function() _checkNetworkAvailable;

  /// XMPP 连接检查回调
  final bool Function() _checkConnectionAvailable;

  /// 网络暂停回调
  final void Function(bool) _onNetworkPaused;

  /// MAM 响应等待器
  final _mamResponseCompleters = <String, Completer<MamPageResult>>{};

  /// MAM 事件订阅
  StreamSubscription<IMEvent>? _mamEventSubscription;

  /// MAM 错误事件订阅
  StreamSubscription<IMEvent>? _mamErrorSubscription;

  /// 最大重试次数
  static const _maxRetryCount = 3;

  /// 基础重试延迟（毫秒）
  static const _baseRetryDelayMs = 1000;

  /// 任务重试计数
  final _retryCountMap = <int, int>{};

  /// P1-3: 是否请求暂停（应用进入后台时设置）
  bool _pauseRequested = false;

  /// P1-3: 当前执行中的任务（用于保存进度）
  MamSyncTask? _currentTask;
  String? _currentCursor;
  int _currentSyncedCount = 0;

  /// 日志标签
  static const String _tag = 'MAM';

  MamTaskExecutor({
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
    required MamSyncTasksDao tasksDao,
    required ConversationSyncMetaDao syncMetaDao,
    required ConversationsDao conversationsDao,
    required ImConfig config,
    required Future<bool> Function() checkNetworkAvailable,
    required bool Function() checkConnectionAvailable,
    required void Function(bool) onNetworkPaused,
    Future<void> Function()? flushCallback,
  })  : _sendCoordinator = sendCoordinator,
        _eventBus = eventBus,
        _tasksDao = tasksDao,
        _syncMetaDao = syncMetaDao,
        _conversationsDao = conversationsDao,
        _config = config,
        _checkNetworkAvailable = checkNetworkAvailable,
        _checkConnectionAvailable = checkConnectionAvailable,
        _onNetworkPaused = onNetworkPaused,
        _flushCallback = flushCallback {
    _subscribeToMamEvents();
  }

  /// 订阅 MAM 事件
  void _subscribeToMamEvents() {
    // 订阅成功响应
    _mamEventSubscription = _eventBus.on<MamPageCompleted>().listen((event) {
      final completer = _mamResponseCompleters.remove(event.queryId);
      if (completer != null && !completer.isCompleted) {
        completer.complete(MamPageResult(
          firstStanzaId: event.firstStanzaId,
          lastStanzaId: event.lastStanzaId,
          messageCount: event.messageCount,
          complete: event.complete,
        ));
      }
    });

    // 订阅错误响应（如 item-not-found: Conference room does not exist）
    _mamErrorSubscription = _eventBus.on<MamQueryError>().listen((event) {
      final completer = _mamResponseCompleters.remove(event.queryId);
      if (completer != null && !completer.isCompleted) {
        completer.completeError(
          MamQueryException(
            errorCondition: event.errorCondition,
            errorText: event.errorText,
            conversationBareJid: event.conversationBareJid,
          ),
        );
      }
    });
  }

  /// 执行任务列表
  Future<void> executeTasks(List<MamSyncTask> tasks) async {
    for (final task in tasks) {
      try {
        await executeTask(task);
      } catch (e) {
        imLogError('执行任务 ${task.id} 失败', tag: _tag, error: e);
      }
    }
  }

  /// 执行单个任务
  Future<void> executeTask(MamSyncTask task) async {
    imLog('🔄 执行任务: id=${task.id}, jid=${task.conversationBareJid}');

    // 🔧 防护：空 JID 直接标记为失败
    if (task.conversationBareJid.isEmpty) {
      imLogWarn('⚠️ 任务 ${task.id} 的 conversationBareJid 为空，标记为失败', tag: _tag);
      await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.failed);
      return;
    }

    // 🔧 修复：在执行前检查 XMPP 连接状态
    // 如果未连接，跳过执行（不计入重试，保持 pending 状态）
    if (!_checkConnectionAvailable()) {
      imLogWarn(
        '⏸️ XMPP 未连接，跳过任务 ${task.id} (保持 pending 状态)',
        tag: _tag,
      );
      return;
    }

    // P1-3: 追踪当前任务
    _currentTask = task;
    _currentCursor = task.currentCursor;
    _currentSyncedCount = task.syncedCount;

    // 更新任务状态为进行中
    await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.inProgress);

    // ⭐ Phase 3: 标记 SyncMeta 开始同步
    await _syncMetaDao.startSegmentedSync(
      task.conversationBareJid,
      rangeStart: task.rangeStartTime,
      rangeEnd: task.rangeEndTime,
    );

    try {
      // 选择分页策略
      // Phase R12: 优先使用 currentCursor，startStanzaId 作为 afterId 的默认值
      final cursorOrStartId = task.currentCursor ?? task.startStanzaId;

      if (cursorOrStartId != null && cursorOrStartId.isNotEmpty) {
        // 增量同步：正向分页
        await _executeForwardPaginationWithCursor(task, cursorOrStartId);
      } else {
        // 首次同步：反向分页
        await _executeBackwardPagination(task);
      }

      // 刷新数据库写入
      await _flushCallback?.call();
    } catch (e, stack) {
      imLogError('任务 ${task.id} 执行出错', tag: _tag, error: e, stackTrace: stack);
      await _handleTaskFailure(task, e);
    } finally {
      // P1-3: 清除当前任务追踪
      _currentTask = null;
    }
  }

  /// 正向分页（增量同步）
  Future<void> _executeForwardPaginationWithCursor(
      MamSyncTask task, String afterId) async {
    imLog('🔄 正向增量同步 (afterId: $afterId)', tag: _tag);

    String? currentAfterId = afterId;
    String? latestStanzaId;
    DateTime? latestTimestamp;
    bool complete = false;
    bool reachedMessageLimit = false;
    int totalSynced = task.syncedCount;

    while (!complete) {
      // P1-3: 暂停检查
      if (_pauseRequested) {
        imLogWarn('⏸ 收到暂停请求，保存进度后退出', tag: _tag);
        _currentCursor = currentAfterId;
        _currentSyncedCount = totalSynced;
        await saveCurrentProgress();
        return;
      }

      // 网络检查
      if (!await _checkNetworkAvailable()) {
        imLogWarn('⏸ 网络断开，暂停任务 ${task.id}');
        _onNetworkPaused(true);
        await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.pending);
        await _syncMetaDao.updateSyncProgress(
          task.conversationBareJid,
          cursor: currentAfterId,
          syncedCount: totalSynced,
        );
        return;
      }

      // 🔧 修复：XMPP 连接检查（与网络检查类似处理）
      if (!_checkConnectionAvailable()) {
        imLogWarn('⏸️ XMPP 未连接，暂停任务 ${task.id}', tag: _tag);
        await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.pending);
        await _syncMetaDao.updateSyncProgress(
          task.conversationBareJid,
          cursor: currentAfterId,
          syncedCount: totalSynced,
        );
        return;
      }

      // MAM 查询
      final result = await _queryMamPage(
        conversationBareJid: task.conversationBareJid,
        afterId: currentAfterId,
        rangeStart: task.rangeStartTime,
        rangeEnd: task.rangeEndTime,
      );

      totalSynced += result.messageCount;

      // Forward paging: 用 newest (firstStanzaId) 作为下一页的 afterId
      // 注意: firstStanzaId 实际是 resultSet.last = newest（命名反直觉，见 IQProcessor 注释）
      if (result.firstStanzaId != null) {
        currentAfterId = result.firstStanzaId;
        latestStanzaId = result.firstStanzaId;
        latestTimestamp = DateTime.now().toUtc();
      }

      // 更新进度
      await _tasksDao.updateProgress(
        task.id,
        currentCursor: currentAfterId,
        syncedCount: totalSynced,
      );
      await _syncMetaDao.updateSyncProgress(
        task.conversationBareJid,
        cursor: currentAfterId,
        syncedCount: totalSynced,
      );

      // 检查上限
      if (totalSynced >= _config.mamCatchupMaxMessages) {
        reachedMessageLimit = true;
        imLog('⚠️ 任务 ${task.id} 达到消息数上限 '
            '(${_config.mamCatchupMaxMessages} 条)，停止同步', tag: _tag);
        complete = true;
      } else if (task.endStanzaId != null &&
          currentAfterId == task.endStanzaId) {
        complete = true;
        imLog('🔄 到达任务 endStanzaId: ${task.endStanzaId}', tag: _tag);
      } else {
        complete = result.complete || result.messageCount == 0;
      }

      imLog('🔄 任务 ${task.id} 进度: $totalSynced 条, complete=$complete');
    }

    // 任务完成
    _retryCountMap.remove(task.id);
    await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.completed);

    // 更新 Catchup 状态
    final catchupRef = latestStanzaId != null
        ? MamReference(
            timestamp: latestTimestamp?.millisecondsSinceEpoch ??
                DateTime.now().toUtc().millisecondsSinceEpoch,
            stanzaId: latestStanzaId,
          )
        : null;

    await _syncMetaDao.completeCatchup(
      task.conversationBareJid,
      hasMessagesLeft: reachedMessageLimit,
      catchupReference: catchupRef?.toAttribute(),
      syncedUntil: task.rangeEndTime,
    );

    if (latestStanzaId != null) {
      await _syncMetaDao.updateOnlineStanzaId(
        task.conversationBareJid,
        latestStanzaId,
        task.rangeEndTime,
      );
      imLog('📌 更新 lastOnlineStanzaId: $latestStanzaId', tag: _tag);
    }

    if (reachedMessageLimit) {
      imLogSuccess('✅ 任务 ${task.id} 达到上限停止, 共 $totalSynced 条消息 '
          '(hasMessagesLeftOnServer=true)');
    } else {
      imLogSuccess('✅ 任务 ${task.id} 完成 (增量), 共 $totalSynced 条新消息');
    }
  }

  /// 反向分页（首次同步）
  Future<void> _executeBackwardPagination(MamSyncTask task) async {
    imLog('🔄 反向全量同步 (首次)', tag: _tag);

    String? beforeId = task.currentCursor ?? task.pagingBeforeId;
    String? firstPageLastStanzaId;
    DateTime? firstPageTimestamp;
    bool isFirstPage = (beforeId == null || beforeId.isEmpty);
    bool complete = false;
    bool reachedMessageLimit = false;
    int totalSynced = task.syncedCount;

    while (!complete) {
      // P1-3: 暂停检查
      if (_pauseRequested) {
        imLogWarn('⏸ 收到暂停请求，保存进度后退出', tag: _tag);
        _currentCursor = beforeId;
        _currentSyncedCount = totalSynced;
        await saveCurrentProgress();
        return;
      }

      // 网络检查
      if (!await _checkNetworkAvailable()) {
        imLogWarn('⏸ 网络断开，暂停任务 ${task.id}');
        _onNetworkPaused(true);
        await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.pending);
        await _syncMetaDao.updateSyncProgress(
          task.conversationBareJid,
          cursor: beforeId,
          syncedCount: totalSynced,
        );
        return;
      }

      // 🔧 修复：XMPP 连接检查（与网络检查类似处理）
      if (!_checkConnectionAvailable()) {
        imLogWarn('⏸️ XMPP 未连接，暂停任务 ${task.id}', tag: _tag);
        await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.pending);
        await _syncMetaDao.updateSyncProgress(
          task.conversationBareJid,
          cursor: beforeId,
          syncedCount: totalSynced,
        );
        return;
      }

      // MAM 查询
      final result = await _queryMamPage(
        conversationBareJid: task.conversationBareJid,
        beforeId: beforeId,
        rangeStart: task.rangeStartTime,
        rangeEnd: task.rangeEndTime,
      );

      totalSynced += result.messageCount;
      beforeId = result.lastStanzaId;

      // 记录第一页的最新消息
      if (isFirstPage && result.firstStanzaId != null) {
        firstPageLastStanzaId = result.firstStanzaId;
        firstPageTimestamp = DateTime.now().toUtc();
        isFirstPage = false;
      }

      // 更新进度
      await _tasksDao.updateProgress(
        task.id,
        currentCursor: beforeId,
        syncedCount: totalSynced,
      );
      await _syncMetaDao.updateSyncProgress(
        task.conversationBareJid,
        cursor: beforeId,
        syncedCount: totalSynced,
      );

      // 检查上限
      if (totalSynced >= _config.mamCatchupMaxMessages) {
        reachedMessageLimit = true;
        imLog('⚠️ 任务 ${task.id} 达到消息数上限 '
            '(${_config.mamCatchupMaxMessages} 条)，停止同步', tag: _tag);
        complete = true;
      } else if (task.endStanzaId != null && beforeId == task.endStanzaId) {
        complete = true;
        imLog('🔄 到达任务 endStanzaId: ${task.endStanzaId}', tag: _tag);
      } else {
        complete = result.complete || result.messageCount == 0;
      }

      imLog('🔄 任务 ${task.id} 进度: $totalSynced 条, complete=$complete');
    }

    // 任务完成
    _retryCountMap.remove(task.id);
    await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.completed);

    // 更新 Catchup 状态
    final catchupRef = firstPageLastStanzaId != null
        ? MamReference(
            timestamp: firstPageTimestamp?.millisecondsSinceEpoch ??
                DateTime.now().toUtc().millisecondsSinceEpoch,
            stanzaId: firstPageLastStanzaId,
          )
        : null;

    await _syncMetaDao.completeCatchup(
      task.conversationBareJid,
      hasMessagesLeft: reachedMessageLimit,
      catchupReference: catchupRef?.toAttribute(),
      syncedUntil: task.rangeEndTime,
    );

    if (firstPageLastStanzaId != null) {
      await _syncMetaDao.updateOnlineStanzaId(
        task.conversationBareJid,
        firstPageLastStanzaId,
        task.rangeEndTime,
      );
      imLog('📌 更新 lastOnlineStanzaId: $firstPageLastStanzaId', tag: _tag);
    }

    if (reachedMessageLimit) {
      imLogSuccess('✅ 任务 ${task.id} 达到上限停止, 共 $totalSynced 条消息 '
          '(hasMessagesLeftOnServer=true)');
    } else {
      imLogSuccess('✅ 任务 ${task.id} 完成 (反向), 共 $totalSynced 条消息');
    }
  }

  /// 处理任务失败
  Future<void> _handleTaskFailure(MamSyncTask task, Object error) async {
    // 检查是否为不可恢复的错误（如房间不存在）
    if (error is MamQueryException && error.isUnrecoverable) {
      _retryCountMap.remove(task.id);
      await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.failed);
      await _syncMetaDao.resetSyncProgress(task.conversationBareJid);
      imLogWarn(
        '⏭️ 任务 ${task.id} 遇到不可恢复错误，跳过重试: '
        '${error.errorCondition} - ${error.errorText}',
        tag: _tag,
      );
      return;
    }

    final retryCount = _retryCountMap[task.id] ?? 0;

    if (retryCount < _maxRetryCount) {
      _retryCountMap[task.id] = retryCount + 1;

      // 指数退避
      final delayMs = _baseRetryDelayMs * (1 << retryCount);
      imLogWarn('任务 ${task.id} 失败，将在 ${delayMs}ms 后重试 '
          '(${retryCount + 1}/$_maxRetryCount)');

      await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.pending);
      // 实际重试由调用方调度
    } else {
      _retryCountMap.remove(task.id);
      await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.failed);
      await _syncMetaDao.resetSyncProgress(task.conversationBareJid);
      imLogError('任务 ${task.id} 达到最大重试次数，标记为失败', tag: _tag);
    }
  }

  /// 查询 MAM 分页
  ///
  /// 会自动考虑会话隐藏状态：
  /// - 如果会话被隐藏，只拉取 hiddenAt 之后的消息
  /// - 防止用户删除会话后，MAM 同步把旧消息拉回来
  ///
  /// 注意：调用前应先通过 _checkConnectionAvailable() 检查连接状态
  Future<MamPageResult> _queryMamPage({
    required String conversationBareJid,
    String? afterId,
    String? beforeId,
    DateTime? rangeStart,
    DateTime? rangeEnd,
  }) async {
    // 防护：空 JID 直接跳过，避免崩溃
    if (conversationBareJid.isEmpty) {
      imLogWarn('⚠️ MAM 查询跳过：空的 conversationBareJid', tag: _tag);
      return const MamPageResult(
        messageCount: 0,
        complete: true,
      );
    }

    final queryId = 'mam_${DateTime.now().millisecondsSinceEpoch}';
    final completer = Completer<MamPageResult>();
    _mamResponseCompleters[queryId] = completer;

    try {
      // 获取会话隐藏时间，如果被隐藏则只拉取 hiddenAt 之后的消息
      final hiddenAt = await _conversationsDao.getHiddenAt(conversationBareJid);
      var effectiveRangeStart = rangeStart;
      if (hiddenAt != null) {
        // 使用 max(rangeStart, hiddenAt) 作为起始时间
        if (effectiveRangeStart == null || hiddenAt.isAfter(effectiveRangeStart)) {
          effectiveRangeStart = hiddenAt;
          imLog(
            '📋 会话已隐藏，MAM 起始时间调整为 hiddenAt: $hiddenAt',
            tag: _tag,
          );
        }
      }

      final isGroupChat = JidHelper.isGroupJid(conversationBareJid);

      if (isGroupChat) {
        await _sendCoordinator.requestMucMamHistory(
          mucBareJid: conversationBareJid,
          max: _config.mamPageSize,
          afterId: afterId,
          beforeId: beforeId ?? '',
          after: effectiveRangeStart,
          before: rangeEnd,
          queryId: queryId,
        );
      } else {
        await _sendCoordinator.requestMamHistory(
          with_: conversationBareJid,
          max: _config.mamPageSize,
          afterId: afterId,
          beforeId: beforeId ?? '',
          after: effectiveRangeStart,
          before: rangeEnd,
          queryId: queryId,
        );
      }

      return await completer.future
          .timeout(Duration(seconds: _config.mamTimeoutSeconds));
    } on TimeoutException {
      _mamResponseCompleters.remove(queryId);
      throw Exception('MAM 请求超时 (${_config.mamTimeoutSeconds}s)');
    } catch (e) {
      _mamResponseCompleters.remove(queryId);
      rethrow;
    }
  }

  /// 获取重试延迟（毫秒）
  int getRetryDelayMs(int taskId) {
    final retryCount = _retryCountMap[taskId] ?? 0;
    return _baseRetryDelayMs * (1 << min(retryCount, 5));
  }

  /// 清除重试计数
  void clearRetryCount(int taskId) {
    _retryCountMap.remove(taskId);
  }

  // ===========================================================================
  // P1-3: 后台暂停支持
  // ===========================================================================

  /// P1-3: 请求暂停执行
  ///
  /// 当应用进入后台时调用，下一次循环检查时会保存进度并暂停
  void requestPause() {
    _pauseRequested = true;
    imLog('⏸ 请求暂停 MAM 任务执行', tag: _tag);
  }

  /// P1-3: 恢复执行
  void resumeExecution() {
    _pauseRequested = false;
    imLog('▶️ 恢复 MAM 任务执行', tag: _tag);
  }

  /// P1-3: 保存当前任务进度
  ///
  /// 在应用进入后台时调用，确保进度不丢失
  Future<void> saveCurrentProgress() async {
    final task = _currentTask;
    if (task == null) {
      imLog('⏸ 没有进行中的任务需要保存', tag: _tag);
      return;
    }

    imLog('⏸ 保存任务 ${task.id} 进度: cursor=$_currentCursor, synced=$_currentSyncedCount',
        tag: _tag);

    // 保存进度到数据库
    await _tasksDao.updateProgress(
      task.id,
      currentCursor: _currentCursor,
      syncedCount: _currentSyncedCount,
    );

    // 将任务状态改为 pending，以便恢复时重新执行
    await _tasksDao.updateStatus(task.id, MamSyncTaskStatus.pending);

    // 更新 SyncMeta
    await _syncMetaDao.updateSyncProgress(
      task.conversationBareJid,
      cursor: _currentCursor,
      syncedCount: _currentSyncedCount,
    );

    await _flushCallback?.call();
    imLogSuccess('⏸ 任务进度已保存', tag: _tag);
  }

  /// P1-3: 检查是否应该暂停
  bool get shouldPause => _pauseRequested;

  /// 释放资源
  void dispose() {
    _mamEventSubscription?.cancel();
    _mamEventSubscription = null;
    _mamErrorSubscription?.cancel();
    _mamErrorSubscription = null;
    for (final completer in _mamResponseCompleters.values) {
      if (!completer.isCompleted) {
        completer.completeError(Exception('Executor disposed'));
      }
    }
    _mamResponseCompleters.clear();
    _retryCountMap.clear();
    imLog('MamTaskExecutor disposed', tag: _tag);
  }
}
