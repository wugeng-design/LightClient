import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/shared/services/analytics_service.dart';
import 'package:arise_edx/shared/services/analytics_events.dart';

void main() {
  group('AnalyticsService', () {
    test('单例模式应该返回同一个实例', () {
      final instance1 = AnalyticsService.instance;
      final instance2 = AnalyticsService.instance;

      expect(instance1, equals(instance2));
    });

    test('可以创建页面访问事件', () {
      final event = PageViewEvent(
        pageName: 'home',
        pageRoute: '/home',
        timestamp: 1234567890,
      );

      expect(event.pageName, equals('home'));
      expect(event.pageRoute, equals('/home'));
      expect(event.eventType, equals('page_view'));
    });

    test('可以创建按钮点击事件', () {
      final event = ButtonClickEvent(
        buttonId: 'test_btn',
        buttonName: '测试按钮',
        pageName: 'home',
        timestamp: 1234567890,
      );

      expect(event.buttonId, equals('test_btn'));
      expect(event.buttonName, equals('测试按钮'));
      expect(event.eventType, equals('button_click'));
    });

    test('事件可以正确转换为 JSON', () {
      final event = PageViewEvent(
        pageName: 'home',
        pageRoute: '/home',
        timestamp: 1234567890,
        referrer: 'login',
      );

      final json = event.toJson();

      expect(json['type'], equals('page_view'));
      expect(json['timestamp'], equals(1234567890));
      expect(json['data']['page_name'], equals('home'));
      expect(json['data']['referrer'], equals('login'));
    });
  });

  group('AnalyticsEvent', () {
    test('PageLeaveEvent 包含停留时长', () {
      final event = PageLeaveEvent(
        pageName: 'home',
        pageRoute: '/home',
        timestamp: 1234567890,
        duration: 120,
      );

      final json = event.toJson();

      expect(json['data']['duration'], equals(120));
    });

    test('TabSwitchEvent 包含切换信息', () {
      final event = TabSwitchEvent(
        fromTab: 0,
        toTab: 1,
        fromTabName: 'home',
        toTabName: 'messages',
        timestamp: 1234567890,
        duration: 60,
      );

      final json = event.toJson();

      expect(json['data']['from_tab'], equals(0));
      expect(json['data']['to_tab'], equals(1));
      expect(json['data']['duration'], equals(60));
    });
  });
}
