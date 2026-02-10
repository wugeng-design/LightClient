// 📱 Flutter 应用启动文件 (快速启动版)
// 这是整个应用的入口点，集成了系统初始化和快速启动

import 'dart:io';

// 🎨 Flutter 核心库 - 提供基础的 Widget 和 Material Design 组件
import 'package:flutter/material.dart';

// 🏗️ Riverpod 状态管理库 - 提供现代化的状态管理解决方案
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart'; // Provides [Player], [Media], [Playlist] etc.
import 'package:package_info_plus/package_info_plus.dart';

// 💾 SharedPreferences - 本地存储
import 'package:shared_preferences/shared_preferences.dart';

// 🔐 安全存储（用于清理新安装时的残留 Keychain 数据）
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// 🏠 应用主组件
import 'app/app.dart';

// 🚀 系统初始化工具
import 'app/initialization.dart';

// 📝 日志系统
import 'core/logging/logger.dart';
import 'core/logging/talker_logger_adapter.dart';
import 'features/im_v2/core/logging/im_file_logger.dart';
import 'features/im_v2/core/logging/im_debug_settings.dart';

// 🔧 Provider 注入（v2.7.1）
import 'shared/providers/shared_providers.dart' show sharedPreferencesProvider;

// 🔧 Debug 工具
import 'shared/debug/debug_tools_setup.dart';

// ⚙️ 环境配置
import 'core/config/app_settings.dart';
import 'core/config/dist_config.dart';

/// 允许自签名证书的 HttpOverrides
///
/// 用于开发/测试环境连接自签名 HTTPS 服务器
/// TODO: 生产环境应该使用正式证书，移除此配置
class DevHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
  }
}

/// 🚀 应用启动函数
///
/// 快速启动优化：
/// - 系统级依赖预初始化
/// - 启动画面立即显示
/// - 认证状态快速检查
/// - 用户体验优化
void main() async {
  // 🔧 确保 Flutter 绑定已初始化
  WidgetsFlutterBinding.ensureInitialized();

  // 🔍 调试：验证分发配置（仅内部测试模式）
  if (DistConfig.isInternal) {
    // ignore: avoid_print
    print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    // ignore: avoid_print
    print('🔍 分发配置 (DIST=${const String.fromEnvironment('DIST', defaultValue: 'appstore')})');
    // ignore: avoid_print
    print('   isInternal: ${DistConfig.isInternal}');
    // ignore: avoid_print
    print('   enableDebugPanel: ${DistConfig.enableFloatingButton}');
    // ignore: avoid_print
    print('   canModifyConfig: ${AppSettings.canModifyConfig}');
    // ignore: avoid_print
    print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  }

  // 🎬 初始化 MediaKit（视频播放）
  MediaKit.ensureInitialized();

  // 🔓 允许自签名证书（开发环境）
  HttpOverrides.global = DevHttpOverrides();

  try {
    // 💾 优先初始化 SharedPreferences (修复竞态条件)
    // 确保所有 Provider 访问 SharedPreferences 时已经初始化完成
    final prefs = await SharedPreferences.getInstance();
    Logger.info('✅ SharedPreferences 初始化完成');

    // 🔐 新安装检测：清理残留的 Keychain 数据
    // iOS Keychain 在删除 App 后不会被清除，会导致重装后出现旧 token
    // SharedPreferences 会在删除 App 时清除，所以用它来检测新安装
    await _clearKeychainIfFreshInstall(prefs);

    // 🔄 覆盖安装检测：版本变化时强制登出（已禁用，保持登录态）
    // await _logoutIfVersionChanged(prefs);

    // ⚙️ 🔥 应用设置统一初始化（在任何可能访问 API URL 的组件之前）
    // 一行搞定：服务器环境 + XMPP 传输类型 + 打印配置
    AppSettings.initialize(prefs);
    Logger.info(
      '🔧 服务器: ${AppSettings.serverTag} | '
      'XMPP: ${AppSettings.currentTransport.displayName}',
    );

    // 🔥 初始化 Talker 日志系统
    await TalkerLoggerAdapter.init();

    // 🔗 桥接 Talker 日志到 Debug Overlay（右下角小虫子面板）
    DebugToolsSetup.bridgeTalkerToLogBucket();

    // 📝 初始化 IM 文件日志（独立保存 IM 日志）
    await ImFileLogger.init();

    // ⚙️ 初始化 IM Debug 设置（数据库迁移时需要）
    await ImDebugSettings.initialize();

    // 🚀 系统级依赖初始化
    await SystemInitializer.initialize();
    Logger.info('✅ 系统初始化完成，启动应用');

    // 🏃‍♂️ 启动 Flutter 应用（v2.7.1: 注入 SharedPreferences 实例）
    //
    // 🏗️ 架构层次：
    // ProviderScope (Riverpod 状态管理容器 + SharedPreferences 注入)
    //   └── AriseEdxApp (应用主组件)
    //       └── MaterialApp.router (Flutter 应用容器)
    //           └── 各种页面和组件 (快速启动优化)
    runApp(
      ProviderScope(
        // 🔧 Debug 工具: Riverpod 状态追踪 Observer
        observers: DebugToolsSetup.riverpodObservers,
        overrides: [
          // 注入已初始化的 SharedPreferences 实例，避免竞态条件
          sharedPreferencesProvider.overrideWith((ref) => prefs),
        ],
        child: const AriseEdxApp(),
      ),
    );
  } catch (e) {
    Logger.error('❌ 应用启动失败', error: e);
    // 可以显示错误页面或重试
  }
}

/// 🔐 新安装检测：清理残留的 Keychain 数据
///
/// iOS 的 Keychain 在删除 App 后不会被清除，这会导致：
/// 1. 重装 App 后，旧的 token 仍然存在
/// 2. App 启动时读取到旧 token，短暂显示已登录状态
/// 3. Token 验证失败后才跳转到登录页，造成闪烁
///
/// 解决方案：
/// - SharedPreferences 在删除 App 时会被清除
/// - 使用 SharedPreferences 中的标记来检测是否为新安装
/// - 如果是新安装，清除 Keychain 中的所有数据
Future<void> _clearKeychainIfFreshInstall(SharedPreferences prefs) async {
  const installFlagKey = 'app_installed_flag';

  final isInstalled = prefs.getBool(installFlagKey) ?? false;

  if (!isInstalled) {
    Logger.info('🔐 检测到新安装，清理 Keychain 残留数据...');

    try {
      // 使用与 SecureStorageService 相同的配置
      const storage = FlutterSecureStorage(
        aOptions: AndroidOptions(encryptedSharedPreferences: true),
        iOptions: IOSOptions(
          accessibility: KeychainAccessibility.first_unlock_this_device,
        ),
      );

      await storage.deleteAll();
      Logger.info('✅ Keychain 数据已清理');

      // 设置安装标记
      await prefs.setBool(installFlagKey, true);
      Logger.info('✅ 安装标记已设置');
    } catch (e) {
      Logger.warning('⚠️ 清理 Keychain 失败', error: e);
      // 即使清理失败，也设置标记，避免每次启动都尝试清理
      await prefs.setBool(installFlagKey, true);
    }
  }
}

/// 🔄 覆盖安装检测：版本变化时设置待登出标记
///
/// 当应用版本号发生变化时（覆盖安装），设置标记让 AuthNotifier 执行完整登出流程
/// 这确保了版本升级后：
/// - 清理 IM 会话状态
/// - 调用推送设备注销 API
/// - 清理用户业务缓存
/// - 调用主登出 API
/// - 清除本地存储的 Token 和用户信息
///
/// 检测逻辑：
/// - 获取当前应用版本号（version + buildNumber）
/// - 与 SharedPreferences 中存储的上次版本号比较
/// - 如果版本变化，设置 pending_upgrade_logout 标记
/// - AuthNotifier 初始化时检查此标记并执行完整登出
/// - 更新存储的版本号
Future<void> _logoutIfVersionChanged(SharedPreferences prefs) async {
  const lastVersionKey = 'app_last_version';
  const pendingLogoutKey = 'pending_upgrade_logout';

  try {
    // 获取当前应用版本信息
    final packageInfo = await PackageInfo.fromPlatform();
    final currentVersion = '${packageInfo.version}+${packageInfo.buildNumber}';

    // 获取上次存储的版本
    final lastVersion = prefs.getString(lastVersionKey);

    if (lastVersion != null && lastVersion != currentVersion) {
      Logger.info('🔄 检测到版本变化: $lastVersion -> $currentVersion');
      Logger.info('🔄 设置待登出标记，AuthNotifier 将执行完整登出流程');

      // 设置待登出标记，让 AuthNotifier 执行完整登出
      await prefs.setBool(pendingLogoutKey, true);
    }

    // 更新存储的版本号
    await prefs.setString(lastVersionKey, currentVersion);
  } catch (e) {
    Logger.warning('⚠️ 版本检测失败', error: e);
  }
}
