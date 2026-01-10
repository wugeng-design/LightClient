//TODO: 感觉可能需要重命名，而且这个目录下的文件名命名混乱，和data/coordinators/services是不是需要进行一下整理
/// 上传重试机制
///
/// 提供自动重试和指数退避功能
library;

import 'dart:async';

import '../../../../core/logging/im_logger.dart';

/// 上传重试器
///
/// 提供带有指数退避的自动重试功能
///
/// 使用示例：
/// ```dart
/// final result = await RetryUploader.withRetry(
///   operation: () => httpClient.upload(file),
///   operationName: '上传图片',
///   maxRetries: 3,
/// );
/// ```
class RetryUploader {
  /// 默认最大重试次数
  static const int defaultMaxRetries = 3;

  /// 默认重试延迟列表（指数退避）
  static const List<Duration> defaultBackoffDelays = [
    Duration(seconds: 1),
    Duration(seconds: 3),
    Duration(seconds: 10),
  ];

  /// 执行带重试的操作
  ///
  /// [operation] 要执行的异步操作
  /// [operationName] 操作名称（用于日志）
  /// [maxRetries] 最大重试次数
  /// [backoffDelays] 重试延迟列表
  /// [onRetry] 重试时的回调
  /// [shouldRetry] 自定义重试条件
  static Future<T> withRetry<T>({
    required Future<T> Function() operation,
    required String operationName,
    int maxRetries = defaultMaxRetries,
    List<Duration> backoffDelays = defaultBackoffDelays,
    void Function(int attempt, Exception error)? onRetry,
    bool Function(Exception error)? shouldRetry,
  }) async {
    int attempt = 0;
    Exception? lastException;

    while (attempt <= maxRetries) {
      try {
        if (attempt > 0) {
          imLog('$operationName 第${attempt}次重试', tag: 'RetryUploader');
        } else {
          imLog('开始 $operationName', tag: 'RetryUploader');
        }

        final result = await operation();

        if (attempt > 0) {
          imLogSuccess('$operationName 重试成功', tag: 'RetryUploader');
        } else {
          imLogSuccess('$operationName 成功', tag: 'RetryUploader');
        }

        return result;
      } on Exception catch (e) {
        lastException = e;
        attempt++;

        // 检查是否应该重试
        if (shouldRetry != null && !shouldRetry(e)) {
          imLogWarn('不满足重试条件，停止重试', tag: 'RetryUploader');
          rethrow;
        }

        if (attempt <= maxRetries) {
          final delayIndex = (attempt - 1).clamp(0, backoffDelays.length - 1);
          final delay = backoffDelays[delayIndex];

          imLogWarn('失败 (${attempt}/${maxRetries + 1}) - $e，等待 ${delay.inSeconds} 秒后重试',
              tag: 'RetryUploader');

          onRetry?.call(attempt, e);
          await Future.delayed(delay);
        } else {
          imLogError('$operationName 重试 $maxRetries 次后失败', tag: 'RetryUploader');
        }
      }
    }

    throw lastException ?? Exception('$operationName 失败：未知错误');
  }

  /// 执行带超时的重试操作
  static Future<T> withRetryAndTimeout<T>({
    required Future<T> Function() operation,
    required String operationName,
    Duration timeout = const Duration(minutes: 2),
    int maxRetries = defaultMaxRetries,
    List<Duration> backoffDelays = defaultBackoffDelays,
    void Function(int attempt, Exception error)? onRetry,
  }) async {
    return withRetry(
      operation: () async {
        return await operation().timeout(
          timeout,
          onTimeout: () {
            throw TimeoutException('$operationName 超时 (${timeout.inSeconds}秒)');
          },
        );
      },
      operationName: operationName,
      maxRetries: maxRetries,
      backoffDelays: backoffDelays,
      onRetry: onRetry,
    );
  }

  /// 判断异常是否为可重试的错误
  static bool isRetryableError(Exception error) {
    final errorMessage = error.toString().toLowerCase();

    // 不可重试的错误类型
    const nonRetryablePatterns = [
      '400', '401', '403', '404', '413', '422',
      'authentication', 'authorization', 'invalid', 'permission',
    ];

    for (final pattern in nonRetryablePatterns) {
      if (errorMessage.contains(pattern)) return false;
    }

    // 可重试的错误类型
    const retryablePatterns = [
      'timeout', 'network', 'connection', 'socket',
      'reset', 'broken pipe', 'host',
      '503', '502', '504', '429',
    ];

    for (final pattern in retryablePatterns) {
      if (errorMessage.contains(pattern)) return true;
    }

    return true; // 默认重试
  }
}

/// 重试配置
class RetryConfig {
  /// 最大重试次数
  final int maxRetries;

  /// 重试延迟列表
  final List<Duration> backoffDelays;

  /// 单次操作超时
  final Duration operationTimeout;

  /// 是否启用自动重试
  final bool enableAutoRetry;

  const RetryConfig({
    this.maxRetries = 3,
    this.backoffDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 3),
      Duration(seconds: 10),
    ],
    this.operationTimeout = const Duration(minutes: 2),
    this.enableAutoRetry = true,
  });

  /// 默认配置
  static const RetryConfig defaultConfig = RetryConfig();

  /// 激进重试配置
  static const RetryConfig aggressive = RetryConfig(
    maxRetries: 5,
    backoffDelays: [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(seconds: 60),
    ],
    operationTimeout: Duration(minutes: 5),
  );

  /// 保守重试配置
  static const RetryConfig conservative = RetryConfig(
    maxRetries: 2,
    backoffDelays: [
      Duration(milliseconds: 500),
      Duration(seconds: 2),
    ],
    operationTimeout: Duration(seconds: 30),
  );

  /// 无重试配置
  static const RetryConfig noRetry = RetryConfig(
    maxRetries: 0,
    enableAutoRetry: false,
  );
}
