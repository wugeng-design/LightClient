/// 共享基础设施依赖注入配置
///
/// 功能职责：
/// - 管理共享基础设施组件的依赖注入
/// - 提供Dio、SharedPreferences、NetworkInfo等核心服务
/// - 支持不同环境的配置
/// - 为所有功能模块提供统一的基础设施访问
///
/// 设计模式：
/// - 依赖注入：通过Riverpod管理共享依赖
/// - 单例模式：确保基础设施组件的唯一性
/// - 工厂模式：创建和配置依赖实例
/// - 配置模式：支持环境相关配置

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/http/network_info.dart';
import '../../core/http/http_client_factory.dart';
import '../../core/http/auth/auth_interceptor.dart';
import '../../core/logging/talker_logger_adapter.dart';
import '../../core/config/app_constants.dart';
import '../../core/config/app_settings.dart';
import '../debug/debug_tools_setup.dart';

/// API Base URL
///
/// 服务器地址统一在 AppSettings 中配置
/// 本地 Mock: flutter run --dart-define=USE_MOCK=true
/// 环境切换: flutter run --dart-define=ENV=dev/staging/prod
const bool _useMockServer = bool.fromEnvironment('USE_MOCK', defaultValue: false);
String get _apiBaseUrl => _useMockServer ? AppDev.mockServerUrl : AppSettings.apiBaseUrl;

// ============================================================================
// 网络相关基础设施
// ============================================================================

/// 基础 Dio 实例（无拦截器）
///
/// 🔧 v2.8: 公开此 Provider，支持环境切换时 invalidate
/// 环境切换后调用 ref.invalidate(baseDioProvider) 会重建 Dio 实例
final baseDioProvider = Provider<Dio>((ref) {
  return HttpClientFactory.createDio(
    baseUrl: _apiBaseUrl,
    enableAuth: true,
    enableLogging: true,
    enableRetry: true,
  );
});

/// 🔥 全局认证拦截器 Provider
///
/// 用于在 AuthNotifier 中调用 clearPendingRequests()
/// 解决登录竞态条件：新用户登录时清除旧 session 的待处理请求
final globalAuthInterceptorProvider = Provider<SmartAuthInterceptor>((ref) {
  final dio = ref.watch(baseDioProvider);
  return SmartAuthInterceptor(ref, dio);
});

/// Dio实例Provider
///
/// 🔧 v2.8: 移除单例，支持环境热切换
/// 环境切换后通过 invalidate baseDioProvider 重建
final dioProvider = Provider<Dio>((ref) {
  final dio = ref.watch(baseDioProvider);

  // 添加认证拦截器
  final authInterceptor = ref.watch(globalAuthInterceptorProvider);
  dio.interceptors.add(authInterceptor);

  // 🔥 添加 Talker 网络日志拦截器 (用于 TalkerScreen)
  TalkerLoggerAdapter.addDioInterceptor(dio);

  // 🔥 添加 Debug Overlay HTTP 日志拦截器 (用于 Option+F12 HTTP 面板)
  final httpInterceptor = DebugToolsSetup.getDioHttpInterceptor();
  if (httpInterceptor != null) {
    dio.interceptors.add(httpInterceptor);
  }

  return dio;
});

/// 网络信息服务Provider (单例模式)
final networkInfoProvider = Provider<NetworkInfo>((ref) {
  return _networkInfoInstance;
});

/// NetworkInfo单例实例 (私有，外部无法直接访问)
final NetworkInfo _networkInfoInstance = NetworkInfo(connectivity: Connectivity());

// ============================================================================
// 存储相关基础设施
// ============================================================================

/// 共享偏好设置Provider (v2.7.1: ProviderScope Override 模式)
///
/// ⚠️ 重要：此 Provider 必须在 main.dart 中通过 ProviderScope.overrides 注入
/// main.dart 会预先调用 SharedPreferences.getInstance() 并注入实例
///
/// 设计理由：
/// - 避免 Provider 内部异步初始化导致的竞态条件
/// - SharedPreferences.getInstance() 在 main.dart 中只调用一次
/// - 后续所有依赖通过 Provider 同步获取已初始化的实例
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider 必须在 main.dart 的 ProviderScope.overrides 中注入',
  );
});

/// 安全存储Provider (如果需要的话)
// final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
//   return const FlutterSecureStorage();
// });

// ============================================================================
// 设备信息基础设施
// ============================================================================

/// 设备信息Provider (如果需要的话)
// final deviceInfoProvider = Provider<DeviceInfoPlugin>((ref) {
//   return DeviceInfoPlugin();
// });

// ============================================================================
// 环境配置基础设施
// ============================================================================

/// 环境配置Provider
final environmentProvider = Provider<String>((ref) {
  // 这里可以根据需要配置不同环境
  // 例如：development, staging, production
  return 'development';
});

// ============================================================================
// 错误处理和监控基础设施
// ============================================================================

// 错误监控服务已移除

// 错误恢复服务已移除

// 全局错误监控已移除

// ============================================================================
// 缓存管理服务
// ============================================================================

// 缓存服务Provider已移动到core/cache/cache_service.dart

// 缓存监控服务已移除

// ============================================================================
// 应用信息基础设施
// ============================================================================

/// 应用包信息 Provider
///
/// 从平台获取完整的包信息（版本号、Build号等）
final packageInfoProvider = FutureProvider<PackageInfo>((ref) async {
  return await PackageInfo.fromPlatform();
});

/// 应用版本信息 Provider
///
/// 从 pubspec.yaml 读取版本号，使用 package_info_plus
/// 返回格式: "v1.0.0"
final appVersionProvider = FutureProvider<String>((ref) async {
  final packageInfo = await ref.watch(packageInfoProvider.future);
  return 'v${packageInfo.version}';
});
