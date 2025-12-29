#!/usr/bin/env dart
/// 子进程接收端 - 接收文本消息
///
/// 配合 SubprocessTest 使用，通过信号文件协调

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
  String? expectedContent;

  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--timeout' && i + 1 < args.length) {
      timeout = int.parse(args[i + 1]);
    }
    if (args[i] == '--expect' && i + 1 < args.length) {
      expectedContent = args[i + 1];
    }
  }

  Whixp? client;
  bool success = false;

  try {
    // 连接
    log('接收端: 连接服务器...');
    client = await connectReceiver(config);
    logSuccess('接收端: 已连接 ${config.receiverJid}');

    // 设置消息接收器
    final messageCompleter = Completer<Message>();

    client.addEventHandler<Message>('message', (message) {
      // 接收任何带 body 的 chat 消息
      final body = message?.body;
      if (body != null &&
          body.isNotEmpty &&
          !messageCompleter.isCompleted) {
        log('接收端: 收到消息 from=${message?.from?.bare} body=$body');
        messageCompleter.complete(message!);
      }
      return message;
    });

    // 标记就绪
    if (signalReadyPath != null) {
      SubprocessTest.signalReady(signalReadyPath);
      log('接收端: 已标记就绪');
    }

    // 等待消息
    log('接收端: 等待消息...');
    final received = await messageCompleter.future.timeout(
      Duration(seconds: timeout),
      onTimeout: () => throw TimeoutException('接收消息超时'),
    );

    // 验证
    log('接收端: 收到内容: ${received.body}');

    if (expectedContent != null && received.body != expectedContent) {
      throw Exception('消息内容不匹配: 期望="$expectedContent", 收到="${received.body}"');
    }

    logSuccess('接收端: 验证通过');
    success = true;

  } catch (e) {
    logError('接收端失败: $e');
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
