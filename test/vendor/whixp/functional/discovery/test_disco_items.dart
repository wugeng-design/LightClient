#!/usr/bin/env dart
/// 服务发现 - disco#items 测试
///
/// 测试内容：
/// 1. 查询服务器提供的子服务
/// 2. 发现MUC服务、上传服务等

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import 'package:whixp/src/stanza/node.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_disco_items.dart', '测试disco#items服务发现');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('服务发现 - disco#items');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('查询服务器子服务', () async {
    final client = await connectSender(config);

    try {
      log('查询服务器子服务: ${config.domain}');

      final iq = IQ(generateID: true)
        ..type = 'get'
        ..to = JabberID(config.domain);

      final query = Node('query');
      query.addAttribute('xmlns', 'http://jabber.org/protocol/disco#items');
      iq.any = query;

      final completer = Completer<List<Map<String, String>>>();

      await iq.send(
        callback: (resultIQ) {
          final items = <Map<String, String>>[];

          if (resultIQ.any != null) {
            for (final node in resultIQ.any!.nodes) {
              if (node.name == 'item') {
                items.add({
                  'jid': node.attributes['jid'] ?? '',
                  'name': node.attributes['name'] ?? '',
                  'node': node.attributes['node'] ?? '',
                });
              }
            }
          }

          completer.complete(items);
        },
        failureCallback: (error) {
          completer.completeError('查询失败: ${error.text}');
        },
        timeout: 10,
      );

      final items = await completer.future;

      log('发现的服务 (${items.length}个):');
      for (final item in items) {
        log('  - ${item['jid']}');
        if (item['name']!.isNotEmpty) log('    名称: ${item['name']}');
      }

      // 识别常见服务
      log('');
      log('服务类型识别:');
      for (final item in items) {
        final jid = item['jid']!;
        if (jid.contains('conference')) {
          log('  📢 MUC服务: $jid');
        } else if (jid.contains('upload')) {
          log('  📤 上传服务: $jid');
        } else if (jid.contains('pubsub')) {
          log('  📡 PubSub服务: $jid');
        } else if (jid.contains('proxy')) {
          log('  🔄 代理服务: $jid');
        }
      }

      logSuccess('disco#items查询成功');
    } finally {
      await disconnectSafely(client);
    }
  });

  await runner.runTest('查询MUC房间列表', () async {
    final client = await connectSender(config);

    try {
      log('查询MUC房间列表: ${config.mucService}');

      final iq = IQ(generateID: true)
        ..type = 'get'
        ..to = JabberID(config.mucService);

      final query = Node('query');
      query.addAttribute('xmlns', 'http://jabber.org/protocol/disco#items');
      iq.any = query;

      final completer = Completer<List<Map<String, String>>>();

      await iq.send(
        callback: (resultIQ) {
          final rooms = <Map<String, String>>[];

          if (resultIQ.any != null) {
            for (final node in resultIQ.any!.nodes) {
              if (node.name == 'item') {
                rooms.add({
                  'jid': node.attributes['jid'] ?? '',
                  'name': node.attributes['name'] ?? '',
                });
              }
            }
          }

          completer.complete(rooms);
        },
        failureCallback: (error) {
          completer.completeError('查询失败: ${error.text}');
        },
        timeout: 10,
      );

      final rooms = await completer.future;

      log('发现的房间 (${rooms.length}个):');
      for (final room in rooms) {
        log('  - ${room['jid']} (${room['name']})');
      }

      logSuccess('MUC房间列表查询成功');
    } finally {
      await disconnectSafely(client);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
