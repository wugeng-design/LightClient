#!/usr/bin/env dart
/// 子进程发送端 - 发送消息
///
/// 支持多种消息类型：text, emoji, large, custom

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';
import '../_shared/_subprocess_helper.dart';

Future<void> main(List<String> args) async {
  final config = TestConfig.fromArgs(args);

  // 获取信号文件路径
  final signalDonePath = SubprocessTest.getSignalPath(args, '--signal-done');

  // 解析额外参数
  String messageType = 'text';
  String? customContent;
  String? customId;

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--type' && i + 1 < args.length) {
      messageType = args[i + 1];
    }
    if (args[i] == '--message' && i + 1 < args.length) {
      customContent = args[i + 1];
    }
    if (args[i] == '--id' && i + 1 < args.length) {
      customId = args[i + 1];
    }
  }

  final timestamp = DateTime.now().millisecondsSinceEpoch;

  // 根据类型生成消息
  String messageContent;
  String messageId;

  switch (messageType) {
    case 'emoji':
      messageContent = '表情测试 😀🎉👍❤️🔥 中文测试 日本語テスト Special: @#\$%^&*()';
      messageId = 'emoji-$timestamp';
      break;
    case 'large':
      // 生成 999 byte 消息
      final sb = StringBuffer();
      while (sb.length < 999) {
        sb.write('x');
      }
      messageContent = sb.toString().substring(0, 750);
      messageId = 'large-$timestamp';
      log('发送端: 消息长度=${messageContent.length} 字节');
      break;
    case 'custom':
      messageContent = customContent ?? '自定义消息 $timestamp';
      messageId = customId ?? 'custom-$timestamp';
      break;
    default: // text
      messageContent = customContent ?? '测试消息 $timestamp';
      messageId = customId ?? 'msg-$timestamp';
  }

  Whixp? client;
  bool success = false;

  try {
    // 连接
    log('发送端: 连接服务器...');
    client = await connectSender(config);
    logSuccess('发送端: 已连接 ${config.senderJid}');

    // 发送消息
    log('发送端: 发送消息 to=${config.receiverJid}');
    log('发送端: 类型=$messageType, ID=$messageId');
    final preview = messageContent.length > 100
        ? '${messageContent.substring(0, 100)}...(共${messageContent.length}字符)'
        : messageContent;
    log('发送端: 内容=$preview');

    final message = Message(body: messageContent);
    message.to = JabberID(config.receiverJid);
    message.type = 'chat';
    message.id = messageId;

    client.send(message);
    logSuccess('发送端: 消息已发送');

    // 等待确保消息送达
    await Future.delayed(const Duration(seconds: 2));

    success = true;

  } catch (e) {
    logError('发送端失败: $e');
    success = false;
  } finally {
    await disconnectSafely(client);

    // 标记完成
    if (signalDonePath != null) {
      SubprocessTest.signalDone(signalDonePath, success: success);
    }
  }

  exit(success ? 0 : 1);
}
