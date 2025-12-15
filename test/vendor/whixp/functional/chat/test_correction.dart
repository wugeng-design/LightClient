#!/usr/bin/env dart
/// 单聊 - 消息编辑/撤回测试 (XEP-0308)
///
/// 测试内容：
/// 1. 发送原始消息
/// 2. 编辑消息
/// 3. 撤回消息

import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_correction.dart', '测试XEP-0308消息编辑/撤回功能');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('单聊 - 消息编辑/撤回 (XEP-0308)');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('发送并编辑消息', () async {
    final sender = await connectSender(config);

    try {
      // 1. 发送原始消息
      final originalMessageId = generateMessageId('original');
      final originalMessage = Message(body: 'Original message')
        ..to = JabberID(config.receiverJid)
        ..type = 'chat'
        ..id = originalMessageId;

      log('发送原始消息，ID: $originalMessageId');
      sender.send(originalMessage);

      await Future.delayed(const Duration(milliseconds: 500));
      logSuccess('原始消息已发送');

      // 2. 发送编辑后的消息
      final correctedMessage = Message(body: 'Corrected message')
        ..to = JabberID(config.receiverJid)
        ..type = 'chat'
        ..id = generateMessageId('corrected');

      // 添加 replace 元素
      final replace = MessageExtension('replace');
      replace.addAttribute('xmlns', 'urn:xmpp:message-correct:0');
      replace.addAttribute('id', originalMessageId);
      correctedMessage.extensions.add(replace);

      log('发送编辑消息，替换ID: $originalMessageId');
      sender.send(correctedMessage);

      await Future.delayed(const Duration(milliseconds: 500));
      logSuccess('编辑消息已发送');
    } finally {
      await disconnectSafely(sender);
    }
  });

  await runner.runTest('撤回消息', () async {
    final sender = await connectSender(config);

    try {
      // 1. 发送原始消息
      final messageId = generateMessageId('to-retract');
      final originalMessage = Message(body: 'Message to be retracted')
        ..to = JabberID(config.receiverJid)
        ..type = 'chat'
        ..id = messageId;

      log('发送将被撤回的消息，ID: $messageId');
      sender.send(originalMessage);

      await Future.delayed(const Duration(milliseconds: 500));

      // 2. 发送撤回消息（空内容 + replace）
      final retractMessage = Message(body: '')
        ..to = JabberID(config.receiverJid)
        ..type = 'chat'
        ..id = generateMessageId('retract');

      final replace = MessageExtension('replace');
      replace.addAttribute('xmlns', 'urn:xmpp:message-correct:0');
      replace.addAttribute('id', messageId);
      retractMessage.extensions.add(replace);

      log('发送撤回消息，撤回ID: $messageId');
      sender.send(retractMessage);

      await Future.delayed(const Duration(milliseconds: 500));
      logSuccess('撤回消息已发送');
    } finally {
      await disconnectSafely(sender);
    }
  });

  await runner.runTest('验证XML格式', () async {
    final sender = await connectSender(config);

    try {
      final originalId = 'test-original-id';
      final correctedMessage = Message(body: 'Corrected')
        ..to = JabberID(config.receiverJid)
        ..type = 'chat';

      final replace = MessageExtension('replace');
      replace.addAttribute('xmlns', 'urn:xmpp:message-correct:0');
      replace.addAttribute('id', originalId);
      correctedMessage.extensions.add(replace);

      final xml = correctedMessage.toXML().toString();
      log('生成的XML: $xml');

      if (xml.contains('urn:xmpp:message-correct:0') &&
          xml.contains(originalId)) {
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
