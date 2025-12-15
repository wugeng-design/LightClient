#!/usr/bin/env dart
/// 群聊房间 - 离开房间测试 (XEP-0045)
///
/// 测试内容：
/// 1. 正常离开房间
/// 2. 发送离开状态消息

import 'dart:io';
import 'package:whixp/whixp.dart';
import '../../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_leave.dart', '测试MUC离开房间功能');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('群聊房间 - 离开房间 (XEP-0045)');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('发送离开房间请求', () async {
    final client = await connectSender(config);

    try {
      final roomJid = '${config.mucRoom}@${config.mucService}';
      final nickname = 'TestUser';
      final fullRoomJid = '$roomJid/$nickname';

      log('离开房间: $roomJid');

      // 发送unavailable presence (Presence属性是final，type和to可通过setter设置)
      final presence = Presence();
      presence.to = JabberID(fullRoomJid);
      presence.type = 'unavailable';

      client.send(presence);

      await Future.delayed(const Duration(seconds: 1));
      logSuccess('离开房间请求已发送');
    } finally {
      await disconnectSafely(client);
    }
  });

  await runner.runTest('带状态消息离开', () async {
    final client = await connectSender(config);

    try {
      final roomJid = '${config.mucRoom}@${config.mucService}';
      final nickname = 'TestUser';
      final fullRoomJid = '$roomJid/$nickname';

      log('离开房间并发送状态消息');

      // Presence的status是final，需要通过构造函数设置
      final presence = Presence(status: '下线了，回头见！');
      presence.to = JabberID(fullRoomJid);
      presence.type = 'unavailable';

      client.send(presence);

      await Future.delayed(const Duration(seconds: 1));
      logSuccess('带状态消息的离开请求已发送');
    } finally {
      await disconnectSafely(client);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
