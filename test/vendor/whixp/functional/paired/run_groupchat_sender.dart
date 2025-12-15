#!/usr/bin/env dart
/// 配对测试 - 群聊发送端
///
/// 用法：
/// 1. 先运行：dart run_groupchat_receiver.dart
/// 2. 再运行：dart run_groupchat_sender.dart

import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    print('''
${Colors.bold}配对测试 - 群聊发送端${Colors.reset}

${Colors.cyan}用法：${Colors.reset}
  1. 先启动接收端：dart run_groupchat_receiver.dart
  2. 再启动发送端：dart run_groupchat_sender.dart

${Colors.cyan}选项：${Colors.reset}
  --nickname <名称>  发送方昵称 (默认: Sender)
  --count <数量>     发送消息数量 (默认: 3)
  --delay <毫秒>     发送间隔 (默认: 2000)
''');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);

  String nickname = 'Sender';
  int count = 3;
  int delay = 2000;

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--nickname' && i + 1 < args.length) {
      nickname = args[i + 1];
    }
    if (args[i] == '--count' && i + 1 < args.length) {
      count = int.parse(args[i + 1]);
    }
    if (args[i] == '--delay' && i + 1 < args.length) {
      delay = int.parse(args[i + 1]);
    }
  }

  final roomJid = '${config.mucRoom}@${config.mucService}';

  printSection('配对测试 - 群聊发送端');
  log('用户: ${config.senderJid}');
  log('房间: $roomJid');
  log('昵称: $nickname');
  log('消息数: $count');
  print('');

  Whixp? client;

  try {
    // 连接
    printSubSection('步骤 1: 连接服务器');
    client = await connectSender(config);
    logSuccess('已连接');

    // 加入房间
    printSubSection('步骤 2: 加入房间');
    final joinPresence = Presence();
    joinPresence.to = JabberID('$roomJid/$nickname');
    client.send(joinPresence);

    await Future.delayed(const Duration(seconds: 2));
    logSuccess('已加入房间');

    // 发送消息
    printSubSection('步骤 3: 发送群消息');
    final timestamp = DateTime.now().millisecondsSinceEpoch;

    for (var i = 1; i <= count; i++) {
      print('');
      print('${Colors.cyan}━━━ 发送消息 #$i/$count ━━━${Colors.reset}');

      final body = '群聊测试消息 $i - $timestamp';
      final msgId = 'groupchat-$i-$timestamp';

      print('${Colors.bold}消息ID:${Colors.reset} $msgId');
      print('${Colors.bold}内容:${Colors.reset} $body');

      final message = Message(body: body);
      message.to = JabberID(roomJid);
      message.type = 'groupchat';
      message.id = msgId;

      client.send(message);
      logSuccess('已发送');

      if (i < count) {
        await Future.delayed(Duration(milliseconds: delay));
      }
    }

    await Future.delayed(const Duration(seconds: 2));

    printSubSection('发送完成');
    logSuccess('共发送 $count 条群消息');
    logInfo('请检查接收端');

  } catch (e) {
    logError('错误: $e');
    exit(1);
  } finally {
    // 离开房间
    if (client != null) {
      final leavePresence = Presence();
      leavePresence.to = JabberID('$roomJid/$nickname');
      leavePresence.type = 'unavailable';
      client.send(leavePresence);
      await Future.delayed(const Duration(seconds: 1));
    }
    await disconnectSafely(client);
  }

  exit(0);
}
