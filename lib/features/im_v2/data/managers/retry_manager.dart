/// 失败消息重试管理器
///
/// 职责：
/// - 查询可重试的失败消息
/// - 自动重试调度
/// - 重试次数和过期控制
/// - 单条消息立即重试
///
/// 架构位置：
/// ```
/// ImLifecycleCoordinator
///          ↓ 连接恢复时调用
/// RetryManager.retryFailedMessages()
///          ↓
/// MessagesDao + SendCoordinator
/// ```
///
/// 设计决策：
/// - 抽象接口支持 mock 测试
/// - 统一重试入口，避免 ImLifecycleCoordinator 和 DataSyncCoordinator 双重触发
/// - 支持 CancellationToken 中断
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/mappers/message_mapper.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/send_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/messages_dao.dart';

// ============================================================================
// 抽象接口
// ============================================================================

/// 重试管理器接口
///
/// 定义失败消息重试的契约，支持依赖注入和 mock 测试
abstract class RetryManager {
  /// 重试失败消息
  ///
  /// 查询所有可重试的失败消息，逐条重发
  ///
  /// [token] 取消令牌，支持中断
  /// 返回重试结果统计
  Future<RetryResult> retryFailedMessages(CancellationToken token);

  /// 发送待发送消息（pendingSend 状态）
  ///
  /// 处理上传完成但因断网未发送的消息
  /// 连接恢复后调用，优先级高于失败消息重试
  ///
  /// [token] 取消令牌，支持中断
  /// 返回发送结果统计
  Future<RetryResult> sendPendingMessages(CancellationToken token);

  /// 重试所有待处理消息（pendingSend + failed）
  ///
  /// 连接恢复后的统一入口：
  /// 1. 先发送 pendingSend 消息（优先级高，上传已完成）
  /// 2. 再重试 failed 消息
  ///
  /// [token] 取消令牌，支持中断
  /// 返回合并的结果统计
  Future<RetryResult> retryAllPendingMessages(CancellationToken token);

  /// 获取待重试消息数量
  ///
  /// 用于 UI 显示待重试徽章
  Future<int> getPendingRetryCount();

  /// 立即重试特定消息
  ///
  /// 用于用户手动点击重试按钮
  ///
  /// [messageId] 消息 ID
  /// 返回是否成功
  Future<bool> retryMessage(String messageId);

  /// 释放资源
  void dispose();
}

// ============================================================================
// 数据类
// ============================================================================

/// 重试结果
class RetryResult {
  /// 成功重试数量
  final int successCount;

  /// 失败数量
  final int failCount;

  const RetryResult({
    required this.successCount,
    required this.failCount,
  });

  /// 总处理数量
  int get total => successCount + failCount;

  /// 是否全部成功（且至少有一条消息）
  bool get allSucceeded => failCount == 0 && successCount > 0;

  /// 是否有任何成功
  bool get hasSuccess => successCount > 0;

  /// 是否无需重试
  bool get isEmpty => total == 0;

  @override
  String toString() => 'RetryResult(success: $successCount, fail: $failCount)';
}

// ============================================================================
// 实现类
// ============================================================================

/// 重试管理器实现
///
/// 使用 MessagesDao 查询失败消息，SendCoordinator 重发
class RetryManagerImpl implements RetryManager {
  final MessagesDao _messagesDao;
  final SendCoordinator _sendCoordinator;
  final ImConfig _config;

  /// 单次最大重试数量
  ///
  /// 避免一次性重试过多消息阻塞 UI
  static const int _maxRetryBatchSize = 50;

  /// 重试间隔
  ///
  /// 避免短时间内发送过多请求
  static const Duration _retryDelay = Duration(milliseconds: 200);

  /// 日志标签
  static const String _tag = 'RetryManager';

  RetryManagerImpl({
    required MessagesDao messagesDao,
    required SendCoordinator sendCoordinator,
    required ImConfig config,
  })  : _messagesDao = messagesDao,
        _sendCoordinator = sendCoordinator,
        _config = config;

  @override
  Future<RetryResult> retryFailedMessages(CancellationToken token) async {
    try {
      token.throwIfCancelled();

      imLog('📨 开始检查待重试消息...', tag: _tag);

      final failedMessages = await _messagesDao.getRetryableFailedMessages(
        maxRetryCount: _config.maxMessageRetryCount,
        expireHours: _config.messageRetryExpireHours,
        limit: _maxRetryBatchSize,
      );

      if (failedMessages.isEmpty) {
        imLog('📨 无待重试消息', tag: _tag);
        return const RetryResult(successCount: 0, failCount: 0);
      }

      imLog('📨 发现 ${failedMessages.length} 条待重试消息', tag: _tag);

      int successCount = 0;
      int failCount = 0;

      for (final message in failedMessages) {
        token.throwIfCancelled();

        final success = await _retrySingleMessage(message);
        if (success) {
          successCount++;
        } else {
          failCount++;
        }

        // 间隔延迟，避免请求过于密集
        if (failedMessages.last != message) {
          await Future.delayed(_retryDelay);
        }
      }

      final result = RetryResult(successCount: successCount, failCount: failCount);

      if (result.hasSuccess || failCount > 0) {
        imLogSuccess('📨 重试完成: $result', tag: _tag);
      }

      return result;
    } on CancelledException {
      imLog('📨 重试被取消', tag: _tag);
      rethrow;
    } catch (e, stack) {
      imLogError('📨 重试异常', tag: _tag, error: e, stackTrace: stack);
      return const RetryResult(successCount: 0, failCount: 0);
    }
  }

  @override
  Future<RetryResult> sendPendingMessages(CancellationToken token) async {
    try {
      token.throwIfCancelled();

      imLog('📤 开始检查待发送消息 (pendingSend)...', tag: _tag);

      final pendingMessages = await _messagesDao.getPendingSendMessages(
        limit: _maxRetryBatchSize,
      );

      if (pendingMessages.isEmpty) {
        imLog('📤 无待发送消息', tag: _tag);
        return const RetryResult(successCount: 0, failCount: 0);
      }

      imLog('📤 发现 ${pendingMessages.length} 条待发送消息', tag: _tag);

      int successCount = 0;
      int failCount = 0;

      for (final message in pendingMessages) {
        token.throwIfCancelled();

        final success = await _sendPendingMessage(message);
        if (success) {
          successCount++;
        } else {
          failCount++;
        }

        // 间隔延迟，避免请求过于密集
        if (pendingMessages.last != message) {
          await Future.delayed(_retryDelay);
        }
      }

      final result = RetryResult(successCount: successCount, failCount: failCount);

      if (result.hasSuccess || failCount > 0) {
        imLogSuccess('📤 待发送消息处理完成: $result', tag: _tag);
      }

      return result;
    } on CancelledException {
      imLog('📤 发送被取消', tag: _tag);
      rethrow;
    } catch (e, stack) {
      imLogError('📤 发送异常', tag: _tag, error: e, stackTrace: stack);
      return const RetryResult(successCount: 0, failCount: 0);
    }
  }

  @override
  Future<RetryResult> retryAllPendingMessages(CancellationToken token) async {
    try {
      token.throwIfCancelled();

      imLog('🔄 开始处理所有待处理消息...', tag: _tag);

      // 1. 先处理 pendingSend 消息（优先级高，上传已完成）
      final pendingResult = await sendPendingMessages(token);

      token.throwIfCancelled();

      // 2. 再处理 failed 消息
      final failedResult = await retryFailedMessages(token);

      // 合并结果
      final result = RetryResult(
        successCount: pendingResult.successCount + failedResult.successCount,
        failCount: pendingResult.failCount + failedResult.failCount,
      );

      if (!result.isEmpty) {
        imLogSuccess('🔄 所有待处理消息处理完成: $result', tag: _tag);
      }

      return result;
    } on CancelledException {
      imLog('🔄 处理被取消', tag: _tag);
      rethrow;
    } catch (e, stack) {
      imLogError('🔄 处理异常', tag: _tag, error: e, stackTrace: stack);
      return const RetryResult(successCount: 0, failCount: 0);
    }
  }

  /// 发送单条待发送消息
  ///
  /// 与 _retrySingleMessage 不同：
  /// - 不增加 retryCount（这是首次发送，不是重试）
  /// - 直接调用 sendMessage 而非 resendMessage
  Future<bool> _sendPendingMessage(dynamic message) async {
    final messageId = message.id as String;

    try {
      // 转换为 Domain 实体
      final imMessage = MessageMapper.toDomain(message);

      // 直接发送（不是重发，不增加 retryCount）
      await _sendCoordinator.sendMessage(imMessage);

      imLog('📤 ✓ 待发送消息已发送: $messageId', tag: _tag);
      return true;
    } catch (e) {
      // 发送失败，SendCoordinator 会将状态更新为 failed
      imLogWarn('📤 ✗ 待发送消息发送失败: $messageId - $e', tag: _tag);
      return false;
    }
  }

  @override
  Future<int> getPendingRetryCount() async {
    try {
      final messages = await _messagesDao.getRetryableFailedMessages(
        maxRetryCount: _config.maxMessageRetryCount,
        expireHours: _config.messageRetryExpireHours,
        limit: 100, // 只统计，不需要太多
      );
      return messages.length;
    } catch (e) {
      imLogWarn('📨 获取待重试数量失败: $e', tag: _tag);
      return 0;
    }
  }

  @override
  Future<bool> retryMessage(String messageId) async {
    try {
      imLog('📨 手动重试消息: $messageId', tag: _tag);

      final message = await _messagesDao.getById(messageId);
      if (message == null) {
        imLogWarn('📨 消息不存在: $messageId', tag: _tag);
        return false;
      }

      return await _retrySingleMessage(message);
    } catch (e, stack) {
      imLogError('📨 手动重试失败: $messageId', tag: _tag, error: e, stackTrace: stack);
      return false;
    }
  }

  /// 重试单条消息
  ///
  /// 内部方法，处理重试计数和实际发送
  Future<bool> _retrySingleMessage(dynamic message) async {
    final messageId = message.id as String;

    try {
      // 1. 增加重试次数（乐观更新）
      await _messagesDao.incrementRetryCount(messageId);

      // 2. 转换为 Domain 实体
      final imMessage = MessageMapper.toDomain(message);

      // 3. 重发消息
      await _sendCoordinator.resendMessage(imMessage);

      // 4. 成功后重置重试次数
      await _messagesDao.resetRetryCount(messageId);

      imLog('📨 ✓ 重发成功: $messageId', tag: _tag);
      return true;
    } catch (e) {
      // 重试失败，保持递增后的 retryCount
      imLogWarn('📨 ✗ 重发失败: $messageId - $e', tag: _tag);
      return false;
    }
  }

  @override
  void dispose() {
    // 当前实现无需清理资源
    imLog('📨 RetryManager disposed', tag: _tag);
  }
}

// TODO: 需要检查FailedMessageRetryService (data/coordinators/services/failed_message_retry_service.dart) 代码有重复了，需要看谁的逻辑更合适