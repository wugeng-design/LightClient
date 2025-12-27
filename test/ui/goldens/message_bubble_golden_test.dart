/// 消息气泡组件 - Golden测试示例
///
/// Golden测试（视觉回归测试）用于确保UI在视觉上保持一致
/// 特点：捕获Widget的像素级截图并与基准图像比较
///
/// 运行方式：
/// ```bash
/// # 生成/更新Golden文件
/// flutter test --update-goldens test/ui/goldens/message_bubble_golden_test.dart
///
/// # 运行Golden测试
/// flutter test test/ui/goldens/message_bubble_golden_test.dart
/// ```
///
/// 参考文档：
/// - Flutter Golden测试: https://docs.flutter.dev/testing/overview#golden-tests
/// - UI测试指南: ../../UI_TEST_GUIDE.md

@Skip('Golden 基准图片未生成，运行 flutter test --update-goldens 生成')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 消息气泡组件（示例）
/// 注意：这是一个示例Widget，实际项目中应该使用真实的Widget
class MessageBubble extends StatelessWidget {
  final String message;
  final bool isSent;
  final DateTime? timestamp;
  final MessageStatus status;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isSent,
    this.timestamp,
    this.status = MessageStatus.sent,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isSent ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        constraints: const BoxConstraints(maxWidth: 280),
        decoration: BoxDecoration(
          color: isSent ? Colors.blue : Colors.grey.shade300,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              style: TextStyle(
                color: isSent ? Colors.white : Colors.black87,
                fontSize: 16,
              ),
            ),
            if (timestamp != null) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _formatTime(timestamp!),
                    style: TextStyle(
                      color: isSent ? Colors.white70 : Colors.black54,
                      fontSize: 12,
                    ),
                  ),
                  if (isSent) ...[
                    const SizedBox(width: 4),
                    _buildStatusIcon(),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatusIcon() {
    switch (status) {
      case MessageStatus.sending:
        return const SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.white70),
          ),
        );
      case MessageStatus.sent:
        return const Icon(
          Icons.check,
          size: 14,
          color: Colors.white70,
        );
      case MessageStatus.delivered:
        return const Icon(
          Icons.done_all,
          size: 14,
          color: Colors.white70,
        );
      case MessageStatus.read:
        return const Icon(
          Icons.done_all,
          size: 14,
          color: Colors.blue,
        );
      case MessageStatus.failed:
        return const Icon(
          Icons.error,
          size: 14,
          color: Colors.red,
        );
    }
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}

enum MessageStatus {
  sending,
  sent,
  delivered,
  read,
  failed,
}

void main() {
  group('MessageBubble - Golden Tests', () {
    // 固定时间戳用于测试
    final testTimestamp = DateTime(2025, 1, 13, 14, 30);

    testWidgets('发送消息气泡 - 浅色主题', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: MessageBubble(
                message: '你好，这是一条测试消息',
                isSent: true,
                timestamp: testTimestamp,
                status: MessageStatus.sent,
              ),
            ),
          ),
        ),
      );

      // 生成Golden文件
      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_sent_light.png'),
      );
    });

    testWidgets('接收消息气泡 - 浅色主题', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: MessageBubble(
                message: '你好，这是一条接收的消息',
                isSent: false,
                timestamp: testTimestamp,
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_received_light.png'),
      );
    });

    testWidgets('发送消息气泡 - 深色主题', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            backgroundColor: Colors.black,
            body: Center(
              child: MessageBubble(
                message: '你好，这是一条测试消息',
                isSent: true,
                timestamp: testTimestamp,
                status: MessageStatus.sent,
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_sent_dark.png'),
      );
    });

    testWidgets('接收消息气泡 - 深色主题', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            backgroundColor: Colors.black,
            body: Center(
              child: MessageBubble(
                message: '你好，这是一条接收的消息',
                isSent: false,
                timestamp: testTimestamp,
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_received_dark.png'),
      );
    });

    testWidgets('长文本消息气泡', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: MessageBubble(
                message: '这是一条非常长的测试消息，用于测试消息气泡在包含大量文本时的显示效果。'
                    '消息应该自动换行，并且保持良好的可读性。',
                isSent: true,
                timestamp: testTimestamp,
                status: MessageStatus.delivered,
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_long_text.png'),
      );
    });

    testWidgets('消息状态 - 发送中', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: MessageBubble(
                message: '发送中...',
                isSent: true,
                timestamp: testTimestamp,
                status: MessageStatus.sending,
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_sending.png'),
      );
    });

    testWidgets('消息状态 - 已送达', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: MessageBubble(
                message: '已送达',
                isSent: true,
                timestamp: testTimestamp,
                status: MessageStatus.delivered,
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_delivered.png'),
      );
    });

    testWidgets('消息状态 - 已读', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: MessageBubble(
                message: '已读',
                isSent: true,
                timestamp: testTimestamp,
                status: MessageStatus.read,
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_read.png'),
      );
    });

    testWidgets('消息状态 - 发送失败', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: MessageBubble(
                message: '发送失败',
                isSent: true,
                timestamp: testTimestamp,
                status: MessageStatus.failed,
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_failed.png'),
      );
    });

    testWidgets('消息气泡 - 无时间戳', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: MessageBubble(
                message: '没有时间戳的消息',
                isSent: true,
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_no_timestamp.png'),
      );
    });

    testWidgets('消息气泡对比 - 发送与接收', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                MessageBubble(
                  message: '你好！',
                  isSent: false,
                  timestamp: testTimestamp,
                ),
                const SizedBox(height: 8),
                MessageBubble(
                  message: '你好，有什么可以帮助你的吗？',
                  isSent: true,
                  timestamp: testTimestamp.add(const Duration(minutes: 1)),
                  status: MessageStatus.read,
                ),
                const SizedBox(height: 8),
                MessageBubble(
                  message: '我想了解一下IM功能',
                  isSent: false,
                  timestamp: testTimestamp.add(const Duration(minutes: 2)),
                ),
              ],
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/message_conversation.png'),
      );
    });
  });

  group('MessageBubble - Golden Tests (不同屏幕尺寸)', () {
    final testTimestamp = DateTime(2025, 1, 13, 14, 30);

    testWidgets('小屏幕设备 (iPhone SE)', (WidgetTester tester) async {
      // 设置视图大小为 iPhone SE
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 2.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: MessageBubble(
                message: '这是一条在小屏幕设备上显示的消息',
                isSent: true,
                timestamp: testTimestamp,
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_small_screen.png'),
      );

      // 恢复默认视图大小
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });

    testWidgets('平板设备 (iPad)', (WidgetTester tester) async {
      // 设置视图大小为 iPad
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 2.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: MessageBubble(
                message: '这是一条在平板设备上显示的消息',
                isSent: true,
                timestamp: testTimestamp,
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(MessageBubble),
        matchesGoldenFile('goldens/message_bubble_tablet.png'),
      );

      // 恢复默认视图大小
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });
  });
}
