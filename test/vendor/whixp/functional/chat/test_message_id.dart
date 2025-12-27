#!/usr/bin/env dart
/// 单聊 - 消息ID验证测试
///
/// 使用双进程方案解决 whixp Transport 单例问题
///
/// 测试内容：
/// 1. 验证发送的消息ID是否被保留
/// 2. 检查接收到的消息ID

import 'dart:io';
import '../_shared/test_utils.dart';
import '../_shared/_subprocess_helper.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_message_id.dart', '测试消息ID验证功能（双进程）');
    exit(0);
  }

  final runner = TestRunner('单聊 - 消息ID验证');
  runner.printHeader();

  await runner.runTest('验证消息ID传递（双进程）', () async {
    log('启动双进程测试...');

    // 使用自定义消息ID
    final testId = 'test-id-${DateTime.now().millisecondsSinceEpoch}';

    final result = await SubprocessTest.run(
      receiverScript: 'chat/receiver_subprocess.dart',
      senderScript: 'chat/sender_subprocess.dart',
      receiverTimeout: 40,
      senderDelay: 12,
      args: [...args, '--type', 'custom', '--id', testId, '--message', 'ID测试消息'],
    );

    if (!result.success) {
      throw Exception(result.error ?? '测试失败');
    }

    logSuccess('消息ID验证通过（双进程）');
    log('测试消息ID: $testId');
  });

  runner.printReport();
  exit(runner.exitCode);
}
