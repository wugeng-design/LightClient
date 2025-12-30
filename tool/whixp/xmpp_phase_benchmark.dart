#!/usr/bin/env dart

/// XMPP 连接阶段详细耗时测量
///
/// 纯 Dart 实现，零依赖，可独立运行
///
/// 使用方法:
///   dart xmpp_phase_benchmark.dart --email your@email.com --password yourpass
///
/// 可选参数:
///   --email      业务登录邮箱 (默认: 1@a.com)
///   --password   业务登录密码 (默认: 999999)
///   --api        API 地址 (默认: https://light.walkinlight.ai)
///   --xmpp       XMPP 服务器 (默认: lightim.walkinlight.ai)
///   --port       XMPP 端口 (默认: 6222)
///   --help       显示帮助

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// 颜色
class C {
  static const reset = '\x1B[0m';
  static const green = '\x1B[32m';
  static const red = '\x1B[31m';
  static const cyan = '\x1B[36m';
  static const yellow = '\x1B[33m';
  static const blue = '\x1B[34m';
  static const bold = '\x1B[1m';
  static const dim = '\x1B[2m';
}

class PhaseResult {
  final String name;
  final Duration duration;
  final bool success;
  final String? detail;

  PhaseResult(this.name, this.duration, {this.success = true, this.detail});
}

Future<void> main(List<String> args) async {
  String apiBaseUrl = 'https://light.walkinlight.ai';
  String xmppServer = 'lightim.walkinlight.ai';
  int xmppPort = 6222;
  String email = '1@a.com';
  String password = '999999';

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--help':
      case '-h':
        _printHelp();
        exit(0);
      case '--email':
        if (i + 1 < args.length) email = args[++i];
        break;
      case '--password':
        if (i + 1 < args.length) password = args[++i];
        break;
      case '--api':
        if (i + 1 < args.length) apiBaseUrl = args[++i];
        break;
      case '--xmpp':
        if (i + 1 < args.length) xmppServer = args[++i];
        break;
      case '--port':
        if (i + 1 < args.length) xmppPort = int.parse(args[++i]);
        break;
    }
  }

  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('${C.bold}${C.cyan}  XMPP 连接阶段详细耗时分析${C.reset}');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('');

  print('${C.dim}准备凭证...${C.reset}');
  final credentials = await getCredentials(apiBaseUrl, email, password);
  print('  bareJid: ${credentials['bareJid']}');
  print('  token: ${credentials['token']!.substring(0, 20)}...');
  print('');

  print('${C.bold}开始 XMPP 连接阶段测量${C.reset}');
  print('─────────────────────────────────────────────────────────────');
  print('');

  final results = await measureXmppPhases(
    xmppServer,
    xmppPort,
    credentials['bareJid']!,
    credentials['token']!,
  );

  printReport(results);
  exit(results.every((r) => r.success) ? 0 : 1);
}

void printReport(List<PhaseResult> results) {
  print('');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('${C.bold}${C.cyan}  耗时报告${C.reset}');
  print('${C.bold}═══════════════════════════════════════════════════════════${C.reset}');
  print('');

  var total = Duration.zero;
  for (final r in results) {
    final status = r.success ? '${C.green}✓${C.reset}' : '${C.red}✗${C.reset}';
    final ms = '${r.duration.inMilliseconds}ms'.padLeft(8);
    final bar = _progressBar(r.duration.inMilliseconds, 2000);

    print('$status ${r.name.padRight(28)} $ms $bar');
    if (r.detail != null) {
      print('  ${C.dim}${r.detail}${C.reset}');
    }
    total += r.duration;
  }

  print('');
  print('─────────────────────────────────────────────────────────────');
  print('  ${'总计'.padRight(28)} ${C.bold}${total.inMilliseconds}ms${C.reset}');
  print('');

  // 分析
  print('${C.bold}分析:${C.reset}');
  print('');

  final tcpPhase = results.where((r) => r.name.contains('TCP')).firstOrNull;
  final tlsPhase = results.where((r) => r.name.contains('TLS 握手')).firstOrNull;
  final authPhase = results.where((r) => r.name.contains('SASL')).firstOrNull;

  if (tcpPhase != null) {
    print('  • TCP 连接: ${_rating(tcpPhase.duration.inMilliseconds, 100, 300, 500)}');
  }
  if (tlsPhase != null) {
    print('  • TLS 握手: ${_rating(tlsPhase.duration.inMilliseconds, 500, 1000, 2000)}');
  }
  if (authPhase != null) {
    print('  • SASL 认证: ${_rating(authPhase.duration.inMilliseconds, 200, 500, 1000)}');
  }
  print('');

  if (tlsPhase != null && tlsPhase.duration.inMilliseconds > 1000) {
    print('${C.yellow}提示: TLS 握手耗时较长，可能原因:${C.reset}');
    print('  - 服务器证书链过长');
    print('  - 网络延迟高（RTT 高）');
    print('  - 服务器 CPU 负载高');
    print('');
  }

  // 耗时占比
  if (total.inMilliseconds > 0) {
    print('${C.bold}耗时占比:${C.reset}');
    print('');
    for (final r in results) {
      if (!r.success) continue;
      final percent = (r.duration.inMilliseconds / total.inMilliseconds * 100).toStringAsFixed(1);
      final bar = '█' * (r.duration.inMilliseconds / total.inMilliseconds * 20).round();
      print('  ${r.name.padRight(24)} ${percent.padLeft(5)}% $bar');
    }
    print('');
  }
}

String _progressBar(int ms, int maxMs) {
  final width = 20;
  final filled = (ms / maxMs * width).clamp(0, width).round();
  final color = ms < 500 ? C.green : ms < 1000 ? C.yellow : C.red;
  return '$color${'█' * filled}${C.dim}${'░' * (width - filled)}${C.reset}';
}

String _rating(int ms, int good, int ok, int slow) {
  if (ms < good) return '${C.green}优秀${C.reset} (<${good}ms)';
  if (ms < ok) return '${C.cyan}良好${C.reset} (${good}-${ok}ms)';
  if (ms < slow) return '${C.yellow}一般${C.reset} (${ok}-${slow}ms)';
  return '${C.red}较慢${C.reset} (>${slow}ms)';
}

Future<Map<String, String>> getCredentials(String apiBaseUrl, String email, String password) async {
  final client = HttpClient()..badCertificateCallback = (cert, host, port) => true;

  var uri = Uri.parse('$apiBaseUrl/api/v1/auth/login');
  var request = await client.postUrl(uri);
  request.headers.set('Content-Type', 'application/json');
  request.write(jsonEncode({'email': email, 'password': password}));
  var response = await request.close();
  var body = await response.transform(utf8.decoder).join();
  var json = jsonDecode(body) as Map<String, dynamic>;

  final data = json['data'] as Map<String, dynamic>;
  final accessToken = data['accessToken'] as String;
  final bareJid = (data['user'] as Map<String, dynamic>)['bareJid'] as String;

  uri = Uri.parse('$apiBaseUrl/api/v1/auth/im-token');
  request = await client.postUrl(uri);
  request.headers.set('Content-Type', 'application/json');
  request.headers.set('Authorization', 'Bearer $accessToken');
  response = await request.close();
  body = await response.transform(utf8.decoder).join();
  json = jsonDecode(body) as Map<String, dynamic>;

  final imToken = (json['data'] as Map<String, dynamic>)['token'] as String;

  return {'bareJid': bareJid, 'token': imToken};
}

Future<List<PhaseResult>> measureXmppPhases(
  String server,
  int port,
  String bareJid,
  String token,
) async {
  final results = <PhaseResult>[];
  RawSocket? rawSocket;
  RawSecureSocket? secureSocket;

  try {
    final streamOpen = '<stream:stream to="$server" xmlns:stream="http://etherx.jabber.org/streams" xmlns="jabber:client" xml:lang="en" version="1.0">';

    // Phase 1: TCP 连接
    print('${C.blue}[1/9]${C.reset} TCP 连接建立...');
    var sw = Stopwatch()..start();
    rawSocket = await RawSocket.connect(server, port, timeout: Duration(seconds: 30));
    sw.stop();
    results.add(PhaseResult('TCP 连接', sw.elapsed));
    print('      ${C.green}${sw.elapsedMilliseconds}ms${C.reset}');

    // Phase 2: 打开初始流 (使用轮询读取，不使用流订阅)
    print('${C.blue}[2/9]${C.reset} 打开初始流...');
    sw = Stopwatch()..start();
    rawSocket.write(utf8.encode(streamOpen));
    var response = await _pollReadRaw(rawSocket, '</stream:features>');
    sw.stop();
    results.add(PhaseResult('初始流 → features', sw.elapsed, detail: 'starttls required'));
    print('      ${C.green}${sw.elapsedMilliseconds}ms${C.reset}');

    // Phase 3: STARTTLS 请求
    print('${C.blue}[3/9]${C.reset} STARTTLS 请求...');
    sw = Stopwatch()..start();
    rawSocket.write(utf8.encode('<starttls xmlns="urn:ietf:params:xml:ns:xmpp-tls"/>'));
    response = await _pollReadRaw(rawSocket, '/>');
    sw.stop();
    results.add(PhaseResult('STARTTLS 协商', sw.elapsed, detail: 'proceed received'));
    print('      ${C.green}${sw.elapsedMilliseconds}ms${C.reset}');

    // Phase 4: TLS 握手
    print('${C.blue}[4/9]${C.reset} TLS 握手...');
    sw = Stopwatch()..start();
    secureSocket = await RawSecureSocket.secure(
      rawSocket,
      host: server,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (cert) => true,
    );
    sw.stop();
    results.add(PhaseResult('TLS 握手', sw.elapsed, detail: 'STARTTLS upgrade'));
    print('      ${C.green}${sw.elapsedMilliseconds}ms${C.reset}');
    rawSocket = null; // 已被 secureSocket 接管

    // Phase 5: TLS 后重开流
    print('${C.blue}[5/9]${C.reset} TLS 后重开流...');
    sw = Stopwatch()..start();
    secureSocket.write(utf8.encode(streamOpen));
    response = await _pollReadSecure(secureSocket, '</stream:features>');
    sw.stop();
    results.add(PhaseResult('TLS 流 → mechanisms', sw.elapsed, detail: 'PLAIN, X-OAUTH2'));
    print('      ${C.green}${sw.elapsedMilliseconds}ms${C.reset}');

    // Phase 6: SASL 认证
    print('${C.blue}[6/9]${C.reset} SASL 认证...');
    sw = Stopwatch()..start();

    final username = bareJid.split('@').first;
    // SASL PLAIN: \0username\0password
    // whixp 使用 "token_<JWT>" 作为密码格式
    // 如果 token 已经有 "token_" 前缀则直接使用，否则添加
    final password = token.startsWith('token_') ? token : 'token_$token';
    final authData = '\x00$username\x00$password';
    final authBase64 = base64.encode(utf8.encode(authData));

    secureSocket.write(utf8.encode('<auth mechanism="PLAIN" xmlns="urn:ietf:params:xml:ns:xmpp-sasl">$authBase64</auth>'));
    final authResponse = await _pollReadSecure(secureSocket, '/>');
    sw.stop();

    final authSuccess = authResponse.contains('success');
    results.add(PhaseResult('SASL 认证', sw.elapsed,
        success: authSuccess,
        detail: authSuccess ? 'success' : 'failed'));
    print('      ${authSuccess ? C.green : C.red}${sw.elapsedMilliseconds}ms${C.reset}');

    if (!authSuccess) {
      return results;
    }

    // Phase 7: 认证后重开流
    print('${C.blue}[7/9]${C.reset} 认证后重开流...');
    sw = Stopwatch()..start();
    secureSocket.write(utf8.encode(streamOpen));
    response = await _pollReadSecure(secureSocket, '</stream:features>');
    sw.stop();
    results.add(PhaseResult('认证后流 → bind', sw.elapsed, detail: 'bind, sm:3'));
    print('      ${C.green}${sw.elapsedMilliseconds}ms${C.reset}');

    // Phase 8: 资源绑定
    print('${C.blue}[8/9]${C.reset} 资源绑定...');
    sw = Stopwatch()..start();
    secureSocket.write(utf8.encode('<iq type="set" id="bind1"><bind xmlns="urn:ietf:params:xml:ns:xmpp-bind"/></iq>'));
    final bindResponse = await _pollReadSecure(secureSocket, '</iq>');
    sw.stop();

    final jidMatch = RegExp(r'<jid>([^<]+)</jid>').firstMatch(bindResponse);
    final fullJid = jidMatch?.group(1) ?? 'unknown';
    results.add(PhaseResult('资源绑定', sw.elapsed, detail: fullJid));
    print('      ${C.green}${sw.elapsedMilliseconds}ms${C.reset}');

    // Phase 9: Stream Management
    print('${C.blue}[9/9]${C.reset} Stream Management...');
    sw = Stopwatch()..start();
    secureSocket.write(utf8.encode('<enable resume="true" xmlns="urn:xmpp:sm:3"/>'));
    response = await _pollReadSecure(secureSocket, '/>');
    sw.stop();
    results.add(PhaseResult('Stream Management', sw.elapsed, detail: 'sm:3 enabled'));
    print('      ${C.green}${sw.elapsedMilliseconds}ms${C.reset}');

  } catch (e) {
    results.add(PhaseResult('错误', Duration.zero, success: false, detail: e.toString()));
    print('${C.red}错误: $e${C.reset}');
  } finally {
    secureSocket?.close();
    rawSocket?.close();
  }

  return results;
}

/// 使用轮询方式读取 RawSocket，避免使用流订阅
Future<String> _pollReadRaw(RawSocket socket, String marker) async {
  final buffer = StringBuffer();
  final deadline = DateTime.now().add(Duration(seconds: 10));

  socket.readEventsEnabled = true;

  while (DateTime.now().isBefore(deadline)) {
    final data = socket.read();
    if (data != null && data.isNotEmpty) {
      buffer.write(utf8.decode(data, allowMalformed: true));
      if (buffer.toString().contains(marker)) {
        return buffer.toString();
      }
    }
    // 短暂等待，避免 CPU 空转
    await Future.delayed(Duration(milliseconds: 10));
  }

  throw TimeoutException('Timeout waiting for $marker');
}

void _printHelp() {
  print('''
XMPP 连接阶段详细耗时测量工具

使用方法:
  ./xmpp_benchmark --email your@email.com --password yourpass

参数:
  --email      业务登录邮箱 (默认: 1@a.com)
  --password   业务登录密码 (默认: 999999)
  --api        API 地址 (默认: https://light.walkinlight.ai)
  --xmpp       XMPP 服务器 (默认: lightim.walkinlight.ai)
  --port       XMPP 端口 (默认: 6222)
  --help, -h   显示此帮助

示例:
  ./xmpp_benchmark --email test@example.com --password 123456
''');
}

/// 使用轮询方式读取 RawSecureSocket
Future<String> _pollReadSecure(RawSecureSocket socket, String marker) async {
  final buffer = StringBuffer();
  final deadline = DateTime.now().add(Duration(seconds: 10));

  socket.readEventsEnabled = true;

  while (DateTime.now().isBefore(deadline)) {
    final data = socket.read();
    if (data != null && data.isNotEmpty) {
      buffer.write(utf8.decode(data, allowMalformed: true));
      if (buffer.toString().contains(marker)) {
        return buffer.toString();
      }
    }
    // 短暂等待，避免 CPU 空转
    await Future.delayed(Duration(milliseconds: 10));
  }

  throw TimeoutException('Timeout waiting for $marker');
}

