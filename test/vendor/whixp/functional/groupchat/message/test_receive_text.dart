#!/usr/bin/env dart
/// 群聊消息 - 接收文本消息测试
///
/// 使用双进程方案解决 whixp Transport 单例问题
///
/// 测试内容：
/// 1. 接收群聊消息
/// 2. 验证发送者信息

import 'dart:io';
import '../../_shared/test_utils.dart';
import '../../_shared/_subprocess_helper.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_receive_text.dart', '测试群聊接收文本消息（双进程）');
    exit(0);
  }

  final runner = TestRunner('群聊消息 - 接收文本');
  runner.printHeader();

  await runner.runTest('接收群聊消息（双进程）', () async {
    log('启动双进程测试...');

    final result = await SubprocessTest.run(
      receiverScript: 'groupchat/message/groupchat_receiver_subprocess.dart',
      senderScript: 'groupchat/message/groupchat_sender_subprocess.dart',
      receiverTimeout: 40,
      senderDelay: 12,
      args: args,
    );

    if (!result.success) {
      throw Exception(result.error ?? '测试失败');
    }

    logSuccess('群聊消息接收测试通过');
  });

  runner.printReport();
  exit(runner.exitCode);
}
