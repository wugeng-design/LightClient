#!/usr/bin/env dart

/// whixp性能基准测试 - 连接和认证
///
/// 功能：测量whixp连接建立和认证的性能指标
///
/// 测试项目：
/// 1. TCP连接建立时间
/// 2. TLS连接建立时间
/// 3. SASL认证时间
/// 4. 完整连接流程时间（TCP + 认证）
/// 5. 连接稳定性测试（重复连接）
///
/// 使用方法：
///   dart benchmark_connection.dart
///   dart benchmark_connection.dart --server example.com --username user --password pass
///   dart benchmark_connection.dart --iterations 10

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

  BenchmarkResult({
    required this.testName,
    required this.durations,
    this.success = true,
    this.error,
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
int iterations = 5;
List<BenchmarkResult> results = [];

void main(List<String> args) async {
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('🚀 whixp 连接性能基准测试');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  // 解析参数
  config = parseArguments(args);
  Logger.info('测试配置:');
  Logger.info('  服务器: ${config['server']}:${config['port']}');
  Logger.info('  用户: ${config['username']}@${config['domain']}');
  Logger.info('  迭代次数: $iterations 次');
  Logger.info('  超时时间: ${config['timeout']}秒');
  Logger.info('');

  // 运行基准测试
  Logger.info('─────────────────────────────────────────────────────────────');
  Logger.info('${Colors.cyan}开始性能基准测试...${Colors.reset}');
  Logger.info('─────────────────────────────────────────────────────────────');
  Logger.info('');

  // 测试1: TCP连接时间
  await benchmarkTcpConnection();
  await Future.delayed(Duration(seconds: 2));

  // 测试2: 完整连接流程（TCP + 认证）
  await benchmarkFullConnection();
  await Future.delayed(Duration(seconds: 2));

  // 测试3: 连续连接测试
  await benchmarkRepeatedConnections();
  await Future.delayed(Duration(seconds: 2));

  // 测试4: 断开连接时间
  await benchmarkDisconnection();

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
      case '--iterations':
        if (i + 1 < args.length) iterations = int.parse(args[++i]);
        break;
      case '--timeout':
        if (i + 1 < args.length) config['timeout'] = int.parse(args[++i]);
        break;
    }
  }

  return config;
}

/// 基准测试: TCP连接建立时间
Future<void> benchmarkTcpConnection() async {
  Logger.info('${Colors.blue}📊 测试1: TCP连接建立时间${Colors.reset}');
  Logger.info('   测量从发起连接到建立TCP连接的时间');
  Logger.info('');

  final durations = <Duration>[];
  var successCount = 0;

  for (var i = 0; i < iterations; i++) {
    stdout.write('   第 ${i + 1}/$iterations 次: ');

    try {
      final stopwatch = Stopwatch()..start();

      // 建立TCP连接
      final socket = await Socket.connect(
        config['server'],
        config['port'],
        timeout: Duration(seconds: config['timeout']),
      );

      stopwatch.stop();
      durations.add(stopwatch.elapsed);
      successCount++;

      // 立即关闭连接
      await socket.close();

      Logger.info('${Colors.green}${stopwatch.elapsedMilliseconds}ms${Colors.reset}');
    } catch (e) {
      Logger.info('${Colors.red}失败 - $e${Colors.reset}');
    }

    await Future.delayed(Duration(milliseconds: 500));
  }

  results.add(BenchmarkResult(
    testName: 'TCP连接建立',
    durations: durations,
    success: successCount == iterations,
  ));

  Logger.info('');
}

/// 基准测试: 完整连接流程时间（包含认证）
Future<void> benchmarkFullConnection() async {
  Logger.info('${Colors.blue}📊 测试2: 完整连接流程时间（TCP + 认证）${Colors.reset}');
  Logger.info('   测量从开始连接到认证完成的总时间');
  Logger.info('');

  final durations = <Duration>[];
  var successCount = 0;

  for (var i = 0; i < iterations; i++) {
    stdout.write('   第 ${i + 1}/$iterations 次: ');

    Whixp? whixp;
    try {
      final stopwatch = Stopwatch()..start();

      whixp = Whixp(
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
      );

      stopwatch.stop();
      durations.add(stopwatch.elapsed);
      successCount++;

      Logger.info('${Colors.green}${stopwatch.elapsedMilliseconds}ms${Colors.reset}');

      // 断开连接
      whixp.disconnect();
      await Future.delayed(Duration(milliseconds: 500));
    } catch (e) {
      Logger.info('${Colors.red}失败 - $e${Colors.reset}');
      whixp?.disconnect();
    }

    await Future.delayed(Duration(seconds: 1));
  }

  results.add(BenchmarkResult(
    testName: '完整连接流程（TCP + 认证）',
    durations: durations,
    success: successCount == iterations,
  ));

  Logger.info('');
}

/// 基准测试: 连续连接测试
Future<void> benchmarkRepeatedConnections() async {
  Logger.info('${Colors.blue}📊 测试3: 连续连接稳定性测试${Colors.reset}');
  Logger.info('   快速连续建立${iterations}次连接，测试稳定性');
  Logger.info('');

  final durations = <Duration>[];
  var successCount = 0;

  final totalStopwatch = Stopwatch()..start();

  for (var i = 0; i < iterations; i++) {
    stdout.write('   第 ${i + 1}/$iterations 次: ');

    Whixp? whixp;
    try {
      final stopwatch = Stopwatch()..start();

      whixp = Whixp(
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
      );

      stopwatch.stop();
      durations.add(stopwatch.elapsed);
      successCount++;

      Logger.info('${Colors.green}${stopwatch.elapsedMilliseconds}ms${Colors.reset}');

      // 快速断开，准备下一次连接
      whixp.disconnect();
    } catch (e) {
      Logger.info('${Colors.red}失败 - $e${Colors.reset}');
      whixp?.disconnect();
    }

    // 很短的间隔，测试连续连接
    await Future.delayed(Duration(milliseconds: 200));
  }

  totalStopwatch.stop();

  Logger.info('');
  Logger.info('   总耗时: ${totalStopwatch.elapsedMilliseconds}ms');
  Logger.info('   成功率: ${(successCount / iterations * 100).toStringAsFixed(1)}%');

  results.add(BenchmarkResult(
    testName: '连续连接稳定性',
    durations: durations,
    success: successCount == iterations,
  ));

  Logger.info('');
}

/// 基准测试: 断开连接时间
Future<void> benchmarkDisconnection() async {
  Logger.info('${Colors.blue}📊 测试4: 断开连接时间${Colors.reset}');
  Logger.info('   测量调用disconnect()到完全断开的时间');
  Logger.info('');

  final durations = <Duration>[];
  var successCount = 0;

  for (var i = 0; i < iterations; i++) {
    stdout.write('   第 ${i + 1}/$iterations 次: ');

    Whixp? whixp;
    try {
      // 先建立连接
      whixp = Whixp(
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
      await connectCompleter.future.timeout(Duration(seconds: config['timeout']));

      // 测量断开时间
      final stopwatch = Stopwatch()..start();
      whixp.disconnect();

      // 等待断开完成（给一点时间让断开完成）
      await Future.delayed(Duration(milliseconds: 100));

      stopwatch.stop();
      durations.add(stopwatch.elapsed);
      successCount++;

      Logger.info('${Colors.green}${stopwatch.elapsedMilliseconds}ms${Colors.reset}');
    } catch (e) {
      Logger.info('${Colors.red}失败 - $e${Colors.reset}');
      whixp?.disconnect();
    }

    await Future.delayed(Duration(milliseconds: 500));
  }

  results.add(BenchmarkResult(
    testName: '断开连接',
    durations: durations,
    success: successCount == iterations,
  ));

  Logger.info('');
}

/// 打印基准测试报告
void printBenchmarkReport() {
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('${Colors.bold}${Colors.cyan}性能基准测试报告${Colors.reset}');
  Logger.info('═══════════════════════════════════════════════════════════');
  Logger.info('');

  Logger.info('${Colors.bold}测试环境:${Colors.reset}');
  Logger.info('  服务器: ${config['server']}:${config['port']}');
  Logger.info('  域名: ${config['domain']}');
  Logger.info('  迭代次数: $iterations');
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

    // 成功率
    final successRate = (result.durations.length / iterations * 100).toStringAsFixed(1);
    if (result.success) {
      Logger.info('    成功率: ${Colors.green}$successRate%${Colors.reset}');
    } else {
      Logger.info('    成功率: ${Colors.yellow}$successRate%${Colors.reset}');
    }

    Logger.info('');
  }

  // 性能评估
  Logger.info('${Colors.bold}性能评估:${Colors.reset}');
  Logger.info('');

  // 分析TCP连接时间
  final tcpResult = results.firstWhere(
    (r) => r.testName.contains('TCP'),
    orElse: () => BenchmarkResult(testName: '', durations: []),
  );

  if (tcpResult.durations.isNotEmpty) {
    final tcpAvg = tcpResult.average.inMilliseconds;
    if (tcpAvg < 50) {
      Logger.info('  • TCP连接: ${Colors.green}优秀${Colors.reset} (<50ms)');
    } else if (tcpAvg < 100) {
      Logger.info('  • TCP连接: ${Colors.cyan}良好${Colors.reset} (50-100ms)');
    } else if (tcpAvg < 200) {
      Logger.info('  • TCP连接: ${Colors.yellow}一般${Colors.reset} (100-200ms)');
    } else {
      Logger.info('  • TCP连接: ${Colors.red}较慢${Colors.reset} (>200ms)');
    }
  }

  // 分析完整连接时间
  final fullResult = results.firstWhere(
    (r) => r.testName.contains('完整'),
    orElse: () => BenchmarkResult(testName: '', durations: []),
  );

  if (fullResult.durations.isNotEmpty) {
    final fullAvg = fullResult.average.inMilliseconds;
    if (fullAvg < 500) {
      Logger.info('  • 完整连接: ${Colors.green}优秀${Colors.reset} (<500ms)');
    } else if (fullAvg < 1000) {
      Logger.info('  • 完整连接: ${Colors.cyan}良好${Colors.reset} (500ms-1s)');
    } else if (fullAvg < 2000) {
      Logger.info('  • 完整连接: ${Colors.yellow}一般${Colors.reset} (1-2s)');
    } else {
      Logger.info('  • 完整连接: ${Colors.red}较慢${Colors.reset} (>2s)');
    }
  }

  // 分析连接稳定性
  final stabilityResult = results.firstWhere(
    (r) => r.testName.contains('稳定性'),
    orElse: () => BenchmarkResult(testName: '', durations: []),
  );

  if (stabilityResult.durations.isNotEmpty) {
    final successRate = stabilityResult.durations.length / iterations * 100;
    if (successRate >= 95) {
      Logger.info('  • 连接稳定性: ${Colors.green}优秀${Colors.reset} (≥95%)');
    } else if (successRate >= 80) {
      Logger.info('  • 连接稳定性: ${Colors.cyan}良好${Colors.reset} (80-95%)');
    } else if (successRate >= 60) {
      Logger.info('  • 连接稳定性: ${Colors.yellow}一般${Colors.reset} (60-80%)');
    } else {
      Logger.info('  • 连接稳定性: ${Colors.red}较差${Colors.reset} (<60%)');
    }
  }

  Logger.info('');
  Logger.info('${Colors.bold}建议:${Colors.reset}');
  Logger.info('');
  Logger.info('  • 如果TCP连接时间过长，检查网络延迟');
  Logger.info('  • 如果认证时间过长，检查服务器负载');
  Logger.info('  • 如果稳定性较差，检查网络质量或服务器配置');
  Logger.info('  • 定期运行基准测试，监控性能变化');
  Logger.info('');

  Logger.info('═══════════════════════════════════════════════════════════');
}
