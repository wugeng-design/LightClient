// 📱 Flutter 应用启动文件 (快速启动版)
// 这是整个应用的入口点，集成了系统初始化和快速启动

import 'dart:io';

// 🎨 Flutter 核心库 - 提供基础的 Widget 和 Material Design 组件
import 'package:flutter/material.dart';

// 🏗️ Riverpod 状态管理库 - 提供现代化的状态管理解决方案
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart'; // Provides [Player], [Media], [Playlist] etc.

// 💾 SharedPreferences - 本地存储
import 'package:shared_preferences/shared_preferences.dart';

// 🏠 应用主组件
import 'app/app.dart';

// 🚀 系统初始化工具
import 'app/initialization.dart';

// 📝 日志系统
import 'core/logging/logger.dart';
import 'core/logging/talker_logger_adapter.dart';
import 'features/im_v2/core/im_file_logger.dart';
import 'features/im_v2/core/im_debug_settings.dart';

// 🔧 Provider 注入（v2.7.1）
import 'shared/providers/shared_providers.dart' show sharedPreferencesProvider;

// 🔧 Debug 工具
import 'shared/debug/debug_tools_setup.dart';

// ⚙️ 环境配置
import 'core/config/app_review_config.dart';
import 'core/config/environment_config.dart';
// AppConfigStorage 不再在 main.dart 直接使用，环境配置直接从 prefs 读取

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

  // 🔍 调试：验证审核模式配置（仅非审核模式）
  if (AppReviewConfig.shouldShowDebugFeatures) {
    // ignore: avoid_print
    print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    // ignore: avoid_print
    print('🔍 AppReviewConfig 调试信息');
    // ignore: avoid_print
    print('   APPLE_REVIEW_MODE raw: "${const String.fromEnvironment('APPLE_REVIEW_MODE', defaultValue: 'NOT_SET')}"');
    // ignore: avoid_print
    print('   isAppleReviewMode: ${AppReviewConfig.isAppleReviewMode}');
    // ignore: avoid_print
    print('   shouldShowDebugFeatures: ${AppReviewConfig.shouldShowDebugFeatures}');
    // ignore: avoid_print
    print('   shouldHideDebugFeatures: ${AppReviewConfig.shouldHideDebugFeatures}');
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

    // ⚙️ 🔥 环境配置必须最先初始化（在任何可能访问 API URL 的组件之前）
    // 直接从 prefs 读取，避免 AppConfigStorage 的额外初始化
    // Key 与 AppConfigStorage._keyRuntimeEnv 保持一致
    final savedEnv = prefs.getString('debug_runtime_env');
    EnvironmentConfig.initEnvironment(savedEnv);
    Logger.info('🔧 当前环境: ${EnvironmentConfig.envTag} (存储: ${savedEnv ?? "未设置"})');

    // 📋 打印环境配置（尽早打印，便于调试）
    EnvironmentConfig.printConfig();

    // 🔥 初始化 Talker 日志系统
    await TalkerLoggerAdapter.init();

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
