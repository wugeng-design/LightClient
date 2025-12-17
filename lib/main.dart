// 📱 Flutter 应用启动文件 (快速启动版)
// 这是整个应用的入口点，集成了系统初始化和快速启动

import 'dart:io';

// 🎨 Flutter 核心库 - 提供基础的 Widget 和 Material Design 组件
import 'package:flutter/material.dart';

// 🏗️ Riverpod 状态管理库 - 提供现代化的状态管理解决方案
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart'; // Provides [Player], [Media], [Playlist] etc.
import 'package:media_kit_video/media_kit_video.dart'; // Provides [VideoController] & [Video] etc.

// 🏠 应用主组件
import 'app/app.dart';

// 🚀 系统初始化工具
import 'app/initialization.dart';

// 📝 日志系统
import 'core/logging/logger.dart';
import 'core/logging/talker_logger_adapter.dart';
import 'features/im_v2/core/im_file_logger.dart';
import 'features/im_v2/core/im_debug_settings.dart';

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

  // 🔓 允许自签名证书（开发环境）
  HttpOverrides.global = DevHttpOverrides();

  try {
    // 🔥 初始化 Talker 日志系统 (优先初始化)
    await TalkerLoggerAdapter.init();

    // 📝 初始化 IM 文件日志（独立保存 IM 日志）
    await ImFileLogger.init();

    // ⚙️ 初始化 IM Debug 设置（数据库迁移时需要）
    await ImDebugSettings.initialize();

    // 🚀 系统级依赖初始化
    await SystemInitializer.initialize();
    Logger.info('✅ 系统初始化完成，启动应用');
  } catch (e) {
    Logger.error('❌ 应用启动失败', error: e);
    // 可以显示错误页面或重试
  }

  // Necessary initialization for package:media_kit.
  MediaKit.ensureInitialized();
  // 🏃‍♂️ 启动 Flutter 应用
  //
  // 🏗️ 架构层次：
  // ProviderScope (Riverpod 状态管理容器)
  //   └── AriseEdxApp (应用主组件)
  //       └── MaterialApp.router (Flutter 应用容器)
  //           └── 各种页面和组件 (快速启动优化)
  runApp(const ProviderScope(child: AriseEdxApp()));
}
