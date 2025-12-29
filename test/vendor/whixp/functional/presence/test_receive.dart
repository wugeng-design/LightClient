#!/usr/bin/env dart
/// 在线状态 - 接收状态测试
///
/// 使用双进程方案解决 whixp Transport 单例问题
///
/// 测试内容：
/// 1. 接收联系人在线状态变化
/// 2. 解析状态信息

import 'dart:io';
import '../_shared/test_utils.dart';
import '../_shared/_subprocess_helper.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_receive.dart', '测试接收在线状态（双进程）');
    exit(0);
  }

  final runner = TestRunner('在线状态 - 接收状态');
  runner.printHeader();

  await runner.runTest('接收联系人状态变化（双进程）', () async {
    log('启动双进程测试...');

    final result = await SubprocessTest.run(
      receiverScript: 'presence/presence_receiver_subprocess.dart',
      senderScript: 'presence/presence_sender_subprocess.dart',
      receiverTimeout: 40,
      senderDelay: 12,
      args: [...args, '--presence-type', 'away'],
    );

    if (!result.success) {
      throw Exception(result.error ?? '测试失败');
    }

    logSuccess('Presence 接收测试通过');
  });

  runner.printReport();
  exit(runner.exitCode);
}
