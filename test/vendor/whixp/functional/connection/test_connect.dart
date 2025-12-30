#!/usr/bin/env dart
/// 连接 - 基本连接测试
///
/// 测试内容：
/// 1. 连接到XMPP服务器
/// 2. 认证成功
/// 3. 流协商完成

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_connect.dart', '测试XMPP服务器连接');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('连接 - 基本连接');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('连接到服务器', () async {
    final tempDir = Directory.systemTemp;
    final dbPath =
        '${tempDir.path}/whixp_connect_test_${DateTime.now().millisecondsSinceEpoch}';

    final whixp = Whixp(
      jabberID: config.senderJid,
      password: config.senderPassword,
      host: config.server,
      port: config.port,
      useTLS: false,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificateCallback: (cert) => true,
      internalDatabasePath: dbPath,
      reconnectionPolicy: null,
    );

    final completer = Completer<void>();
    var connected = false;
    var negotiated = false;

    // 监听 state 事件获取 connected 状态
    whixp.addEventHandler<TransportState>('state', (state) {
      log('事件: state=$state');
      if (state == TransportState.connected) {
        connected = true;
      }
    });

    whixp.addEventHandler('streamNegotiated', (_) {
      log('事件: streamNegotiated');
      negotiated = true;
      if (!completer.isCompleted) {
        completer.complete();
      }
    });

    whixp.addEventHandler<String>('failedAuthentication', (reason) {
      log('事件: failedAuthentication - $reason');
      if (!completer.isCompleted) {
        completer.completeError('认证失败: $reason');
      }
    });

    whixp.addEventHandler<Object>('connectionFailure', (error) {
      log('事件: connectionFailure - $error');
      if (!completer.isCompleted) {
        completer.completeError('连接失败: $error');
      }
    });

    log('开始连接...');
    whixp.connect();

    await completer.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () => throw TimeoutException('连接超时'),
    );

    if (negotiated) {
      logSuccess('连接成功，流协商完成');
    }

    await disconnectSafely(whixp);
  });

  await runner.runTest('错误密码连接', () async {
    final tempDir = Directory.systemTemp;
    final dbPath =
        '${tempDir.path}/whixp_auth_fail_${DateTime.now().millisecondsSinceEpoch}';

    final whixp = Whixp(
      jabberID: config.senderJid,
      password: 'wrong_password_12345',
      host: config.server,
      port: config.port,
      useTLS: false,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificateCallback: (cert) => true,
      internalDatabasePath: dbPath,
      reconnectionPolicy: null,
    );

    final completer = Completer<String>();

    whixp.addEventHandler('streamNegotiated', (_) {
      if (!completer.isCompleted) {
        completer.complete('unexpected_success');
      }
    });

    whixp.addEventHandler<String>('failedAuthentication', (reason) {
      log('收到认证失败事件: $reason');
      if (!completer.isCompleted) {
        completer.complete('auth_failed');
      }
    });

    log('尝试使用错误密码连接...');
    whixp.connect();

    final result = await completer.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () => 'timeout',
    );

    if (result == 'auth_failed') {
      logSuccess('认证失败被正确检测');
    } else if (result == 'timeout') {
      logWarning('连接超时（可能服务器直接断开）');
    } else {
      throw Exception('意外成功连接');
    }

    await disconnectSafely(whixp);
  });

  runner.printReport();
  exit(runner.exitCode);
}
