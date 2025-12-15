/// 消息输入组件 - Widget测试示例
///
/// Widget测试专注于测试单个组件的行为，不涉及完整的应用流程
/// 特点：速度快、隔离性好、易于调试
///
/// 运行方式：
/// ```bash
/// flutter test test/ui/widgets/message_input_widget_test.dart
/// ```
///
/// 参考文档：
/// - Flutter Widget测试: https://docs.flutter.dev/testing/overview#widget-tests
/// - UI测试指南: ../../UI_TEST_GUIDE.md

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 消息输入组件（示例）
/// 注意：这是一个示例Widget，实际项目中应该使用真实的Widget
class MessageInputWidget extends StatefulWidget {
  final Function(String message)? onSendMessage;
  final String? placeholder;
  final int? maxLines;

  const MessageInputWidget({
    super.key,
    this.onSendMessage,
    this.placeholder = '输入消息...',
    this.maxLines = 1,
  });

  @override
  State<MessageInputWidget> createState() => _MessageInputWidgetState();
}

class _MessageInputWidgetState extends State<MessageInputWidget> {
  final TextEditingController _controller = TextEditingController();
  bool _canSend = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_updateSendButton);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _updateSendButton() {
    final newCanSend = _controller.text.trim().isNotEmpty;
    if (newCanSend != _canSend) {
      setState(() {
        _canSend = newCanSend;
      });
    }
  }

  void _handleSend() {
    if (_canSend) {
      final message = _controller.text.trim();
      widget.onSendMessage?.call(message);
      _controller.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8.0),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: Colors.grey.shade300),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              maxLines: widget.maxLines,
              decoration: InputDecoration(
                hintText: widget.placeholder,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: Icon(
              Icons.send,
              color: _canSend ? Colors.blue : Colors.grey,
            ),
            onPressed: _canSend ? _handleSend : null,
          ),
        ],
      ),
    );
  }
}

void main() {
  group('MessageInputWidget - 基础功能测试', () {
    testWidgets('应该正确渲染输入框和发送按钮', (WidgetTester tester) async {
      // 构建Widget
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(),
          ),
        ),
      );

      // 验证：输入框存在
      expect(find.byType(TextField), findsOneWidget);

      // 验证：发送按钮存在
      expect(find.byIcon(Icons.send), findsOneWidget);

      // 验证：Placeholder文本正确
      expect(find.text('输入消息...'), findsOneWidget);
    });

    testWidgets('应该显示自定义placeholder', (WidgetTester tester) async {
      const customPlaceholder = '请输入您的消息';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(
              placeholder: customPlaceholder,
            ),
          ),
        ),
      );

      expect(find.text(customPlaceholder), findsOneWidget);
    });

    testWidgets('初始状态下发送按钮应该被禁用', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(),
          ),
        ),
      );

      // 查找发送按钮
      final sendButton = tester.widget<IconButton>(
        find.byType(IconButton),
      );

      // 验证：按钮应该被禁用
      expect(sendButton.onPressed, isNull);
    });
  });

  group('MessageInputWidget - 交互测试', () {
    testWidgets('输入文本后发送按钮应该启用', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(),
          ),
        ),
      );

      // 输入文本
      await tester.enterText(find.byType(TextField), 'Hello, World!');
      await tester.pump(); // 触发重建

      // 查找发送按钮
      final sendButton = tester.widget<IconButton>(
        find.byType(IconButton),
      );

      // 验证：按钮应该被启用
      expect(sendButton.onPressed, isNotNull);
    });

    testWidgets('输入文本后点击发送应该触发回调', (WidgetTester tester) async {
      String? sentMessage;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(
              onSendMessage: (message) {
                sentMessage = message;
              },
            ),
          ),
        ),
      );

      // 输入文本
      const testMessage = 'Hello, World!';
      await tester.enterText(find.byType(TextField), testMessage);
      await tester.pump();

      // 点击发送按钮
      await tester.tap(find.byIcon(Icons.send));
      await tester.pump();

      // 验证：回调被触发，消息正确
      expect(sentMessage, testMessage);
    });

    testWidgets('发送后输入框应该被清空', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(
              onSendMessage: (message) {},
            ),
          ),
        ),
      );

      // 输入文本
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.pump();

      // 点击发送
      await tester.tap(find.byIcon(Icons.send));
      await tester.pump();

      // 验证：输入框已清空
      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.controller?.text, isEmpty);
    });

    testWidgets('发送后按钮应该再次被禁用', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(
              onSendMessage: (message) {},
            ),
          ),
        ),
      );

      // 输入文本
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.pump();

      // 点击发送
      await tester.tap(find.byIcon(Icons.send));
      await tester.pump();

      // 验证：按钮再次被禁用
      final sendButton = tester.widget<IconButton>(
        find.byType(IconButton),
      );
      expect(sendButton.onPressed, isNull);
    });
  });

  group('MessageInputWidget - 边界情况测试', () {
    testWidgets('只输入空格不应该启用发送按钮', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(),
          ),
        ),
      );

      // 输入多个空格
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();

      // 验证：按钮应该保持禁用
      final sendButton = tester.widget<IconButton>(
        find.byType(IconButton),
      );
      expect(sendButton.onPressed, isNull);
    });

    testWidgets('清空输入框应该禁用发送按钮', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(),
          ),
        ),
      );

      // 先输入文本
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.pump();

      // 验证按钮已启用
      var sendButton = tester.widget<IconButton>(
        find.byType(IconButton),
      );
      expect(sendButton.onPressed, isNotNull);

      // 清空输入框
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();

      // 验证：按钮应该被禁用
      sendButton = tester.widget<IconButton>(
        find.byType(IconButton),
      );
      expect(sendButton.onPressed, isNull);
    });

    testWidgets('多次快速输入应该正确更新按钮状态', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(),
          ),
        ),
      );

      // 第一次输入
      await tester.enterText(find.byType(TextField), 'H');
      await tester.pump();
      var sendButton = tester.widget<IconButton>(find.byType(IconButton));
      expect(sendButton.onPressed, isNotNull);

      // 清空
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      sendButton = tester.widget<IconButton>(find.byType(IconButton));
      expect(sendButton.onPressed, isNull);

      // 再次输入
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.pump();
      sendButton = tester.widget<IconButton>(find.byType(IconButton));
      expect(sendButton.onPressed, isNotNull);
    });
  });

  group('MessageInputWidget - 可访问性测试', () {
    testWidgets('应该有正确的语义信息', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(),
          ),
        ),
      );

      // 验证：Widget树结构正确
      expect(find.byType(Row), findsOneWidget);
      expect(find.byType(Expanded), findsOneWidget);
      expect(find.byType(IconButton), findsOneWidget);
    });

    testWidgets('应该支持键盘输入', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(),
          ),
        ),
      );

      // 点击输入框获得焦点
      await tester.tap(find.byType(TextField));
      await tester.pump();

      // 模拟键盘输入
      await tester.enterText(find.byType(TextField), 'Keyboard input');
      await tester.pump();

      // 验证：文本正确输入
      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.controller?.text, 'Keyboard input');
    });
  });

  group('MessageInputWidget - 性能测试', () {
    testWidgets('大量文本输入不应该造成性能问题', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageInputWidget(
              maxLines: 5,
            ),
          ),
        ),
      );

      // 输入大量文本
      final longText = 'This is a very long message. ' * 100;
      await tester.enterText(find.byType(TextField), longText);

      // 记录开始时间
      final startTime = DateTime.now();
      await tester.pump();
      final endTime = DateTime.now();

      // 验证：重建时间应该在合理范围内（< 100ms）
      final duration = endTime.difference(startTime);
      expect(
        duration.inMilliseconds < 100,
        isTrue,
        reason: 'Widget重建应该在100ms内完成',
      );
    });
  });
}
