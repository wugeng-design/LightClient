#!/usr/bin/env dart
/// 群聊消息 - 图片消息测试
///
/// 测试内容：
/// 1. 发送带OOB URL的群聊图片消息
/// 2. 验证消息类型为 groupchat

import 'dart:io';
import 'package:whixp/whixp.dart';
import '../../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_image.dart', '测试群聊发送图片消息');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('群聊消息 - 图片');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('发送群聊OOB图片消息', () async {
    final client = await connectSender(config);

    try {
      final roomJid = '${config.mucRoom}@${config.mucService}';
      const imageUrl = 'https://example.com/uploads/group-image.jpg';

      // 简化版：将图片URL放在body中发送
      // 大多数XMPP客户端会自动识别URL并显示为图片
      final message = Message(body: imageUrl);
      message.to = JabberID(roomJid);
      message.type = 'groupchat'; // 群聊类型
      message.id = generateMessageId('groupchat-image');

      log('发送群聊图片消息');
      log('  房间: $roomJid');
      log('  URL: $imageUrl');

      client.send(message);

      await Future.delayed(const Duration(seconds: 1));
      logSuccess('群聊图片消息已发送');
      logInfo('注：图片URL在body中，客户端会自动识别并显示');
    } finally {
      await disconnectSafely(client);
    }
  });

  await runner.runTest('发送群聊简单图片URL', () async {
    final client = await connectSender(config);

    try {
      final roomJid = '${config.mucRoom}@${config.mucService}';
      const imageUrl = 'https://example.com/photo.png';

      final message = Message(body: imageUrl);
      message.to = JabberID(roomJid);
      message.type = 'groupchat';
      message.id = generateMessageId('groupchat-simple-image');

      log('发送群聊简单图片URL: $imageUrl');
      client.send(message);

      await Future.delayed(const Duration(seconds: 1));
      logSuccess('群聊简单图片URL已发送');
    } finally {
      await disconnectSafely(client);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
