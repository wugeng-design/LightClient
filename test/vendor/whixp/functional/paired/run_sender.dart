#!/usr/bin/env dart
/// 配对测试 - 发送端
///
/// 用法：
/// 1. 先在终端1运行：dart run_receiver.dart
/// 2. 等待显示"等待消息..."后
/// 3. 在终端2运行：dart run_sender.dart
///
/// 支持的测试类型：
/// --type text       发送文本消息 (默认)
/// --type emoji      发送Emoji和特殊字符
/// --type large      发送大消息(10KB)
/// --type image      发送图片URL (OOB)
/// --type all        依次发送所有类型

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import 'package:whixp/src/stanza/node.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    print('''
${Colors.bold}配对测试 - 发送端${Colors.reset}

${Colors.cyan}用法：${Colors.reset}
  1. 先启动接收端：dart run_receiver.dart
  2. 等待显示"等待消息..."
  3. 启动发送端：dart run_sender.dart [选项]

${Colors.cyan}选项：${Colors.reset}
  --type <类型>     消息类型: text, emoji, large, image, all (默认: text)
  --message <内容>  自定义消息内容 (仅 text 类型)
  --delay <毫秒>    发送间隔 (默认: 1000)
  --help            显示帮助

${Colors.cyan}消息类型：${Colors.reset}
  text   - 普通文本消息
  emoji  - Emoji和特殊字符 (中文、日文、表情)
  large  - 大消息 (10KB)
  image  - 图片URL (OOB格式)
  all    - 依次发送所有类型
''');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);

  // 解析参数
  String type = 'text';
  String? customMessage;
  int delay = 1000;

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--type' && i + 1 < args.length) {
      type = args[i + 1];
    }
    if (args[i] == '--message' && i + 1 < args.length) {
      customMessage = args[i + 1];
    }
    if (args[i] == '--delay' && i + 1 < args.length) {
      delay = int.parse(args[i + 1]);
    }
  }

  printSection('配对测试 - 发送端');
  log('发送方: ${config.senderJid}');
  log('接收方: ${config.receiverJid}');
  log('消息类型: $type');
  print('');

  Whixp? client;

  try {
    // 连接
    printSubSection('步骤 1: 连接服务器');
    client = await connectSender(config);
    logSuccess('已连接为 ${config.senderJid}');

    // 准备消息
    final messages = _prepareMessages(type, customMessage, config);

    // 发送消息
    printSubSection('步骤 2: 发送消息');
    log('将发送 ${messages.length} 条消息');
    print('');

    for (var i = 0; i < messages.length; i++) {
      final msgInfo = messages[i];

      print('${Colors.cyan}━━━ 发送消息 #${i + 1}/${messages.length} ━━━${Colors.reset}');
      print('${Colors.bold}类型:${Colors.reset} ${msgInfo['type']}');
      print('${Colors.bold}消息ID:${Colors.reset} ${msgInfo['id']}');

      final bodyPreview = (msgInfo['body'] as String).length > 100
          ? '${(msgInfo['body'] as String).substring(0, 100)}...'
          : msgInfo['body'];
      print('${Colors.bold}内容:${Colors.reset} $bodyPreview');

      // 创建并发送消息
      final message = Message(body: msgInfo['body'] as String);
      message.to = JabberID(config.receiverJid);
      message.type = 'chat';
      message.id = msgInfo['id'] as String;

      // 如果是图片消息，添加 OOB 元素
      if (msgInfo['type'] == 'image' && msgInfo['oobUrl'] != null) {
        final oob = MessageExtension('x');
        oob.addAttribute('xmlns', 'jabber:x:oob');

        // Node 的 content 在构造函数中传入
        final urlNode = Node('url', content: msgInfo['oobUrl'] as String);
        oob.nodes.add(urlNode);

        final descNode = Node('desc', content: msgInfo['desc'] as String? ?? 'image');
        oob.nodes.add(descNode);

        message.extensions.add(oob);
        print('${Colors.bold}OOB URL:${Colors.reset} ${msgInfo['oobUrl']}');
      }

      client.send(message);
      logSuccess('已发送');

      if (i < messages.length - 1) {
        await Future.delayed(Duration(milliseconds: delay));
      }
      print('');
    }

    // 等待确认
    await Future.delayed(const Duration(seconds: 2));

    printSubSection('发送完成');
    logSuccess('共发送 ${messages.length} 条消息');
    logInfo('请检查接收端是否收到消息');

  } catch (e) {
    logError('错误: $e');
    exit(1);
  } finally {
    await disconnectSafely(client);
  }

  exit(0);
}

/// 准备要发送的消息列表
List<Map<String, dynamic>> _prepareMessages(
  String type,
  String? customMessage,
  TestConfig config,
) {
  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final messages = <Map<String, dynamic>>[];

  switch (type) {
    case 'text':
      messages.add({
        'type': 'text',
        'id': 'text-$timestamp',
        'body': customMessage ?? '这是一条测试消息 - $timestamp',
      });
      break;

    case 'emoji':
      messages.add({
        'type': 'emoji',
        'id': 'emoji-$timestamp',
        'body': '表情测试 😀🎉👍❤️🔥 中文测试 日本語テスト Special: @#\$%^&*()',
      });
      break;

    case 'large':
      // 生成 10KB 消息
      final sb = StringBuffer();
      sb.writeln('=== 大消息测试 (10KB) ===');
      sb.writeln('时间戳: $timestamp');
      sb.writeln('');
      for (var i = 0; i < 150; i++) {
        sb.writeln('行 ${i + 1}: 这是第 ${i + 1} 行内容，用于测试大消息的传输。' * 2);
      }
      messages.add({
        'type': 'large',
        'id': 'large-$timestamp',
        'body': sb.toString(),
      });
      break;

    case 'image':
      const imageUrl = 'https://example.com/test-image.jpg';
      messages.add({
        'type': 'image',
        'id': 'image-$timestamp',
        'body': imageUrl,
        'oobUrl': imageUrl,
        'desc': 'test-image.jpg',
      });
      break;

    case 'all':
      // 发送所有类型
      messages.add({
        'type': 'text',
        'id': 'text-$timestamp',
        'body': '文本消息测试 - $timestamp',
      });
      messages.add({
        'type': 'emoji',
        'id': 'emoji-$timestamp',
        'body': '表情测试 😀🎉👍❤️🔥 中文 日本語',
      });

      // 5KB 大消息
      final sb = StringBuffer();
      sb.writeln('=== 大消息测试 ===');
      for (var i = 0; i < 75; i++) {
        sb.writeln('行 ${i + 1}: 测试内容 ' * 3);
      }
      messages.add({
        'type': 'large',
        'id': 'large-$timestamp',
        'body': sb.toString(),
      });

      messages.add({
        'type': 'image',
        'id': 'image-$timestamp',
        'body': 'https://example.com/image.jpg',
        'oobUrl': 'https://example.com/image.jpg',
        'desc': 'image.jpg',
      });
      break;

    default:
      messages.add({
        'type': 'text',
        'id': 'text-$timestamp',
        'body': customMessage ?? '默认测试消息',
      });
  }

  return messages;
}
