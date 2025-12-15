#!/usr/bin/env dart
/// 在线状态 - 发送状态测试
///
/// 测试内容：
/// 1. 发送在线状态
/// 2. 发送各种show状态（away, chat, dnd, xa）
/// 3. 发送状态消息

import 'dart:io';
import 'package:whixp/whixp.dart';
import '../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_send.dart', '测试发送在线状态');
    exit(0);
  }

  final config = TestConfig.fromArgs(args);
  final runner = TestRunner('在线状态 - 发送状态');

  runner.printHeader();
  config.printConfig();

  await runner.runTest('发送在线状态', () async {
    final client = await connectSender(config);

    try {
      log('发送在线presence...');
      client.sendPresence();
      await Future.delayed(const Duration(seconds: 1));
      logSuccess('在线状态已发送');
    } finally {
      await disconnectSafely(client);
    }
  });

  await runner.runTest('发送away状态', () async {
    final client = await connectSender(config);

    try {
      // Presence 属性是 final，需要在构造函数中设置
      final presence = Presence(show: 'away', status: '暂时离开');

      log('发送away状态: 暂时离开');
      client.send(presence);
      await Future.delayed(const Duration(seconds: 1));
      logSuccess('away状态已发送');
    } finally {
      await disconnectSafely(client);
    }
  });

  await runner.runTest('发送dnd状态（请勿打扰）', () async {
    final client = await connectSender(config);

    try {
      final presence = Presence(show: 'dnd', status: '会议中，请勿打扰');

      log('发送dnd状态: 会议中，请勿打扰');
      client.send(presence);
      await Future.delayed(const Duration(seconds: 1));
      logSuccess('dnd状态已发送');
    } finally {
      await disconnectSafely(client);
    }
  });

  await runner.runTest('发送chat状态（空闲）', () async {
    final client = await connectSender(config);

    try {
      final presence = Presence(show: 'chat', status: '有空，欢迎聊天');

      log('发送chat状态: 有空，欢迎聊天');
      client.send(presence);
      await Future.delayed(const Duration(seconds: 1));
      logSuccess('chat状态已发送');
    } finally {
      await disconnectSafely(client);
    }
  });

  await runner.runTest('发送xa状态（长期离开）', () async {
    final client = await connectSender(config);

    try {
      final presence = Presence(show: 'xa', status: '外出度假');

      log('发送xa状态: 外出度假');
      client.send(presence);
      await Future.delayed(const Duration(seconds: 1));
      logSuccess('xa状态已发送');
    } finally {
      await disconnectSafely(client);
    }
  });

  runner.printReport();
  exit(runner.exitCode);
}
