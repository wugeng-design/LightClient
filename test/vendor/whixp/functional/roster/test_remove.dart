#!/usr/bin/env dart
/// 联系人 - 删除联系人测试
///
/// 测试内容：
/// 1. 从roster删除联系人
/// 2. 取消订阅

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import 'package:whixp/src/stanza/node.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_remove.dart', '测试删除联系人');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('联系人 - 删除联系人');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('从roster删除联系人', () async {
    final client = await connectSender(config);

    try {
      final contactJid = config.receiverJid;
      log('删除联系人: $contactJid');

      final iq = IQ(generateID: true)..type = 'set';

      final query = Node('query');
      query.addAttribute('xmlns', 'jabber:iq:roster');

      final item = Node('item');
      item.addAttribute('jid', contactJid);
      item.addAttribute('subscription', 'remove'); // 关键：设置为remove
      query.nodes.add(item);  // 使用 nodes.add() 而不是 addNode()

      iq.any = query;

      final completer = Completer<bool>();

      await iq.send(
        callback: (resultIQ) {
          log('收到响应: type=${resultIQ.type}');
          completer.complete(resultIQ.type == 'result');
        },
        failureCallback: (error) {
          completer.completeError('删除失败: ${error.text}');
        },
        timeout: 10,
      );

      final success = await completer.future;
      if (success) {
        logSuccess('联系人删除成功');
      }
    } finally {
      await disconnectSafely(client);
    }
  });

  await runner.runTest('取消订阅', () async {
    final client = await connectSender(config);

    try {
      final contactJid = config.receiverJid;
      log('取消订阅: $contactJid');

      // 发送 unsubscribe presence
      final presence = Presence()
        ..to = JabberID(contactJid)
        ..type = 'unsubscribe';

      client.send(presence);

      await Future.delayed(const Duration(seconds: 1));
      logSuccess('取消订阅请求已发送');
    } finally {
      await disconnectSafely(client);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
