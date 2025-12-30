#!/usr/bin/env dart
/// 连接 - 断开连接测试
///
/// 测试内容：
/// 1. 正常断开连接
/// 2. 断开后状态验证

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_disconnect.dart', '测试XMPP断开连接');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('连接 - 断开连接');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('正常断开连接', () async {
    log('连接到服务器...');
    final client = await connectSender(config);
    logSuccess('已连接');

    var disconnectReceived = false;
    // 正确：监听 state 事件，检查 disconnected 状态
    client.addEventHandler<TransportState>('state', (state) {
      if (state == TransportState.disconnected ||
          state == TransportState.killed) {
        log('收到断开连接事件: $state');
        disconnectReceived = true;
      }
    });

    log('断开连接...');
    await client.disconnect();
    await Future.delayed(const Duration(seconds: 1));

    if (disconnectReceived) {
      logSuccess('断开连接事件已触发');
    } else {
      logWarning('未收到断开连接事件');
    }

    logSuccess('断开连接完成');
  });

  await runner.runTest('重复断开连接', () async {
    log('连接到服务器...');
    final client = await connectSender(config);

    log('第一次断开...');
    await client.disconnect();
    await Future.delayed(const Duration(milliseconds: 500));

    log('第二次断开（应该安全处理）...');
    try {
      await client.disconnect();
      logSuccess('重复断开被安全处理');
    } catch (e) {
      logWarning('重复断开抛出异常: $e');
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
