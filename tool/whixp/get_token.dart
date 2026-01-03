#!/usr/bin/env dart

/// 获取 IM Token 用于 WebSocket 测试
///
/// 环境配置：
/// ┌──────────┬─────────────────────────┬───────────────────────┐
/// │ 环境     │ API                     │ XMPP Domain           │
/// ├──────────┼─────────────────────────┼───────────────────────┤
/// │ dev      │ 114.55.60.47:7799       │ 114.55.60.47          │
/// │ staging  │ 114.55.60.47:9933       │ 114.55.60.47          │
/// │ prod     │ light.walkinlight.ai    │ lightim.walkinlight.ai│
/// └──────────┴─────────────────────────┴───────────────────────┘
///
/// 使用:
///   dart run tool/whixp/get_token.dart                    # 默认 prod
///   dart run tool/whixp/get_token.dart --env=dev
///   dart run tool/whixp/get_token.dart --env=staging
///   dart run tool/whixp/get_token.dart --email 1@a.com --password 999999

import 'dart:convert';
import 'dart:io';

// 环境配置
const _devApi = 'https://114.55.60.47:7799';
const _stagingApi = 'https://114.55.60.47:9933';
const _prodApi = 'https://light.walkinlight.ai';

Future<void> main(List<String> args) async {
  String apiBaseUrl = _prodApi;
  String email = '1@a.com';
  String password = '999999';
  String envName = 'prod';

  // 解析参数
  for (var i = 0; i < args.length; i++) {
    if (args[i].startsWith('--env=')) {
      final env = args[i].substring(6).toLowerCase();
      switch (env) {
        case 'dev':
        case 'development':
          apiBaseUrl = _devApi;
          envName = 'dev';
          break;
        case 'staging':
        case 'stage':
        case 'pre':
          apiBaseUrl = _stagingApi;
          envName = 'staging';
          break;
        case 'prod':
        case 'production':
          apiBaseUrl = _prodApi;
          envName = 'prod';
          break;
      }
    } else if (args[i] == '--email' && i + 1 < args.length) {
      email = args[++i];
    } else if (args[i] == '--password' && i + 1 < args.length) {
      password = args[++i];
    } else if (args[i] == '--api' && i + 1 < args.length) {
      apiBaseUrl = args[++i];
    }
  }

  print('');
  print('获取 IM Token [$envName]');
  print('─' * 40);
  print('API: $apiBaseUrl');
  print('账号: $email');
  print('');

  try {
    // Step 1: 业务登录
    print('Step 1: 业务登录...');
    final loginResult = await businessLogin(apiBaseUrl, email, password);
    print('  ✓ bareJid: ${loginResult['bareJid']}');

    // Step 2: 获取 IM Token
    print('Step 2: 获取 IM Token...');
    final imToken = await getImToken(apiBaseUrl, loginResult['accessToken']!);
    print('  ✓ token 已获取');

    // 输出结果
    print('');
    print('═' * 60);
    print('复制以下信息到 WebSocket 测试页面:');
    print('═' * 60);
    print('');
    print('BareJID:');
    print('${loginResult['bareJid']}');
    print('');
    print('IM Token:');
    print(imToken);
    print('');
    print('═' * 60);
    print('测试页面: tool/whixp/ws_connect_only.html');
    print('═' * 60);

  } catch (e) {
    print('错误: $e');
    exit(1);
  }
}

Future<Map<String, String>> businessLogin(String apiBaseUrl, String email, String password) async {
  final client = HttpClient()
    ..badCertificateCallback = (cert, host, port) => true;

  final uri = Uri.parse('$apiBaseUrl/api/v1/auth/login');
  final request = await client.postUrl(uri);
  request.headers.set('Content-Type', 'application/json');
  request.write(jsonEncode({'email': email, 'password': password}));

  final response = await request.close();
  final body = await response.transform(utf8.decoder).join();

  if (response.statusCode != 200) {
    throw Exception('HTTP ${response.statusCode}: $body');
  }

  final json = jsonDecode(body) as Map<String, dynamic>;
  if (json['code'] != 0 && json['code'] != 200) {
    throw Exception(json['msg'] ?? 'Login failed');
  }

  final data = json['data'] as Map<String, dynamic>;
  final user = data['user'] as Map<String, dynamic>;

  return {
    'accessToken': data['accessToken'] as String,
    'bareJid': user['bareJid'] as String,
  };
}

Future<String> getImToken(String apiBaseUrl, String accessToken) async {
  final client = HttpClient()
    ..badCertificateCallback = (cert, host, port) => true;

  final uri = Uri.parse('$apiBaseUrl/api/v1/auth/im-token');
  final request = await client.postUrl(uri);
  request.headers.set('Content-Type', 'application/json');
  request.headers.set('Authorization', 'Bearer $accessToken');

  final response = await request.close();
  final body = await response.transform(utf8.decoder).join();

  if (response.statusCode != 200) {
    throw Exception('HTTP ${response.statusCode}: $body');
  }

  final json = jsonDecode(body) as Map<String, dynamic>;
  if (json['code'] != 0 && json['code'] != 200) {
    throw Exception(json['msg'] ?? 'Get IM token failed');
  }

  final data = json['data'] as Map<String, dynamic>;
  return data['token'] as String;
}
