/// InputController 单元测试
///
/// Phase 12.1.3.6: Emoji 面板集成
///
/// 测试内容:
/// - 文本输入和清空
/// - Emoji 插入（光标位置）
/// - hasContent 状态
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arise_edx/features/im_v2/presentation/widgets/input/input_controller.dart';

void main() {
  group('InputController', () {
    late InputController controller;

    setUp(() {
      controller = InputController();
    });

    tearDown(() {
      controller.dispose();
    });

    group('初始化', () {
      test('默认文本为空', () {
        expect(controller.text, isEmpty);
        expect(controller.hasContent, isFalse);
      });

      test('可以使用初始文本', () {
        final controllerWithText = InputController(initialText: 'Hello');
        expect(controllerWithText.text, equals('Hello'));
        expect(controllerWithText.hasContent, isTrue);
        controllerWithText.dispose();
      });
    });

    group('文本操作', () {
      test('insertText 在末尾插入', () {
        controller.insertText('Hello');
        expect(controller.text, equals('Hello'));
      });

      test('insertText 在光标位置插入', () {
        controller.insertText('Hello World');
        // 设置光标位置到 "Hello" 后面（索引5）
        controller.setCursorPosition(5);
        controller.insertText(' Beautiful');
        expect(controller.text, equals('Hello Beautiful World'));
      });

      test('insertEmoji 插入 emoji', () {
        controller.insertText('Hello ');
        controller.insertEmoji('😀');
        expect(controller.text, equals('Hello 😀'));
      });

      test('clear 清空文本', () {
        controller.insertText('Hello');
        controller.clear();
        expect(controller.text, isEmpty);
        expect(controller.hasContent, isFalse);
      });

      test('getAndClear 返回并清空', () {
        controller.insertText('Hello');
        final text = controller.getAndClear();
        expect(text, equals('Hello'));
        expect(controller.text, isEmpty);
      });
    });

    group('光标操作', () {
      test('setCursorPosition 设置光标位置', () {
        controller.insertText('Hello World');
        controller.setCursorPosition(5);
        expect(controller.cursorPosition, equals(5));
      });

      test('setSelection 设置选区', () {
        controller.insertText('Hello World');
        controller.setSelection(0, 5);
        expect(controller.hasSelection, isTrue);
        expect(controller.selectedText, equals('Hello'));
      });

      test('selectAll 选中全部', () {
        controller.insertText('Hello');
        controller.selectAll();
        expect(controller.selectedText, equals('Hello'));
      });

      test('deleteSelection 删除选中', () {
        controller.insertText('Hello World');
        controller.setSelection(5, 11); // 选中 " World"
        controller.deleteSelection();
        expect(controller.text, equals('Hello'));
      });
    });

    group('状态通知', () {
      test('文本变化时触发通知', () {
        int notifyCount = 0;
        controller.addListener(() => notifyCount++);

        controller.insertText('a');
        controller.insertText('b');
        controller.clear();

        // 每次操作都应触发通知
        expect(notifyCount, greaterThanOrEqualTo(3));
      });
    });

    group('hasContent', () {
      test('空字符串返回 false', () {
        expect(controller.hasContent, isFalse);
      });

      test('仅空格返回 false', () {
        controller.insertText('   ');
        expect(controller.hasContent, isFalse);
      });

      test('有内容返回 true', () {
        controller.insertText('Hello');
        expect(controller.hasContent, isTrue);
      });

      test('emoji 算作内容', () {
        controller.insertEmoji('😀');
        expect(controller.hasContent, isTrue);
      });
    });

    group('边界情况', () {
      test('连续插入多个 emoji', () {
        controller.insertEmoji('😀');
        controller.insertEmoji('😂');
        controller.insertEmoji('🎉');
        expect(controller.text, equals('😀😂🎉'));
      });

      test('插入空字符串不影响内容', () {
        controller.insertText('Hello');
        controller.insertText('');
        expect(controller.text, equals('Hello'));
      });

      test('处理 Unicode 字符', () {
        controller.insertText('你好');
        controller.insertEmoji('🇨🇳');
        expect(controller.text, equals('你好🇨🇳'));
      });
    });
  });
}
