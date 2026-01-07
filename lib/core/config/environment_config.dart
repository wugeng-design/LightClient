/// 环境配置
///
/// 统一管理所有环境（开发、预发、正式）的服务器地址和端口配置
/// 通过 --dart-define=ENV=dev/staging/production 切换环境
///
/// 优先级:
/// 1. APPLE_REVIEW_MODE - 审核模式（UI 表现等同 Release）
/// 2. Build Configuration - Debug/Profile/Release
/// 3. 运行时覆盖 - 仅 Debug/Profile 模式可用
/// 4. ENV - 服务器环境（编译时配置）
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
  /// 默认为 production（生产环境）- 防御性设计，避免测试包误连开发服务器
  static const String _envString = String.fromEnvironment(
    'ENV',
    defaultValue: 'production',
  );

  /// 持久化存储的环境（非 Release 模式使用）
  static Environment? _storedEnvironment;

  /// 是否已初始化
  static bool _initialized = false;

  /// 是否允许运行时切换环境
  ///
  /// Debug 模式或内部测试模式允许
  static bool get canSwitchEnvironment => kDebugMode || AppReviewConfig.isInternalDist;

  /// 初始化环境配置
  ///
  /// 在应用启动时调用，从持久化存储读取环境
  /// 如果没有存储过，使用编译时环境作为默认值
  /// [envKey] 可选值: dev, staging, production, null
  static void initEnvironment(String? envKey) {
    if (_initialized) return;
    _initialized = true;

    if (!canSwitchEnvironment) {
      // App Store 模式：忽略存储，使用编译时环境
      _storedEnvironment = null;
      return;
    }

    // 非 Release 模式：使用存储的环境，如果没有则用编译时默认值
    _storedEnvironment = envKey != null
        ? _parseEnvironment(envKey)
        : _parseEnvironment(_envString); // 首次启动用编译时默认值
  }

  /// 重置环境配置（仅测试使用）
  ///
  /// 允许在测试中多次调用 [initEnvironment] 切换环境
  @visibleForTesting
  static void resetForTesting() {
    _initialized = false;
    _storedEnvironment = null;
  }

  /// 设置环境（切换环境时调用）
  ///
  /// 仅在 Debug/Profile 模式下有效
  ///
  /// 🔧 v2.8: 支持热切换，配合 Provider invalidate 立即生效
  /// 调用后需要 invalidate 相关 Provider（如 baseDioProvider）
  static void setEnvironment(Environment env) {
    if (!canSwitchEnvironment) return;
    _storedEnvironment = env;
  }

  /// 获取编译时环境（仅用于显示/调试）
  static Environment get compiledEnvironment => _parseEnvironment(_envString);

  /// 是否使用了存储的环境（非编译时默认）
  static bool get isStoredEnvironment =>
      _storedEnvironment != null && _storedEnvironment != compiledEnvironment;

  /// 解析环境字符串
  static Environment _parseEnvironment(String envStr) {
    switch (envStr.toLowerCase()) {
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

  /// 当前环境
  ///
  /// - App Store 模式：使用编译时环境
  /// - 内部测试模式：使用存储的环境（可切换）
  static Environment get current {
    if (!canSwitchEnvironment) {
      return compiledEnvironment;
    }
    // 🔥 防御性断言：确保在访问前已初始化
    // 如果触发此断言，说明有组件在 main.dart 的 initEnvironment() 之前访问了环境配置
    assert(
      _initialized,
      'EnvironmentConfig.current accessed before initEnvironment() was called. '
      'Ensure EnvironmentConfig.initEnvironment() is called early in main().',
    );
    // 非 Release 模式使用存储的环境
    return _storedEnvironment ?? compiledEnvironment;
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
        return 'https://light.walkinlight.ai'; // 正式环境 (443)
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
        return 'lightim.walkinlight.ai'; // 正式环境 (IM 独立部署)
    }
  }

  /// MUC (群聊) 服务域名
  ///
  /// 群聊 JID 格式: {roomId}@{mucDomain}
  static String get mucDomain => 'conference.$xmppDomain';  //TODO: 这里可能有bug, 需要改为从user的bareJid动态获取mucDomain

  /// HTTP 文件上传服务域名 (XEP-0363)
  ///
  /// mod_http_upload 组件地址，用于请求上传 slot
  /// 格式: upload.{xmppDomain}（ejabberd 默认配置）
  static String get httpUploadDomain => 'upload.$xmppDomain'; //TODO: 这里可能有bug, 需要改为从user的bareJid动态获取mucDomain

  // ===========================================================================
  // XMPP 端口配置
  // ===========================================================================
  // TODO: 现在xmpp相关的配置太分散了，实际直接写死成6个url或许是更方便的方法，直接拼接url或许是更方便的方法，这样就不需要再写这么多配置了。尤其是在prod下websocket和tcp是完全不同的domain, port, path  而且底层也不再需要拼接参数了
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
        return 6222; // 正式环境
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
        return 6280; // 正式环境 (如需要)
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
        return 6443; // 正式环境
    }
  }

  // ===========================================================================
  // 证书配置
  // ===========================================================================

  /// 是否允许自签名证书
  ///
  /// 开发和预发环境使用自签名证书
  /// 正式环境使用正规证书
  static bool get allowSelfSignedCert {
    switch (current) {
      case Environment.development:
        return true;
      case Environment.staging:
        return true;
      case Environment.production:
        return false; // 正式环境使用正规证书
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
