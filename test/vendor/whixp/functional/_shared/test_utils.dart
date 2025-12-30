/// whixp 功能测试共享工具
///
/// 提供统一的颜色输出、日志、连接管理、测试报告等功能

import 'dart:async';
import 'dart:io';
import 'package:whixp/whixp.dart';

// ==================== 颜色输出 ====================

class Colors {
  static const String reset = '\x1B[0m';
  static const String green = '\x1B[32m';
  static const String red = '\x1B[31m';
  static const String cyan = '\x1B[36m';
  static const String yellow = '\x1B[33m';
  static const String blue = '\x1B[34m';
  static const String bold = '\x1B[1m';
}

// ==================== 测试结果 ====================

class TestResult {
  final String name;
  final bool passed;
  final String? error;
  final Duration duration;

  TestResult({
    required this.name,
    required this.passed,
    this.error,
    required this.duration,
  });
}

// ==================== 测试运行器 ====================

class TestRunner {
  final List<TestResult> results = [];
  final String testSuiteName;

  TestRunner(this.testSuiteName);

  void printHeader() {
    printSection(testSuiteName);
    log('测试开始时间: ${DateTime.now()}');
    print('');
  }

  Future<void> runTest(
    String name,
    Future<void> Function() testFn,
  ) async {
    printSubSection(name);
    final stopwatch = Stopwatch()..start();

    try {
      await testFn();
      stopwatch.stop();
      logSuccess('测试通过');
      results.add(TestResult(
        name: name,
        passed: true,
        duration: stopwatch.elapsed,
      ));
    } catch (e, stackTrace) {
      stopwatch.stop();
      logError('测试失败: $e');
      log('Stack trace: $stackTrace');
      results.add(TestResult(
        name: name,
        passed: false,
        error: e.toString(),
        duration: stopwatch.elapsed,
      ));
    }
  }

  void printReport() {
    printSection('测试报告');

    final passed = results.where((r) => r.passed).length;
    final failed = results.where((r) => !r.passed).length;
    final total = results.length;

    print('');
    print('测试结果汇总:');
    print('${'─' * 80}');

    for (final result in results) {
      final icon = result.passed ? '✅' : '❌';
      final status = result.passed
          ? '${Colors.green}通过${Colors.reset}'
          : '${Colors.red}失败${Colors.reset}';
      final time = '${result.duration.inMilliseconds}ms';

      print('$icon ${result.name.padRight(40)} $status  ($time)');

      if (!result.passed && result.error != null) {
        print('   ${Colors.red}错误: ${result.error}${Colors.reset}');
      }
    }

    print('${'─' * 80}');
    print('');
    print('${Colors.bold}总计: $total 个测试${Colors.reset}');
    print('  ${Colors.green}✅ 通过: $passed${Colors.reset}');
    print('  ${Colors.red}❌ 失败: $failed${Colors.reset}');

    if (failed == 0) {
      print('');
      logSuccess('所有测试通过！');
    } else {
      print('');
      logError('有 $failed 个测试失败');
    }

    print('');
    print('${'═' * 80}');
  }

  int get exitCode => results.any((r) => !r.passed) ? 1 : 0;
}

// ==================== 日志函数 ====================

void printSection(String title) {
  print('\n${'═' * 80}');
  print('${Colors.bold}${Colors.cyan}$title${Colors.reset}');
  print('${'═' * 80}');
}

void printSubSection(String title) {
  print('\n${Colors.bold}$title${Colors.reset}');
  print('${'─' * 60}');
}

void log(String message) {
  print('[${DateTime.now().toString().substring(11, 23)}] $message');
}

void logSuccess(String message) {
  print('${Colors.green}✅ $message${Colors.reset}');
}

void logError(String message) {
  print('${Colors.red}❌ $message${Colors.reset}');
}

void logWarning(String message) {
  print('${Colors.yellow}⚠️  $message${Colors.reset}');
}

void logInfo(String message) {
  print('${Colors.blue}ℹ️  $message${Colors.reset}');
}

// ==================== 测试配置 ====================

class TestConfig {
  final String server;
  final int port;
  final String domain;
  final String sender;
  final String senderPassword;
  final String receiver;
  final String receiverPassword;
  final String mucRoom;
  final String mucService;

  TestConfig({
    required this.server,
    required this.port,
    required this.domain,
    required this.sender,
    required this.senderPassword,
    required this.receiver,
    required this.receiverPassword,
    required this.mucRoom,
    required this.mucService,
  });

  String get senderJid => '$sender@$domain';
  String get receiverJid => '$receiver@$domain';

  static TestConfig fromArgs(List<String> args) {
    String server = '114.55.60.47';
    int port = 5222;
    String domain = '114.55.60.47';
    String sender = 'test1';
    String senderPassword = 'test1password';
    String receiver = 'test2';
    String receiverPassword = 'test2password';
    String mucRoom = 'testroom';
    String? mucService;

    for (var i = 0; i < args.length; i++) {
      switch (args[i]) {
        case '--server':
          if (i + 1 < args.length) server = args[++i];
        case '--port':
          if (i + 1 < args.length) port = int.parse(args[++i]);
        case '--domain':
          if (i + 1 < args.length) domain = args[++i];
        case '--sender':
          if (i + 1 < args.length) sender = args[++i];
        case '--sender-password':
          if (i + 1 < args.length) senderPassword = args[++i];
        case '--receiver':
          if (i + 1 < args.length) receiver = args[++i];
        case '--receiver-password':
          if (i + 1 < args.length) receiverPassword = args[++i];
        case '--muc-room':
          if (i + 1 < args.length) mucRoom = args[++i];
        case '--muc-service':
          if (i + 1 < args.length) mucService = args[++i];
      }
    }

    return TestConfig(
      server: server,
      port: port,
      domain: domain,
      sender: sender,
      senderPassword: senderPassword,
      receiver: receiver,
      receiverPassword: receiverPassword,
      mucRoom: mucRoom,
      mucService: mucService ?? 'conference.$domain',
    );
  }

  void printConfig() {
    log('测试配置:');
    log('  服务器: $server:$port');
    log('  域名: $domain');
    log('  发送方: $senderJid');
    log('  接收方: $receiverJid');
    log('  MUC房间: $mucRoom@$mucService');
  }
}

// ==================== 客户端连接 ====================

Future<Whixp> connectClient({
  required String jid,
  required String password,
  required TestConfig config,
  String? clientId,
}) async {
  final tempDir = Directory.systemTemp;
  final dbPath =
      '${tempDir.path}/whixp_test_${clientId ?? jid}_${DateTime.now().millisecondsSinceEpoch}';

  final whixp = Whixp(
    jabberID: jid,
    password: password,
    host: config.server,
    port: config.port,
    useTLS: false,
    context: SecurityContext(withTrustedRoots: false),
    onBadCertificateCallback: (cert) => true,
    internalDatabasePath: dbPath,
    reconnectionPolicy: null,
  );

  final connectCompleter = Completer<void>();

  whixp.addEventHandler('streamNegotiated', (event) {
    if (!connectCompleter.isCompleted) {
      whixp.sendPresence();
      connectCompleter.complete();
    }
  });

  // 正确事件名：connectionFailure（不是 failed）
  whixp.addEventHandler<Object>('connectionFailure', (error) {
    if (!connectCompleter.isCompleted) {
      connectCompleter.completeError('连接失败: $error');
    }
  });

  // 正确事件名：failedAuthentication（不是 authFailed）
  whixp.addEventHandler<String>('failedAuthentication', (reason) {
    if (!connectCompleter.isCompleted) {
      connectCompleter.completeError('认证失败: $reason');
    }
  });

  whixp.connect();

  await connectCompleter.future.timeout(
    const Duration(seconds: 30),
    onTimeout: () => throw TimeoutException('连接超时'),
  );

  // 等待 presence 同步
  await Future.delayed(const Duration(seconds: 1));

  return whixp;
}

Future<Whixp> connectSender(TestConfig config) async {
  return connectClient(
    jid: config.senderJid,
    password: config.senderPassword,
    config: config,
    clientId: 'sender',
  );
}

Future<Whixp> connectReceiver(TestConfig config) async {
  return connectClient(
    jid: config.receiverJid,
    password: config.receiverPassword,
    config: config,
    clientId: 'receiver',
  );
}

Future<void> disconnectSafely(Whixp? client) async {
  if (client != null) {
    try {
      await client.disconnect();
    } catch (_) {
      // 忽略断开连接时的异常
    }
    await Future.delayed(const Duration(milliseconds: 500));
  }
}

// ==================== 消息工具 ====================

Message createTextMessage({
  required String to,
  required String body,
  String type = 'chat',
  String? id,
}) {
  final message = Message(body: body)
    ..to = JabberID(to)
    ..type = type;
  if (id != null) {
    message.id = id;
  }
  return message;
}

String generateMessageId([String? prefix]) {
  final timestamp = DateTime.now().millisecondsSinceEpoch;
  return prefix != null ? '$prefix-$timestamp' : 'msg-$timestamp';
}

// ==================== 帮助信息 ====================

void printHelp(String scriptName, String description) {
  print('''
${Colors.bold}$scriptName${Colors.reset}

${Colors.cyan}描述：${Colors.reset}
  $description

${Colors.cyan}用法：${Colors.reset}
  dart $scriptName [选项]

${Colors.cyan}选项：${Colors.reset}
  --server <host>          XMPP服务器地址 (默认: 114.55.60.47)
  --port <port>            XMPP服务器端口 (默认: 5222)
  --domain <domain>        XMPP域名 (默认: 114.55.60.47)
  --sender <user>          发送方用户名 (默认: test1)
  --sender-password <pwd>  发送方密码 (默认: test1password)
  --receiver <user>        接收方用户名 (默认: test2)
  --receiver-password <pwd> 接收方密码 (默认: test2password)
  --muc-room <room>        MUC房间名 (默认: testroom)
  --muc-service <service>  MUC服务 (默认: conference.<domain>)
  --help                   显示帮助信息

${Colors.cyan}示例：${Colors.reset}
  dart $scriptName
  dart $scriptName --server 192.168.1.100 --sender alice --sender-password secret
''');
}
