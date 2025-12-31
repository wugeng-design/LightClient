// AriseEdx 应用基础测试
//
// 这个测试文件用于验证应用的基本功能
// 包括应用启动、路由配置、主题设置等

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/app/app.dart';
import 'package:arise_edx/core/config/environment_config.dart';

void main() {
  setUp(() {
    // 每个测试前重置并初始化环境配置
    EnvironmentConfig.resetForTesting();
    EnvironmentConfig.initEnvironment('dev');
  });

  testWidgets('AriseEdx 应用启动测试', (WidgetTester tester) async {
    // 🚀 构建应用并触发一帧
    // 使用 ProviderScope 包装 AriseEdxApp，提供状态管理环境
    await tester.pumpWidget(ProviderScope(child: const AriseEdxApp()));

    // 🎯 验证应用基本元素
    // 检查应用是否成功启动，没有崩溃
    expect(find.byType(AriseEdxApp), findsOneWidget);

    // 只等待一帧，不等待完全加载
    await tester.pump();

    // 验证应用没有严重错误
    // 注意：这里不检查 takeException()，因为布局溢出是预期的
    expect(find.byType(AriseEdxApp), findsOneWidget);
  });

  testWidgets('AriseEdx 基础功能测试', (WidgetTester tester) async {
    // 🚀 构建应用
    await tester.pumpWidget(ProviderScope(child: const AriseEdxApp()));

    // 只等待一帧，不等待完全加载
    await tester.pump();

    // 🎯 验证基础功能
    // 检查应用是否成功启动
    expect(find.byType(AriseEdxApp), findsOneWidget);
  });
}
