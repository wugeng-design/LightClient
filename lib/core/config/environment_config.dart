/// 环境配置
///
/// 统一管理所有环境（开发、预发、正式）的服务器地址和端口配置
/// 通过 --dart-define=ENV=dev/staging/production 切换环境
///
/// 优先级:
/// 1. APPLE_REVIEW_MODE - 审核模式（UI 表现等同 Release）
/// 2. Build Configuration - Debug/Profile/Release
/// 3. ENV - 服务器环境（本配置）
///
/// 使用方式:
/// ```bash
/// # 开发环境（默认，日常开发调试）
/// flutter run --dart-define=ENV=dev
///
/// # 预发环境（发布前测试）
/// flutter build apk --dart-define=ENV=staging
///
/// # 正式环境（线上发布）
/// flutter build apk --dart-define=ENV=production
///
/// # 苹果审核（Profile + 审核模式）
/// flutter build ios --profile --dart-define=ENV=production --dart-define=APPLE_REVIEW_MODE=true
/// ```
library;

import 'package:flutter/foundation.dart';

import 'app_review_config.dart';

/// 当前环境类型
enum Environment {
  /// 开发环境
  development,

  /// 预发环境
  staging,

  /// 正式环境
  production,
}

/// 环境配置
class EnvironmentConfig {
  EnvironmentConfig._();

  // ===========================================================================
  // 环境选择
  // ===========================================================================

  /// 从编译参数读取环境
  ///
  /// 使用 --dart-define=ENV=dev/staging/production
  /// 默认为 development（开发环境）
  static const String _envString = String.fromEnvironment(
    'ENV',
    defaultValue: 'dev',
  );

  /// 当前环境
  static Environment get current {
    switch (_envString.toLowerCase()) {
      case 'dev':
      case 'development':
      case 'debug':
        return Environment.development;
      case 'staging':
      case 'stage':
      case 'pre':
        return Environment.staging;
      case 'production':
      case 'prod':
      case 'release':
        return Environment.production;
      default:
        return Environment.development;
    }
  }

  /// 是否是开发环境
  static bool get isDevelopment => current == Environment.development;

  /// 是否是预发环境
  static bool get isStaging => current == Environment.staging;

  /// 是否是正式环境
  static bool get isProduction => current == Environment.production;

  // ===========================================================================
  // 业务 API 配置
  // ===========================================================================

  /// 业务 API 服务器地址
  static String get apiBaseUrl {
    switch (current) {
      case Environment.development:
        return 'https://114.55.60.47:7799';
      case Environment.staging:
        return 'https://114.55.60.47:9933';
      case Environment.production:
        // TODO: 填写正式环境地址
        return 'https://114.55.60.47:7799'; // 临时使用开发环境地址
    }
  }

  /// 上传服务 Base URL
  static String get uploadServiceBaseUrl => apiBaseUrl;

  /// CDN Base URL
  static String get cdnBaseUrl => apiBaseUrl;

  // ===========================================================================
  // XMPP 服务器配置
  // ===========================================================================

  /// XMPP 服务器域名/IP
  ///
  /// 用于构建 JID: {uid}@{xmppDomain}
  static String get xmppDomain {
    switch (current) {
      case Environment.development:
        return '114.55.60.47';
      case Environment.staging:
        return '114.55.60.47';
      case Environment.production:
        // TODO: 填写正式环境 XMPP 域名
        return '114.55.60.47'; // 临时使用开发环境地址
    }
  }

  /// MUC (群聊) 服务域名
  ///
  /// 群聊 JID 格式: {roomId}@{mucDomain}
  static String get mucDomain => 'conference.$xmppDomain';

  /// HTTP 文件上传服务域名 (XEP-0363)
  static String get httpUploadDomain => 'upload.$xmppDomain';

  // ===========================================================================
  // XMPP 端口配置
  // ===========================================================================

  /// Native 端 TCP 端口 (STARTTLS)
  ///
  /// Mobile/Desktop 使用 TCP 连接
  static int get xmppTcpPort {
    switch (current) {
      case Environment.development:
        return 5222;
      case Environment.staging:
        return 6222;
      case Environment.production:
        // TODO: 填写正式环境端口
        return 5222; // 临时使用开发环境端口
    }
  }

  /// Web 端 WebSocket 端口 (非 TLS)
  ///
  /// ws://domain:{port}/ws
  static int get xmppWsPort {
    switch (current) {
      case Environment.development:
        return 5280;
      case Environment.staging:
        return 6280;
      case Environment.production:
        // TODO: 填写正式环境端口
        return 5280; // 临时使用开发环境端口
    }
  }

  /// Web 端 WebSocket 端口 (TLS)
  ///
  /// wss://domain:{port}/ws
  static int get xmppWssPort {
    switch (current) {
      case Environment.development:
        return 5443;
      case Environment.staging:
        return 6443;
      case Environment.production:
        // TODO: 填写正式环境端口
        return 5443; // 临时使用开发环境端口
    }
  }

  // ===========================================================================
  // 证书配置
  // ===========================================================================

  /// 是否允许自签名证书
  ///
  /// 开发和预发环境使用自签名证书
  /// 正式环境应使用正规证书
  static bool get allowSelfSignedCert {
    switch (current) {
      case Environment.development:
        return true;
      case Environment.staging:
        return true;
      case Environment.production:
        return true; // TODO: 正式证书后改为 false
    }
  }

  // ===========================================================================
  // 调试信息
  // ===========================================================================

  /// 环境名称（用于显示）
  static String get envName {
    switch (current) {
      case Environment.development:
        return '开发环境';
      case Environment.staging:
        return '预发环境';
      case Environment.production:
        return '正式环境';
    }
  }

  /// 环境标签（用于 UI 显示）
  static String get envTag {
    switch (current) {
      case Environment.development:
        return 'DEV';
      case Environment.staging:
        return 'STAGING';
      case Environment.production:
        return 'PROD';
    }
  }

  /// 是否显示环境标签
  ///
  /// 审核模式下不显示（优先级最高）
  /// 开发和预发环境始终显示，正式环境仅在非审核 Debug 模式显示
  static bool get showEnvTag {
    // 审核模式下不显示任何环境标签
    if (AppReviewConfig.isAppleReviewMode) return false;

    switch (current) {
      case Environment.development:
      case Environment.staging:
        return !AppReviewConfig.shouldHideDebugFeatures;
      case Environment.production:
        return AppReviewConfig.shouldShowDebugFeatures;
    }
  }

  /// 打印当前环境配置（用于调试）
  ///
  /// 打印条件：
  /// - 非审核模式
  /// - Debug 模式（任何环境）
  /// - 预发环境（即使是 Release 模式）
  static void printConfig() {
    // 审核模式下不打印
    if (AppReviewConfig.isAppleReviewMode) return;
    // 仅在 Debug 模式或预发环境打印，正式环境 Release 模式不打印
    if (!kDebugMode && isProduction) return;

    // ignore: avoid_print
    print('''
╔══════════════════════════════════════════════════════════════╗
║                    环境配置信息                               ║
╠══════════════════════════════════════════════════════════════╣
║  环境: $envName ($envTag)
║
║  业务 API:
║    - API Base URL: $apiBaseUrl
║    - CDN Base URL: $cdnBaseUrl
║
║  XMPP 服务器:
║    - Domain: $xmppDomain
║    - MUC Domain: $mucDomain
║    - HTTP Upload: $httpUploadDomain
║    - TCP 端口 (Native): $xmppTcpPort
║    - WS 端口 (Web): $xmppWsPort
║    - WSS 端口 (Web TLS): $xmppWssPort
║
║  安全:
║    - 允许自签名证书: $allowSelfSignedCert
╚══════════════════════════════════════════════════════════════╝
''');
  }

  /// 导出为 Map（用于调试页面显示）
  static Map<String, dynamic> toJson() => {
        'environment': envTag,
        'envName': envName,
        'api': {
          'baseUrl': apiBaseUrl,
          'cdnBaseUrl': cdnBaseUrl,
          'uploadBaseUrl': uploadServiceBaseUrl,
        },
        'xmpp': {
          'domain': xmppDomain,
          'mucDomain': mucDomain,
          'httpUploadDomain': httpUploadDomain,
          'tcpPort': xmppTcpPort,
          'wsPort': xmppWsPort,
          'wssPort': xmppWssPort,
        },
        'security': {
          'allowSelfSignedCert': allowSelfSignedCert,
        },
      };
}
