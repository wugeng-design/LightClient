#!/usr/bin/env dart
/// 子进程接收端 - 接收群聊消息
///
/// 配合 SubprocessTest 使用

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import '../../_shared/test_utils.dart';
import '../../_shared/_subprocess_helper.dart';

Future<void> main(List<String> args) async {
  final config = TestConfig.fromArgs(args);

  // 获取信号文件路径
  final signalReadyPath = SubprocessTest.getSignalPath(args, '--signal-ready');
  final signalDonePath = SubprocessTest.getSignalPath(args, '--signal-done');

  // 解析额外参数
  int timeout = 30;

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--timeout' && i + 1 < args.length) {
      timeout = int.parse(args[i + 1]);
    }
  }

  final roomJid = '${config.mucRoom}@${config.mucService}';
  final nickname = 'Receiver';

  Whixp? client;
  bool success = false;

  try {
    // 连接
    log('群聊接收端: 连接服务器...');
    client = await connectReceiver(config);
    logSuccess('群聊接收端: 已连接 ${config.receiverJid}');

    // 加入房间
    log('群聊接收端: 加入房间 $roomJid...');
    final joinPresence = Presence();
    joinPresence.to = JabberID('$roomJid/$nickname');
    client.send(joinPresence);

    await Future.delayed(const Duration(seconds: 2));
    logSuccess('群聊接收端: 已加入房间');

    // 设置消息接收器
    final messageCompleter = Completer<Message>();

    client.addEventHandler<Message>('message', (message) {
      // 接收 groupchat 类型的消息
      // 注意: message.type 是 String，不是 MessageType enum
      if (message?.type == 'groupchat' &&
          message?.body != null &&
          !messageCompleter.isCompleted) {
        final body = message!.body!;
        // 排除系统消息和自己发的消息
        if (body.isNotEmpty && message.from?.resource != nickname) {
          log('群聊接收端: 收到消息 from=${message.from}');
          log('群聊接收端: 内容=$body');
          messageCompleter.complete(message);
        }
      }
      return message;
    });

    // 标记就绪
    if (signalReadyPath != null) {
      SubprocessTest.signalReady(signalReadyPath);
      log('群聊接收端: 已标记就绪');
    }

    // 等待消息
    log('群聊接收端: 等待群聊消息...');
    await messageCompleter.future.timeout(
      Duration(seconds: timeout),
      onTimeout: () => throw TimeoutException('接收群聊消息超时'),
    );

    logSuccess('群聊接收端: 验证通过');
    success = true;

  } catch (e) {
    logError('群聊接收端失败: $e');
    success = false;
  } finally {
    await disconnectSafely(client);

    // 标记完成
    if (signalDonePath != null) {
      SubprocessTest.signalDone(signalDonePath, success: success);
    }
  }

  exit(success ? 0 : 1);
}
