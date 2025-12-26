#!/usr/bin/env dart
/// 单聊 - Emoji和特殊字符测试
///
/// 使用双进程方案解决 whixp Transport 单例问题
///
/// 测试内容：
/// 1. Emoji表情发送和接收
/// 2. XML特殊字符处理 (<, >, &, ", ')
/// 3. Unicode字符支持

import 'dart:io';
import '../_shared/test_utils.dart';
import '../_shared/_subprocess_helper.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_emoji.dart', '测试Emoji和特殊字符处理（双进程）');
    exit(0);
  }

  final runner = TestRunner('单聊 - Emoji和特殊字符');
  runner.printHeader();

  await runner.runTest('Emoji和特殊字符收发（双进程）', () async {
    log('启动双进程测试...');
    log('测试内容: 表情测试 😀🎉👍❤️🔥 中文测试 日本語テスト Special: @#\$%^&*()');

    final result = await SubprocessTest.run(
      receiverScript: 'chat/receiver_subprocess.dart',
      senderScript: 'chat/sender_subprocess.dart',
      receiverTimeout: 40,
      senderDelay: 12,
      args: [...args, '--type', 'emoji'],
    );

    if (!result.success) {
      throw Exception(result.error ?? '测试失败');
    }

    logSuccess('Emoji和特殊字符测试通过');
  });

  runner.printReport();
  exit(runner.exitCode);
}
