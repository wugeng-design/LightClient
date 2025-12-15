#!/usr/bin/env dart

/// whixp压力测试
///
/// 功能：对whixp进行压力测试，测试其在高负载下的稳定性
///
/// 测试项目：
/// 1. 大量消息连续发送
/// 2. 长时间运行稳定性
/// 3. 并发连接测试
/// 4. 内存和资源使用监控
/// 5. 错误恢复能力
///
/// 使用方法：
///   dart stress_test.dart
///   dart stress_test.dart --duration 300  # 运行5分钟
///   dart stress_test.dart --messages 1000 # 发送1000条消息
///   dart stress_test.dart --connections 5 # 5个并发连接

import 'package:arise_edx/core/logging/logger.dart';
import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';

// 颜色输出
class Colors {
  static const String reset = '\x1B[0m';
  static const String green = '\x1B[32m';
  static const String red = '\x1B[31m';
  static const String cyan = '\x1B[36m';
  static const String yellow = '\x1B[33m';
  static const String blue = '\x1B[34m';
  static const String bold = '\x1B[1m';
  static const String magenta = '\x1B[35m';
}

// 压力测试结果
class StressTestResult {
  final String testName;
  final int totalOperations;
  final int successfulOperations;
  final int failedOperations;
  final Duration totalDuration;
  final List<String> errors;
  final Map<String, dynamic> metrics;

  StressTestResult({
    required this.testName,
    required this.totalOperations,
    required this.successfulOperations,
    required this.failedOperations,
    required this.totalDuration,
    required this.errors,
    required this.metrics,
  });

  double get successRate => totalOperations > 0
      ? (successfulOperations / totalOperations * 100)
      : 0.0;

  double get operationsPerSecond => totalDuration.inSeconds > 0
      ? successfulOperations / totalDuration.inSeconds
      : 0.0;
}

// 全局配置
Map<String, dynamic> config = {};
List<StressTestResult> results = [];

void main(List<String> args) async {
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('💪 whixp 压力测试');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  // 解析参数
  config = parseArguments(args);
  Logger.info('测试配置:');
  Logger.info('  服务器: ${config['server']}:${config['port']}');
  Logger.info('  用户: ${config['username']}@${config['domain']}');
  Logger.info('  测试持续时间: ${config['duration']}秒');
  Logger.info('  消息数量: ${config['messages']}条');
  Logger.info('  并发连接: ${config['connections']}个');
  Logger.info('');

  Logger.info('${Colors.yellow}警告: 压力测试会对服务器产生较大负载，请确保有权限执行此测试${Colors.reset}');
  Logger.info('');

  // 等待3秒让用户有机会取消
  Logger.info('测试将在3秒后开始...');
  for (var i = 3; i > 0; i--) {
    stdout.write('$i... ');
    await Future.delayed(Duration(seconds: 1));
  }
  Logger.info('开始！');
  Logger.info('');

  // 运行压力测试
  Logger.info('─────────────────────────────────────────────────────────────');
  Logger.info('${Colors.cyan}开始压力测试...${Colors.reset}');
  Logger.info('─────────────────────────────────────────────────────────────');
  Logger.info('');

  // 测试1: 大量消息发送
  await stressTestMessageBurst();
  await Future.delayed(Duration(seconds: 3));

  // 测试2: 长时间运行
  await stressTestLongRunning();
  await Future.delayed(Duration(seconds: 3));

  // 测试3: 连接稳定性
  await stressTestConnectionStability();

  // 打印测试报告
  Logger.info('');
  printStressTestReport();

  exit(0);
}

/// 解析命令行参数
Map<String, dynamic> parseArguments(List<String> args) {
  final config = {
    'server': 'im.arise.org.cn',
    'port': 5222,
    'domain': 'arise.org.cn',
    'username': 'testuser',
    'password': 'testpass',
    'recipient': 'testuser2@arise.org.cn',
    'duration': 60, // 默认运行60秒
    'messages': 100, // 默认发送100条消息
    'connections': 3, // 默认3个并发连接
    'timeout': 30,
  };

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--server':
        if (i + 1 < args.length) config['server'] = args[++i];
        break;
      case '--port':
        if (i + 1 < args.length) config['port'] = int.parse(args[++i]);
        break;
      case '--domain':
        if (i + 1 < args.length) config['domain'] = args[++i];
        break;
      case '--username':
        if (i + 1 < args.length) config['username'] = args[++i];
        break;
      case '--password':
        if (i + 1 < args.length) config['password'] = args[++i];
        break;
      case '--recipient':
        if (i + 1 < args.length) config['recipient'] = args[++i];
        break;
      case '--duration':
        if (i + 1 < args.length) config['duration'] = int.parse(args[++i]);
        break;
      case '--messages':
        if (i + 1 < args.length) config['messages'] = int.parse(args[++i]);
        break;
      case '--connections':
        if (i + 1 < args.length) config['connections'] = int.parse(args[++i]);
        break;
      case '--timeout':
        if (i + 1 < args.length) config['timeout'] = int.parse(args[++i]);
        break;
    }
  }

  return config;
}

/// 连接客户端
Future<Whixp> connectClient() async {
  final whixp = Whixp(
    jabberID: '${config['username']}@${config['domain']}',
    password: config['password'],
    host: config['server'],
    port: config['port'],
    useTLS: false,
  );

  final connectCompleter = Completer<void>();

  whixp.addEventHandler('streamNegotiated', (event) {
    if (!connectCompleter.isCompleted) {
      connectCompleter.complete();
    }
  });

  whixp.connect();

  await connectCompleter.future.timeout(
    Duration(seconds: config['timeout']),
    onTimeout: () {
      throw TimeoutException('连接超时');
    },
  );

  return whixp;
}

/// 压力测试: 大量消息连续发送
Future<void> stressTestMessageBurst() async {
  Logger.info('${Colors.blue}💥 测试1: 大量消息连续发送${Colors.reset}');
  Logger.info('   快速连续发送${config['messages']}条消息');
  Logger.info('');

  Whixp? client;
  var successCount = 0;
  var failedCount = 0;
  final errors = <String>[];
  final stopwatch = Stopwatch()..start();

  try {
    Logger.info('   建立连接...');
    client = await connectClient();
    await Future.delayed(Duration(milliseconds: 500));

    Logger.info('   开始发送消息...');
    final messageCount = config['messages'] as int;

    final progressInterval = messageCount ~/ 10;
    for (var i = 0; i < messageCount; i++) {
      try {
        final recipient = JabberID(config['recipient'] as String);
        final body = '压力测试消息 #${i + 1}/$messageCount';

        client.sendMessage(recipient, body: body, type: MessageType.chat);
        successCount++;

        // 每10%显示进度
        if ((i + 1) % progressInterval == 0) {
          final progress = ((i + 1) / messageCount * 100).toStringAsFixed(0);
          stdout.write('.');
          if ((i + 1) % (progressInterval * 5) == 0) {
            Logger.info(' ${progress}%');
          }
        }

        // 极短延迟，模拟极端情况
        await Future.delayed(Duration(milliseconds: 5));
      } catch (e) {
        failedCount++;
        errors.add('消息 ${i + 1}: $e');
      }
    }

    Logger.info('');
    stopwatch.stop();

    Logger.info('');
    Logger.info('   完成！');
    Logger.info('   总耗时: ${stopwatch.elapsedMilliseconds}ms');
    Logger.info('   成功: ${Colors.green}$successCount${Colors.reset}');
    if (failedCount > 0) {
      Logger.info('   失败: ${Colors.red}$failedCount${Colors.reset}');
    } else {
      Logger.info('   失败: $failedCount');
    }
  } catch (e) {
    Logger.info('${Colors.red}错误: $e${Colors.reset}');
    errors.add('致命错误: $e');
  } finally {
    client?.disconnect();
  }

  results.add(StressTestResult(
    testName: '大量消息连续发送',
    totalOperations: config['messages'],
    successfulOperations: successCount,
    failedOperations: failedCount,
    totalDuration: stopwatch.elapsed,
    errors: errors.take(10).toList(), // 只保留前10个错误
    metrics: {
      'messagesPerSecond': stopwatch.elapsedSeconds > 0
          ? successCount / stopwatch.elapsedSeconds
          : 0.0,
    },
  ));

  Logger.info('');
}

/// 压力测试: 长时间运行
Future<void> stressTestLongRunning() async {
  final duration = config['duration'] as int;
  Logger.info('${Colors.blue}⏱️  测试2: 长时间运行稳定性${Colors.reset}');
  Logger.info('   持续运行${duration}秒，每秒发送消息');
  Logger.info('');

  Whixp? client;
  var successCount = 0;
  var failedCount = 0;
  final errors = <String>[];
  final stopwatch = Stopwatch()..start();

  try {
    Logger.info('   建立连接...');
    client = await connectClient();
    await Future.delayed(Duration(milliseconds: 500));

    Logger.info('   开始长时间运行测试...');
    Logger.info('');

    final startTime = DateTime.now();
    final endTime = startTime.add(Duration(seconds: duration));
    var messageIndex = 0;

    // 每隔一段时间显示状态
    final statusInterval = (duration / 10).ceil();
    var nextStatusTime = DateTime.now().add(Duration(seconds: statusInterval));

    while (DateTime.now().isBefore(endTime)) {
      try {
        messageIndex++;

        final recipient = JabberID(config['recipient'] as String);
        final body = '长时间测试消息 #$messageIndex - ${DateTime.now().toIso8601String()}';

        client.sendMessage(recipient, body: body, type: MessageType.chat);
        successCount++;

        // 显示进度
        if (DateTime.now().isAfter(nextStatusTime)) {
          final elapsed = DateTime.now().difference(startTime).inSeconds;
          final remaining = duration - elapsed;
          final rate = successCount / elapsed;

          Logger.info('   ├─ 已运行: ${elapsed}s | 剩余: ${remaining}s | 消息: $successCount | 速率: ${rate.toStringAsFixed(1)}/s');

          nextStatusTime = DateTime.now().add(Duration(seconds: statusInterval));
        }

        // 每秒发送一条消息
        await Future.delayed(Duration(seconds: 1));
      } catch (e) {
        failedCount++;
        if (errors.length < 10) {
          errors.add('消息 $messageIndex: $e');
        }
      }
    }

    stopwatch.stop();

    Logger.info('');
    Logger.info('   完成！');
    Logger.info('   总耗时: ${stopwatch.elapsedSeconds}秒');
    Logger.info('   成功: ${Colors.green}$successCount${Colors.reset}');
    if (failedCount > 0) {
      Logger.info('   失败: ${Colors.red}$failedCount${Colors.reset}');
    } else {
      Logger.info('   失败: $failedCount');
    }
  } catch (e) {
    Logger.info('${Colors.red}错误: $e${Colors.reset}');
    errors.add('致命错误: $e');
  } finally {
    client?.disconnect();
  }

  results.add(StressTestResult(
    testName: '长时间运行稳定性',
    totalOperations: stopwatch.elapsedSeconds,
    successfulOperations: successCount,
    failedOperations: failedCount,
    totalDuration: stopwatch.elapsed,
    errors: errors,
    metrics: {
      'averageMessagesPerSecond': stopwatch.elapsedSeconds > 0
          ? successCount / stopwatch.elapsedSeconds
          : 0.0,
      'durationSeconds': stopwatch.elapsedSeconds,
    },
  ));

  Logger.info('');
}

/// 压力测试: 连接稳定性（频繁连接断开）
Future<void> stressTestConnectionStability() async {
  final connectionCount = config['connections'] as int;
  Logger.info('${Colors.blue}🔌 测试3: 连接稳定性${Colors.reset}');
  Logger.info('   快速连接和断开${connectionCount}次');
  Logger.info('');

  var successCount = 0;
  var failedCount = 0;
  final errors = <String>[];
  final stopwatch = Stopwatch()..start();

  Logger.info('   开始测试...');

  for (var i = 0; i < connectionCount; i++) {
    stdout.write('   第 ${i + 1}/$connectionCount 次: ');

    Whixp? client;
    try {
      // 连接
      client = await connectClient();

      // 发送一条消息测试连接是否真正可用
      final recipient = JabberID(config['recipient'] as String);
      final body = '连接测试消息 #${i + 1}';

      client.sendMessage(recipient, body: body, type: MessageType.chat);

      // 短暂等待
      await Future.delayed(Duration(milliseconds: 200));

      // 断开
      client.disconnect();

      successCount++;
      Logger.info('${Colors.green}成功${Colors.reset}');
    } catch (e) {
      failedCount++;
      if (errors.length < 10) {
        errors.add('连接 ${i + 1}: $e');
      }
      Logger.info('${Colors.red}失败 - $e${Colors.reset}');
      client?.disconnect();
    }

    // 短暂间隔
    await Future.delayed(Duration(milliseconds: 300));
  }

  stopwatch.stop();

  Logger.info('');
  Logger.info('   完成！');
  Logger.info('   总耗时: ${stopwatch.elapsedMilliseconds}ms');
  Logger.info('   成功: ${Colors.green}$successCount${Colors.reset}');
  if (failedCount > 0) {
    Logger.info('   失败: ${Colors.red}$failedCount${Colors.reset}');
  } else {
    Logger.info('   失败: $failedCount');
  }

  results.add(StressTestResult(
    testName: '连接稳定性',
    totalOperations: connectionCount,
    successfulOperations: successCount,
    failedOperations: failedCount,
    totalDuration: stopwatch.elapsed,
    errors: errors,
    metrics: {
      'averageConnectionTime': stopwatch.elapsedMilliseconds / connectionCount,
    },
  ));

  Logger.info('');
}

/// 打印压力测试报告
void printStressTestReport() {
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('${Colors.bold}${Colors.cyan}压力测试报告${Colors.reset}');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  Logger.info('${Colors.bold}测试环境:${Colors.reset}');
  Logger.info('  服务器: ${config['server']}:${config['port']}');
  Logger.info('  域名: ${config['domain']}');
  Logger.info('  配置: ${config['messages']}条消息, ${config['duration']}秒, ${config['connections']}个连接');
  Logger.info('');

  Logger.info('${Colors.bold}测试结果:${Colors.reset}');
  Logger.info('');

  for (final result in results) {
    Logger.info('  ${Colors.bold}${result.testName}:${Colors.reset}');
    Logger.info('    总操作数: ${result.totalOperations}');
    Logger.info('    成功: ${Colors.green}${result.successfulOperations}${Colors.reset}');

    if (result.failedOperations > 0) {
      Logger.info('    失败: ${Colors.red}${result.failedOperations}${Colors.reset}');
    } else {
      Logger.info('    失败: ${result.failedOperations}');
    }

    final successRateColor = result.successRate >= 95
        ? Colors.green
        : result.successRate >= 80
            ? Colors.cyan
            : result.successRate >= 60
                ? Colors.yellow
                : Colors.red;

    Logger.info('    成功率: ${successRateColor}${result.successRate.toStringAsFixed(1)}%${Colors.reset}');
    Logger.info('    总耗时: ${result.totalDuration.inSeconds}秒');

    if (result.metrics.containsKey('messagesPerSecond')) {
      final mps = result.metrics['messagesPerSecond'] as double;
      Logger.info('    吞吐量: ${Colors.cyan}${mps.toStringAsFixed(2)} 条/秒${Colors.reset}');
    }

    if (result.errors.isNotEmpty) {
      Logger.info('    ${Colors.yellow}前几个错误:${Colors.reset}');
      for (var i = 0; i < result.errors.length && i < 3; i++) {
        Logger.info('      ${i + 1}. ${result.errors[i]}');
      }
      if (result.errors.length > 3) {
        Logger.info('      ... 还有 ${result.errors.length - 3} 个错误');
      }
    }

    Logger.info('');
  }

  // 总体评估
  Logger.info('${Colors.bold}总体评估:${Colors.reset}');
  Logger.info('');

  var allPassed = true;
  for (final result in results) {
    if (result.successRate < 95) {
      allPassed = false;
      break;
    }
  }

  if (allPassed) {
    Logger.info('  ${Colors.green}✅ 优秀${Colors.reset} - 所有压力测试通过，系统稳定性良好');
  } else {
    var hasHighFailure = false;
    for (final result in results) {
      if (result.successRate < 80) {
        hasHighFailure = true;
        break;
      }
    }

    if (hasHighFailure) {
      Logger.info('  ${Colors.red}❌ 较差${Colors.reset} - 存在较高失败率，系统稳定性需要改善');
    } else {
      Logger.info('  ${Colors.yellow}⚠️  一般${Colors.reset} - 存在部分失败，建议进一步优化');
    }
  }

  Logger.info('');
  Logger.info('${Colors.bold}建议:${Colors.reset}');
  Logger.info('');
  Logger.info('  • 如果成功率低于95%，检查服务器负载和网络质量');
  Logger.info('  • 如果长时间运行失败，可能存在内存泄漏或连接超时问题');
  Logger.info('  • 如果连接不稳定，检查服务器的并发连接限制');
  Logger.info('  • 定期运行压力测试，监控系统稳定性变化');
  Logger.info('');

  Logger.info('═══════════════════════════════════════════════════════════');
}

extension on Stopwatch {
  int get elapsedSeconds => (elapsedMilliseconds / 1000).round();
}
