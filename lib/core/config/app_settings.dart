/// 应用运行时设置
///
/// 统一管理所有可在运行时修改的配置项，包括：
/// - 服务器环境（dev/staging/prod）
/// - XMPP 传输协议（tcp/websocket）
/// - 用户偏好（语言、主题等，待扩展）
///
/// ## 设计原则
///
/// 1. **分层管理**：编译时默认 → 持久化存储 → 运行时值
/// 2. **统一入口**：所有配置通过 [ConfigEntry] 管理
/// 3. **类型安全**：泛型配置项，编译时类型检查
///
/// ## 使用方式
///
/// ### 初始化（main.dart）
/// ```dart
/// final prefs = await SharedPreferences.getInstance();
/// AppSettings.initialize(prefs);
/// ```
///
/// ### 读取配置
/// ```dart
/// final serverEnv = AppSettings.server.value;
/// final apiUrl = AppSettings.apiBaseUrl;
/// final transport = AppSettings.currentTransport;
/// ```
///
/// ### 修改并持久化
/// ```dart
/// await AppSettings.server.save(ServerEnv.staging);
/// await AppSettings.xmppTransport.save(XmppTransport.websocket);
/// ```
///
/// ## 添加新配置项
///
/// 1. 添加 Key 常量
/// 2. 定义 ConfigEntry 实例
/// 3. 添加到 _allEntries 列表
/// 4. （可选）添加派生 getter
///
/// 示例：
/// ```dart
/// // Step 1: 添加 Key
/// static const keyMyFeature = 'app_my_feature';
///
/// // Step 2: 定义 ConfigEntry
/// static final myFeature = ConfigEntry<MyEnum>(
///   key: keyMyFeature,
///   defaultValue: MyEnum.defaultOption,
///   parse: MyEnum.fromKey,
///   serialize: (e) => e.key,
/// );
///
/// // Step 3: 添加到 _allEntries
/// static final List<ConfigEntryBase> _allEntries = [
///   server,
///   xmppTransport,
///   myFeature,  // 新增
/// ];
/// ```
library;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/im_v2/data/features/conversations/datasources/data_source_mode.dart';
import 'config_entry.dart';
import 'dist_config.dart';

// 导出 DataSourceMode，方便外部导入
export '../../features/im_v2/data/features/conversations/datasources/data_source_mode.dart';

// 导出依赖类型，方便外部导入
export 'config_entry.dart' show ConfigEntry, ConfigEntryBase;

// ============================================================================
// Enum 定义
// ============================================================================

/// 服务器环境
///
/// 控制应用连接的后端服务器。
enum ServerEnv {
  /// 开发环境
  dev('dev', '开发环境', 'DEV'),

  /// 预发环境
  staging('staging', '预发环境', 'STAGING'),

  /// 正式环境
  prod('prod', '正式环境', 'PROD');

  /// 存储/序列化用的 key
  final String key;

  /// 用户可见的显示名称
  final String displayName;

  /// 简短标签（用于 UI 角标）
  final String tag;

  const ServerEnv(this.key, this.displayName, this.tag);

  /// 从存储字符串解析
  ///
  /// 支持以下格式：
  /// - dev, development, debug → dev
  /// - staging, stage, pre → staging
  /// - prod, production, release → prod
  static ServerEnv fromKey(String key) {
    switch (key.toLowerCase()) {
      case 'dev':
      case 'development':
      case 'debug':
        return ServerEnv.dev;
      case 'staging':
      case 'stage':
      case 'pre':
        return ServerEnv.staging;
      case 'prod':
      case 'production':
      case 'release':
        return ServerEnv.prod;
      default:
        return ServerEnv.prod; // 默认生产环境
    }
  }

  /// 从编译时环境变量获取默认值
  static ServerEnv _defaultFromCompileTime() {
    const envStr = String.fromEnvironment('SERVER_ENV', defaultValue: 'prod');
    return fromKey(envStr);
  }
}

/// IM 认证方式
///
/// 控制 IM 登录时使用的认证凭证类型。
enum ImAuthMethod {
  /// 使用用户登录密码（MVP 临时方案）
  ///
  /// 登录时存储用户密码到 SecureStorage，IM 连接时使用。
  /// 简单直接，但安全性较低。
  password('password', '用户密码', 'MVP方案：使用登录密码'),

  /// 使用 IM Token（正式方案）
  ///
  /// 登录后从服务器获取专用 IM Token。
  /// 安全性更高，Token 可独立过期和刷新。
  token('token', 'IM Token', '正式方案：使用服务器Token');

  /// 存储/序列化用的 key
  final String key;

  /// 用户可见的显示名称
  final String displayName;

  /// 描述说明
  final String description;

  const ImAuthMethod(this.key, this.displayName, this.description);

  /// 从存储字符串解析
  static ImAuthMethod fromKey(String key) {
    return ImAuthMethod.values.firstWhere(
      (m) => m.key == key.toLowerCase(),
      orElse: () => ImAuthMethod.token, // 默认使用 Token
    );
  }
}

/// XMPP 传输协议
///
/// 控制 XMPP 连接使用的传输层协议。
enum XmppTransport {
  /// TCP 直连（使用 STARTTLS 加密）
  ///
  /// 优点：延迟低，连接稳定
  /// 适用：移动端、桌面端
  tcp('tcp', 'TCP', '传统连接，延迟低'),

  /// WebSocket 连接
  ///
  /// 优点：可穿透防火墙，跨境访问更可靠
  /// 适用：Web 端、特殊网络环境
  websocket('websocket', 'WebSocket', '穿透防火墙，更可靠');

  /// 存储/序列化用的 key
  final String key;

  /// 用户可见的显示名称
  final String displayName;

  /// 描述说明
  final String description;

  const XmppTransport(this.key, this.displayName, this.description);

  /// 从存储字符串解析
  static XmppTransport fromKey(String key) {
    return XmppTransport.values.firstWhere(
      (t) => t.key == key.toLowerCase(),
      orElse: () => XmppTransport.websocket,
    );
  }
}

// ============================================================================
// 主类
// ============================================================================

/// 应用运行时设置
class AppSettings {
  AppSettings._();

  // ==========================================================================
  // Key 常量
  // ==========================================================================

  /// 服务器环境存储 Key
  static const keyServer = 'app_server';

  /// XMPP 传输协议存储 Key
  static const keyXmppTransport = 'app_xmpp_transport';

  /// IM 认证方式存储 Key
  static const keyImAuthMethod = 'app_im_auth_method';

  /// IM 数据源模式存储 Key
  static const keyImDataSourceMode = 'app_im_data_source_mode';

  // 预留扩展：
  // static const keyLanguage = 'app_language';
  // static const keyTheme = 'app_theme';
  // static const keyFontSize = 'app_font_size';

  // ==========================================================================
  // 配置项定义
  // ==========================================================================

  /// 编译时环境（从 --dart-define 读取）
  static const String _compiledEnv = String.fromEnvironment(
    'SERVER_ENV',
    defaultValue: 'prod',
  );

  /// 服务器环境配置项
  static final server = ConfigEntry<ServerEnv>(
    key: keyServer,
    defaultValue: ServerEnv._defaultFromCompileTime(),
    parse: ServerEnv.fromKey,
    serialize: (e) => e.key,
  );

  /// XMPP 传输协议配置项
  static final xmppTransport = ConfigEntry<XmppTransport>(
    key: keyXmppTransport,
    defaultValue: XmppTransport.websocket, // 默认使用 WebSocket
    parse: XmppTransport.fromKey,
    serialize: (t) => t.key,
  );

  /// IM 认证方式配置项
  static final imAuthMethod = ConfigEntry<ImAuthMethod>(
    key: keyImAuthMethod,
    defaultValue: ImAuthMethod.token, // 默认使用 IM Token
    parse: ImAuthMethod.fromKey,
    serialize: (m) => m.key,
  );

  /// IM 数据源模式配置项
  ///
  /// 控制会话列表数据来源：
  /// - xmpp: 纯 XMPP 模式
  /// - hybrid: ClassId + XMPP 混合模式
  /// - api: 全 API 增量模式（默认）
  static final imDataSourceMode = ConfigEntry<DataSourceMode>(
    key: keyImDataSourceMode,
    defaultValue: DataSourceMode.apiIncremental, // 默认全 API 增量模式
    parse: DataSourceMode.fromKey,
    serialize: (m) => m.key,
  );

  /// 所有配置项（用于批量初始化）
  static final List<ConfigEntryBase> _allEntries = [
    server,
    xmppTransport,
    imAuthMethod,
    imDataSourceMode,
  ];

  // ==========================================================================
  // 初始化
  // ==========================================================================

  static bool _initialized = false;

  /// 是否允许运行时切换配置
  ///
  /// Debug 模式或内部测试模式允许
  static bool get canModifyConfig => kDebugMode || DistConfig.isInternal;

  /// 迁移版本 Key
  static const _keyMigrationVersion = 'app_settings_migration_version';

  /// 当前迁移版本
  static const _currentMigrationVersion = 1;

  /// 统一初始化入口
  ///
  /// 在 main.dart 中调用：
  /// ```dart
  /// final prefs = await SharedPreferences.getInstance();
  /// AppSettings.initialize(prefs);
  /// ```
  static void initialize(SharedPreferences prefs) {
    if (_initialized) return;
    _initialized = true;

    if (!canModifyConfig) {
      // App Store 模式：不加载存储，使用编译时默认值
      return;
    }

    // 执行迁移（清除旧的服务器设置，使用默认 prod）
    _runMigrations(prefs);

    // 批量加载所有配置
    for (final entry in _allEntries) {
      entry.load(prefs);
    }

    printConfig();
  }

  /// 执行配置迁移
  static void _runMigrations(SharedPreferences prefs) {
    final storedVersion = prefs.getInt(_keyMigrationVersion) ?? 0;

    if (storedVersion < 1) {
      // 迁移 1: 清除旧的服务器设置，默认使用 prod
      prefs.remove(keyServer);
      debugPrint('🔧 AppSettings 迁移: 清除旧服务器设置，默认使用 prod');
    }

    // 更新迁移版本
    if (storedVersion < _currentMigrationVersion) {
      prefs.setInt(_keyMigrationVersion, _currentMigrationVersion);
    }
  }

  /// 重置（仅测试用）
  @visibleForTesting
  static void resetForTesting() {
    _initialized = false;
    for (final entry in _allEntries) {
      entry.reset();
    }
  }

  // ==========================================================================
  // 便捷访问器
  // ==========================================================================

  /// 当前服务器环境
  static ServerEnv get current => server.value;

  /// 当前传输协议
  static XmppTransport get currentTransport => xmppTransport.value;

  /// 当前 IM 认证方式
  static ImAuthMethod get currentImAuthMethod => imAuthMethod.value;

  /// 是否使用密码认证（MVP 方案）
  static bool get usePasswordAuth => currentImAuthMethod == ImAuthMethod.password;

  /// 是否使用 Token 认证（正式方案）
  static bool get useTokenAuth => currentImAuthMethod == ImAuthMethod.token;

  /// 当前 IM 数据源模式
  static DataSourceMode get currentDataSourceMode => imDataSourceMode.value;

  /// 编译时环境（用于显示对比）
  static ServerEnv get compiledServer => ServerEnv.fromKey(_compiledEnv);

  /// 是否使用了存储的环境（非编译时默认）
  static bool get isServerOverridden => server.isOverridden;

  /// 是否是开发环境
  static bool get isDev => current == ServerEnv.dev;

  /// 是否是预发环境
  static bool get isStaging => current == ServerEnv.staging;

  /// 是否是正式环境
  static bool get isProd => current == ServerEnv.prod;

  /// 环境名称（用于显示）
  static String get serverName => current.displayName;

  /// 环境标签（用于 UI 显示）
  static String get serverTag => current.tag;

  /// 是否显示环境标签
  static bool get showServerTag {
    if (DistConfig.isAppStore && !kDebugMode) return false;
    return current != ServerEnv.prod || DistConfig.shouldShowDebugFeatures;
  }

  // ==========================================================================
  // 业务 API 配置
  // ==========================================================================

  /// 业务 API 服务器地址
  static String get apiBaseUrl {
    switch (current) {
      case ServerEnv.dev:
        return 'https://114.55.60.47:7799';
      case ServerEnv.staging:
        return 'https://114.55.60.47:9933';
      case ServerEnv.prod:
        return 'https://light.walkinlight.ai';
    }
  }

  /// 上传服务 Base URL
  static String get uploadServiceBaseUrl => apiBaseUrl;

  /// CDN Base URL
  static String get cdnBaseUrl => apiBaseUrl;

  // ==========================================================================
  // XMPP 连接配置
  // ==========================================================================

  /// XMPP TCP 连接地址 (Native 端使用)
  ///
  /// 格式: host:port（底层使用 STARTTLS 加密）
  static String get xmppTcpUrl {
    switch (current) {
      case ServerEnv.dev:
        return '114.55.60.47:5222';
      case ServerEnv.staging:
        return '114.55.60.47:6222';
      case ServerEnv.prod:
        return 'lightim.walkinlight.ai:6222';
    }
  }

  /// XMPP WebSocket 连接地址 (Web 端 / 跨境使用)
  ///
  /// 格式: wss://domain:port/path（完整 URL）
  static String get xmppWebsocketUrl {
    switch (current) {
      case ServerEnv.dev:
        return 'wss://114.55.60.47:5443/ws';
      case ServerEnv.staging:
        return 'wss://114.55.60.47:6443/ws';
      case ServerEnv.prod:
        return 'wss://light.walkinlight.ai/im/ws';
    }
  }

  /// 当前 XMPP 地址（根据传输协议选择）
  static String get currentXmppUrl {
    return currentTransport == XmppTransport.websocket ? xmppWebsocketUrl : xmppTcpUrl;
  }

  /// 从 TCP URL 提取 host
  static String get xmppTcpHost => xmppTcpUrl.split(':').first;

  /// 从 TCP URL 提取 port
  static int get xmppTcpPort => int.parse(xmppTcpUrl.split(':').last);

  /// 从 WebSocket URL 提取 host
  static String get xmppWsHost => Uri.parse(xmppWebsocketUrl).host;

  /// 从 WebSocket URL 提取 port (默认 443)
  static int get xmppWssPort {
    final uri = Uri.parse(xmppWebsocketUrl);
    return uri.hasPort ? uri.port : 443;
  }

  // ==========================================================================
  // 证书配置
  // ==========================================================================

  /// 是否允许自签名证书
  ///
  /// 开发和预发环境使用自签名证书
  /// 正式环境使用正规证书
  static bool get allowSelfSignedCert => current != ServerEnv.prod;

  // ==========================================================================
  // 调试信息
  // ==========================================================================

  /// 打印当前配置（用于调试）
  static void printConfig() {
    if (DistConfig.isAppStore && !kDebugMode) return;
    if (!kDebugMode && isProd) return;

    final serverStatus = isServerOverridden ? '[已覆盖]' : '[默认]';
    final transportStatus = xmppTransport.isOverridden ? '[已覆盖]' : '[默认]';
    final authStatus = imAuthMethod.isOverridden ? '[已覆盖]' : '[默认]';
    final dataSourceStatus = imDataSourceMode.isOverridden ? '[已覆盖]' : '[默认]';

    debugPrint('''
╔══════════════════════════════════════════════════════════════╗
║                    AppSettings 配置信息                       ║
╠══════════════════════════════════════════════════════════════╣
║  服务器: $serverName (${current.tag}) $serverStatus
║  传输: ${currentTransport.displayName} $transportStatus
║  IM认证: ${currentImAuthMethod.displayName} $authStatus
║  IM数据源: ${currentDataSourceMode.displayName} $dataSourceStatus
║
║  业务 API:
║    - API Base URL: $apiBaseUrl
║    - CDN Base URL: $cdnBaseUrl
║
║  XMPP 连接:
║    - TCP URL: $xmppTcpUrl
║    - WebSocket URL: $xmppWebsocketUrl
║    - (MUC/Upload 域名从用户 JID 动态获取)
║
║  安全:
║    - 允许自签名证书: $allowSelfSignedCert
╚══════════════════════════════════════════════════════════════╝
''');
  }

  /// 导出为 Map（用于调试页面显示）
  static Map<String, dynamic> toJson() => {
        'server': current.tag,
        'serverName': serverName,
        'isServerOverridden': isServerOverridden,
        'transport': currentTransport.displayName,
        'transportOverridden': xmppTransport.isOverridden,
        'imAuthMethod': currentImAuthMethod.displayName,
        'imAuthMethodOverridden': imAuthMethod.isOverridden,
        'imDataSourceMode': currentDataSourceMode.displayName,
        'imDataSourceModeOverridden': imDataSourceMode.isOverridden,
        'api': {
          'baseUrl': apiBaseUrl,
          'cdnBaseUrl': cdnBaseUrl,
          'uploadBaseUrl': uploadServiceBaseUrl,
        },
        'xmpp': {
          'tcpUrl': xmppTcpUrl,
          'websocketUrl': xmppWebsocketUrl,
          'note': 'domain/MUC/Upload 从用户 JID 动态获取',
        },
        'security': {
          'allowSelfSignedCert': allowSelfSignedCert,
        },
      };
}

// ============================================================================
// 兼容别名（过渡期使用，后续删除）
// ============================================================================

/// @deprecated Use [AppSettings] instead
@Deprecated('Use AppSettings instead')
typedef EnvironmentConfig = AppSettings;

/// @deprecated Use [ServerEnv] instead
@Deprecated('Use ServerEnv instead')
typedef Environment = ServerEnv;

/// @deprecated Use [XmppTransport] instead
@Deprecated('Use XmppTransport instead')
typedef TransportType = XmppTransport;
