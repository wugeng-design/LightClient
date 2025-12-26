#!/usr/bin/env dart
/// 单聊 - 接收文本消息测试
///
/// 使用双进程方案解决 whixp Transport 单例问题
///
/// 测试内容：
/// 1. 接收普通文本消息
/// 2. 验证消息内容是否正确

import 'dart:io';
import '../_shared/test_utils.dart';
import '../_shared/_subprocess_helper.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_receive_text.dart', '测试单聊接收文本消息功能（双进程）');
    exit(0);
  }

  final runner = TestRunner('单聊 - 接收文本消息');
  runner.printHeader();

  await runner.runTest('接收并验证消息内容（双进程）', () async {
    log('启动双进程测试...');

    final result = await SubprocessTest.run(
      receiverScript: 'chat/receiver_subprocess.dart',
      senderScript: 'chat/sender_subprocess.dart',
      receiverTimeout: 40,
      senderDelay: 12,
      args: args,
    );

    if (!result.success) {
      throw Exception(result.error ?? '测试失败');
    }

    logSuccess('双进程测试通过');
  });

  runner.printReport();
  exit(runner.exitCode);
}
