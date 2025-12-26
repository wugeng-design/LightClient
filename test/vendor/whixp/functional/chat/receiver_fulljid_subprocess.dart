#!/usr/bin/env dart
/// 子进程接收端 - 使用 Full JID 协调
///
/// 解决共享账号多资源问题：
/// 1. 接收端连接后将 Full JID 写入信号文件
/// 2. 发送端读取该文件，发送到指定资源
/// 3. 确保消息投递到正确的接收端

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import 'package:whixp/src/transport.dart';
import '../_shared/test_utils.dart';
import '../_shared/_subprocess_helper.dart';

Future<void> main(List<String> args) async {
  final config = TestConfig.fromArgs(args);

  // 获取信号文件路径
  final signalReadyPath = SubprocessTest.getSignalPath(args, '--signal-ready');
  final signalDonePath = SubprocessTest.getSignalPath(args, '--signal-done');
  final jidFilePath = SubprocessTest.getSignalPath(args, '--jid-file');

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
    log('FullJID接收端: 连接服务器...');
    client = await connectReceiver(config);
    logSuccess('FullJID接收端: 已连接 ${config.receiverJid}');

    // 获取完整 JID（含 resource）
    final boundJID = Transport.instance().boundJID;
    final fullJid = boundJID?.full ?? boundJID.toString();
    log('FullJID接收端: 完整JID = $fullJid');

    // 写入 JID 文件供发送端读取
    if (jidFilePath != null) {
      File(jidFilePath).writeAsStringSync(fullJid);
      log('FullJID接收端: 已写入 JID 到文件');
    }

    // 设置消息接收器
    final messageCompleter = Completer<Message>();

    client.addEventHandler<Message>('message', (message) {
      final body = message?.body;
      if (body != null && body.isNotEmpty && !messageCompleter.isCompleted) {
        log('FullJID接收端: 收到消息 from=${message?.from?.bare}');
        log('FullJID接收端: 消息长度=${body.length}');
        messageCompleter.complete(message!);
      }
      return message;
    });

    // 标记就绪
    if (signalReadyPath != null) {
      SubprocessTest.signalReady(signalReadyPath);
      log('FullJID接收端: 已标记就绪');
    }

    // 等待消息
    log('FullJID接收端: 等待消息...');
    final received = await messageCompleter.future.timeout(
      Duration(seconds: timeout),
      onTimeout: () => throw TimeoutException('接收消息超时'),
    );

    log('FullJID接收端: 收到内容长度: ${received.body?.length ?? 0}');
    logSuccess('FullJID接收端: 验证通过');
    success = true;

  } catch (e) {
    logError('FullJID接收端失败: $e');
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
