#!/usr/bin/env dart
/// 群聊房间 - 加入房间测试 (XEP-0045)
///
/// 测试内容：
/// 1. 加入已存在的房间
/// 2. 使用昵称加入

import 'dart:io';
import 'package:whixp/whixp.dart';
import '../../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_join.dart', '测试MUC加入房间功能');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('群聊房间 - 加入房间 (XEP-0045)');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('发送加入房间请求', () async {
    final client = await connectSender(config);

    try {
      final roomJid = '${config.mucRoom}@${config.mucService}';
      final nickname = 'TestUser';
      final fullRoomJid = '$roomJid/$nickname';

      log('尝试加入房间: $roomJid');
      log('昵称: $nickname');

      // 使用 whixp 的 MUC 插件发送加入请求
      // 简化版：发送基本的 presence 到房间 JID
      final presence = Presence();
      presence.to = JabberID(fullRoomJid);

      log('发送加入房间presence');
      client.send(presence);

      await Future.delayed(const Duration(seconds: 2));
      logSuccess('加入房间请求已发送');
      logInfo('实际加入结果需要服务器响应确认');
    } finally {
      await disconnectSafely(client);
    }
  });

  await runner.runTest('验证房间 JID 格式', () async {
    final roomJid = '${config.mucRoom}@${config.mucService}';
    final nickname = 'TestUser';
    final fullRoomJid = '$roomJid/$nickname';

    log('房间 JID: $roomJid');
    log('完整 JID (含昵称): $fullRoomJid');

    // 解析 JID
    final jid = JabberID(fullRoomJid);
    log('');
    log('JID 解析结果:');
    log('  local: ${jid.local}');
    log('  domain: ${jid.domain}');
    log('  resource: ${jid.resource}');
    log('  bare: ${jid.bare}');

    // 验证
    if (jid.local == config.mucRoom &&
        jid.domain == config.mucService &&
        jid.resource == nickname) {
      logSuccess('JID 格式正确');
    } else {
      logError('JID 格式不正确');
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
