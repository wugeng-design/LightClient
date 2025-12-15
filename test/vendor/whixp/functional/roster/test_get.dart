#!/usr/bin/env dart
/// 联系人 - 获取联系人列表测试
///
/// 测试内容：
/// 1. 请求联系人列表 (roster)
/// 2. 解析联系人信息

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import 'package:whixp/src/stanza/node.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_get.dart', '测试获取联系人列表');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('联系人 - 获取列表');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('获取联系人列表', () async {
    final client = await connectSender(config);

    try {
      log('请求联系人列表...');

      final iq = IQ(generateID: true)..type = 'get';

      final query = Node('query');
      query.addAttribute('xmlns', 'jabber:iq:roster');
      iq.any = query;

      final completer = Completer<List<Map<String, dynamic>>>();

      await iq.send(
        callback: (resultIQ) {
          final contacts = <Map<String, dynamic>>[];

          if (resultIQ.any != null) {
            for (final node in resultIQ.any!.nodes) {
              if (node.name == 'item') {
                contacts.add({
                  'jid': node.attributes['jid'],
                  'name': node.attributes['name'],
                  'subscription': node.attributes['subscription'],
                });
              }
            }
          }

          completer.complete(contacts);
        },
        failureCallback: (error) {
          completer.completeError('获取失败: ${error.text}');
        },
        timeout: 10,
      );

      final contacts = await completer.future;

      log('联系人数量: ${contacts.length}');
      for (final contact in contacts) {
        log('  - ${contact['jid']} (${contact['name'] ?? "无名称"}) [${contact['subscription']}]');
      }

      logSuccess('联系人列表获取成功');
    } finally {
      await disconnectSafely(client);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
