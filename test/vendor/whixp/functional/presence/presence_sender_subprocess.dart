#!/usr/bin/env dart
/// 子进程发送端 - 发送在线状态
///
/// 支持发送不同类型的 presence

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
  String presenceType = 'available';  // available, away, unavailable

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--presence-type' && i + 1 < args.length) {
      presenceType = args[i + 1];
    }
  }

  Whixp? client;
  bool success = false;

  try {
    // 连接
    log('Presence发送端: 连接服务器...');
    client = await connectSender(config);
    logSuccess('Presence发送端: 已连接 ${config.senderJid}');

    // 发送 presence
    log('Presence发送端: 发送 presence type=$presenceType');

    Presence presence;
    switch (presenceType) {
      case 'away':
        presence = Presence(show: 'away', status: '测试状态消息');
        break;
      case 'unavailable':
        presence = Presence();
        presence.type = 'unavailable';  // type 通过 setter 设置
        break;
      default:
        presence = Presence(status: '在线测试');
    }

    client.send(presence);
    logSuccess('Presence发送端: presence 已发送');

    // 等待确保送达
    await Future.delayed(const Duration(seconds: 3));

    success = true;

  } catch (e) {
    logError('Presence发送端失败: $e');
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
