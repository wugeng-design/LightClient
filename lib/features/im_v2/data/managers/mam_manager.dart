/// MAM 历史管理器
///
/// 职责：
/// - MAM 历史请求（XEP-0313）
/// - 首屏消息加载
/// - 请求封装（单聊/群聊区分）
/// - 批量并发控制
///
/// 架构位置：
/// ```
/// DataSyncOrchestrator / MessageRepository
///          ↓
/// MamManager.fetchForConversations()
///          ↓
/// SendCoordinator + ConversationSyncMetaDao
/// ```
///
/// 与 MamSyncManager 的职责划分：
/// - MamManager: 负责请求执行和首屏加载
/// - MamSyncManager: 负责时间片调度、Gap Detection、任务队列
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/send_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/conversation_sync_meta_dao.dart';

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
  final SendCoordinator _sendCoordinator;
  final ConversationSyncMetaDao _syncMetaDao;
  final ImConfig _config;

  /// 数据库刷新回调
  final Future<void> Function()? _flushCallback;

  /// 日志标签
  static const String _tag = 'MamManager';

  /// MUC MAM 请求失败重试次数
  static const int _mucRetryCount = 1;

  MamManagerImpl({
    required SendCoordinator sendCoordinator,
    required ConversationSyncMetaDao syncMetaDao,
    required ImConfig config,
    Future<void> Function()? flushCallback,
  })  : _sendCoordinator = sendCoordinator,
        _syncMetaDao = syncMetaDao,
        _config = config,
        _flushCallback = flushCallback;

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

  @override
  void dispose() {
    imLog('MamManager disposed', tag: _tag);
  }
}
