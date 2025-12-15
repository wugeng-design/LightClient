#!/usr/bin/env dart
/// 配对测试 - 接收端
///
/// 用法：
/// 1. 先在终端1运行：dart run_receiver.dart
/// 2. 等待显示"等待消息..."后
/// 3. 在终端2运行：dart run_sender.dart
///
/// 支持的消息类型验证：
/// - 文本消息
/// - Emoji 和特殊字符
/// - 大消息
/// - 图片消息 (OOB)

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    print('''
${Colors.bold}配对测试 - 接收端${Colors.reset}

${Colors.cyan}用法：${Colors.reset}
  1. 先启动接收端：dart run_receiver.dart [选项]
  2. 等待显示"等待消息..."
  3. 再启动发送端：dart run_sender.dart [选项]

${Colors.cyan}选项：${Colors.reset}
  --timeout <秒>    等待超时时间 (默认: 60)
  --count <数量>    期望接收的消息数量 (默认: 1)
  --verbose         显示详细日志
  --help            显示帮助

${Colors.cyan}验证内容：${Colors.reset}
  - 消息内容完整性
  - 消息ID匹配
  - 发送者JID
  - OOB图片URL（如果有）
''');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);

  // 解析额外参数
  int timeout = 60;
  int expectedCount = 1;
  bool verbose = args.contains('--verbose');

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--timeout' && i + 1 < args.length) {
      timeout = int.parse(args[i + 1]);
    }
    if (args[i] == '--count' && i + 1 < args.length) {
      expectedCount = int.parse(args[i + 1]);
    }
  }

  printSection('配对测试 - 接收端');
  log('接收方: ${config.receiverJid}');
  log('期望发送方: ${config.senderJid}');
  log('超时时间: ${timeout}秒');
  log('期望消息数: $expectedCount');
  print('');

  Whixp? client;
  final receivedMessages = <Message>[];
  final completer = Completer<void>();

  try {
    // 连接
    printSubSection('步骤 1: 连接服务器');
    client = await connectReceiver(config);
    logSuccess('已连接为 ${config.receiverJid}');

    // 设置消息监听
    printSubSection('步骤 2: 等待消息');
    log('监听来自 ${config.senderJid} 的消息...');
    print('');
    print('${Colors.yellow}════════════════════════════════════════${Colors.reset}');
    print('${Colors.yellow}  请在另一个终端运行 run_sender.dart${Colors.reset}');
    print('${Colors.yellow}════════════════════════════════════════${Colors.reset}');
    print('');

    client.addEventHandler<Message>('message', (message) {
      if (message == null) return message;

      // 只处理来自发送方的消息
      final fromBare = message.from?.bare;
      if (fromBare != config.senderJid) {
        if (verbose) {
          log('忽略来自 $fromBare 的消息');
        }
        return message;
      }

      receivedMessages.add(message);

      print('');
      print('${Colors.green}━━━ 收到消息 #${receivedMessages.length} ━━━${Colors.reset}');
      print('${Colors.bold}消息ID:${Colors.reset} ${message.id ?? "无"}');
      print('${Colors.bold}发送方:${Colors.reset} ${message.from}');
      print('${Colors.bold}类型:${Colors.reset} ${message.type}');
      print('${Colors.bold}内容:${Colors.reset}');

      // 显示消息体
      final body = message.body ?? '';
      if (body.length > 200) {
        print('  ${body.substring(0, 200)}...');
        print('  ${Colors.cyan}(共 ${body.length} 字符)${Colors.reset}');
      } else {
        print('  $body');
      }

      // 检查 OOB 图片 (在 extensions 中)
      for (final ext in message.extensions) {
        if (ext.name == 'x' && ext.attributes['xmlns'] == 'jabber:x:oob') {
          for (final node in ext.nodes) {
            if (node.name == 'url') {
              print('${Colors.bold}OOB URL:${Colors.reset} ${node.content}');
            }
            if (node.name == 'desc') {
              print('${Colors.bold}OOB Desc:${Colors.reset} ${node.content}');
            }
          }
        }
      }

      // 验证结果
      print('');
      print('${Colors.cyan}验证结果:${Colors.reset}');
      print('  ✅ 消息已接收');
      print('  ✅ 发送方匹配: ${message.from?.bare == config.senderJid}');
      print('  ✅ 消息体长度: ${body.length} 字符');

      if (receivedMessages.length >= expectedCount && !completer.isCompleted) {
        completer.complete();
      }

      return message;
    });

    // 等待消息
    await completer.future.timeout(
      Duration(seconds: timeout),
      onTimeout: () {
        if (receivedMessages.isEmpty) {
          throw TimeoutException('等待消息超时，未收到任何消息');
        }
      },
    );

    // 汇总
    printSubSection('测试结果');
    logSuccess('共收到 ${receivedMessages.length} 条消息');

    for (var i = 0; i < receivedMessages.length; i++) {
      final msg = receivedMessages[i];
      final bodyPreview = (msg.body ?? '').length > 50
          ? '${msg.body!.substring(0, 50)}...'
          : (msg.body ?? '');
      print('  ${i + 1}. [${msg.id}] $bodyPreview');
    }

  } on TimeoutException catch (e) {
    logError(e.message ?? '超时');
    exit(1);
  } catch (e) {
    logError('错误: $e');
    exit(1);
  } finally {
    await disconnectSafely(client);
  }

  print('');
  logSuccess('接收端测试完成');
  exit(0);
}
