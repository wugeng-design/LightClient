/// EmojiPanel Widget 测试
///
/// Phase 12.1.3.6: Emoji 面板集成
///
/// 测试内容:
/// - Emoji 显示
/// - 点击回调
/// - 主题适配
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arise_edx/features/im_v2/presentation/widgets/input/emoji_panel.dart';

void main() {
  group('EmojiPanel Widget', () {
    late String? selectedEmoji;

    setUp(() {
      selectedEmoji = null;
    });

    Widget buildTestWidget({double height = 250}) {
      return MaterialApp(
        home: Scaffold(
          body: EmojiPanel(
            onEmojiSelected: (emoji) => selectedEmoji = emoji,
            height: height,
          ),
        ),
      );
    }

    group('显示', () {
      testWidgets('显示 emoji 列表', (tester) async {
        await tester.pumpWidget(buildTestWidget());

        // 验证至少显示一些 emoji（前几行应该可见）
        // 注意：只验证第一行的 emoji，避免滚动问题
        expect(find.text('😀'), findsOneWidget);
        expect(find.text('😃'), findsOneWidget);
        expect(find.text('😄'), findsOneWidget);
      });

      testWidgets('使用指定高度', (tester) async {
        await tester.pumpWidget(buildTestWidget(height: 300));

        final container = tester.widget<Container>(
          find.byType(Container).first,
        );
        final boxDecoration = container.decoration as BoxDecoration?;
        // Container 有装饰说明是主容器
        expect(boxDecoration, isNotNull);
      });
    });

    group('交互', () {
      testWidgets('点击 emoji 触发回调', (tester) async {
        await tester.pumpWidget(buildTestWidget());

        await tester.tap(find.text('😀'));
        await tester.pump();

        expect(selectedEmoji, equals('😀'));
      });

      testWidgets('点击不同 emoji 触发不同回调', (tester) async {
        await tester.pumpWidget(buildTestWidget());

        // 点击第一行的不同 emoji
        await tester.tap(find.text('😀'));
        await tester.pump();
        expect(selectedEmoji, equals('😀'));

        await tester.tap(find.text('😃'));
        await tester.pump();
        expect(selectedEmoji, equals('😃'));
      });
    });

    group('Emoji 常量', () {
      test('commonEmojis 不为空', () {
        expect(EmojiPanel.commonEmojis, isNotEmpty);
      });

      test('commonEmojis 包含常用 emoji', () {
        expect(EmojiPanel.commonEmojis, contains('😀'));
        expect(EmojiPanel.commonEmojis, contains('❤️'));
        expect(EmojiPanel.commonEmojis, contains('👍'));
      });

      test('commonEmojis 数量合理', () {
        // 应该有足够多的 emoji 供选择
        expect(EmojiPanel.commonEmojis.length, greaterThanOrEqualTo(50));
        // 但不要太多影响性能
        expect(EmojiPanel.commonEmojis.length, lessThanOrEqualTo(100));
      });

      test('commonEmojis 包含分类 emoji', () {
        // 表情
        expect(EmojiPanel.commonEmojis, contains('😀'));
        // 手势
        expect(EmojiPanel.commonEmojis, contains('👍'));
        // 爱心
        expect(EmojiPanel.commonEmojis, contains('❤️'));
        // 动物
        expect(EmojiPanel.commonEmojis, contains('🐶'));
        // 食物
        expect(EmojiPanel.commonEmojis, contains('🍎'));
        // 物品
        expect(EmojiPanel.commonEmojis, contains('🎉'));
        // 符号
        expect(EmojiPanel.commonEmojis, contains('✅'));
      });
    });

    group('主题', () {
      testWidgets('在 light 主题下显示', (tester) async {
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: EmojiPanel(
              onEmojiSelected: (_) {},
            ),
          ),
        ));

        expect(find.byType(EmojiPanel), findsOneWidget);
      });

      testWidgets('在 dark 主题下显示', (tester) async {
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: EmojiPanel(
              onEmojiSelected: (_) {},
            ),
          ),
        ));

        expect(find.byType(EmojiPanel), findsOneWidget);
      });
    });

    group('滚动', () {
      testWidgets('支持垂直滚动', (tester) async {
        await tester.pumpWidget(buildTestWidget(height: 100)); // 较小高度触发滚动

        // 查找 GridView
        expect(find.byType(GridView), findsOneWidget);

        // GridView 应该可以滚动
        final gridView = tester.widget<GridView>(find.byType(GridView));
        expect(gridView.scrollDirection, equals(Axis.vertical));
      });
    });
  });
}
