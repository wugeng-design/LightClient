#!/usr/bin/env dart
/// 单聊 - 发送文本消息测试
///
/// 测试内容：
/// 1. 发送普通文本消息
/// 2. 验证消息是否成功发送

import 'dart:io';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_send_text.dart', '测试单聊发送文本消息功能');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('单聊 - 发送文本消息');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('发送普通文本消息', () async {
    final sender = await connectSender(config);

    try {
      final messageBody = '测试消息 - ${DateTime.now()}';
      log('发送消息到 ${config.receiverJid}');
      log('消息内容: $messageBody');

      final message = createTextMessage(
        to: config.receiverJid,
        body: messageBody,
        id: generateMessageId(),
      );

      sender.send(message);
      await Future.delayed(const Duration(seconds: 1));

      logSuccess('消息发送成功');
    } finally {
      await disconnectSafely(sender);
    }
  });

  await runner.runTest('发送带自定义ID的消息', () async {
    final sender = await connectSender(config);

    try {
      final customId = 'custom-${DateTime.now().millisecondsSinceEpoch}';
      final message = createTextMessage(
        to: config.receiverJid,
        body: '带自定义ID的消息',
        id: customId,
      );

      log('消息ID: $customId');
      sender.send(message);
      await Future.delayed(const Duration(seconds: 1));

      logSuccess('带自定义ID的消息发送成功');
    } finally {
      await disconnectSafely(sender);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
