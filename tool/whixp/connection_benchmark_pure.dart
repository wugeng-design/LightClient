#!/usr/bin/env dart

/// 纯 Dart 版本的 IM 连接耗时测试
/// 不依赖 Flutter，可直接用 dart 命令运行
///
/// 使用方法:
///   # E2E 模式（推荐）- 自动登录获取 token
///   dart tool/whixp/connection_benchmark_pure.dart --e2e
///   dart tool/whixp/connection_benchmark_pure.dart --e2e --email 1@a.com --password 999999
///
///   # E2E + 对比模式（域名 vs IP）
///   dart tool/whixp/connection_benchmark_pure.dart --e2e --compare
///
///   # IP 直连（绕过 DNS）
///   dart tool/whixp/connection_benchmark_pure.dart --e2e --direct-ip
///
///   # 手动指定账号（不走业务登录，需要有效的 XMPP 账号密码）
///   dart tool/whixp/connection_benchmark_pure.dart --username user1 --password token123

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
}

// 服务器常量
class ServerConstants {
  static const String domain = 'lightim.walkinlight.ai';
  static const String directIp = '172.236.157.193';
  static const int port = 6222;
  static const String apiBaseUrl = 'https://light.walkinlight.ai';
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
  final bool compareMode;
  final bool e2eMode;
  final String email;
  final String emailPassword;

  const Config({
    required this.server,
    required this.port,
    required this.domain,
    required this.username,
    required this.password,
    this.iterations = 5,
    this.timeout = 30,
    this.compareMode = false,
    this.e2eMode = false,
    this.email = '1@a.com',
    this.emailPassword = '999999',
  });

  String get jid => '$username@$domain';

  bool get isDirectIp => server == ServerConstants.directIp;
}

// E2E 凭证缓存（避免重复登录）
class E2eCredentials {
  final String bareJid;
  final String imToken;

  E2eCredentials(this.bareJid, this.imToken);
}

E2eCredentials? _cachedCredentials;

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
  // 检查帮助
  if (args.contains('--help') || args.contains('-h')) {
    printHelp();
    exit(0);
  }

  // 对比模式
  if (args.contains('--compare')) {
    await runCompareMode(args);
    exit(0);
  }

  // 解析参数
  final config = parseArgs(args);

  await runBenchmark(config);
  exit(0);
}

void printHelp() {
  print('''
${C.bold}IM 连接性能基准测试${C.reset}

${C.bold}用法:${C.reset}
  dart tool/whixp/connection_benchmark_pure.dart [选项]

${C.bold}选项:${C.reset}
  ${C.green}--e2e${C.reset}             E2E 模式（推荐）：自动业务登录获取 token
  --email <email>   业务登录邮箱 (默认: 1@a.com)
  --password <pwd>  业务登录密码 (默认: 999999)
  --direct-ip       使用 IP 直连 (${ServerConstants.directIp})，绕过 DNS
  --compare         对比模式：先测域名，再测 IP 直连
  --server <host>   自定义 XMPP 服务器地址
  --port <port>     自定义端口 (默认: ${ServerConstants.port})
  --iterations <n>  迭代次数 (默认: 5)
  --timeout <s>     超时秒数 (默认: 30)
  --help, -h        显示帮助

${C.bold}示例:${C.reset}
  # E2E 模式（推荐）
  dart tool/whixp/connection_benchmark_pure.dart --e2e

  # E2E + 对比测试（域名 vs IP）
  dart tool/whixp/connection_benchmark_pure.dart --e2e --compare

  # E2E + IP 直连
  dart tool/whixp/connection_benchmark_pure.dart --e2e --direct-ip

  # 自定义账号
  dart tool/whixp/connection_benchmark_pure.dart --e2e --email test@a.com --password 123456

${C.bold}服务器信息:${C.reset}
  API:  ${ServerConstants.apiBaseUrl}
  XMPP: ${ServerConstants.domain}
  IP:   ${ServerConstants.directIp}
  端口: ${ServerConstants.port}
''');
}

Future<void> runBenchmark(Config config) async {
  // E2E 模式：先获取凭证
  String jid = config.jid;
  String password = config.password;

  if (config.e2eMode) {
    try {
      final credentials = await getE2eCredentials(config.email, config.emailPassword);
      jid = credentials.bareJid;
      password = credentials.imToken;
    } catch (e) {
      print('${C.red}E2E 登录失败: $e${C.reset}');
      return;
    }
  }

  // 创建实际使用的配置
  final effectiveConfig = Config(
    server: config.server,
    port: config.port,
    domain: config.domain,
    username: jid.split('@').first,
    password: password,
    iterations: config.iterations,
    timeout: config.timeout,
    e2eMode: config.e2eMode,
    email: config.email,
    emailPassword: config.emailPassword,
  );

  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('${C.bold}${C.cyan}  IM 连接性能基准测试${C.reset}');
  if (config.e2eMode) {
    print('${C.bold}${C.green}  [E2E 模式 - 自动获取凭证]${C.reset}');
  }
  if (config.isDirectIp) {
    print('${C.bold}${C.yellow}  [IP 直连模式 - 绕过 DNS]${C.reset}');
  }
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('');
  print('${C.bold}测试配置:${C.reset}');
  print('  服务器: ${config.server}:${config.port}');
  print('  JID: $jid');
  print('  迭代次数: ${config.iterations}');
  print('  超时: ${config.timeout}s');
  print('');
  print('─────────────────────────────────────────────────────────────');
  print('');

  // 测试 0: DNS 解析（仅域名模式）
  if (!config.isDirectIp) {
    await benchmarkDns(effectiveConfig);
    await Future.delayed(Duration(seconds: 1));
  }

  // 测试 1: TCP 连接
  await benchmarkTcp(effectiveConfig);
  await Future.delayed(Duration(seconds: 1));

  // 测试 2: 完整连接（TCP + TLS + 认证）
  await benchmarkFullConnection(effectiveConfig);
  await Future.delayed(Duration(seconds: 1));

  // 测试 3: 连续连接稳定性
  await benchmarkRepeatedConnections(effectiveConfig);

  // 打印报告
  printReport(effectiveConfig);
}

Future<void> runCompareMode(List<String> args) async {
  // 检查 E2E 模式
  final e2eMode = args.contains('--e2e');
  String email = '1@a.com';
  String emailPassword = '999999';
  String username = '1';
  String password = '999999';

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--email' && i + 1 < args.length) {
      email = args[i + 1];
    } else if (args[i] == '--password' && i + 1 < args.length) {
      emailPassword = args[i + 1];
    }
  }

  print('');
  print('${C.bold}${C.cyan}══════════════════════════════════════════════════════════════${C.reset}');
  print('${C.bold}${C.cyan}  域名 vs IP 直连 对比测试${C.reset}');
  if (e2eMode) {
    print('${C.bold}${C.green}  [E2E 模式 - 自动获取凭证]${C.reset}');
  }
  print('${C.bold}${C.cyan}══════════════════════════════════════════════════════════════${C.reset}');
  print('');

  // E2E 模式：先获取凭证
  if (e2eMode) {
    try {
      final credentials = await getE2eCredentials(email, emailPassword);
      username = credentials.bareJid.split('@').first;
      password = credentials.imToken;
    } catch (e) {
      print('${C.red}E2E 登录失败: $e${C.reset}');
      return;
    }
  }

  // 获取基础参数
  int iterations = 3;
  int timeout = 30;
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--iterations' && i + 1 < args.length) {
      iterations = int.parse(args[i + 1]);
    } else if (args[i] == '--timeout' && i + 1 < args.length) {
      timeout = int.parse(args[i + 1]);
    }
  }

  // 保存原始结果
  final domainResults = <BenchmarkResult>[];
  final ipResults = <BenchmarkResult>[];

  // 测试 1: 域名连接
  print('${C.bold}▶ 阶段 1: 域名连接测试 (${ServerConstants.domain})${C.reset}');
  print('');
  results.clear();
  final domainConfig = Config(
    server: ServerConstants.domain,
    port: ServerConstants.port,
    domain: ServerConstants.domain,
    username: username,
    password: password,
    iterations: iterations,
    timeout: timeout,
    e2eMode: e2eMode,
  );
  await benchmarkDns(domainConfig);
  await benchmarkTcp(domainConfig);
  await benchmarkFullConnection(domainConfig);
  domainResults.addAll(results);

  print('');
  print('${C.bold}─────────────────────────────────────────────────────────────${C.reset}');
  print('');

  // 测试 2: IP 直连
  print('${C.bold}▶ 阶段 2: IP 直连测试 (${ServerConstants.directIp})${C.reset}');
  print('');
  results.clear();
  final ipConfig = Config(
    server: ServerConstants.directIp,
    port: ServerConstants.port,
    domain: ServerConstants.domain,
    username: username,
    password: password,
    iterations: iterations,
    timeout: timeout,
    e2eMode: e2eMode,
  );
  await benchmarkTcp(ipConfig);
  await benchmarkFullConnection(ipConfig);
  ipResults.addAll(results);

  // 打印对比报告
  printCompareReport(domainConfig, ipConfig, domainResults, ipResults);
}

void printCompareReport(
  Config domainConfig,
  Config ipConfig,
  List<BenchmarkResult> domainResults,
  List<BenchmarkResult> ipResults,
) {
  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('${C.bold}${C.cyan}  对比测试报告${C.reset}');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('');

  // DNS 解析
  final dnsResult = domainResults.firstWhere(
    (r) => r.name.contains('DNS'),
    orElse: () => BenchmarkResult('DNS', [], 0),
  );
  if (dnsResult.durations.isNotEmpty) {
    print('${C.bold}DNS 解析:${C.reset}');
    print('  平均耗时: ${C.yellow}${dnsResult.avg.inMilliseconds}ms${C.reset}');
    print('  失败次数: ${dnsResult.failures}');
    print('');
  }

  // TCP 对比
  final domainTcp = domainResults.firstWhere(
    (r) => r.name.contains('TCP'),
    orElse: () => BenchmarkResult('TCP', [], 0),
  );
  final ipTcp = ipResults.firstWhere(
    (r) => r.name.contains('TCP'),
    orElse: () => BenchmarkResult('TCP', [], 0),
  );

  print('${C.bold}TCP 连接对比:${C.reset}');
  print('  ┌───────────────┬─────────────┬─────────────┐');
  print('  │               │   域名连接   │   IP 直连   │');
  print('  ├───────────────┼─────────────┼─────────────┤');
  _printCompareRow('平均', domainTcp.avg.inMilliseconds, ipTcp.avg.inMilliseconds);
  _printCompareRow('成功率', _successRate(domainTcp), _successRate(ipTcp), isPercent: true);
  print('  └───────────────┴─────────────┴─────────────┘');
  print('');

  // 完整连接对比
  final domainFull = domainResults.firstWhere(
    (r) => r.name.contains('完整'),
    orElse: () => BenchmarkResult('完整', [], 0),
  );
  final ipFull = ipResults.firstWhere(
    (r) => r.name.contains('完整'),
    orElse: () => BenchmarkResult('完整', [], 0),
  );

  print('${C.bold}完整连接对比 (TCP+TLS+Auth):${C.reset}');
  print('  ┌───────────────┬─────────────┬─────────────┐');
  print('  │               │   域名连接   │   IP 直连   │');
  print('  ├───────────────┼─────────────┼─────────────┤');
  _printCompareRow('平均', domainFull.avg.inMilliseconds, ipFull.avg.inMilliseconds);
  _printCompareRow('成功率', _successRate(domainFull), _successRate(ipFull), isPercent: true);
  print('  └───────────────┴─────────────┴─────────────┘');
  print('');

  // 结论
  print('${C.bold}诊断结论:${C.reset}');
  final domainFailRate = domainTcp.failures + domainFull.failures;
  final ipFailRate = ipTcp.failures + ipFull.failures;

  if (domainFailRate > 0 && ipFailRate == 0) {
    print('  ${C.red}⚠ 域名连接有失败，IP 直连正常${C.reset}');
    print('  ${C.yellow}→ 可能是 DNS 污染问题，建议使用 IP 直连${C.reset}');
  } else if (domainFailRate == 0 && ipFailRate == 0) {
    final domainAvg = domainFull.avg.inMilliseconds;
    final ipAvg = ipFull.avg.inMilliseconds;
    final diff = domainAvg - ipAvg;
    if (diff > 500) {
      print('  ${C.yellow}⚠ 域名连接比 IP 慢 ${diff}ms${C.reset}');
      print('  ${C.yellow}→ DNS 解析可能有延迟，考虑 IP 直连${C.reset}');
    } else {
      print('  ${C.green}✓ 域名和 IP 连接都正常${C.reset}');
    }
  } else if (domainFailRate > 0 && ipFailRate > 0) {
    print('  ${C.red}✗ 域名和 IP 连接都有失败${C.reset}');
    print('  ${C.yellow}→ 可能是网络或服务器问题${C.reset}');
  }

  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
}

void _printCompareRow(String label, num domain, num ip, {bool isPercent = false}) {
  final domainStr = isPercent ? '${domain.toStringAsFixed(1)}%' : '${domain}ms';
  final ipStr = isPercent ? '${ip.toStringAsFixed(1)}%' : '${ip}ms';

  String domainColor = C.reset;
  String ipColor = C.reset;

  if (!isPercent) {
    // 比较耗时，越小越好
    if (domain < ip) {
      domainColor = C.green;
      ipColor = C.yellow;
    } else if (ip < domain) {
      ipColor = C.green;
      domainColor = C.yellow;
    }
  } else {
    // 比较成功率，越大越好
    if (domain > ip) {
      domainColor = C.green;
      ipColor = C.yellow;
    } else if (ip > domain) {
      ipColor = C.green;
      domainColor = C.yellow;
    }
  }

  print('  │ ${label.padRight(13)} │ $domainColor${domainStr.padLeft(9)}${C.reset}   │ $ipColor${ipStr.padLeft(9)}${C.reset}   │');
}

double _successRate(BenchmarkResult r) {
  if (r.durations.isEmpty && r.failures == 0) return 0;
  return r.durations.length / (r.durations.length + r.failures) * 100;
}

Config parseArgs(List<String> args) {
  String server = ServerConstants.domain;
  int port = ServerConstants.port;
  String domain = ServerConstants.domain;
  String username = '1';
  String password = '999999';
  int iterations = 5;
  int timeout = 30;
  bool e2eMode = args.contains('--e2e');
  String email = '1@a.com';
  String emailPassword = '999999';

  // 检查 --direct-ip 参数
  if (args.contains('--direct-ip')) {
    server = ServerConstants.directIp;
  }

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
      case '--email':
        if (i + 1 < args.length) email = args[++i];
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
    e2eMode: e2eMode,
    email: email,
    emailPassword: emailPassword,
  );
}

/// 测试 DNS 解析时间
Future<void> benchmarkDns(Config config) async {
  print('${C.blue}📊 测试 0: DNS 解析时间${C.reset}');
  print('   解析域名 ${config.server} 的 IP 地址');
  print('');

  final durations = <Duration>[];
  var failures = 0;

  for (var i = 0; i < config.iterations; i++) {
    stdout.write('   第 ${i + 1}/${config.iterations} 次: ');

    try {
      final sw = Stopwatch()..start();

      final addresses = await InternetAddress.lookup(config.server)
          .timeout(Duration(seconds: config.timeout));

      sw.stop();
      durations.add(sw.elapsed);

      final ip = addresses.isNotEmpty ? addresses.first.address : '无';
      print('${C.green}${sw.elapsedMilliseconds}ms${C.reset} → $ip');
    } catch (e) {
      failures++;
      print('${C.red}失败 - $e${C.reset}');
    }

    await Future.delayed(Duration(milliseconds: 300));
  }

  results.add(BenchmarkResult('DNS 解析', durations, failures));
  print('');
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

  // DNS 评估
  final dnsResult = results.firstWhere((r) => r.name.contains('DNS'),
      orElse: () => BenchmarkResult('', [], 0));
  if (dnsResult.durations.isNotEmpty) {
    final dnsAvg = dnsResult.avg.inMilliseconds;
    final rating = dnsAvg < 50
        ? '${C.green}优秀${C.reset} (<50ms)'
        : dnsAvg < 200
            ? '${C.cyan}良好${C.reset} (50-200ms)'
            : dnsAvg < 1000
                ? '${C.yellow}一般${C.reset} (200ms-1s)'
                : '${C.red}较慢/可能被污染${C.reset} (>1s)';
    print('  • DNS 解析: $rating');
    if (dnsResult.failures > 0) {
      print('    ${C.red}⚠ DNS 解析有 ${dnsResult.failures} 次失败，可能被污染${C.reset}');
    }
  }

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

// =============================================================================
// E2E 模式：业务登录 + 获取 IM Token
// =============================================================================

/// 获取 E2E 凭证（业务登录 + IM Token）
Future<E2eCredentials> getE2eCredentials(String email, String password) async {
  // 使用缓存
  if (_cachedCredentials != null) {
    return _cachedCredentials!;
  }

  print('${C.blue}📊 E2E: 获取登录凭证${C.reset}');
  print('');

  // 1. 业务登录
  stdout.write('   业务登录: ');
  final loginSw = Stopwatch()..start();
  final loginResult = await _businessLogin(email, password);
  loginSw.stop();
  print('${C.green}${loginSw.elapsedMilliseconds}ms${C.reset}');

  final accessToken = loginResult['accessToken']!;
  final bareJid = loginResult['bareJid']!;
  print('   账号: $bareJid');

  // 2. 获取 IM Token
  stdout.write('   获取 IM Token: ');
  final tokenSw = Stopwatch()..start();
  final imToken = await _getImToken(accessToken);
  tokenSw.stop();
  print('${C.green}${tokenSw.elapsedMilliseconds}ms${C.reset}');
  print('');

  _cachedCredentials = E2eCredentials(bareJid, imToken);
  return _cachedCredentials!;
}

/// 业务登录
Future<Map<String, String>> _businessLogin(String email, String password) async {
  final client = HttpClient()
    ..badCertificateCallback = (cert, host, port) => true;

  final uri = Uri.parse('${ServerConstants.apiBaseUrl}/api/v1/auth/login');
  final request = await client.postUrl(uri);
  request.headers.set('Content-Type', 'application/json');
  request.write(jsonEncode({'email': email, 'password': password}));

  final response = await request.close();
  final body = await response.transform(utf8.decoder).join();

  if (response.statusCode != 200) {
    throw Exception('HTTP ${response.statusCode}: $body');
  }

  final json = jsonDecode(body) as Map<String, dynamic>;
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
Future<String> _getImToken(String accessToken) async {
  final client = HttpClient()
    ..badCertificateCallback = (cert, host, port) => true;

  final uri = Uri.parse('${ServerConstants.apiBaseUrl}/api/v1/auth/im-token');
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
