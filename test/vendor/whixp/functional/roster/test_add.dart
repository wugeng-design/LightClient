#!/usr/bin/env dart
/// 联系人 - 添加联系人测试
///
/// 测试内容：
/// 1. 添加联系人到roster
/// 2. 发送订阅请求

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import 'package:whixp/src/stanza/node.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_add.dart', '测试添加联系人');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('联系人 - 添加联系人');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('添加联系人到roster', () async {
    final client = await connectSender(config);

    try {
      final contactJid = config.receiverJid;
      log('添加联系人: $contactJid');

      final iq = IQ(generateID: true)..type = 'set';

      final query = Node('query');
      query.addAttribute('xmlns', 'jabber:iq:roster');

      final item = Node('item');
      item.addAttribute('jid', contactJid);
      item.addAttribute('name', 'Test Contact');
      query.nodes.add(item);  // 使用 nodes.add() 而不是 addNode()

      iq.any = query;

      final completer = Completer<bool>();

      await iq.send(
        callback: (resultIQ) {
          log('收到响应: type=${resultIQ.type}');
          completer.complete(resultIQ.type == 'result');
        },
        failureCallback: (error) {
          completer.completeError('添加失败: ${error.text}');
        },
        timeout: 10,
      );

      final success = await completer.future;
      if (success) {
        logSuccess('联系人添加成功');
      }
    } finally {
      await disconnectSafely(client);
    }
  });

  await runner.runTest('发送订阅请求', () async {
    final client = await connectSender(config);

    try {
      final contactJid = config.receiverJid;
      log('发送订阅请求到: $contactJid');

      // 发送 subscribe presence
      final presence = Presence()
        ..to = JabberID(contactJid)
        ..type = 'subscribe';

      client.send(presence);

      await Future.delayed(const Duration(seconds: 1));
      logSuccess('订阅请求已发送');
    } finally {
      await disconnectSafely(client);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
