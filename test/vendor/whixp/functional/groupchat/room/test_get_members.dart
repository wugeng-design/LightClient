#!/usr/bin/env dart
/// 群聊房间 - 获取群成员测试 (XEP-0045)
///
/// 测试内容：
/// 1. 加入指定群聊
/// 2. 查询群成员列表（通过 MUC Admin IQ）
/// 3. 解析并显示成员信息

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';
import 'package:whixp/src/plugins/muc/muc.dart';
import 'package:whixp/src/stanza/node.dart';
import '../../_shared/test_utils.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) {
    printHelp('test_get_members.dart', '测试获取 MUC 群成员列表功能');
    exit(0);
  }

  // 默认配置：user70 / 123456 访问 class26@conference.114.55.60.47
  String server = '114.55.60.47';
  int port = 5222;
  String domain = '114.55.60.47';
  String user = 'user70';
  String password = '123456';
  String roomJid = 'class26@conference.114.55.60.47';
  String nickname = 'user70';

  // 解析命令行参数
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--server':
        if (i + 1 < args.length) server = args[++i];
      case '--port':
        if (i + 1 < args.length) port = int.parse(args[++i]);
      case '--domain':
        if (i + 1 < args.length) domain = args[++i];
      case '--user':
        if (i + 1 < args.length) user = args[++i];
      case '--password':
        if (i + 1 < args.length) password = args[++i];
      case '--room':
        if (i + 1 < args.length) roomJid = args[++i];
      case '--nickname':
        if (i + 1 < args.length) nickname = args[++i];
    }
  }

  final userJid = '$user@$domain';

  printSection('获取 MUC 群成员测试');
  log('服务器: $server:$port');
  log('用户: $userJid');
  log('密码: $password');
  log('目标群: $roomJid');
  log('昵称: $nickname');
  print('');

  Whixp? client;

  try {
    // 1. 连接服务器
    printSubSection('步骤1: 连接 XMPP 服务器');

    final tempDir = Directory.systemTemp;
    final dbPath = '${tempDir.path}/whixp_test_${user}_${DateTime.now().millisecondsSinceEpoch}';

    client = Whixp(
      jabberID: userJid,
      password: password,
      host: server,
      port: port,
      useTLS: false,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificateCallback: (cert) => true,
      internalDatabasePath: dbPath,
      reconnectionPolicy: null,
    );

    final connectCompleter = Completer<void>();

    client.addEventHandler('streamNegotiated', (event) {
      if (!connectCompleter.isCompleted) {
        log('连接协商完成');
        client!.sendPresence();
        connectCompleter.complete();
      }
    });

    client.addEventHandler<Object>('connectionFailure', (error) {
      if (!connectCompleter.isCompleted) {
        connectCompleter.completeError('连接失败: $error');
      }
    });

    client.addEventHandler<String>('failedAuthentication', (reason) {
      if (!connectCompleter.isCompleted) {
        connectCompleter.completeError('认证失败: $reason');
      }
    });

    log('正在连接...');
    client.connect();

    await connectCompleter.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () => throw TimeoutException('连接超时'),
    );

    logSuccess('连接成功');
    await Future.delayed(const Duration(seconds: 1));

    // 2. 加入群聊
    printSubSection('步骤2: 加入群聊');

    final fullRoomJid = '$roomJid/$nickname';
    log('加入群: $fullRoomJid');

    // 使用 whixp 的 sendPresence 方法加入群聊
    client.sendPresence(
      to: JabberID(fullRoomJid),
      payloads: [MucUserX()],
    );

    // 等待加入完成
    await Future.delayed(const Duration(seconds: 2));
    logSuccess('已发送加入请求');

    // 3. 查询群成员 - 尝试多种方式
    printSubSection('步骤3: 查询群成员');

    // 方式1: 通过 disco#items 查询在线成员
    log('');
    log('方式1: 通过 disco#items 查询在线成员...');
    await _queryOnlineMembers(client, roomJid);

    // 方式2: 通过 MUC Admin IQ 查询所有成员
    log('');
    log('方式2: 通过 MUC Admin IQ 查询成员列表...');
    await _queryMembersByAffiliation(client, roomJid, 'member');
    await _queryMembersByAffiliation(client, roomJid, 'admin');
    await _queryMembersByAffiliation(client, roomJid, 'owner');

    // 4. 离开群聊
    printSubSection('步骤4: 离开群聊');

    final leavePresence = Presence()
      ..to = JabberID(fullRoomJid)
      ..type = 'unavailable';
    client.send(leavePresence);

    await Future.delayed(const Duration(milliseconds: 500));
    logSuccess('已离开群聊');

  } catch (e, stackTrace) {
    logError('测试失败: $e');
    log('Stack trace: $stackTrace');
  } finally {
    // 断开连接
    if (client != null) {
      printSubSection('清理: 断开连接');
      try {
        await client.disconnect();
        logSuccess('已断开连接');
      } catch (_) {}
    }
  }
}

/// 通过 disco#items 查询在线成员
Future<void> _queryOnlineMembers(Whixp client, String roomJid) async {
  final iq = IQ(generateID: true)
    ..type = 'get'
    ..to = JabberID(roomJid);

  final query = Node('query');
  query.addAttribute('xmlns', 'http://jabber.org/protocol/disco#items');
  iq.any = query;

  final completer = Completer<void>();

  await iq.send(
    callback: (resultIQ) {
      log('disco#items 响应:');

      if (resultIQ.any != null) {
        final members = <Map<String, String>>[];

        for (final node in resultIQ.any!.nodes) {
          if (node.name == 'item') {
            members.add({
              'jid': node.attributes['jid'] ?? '',
              'name': node.attributes['name'] ?? '',
            });
          }
        }

        if (members.isEmpty) {
          logWarning('没有找到在线成员');
        } else {
          logSuccess('发现 ${members.length} 个在线成员:');
          for (final member in members) {
            log('  - ${member['jid']}');
            if (member['name']!.isNotEmpty) {
              log('    昵称: ${member['name']}');
            }
          }
        }
      } else {
        logWarning('响应中没有 query 元素');
      }

      completer.complete();
    },
    failureCallback: (error) {
      logError('disco#items 查询失败: ${error.text}');
      completer.complete();
    },
    timeout: 10,
  );

  await completer.future;
}

/// 通过 MUC Admin IQ 查询指定 affiliation 的成员
Future<void> _queryMembersByAffiliation(Whixp client, String roomJid, String affiliation) async {
  log('');
  log('查询 $affiliation 列表...');

  final iq = IQ(generateID: true)
    ..type = 'get'
    ..to = JabberID(roomJid);

  final query = Node('query');
  query.addAttribute('xmlns', Muc.adminNamespace);

  final item = Node('item');
  item.addAttribute('affiliation', affiliation);
  query.nodes.add(item);

  iq.any = query;

  final completer = Completer<void>();

  await iq.send(
    callback: (resultIQ) {
      if (resultIQ.any != null) {
        final members = <Map<String, String?>>[];

        for (final node in resultIQ.any!.nodes) {
          if (node.name == 'item') {
            members.add({
              'jid': node.attributes['jid'],
              'nick': node.attributes['nick'],
              'affiliation': node.attributes['affiliation'],
              'role': node.attributes['role'],
            });
          }
        }

        if (members.isEmpty) {
          log('  没有 $affiliation');
        } else {
          logSuccess('发现 ${members.length} 个 $affiliation:');
          for (final member in members) {
            final jid = member['jid'] ?? '未知';
            final nick = member['nick'];
            log('  - $jid');
            if (nick != null && nick.isNotEmpty) {
              log('    昵称: $nick');
            }
          }
        }
      } else {
        log('  响应中没有数据');
      }

      completer.complete();
    },
    failureCallback: (error) {
      logError('查询 $affiliation 失败: ${error.text ?? error.type}');
      completer.complete();
    },
    timeout: 10,
  );

  await completer.future;
}
