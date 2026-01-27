/// MAM Gap 检测器
///
/// MamManager 的内部组件，负责检测和修复消息间隙（Gap）：
/// - 事件驱动的 Gap 检测（前台恢复、网络恢复）
/// - 会话消息完整性检查
/// - MAM Metadata 查询
/// - Gap 修复任务创建
///
/// 设计说明：
/// 不使用定时轮询，因为消息完整性已由以下机制保证：
/// - SM (XEP-0198) 确保实时消息送达
/// - Ping 心跳检测连接状态
/// - session_start 时的 catchup 同步
/// 只在特定事件（前台恢复、网络恢复）时触发检测即可
///
/// 架构：MamManager 内部组合 MamGapDetector + MamTaskExecutor
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/mam_sync_tasks_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversation_sync_meta_dao.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import '../../../module/send_coordinator.dart';
import '../../../models/sync_types.dart';

// ============================================================================
// 数据类
// ============================================================================

/// Gap 检测结果
class GapDetectionResult {
  /// 检查的会话数量
  final int conversationsChecked;

  /// 发现的 Gap 数量
  final int gapsFound;

  /// 创建的修复任务数量
  final int repairTasksCreated;

  /// 失败的检查数量
  final int failedChecks;

  const GapDetectionResult({
    required this.conversationsChecked,
    required this.gapsFound,
    required this.repairTasksCreated,
    required this.failedChecks,
  });

  @override
  String toString() =>
      'GapDetectionResult(checked: $conversationsChecked, gaps: $gapsFound, '
      'tasks: $repairTasksCreated, failed: $failedChecks)';
}

// ============================================================================
// MAM Gap 检测器
// ============================================================================

/// 恢复模式（分级恢复策略）
enum ResumeMode {
  /// 跳过检测（后台时间过短）
  skip,

  /// 仅执行 Gap Detection（中等后台时间）
  gapOnly,

  /// 完整验证模式（长时间后台）
  fullVerify,
}

/// MAM Gap 检测器（事件驱动模式）
///
/// 负责检测和修复消息间隙（Gap）
///
/// 触发时机（事件驱动，不使用定时器）：
/// - 应用从后台恢复 (onAppResumed)
/// - 网络恢复后
///
/// 工作原理：
/// 1. 事件触发后检查所有会话的消息完整性
/// 2. 对每个会话查询 MAM Metadata 获取服务器最新消息
/// 3. 比较本地 lastOnlineStanzaId 与服务器最新消息
/// 4. 如果不匹配，创建 Gap 修复任务
///
/// 限流机制：
/// - 批量并发控制（默认 5 个会话同时检查）
/// - 批次间延迟（默认 200ms）
/// - Circuit Breaker：连续失败 5 次后停止检查
/// - 🔧 App Resume 防抖：2 秒内的连续恢复事件会合并
/// - 🔧 指数退避：连续失败时逐步增加延迟
///
/// 设计说明：
/// 不使用定时轮询是因为消息完整性已由以下机制保证：
/// - SM (XEP-0198) 确保实时消息送达
/// - Ping 心跳检测连接状态
/// - session_start 时的 catchup 同步
class MamGapDetector {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final MamSyncTasksDao _tasksDao;
  final ConversationSyncMetaDao _syncMetaDao;
  final ImConfig _config;

  /// 执行待处理任务的回调
  final Future<void> Function() _executePendingTasksCallback;

  /// 是否正在进行 Gap Detection（防止并发调用）
  bool _isCheckingGaps = false;

  /// 初始同步是否已完成
  bool _initialSyncCompleted = false;

  /// 是否正在同步（外部状态）
  bool Function() _isSyncRunning;

  /// 是否已 dispose
  bool _isDisposed = false;

  /// P1-2: 最后一次活跃时间（用于计算后台时长）
  DateTime? _lastActiveTime;

  /// P1-2: 后台触发 Gap Detection 的最小阈值
  static const _minBackgroundDurationForGapCheck = Duration(seconds: 5);

  // ===========================================================================
  // 🔧 优化: App Resume 防抖 & 指数退避 & 分级恢复
  // ===========================================================================

  /// App Resume 防抖定时器
  ///
  /// 快速切换前后台时，等待 2 秒后再执行 Gap Detection，
  /// 避免重复触发和资源浪费
  Timer? _resumeDebounceTimer;
  static const _resumeDebounceDelay = Duration(seconds: 2);

  /// 指数退避: 连续失败次数
  int _consecutiveGapDetectionFailures = 0;

  /// 指数退避: 基础延迟
  static const _baseRetryDelay = Duration(seconds: 2);

  /// 指数退避: 最大延迟
  static const _maxRetryDelay = Duration(minutes: 2);

  /// 指数退避: 最大重试次数（达到后需等待重置）
  static const _maxRetryCount = 5;

  /// 分级恢复: Full Verify 模式阈值（> 5分钟）
  static const _fullVerifyThreshold = Duration(minutes: 5);

  /// MAM Metadata 响应等待器
  final _metadataCompleters = <String?, Completer<MamMetadataResult>>{};

  /// 事件订阅
  StreamSubscription<IMEvent>? _metadataEventSubscription;
  StreamSubscription<IMEvent>? _dataSyncCompletedSubscription;

  /// 日志标签
  static const String _tag = 'GapDetector';

  MamGapDetector({
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
    required MamSyncTasksDao tasksDao,
    required ConversationSyncMetaDao syncMetaDao,
    required ImConfig config,
    required Future<void> Function() executePendingTasksCallback,
    required bool Function() isSyncRunning,
  })  : _sendCoordinator = sendCoordinator,
        _eventBus = eventBus,
        _tasksDao = tasksDao,
        _syncMetaDao = syncMetaDao,
        _config = config,
        _executePendingTasksCallback = executePendingTasksCallback,
        _isSyncRunning = isSyncRunning {
    _subscribeToEvents();
  }

  // ===========================================================================
  // 事件订阅
  // ===========================================================================

  /// 订阅相关事件
  void _subscribeToEvents() {
    // 订阅 MAM Metadata 响应
    _metadataEventSubscription =
        _eventBus.on<MamMetadataReceived>().listen((event) {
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
        _initialSyncCompleted = true;
        imLog('🔍 初始同步完成，Gap Detection 已就绪', tag: _tag);
      }
    });
  }

  // ===========================================================================
  // Gap Detection 生命周期
  // ===========================================================================

  /// 标记 Gap Detection 就绪
  ///
  /// 在初始同步完成后调用，之后可响应事件触发检测
  ///
  /// 事件驱动：不使用定时轮询，消息完整性由以下机制保证：
  /// - SM (XEP-0198) 确保实时消息送达
  /// - Ping 心跳检测连接状态
  /// - session_start 时的 catchup 同步
  void startGapDetection() {
    _initialSyncCompleted = true;
    imLog('🔍 Gap Detection 已就绪（事件驱动模式）', tag: _tag);
  }

  /// 停止 Gap Detection
  ///
  /// 断开连接时调用，重置状态以便重连后重新同步
  void stopGapDetection() {
    _initialSyncCompleted = false;
    imLog('🔍 Gap Detection 已停止', tag: _tag);
  }

  /// P1-2: 应用进入后台时记录时间
  ///
  /// 由 AppLifecycleObserver 调用
  void onAppPaused() {
    _lastActiveTime = DateTime.now();
    imLog('🔍 应用进入后台，记录时间: $_lastActiveTime', tag: _tag);
  }

  /// 应用切到前台时触发 Gap Detection
  ///
  /// 由 AppLifecycleObserver 调用
  ///
  /// 🔧 优化:
  /// - P0-2 修复: 添加并发保护，防止快速切换前后台时的竞态条件
  /// - P1-2 修复: 检查后台时长，决定是否触发 Gap Detection
  /// - 新增: 2 秒防抖，避免快速切换时的重复触发
  /// - 新增: 分级恢复模式（skip/gapOnly/fullVerify）
  Future<void> onAppResumed() async {
    // 🔧 优化: 取消之前的防抖定时器（如果有）
    _resumeDebounceTimer?.cancel();

    // P0-2: 前置并发检查，避免重复触发
    if (_isCheckingGaps) {
      imLog('🔍 Gap Detection 已在进行中，跳过', tag: _tag);
      return;
    }
    if (_isSyncRunning()) {
      imLog('🔍 同步进行中，跳过 Gap Detection', tag: _tag);
      return;
    }
    if (!_initialSyncCompleted) {
      imLog('🔍 初始同步未完成，跳过 Gap Detection', tag: _tag);
      return;
    }

    // P1-2: 检查后台时长 + 🔧 分级恢复模式
    final lastActive = _lastActiveTime;
    if (lastActive == null) {
      imLog('🔍 无后台时间记录，跳过 Gap Detection', tag: _tag);
      return;
    }

    final backgroundDuration = DateTime.now().difference(lastActive);
    final resumeMode = _determineResumeMode(backgroundDuration);

    if (resumeMode == ResumeMode.skip) {
      imLog(
        '🔍 后台时长 ${backgroundDuration.inSeconds}s < ${_minBackgroundDurationForGapCheck.inSeconds}s，跳过',
        tag: _tag,
      );
      _lastActiveTime = null;
      return;
    }

    imLog(
      '🔍 后台时长 ${backgroundDuration.inSeconds}s，模式: ${resumeMode.name}\n'
      '   使用 ${_resumeDebounceDelay.inSeconds}s 防抖延迟',
      tag: _tag,
    );

    // 🔧 优化: 2 秒防抖延迟
    // 避免快速切换前后台时的重复触发
    _resumeDebounceTimer = Timer(_resumeDebounceDelay, () async {
      _lastActiveTime = null;

      // 再次检查状态（防抖期间可能发生变化）
      if (_isCheckingGaps || _isSyncRunning() || _isDisposed) {
        imLog('🔍 防抖后状态已变化，跳过 Gap Detection', tag: _tag);
        return;
      }

      imLog('🔍 防抖完成，开始 Gap Detection (模式: ${resumeMode.name})', tag: _tag);
      await _executeResumeModeGapCheck(resumeMode);
    });
  }

  /// 确定恢复模式
  ///
  /// 根据后台时长决定使用哪种恢复策略:
  /// - < 5s: skip（跳过）
  /// - 5s - 30s: gapOnly（仅 Gap Detection）
  /// - 30s - 5min: gapOnly（标准 Gap Detection）
  /// - > 5min: fullVerify（完整验证）
  ResumeMode _determineResumeMode(Duration backgroundDuration) {
    if (backgroundDuration < _minBackgroundDurationForGapCheck) {
      return ResumeMode.skip;
    }
    if (backgroundDuration < _fullVerifyThreshold) {
      return ResumeMode.gapOnly;
    }
    return ResumeMode.fullVerify;
  }

  /// 根据恢复模式执行 Gap 检测
  Future<void> _executeResumeModeGapCheck(ResumeMode mode) async {
    switch (mode) {
      case ResumeMode.skip:
        // 不应该到达这里
        return;

      case ResumeMode.gapOnly:
        // 标准 Gap Detection
        await checkForGaps();

      case ResumeMode.fullVerify:
        // 完整验证模式：更彻底的检查
        imLog('🔍 Full Verify 模式：执行完整消息验证', tag: _tag);
        await checkForGaps();
        // 完整验证模式下，重置失败计数（给予更多重试机会）
        _consecutiveGapDetectionFailures = 0;
    }
  }

  /// 计算指数退避延迟
  ///
  /// 公式: min(baseDelay * 2^(failures-1), maxDelay)
  /// 例如: 2s, 4s, 8s, 16s, 32s... 最大 2 分钟
  Duration _calculateBackoffDelay(int failures) {
    if (failures <= 0) return Duration.zero;

    final exponentialMs =
        _baseRetryDelay.inMilliseconds * (1 << (failures - 1));
    final cappedMs = exponentialMs.clamp(0, _maxRetryDelay.inMilliseconds);

    return Duration(milliseconds: cappedMs);
  }

  /// 重置指数退避状态
  ///
  /// 在成功执行 Gap Detection 或外部调用时重置
  void resetBackoffState() {
    _consecutiveGapDetectionFailures = 0;
    imLog('🔍 指数退避状态已重置', tag: _tag);
  }

  /// 标记初始同步完成
  void markInitialSyncCompleted() {
    _initialSyncCompleted = true;
  }

  /// 重置初始同步状态
  void resetInitialSyncState() {
    _initialSyncCompleted = false;
  }

  // ===========================================================================
  // Gap 检测逻辑
  // ===========================================================================

  /// 检查消息空洞
  ///
  /// 流程：
  /// 1. 获取所有会话的同步元数据
  /// 2. 对每个会话查询服务器 MAM Metadata（批量限流）
  /// 3. 比较 lastOnlineStanzaId 与服务器最新 stanzaId
  /// 4. 如果不匹配，创建补全任务
  ///
  /// 🔧 优化: 添加指数退避，连续失败时逐步增加延迟
  ///
  /// 返回 [GapDetectionResult] 包含检测统计
  Future<GapDetectionResult> checkForGaps() async {
    // 防止并发调用
    if (_isCheckingGaps) {
      imLogWarn('⚠️ Gap Detection 正在进行中，跳过重复调用', tag: _tag);
      return const GapDetectionResult(
        conversationsChecked: 0,
        gapsFound: 0,
        repairTasksCreated: 0,
        failedChecks: 0,
      );
    }

    if (_isSyncRunning()) {
      imLogWarn('⚠️ 同步正在进行中，跳过 Gap Detection', tag: _tag);
      return const GapDetectionResult(
        conversationsChecked: 0,
        gapsFound: 0,
        repairTasksCreated: 0,
        failedChecks: 0,
      );
    }

    // 等待初始同步完成
    if (!_initialSyncCompleted) {
      imLogWarn('⚠️ 初始同步未完成，跳过 Gap Detection', tag: _tag);
      return const GapDetectionResult(
        conversationsChecked: 0,
        gapsFound: 0,
        repairTasksCreated: 0,
        failedChecks: 0,
      );
    }

    // 🔧 优化: 指数退避检查
    if (_consecutiveGapDetectionFailures >= _maxRetryCount) {
      imLogWarn(
        '⚠️ Gap Detection 连续失败 $_consecutiveGapDetectionFailures 次，'
        '需要等待重置（成功执行或手动重置）',
        tag: _tag,
      );
      return const GapDetectionResult(
        conversationsChecked: 0,
        gapsFound: 0,
        repairTasksCreated: 0,
        failedChecks: 0,
      );
    }

    // 🔧 优化: 如果有连续失败，应用指数退避延迟
    if (_consecutiveGapDetectionFailures > 0) {
      final backoffDelay = _calculateBackoffDelay(_consecutiveGapDetectionFailures);
      imLog(
        '🔍 应用指数退避延迟: ${backoffDelay.inSeconds}s '
        '(连续失败: $_consecutiveGapDetectionFailures)',
        tag: _tag,
      );
      await Future.delayed(backoffDelay);
    }

    _isCheckingGaps = true;
    imLog('🔍 开始检查消息空洞...', tag: _tag);

    int gapsFound = 0;
    int failedChecks = 0;
    int checkedCount = 0;

    try {
      // 获取所有需要检查的会话
      final metaList = await _syncMetaDao.getAllEnabled();
      if (metaList.isEmpty) {
        imLog('🔍 没有需要检查的会话', tag: _tag);
        return const GapDetectionResult(
          conversationsChecked: 0,
          gapsFound: 0,
          repairTasksCreated: 0,
          failedChecks: 0,
        );
      }

      int consecutiveFailures = 0;
      const maxConsecutiveFailures = 5;

      // 使用配置的限流参数
      final batchSize = _config.mamBatchConcurrency;
      final delayMs = _config.mamBatchDelayMs;

      imLog(
          '🔍 检查 ${metaList.length} 个会话 '
          '(batch=$batchSize, delay=${delayMs}ms)',
          tag: _tag);

      // 批量处理
      for (var i = 0; i < metaList.length; i += batchSize) {
        if (_isDisposed) break;

        // Circuit breaker 检查
        if (consecutiveFailures >= maxConsecutiveFailures) {
          imLogWarn('⚠️ 连续失败 $maxConsecutiveFailures 次，停止 Gap Detection',
              tag: _tag);
          break;
        }

        final batch = metaList.skip(i).take(batchSize).toList();
        checkedCount += batch.length;

        // 并发执行当前批次
        final results = await Future.wait(
          batch.map(
              (meta) => _checkConversationGapSafe(meta.conversationBareJid)),
        );

        // 统计结果
        for (final result in results) {
          if (result == true) {
            gapsFound++;
            consecutiveFailures = 0;
          } else if (result == null) {
            failedChecks++;
            consecutiveFailures++;
          } else {
            consecutiveFailures = 0;
          }
        }

        // 批次间延迟
        if (i + batchSize < metaList.length) {
          await Future.delayed(Duration(milliseconds: delayMs));
        }
      }

      if (gapsFound > 0) {
        imLog('🔍 发现 $gapsFound 个会话有消息空洞，触发补全同步', tag: _tag);
        await _executePendingTasksCallback();
      } else {
        imLog('🔍 没有发现消息空洞', tag: _tag);
      }

      // 🔧 优化: 成功执行，重置指数退避
      if (failedChecks == 0) {
        _consecutiveGapDetectionFailures = 0;
      } else if (failedChecks > checkedCount ~/ 2) {
        // 超过一半失败，增加失败计数
        _consecutiveGapDetectionFailures++;
        imLogWarn(
          '⚠️ Gap Detection 失败率较高 ($failedChecks/$checkedCount)，'
          '连续失败计数: $_consecutiveGapDetectionFailures',
          tag: _tag,
        );
      }

      return GapDetectionResult(
        conversationsChecked: checkedCount,
        gapsFound: gapsFound,
        repairTasksCreated: gapsFound,
        failedChecks: failedChecks,
      );
    } catch (e) {
      // 🔧 优化: 异常时增加失败计数
      _consecutiveGapDetectionFailures++;
      imLogError(
        '❌ Gap Detection 失败 (连续失败: $_consecutiveGapDetectionFailures)',
        tag: _tag,
        error: e,
      );
      return GapDetectionResult(
        conversationsChecked: checkedCount,
        gapsFound: gapsFound,
        repairTasksCreated: gapsFound,
        failedChecks: failedChecks + 1,
      );
    } finally {
      _isCheckingGaps = false;
    }
  }

  /// 检查单个会话空洞（安全版本）
  ///
  /// 返回值：
  /// - `true`: 发现空洞
  /// - `false`: 无空洞
  /// - `null`: 查询失败
  Future<bool?> _checkConversationGapSafe(String conversationBareJid) async {
    try {
      return await _checkConversationGap(conversationBareJid);
    } catch (e) {
      imLogWarn('⚠️ Gap 检查失败 ($conversationBareJid): $e', tag: _tag);
      return null;
    }
  }

  /// 检查单个会话是否有空洞
  ///
  /// 返回 true 表示有空洞（已创建补全任务）
  ///
  /// P0-1 修复: MUC 房间使用时间对比策略
  /// - ejabberd 的 mod_muc_mam 不支持 MAM Metadata
  /// - 改用 lastSyncedUntil 与当前时间对比
  Future<bool> _checkConversationGap(String conversationBareJid) async {
    try {
      // P0-1: MUC 房间使用时间对比策略
      if (JidHelper.isGroupJid(conversationBareJid)) {
        return await _checkMucGapByTime(conversationBareJid);
      }

      // 获取本地最后在线 stanzaId
      final meta = await _syncMetaDao.get(conversationBareJid);
      final localStanzaId = meta?.lastOnlineStanzaId;

      // 查询服务器 MAM Metadata
      final serverMetadata = await _queryMamMetadata(conversationBareJid);
      if (serverMetadata.isEmpty) {
        return false;
      }

      final serverStanzaId = serverMetadata.latestStanzaId;
      if (serverStanzaId == null) {
        return false;
      }

      // 比较
      if (localStanzaId == null || localStanzaId != serverStanzaId) {
        imLog(
            '🔍 会话 $conversationBareJid 有空洞 '
            '(本地: $localStanzaId, 服务器: $serverStanzaId)',
            tag: _tag);

        await _createGapFillTask(
          conversationBareJid,
          serverMetadata.latestTimestamp ?? DateTime.now().toUtc(),
        );
        return true;
      }

      return false;
    } catch (e) {
      imLogWarn('⚠️ 检查会话 $conversationBareJid 空洞失败 - $e', tag: _tag);
      return false;
    }
  }

  /// P0-1: 基于时间对比检测群聊空洞
  ///
  /// 由于 ejabberd mod_muc_mam 不支持 MAM Metadata 查询，
  /// 群聊使用时间对比策略：
  /// - 如果 lastSyncedUntil 与当前时间差距超过阈值，认为可能有空洞
  /// - 创建补全任务从 lastSyncedUntil 到现在
  Future<bool> _checkMucGapByTime(String roomBareJid) async {
    final meta = await _syncMetaDao.get(roomBareJid);

    // 没有同步记录，跳过（首次同步会处理）
    if (meta?.lastSyncedUntil == null) {
      return false;
    }

    final now = DateTime.now().toUtc();
    final lastSynced = meta!.lastSyncedUntil!;
    final gap = now.difference(lastSynced);

    // 🔧 优化：阈值从 1 分钟调整为 30 秒
    // IM 场景下消息实时性要求高，30 秒可更快检测空洞
    const gapThreshold = Duration(seconds: 30);

    if (gap > gapThreshold) {
      imLog(
          '🔍 群聊 $roomBareJid 有时间空洞 '
          '(最后同步: $lastSynced, 间隔: ${gap.inSeconds}秒)',
          tag: _tag);

      await _createGapFillTask(roomBareJid, now);
      return true;
    }

    return false;
  }

  // ===========================================================================
  // MAM Metadata 查询
  // ===========================================================================

  /// 查询 MAM Metadata
  Future<MamMetadataResult> _queryMamMetadata(
      String conversationBareJid) async {
    final completer = Completer<MamMetadataResult>();
    final isMuc = JidHelper.isGroupJid(conversationBareJid);

    final key = isMuc ? conversationBareJid : null;
    _metadataCompleters[key] = completer;

    try {
      if (isMuc) {
        await _sendCoordinator.requestMucMamMetadata(
            mucBareJid: conversationBareJid);
      } else {
        await _sendCoordinator.requestMamMetadata();
      }

      final result = await completer.future.timeout(
        Duration(milliseconds: _config.mamMetadataTimeoutMs),
        onTimeout: () {
          imLogWarn(
              '⚠️ MAM Metadata 查询超时 ($conversationBareJid) '
              '[timeout=${_config.mamMetadataTimeoutMs}ms]',
              tag: _tag);
          return MamMetadataResult.empty();
        },
      );

      return result;
    } finally {
      _metadataCompleters.remove(key);
    }
  }

  // ===========================================================================
  // Gap 修复任务创建
  // ===========================================================================

  /// 创建 Gap 补全任务
  Future<void> _createGapFillTask(
      String rawBareJid, DateTime serverLatestTime) async {
    final conversationBareJid = JidHelper.normalizeBareJid(rawBareJid);

    // 检查是否已有未完成的任务
    final existingTask = await _tasksDao.getPendingTask(conversationBareJid);
    if (existingTask != null) {
      imLog('🔍 会话 $conversationBareJid 已有未完成任务', tag: _tag);
      return;
    }

    // 获取同步起点
    final meta = await _syncMetaDao.get(conversationBareJid);
    final lastSyncedUntil = meta?.lastSyncedUntil ??
        serverLatestTime.subtract(const Duration(days: 1));

    // 创建任务
    await _tasksDao.createTask(
      conversationBareJid: conversationBareJid,
      rangeStartTime: lastSyncedUntil,
      rangeEndTime: serverLatestTime,
    );

    imLog(
        '🔍 创建补全任务 $conversationBareJid '
        '($lastSyncedUntil → $serverLatestTime)',
        tag: _tag);
  }

  // ===========================================================================
  // 资源清理
  // ===========================================================================

  /// 释放资源
  void dispose() {
    _isDisposed = true;

    // 🔧 清理防抖定时器
    _resumeDebounceTimer?.cancel();
    _resumeDebounceTimer = null;

    _metadataEventSubscription?.cancel();
    _dataSyncCompletedSubscription?.cancel();

    for (final completer in _metadataCompleters.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('MamGapDetector disposed'));
      }
    }
    _metadataCompleters.clear();

    imLog('MamGapDetector disposed', tag: _tag);
  }
}
