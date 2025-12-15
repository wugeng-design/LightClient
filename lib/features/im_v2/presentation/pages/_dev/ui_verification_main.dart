import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../providers/conversation_provider.dart';
import '../conversation_list_page.dart';
import 'test_data_generator.dart';

/// Phase 11 Repository Track 验证入口
///
/// 验证内容:
/// - ✅ Database-driven 架构（真实数据）
/// - ✅ 响应式 UI 更新（Stream 自动推送）
/// - ✅ 左滑操作持久化（数据库）
/// - ✅ 空状态、加载状态、错误状态
///
/// 功能:
/// - 主题切换（Light/Dark）
/// - 生成测试数据（插入 10 条会话）
/// - 清空测试数据
///
/// 运行方式:
/// ```bash
/// flutter run -t lib/features/im_v2/presentation/pages/_dev/ui_verification_main.dart
/// ```
void main() {
  runApp(
    const ProviderScope(
      child: ImV2VerificationApp(),
    ),
  );
}

class ImV2VerificationApp extends StatefulWidget {
  const ImV2VerificationApp({super.key});

  @override
  State<ImV2VerificationApp> createState() => _ImV2VerificationAppState();
}

class _ImV2VerificationAppState extends State<ImV2VerificationApp> {
  ThemeMode _themeMode = ThemeMode.light;

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IM v2 Repository Track Test',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        brightness: Brightness.light,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: Consumer(
        builder: (context, ref, child) => Scaffold(
          body: ConversationListPage(),
          appBar: AppBar(
            title: const Text('Phase 11 Test'),
            actions: [
              // 生成测试数据
              IconButton(
                icon: const Icon(Icons.add_circle_outline),
                tooltip: '生成测试数据',
                onPressed: () async {
                  final dao = ref.read(conversationsDaoProvider);
                  await TestDataGenerator.generateConversations(dao);
                  if (context.mounted) {
                    AppToast.success(context, '已生成 10 条测试数据');
                  }
                },
              ),
              // 清空数据
              IconButton(
                icon: const Icon(Icons.delete_sweep),
                tooltip: '清空所有数据',
                onPressed: () async {
                  final dao = ref.read(conversationsDaoProvider);
                  await TestDataGenerator.clearAll(dao);
                  if (context.mounted) {
                    AppToast.info(context, '已清空所有数据');
                  }
                },
              ),
              // 切换主题
              IconButton(
                icon: Icon(
                  _themeMode == ThemeMode.light
                      ? Icons.dark_mode
                      : Icons.light_mode,
                ),
                tooltip: '切换主题',
                onPressed: _toggleTheme,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
