/// MAM 历史拉取服务
///
/// 职责：
/// - 为会话列表拉取 MAM 历史
/// - 区分单聊和群聊的 MAM 请求
/// - 批量并发控制
///
/// 从 DataSyncCoordinator._fetchMamForConversations()/_requestChatMam()/_requestMucMam() 提取
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/async/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversation_sync_meta_dao.dart';
import '../../../module/send_coordinator.dart';
import 'sync_service.dart';

/// MAM 历史拉取服务
class MamFetchService implements SyncService {
  final SendCoordinator _sendCoordinator;
  final ConversationSyncMetaDao _syncMetaDao;
  final ImConfig _config;

  /// 用于等待数据库写入完成的回调
  final Future<void> Function()? _flushCallback;

  MamFetchService({
    required SendCoordinator sendCoordinator,
    required ConversationSyncMetaDao syncMetaDao,
    required ImConfig config,
    Future<void> Function()? flushCallback,
  })  : _sendCoordinator = sendCoordinator,
        _syncMetaDao = syncMetaDao,
        _config = config,
        _flushCallback = flushCallback;

  @override
  String get name => 'MamFetch';

  @override
  Future<bool> sync(CancellationToken token) async {
    // MamFetchService 通常不单独作为 sync 服务使用
    // 而是被 DataSyncCoordinator 调用 fetchForConversations
    return true;
  }

  /// 为指定会话列表拉取 MAM
  ///
  /// [jids] 会话 JID 列表
  /// [priority] 是否优先（优先会话并发数更高）
  /// [token] 取消令牌
  Future<void> fetchForConversations(
    List<String> jids,
    CancellationToken token, {
    bool priority = false,
  }) async {
    if (jids.isEmpty) return;

    token.throwIfCancelled();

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

    // 单聊和群聊 MAM 并发拉取
    await Future.wait([
      _batchFetchMam(chatJids, batchSize, delayMs, _requestChatMam, token),
      _batchFetchMam(mucJids, batchSize, delayMs, _requestMucMam, token),
    ]);

    // 等待数据库写入完成
    await _flushCallback?.call();
  }

  /// 批量拉取 MAM 历史
  Future<void> _batchFetchMam(
    List<String> jids,
    int batchSize,
    int delayMs,
    Future<void> Function(String, CancellationToken) requestFn,
    CancellationToken token,
  ) async {
    for (var i = 0; i < jids.length; i += batchSize) {
      token.throwIfCancelled();

      final batch = jids.skip(i).take(batchSize);
      await Future.wait(batch.map((jid) => requestFn(jid, token)));

      if (i + batchSize < jids.length) {
        await Future.delayed(Duration(milliseconds: delayMs));
      }
    }
  }

  /// 请求单聊的 MAM 历史（增量同步）
  ///
  /// - 有 lastOnlineStanzaId → 使用 afterId 只获取新消息（0 重复）
  /// - 无 lastOnlineStanzaId → 使用 beforeId 从最新开始（首次同步）
  Future<void> _requestChatMam(String bareJid, CancellationToken token) async {
    try {
      token.throwIfCancelled();

      final normalizedBareJid = JidHelper.normalizeBareJid(bareJid);
      final meta = await _syncMetaDao.get(normalizedBareJid);
      final lastStanzaId = meta?.lastOnlineStanzaId;

      if (lastStanzaId != null && lastStanzaId.isNotEmpty) {
        // 增量同步
        imLog(
            '📥 单聊增量MAM请求: jid=$normalizedBareJid, afterId=$lastStanzaId',
            tag: 'MamFetch');
        await _sendCoordinator.requestMamHistory(
          with_: normalizedBareJid,
          max: _config.mamInitialSyncLimit,
          afterId: lastStanzaId,
        );
      } else {
        // 首次同步
        imLog('📥 单聊首次MAM请求: jid=$normalizedBareJid', tag: 'MamFetch');
        await _sendCoordinator.requestMamHistory(
          with_: normalizedBareJid,
          max: _config.mamInitialSyncLimit,
          beforeId: '',
        );
      }
    } on CancelledException {
      rethrow;
    } catch (e, stack) {
      imLogError('单聊 MAM 请求失败 ($bareJid)',
          tag: 'MamFetch', error: e, stackTrace: stack);
    }
  }

  /// 请求群聊 (MUC) 的 MAM 历史（增量同步）
  ///
  /// 包含重试机制：forbidden 错误重试 1 次
  Future<void> _requestMucMam(String mucBareJid, CancellationToken token) async {
    final normalizedMucBareJid = JidHelper.normalizeBareJid(mucBareJid);
    const maxRetries = 1;

    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      try {
        token.throwIfCancelled();

        final meta = await _syncMetaDao.get(normalizedMucBareJid);
        final lastStanzaId = meta?.lastOnlineStanzaId;

        if (lastStanzaId != null && lastStanzaId.isNotEmpty) {
          // 增量同步
          imLog(
              '📥 群聊增量MAM请求: jid=$normalizedMucBareJid${attempt > 0 ? ' (重试 $attempt)' : ''}',
              tag: 'MamFetch');
          await _sendCoordinator.requestMucMamHistory(
            mucBareJid: normalizedMucBareJid,
            max: _config.mamInitialSyncLimit,
            afterId: lastStanzaId,
          );
        } else {
          // 首次同步
          imLog(
              '📥 群聊首次MAM请求: jid=$normalizedMucBareJid${attempt > 0 ? ' (重试 $attempt)' : ''}',
              tag: 'MamFetch');
          await _sendCoordinator.requestMucMamHistory(
            mucBareJid: normalizedMucBareJid,
            max: _config.mamInitialSyncLimit,
            beforeId: '',
          );
        }
        return; // 成功，退出
      } on CancelledException {
        rethrow;
      } catch (e, stack) {
        final isForbidden = e.toString().toLowerCase().contains('forbidden') ||
            e.toString().contains('403') ||
            e.toString().contains('not-allowed');

        if (isForbidden && attempt < maxRetries) {
          imLogWarn('群聊 MAM 请求被拒绝 ($mucBareJid)，等待后重试...',
              tag: 'MamFetch');
          await Future.delayed(const Duration(seconds: 1));
          continue;
        }

        imLogError('群聊 MAM 请求失败 ($mucBareJid)',
            tag: 'MamFetch', error: e, stackTrace: stack);
        return;
      }
    }
  }

  /// 判断 bareJid 是否是群聊 (MUC)
  bool _isMucBareJid(String bareJid) {
    return bareJid.contains('@conference.');
  }

  @override
  void dispose() {
    // 无需清理
  }
}
