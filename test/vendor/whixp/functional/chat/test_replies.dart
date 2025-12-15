#!/usr/bin/env dart
/// 单聊 - 消息引用/回复测试 (XEP-0461)
///
/// 测试内容：
/// 1. 发送原始消息
/// 2. 发送回复消息（引用原始消息）

import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_replies.dart', '测试XEP-0461消息引用/回复功能');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('单聊 - 消息引用/回复 (XEP-0461)');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('发送回复消息', () async {
    final sender = await connectSender(config);

    try {
      // 1. 发送原始消息
      final originalMessageId = generateMessageId('original');
      final originalMessage = Message(body: 'What is the meeting time?')
        ..to = JabberID(config.receiverJid)
        ..type = 'chat'
        ..id = originalMessageId;

      log('发送原始消息，ID: $originalMessageId');
      sender.send(originalMessage);

      await Future.delayed(const Duration(milliseconds: 500));
      logSuccess('原始消息已发送');

      // 2. 发送回复消息
      final replyMessage =
          Message(body: '> What is the meeting time?\nThe meeting is at 3 PM')
            ..to = JabberID(config.receiverJid)
            ..type = 'chat'
            ..id = generateMessageId('reply');

      // 添加 reply 元素
      final reply = MessageExtension('reply');
      reply.addAttribute('xmlns', 'urn:xmpp:reply:0');
      reply.addAttribute('to', config.receiverJid);
      reply.addAttribute('id', originalMessageId);
      replyMessage.extensions.add(reply);

      log('发送回复消息，引用ID: $originalMessageId');
      sender.send(replyMessage);

      await Future.delayed(const Duration(milliseconds: 500));
      logSuccess('回复消息已发送');
    } finally {
      await disconnectSafely(sender);
    }
  });

  await runner.runTest('验证回复消息XML格式', () async {
    final sender = await connectSender(config);

    try {
      final originalId = 'test-original-id';

      final replyMessage = Message(body: 'This is a reply')
        ..to = JabberID(config.receiverJid)
        ..type = 'chat';

      final reply = MessageExtension('reply');
      reply.addAttribute('xmlns', 'urn:xmpp:reply:0');
      reply.addAttribute('to', config.receiverJid);
      reply.addAttribute('id', originalId);
      replyMessage.extensions.add(reply);

      final xml = replyMessage.toXML().toString();
      log('生成的XML: $xml');

      if (xml.contains('urn:xmpp:reply:0') && xml.contains(originalId)) {
        logSuccess('XML格式验证通过');
      } else {
        throw Exception('XML格式不正确');
      }
    } finally {
      await disconnectSafely(sender);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
