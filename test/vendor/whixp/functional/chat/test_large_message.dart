#!/usr/bin/env dart
/// 单聊 - 大消息处理测试
///
/// 使用双进程方案解决 whixp Transport 单例问题
///
/// 测试内容：
/// 1. 10KB 消息传输
/// 2. 消息完整性验证

import 'dart:io';
import '../_shared/test_utils.dart';
import '../_shared/_subprocess_helper.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_large_message.dart', '测试大消息（10KB）处理（双进程）');
    exit(0);
  }

  final runner = TestRunner('单聊 - 大消息处理');
  runner.printHeader();

  await runner.runTest('10KB消息传输', () async {
    log('启动双进程测试...');
    log('测试内容: 约10KB的大消息');

    final result = await SubprocessTest.run(
      receiverScript: 'chat/receiver_subprocess.dart',
      senderScript: 'chat/sender_subprocess.dart',
      receiverTimeout: 60,  // 大消息需要更长超时
      senderDelay: 15,  // 增加延迟确保接收端准备好
      args: [...args, '--type', 'large'],
    );

    if (!result.success) {
      throw Exception(result.error ?? '测试失败');
    }

    logSuccess('大消息传输测试通过');
  });

  runner.printReport();
  exit(runner.exitCode);
}
