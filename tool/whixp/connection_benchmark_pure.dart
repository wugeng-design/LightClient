#!/usr/bin/env dart

/// 纯 Dart 版本的 IM 连接耗时测试
/// 不依赖 Flutter，可直接用 dart 命令运行
///
/// 使用方法:
///   dart tool/whixp/connection_benchmark_pure.dart

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';

// 颜色输出
class C {
  static const reset = '\x1B[0m';
  static const green = '\x1B[32m';
  static const red = '\x1B[31m';
  static const cyan = '\x1B[36m';
  static const yellow = '\x1B[33m';
  static const blue = '\x1B[34m';
  static const bold = '\x1B[1m';
}

// 测试配置
class Config {
  final String server;
  final int port;
  final String domain;
  final String username;
  final String password;
  final int iterations;
  final int timeout;

  const Config({
    required this.server,
    required this.port,
    required this.domain,
    required this.username,
    required this.password,
    this.iterations = 5,
    this.timeout = 30,
  });

  String get jid => '$username@$domain';
}

// 测试结果
class BenchmarkResult {
  final String name;
  final List<Duration> durations;
  final int failures;

  BenchmarkResult(this.name, this.durations, this.failures);

  Duration get avg => durations.isEmpty
      ? Duration.zero
      : Duration(
          milliseconds:
              durations.fold<int>(0, (s, d) => s + d.inMilliseconds) ~/
                  durations.length);
  Duration get min =>
      durations.isEmpty ? Duration.zero : durations.reduce((a, b) => a < b ? a : b);
  Duration get max =>
      durations.isEmpty ? Duration.zero : durations.reduce((a, b) => a > b ? a : b);
}

List<BenchmarkResult> results = [];

Future<void> main(List<String> args) async {
  // 解析参数
  final config = parseArgs(args);

  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('${C.bold}${C.cyan}  IM 连接性能基准测试${C.reset}');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('');
  print('${C.bold}测试配置:${C.reset}');
  print('  服务器: ${config.server}:${config.port}');
  print('  JID: ${config.jid}');
  print('  迭代次数: ${config.iterations}');
  print('  超时: ${config.timeout}s');
  print('');
  print('─────────────────────────────────────────────────────────────');
  print('');

  // 测试 1: TCP 连接
  await benchmarkTcp(config);
  await Future.delayed(Duration(seconds: 1));

  // 测试 2: 完整连接（TCP + TLS + 认证）
  await benchmarkFullConnection(config);
  await Future.delayed(Duration(seconds: 1));

  // 测试 3: 连续连接稳定性
  await benchmarkRepeatedConnections(config);

  // 打印报告
  printReport(config);

  exit(0);
}

Config parseArgs(List<String> args) {
  String server = 'lightim.walkinlight.ai';
  int port = 6222;
  String domain = 'lightim.walkinlight.ai';
  String username = '1';
  String password = '999999';
  int iterations = 5;
  int timeout = 30;

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--server':
        if (i + 1 < args.length) server = args[++i];
        break;
      case '--port':
        if (i + 1 < args.length) port = int.parse(args[++i]);
        break;
      case '--domain':
        if (i + 1 < args.length) domain = args[++i];
        break;
      case '--username':
        if (i + 1 < args.length) username = args[++i];
        break;
      case '--password':
        if (i + 1 < args.length) password = args[++i];
        break;
      case '--iterations':
        if (i + 1 < args.length) iterations = int.parse(args[++i]);
        break;
      case '--timeout':
        if (i + 1 < args.length) timeout = int.parse(args[++i]);
        break;
    }
  }

  return Config(
    server: server,
    port: port,
    domain: domain,
    username: username,
    password: password,
    iterations: iterations,
    timeout: timeout,
  );
}

/// 测试 TCP 连接建立时间
Future<void> benchmarkTcp(Config config) async {
  print('${C.blue}📊 测试 1: TCP 连接建立时间${C.reset}');
  print('   测量从发起连接到建立 TCP 连接的时间');
  print('');

  final durations = <Duration>[];
  var failures = 0;

  for (var i = 0; i < config.iterations; i++) {
    stdout.write('   第 ${i + 1}/${config.iterations} 次: ');

    try {
      final sw = Stopwatch()..start();

      final socket = await Socket.connect(
        config.server,
        config.port,
        timeout: Duration(seconds: config.timeout),
      );

      sw.stop();
      durations.add(sw.elapsed);

      await socket.close();

      print('${C.green}${sw.elapsedMilliseconds}ms${C.reset}');
    } catch (e) {
      failures++;
      print('${C.red}失败 - $e${C.reset}');
    }

    await Future.delayed(Duration(milliseconds: 300));
  }

  results.add(BenchmarkResult('TCP 连接', durations, failures));
  print('');
}

/// 测试完整连接流程（TCP + TLS + SASL 认证）
Future<void> benchmarkFullConnection(Config config) async {
  print('${C.blue}📊 测试 2: 完整连接流程时间${C.reset}');
  print('   测量从开始连接到认证完成的总时间');
  print('');

  final durations = <Duration>[];
  var failures = 0;

  for (var i = 0; i < config.iterations; i++) {
    stdout.write('   第 ${i + 1}/${config.iterations} 次: ');

    Whixp? whixp;
    try {
      final sw = Stopwatch()..start();

      final tempDir = Directory.systemTemp;
      final dbPath = '${tempDir.path}/whixp_bench_full_${DateTime.now().millisecondsSinceEpoch}_$i';

      whixp = Whixp(
        jabberID: config.jid,
        password: config.password,
        host: config.server,
        port: config.port,
        useTLS: false,
        context: SecurityContext(withTrustedRoots: false),
        onBadCertificateCallback: (cert) => true,
        internalDatabasePath: dbPath,
        reconnectionPolicy: null,
      );

      final completer = Completer<void>();

      whixp.addEventHandler('streamNegotiated', (_) {
        if (!completer.isCompleted) {
          completer.complete();
        }
      });

      whixp.addEventHandler<String>('failedAuthentication', (reason) {
        if (!completer.isCompleted) {
          completer.completeError('认证失败: $reason');
        }
      });

      whixp.addEventHandler<Object>('connectionFailure', (error) {
        if (!completer.isCompleted) {
          completer.completeError('连接失败: $error');
        }
      });

      whixp.connect();

      await completer.future.timeout(Duration(seconds: config.timeout));

      sw.stop();
      durations.add(sw.elapsed);

      print('${C.green}${sw.elapsedMilliseconds}ms${C.reset}');

      whixp.disconnect();
      await Future.delayed(Duration(milliseconds: 300));
    } catch (e) {
      failures++;
      print('${C.red}失败 - $e${C.reset}');
      whixp?.disconnect();
    }

    await Future.delayed(Duration(milliseconds: 500));
  }

  results.add(BenchmarkResult('完整连接 (TCP+TLS+Auth)', durations, failures));
  print('');
}

/// 测试连续连接稳定性
Future<void> benchmarkRepeatedConnections(Config config) async {
  print('${C.blue}📊 测试 3: 连续连接稳定性${C.reset}');
  print('   快速连续建立 ${config.iterations} 次连接');
  print('');

  final durations = <Duration>[];
  var failures = 0;
  final totalSw = Stopwatch()..start();

  for (var i = 0; i < config.iterations; i++) {
    stdout.write('   第 ${i + 1}/${config.iterations} 次: ');

    Whixp? whixp;
    try {
      final sw = Stopwatch()..start();

      final tempDir = Directory.systemTemp;
      final dbPath = '${tempDir.path}/whixp_bench_repeat_${DateTime.now().millisecondsSinceEpoch}_$i';

      whixp = Whixp(
        jabberID: config.jid,
        password: config.password,
        host: config.server,
        port: config.port,
        useTLS: false,
        context: SecurityContext(withTrustedRoots: false),
        onBadCertificateCallback: (cert) => true,
        internalDatabasePath: dbPath,
        reconnectionPolicy: null,
      );

      final completer = Completer<void>();

      whixp.addEventHandler('streamNegotiated', (_) {
        if (!completer.isCompleted) completer.complete();
      });

      whixp.addEventHandler<String>('failedAuthentication', (reason) {
        if (!completer.isCompleted) completer.completeError('认证失败: $reason');
      });

      whixp.addEventHandler<Object>('connectionFailure', (error) {
        if (!completer.isCompleted) completer.completeError('连接失败: $error');
      });

      whixp.connect();

      await completer.future.timeout(Duration(seconds: config.timeout));

      sw.stop();
      durations.add(sw.elapsed);

      print('${C.green}${sw.elapsedMilliseconds}ms${C.reset}');

      whixp.disconnect();
    } catch (e) {
      failures++;
      print('${C.red}失败 - $e${C.reset}');
      whixp?.disconnect();
    }

    // 很短的间隔
    await Future.delayed(Duration(milliseconds: 200));
  }

  totalSw.stop();
  print('');
  print('   总耗时: ${totalSw.elapsedMilliseconds}ms');
  print('   成功率: ${((config.iterations - failures) / config.iterations * 100).toStringAsFixed(1)}%');

  results.add(BenchmarkResult('连续连接稳定性', durations, failures));
  print('');
}

/// 打印测试报告
void printReport(Config config) {
  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('${C.bold}${C.cyan}  性能基准测试报告${C.reset}');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('');
  print('${C.bold}测试环境:${C.reset}');
  print('  服务器: ${config.server}:${config.port}');
  print('  JID: ${config.jid}');
  print('  迭代次数: ${config.iterations}');
  print('');
  print('${C.bold}性能指标:${C.reset}');
  print('');

  for (final r in results) {
    print('  ${C.bold}${r.name}:${C.reset}');
    if (r.durations.isEmpty) {
      print('    ${C.red}无数据${C.reset}');
    } else {
      print('    平均: ${C.green}${r.avg.inMilliseconds}ms${C.reset}');
      print('    最小: ${r.min.inMilliseconds}ms');
      print('    最大: ${r.max.inMilliseconds}ms');
      final successRate =
          (r.durations.length / (r.durations.length + r.failures) * 100)
              .toStringAsFixed(1);
      final rateColor = r.failures == 0 ? C.green : C.yellow;
      print('    成功率: $rateColor$successRate%${C.reset}');
    }
    print('');
  }

  // 性能评估
  print('${C.bold}性能评估:${C.reset}');
  print('');

  final tcpResult = results.firstWhere((r) => r.name.contains('TCP'),
      orElse: () => BenchmarkResult('', [], 0));
  if (tcpResult.durations.isNotEmpty) {
    final tcpAvg = tcpResult.avg.inMilliseconds;
    final rating = tcpAvg < 50
        ? '${C.green}优秀${C.reset} (<50ms)'
        : tcpAvg < 100
            ? '${C.cyan}良好${C.reset} (50-100ms)'
            : tcpAvg < 200
                ? '${C.yellow}一般${C.reset} (100-200ms)'
                : '${C.red}较慢${C.reset} (>200ms)';
    print('  • TCP 连接: $rating');
  }

  final fullResult = results.firstWhere((r) => r.name.contains('完整'),
      orElse: () => BenchmarkResult('', [], 0));
  if (fullResult.durations.isNotEmpty) {
    final fullAvg = fullResult.avg.inMilliseconds;
    final rating = fullAvg < 500
        ? '${C.green}优秀${C.reset} (<500ms)'
        : fullAvg < 1000
            ? '${C.cyan}良好${C.reset} (500ms-1s)'
            : fullAvg < 2000
                ? '${C.yellow}一般${C.reset} (1-2s)'
                : '${C.red}较慢${C.reset} (>2s)';
    print('  • 完整连接: $rating');
  }

  final stabilityResult = results.firstWhere((r) => r.name.contains('稳定'),
      orElse: () => BenchmarkResult('', [], 0));
  if (stabilityResult.durations.isNotEmpty) {
    final successRate = stabilityResult.durations.length /
        (stabilityResult.durations.length + stabilityResult.failures) *
        100;
    final rating = successRate >= 95
        ? '${C.green}优秀${C.reset} (≥95%)'
        : successRate >= 80
            ? '${C.cyan}良好${C.reset} (80-95%)'
            : successRate >= 60
                ? '${C.yellow}一般${C.reset} (60-80%)'
                : '${C.red}较差${C.reset} (<60%)';
    print('  • 连接稳定性: $rating');
  }

  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
}
