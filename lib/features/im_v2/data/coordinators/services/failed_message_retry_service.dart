/// 失败消息重试服务
///
/// 职责：
/// - 查询可重试的失败消息
/// - 自动重发失败消息
/// - 重试次数和过期控制
///
/// 从 DataSyncCoordinator._retryFailedMessagesBackground() 提取
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/messages_dao.dart';
import '../send_coordinator.dart';
import '../../mappers/message_mapper.dart';
import 'sync_service.dart';

/// 失败消息重试服务
class FailedMessageRetryService implements SyncService {
  final MessagesDao _messagesDao;
  final SendCoordinator _sendCoordinator;
  final ImConfig _config;

  /// 单次最大重试数量
  static const int _maxRetryBatchSize = 50;

  /// 重试间隔
  static const Duration _retryDelay = Duration(milliseconds: 200);

  FailedMessageRetryService({
    required MessagesDao messagesDao,
    required SendCoordinator sendCoordinator,
    required ImConfig config,
  })  : _messagesDao = messagesDao,
        _sendCoordinator = sendCoordinator,
        _config = config;

  @override
  String get name => 'FailedMessageRetry';

  @override
  Future<bool> sync(CancellationToken token) async {
    final result = await retryFailedMessages(token);
    return result.failCount == 0;
  }

  /// 重试失败消息
  ///
  /// 返回重试结果统计
  Future<RetryResult> retryFailedMessages(CancellationToken token) async {
    try {
      token.throwIfCancelled();

      imLog('📨 重试失败消息：开始检查...', tag: 'FailedRetry');

      final failedMessages = await _messagesDao.getRetryableFailedMessages(
        maxRetryCount: _config.maxMessageRetryCount,
        expireHours: _config.messageRetryExpireHours,
        limit: _maxRetryBatchSize,
      );

      if (failedMessages.isEmpty) {
        imLog('📨 重试失败消息：无需重试的消息', tag: 'FailedRetry');
        return const RetryResult(successCount: 0, failCount: 0);
      }

      imLog('📨 重试失败消息：发现 ${failedMessages.length} 条待重试', tag: 'FailedRetry');

      int successCount = 0;
      int failCount = 0;

      for (final message in failedMessages) {
        token.throwIfCancelled();

        try {
          // 增加重试次数
          await _messagesDao.incrementRetryCount(message.id);

          // 转换为 Domain 实体
          final imMessage = MessageMapper.toDomain(message);

          // 重发消息
          await _sendCoordinator.resendMessage(imMessage);

          // 成功，重置重试次数
          await _messagesDao.resetRetryCount(message.id);

          successCount++;
          imLog('📨 重发成功: ${message.id}', tag: 'FailedRetry');
        } catch (e) {
          failCount++;
          imLogWarn('📨 重发失败: ${message.id} - $e', tag: 'FailedRetry');
        }

        await Future.delayed(_retryDelay);
      }

      if (successCount > 0 || failCount > 0) {
        imLogSuccess('📨 重试失败消息完成：成功 $successCount，失败 $failCount',
            tag: 'FailedRetry');
      }

      return RetryResult(successCount: successCount, failCount: failCount);
    } on CancelledException {
      rethrow;
    } catch (e) {
      imLogWarn('📨 重试失败消息异常: $e', tag: 'FailedRetry');
      return const RetryResult(successCount: 0, failCount: 0);
    }
  }

  @override
  void dispose() {
    // 无需清理
  }
}

/// 重试结果
class RetryResult {
  final int successCount;
  final int failCount;

  const RetryResult({
    required this.successCount,
    required this.failCount,
  });

  int get total => successCount + failCount;
  bool get allSucceeded => failCount == 0 && successCount > 0;
}
