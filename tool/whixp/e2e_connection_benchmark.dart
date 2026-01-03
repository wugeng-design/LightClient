#!/usr/bin/env dart

/// 端到端 IM 连接耗时测试 (XMPP over TCP)
///
/// 测试完整流程：
/// 1. 业务登录 → 获取 accessToken + bareJid
/// 2. 获取 IM Token
/// 3. XMPP 连接 + 认证 (TCP with STARTTLS)
///
/// 环境配置：
/// ┌──────────┬─────────────────────────┬───────────────────────┬──────┐
/// │ 环境     │ API                     │ XMPP                  │ 端口 │
/// ├──────────┼─────────────────────────┼───────────────────────┼──────┤
/// │ dev      │ 114.55.60.47:7799       │ 114.55.60.47          │ 5222 │
/// │ staging  │ 114.55.60.47:9933       │ 114.55.60.47          │ 6222 │
/// │ prod     │ light.walkinlight.ai    │ lightim.walkinlight.ai│ 6222 │
/// └──────────┴─────────────────────────┴───────────────────────┴──────┘
///
/// 使用方法:
///   # 正式环境（默认）
///   dart run tool/whixp/e2e_connection_benchmark.dart
///
///   # 指定环境
///   dart run tool/whixp/e2e_connection_benchmark.dart --env=dev
///   dart run tool/whixp/e2e_connection_benchmark.dart --env=staging
///   dart run tool/whixp/e2e_connection_benchmark.dart --env=prod
///
///   # 自定义参数
///   dart run tool/whixp/e2e_connection_benchmark.dart --email 1@a.com --password 999999 --iterations 5

import 'dart:async';
import 'dart:convert';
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
  static const dim = '\x1B[2m';
}

// 测试配置
class Config {
  final String apiBaseUrl;
  final String xmppServer;
  final int xmppPort;
  final String email;
  final String password;
  final int iterations;
  final bool stripTokenPrefix; // true = 去掉 token_ 前缀（预发环境）
  final bool usePasswordAsToken; // true = 跳过 IM Token，直接用密码登录 XMPP（staging 环境）

  const Config({
    required this.apiBaseUrl,
    required this.xmppServer,
    required this.xmppPort,
    required this.email,
    required this.password,
    this.iterations = 3,
    this.stripTokenPrefix = false,
    this.usePasswordAsToken = false,
  });
}

// 耗时记录
class TimingResult {
  final String phase;
  final Duration duration;
  final bool success;
  final String? error;

  TimingResult(this.phase, this.duration, {this.success = true, this.error});
}

// 单次测试结果
class TestRun {
  final List<TimingResult> timings;
  final Duration totalDuration;
  final bool success;

  TestRun(this.timings, this.totalDuration, this.success);
}

Future<void> main(List<String> args) async {
  final config = parseArgs(args);

  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('${C.bold}${C.cyan}  IM 端到端连接耗时测试${C.reset}');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('');
  print('${C.bold}测试配置:${C.reset}');
  print('  API: ${config.apiBaseUrl}');
  print('  XMPP: ${config.xmppServer}:${config.xmppPort}');
  print('  账号: ${config.email}');
  print('  迭代: ${config.iterations} 次');
  print('');
  print('${C.bold}测试流程:${C.reset}');
  print('  1. 业务登录 → accessToken + bareJid');
  if (config.usePasswordAsToken) {
    print('  2. ${C.yellow}跳过 IM Token${C.reset} (使用密码直接认证)');
  } else {
    print('  2. 获取 IM Token');
  }
  print('  3. TCP 连接');
  print('  4. TLS 握手');
  print('  5. SASL 认证');
  print('  6. 流协商完成');
  print('');
  print('─────────────────────────────────────────────────────────────');
  print('');

  final runs = <TestRun>[];

  for (var i = 0; i < config.iterations; i++) {
    print('${C.blue}▶ 第 ${i + 1}/${config.iterations} 次测试${C.reset}');
    print('');

    final run = await runFullTest(config, i);
    runs.add(run);

    // 打印本次结果
    for (final t in run.timings) {
      final status = t.success ? '${C.green}✓${C.reset}' : '${C.red}✗${C.reset}';
      final duration = '${t.duration.inMilliseconds}ms'.padLeft(8);
      print('  $status ${t.phase.padRight(20)} $duration');
      if (t.error != null) {
        print('    ${C.dim}${t.error}${C.reset}');
      }
    }

    final totalStatus = run.success ? '${C.green}成功${C.reset}' : '${C.red}失败${C.reset}';
    print('  ─────────────────────────────────');
    print('  总计: ${run.totalDuration.inMilliseconds}ms  $totalStatus');
    print('');

    if (i < config.iterations - 1) {
      await Future.delayed(Duration(seconds: 2));
    }
  }

  // 打印汇总报告
  printSummary(config, runs);

  exit(runs.every((r) => r.success) ? 0 : 1);
}

// ═══════════════════════════════════════════════════════════════════════════
// 环境配置 - 与 EnvironmentConfig 保持同步
// ═══════════════════════════════════════════════════════════════════════════

/// 开发环境 (dev)
const _devApi = 'https://114.55.60.47:7799';
const _devXmpp = '114.55.60.47';
const _devTcpPort = 5222;
const _devWsPort = 5280;
const _devWssPort = 5443;

/// 预发环境 (staging)
const _stagingApi = 'https://114.55.60.47:9933';
const _stagingXmpp = '114.55.60.47';
const _stagingTcpPort = 6222;
const _stagingWsPort = 6280;
const _stagingWssPort = 6443;

/// 正式环境 (prod)
const _prodApi = 'https://light.walkinlight.ai';
const _prodXmpp = 'lightim.walkinlight.ai';
const _prodTcpPort = 6222;
const _prodWsPort = 6280;
const _prodWssPort = 6443;

/// 新的 WSS 地址 (通过 nginx 反向代理)
const _prodWssProxyUrl = 'wss://light.walkinlight.ai/im/ws';

Config parseArgs(List<String> args) {
  // 默认使用 prod 环境
  String apiBaseUrl = _prodApi;
  String xmppServer = _prodXmpp;
  int xmppPort = _prodTcpPort;
  String email = '1@a.com';
  String password = '999999';
  int iterations = 3;
  bool stripTokenPrefix = false;
  bool usePasswordAsToken = false;

  // 环境选择 --env=dev|staging|prod
  for (var i = 0; i < args.length; i++) {
    if (args[i].startsWith('--env=')) {
      final env = args[i].substring(6).toLowerCase();
      switch (env) {
        case 'dev':
        case 'development':
          apiBaseUrl = _devApi;
          xmppServer = _devXmpp;
          xmppPort = _devTcpPort;
          stripTokenPrefix = true; // dev 环境去掉 token_ 前缀
          usePasswordAsToken = true; // dev 环境直接用密码
          break;
        case 'staging':
        case 'stage':
        case 'pre':
          apiBaseUrl = _stagingApi;
          xmppServer = _stagingXmpp;
          xmppPort = _stagingTcpPort;
          stripTokenPrefix = false;
          usePasswordAsToken = true; // staging 环境直接用密码（IM Token 未支持）
          break;
        case 'prod':
        case 'production':
          apiBaseUrl = _prodApi;
          xmppServer = _prodXmpp;
          xmppPort = _prodTcpPort;
          stripTokenPrefix = false;
          usePasswordAsToken = false; // prod 环境使用 IM Token
          break;
      }
    }
  }

  // 兼容旧的 --staging 参数
  if (args.contains('--staging')) {
    apiBaseUrl = _stagingApi;
    xmppServer = _stagingXmpp;
    xmppPort = _stagingTcpPort;
    stripTokenPrefix = false;
    usePasswordAsToken = true;
  }

  // 兼容旧的 --dev 参数
  if (args.contains('--dev')) {
    apiBaseUrl = _devApi;
    xmppServer = _devXmpp;
    xmppPort = _devTcpPort;
    stripTokenPrefix = true;
    usePasswordAsToken = true;
  }

  // 检查 --strip-token-prefix（强制去掉前缀）
  if (args.contains('--strip-token-prefix')) {
    stripTokenPrefix = true;
  }

  // 检查 --use-password-as-token（强制使用密码作为 token）
  if (args.contains('--use-password-as-token')) {
    usePasswordAsToken = true;
  }

  // 检查 --use-im-token（强制使用 IM Token，覆盖环境默认）
  if (args.contains('--use-im-token')) {
    usePasswordAsToken = false;
  }

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--api':
        if (i + 1 < args.length) apiBaseUrl = args[++i];
        break;
      case '--xmpp':
        if (i + 1 < args.length) xmppServer = args[++i];
        break;
      case '--port':
        if (i + 1 < args.length) xmppPort = int.parse(args[++i]);
        break;
      case '--email':
        if (i + 1 < args.length) email = args[++i];
        break;
      case '--password':
        if (i + 1 < args.length) password = args[++i];
        break;
      case '--iterations':
        if (i + 1 < args.length) iterations = int.parse(args[++i]);
        break;
    }
  }

  return Config(
    apiBaseUrl: apiBaseUrl,
    xmppServer: xmppServer,
    xmppPort: xmppPort,
    email: email,
    password: password,
    iterations: iterations,
    stripTokenPrefix: stripTokenPrefix,
    usePasswordAsToken: usePasswordAsToken,
  );
}

Future<TestRun> runFullTest(Config config, int runIndex) async {
  final timings = <TimingResult>[];
  final totalSw = Stopwatch()..start();

  String? accessToken;
  String? bareJid;
  String? imToken;

  // Phase 1: 业务登录
  final loginSw = Stopwatch()..start();
  try {
    final result = await businessLogin(config.apiBaseUrl, config.email, config.password);
    loginSw.stop();
    accessToken = result['accessToken'];
    bareJid = result['bareJid'];
    timings.add(TimingResult('业务登录', loginSw.elapsed));
  } catch (e) {
    loginSw.stop();
    timings.add(TimingResult('业务登录', loginSw.elapsed, success: false, error: e.toString()));
    totalSw.stop();
    return TestRun(timings, totalSw.elapsed, false);
  }

  // Phase 2: 获取 IM Token (或直接使用密码)
  if (config.usePasswordAsToken) {
    // staging/dev 环境：直接使用密码作为 XMPP 认证凭据
    imToken = config.password;
    timings.add(TimingResult('跳过 IM Token', Duration.zero));
  } else {
    // prod 环境：正常获取 IM Token
    final imTokenSw = Stopwatch()..start();
    try {
      imToken = await getImToken(config.apiBaseUrl, accessToken!);
      // 预发环境：去掉 token_ 前缀
      if (config.stripTokenPrefix && imToken!.startsWith('token_')) {
        imToken = imToken.substring(6); // 去掉 "token_"
      }
      imTokenSw.stop();
      timings.add(TimingResult('获取 IM Token', imTokenSw.elapsed));
    } catch (e) {
      imTokenSw.stop();
      timings.add(TimingResult('获取 IM Token', imTokenSw.elapsed, success: false, error: e.toString()));
      totalSw.stop();
      return TestRun(timings, totalSw.elapsed, false);
    }
  }

  // Phase 3: XMPP 连接
  final xmppSw = Stopwatch()..start();
  try {
    await connectXmpp(config.xmppServer, config.xmppPort, bareJid!, imToken!, runIndex);
    xmppSw.stop();
    timings.add(TimingResult('XMPP 连接+认证', xmppSw.elapsed));
  } catch (e) {
    xmppSw.stop();
    timings.add(TimingResult('XMPP 连接+认证', xmppSw.elapsed, success: false, error: e.toString()));
    totalSw.stop();
    return TestRun(timings, totalSw.elapsed, false);
  }

  totalSw.stop();
  return TestRun(timings, totalSw.elapsed, true);
}

/// 业务登录
Future<Map<String, String>> businessLogin(String apiBaseUrl, String email, String password) async {
  final client = HttpClient()
    ..badCertificateCallback = (cert, host, port) => true;

  final uri = Uri.parse('$apiBaseUrl/api/v1/auth/login');
  final request = await client.postUrl(uri);
  request.headers.set('Content-Type', 'application/json');
  request.write(jsonEncode({'email': email, 'password': password}));

  final response = await request.close();
  final body = await response.transform(utf8.decoder).join();

  if (response.statusCode != 200) {
    throw Exception('HTTP ${response.statusCode}: $body');
  }

  final json = jsonDecode(body) as Map<String, dynamic>;

  // 解析 API 响应
  if (json['code'] != 0 && json['code'] != 200) {
    throw Exception(json['msg'] ?? 'Login failed');
  }

  final data = json['data'] as Map<String, dynamic>;
  final user = data['user'] as Map<String, dynamic>;

  return {
    'accessToken': data['accessToken'] as String,
    'bareJid': user['bareJid'] as String,
  };
}

/// 获取 IM Token
Future<String> getImToken(String apiBaseUrl, String accessToken) async {
  final client = HttpClient()
    ..badCertificateCallback = (cert, host, port) => true;

  final uri = Uri.parse('$apiBaseUrl/api/v1/auth/im-token');
  final request = await client.postUrl(uri);
  request.headers.set('Content-Type', 'application/json');
  request.headers.set('Authorization', 'Bearer $accessToken');

  final response = await request.close();
  final body = await response.transform(utf8.decoder).join();

  if (response.statusCode != 200) {
    throw Exception('HTTP ${response.statusCode}: $body');
  }

  final json = jsonDecode(body) as Map<String, dynamic>;

  if (json['code'] != 0 && json['code'] != 200) {
    throw Exception(json['msg'] ?? 'Get IM token failed');
  }

  final data = json['data'] as Map<String, dynamic>;
  return data['token'] as String;
}

/// XMPP 连接
Future<void> connectXmpp(String server, int port, String bareJid, String imToken, int runIndex) async {
  final tempDir = Directory.systemTemp;
  final dbPath = '${tempDir.path}/whixp_e2e_${DateTime.now().millisecondsSinceEpoch}_$runIndex';

  final whixp = Whixp(
    jabberID: bareJid,
    password: imToken,
    host: server,
    port: port,
    useTLS: false,
    context: SecurityContext(withTrustedRoots: false),
    onBadCertificateCallback: (cert) => true,
    internalDatabasePath: dbPath,
    reconnectionPolicy: null,
    logger: Log(enableError: false, enableWarning: false), // 静默日志
  );

  final completer = Completer<void>();

  whixp.addEventHandler('streamNegotiated', (_) {
    if (!completer.isCompleted) {
      completer.complete();
    }
  });

  // 正确的事件名：failedAuthentication（不是 authFailed）
  whixp.addEventHandler<String>('failedAuthentication', (reason) {
    if (!completer.isCompleted) {
      completer.completeError('XMPP 认证失败: $reason');
    }
  });

  // 正确的事件名：connectionFailure（不是 failed）
  whixp.addEventHandler<Object>('connectionFailure', (error) {
    if (!completer.isCompleted) {
      completer.completeError('XMPP 连接失败: $error');
    }
  });

  whixp.connect();

  try {
    await completer.future.timeout(Duration(seconds: 30));
  } finally {
    // 安全断开连接 - 处理连接超时后 socket 未初始化的情况
    try {
      whixp.disconnect();
    } on LateInitializationError {
      // 连接超时时 socket 可能未初始化，忽略此错误
    } catch (e) {
      // 忽略其他 disconnect 错误 (如已断开)
    }
  }
}

void printSummary(Config config, List<TestRun> runs) {
  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('${C.bold}${C.cyan}  测试报告${C.reset}');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('');

  final successRuns = runs.where((r) => r.success).toList();
  final successRate = (successRuns.length / runs.length * 100).toStringAsFixed(0);

  print('${C.bold}成功率:${C.reset} $successRate% (${successRuns.length}/${runs.length})');
  print('');

  if (successRuns.isEmpty) {
    print('${C.red}所有测试都失败了${C.reset}');
    return;
  }

  // 计算各阶段平均耗时
  final phaseStats = <String, List<int>>{};

  for (final run in successRuns) {
    for (final t in run.timings) {
      phaseStats.putIfAbsent(t.phase, () => []);
      phaseStats[t.phase]!.add(t.duration.inMilliseconds);
    }
  }

  print('${C.bold}各阶段平均耗时:${C.reset}');
  print('');

  var totalAvg = 0;
  for (final entry in phaseStats.entries) {
    final avg = entry.value.reduce((a, b) => a + b) ~/ entry.value.length;
    final min = entry.value.reduce((a, b) => a < b ? a : b);
    final max = entry.value.reduce((a, b) => a > b ? a : b);
    totalAvg += avg;

    print('  ${entry.key.padRight(20)} 平均: ${C.green}${avg}ms${C.reset}  (${min}ms ~ ${max}ms)');
  }

  print('  ─────────────────────────────────────────');
  print('  ${'总计'.padRight(20)} 平均: ${C.green}${totalAvg}ms${C.reset}');
  print('');

  // 性能评估
  print('${C.bold}性能评估:${C.reset}');
  print('');

  if (totalAvg < 1000) {
    print('  ${C.green}优秀${C.reset} - 端到端连接 < 1秒');
  } else if (totalAvg < 2000) {
    print('  ${C.cyan}良好${C.reset} - 端到端连接 1-2秒');
  } else if (totalAvg < 3000) {
    print('  ${C.yellow}一般${C.reset} - 端到端连接 2-3秒');
  } else {
    print('  ${C.red}较慢${C.reset} - 端到端连接 > 3秒');
  }

  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
}
