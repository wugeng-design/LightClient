#!/usr/bin/env dart

/// 测试连接断开是否能正确处理（不会超时等待）
///
/// 测试场景：
/// 1. 使用错误的密码连接 → 应该快速返回认证失败
/// 2. 使用不存在的服务器 → 应该快速返回连接失败
///
/// 运行方式:
///   dart run tool/whixp/test_disconnect_handling.dart

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';

class C {
  static const reset = '\x1B[0m';
  static const green = '\x1B[32m';
  static const red = '\x1B[31m';
  static const cyan = '\x1B[36m';
  static const yellow = '\x1B[33m';
  static const bold = '\x1B[1m';
}

Future<void> main() async {
  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('${C.bold}${C.cyan}  连接断开处理测试${C.reset}');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('');

  // 测试 1: 错误密码（应该触发 failedAuthentication）
  await testCase(
    name: '错误密码认证失败',
    server: 'lightim.walkinlight.ai',
    port: 6222,
    jid: '1@lightim.walkinlight.ai',
    password: 'wrong_password_12345',
    expectedMaxDuration: Duration(seconds: 15), // 应该远小于 30 秒超时
  );

  print('');

  // 测试 2: 不存在的服务器（应该触发 connectionFailure 或 state=disconnected）
  await testCase(
    name: '连接不存在的服务器',
    server: 'nonexistent.server.invalid',
    port: 5222,
    jid: 'test@nonexistent.server.invalid',
    password: 'test',
    expectedMaxDuration: Duration(seconds: 10),
  );

  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('${C.green}测试完成${C.reset}');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');

  exit(0);
}

Future<void> testCase({
  required String name,
  required String server,
  required int port,
  required String jid,
  required String password,
  required Duration expectedMaxDuration,
}) async {
  print('${C.cyan}▶ 测试: $name${C.reset}');
  print('  服务器: $server:$port');
  print('  JID: $jid');
  print('');

  final sw = Stopwatch()..start();
  final completer = Completer<String>();
  final stateChanges = <String>[];

  final tempDir = Directory.systemTemp;
  final dbPath = '${tempDir.path}/whixp_test_${DateTime.now().millisecondsSinceEpoch}';

  final whixp = Whixp(
    jabberID: jid,
    password: password,
    host: server,
    port: port,
    useTLS: false,
    context: SecurityContext(withTrustedRoots: false),
    onBadCertificateCallback: (cert) => true,
    internalDatabasePath: dbPath,
    reconnectionPolicy: null,
    logger: Log(enableError: false, enableWarning: false),
  );

  // 监听 state 事件（修复后的方式）
  whixp.addEventHandler<TransportState>('state', (state) {
    final elapsed = sw.elapsedMilliseconds;
    stateChanges.add('${elapsed}ms: $state');
    print('  ${C.yellow}📡 [$elapsed ms] Transport 状态: $state${C.reset}');

    if (state == TransportState.disconnected ||
        state == TransportState.killed ||
        state == TransportState.terminated) {
      if (!completer.isCompleted) {
        completer.complete('disconnected: $state');
      }
    }
  });

  // 监听各种失败事件
  whixp.addEventHandler<String>('failedAuthentication', (reason) {
    final elapsed = sw.elapsedMilliseconds;
    print('  ${C.red}❌ [$elapsed ms] 认证失败: $reason${C.reset}');
    if (!completer.isCompleted) {
      completer.complete('failedAuthentication: $reason');
    }
  });

  whixp.addEventHandler<Object>('connectionFailure', (error) {
    final elapsed = sw.elapsedMilliseconds;
    print('  ${C.red}❌ [$elapsed ms] 连接失败: $error${C.reset}');
    if (!completer.isCompleted) {
      completer.complete('connectionFailure: $error');
    }
  });

  whixp.addEventHandler('streamNegotiated', (_) {
    final elapsed = sw.elapsedMilliseconds;
    print('  ${C.green}✓ [$elapsed ms] 连接成功（不应该发生）${C.reset}');
    if (!completer.isCompleted) {
      completer.complete('success');
    }
  });

  // 开始连接
  print('  开始连接...');
  whixp.connect();

  // 等待结果（设置 30 秒超时）
  try {
    final result = await completer.future.timeout(Duration(seconds: 30));
    sw.stop();

    print('');
    print('  ${C.bold}结果:${C.reset} $result');
    print('  ${C.bold}耗时:${C.reset} ${sw.elapsedMilliseconds}ms');

    if (sw.elapsed <= expectedMaxDuration) {
      print('  ${C.green}✓ 通过 - 在预期时间内返回${C.reset}');
    } else {
      print('  ${C.yellow}⚠ 警告 - 耗时超过预期 (${expectedMaxDuration.inSeconds}s)${C.reset}');
    }
  } on TimeoutException {
    sw.stop();
    print('');
    print('  ${C.red}✗ 失败 - 30秒超时，说明断开事件未正确处理！${C.reset}');
    print('  ${C.red}  状态变化记录: $stateChanges${C.reset}');
  } finally {
    whixp.disconnect();
    await Future.delayed(Duration(milliseconds: 500));
  }
}
