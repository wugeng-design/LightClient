#!/usr/bin/env dart
/// 单聊 - 已读回执测试 (XEP-0333)
///
/// 测试内容：
/// 1. 发送可标记消息 (markable)
/// 2. 发送已接收标记 (received)
/// 3. 发送已读标记 (displayed)

import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_markers.dart', '测试XEP-0333已读回执功能');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('单聊 - 已读回执 (XEP-0333)');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('发送可标记消息', () async {
    final sender = await connectSender(config);

    try {
      final messageId = generateMessageId('markable');

      final message = Message(body: 'Test message for markers')
        ..to = JabberID(config.receiverJid)
        ..type = 'chat'
        ..id = messageId;

      // 添加 markable 元素
      final markable = MessageExtension('markable');
      markable.addAttribute('xmlns', 'urn:xmpp:chat-markers:0');
      message.extensions.add(markable);

      log('发送可标记消息，ID: $messageId');
      sender.send(message);

      await Future.delayed(const Duration(seconds: 1));
      logSuccess('可标记消息已发送');
    } finally {
      await disconnectSafely(sender);
    }
  });

  await runner.runTest('发送received标记（已接收）', () async {
    final sender = await connectSender(config);

    try {
      final messageId = generateMessageId('ref');

      final marker = Message()
        ..to = JabberID(config.receiverJid)
        ..type = 'chat';

      final received = MessageExtension('received');
      received.addAttribute('xmlns', 'urn:xmpp:chat-markers:0');
      received.addAttribute('id', messageId);
      marker.extensions.add(received);

      log('发送received标记，引用消息ID: $messageId');
      sender.send(marker);

      await Future.delayed(const Duration(seconds: 1));
      logSuccess('received标记已发送');
    } finally {
      await disconnectSafely(sender);
    }
  });

  await runner.runTest('发送displayed标记（已读）', () async {
    final sender = await connectSender(config);

    try {
      final messageId = generateMessageId('ref');

      final marker = Message()
        ..to = JabberID(config.receiverJid)
        ..type = 'chat';

      final displayed = MessageExtension('displayed');
      displayed.addAttribute('xmlns', 'urn:xmpp:chat-markers:0');
      displayed.addAttribute('id', messageId);
      marker.extensions.add(displayed);

      log('发送displayed标记（已读回执），引用消息ID: $messageId');
      sender.send(marker);

      await Future.delayed(const Duration(seconds: 1));
      logSuccess('displayed标记已发送');
    } finally {
      await disconnectSafely(sender);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
