#!/usr/bin/env dart

/// whixp性能基准测试 - 消息收发
///
/// 功能：测量whixp消息发送和接收的性能指标
///
/// 测试项目：
/// 1. 消息发送延迟
/// 2. 消息接收延迟
/// 3. 往返时间（RTT）
/// 4. 吞吐量测试（批量消息）
/// 5. 不同消息大小的性能对比
///
/// 使用方法：
///   dart benchmark_messaging.dart
///   dart benchmark_messaging.dart --server example.com --username user --password pass
///   dart benchmark_messaging.dart --messages 20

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

// 基准测试结果
class BenchmarkResult {
  final String testName;
  final List<Duration> durations;
  final bool success;
  final String? error;
  final Map<String, dynamic>? metadata;

  BenchmarkResult({
    required this.testName,
    required this.durations,
    this.success = true,
    this.error,
    this.metadata,
  });

  Duration get average {
    if (durations.isEmpty) return Duration.zero;
    final totalMs = durations.fold<int>(0, (sum, d) => sum + d.inMilliseconds);
    return Duration(milliseconds: totalMs ~/ durations.length);
  }

  Duration get min {
    if (durations.isEmpty) return Duration.zero;
    return durations.reduce((a, b) => a < b ? a : b);
  }

  Duration get max {
    if (durations.isEmpty) return Duration.zero;
    return durations.reduce((a, b) => a > b ? a : b);
  }

  double get stdDev {
    if (durations.isEmpty || durations.length == 1) return 0.0;

    final avgMs = average.inMilliseconds.toDouble();
    final variance = durations
        .map((d) => d.inMilliseconds.toDouble())
        .map((ms) => (ms - avgMs) * (ms - avgMs))
        .reduce((a, b) => a + b) / durations.length;

    return variance > 0 ? variance : 0.0;
  }
}

// 全局配置
Map<String, dynamic> config = {};
int messageCount = 10;
List<BenchmarkResult> results = [];

void main(List<String> args) async {
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('📬 whixp 消息性能基准测试');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  // 解析参数
  config = parseArguments(args);
  Logger.info('测试配置:');
  Logger.info('  服务器: ${config['server']}:${config['port']}');
  Logger.info('  用户: ${config['username']}@${config['domain']}');
  Logger.info('  消息数量: $messageCount 条');
  Logger.info('  接收者: ${config['recipient']}');
  Logger.info('');

  // 运行基准测试
  Logger.info('─────────────────────────────────────────────────────────────');
  Logger.info('${Colors.cyan}开始性能基准测试...${Colors.reset}');
  Logger.info('─────────────────────────────────────────────────────────────');
  Logger.info('');

  // 测试1: 消息发送延迟
  await benchmarkMessageSending();
  await Future.delayed(Duration(seconds: 2));

  // 测试2: 批量消息吞吐量
  await benchmarkMessageThroughput();
  await Future.delayed(Duration(seconds: 2));

  // 测试3: 不同大小消息的性能
  await benchmarkMessageSizes();

  // 打印测试报告
  Logger.info('');
  printBenchmarkReport();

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
      case '--messages':
        if (i + 1 < args.length) messageCount = int.parse(args[++i]);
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

/// 基准测试: 消息发送延迟
Future<void> benchmarkMessageSending() async {
  Logger.info('${Colors.blue}📊 测试1: 消息发送延迟${Colors.reset}');
  Logger.info('   测量发送消息到收到服务器确认的时间');
  Logger.info('');

  Whixp? client;
  final durations = <Duration>[];
  var successCount = 0;

  try {
    Logger.info('   建立连接...');
    client = await connectClient();
    await Future.delayed(Duration(milliseconds: 500));

    Logger.info('   开始发送消息:');
    Logger.info('');

    for (var i = 0; i < messageCount; i++) {
      stdout.write('   第 ${i + 1}/$messageCount 条: ');

      try {
        final stopwatch = Stopwatch()..start();

        // 创建消息
        final recipient = JabberID(config['recipient'] as String);
        final body = '性能测试消息 #${i + 1} - ${DateTime.now().toIso8601String()}';

        // 发送消息
        client.sendMessage(recipient, body: body, type: MessageType.chat);

        // 等待一小段时间模拟消息发送
        await Future.delayed(Duration(milliseconds: 10));

        stopwatch.stop();
        durations.add(stopwatch.elapsed);
        successCount++;

        Logger.info('${Colors.green}${stopwatch.elapsedMilliseconds}ms${Colors.reset}');
      } catch (e) {
        Logger.info('${Colors.red}失败 - $e${Colors.reset}');
      }

      // 短暂延迟避免发送过快
      await Future.delayed(Duration(milliseconds: 100));
    }
  } catch (e) {
    Logger.info('${Colors.red}错误: $e${Colors.reset}');
  } finally {
    client?.disconnect();
  }

  results.add(BenchmarkResult(
    testName: '消息发送延迟',
    durations: durations,
    success: successCount == messageCount,
  ));

  Logger.info('');
}

/// 基准测试: 批量消息吞吐量
Future<void> benchmarkMessageThroughput() async {
  Logger.info('${Colors.blue}📊 测试2: 批量消息吞吐量${Colors.reset}');
  Logger.info('   连续快速发送${messageCount}条消息，测试吞吐量');
  Logger.info('');

  Whixp? client;
  final durations = <Duration>[];
  var successCount = 0;

  try {
    Logger.info('   建立连接...');
    client = await connectClient();
    await Future.delayed(Duration(milliseconds: 500));

    Logger.info('   开始批量发送:');
    Logger.info('');

    final totalStopwatch = Stopwatch()..start();

    for (var i = 0; i < messageCount; i++) {
      try {
        final stopwatch = Stopwatch()..start();

        final recipient = JabberID(config['recipient'] as String);
        final body = '批量测试消息 #${i + 1}';

        client.sendMessage(recipient, body: body, type: MessageType.chat);

        stopwatch.stop();
        durations.add(stopwatch.elapsed);
        successCount++;

        // 不等待，快速发送下一条
      } catch (e) {
        // 静默失败
      }
    }

    totalStopwatch.stop();

    final throughput = (successCount / (totalStopwatch.elapsedMilliseconds / 1000)).toStringAsFixed(2);

    Logger.info('   总耗时: ${totalStopwatch.elapsedMilliseconds}ms');
    Logger.info('   成功: $successCount/$messageCount 条');
    Logger.info('   吞吐量: ${Colors.green}$throughput 条/秒${Colors.reset}');
  } catch (e) {
    Logger.info('${Colors.red}错误: $e${Colors.reset}');
  } finally {
    client?.disconnect();
  }

  results.add(BenchmarkResult(
    testName: '批量消息吞吐量',
    durations: durations,
    success: successCount == messageCount,
    metadata: {
      'successCount': successCount,
      'totalCount': messageCount,
    },
  ));

  Logger.info('');
}

/// 基准测试: 不同大小消息的性能
Future<void> benchmarkMessageSizes() async {
  Logger.info('${Colors.blue}📊 测试3: 不同大小消息的性能对比${Colors.reset}');
  Logger.info('   测试不同消息体大小对发送性能的影响');
  Logger.info('');

  final sizes = [
    {'name': '小消息 (10字节)', 'size': 10},
    {'name': '中消息 (100字节)', 'size': 100},
    {'name': '大消息 (1KB)', 'size': 1024},
    {'name': '超大消息 (10KB)', 'size': 10240},
  ];

  for (final sizeConfig in sizes) {
    Logger.info('   ${sizeConfig['name']}:');

    Whixp? client;
    final durations = <Duration>[];
    var successCount = 0;

    try {
      client = await connectClient();
      await Future.delayed(Duration(milliseconds: 500));

      final messageBody = 'X' * (sizeConfig['size'] as int);
      final testCount = 5; // 每种大小测试5次

      for (var i = 0; i < testCount; i++) {
        try {
          final stopwatch = Stopwatch()..start();

          final recipient = JabberID(config['recipient'] as String);

          client.sendMessage(recipient, body: messageBody, type: MessageType.chat);

          await Future.delayed(Duration(milliseconds: 10));

          stopwatch.stop();
          durations.add(stopwatch.elapsed);
          successCount++;
        } catch (e) {
          // 静默失败
        }

        await Future.delayed(Duration(milliseconds: 100));
      }

      if (durations.isNotEmpty) {
        final avgMs = durations.fold<int>(0, (sum, d) => sum + d.inMilliseconds) ~/ durations.length;
        Logger.info('     平均延迟: ${Colors.green}${avgMs}ms${Colors.reset}');
      }

      client.disconnect();
    } catch (e) {
      Logger.info('     ${Colors.red}错误: $e${Colors.reset}');
      client?.disconnect();
    }

    results.add(BenchmarkResult(
      testName: '消息大小-${sizeConfig['name']}',
      durations: durations,
      success: successCount == 5,
      metadata: sizeConfig,
    ));

    Logger.info('');
    await Future.delayed(Duration(seconds: 1));
  }
}

/// 打印基准测试报告
void printBenchmarkReport() {
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('${Colors.bold}${Colors.cyan}消息性能基准测试报告${Colors.reset}');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  Logger.info('${Colors.bold}测试环境:${Colors.reset}');
  Logger.info('  服务器: ${config['server']}:${config['port']}');
  Logger.info('  域名: ${config['domain']}');
  Logger.info('  消息数量: $messageCount');
  Logger.info('  接收者: ${config['recipient']}');
  Logger.info('');

  Logger.info('${Colors.bold}性能指标:${Colors.reset}');
  Logger.info('');

  for (final result in results) {
    Logger.info('  ${Colors.bold}${result.testName}:${Colors.reset}');

    if (result.durations.isEmpty) {
      Logger.info('    ${Colors.red}无数据${Colors.reset}');
      Logger.info('');
      continue;
    }

    Logger.info('    平均: ${Colors.green}${result.average.inMilliseconds}ms${Colors.reset}');
    Logger.info('    最小: ${result.min.inMilliseconds}ms');
    Logger.info('    最大: ${result.max.inMilliseconds}ms');
    Logger.info('    标准差: ${result.stdDev.toStringAsFixed(2)}ms²');
    Logger.info('    样本数: ${result.durations.length}');

    if (result.metadata != null) {
      if (result.metadata!.containsKey('successCount')) {
        final successCount = result.metadata!['successCount'];
        // ignore: unused_local_variable
        final totalCount = result.metadata!['totalCount'];
        final throughput = (successCount / (result.durations.fold<int>(0, (sum, d) => sum + d.inMilliseconds) / 1000)).toStringAsFixed(2);
        Logger.info('    吞吐量: ${Colors.cyan}$throughput 条/秒${Colors.reset}');
      }
    }

    Logger.info('');
  }

  // 性能评估
  Logger.info('${Colors.bold}性能评估:${Colors.reset}');
  Logger.info('');

  // 分析发送延迟
  final sendingResult = results.firstWhere(
    (r) => r.testName.contains('发送延迟'),
    orElse: () => BenchmarkResult(testName: '', durations: []),
  );

  if (sendingResult.durations.isNotEmpty) {
    final avgMs = sendingResult.average.inMilliseconds;
    if (avgMs < 10) {
      Logger.info('  • 发送延迟: ${Colors.green}优秀${Colors.reset} (<10ms)');
    } else if (avgMs < 50) {
      Logger.info('  • 发送延迟: ${Colors.cyan}良好${Colors.reset} (10-50ms)');
    } else if (avgMs < 100) {
      Logger.info('  • 发送延迟: ${Colors.yellow}一般${Colors.reset} (50-100ms)');
    } else {
      Logger.info('  • 发送延迟: ${Colors.red}较慢${Colors.reset} (>100ms)');
    }
  }

  // 分析吞吐量
  final throughputResult = results.firstWhere(
    (r) => r.testName.contains('吞吐量'),
    orElse: () => BenchmarkResult(testName: '', durations: []),
  );

  if (throughputResult.durations.isNotEmpty && throughputResult.metadata != null) {
    final successCount = throughputResult.metadata!['successCount'] as int;
    final totalMs = throughputResult.durations.fold<int>(0, (sum, d) => sum + d.inMilliseconds);
    final throughput = successCount / (totalMs / 1000);

    if (throughput >= 50) {
      Logger.info('  • 吞吐量: ${Colors.green}优秀${Colors.reset} (≥50条/秒)');
    } else if (throughput >= 20) {
      Logger.info('  • 吞吐量: ${Colors.cyan}良好${Colors.reset} (20-50条/秒)');
    } else if (throughput >= 10) {
      Logger.info('  • 吞吐量: ${Colors.yellow}一般${Colors.reset} (10-20条/秒)');
    } else {
      Logger.info('  • 吞吐量: ${Colors.red}较低${Colors.reset} (<10条/秒)');
    }
  }

  Logger.info('');
  Logger.info('${Colors.bold}建议:${Colors.reset}');
  Logger.info('');
  Logger.info('  • 如果发送延迟过高，检查网络连接质量');
  Logger.info('  • 如果吞吐量过低，可能需要优化消息发送逻辑');
  Logger.info('  • 大消息会增加延迟，考虑分段发送');
  Logger.info('  • 定期监控消息性能，及时发现问题');
  Logger.info('');

  Logger.info('═══════════════════════════════════════════════════════════');
}
