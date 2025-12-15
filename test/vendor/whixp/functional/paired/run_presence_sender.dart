#!/usr/bin/env dart
/// 配对测试 - 在线状态发送端
///
/// 用法：
/// 1. 先运行：dart run_presence_receiver.dart
/// 2. 再运行：dart run_presence_sender.dart

import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('run_presence_sender.dart', '配对测试 - 发送在线状态');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);

  printSection('配对测试 - 在线状态发送端');
  log('发送方: ${config.senderJid}');
  log('接收方: ${config.receiverJid}');
  print('');

  Whixp? client;

  try {
    printSubSection('步骤 1: 连接服务器');
    client = await connectSender(config);
    logSuccess('已连接');

    printSubSection('步骤 2: 发送状态');

    // 发送不同的状态
    final statuses = [
      {'show': 'away', 'status': '暂时离开 - 测试1'},
      {'show': 'dnd', 'status': '请勿打扰 - 测试2'},
      {'show': 'xa', 'status': '长时间离开 - 测试3'},
      {'show': null, 'status': '在线 - 测试4'},
    ];

    for (var i = 0; i < statuses.length; i++) {
      final s = statuses[i];
      print('');
      print('${Colors.cyan}━━━ 发送状态 #${i + 1}/${statuses.length} ━━━${Colors.reset}');
      print('${Colors.bold}Show:${Colors.reset} ${s['show'] ?? "online"}');
      print('${Colors.bold}状态:${Colors.reset} ${s['status']}');

      final presence = Presence(
        show: s['show'],
        status: s['status'],
      );
      client.send(presence);
      logSuccess('已发送');

      await Future.delayed(const Duration(seconds: 2));
    }

    printSubSection('发送完成');
    logSuccess('共发送 ${statuses.length} 个状态');
    logInfo('请检查接收端');

  } catch (e) {
    logError('错误: $e');
    exit(1);
  } finally {
    await disconnectSafely(client);
  }

  exit(0);
}
