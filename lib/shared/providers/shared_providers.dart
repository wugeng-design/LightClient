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
import '../../core/config/app_config.dart';

/// API Base URL
///
/// 服务器地址统一在 AppConfig 中配置
/// 本地开发: flutter run --dart-define=USE_MOCK=true
/// 打包测试/Release: 使用 AppConfig.apiBaseUrl
const bool _useMockServer = bool.fromEnvironment('USE_MOCK', defaultValue: false);
const String _apiBaseUrl = _useMockServer ? AppConfig.mockServerUrl : AppConfig.apiBaseUrl;

// ============================================================================
// 网络相关基础设施
// ============================================================================

/// Dio实例Provider (单例模式)
/// 使用HttpClientFactory创建配置好的Dio实例，并添加认证拦截器
final dioProvider = Provider<Dio>((ref) {
  final dio = HttpClientFactory.createDio(
    baseUrl: _apiBaseUrl,
    enableAuth: true,
    enableLogging: true,
    enableRetry: true,
  );

  // 添加认证拦截器（传入 Dio 实例用于重试请求）
  final authInterceptor = ref.watch(smartAuthInterceptorProvider(dio));
  dio.interceptors.add(authInterceptor);

  // 🔥 添加 Talker 网络日志拦截器
  TalkerLoggerAdapter.addDioInterceptor(dio);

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

/// 共享偏好设置Provider (优化：使用StateNotifier处理异步初始化)
final sharedPreferencesProvider = StateNotifierProvider<SharedPreferencesNotifier, AsyncValue<SharedPreferences>>((
  ref,
) {
  return SharedPreferencesNotifier();
});

/// SharedPreferences状态管理器
class SharedPreferencesNotifier extends StateNotifier<AsyncValue<SharedPreferences>> {
  SharedPreferencesNotifier() : super(const AsyncValue.loading()) {
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = AsyncValue.data(prefs);
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
    }
  }
}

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

/// 应用版本信息 Provider
///
/// 从 pubspec.yaml 读取版本号，使用 package_info_plus
/// 返回格式: "v1.0.0"
final appVersionProvider = FutureProvider<String>((ref) async {
  final packageInfo = await PackageInfo.fromPlatform();
  return 'v${packageInfo.version}';
});
