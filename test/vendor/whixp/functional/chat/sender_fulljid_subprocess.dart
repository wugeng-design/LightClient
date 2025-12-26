#!/usr/bin/env dart
/// 子进程发送端 - 使用 Full JID 发送
///
/// 从文件读取接收端的 Full JID，确保消息投递到正确资源

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';
import '../_shared/_subprocess_helper.dart';

Future<void> main(List<String> args) async {
  final config = TestConfig.fromArgs(args);

  // 获取信号文件路径
  final signalDonePath = SubprocessTest.getSignalPath(args, '--signal-done');
  final jidFilePath = SubprocessTest.getSignalPath(args, '--jid-file');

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
      // 生成 10KB 消息
      final sb = StringBuffer();
      sb.writeln('=== 大消息测试 (10KB) ===');
      sb.writeln('时间戳: $timestamp');
      for (var i = 0; i < 150; i++) {
        sb.writeln('行 ${i + 1}: 这是测试内容，用于验证大消息传输。' * 2);
      }
      messageContent = sb.toString();
      messageId = 'large-$timestamp';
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
    // 读取接收端的 Full JID
    String? receiverFullJid;
    if (jidFilePath != null) {
      // 等待 JID 文件出现
      for (var i = 0; i < 30; i++) {
        final file = File(jidFilePath);
        if (file.existsSync()) {
          receiverFullJid = file.readAsStringSync().trim();
          if (receiverFullJid.isNotEmpty) {
            log('FullJID发送端: 读取到接收端JID = $receiverFullJid');
            break;
          }
        }
        await Future.delayed(const Duration(seconds: 1));
      }
    }

    // 如果没有读取到 Full JID，使用 bare JID
    final targetJid = receiverFullJid ?? config.receiverJid;
    log('FullJID发送端: 目标JID = $targetJid');

    // 连接
    log('FullJID发送端: 连接服务器...');
    client = await connectSender(config);
    logSuccess('FullJID发送端: 已连接 ${config.senderJid}');

    // 发送消息
    log('FullJID发送端: 发送消息 to=$targetJid');
    log('FullJID发送端: 类型=$messageType, ID=$messageId');
    final preview = messageContent.length > 100
        ? '${messageContent.substring(0, 100)}...(共${messageContent.length}字符)'
        : messageContent;
    log('FullJID发送端: 内容=$preview');

    final message = Message(body: messageContent);
    message.to = JabberID(targetJid);
    message.type = 'chat';
    message.id = messageId;

    client.send(message);
    logSuccess('FullJID发送端: 消息已发送');

    // 等待确保消息送达
    await Future.delayed(const Duration(seconds: 2));

    success = true;

  } catch (e) {
    logError('FullJID发送端失败: $e');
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
