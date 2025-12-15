#!/usr/bin/env dart
/// 配对测试 - 群聊接收端
///
/// 用法：
/// 1. 先运行：dart run_groupchat_receiver.dart
/// 2. 再运行：dart run_groupchat_sender.dart

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    print('''
${Colors.bold}配对测试 - 群聊接收端${Colors.reset}

${Colors.cyan}用法：${Colors.reset}
  1. 先启动接收端：dart run_groupchat_receiver.dart
  2. 再启动发送端：dart run_groupchat_sender.dart

${Colors.cyan}选项：${Colors.reset}
  --timeout <秒>    超时时间 (默认: 60)
  --nickname <名称>  接收方昵称 (默认: Receiver)
''');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);

  int timeout = 60;
  String nickname = 'Receiver';

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--timeout' && i + 1 < args.length) {
      timeout = int.parse(args[i + 1]);
    }
    if (args[i] == '--nickname' && i + 1 < args.length) {
      nickname = args[i + 1];
    }
  }

  final roomJid = '${config.mucRoom}@${config.mucService}';

  printSection('配对测试 - 群聊接收端');
  log('用户: ${config.receiverJid}');
  log('房间: $roomJid');
  log('昵称: $nickname');
  print('');

  Whixp? client;
  final receivedMessages = <Message>[];
  final presenceEvents = <String>[];
  final messageCompleter = Completer<void>();

  try {
    // 连接
    printSubSection('步骤 1: 连接服务器');
    client = await connectReceiver(config);
    logSuccess('已连接');

    // 监听 presence (成员加入/离开)
    client.addEventHandler<Presence>('presence', (presence) {
      if (presence == null) return presence;

      final from = presence.from?.toString() ?? '';
      if (from.startsWith(roomJid)) {
        final memberNick = presence.from?.resource ?? 'unknown';
        final type = presence.type ?? 'available';

        if (type == 'unavailable') {
          presenceEvents.add('👋 $memberNick 离开了房间');
        } else {
          presenceEvents.add('👤 $memberNick 加入了房间');
        }
        print('${Colors.yellow}[群成员] ${presenceEvents.last}${Colors.reset}');
      }
      return presence;
    });

    // 监听群消息
    client.addEventHandler<Message>('message', (message) {
      if (message == null) return message;

      // 只处理群聊消息
      if (message.type != 'groupchat') return message;

      final from = message.from?.toString() ?? '';
      if (!from.startsWith(roomJid)) return message;

      receivedMessages.add(message);

      print('');
      print('${Colors.green}━━━ 收到群消息 #${receivedMessages.length} ━━━${Colors.reset}');
      print('${Colors.bold}发送者:${Colors.reset} ${message.from?.resource ?? "unknown"}');
      print('${Colors.bold}消息ID:${Colors.reset} ${message.id ?? "无"}');
      print('${Colors.bold}内容:${Colors.reset} ${message.body ?? "(空)"}');

      if (!messageCompleter.isCompleted) {
        messageCompleter.complete();
      }

      return message;
    });

    // 加入房间
    printSubSection('步骤 2: 加入房间');
    final joinPresence = Presence();
    joinPresence.to = JabberID('$roomJid/$nickname');
    client.send(joinPresence);

    await Future.delayed(const Duration(seconds: 2));
    logSuccess('已加入房间');

    // 等待消息
    printSubSection('步骤 3: 等待群消息');
    print('');
    print('${Colors.yellow}════════════════════════════════════════${Colors.reset}');
    print('${Colors.yellow}  请在另一个终端运行 run_groupchat_sender.dart${Colors.reset}');
    print('${Colors.yellow}════════════════════════════════════════${Colors.reset}');
    print('');

    await messageCompleter.future.timeout(
      Duration(seconds: timeout),
      onTimeout: () {
        if (receivedMessages.isEmpty) {
          throw TimeoutException('等待群消息超时');
        }
      },
    );

    // 汇总
    printSubSection('测试结果');
    logSuccess('收到 ${receivedMessages.length} 条群消息');
    log('成员事件: ${presenceEvents.length} 个');

  } on TimeoutException catch (e) {
    logError(e.message ?? '超时');
    exit(1);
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
