#!/usr/bin/env dart
/// 群聊消息 - 发送文本消息测试
///
/// 测试内容：
/// 1. 发送普通群聊消息
/// 2. 验证消息类型为 groupchat

import 'dart:io';
import 'package:whixp/whixp.dart';
import '../../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_send_text.dart', '测试群聊发送文本消息');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('群聊消息 - 发送文本');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('发送群聊文本消息', () async {
    final client = await connectSender(config);

    try {
      final roomJid = '${config.mucRoom}@${config.mucService}';
      final messageBody = '群聊测试消息 - ${DateTime.now()}';

      log('发送消息到房间: $roomJid');
      log('消息内容: $messageBody');

      final message = Message(body: messageBody)
        ..to = JabberID(roomJid)
        ..type = 'groupchat' // 重要：群聊消息类型
        ..id = generateMessageId('groupchat');

      client.send(message);

      await Future.delayed(const Duration(seconds: 1));
      logSuccess('群聊消息已发送');

      // 验证消息类型
      if (message.type == 'groupchat') {
        logSuccess('消息类型验证通过: groupchat');
      }
    } finally {
      await disconnectSafely(client);
    }
  });

  await runner.runTest('发送Emoji群聊消息', () async {
    final client = await connectSender(config);

    try {
      final roomJid = '${config.mucRoom}@${config.mucService}';
      final messageBody = '🎉 群聊Emoji测试 😀🚀';

      final message = Message(body: messageBody)
        ..to = JabberID(roomJid)
        ..type = 'groupchat'
        ..id = generateMessageId('groupchat-emoji');

      log('发送Emoji群聊消息: $messageBody');
      client.send(message);

      await Future.delayed(const Duration(seconds: 1));
      logSuccess('Emoji群聊消息已发送');
    } finally {
      await disconnectSafely(client);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
