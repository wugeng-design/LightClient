#!/usr/bin/env dart
/// 实际发送图片测试
///
/// 流程：
/// 1. 连接 XMPP 服务器
/// 2. 发现 HTTP 上传服务 (XEP-0363)
/// 3. 请求上传槽位
/// 4. HTTP PUT 上传图片
/// 5. 发送包含图片 URL 的消息

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:whixp/whixp.dart';
import 'package:whixp/src/stanza/node.dart';
import 'package:whixp/src/stanza/message.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('run_send_image.dart', '发送图片到指定用户');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);

  // 默认图片路径
  String imagePath = '/Users/ange/workspace/shine/ariseEdxWorkplace/ariseEdx/arise_edx/test/test_materials/download.jpeg';

  // 解析图片路径参数
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--image' && i + 1 < args.length) {
      imagePath = args[i + 1];
    }
  }

  printSection('发送图片测试');
  log('发送方: ${config.senderJid}');
  log('接收方: ${config.receiverJid}');
  log('图片: $imagePath');
  print('');

  // 检查图片文件
  final imageFile = File(imagePath);
  if (!await imageFile.exists()) {
    logError('图片文件不存在: $imagePath');
    exit(1);
  }

  final imageBytes = await imageFile.readAsBytes();
  final fileName = imageFile.uri.pathSegments.last;
  final fileSize = imageBytes.length;
  final contentType = _getContentType(fileName);

  log('文件名: $fileName');
  log('大小: ${(fileSize / 1024).toStringAsFixed(2)} KB');
  log('类型: $contentType');
  print('');

  Whixp? client;

  try {
    // 步骤 1: 连接服务器
    printSubSection('步骤 1: 连接服务器');
    client = await connectSender(config);
    logSuccess('已连接');

    // 步骤 2: 发现上传服务
    printSubSection('步骤 2: 发现上传服务');
    final uploadService = await _discoverUploadService(client, config.domain);

    if (uploadService == null) {
      logError('未发现 HTTP 上传服务');
      logInfo('请确保服务器启用了 mod_http_upload');
      exit(1);
    }

    logSuccess('发现上传服务: $uploadService');

    // 步骤 3: 请求上传槽位
    printSubSection('步骤 3: 请求上传槽位');
    final slot = await _requestUploadSlot(
      client,
      uploadService,
      fileName,
      fileSize,
      contentType,
    );

    if (slot == null) {
      logError('无法获取上传槽位');
      logInfo('请检查 mod_http_upload 配置和用户权限');
      exit(1);
    }

    logSuccess('获取上传槽位成功');
    log('PUT URL: ${slot.putUrl}');
    log('GET URL: ${slot.getUrl}');

    // 步骤 4: 上传图片
    printSubSection('步骤 4: 上传图片');
    final uploadSuccess = await _uploadFile(
      slot.putUrl,
      imageBytes,
      contentType,
      slot.headers,
    );

    if (!uploadSuccess) {
      logError('图片上传失败');
      exit(1);
    }

    logSuccess('图片上传成功');

    // 步骤 5: 发送消息
    printSubSection('步骤 5: 发送图片消息');
    await _sendImageMessage(
      client,
      config.receiverJid,
      slot.getUrl,
      fileName,
    );

    logSuccess('图片消息已发送！');
    print('');
    logSuccess('🎉 完成！test2 应该能收到图片了');

  } catch (e, stackTrace) {
    logError('发生错误: $e');
    log('$stackTrace');
    exit(1);
  } finally {
    await disconnectSafely(client);
  }
}

/// 获取文件 MIME 类型
String _getContentType(String fileName) {
  final ext = fileName.toLowerCase().split('.').last;
  switch (ext) {
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
    case 'gif':
      return 'image/gif';
    case 'webp':
      return 'image/webp';
    default:
      return 'application/octet-stream';
  }
}

/// 发现上传服务
Future<String?> _discoverUploadService(Whixp client, String domain) async {
  final iq = IQ(generateID: true)
    ..type = 'get'
    ..to = JabberID(domain);

  final query = Node('query');
  query.addAttribute('xmlns', 'http://jabber.org/protocol/disco#items');
  iq.any = query;

  final completer = Completer<String?>();

  await iq.send(
    callback: (resultIQ) {
      String? uploadService;

      // disco#items 响应被解析为 payload (Stanza)，不是 any (Node)
      // 需要将 payload 转为 XML 再解析
      if (resultIQ.payload != null) {
        final payloadXml = resultIQ.payload!.toXML();

        // 遍历 childElements 查找 item 元素
        for (final item in payloadXml.childElements) {
          if (item.localName == 'item') {
            final jid = item.getAttribute('jid') ?? '';
            if (jid.contains('upload') || jid.contains('http')) {
              uploadService = jid;
              break;
            }
          }
        }
      } else if (resultIQ.any != null) {
        // 备用：如果是 Node 类型
        for (final node in resultIQ.any!.nodes) {
          if (node.name == 'item') {
            final jid = node.attributes['jid'] ?? '';
            if (jid.contains('upload') || jid.contains('http')) {
              uploadService = jid;
              break;
            }
          }
        }
      }

      completer.complete(uploadService);
    },
    failureCallback: (error) {
      log('服务发现失败: ${error.text}');
      completer.complete(null);
    },
    timeout: 10,
  );

  return completer.future;
}

/// 上传槽位信息
class UploadSlot {
  final String putUrl;
  final String getUrl;
  final Map<String, String> headers;

  UploadSlot({
    required this.putUrl,
    required this.getUrl,
    this.headers = const {},
  });
}

/// 请求上传槽位
Future<UploadSlot?> _requestUploadSlot(
  Whixp client,
  String uploadService,
  String fileName,
  int fileSize,
  String contentType,
) async {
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

  final completer = Completer<UploadSlot?>();

  await iq.send(
    callback: (resultIQ) {
      String? putUrl;
      String? getUrl;
      final headers = <String, String>{};

      // 优先检查 payload（slot 可能被解析为 Stanza）
      if (resultIQ.payload != null) {
        final payloadXml = resultIQ.payload!.toXML();
        log('DEBUG: payload.localName = ${payloadXml.localName}');

        if (payloadXml.localName == 'slot') {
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
        }
      }

      // 备用：检查 any（可能是 Node 格式）
      if (putUrl == null && resultIQ.any != null && resultIQ.any!.name == 'slot') {
        for (final node in resultIQ.any!.nodes) {
          if (node.name == 'put') {
            putUrl = node.attributes['url'];
            for (final header in node.nodes) {
              if (header.name == 'header') {
                final name = header.attributes['name'];
                final value = header.content;
                if (name != null && value != null) {
                  headers[name] = value;
                }
              }
            }
          } else if (node.name == 'get') {
            getUrl = node.attributes['url'];
          }
        }
      }

      if (putUrl != null && getUrl != null) {
        completer.complete(UploadSlot(
          putUrl: putUrl,
          getUrl: getUrl,
          headers: headers,
        ));
        return;
      }

      completer.complete(null);
    },
    failureCallback: (error) {
      log('请求槽位失败: ${error.text}');
      completer.complete(null);
    },
    timeout: 15,
  );

  return completer.future;
}

/// 上传文件（支持自签名证书）
Future<bool> _uploadFile(
  String putUrl,
  List<int> fileBytes,
  String contentType,
  Map<String, String> extraHeaders,
) async {
  try {
    log('正在上传... (${fileBytes.length} bytes)');
    log('URL: $putUrl');

    // 创建支持自签名证书的 HttpClient
    final httpClient = HttpClient()
      ..badCertificateCallback = (cert, host, port) => true;

    final uri = Uri.parse(putUrl);
    final request = await httpClient.putUrl(uri);

    // 设置 headers
    request.headers.contentType = ContentType.parse(contentType);
    request.contentLength = fileBytes.length;
    for (final entry in extraHeaders.entries) {
      request.headers.set(entry.key, entry.value);
    }

    log('Headers: Content-Type=$contentType, Content-Length=${fileBytes.length}');

    // 写入数据
    request.add(fileBytes);

    // 获取响应
    final response = await request.close();

    log('上传响应: ${response.statusCode} ${response.reasonPhrase}');

    // 读取响应体
    final body = await response.transform(utf8.decoder).join();
    if (body.isNotEmpty) {
      log('响应内容: $body');
    }

    httpClient.close();

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return true;
    } else {
      return false;
    }
  } catch (e, stack) {
    log('上传异常: $e');
    log('Stack: $stack');
    return false;
  }
}

/// 发送图片消息
Future<void> _sendImageMessage(
  Whixp client,
  String to,
  String imageUrl,
  String fileName,
) async {
  final message = Message(body: imageUrl)
    ..to = JabberID(to)
    ..type = 'chat'
    ..id = generateMessageId('image');

  // 添加 OOB (Out of Band) 元素 - XEP-0066
  // MessageExtension 继承 Node，用于添加自定义扩展
  final oob = MessageExtension('x');
  oob.addAttribute('xmlns', 'jabber:x:oob');

  // Node 的 content 在构造函数中传入
  final urlNode = Node('url', content: imageUrl);
  final descNode = Node('desc', content: fileName);

  // 使用 nodes.add() 添加子节点
  oob.nodes.add(urlNode);
  oob.nodes.add(descNode);

  // 使用 addExtension 添加到消息
  message.addExtension(oob);

  log('发送图片消息到 $to');
  log('图片URL: $imageUrl');

  client.send(message);

  await Future.delayed(const Duration(seconds: 1));
}
