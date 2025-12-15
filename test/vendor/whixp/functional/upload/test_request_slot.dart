#!/usr/bin/env dart
/// 文件上传 - 请求上传槽位测试 (XEP-0363)
///
/// 测试内容：
/// 1. 发现HTTP上传服务（disco#items）
/// 2. 验证上传服务功能（disco#info）
/// 3. 请求上传槽位
/// 4. 验证槽位响应格式
///
/// 每个步骤独立测试，便于定位问题

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import 'package:whixp/src/stanza/node.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_request_slot.dart', '测试XEP-0363 HTTP文件上传槽位请求');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('文件上传 - 请求槽位 (XEP-0363)');

  runner.printHeader();
  config.printConfig();

  // 存储发现的上传服务地址
  String? discoveredUploadService;

  // ============================================================
  // 测试 1: 发现上传服务 (disco#items)
  // ============================================================
  await runner.runTest('1. 发现上传服务 (disco#items)', () async {
    final client = await connectSender(config);

    try {
      log('查询服务器子服务列表...');

      final iq = IQ(generateID: true)
        ..type = 'get'
        ..to = JabberID(config.domain);

      final query = Node('query');
      query.addAttribute('xmlns', 'http://jabber.org/protocol/disco#items');
      iq.any = query;

      final completer = Completer<List<String>>();

      await iq.send(
        callback: (resultIQ) {
          final services = <String>[];

          // disco#items 结果在 payload 中
          if (resultIQ.payload != null) {
            final payloadXml = resultIQ.payload!.toXML();
            for (final item in payloadXml.childElements) {
              if (item.localName == 'item') {
                final jid = item.getAttribute('jid') ?? '';
                services.add(jid);
              }
            }
          }

          completer.complete(services);
        },
        failureCallback: (error) {
          completer.completeError('disco#items 查询失败: ${error.text}');
        },
        timeout: 10,
      );

      final services = await completer.future;

      log('发现 ${services.length} 个子服务:');
      for (final svc in services) {
        final isUpload = svc.contains('upload') || svc.contains('http');
        log('  ${isUpload ? "📤" : "  "} $svc');
        if (isUpload) {
          discoveredUploadService = svc;
        }
      }

      if (discoveredUploadService != null) {
        logSuccess('找到上传服务: $discoveredUploadService');
      } else {
        logWarning('未发现上传服务');
        logInfo('可能原因:');
        logInfo('  - 服务器未启用 mod_http_upload');
        logInfo('  - 上传服务名称不包含 "upload"');
      }
    } finally {
      await disconnectSafely(client);
    }
  });

  // ============================================================
  // 测试 2: 验证上传服务功能 (disco#info)
  // ============================================================
  await runner.runTest('2. 验证上传服务功能 (disco#info)', () async {
    if (discoveredUploadService == null) {
      logWarning('跳过：未发现上传服务');
      return;
    }

    final client = await connectSender(config);

    try {
      log('查询上传服务功能: $discoveredUploadService');

      final iq = IQ(generateID: true)
        ..type = 'get'
        ..to = JabberID(discoveredUploadService!);

      final query = Node('query');
      query.addAttribute('xmlns', 'http://jabber.org/protocol/disco#info');
      iq.any = query;

      final completer = Completer<Map<String, dynamic>>();

      await iq.send(
        callback: (resultIQ) {
          final features = <String>[];
          String? identity;

          if (resultIQ.payload != null) {
            final payloadXml = resultIQ.payload!.toXML();
            for (final child in payloadXml.childElements) {
              if (child.localName == 'feature') {
                features.add(child.getAttribute('var') ?? '');
              } else if (child.localName == 'identity') {
                identity =
                    '${child.getAttribute('category')}/${child.getAttribute('type')}';
              }
            }
          }

          completer.complete({
            'identity': identity,
            'features': features,
          });
        },
        failureCallback: (error) {
          completer.completeError('disco#info 查询失败: ${error.text}');
        },
        timeout: 10,
      );

      final info = await completer.future;
      final features = info['features'] as List<String>;

      log('服务身份: ${info['identity'] ?? "未知"}');
      log('支持的功能:');
      for (final f in features) {
        final isUpload = f.contains('upload');
        log('  ${isUpload ? "✅" : "  "} $f');
      }

      // 检查是否支持 XEP-0363
      final supportsUpload = features.any(
        (f) => f.contains('urn:xmpp:http:upload'),
      );

      if (supportsUpload) {
        logSuccess('上传服务支持 XEP-0363 HTTP File Upload');
      } else {
        logWarning('上传服务可能不支持 XEP-0363');
        logInfo('features 中未找到 urn:xmpp:http:upload');
      }
    } finally {
      await disconnectSafely(client);
    }
  });

  // ============================================================
  // 测试 3: 请求上传槽位
  // ============================================================
  await runner.runTest('3. 请求上传槽位', () async {
    final uploadService = discoveredUploadService ?? 'upload.${config.domain}';
    const fileName = 'test-image.jpg';
    const fileSize = 102400; // 100KB
    const contentType = 'image/jpeg';

    final client = await connectSender(config);

    try {
      log('请求上传槽位:');
      log('  服务: $uploadService');
      log('  文件名: $fileName');
      log('  大小: ${fileSize / 1024} KB');
      log('  类型: $contentType');

      final iq = IQ(generateID: true)
        ..type = 'get'
        ..to = JabberID(uploadService);

      // XEP-0363 request
      final request = Node('request');
      request.addAttribute('xmlns', 'urn:xmpp:http:upload:0');
      request.addAttribute('filename', fileName);
      request.addAttribute('size', fileSize.toString());
      request.addAttribute('content-type', contentType);
      iq.any = request;

      final completer = Completer<Map<String, dynamic>>();

      await iq.send(
        callback: (resultIQ) {
          // 检查是否有 payload（slot 响应）
          if (resultIQ.payload != null) {
            final payloadXml = resultIQ.payload!.toXML();
            if (payloadXml.localName == 'slot') {
              String? putUrl;
              String? getUrl;
              final headers = <String, String>{};

              for (final child in payloadXml.childElements) {
                if (child.localName == 'put') {
                  putUrl = child.getAttribute('url');
                  // 解析 headers
                  for (final h in child.childElements) {
                    if (h.localName == 'header') {
                      headers[h.getAttribute('name') ?? ''] = h.text;
                    }
                  }
                } else if (child.localName == 'get') {
                  getUrl = child.getAttribute('url');
                }
              }

              completer.complete({
                'success': true,
                'putUrl': putUrl,
                'getUrl': getUrl,
                'headers': headers,
              });
              return;
            }
          }

          // 检查 any（可能是 Node 格式）
          if (resultIQ.any != null && resultIQ.any!.name == 'slot') {
            String? putUrl;
            String? getUrl;

            for (final node in resultIQ.any!.nodes) {
              if (node.name == 'put') {
                putUrl = node.attributes['url'];
              } else if (node.name == 'get') {
                getUrl = node.attributes['url'];
              }
            }

            completer.complete({
              'success': true,
              'putUrl': putUrl,
              'getUrl': getUrl,
              'headers': <String, String>{},
            });
            return;
          }

          completer.complete({'success': false, 'error': '未知响应格式'});
        },
        failureCallback: (error) {
          completer.complete({
            'success': false,
            'error': error.text ?? error.reason ?? '未知错误',
            'errorType': error.type ?? 'unknown',
          });
        },
        timeout: 15,
      );

      final result = await completer.future;

      if (result['success'] == true) {
        logSuccess('获取上传槽位成功');
        log('  PUT URL: ${result['putUrl']}');
        log('  GET URL: ${result['getUrl']}');
        if ((result['headers'] as Map).isNotEmpty) {
          log('  Headers: ${result['headers']}');
        }
        logInfo('下一步：使用 PUT URL 上传文件，然后用 GET URL 分享');
      } else {
        logError('获取上传槽位失败');
        log('  错误: ${result['error']}');
        if (result['errorType'] != null) {
          log('  类型: ${result['errorType']}');
        }
        print('');
        logInfo('常见失败原因:');
        logInfo('  forbidden      → 用户无上传权限（检查 access 配置）');
        logInfo('  not-allowed    → 服务未启用或配置错误');
        logInfo('  file-too-large → 文件超过大小限制');
        logInfo('  resource-constraint → 服务器存储空间不足');
      }
    } finally {
      await disconnectSafely(client);
    }
  });

  // ============================================================
  // 测试 4: 测试大文件槽位请求
  // ============================================================
  await runner.runTest('4. 测试大文件槽位请求 (10MB)', () async {
    final uploadService = discoveredUploadService ?? 'upload.${config.domain}';
    const fileName = 'large-video.mp4';
    const fileSize = 10 * 1024 * 1024; // 10MB
    const contentType = 'video/mp4';

    final client = await connectSender(config);

    try {
      log('测试大文件请求:');
      log('  文件名: $fileName');
      log('  大小: ${fileSize / 1024 / 1024} MB');

      final iq = IQ(generateID: true)
        ..type = 'get'
        ..to = JabberID(uploadService);

      final request = Node('request');
      request.addAttribute('xmlns', 'urn:xmpp:http:upload:0');
      request.addAttribute('filename', fileName);
      request.addAttribute('size', fileSize.toString());
      request.addAttribute('content-type', contentType);
      iq.any = request;

      final completer = Completer<bool>();

      await iq.send(
        callback: (resultIQ) {
          completer.complete(true);
        },
        failureCallback: (error) {
          log('大文件请求失败: ${error.text}');
          if (error.text?.contains('too large') ?? false) {
            logInfo('服务器限制了最大上传大小');
          }
          completer.complete(false);
        },
        timeout: 15,
      );

      final success = await completer.future;

      if (success) {
        logSuccess('大文件槽位请求成功');
        logInfo('服务器允许上传 10MB 以上文件');
      } else {
        logWarning('大文件槽位请求失败');
        logInfo('可能需要调整 max_size 配置');
      }
    } finally {
      await disconnectSafely(client);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
