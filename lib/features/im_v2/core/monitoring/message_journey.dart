/// MessageJourney - 消息链路追踪
///
/// 追踪消息从 XMPP 到 DB 的处理链路，用于调试和问题诊断。
///
/// 核心理念：
/// - **正常情况静默**：消息成功处理时不输出任何日志
/// - **异常时输出链路**：发生错误时输出完整的处理步骤
///
/// 使用示例：
/// ```dart
/// final journey = MessageJourney.receive(messageId: 'msg_123');
///
/// journey.step('parse', data: {'from': 'user@server'});
/// journey.step('process', data: {'type': 'chat'});
/// journey.step('persist');
///
/// // 正常完成 - 静默，不输出日志
/// journey.arrive();
///
/// // 或者发生错误 - 输出完整链路
/// journey.crash(error, stackTrace);
/// ```
///
/// 输出示例（仅在 crash 时）：
/// ```
/// ❌ MessageJourney CRASHED [msg_123] receive
/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// [0ms] → start
/// [2ms] → parse | {"from": "user@server"}
/// [5ms] → process | {"type": "chat"}
/// [8ms] → persist
/// [12ms] ❌ CRASH: SomeException: error message
/// Stack trace...
/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// ```
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../logging/im_logger.dart';
import '../logging/im_log_tags.dart';

/// 消息链路追踪器
///
/// 追踪消息处理的每个步骤，正常完成时静默，异常时输出完整链路
class MessageJourney {
  /// 消息或操作的唯一标识
  final String id;

  /// 操作类型：receive, send, sync 等
  final String operation;

  /// 开始时间
  final DateTime _startTime;

  /// 处理步骤列表
  final List<JourneyStep> _steps = [];

  /// 是否已完成
  bool _completed = false;

  /// 私有构造函数
  MessageJourney._({
    required this.id,
    required this.operation,
  }) : _startTime = DateTime.now() {
    _steps.add(JourneyStep(
      action: 'start',
      elapsedMs: 0,
    ));
  }

  /// 创建接收消息的 Journey
  ///
  /// [messageId] 消息 ID 或 stanza ID
  factory MessageJourney.receive({required String messageId}) {
    return MessageJourney._(id: messageId, operation: 'receive');
  }

  /// 创建发送消息的 Journey
  ///
  /// [messageId] 本地生成的消息 ID
  factory MessageJourney.send({required String messageId}) {
    return MessageJourney._(id: messageId, operation: 'send');
  }

  /// 创建同步操作的 Journey
  ///
  /// [syncId] 同步会话 ID
  factory MessageJourney.sync({required String syncId}) {
    return MessageJourney._(id: syncId, operation: 'sync');
  }

  /// 创建通用操作的 Journey
  ///
  /// [id] 操作标识
  /// [operation] 操作类型
  factory MessageJourney.custom({
    required String id,
    required String operation,
  }) {
    return MessageJourney._(id: id, operation: operation);
  }

  /// 记录一个处理步骤
  ///
  /// [action] 步骤名称，如 'parse', 'process', 'persist'
  /// [data] 可选的附加数据，用于调试
  void step(String action, {dynamic data}) {
    if (_completed) {
      if (kDebugMode) {
        imLogWarn(
          'MessageJourney[$id] already completed, ignoring step: $action',
          tag: ImLogTags.journey,
        );
      }
      return;
    }

    final elapsed = DateTime.now().difference(_startTime).inMilliseconds;
    _steps.add(JourneyStep(
      action: action,
      elapsedMs: elapsed,
      data: data,
    ));
  }

  /// 正常完成 - 静默，不输出任何日志
  ///
  /// 消息成功处理完毕时调用
  void arrive() {
    if (_completed) return;
    _completed = true;

    final elapsed = DateTime.now().difference(_startTime).inMilliseconds;
    _steps.add(JourneyStep(
      action: 'arrive',
      elapsedMs: elapsed,
    ));

    // 静默完成，不输出日志
    // 只有在 Debug 模式下且配置了详细日志才输出
    if (kDebugMode && _shouldLogSuccess) {
      imLog(
        'Journey[$id] $operation completed in ${elapsed}ms (${_steps.length} steps)',
        tag: ImLogTags.journey,
      );
    }
  }

  /// 异常终止 - 输出完整链路
  ///
  /// 处理过程中发生错误时调用，会输出完整的处理步骤
  void crash(Object error, [StackTrace? stackTrace]) {
    if (_completed) return;
    _completed = true;

    final elapsed = DateTime.now().difference(_startTime).inMilliseconds;
    _steps.add(JourneyStep(
      action: 'CRASH',
      elapsedMs: elapsed,
      data: error.toString(),
    ));

    // 输出完整链路
    _outputCrashLog(error, stackTrace);
  }

  /// 输出崩溃日志
  void _outputCrashLog(Object error, StackTrace? stackTrace) {
    final buffer = StringBuffer();
    buffer.writeln();
    buffer.writeln('❌ MessageJourney CRASHED [$id] $operation');
    buffer.writeln('━' * 50);

    for (final step in _steps) {
      final prefix = step.action == 'CRASH' ? '❌' : '→';
      buffer.write('[${step.elapsedMs}ms] $prefix ${step.action}');
      if (step.data != null) {
        buffer.write(' | ${_formatData(step.data)}');
      }
      buffer.writeln();
    }

    if (stackTrace != null) {
      buffer.writeln('Stack trace:');
      buffer.writeln(stackTrace.toString().split('\n').take(10).join('\n'));
    }

    buffer.writeln('━' * 50);

    imLogError(
      buffer.toString(),
      tag: ImLogTags.journey,
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// 格式化数据用于输出
  String _formatData(dynamic data) {
    if (data == null) return '';
    if (data is String) return data;
    if (data is Map || data is List) {
      try {
        return jsonEncode(data);
      } catch (_) {
        return data.toString();
      }
    }
    return data.toString();
  }

  /// 是否应该记录成功日志（通常只在调试时开启）
  bool get _shouldLogSuccess => false; // 默认不记录成功

  /// 获取当前步骤数
  int get stepCount => _steps.length;

  /// 获取已用时间（毫秒）
  int get elapsedMs => DateTime.now().difference(_startTime).inMilliseconds;

  /// 是否已完成
  bool get isCompleted => _completed;
}

/// 链路步骤
class JourneyStep {
  /// 步骤名称
  final String action;

  /// 从开始到此步骤的耗时（毫秒）
  final int elapsedMs;

  /// 附加数据
  final dynamic data;

  const JourneyStep({
    required this.action,
    required this.elapsedMs,
    this.data,
  });

  @override
  String toString() {
    if (data != null) {
      return '[$elapsedMs ms] $action: $data';
    }
    return '[$elapsedMs ms] $action';
  }
}

/// MessageJourney 扩展：便捷包装器
extension MessageJourneyRunner on MessageJourney {
  /// 运行一个异步操作并自动追踪
  ///
  /// 成功时调用 arrive()，失败时调用 crash()
  ///
  /// 示例：
  /// ```dart
  /// final result = await journey.run(() async {
  ///   journey.step('fetch');
  ///   final data = await fetchData();
  ///   journey.step('process');
  ///   return processData(data);
  /// });
  /// ```
  Future<T> run<T>(Future<T> Function() action) async {
    try {
      final result = await action();
      arrive();
      return result;
    } catch (e, stack) {
      crash(e, stack);
      rethrow;
    }
  }

  /// 运行一个同步操作并自动追踪
  T runSync<T>(T Function() action) {
    try {
      final result = action();
      arrive();
      return result;
    } catch (e, stack) {
      crash(e, stack);
      rethrow;
    }
  }
}
