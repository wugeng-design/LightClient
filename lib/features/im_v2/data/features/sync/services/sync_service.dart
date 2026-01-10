/// 同步服务基础接口
///
/// 所有数据同步服务的基类，定义统一的生命周期。
///
/// 设计原则：
/// - 单一职责：每个服务只负责一种同步任务
/// - 可取消：支持通过 CancellationToken 中断
/// - 可观察：通过 EventBus 发送状态事件
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/async/cancellation_token.dart';

/// 同步服务接口
abstract class SyncService {
  /// 服务名称（用于日志）
  String get name;

  /// 执行同步
  ///
  /// [token] 取消令牌，可用于中断同步
  /// 返回同步是否成功
  Future<bool> sync(CancellationToken token);

  /// 释放资源
  void dispose();
}

/// 后台同步服务接口
///
/// 用于不阻塞主同步流程的后台任务
abstract class BackgroundSyncService extends SyncService {
  /// 是否正在运行
  bool get isRunning;

  /// 启动后台同步
  void start(CancellationToken token);

  /// 停止后台同步
  Future<void> stop();
}

/// 同步服务结果
class SyncResult<T> {
  final bool success;
  final T? data;
  final String? error;
  final Duration duration;

  const SyncResult({
    required this.success,
    this.data,
    this.error,
    required this.duration,
  });

  factory SyncResult.success(T data, Duration duration) {
    return SyncResult(success: true, data: data, duration: duration);
  }

  factory SyncResult.failure(String error, Duration duration) {
    return SyncResult(success: false, error: error, duration: duration);
  }
}
