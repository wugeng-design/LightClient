#!/usr/bin/env dart
/// 单聊 - 图片消息测试
///
/// 测试内容：
/// 1. 发送 OOB 图片消息 (XEP-0066)
/// 2. 发送简单图片 URL
/// 3. 验证消息 XML 格式
///
/// 注意：实际图片上传需要 XEP-0363 HTTP File Upload
/// 此测试仅验证消息格式和发送功能

import 'dart:io';
import 'package:whixp/whixp.dart';
import 'package:whixp/src/stanza/message.dart';
import 'package:whixp/src/stanza/node.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_image.dart', '测试单聊图片消息发送');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('单聊 - 图片消息');

  runner.printHeader();
  config.printConfig();

  // ============================================================
  // 测试 1: 发送 OOB 图片消息 (XEP-0066)
  // ============================================================
  await runner.runTest('1. 发送 OOB 图片消息 (XEP-0066)', () async {
    final sender = await connectSender(config);

    try {
      // 模拟图片 URL（实际应从 XEP-0363 上传获得）
      const imageUrl = 'https://httpbin.org/image/jpeg';
      const imageDesc = 'Test image from httpbin';

      final message = Message(body: imageUrl)
        ..to = JabberID(config.receiverJid)
        ..type = 'chat'
        ..id = generateMessageId('oob-image');

      // 使用 MessageExtension 添加 OOB 元素 - XEP-0066
      final oob = MessageExtension('x');
      oob.addAttribute('xmlns', 'jabber:x:oob');

      // Node 的 content 在构造函数中传入
      final urlNode = Node('url', content: imageUrl);
      final descNode = Node('desc', content: imageDesc);

      // 使用 nodes.add() 添加子节点
      oob.nodes.add(urlNode);
      oob.nodes.add(descNode);

      // 使用 addExtension 添加到消息
      message.addExtension(oob);

      log('发送 OOB 图片消息:');
      log('  接收方: ${config.receiverJid}');
      log('  URL: $imageUrl');
      log('  描述: $imageDesc');

      // 验证 XML 格式
      final xml = message.toXML().toString();
      log('');
      log('生成的 XML:');
      log('  $xml');

      // 检查关键元素
      final hasOobNs = xml.contains('jabber:x:oob');
      final hasUrl = xml.contains(imageUrl);
      final hasDesc = xml.contains(imageDesc);

      log('');
      log('格式检查:');
      log('  ${hasOobNs ? "✅" : "❌"} OOB 命名空间');
      log('  ${hasUrl ? "✅" : "❌"} URL 元素');
      log('  ${hasDesc ? "✅" : "❌"} 描述元素');

      if (!hasOobNs || !hasUrl) {
        logError('XML 格式不完整');
        return;
      }

      sender.send(message);
      await Future.delayed(const Duration(seconds: 1));

      logSuccess('OOB 图片消息已发送');
    } finally {
      await disconnectSafely(sender);
    }
  });

  // ============================================================
  // 测试 2: 发送简单图片 URL
  // ============================================================
  await runner.runTest('2. 发送简单图片 URL', () async {
    final sender = await connectSender(config);

    try {
      // 最简单的方式：直接发送 URL，让客户端自动识别
      const imageUrl = 'https://httpbin.org/image/png';

      final message = createTextMessage(
        to: config.receiverJid,
        body: imageUrl,
        id: generateMessageId('simple-image'),
      );

      log('发送简单图片 URL:');
      log('  接收方: ${config.receiverJid}');
      log('  URL: $imageUrl');

      sender.send(message);
      await Future.delayed(const Duration(seconds: 1));

      logSuccess('简单图片 URL 消息已发送');
      logInfo('大多数客户端会自动识别并渲染为图片');
    } finally {
      await disconnectSafely(sender);
    }
  });

  // ============================================================
  // 测试 3: 发送多图片消息
  // ============================================================
  await runner.runTest('3. 发送多图片消息', () async {
    final sender = await connectSender(config);

    try {
      const images = [
        'https://httpbin.org/image/jpeg',
        'https://httpbin.org/image/png',
        'https://httpbin.org/image/webp',
      ];

      final message = Message(body: images.join('\n'))
        ..to = JabberID(config.receiverJid)
        ..type = 'chat'
        ..id = generateMessageId('multi-image');

      // 为每个图片添加 OOB 元素
      // 注意：XEP-0066 支持多个 x 元素
      for (var i = 0; i < images.length; i++) {
        final oob = MessageExtension('x');
        oob.addAttribute('xmlns', 'jabber:x:oob');
        oob.nodes.add(Node('url', content: images[i]));
        oob.nodes.add(Node('desc', content: 'Image ${i + 1}'));
        message.addExtension(oob);
      }

      log('发送多图片消息:');
      log('  接收方: ${config.receiverJid}');
      for (var i = 0; i < images.length; i++) {
        log('  图片 ${i + 1}: ${images[i]}');
      }

      sender.send(message);
      await Future.delayed(const Duration(seconds: 1));

      logSuccess('多图片消息已发送 (${images.length} 张)');
    } finally {
      await disconnectSafely(sender);
    }
  });

  // ============================================================
  // 测试 4: 发送带文件信息的图片
  // ============================================================
  await runner.runTest('4. 发送带文件信息的图片', () async {
    final sender = await connectSender(config);

    try {
      const imageUrl = 'https://httpbin.org/image/jpeg';
      const fileName = 'photo.jpg';
      const fileSize = 102400; // 100KB
      const mimeType = 'image/jpeg';

      final message = Message(body: imageUrl)
        ..to = JabberID(config.receiverJid)
        ..type = 'chat'
        ..id = generateMessageId('file-info-image');

      // OOB 元素
      final oob = MessageExtension('x');
      oob.addAttribute('xmlns', 'jabber:x:oob');
      oob.nodes.add(Node('url', content: imageUrl));
      oob.nodes.add(Node('desc', content: fileName));
      message.addExtension(oob);

      // 添加文件元数据 (使用自定义扩展)
      final fileMeta = MessageExtension('file-info');
      fileMeta.addAttribute('xmlns', 'urn:xmpp:file:metadata:0');
      fileMeta.addAttribute('name', fileName);
      fileMeta.addAttribute('size', fileSize.toString());
      fileMeta.addAttribute('type', mimeType);
      message.addExtension(fileMeta);

      log('发送带文件信息的图片:');
      log('  文件名: $fileName');
      log('  大小: ${fileSize / 1024} KB');
      log('  类型: $mimeType');
      log('  URL: $imageUrl');

      sender.send(message);
      await Future.delayed(const Duration(seconds: 1));

      logSuccess('带文件信息的图片消息已发送');
    } finally {
      await disconnectSafely(sender);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
