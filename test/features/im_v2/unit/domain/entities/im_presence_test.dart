/// ImPresence Entity 单元测试
import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';

void main() {
  group('ImPresence', () {
    group('isOnline', () {
      // XMPP 规范: type=null 或缺省 → 在线, type='unavailable' → 离线
      // show 字段只是详细状态 (away/dnd/xa)，不影响在线判断

      test('type 为 null (默认) 应返回 true', () {
        final presence = ImPresence(from: 'alice@server');
        expect(presence.isOnline, true);
      });

      test('show 为 available, type 为 null 应返回 true', () {
        final presence = ImPresence(from: 'alice@server', show: 'available');
        expect(presence.isOnline, true);
      });

      test('show 为 away, type 为 null 应返回 true', () {
        final presence = ImPresence(from: 'alice@server', show: 'away');
        expect(presence.isOnline, true);
      });

      test('show 为 dnd, type 为 null 应返回 true', () {
        final presence = ImPresence(from: 'alice@server', show: 'dnd');
        expect(presence.isOnline, true);
      });

      test('show 为 xa, type 为 null 应返回 true', () {
        final presence = ImPresence(from: 'alice@server', show: 'xa');
        expect(presence.isOnline, true);
      });

      test('type 为 unavailable 应返回 false', () {
        final presence = ImPresence(from: 'alice@server', type: 'unavailable');
        expect(presence.isOnline, false);
      });

      test('show 和 type 都存在时，应根据 type 判断', () {
        // type=unavailable 时，即使 show=available 也是离线
        final presence = ImPresence(
          from: 'alice@server',
          show: 'available',
          type: 'unavailable',
        );
        expect(presence.isOnline, false);
      });
    });

    group('subscription types', () {
      test('isSubscriptionRequest 应识别 subscribe', () {
        final presence = ImPresence(from: 'alice@server', type: 'subscribe');
        expect(presence.isSubscriptionRequest, true);
        expect(presence.isSubscriptionAccepted, false);
      });

      test('isSubscriptionAccepted 应识别 subscribed', () {
        final presence = ImPresence(from: 'alice@server', type: 'subscribed');
        expect(presence.isSubscriptionAccepted, true);
        expect(presence.isSubscriptionRequest, false);
      });

      test('普通状态应返回 false', () {
        final presence = ImPresence(from: 'alice@server', show: 'available');
        expect(presence.isSubscriptionRequest, false);
        expect(presence.isSubscriptionAccepted, false);
      });
    });

    group('toJson/fromJson', () {
      test('应正确序列化完整 presence', () {
        final presence = ImPresence(
          from: 'alice@server',
          show: 'away',
          status: '离开一会',
          priority: 5,
          type: 'subscribe',
        );

        final json = presence.toJson();
        expect(json['from'], 'alice@server');
        expect(json['show'], 'away');
        expect(json['status'], '离开一会');
        expect(json['priority'], 5);
        expect(json['type'], 'subscribe');
      });

      test('应省略 null 值字段', () {
        final presence = ImPresence(from: 'alice@server');
        final json = presence.toJson();

        expect(json.containsKey('show'), false);
        expect(json.containsKey('status'), false);
        expect(json.containsKey('priority'), false);
        expect(json.containsKey('type'), false);
      });

      test('应正确反序列化', () {
        final json = {
          'from': 'alice@server',
          'show': 'dnd',
          'status': '忙碌中',
          'priority': 10,
        };

        final presence = ImPresence.fromJson(json);
        expect(presence.from, 'alice@server');
        expect(presence.show, 'dnd');
        expect(presence.status, '忙碌中');
        expect(presence.priority, 10);
      });

      test('序列化再反序列化应保持一致', () {
        final original = ImPresence(
          from: 'bob@server',
          show: 'away',
          status: '午休',
          priority: 3,
        );

        final json = original.toJson();
        final restored = ImPresence.fromJson(json);

        expect(restored.from, original.from);
        expect(restored.show, original.show);
        expect(restored.status, original.status);
        expect(restored.priority, original.priority);
      });
    });

    group('equality', () {
      test('相同 from 的 presence 应相等', () {
        final p1 = ImPresence(from: 'alice@server', show: 'away');
        final p2 = ImPresence(from: 'alice@server', show: 'dnd');
        expect(p1, equals(p2));
      });

      test('不同 from 的 presence 应不相等', () {
        final p1 = ImPresence(from: 'alice@server');
        final p2 = ImPresence(from: 'bob@server');
        expect(p1, isNot(equals(p2)));
      });

      test('hashCode 应基于 from', () {
        final p1 = ImPresence(from: 'alice@server', show: 'away');
        final p2 = ImPresence(from: 'alice@server', show: 'dnd');
        expect(p1.hashCode, p2.hashCode);
      });
    });

    group('copyWith', () {
      test('应正确复制并更新字段', () {
        final original = ImPresence(
          from: 'alice@server',
          show: 'available',
          status: '在线',
        );
        final copied = original.copyWith(show: 'away', status: '离开');

        expect(copied.from, original.from);
        expect(copied.show, 'away');
        expect(copied.status, '离开');
      });

      test('不传参数应保持原值', () {
        final original = ImPresence(
          from: 'alice@server',
          show: 'dnd',
          priority: 5,
        );
        final copied = original.copyWith();

        expect(copied.from, original.from);
        expect(copied.show, original.show);
        expect(copied.priority, original.priority);
      });
    });

    group('toString', () {
      test('应返回可读格式', () {
        final presence = ImPresence(
          from: 'alice@server',
          show: 'away',
          status: '午休',
          type: null,
        );
        final str = presence.toString();

        expect(str, contains('alice@server'));
        expect(str, contains('away'));
        expect(str, contains('午休'));
      });
    });
  });
}
