#!/usr/bin/env dart
/// 子进程发送端 - 发送群聊消息
///
/// 配合 SubprocessTest 使用

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import '../../_shared/test_utils.dart';
import '../../_shared/_subprocess_helper.dart';

Future<void> main(List<String> args) async {
  final config = TestConfig.fromArgs(args);

  // 获取信号文件路径
  final signalDonePath = SubprocessTest.getSignalPath(args, '--signal-done');

  // 解析额外参数
  String? customContent;

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--message' && i + 1 < args.length) {
      customContent = args[i + 1];
    }
  }

  final roomJid = '${config.mucRoom}@${config.mucService}';
  final nickname = 'Sender';
  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final messageContent = customContent ?? '群聊测试消息 - $timestamp';

  Whixp? client;
  bool success = false;

  try {
    // 连接
    log('群聊发送端: 连接服务器...');
    client = await connectSender(config);
    logSuccess('群聊发送端: 已连接 ${config.senderJid}');

    // 加入房间
    log('群聊发送端: 加入房间 $roomJid...');
    final joinPresence = Presence();
    joinPresence.to = JabberID('$roomJid/$nickname');
    client.send(joinPresence);

    await Future.delayed(const Duration(seconds: 2));
    logSuccess('群聊发送端: 已加入房间');

    // 发送群聊消息
    log('群聊发送端: 发送消息 to=$roomJid');
    log('群聊发送端: 内容=$messageContent');

    final message = Message(body: messageContent);
    message.to = JabberID(roomJid);
    message.type = 'groupchat';

    client.send(message);
    logSuccess('群聊发送端: 消息已发送');

    // 等待确保消息送达
    await Future.delayed(const Duration(seconds: 2));

    success = true;

  } catch (e) {
    logError('群聊发送端失败: $e');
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
