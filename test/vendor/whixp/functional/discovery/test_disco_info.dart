#!/usr/bin/env dart
/// 服务发现 - disco#info 测试
///
/// 测试内容：
/// 1. 查询服务器支持的功能
/// 2. 解析features和identities

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import 'package:whixp/src/stanza/node.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_disco_info.dart', '测试disco#info服务发现');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('服务发现 - disco#info');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('查询服务器功能', () async {
    final client = await connectSender(config);

    try {
      log('查询服务器功能: ${config.domain}');

      final iq = IQ(generateID: true)
        ..type = 'get'
        ..to = JabberID(config.domain);

      final query = Node('query');
      query.addAttribute('xmlns', 'http://jabber.org/protocol/disco#info');
      iq.any = query;

      final completer = Completer<Map<String, dynamic>>();

      await iq.send(
        callback: (resultIQ) {
          final features = <String>[];
          final identities = <Map<String, String>>[];

          if (resultIQ.any != null) {
            for (final node in resultIQ.any!.nodes) {
              if (node.name == 'feature') {
                final varAttr = node.attributes['var'];
                if (varAttr != null) features.add(varAttr);
              } else if (node.name == 'identity') {
                identities.add({
                  'category': node.attributes['category'] ?? '',
                  'type': node.attributes['type'] ?? '',
                  'name': node.attributes['name'] ?? '',
                });
              }
            }
          }

          completer.complete({
            'features': features,
            'identities': identities,
          });
        },
        failureCallback: (error) {
          completer.completeError('查询失败: ${error.text}');
        },
        timeout: 10,
      );

      final result = await completer.future;

      // 显示身份
      final identities = result['identities'] as List<Map<String, String>>;
      log('服务器身份:');
      for (final id in identities) {
        log('  - ${id['category']}/${id['type']}: ${id['name']}');
      }

      // 显示功能
      final features = result['features'] as List<String>;
      log('支持的功能 (${features.length}个):');
      for (final f in features.take(20)) {
        log('  - $f');
      }
      if (features.length > 20) {
        log('  ... 还有 ${features.length - 20} 个');
      }

      // 检查关键功能
      final hasMAM = features.any((f) => f.contains('mam'));
      final hasMUC = features.any((f) => f.contains('muc'));

      log('');
      log('关键功能检查:');
      log('  MAM (历史消息): ${hasMAM ? "✅ 支持" : "❌ 不支持"}');
      log('  MUC (群聊): ${hasMUC ? "✅ 支持" : "❌ 不支持"}');

      logSuccess('disco#info查询成功');
    } finally {
      await disconnectSafely(client);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
