#!/usr/bin/env dart
/// 配对测试 - 在线状态接收端
///
/// 用法：
/// 1. 先运行：dart run_presence_receiver.dart
/// 2. 再运行：dart run_presence_sender.dart

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('run_presence_receiver.dart', '配对测试 - 接收在线状态');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);

  int timeout = 60;
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--timeout' && i + 1 < args.length) {
      timeout = int.parse(args[i + 1]);
    }
  }

  printSection('配对测试 - 在线状态接收端');
  log('接收方: ${config.receiverJid}');
  log('监听: ${config.senderJid} 的状态变化');
  log('超时: ${timeout}秒');
  print('');

  Whixp? client;
  final receivedPresences = <Presence>[];
  final completer = Completer<void>();

  try {
    printSubSection('步骤 1: 连接服务器');
    client = await connectReceiver(config);
    logSuccess('已连接');

    printSubSection('步骤 2: 等待在线状态');
    print('');
    print('${Colors.yellow}════════════════════════════════════════${Colors.reset}');
    print('${Colors.yellow}  请在另一个终端运行 run_presence_sender.dart${Colors.reset}');
    print('${Colors.yellow}════════════════════════════════════════${Colors.reset}');
    print('');

    client.addEventHandler<Presence>('presence', (presence) {
      if (presence == null) return presence;

      final fromBare = presence.from?.bare;
      if (fromBare != config.senderJid) {
        return presence;
      }

      receivedPresences.add(presence);

      print('');
      print('${Colors.green}━━━ 收到状态 #${receivedPresences.length} ━━━${Colors.reset}');
      print('${Colors.bold}来自:${Colors.reset} ${presence.from}');
      print('${Colors.bold}类型:${Colors.reset} ${presence.type ?? "available"}');
      print('${Colors.bold}Show:${Colors.reset} ${presence.show ?? "online"}');
      print('${Colors.bold}状态:${Colors.reset} ${presence.status ?? "(无)"}');

      if (!completer.isCompleted) {
        completer.complete();
      }

      return presence;
    });

    await completer.future.timeout(
      Duration(seconds: timeout),
      onTimeout: () {
        if (receivedPresences.isEmpty) {
          throw TimeoutException('等待超时，未收到状态');
        }
      },
    );

    printSubSection('测试结果');
    logSuccess('共收到 ${receivedPresences.length} 个状态更新');

  } on TimeoutException catch (e) {
    logError(e.message ?? '超时');
    exit(1);
  } catch (e) {
    logError('错误: $e');
    exit(1);
  } finally {
    await disconnectSafely(client);
  }

  exit(0);
}
