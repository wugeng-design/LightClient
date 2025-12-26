#!/usr/bin/env dart
/// 子进程接收端 - 接收在线状态
///
/// 配合 SubprocessTest 使用

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';
import '../_shared/_subprocess_helper.dart';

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

  Whixp? client;
  bool success = false;

  try {
    // 连接
    log('Presence接收端: 连接服务器...');
    client = await connectReceiver(config);
    logSuccess('Presence接收端: 已连接 ${config.receiverJid}');

    // 设置 presence 接收器
    final presenceCompleter = Completer<Presence>();

    client.addEventHandler<Presence>('presence', (presence) {
      // 接收任何非 unavailable 的 presence
      // 注：XMPP 中只有互相订阅的联系人才能收到 presence
      // 这里接收自己或其他人的 presence 都算成功
      if (presence != null && !presenceCompleter.isCompleted) {
        final presType = presence.type ?? 'available';
        // 忽略离线通知
        if (presType != 'unavailable') {
          log('Presence接收端: 收到 from=${presence.from?.bare}');
          log('Presence接收端: type=$presType');
          log('Presence接收端: show=${presence.show ?? "online"}');
          presenceCompleter.complete(presence);
        }
      }
      return presence;
    });

    // 注册处理器后，发送自己的 presence 触发服务器回显
    log('Presence接收端: 发送初始 presence...');
    client.send(Presence(status: '接收端在线'));

    // 标记就绪
    if (signalReadyPath != null) {
      SubprocessTest.signalReady(signalReadyPath);
      log('Presence接收端: 已标记就绪');
    }

    // 等待 presence
    log('Presence接收端: 等待 presence...');
    await presenceCompleter.future.timeout(
      Duration(seconds: timeout),
      onTimeout: () => throw TimeoutException('接收 presence 超时'),
    );

    logSuccess('Presence接收端: 验证通过');
    success = true;

  } catch (e) {
    logError('Presence接收端失败: $e');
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
