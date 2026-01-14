import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/data/api/endpoints/contacts_endpoints.dart';
import 'package:arise_edx/features/im_v2/data/api/params/contacts_params.dart';

void main() {
  group('contactsListEndpoint', () {
    test('解析 v1 API 响应，使用 id 字段', () {
      // 模拟 v1 API 响应（使用 'id' 字段）
      final json = {
        'code': 0,
        'message': 'success',
        'data': [
          {
            'id': 123,  // ✅ v1 API 使用 'id'
            'nickname': '张三',
            'avatar': 'https://cdn.example.com/avatar1.jpg',
            'gender': 1,
            'role': 'student',
            'class_name': '2024级1班',
          },
          {
            'id': 456,  // ✅ v1 API 使用 'id'
            'nickname': '李四',
            'avatar': 'https://cdn.example.com/avatar2.jpg',
            'gender': 2,
            'role': 'teacher',
          },
        ],
        'has_more': true,
      };

      // 解析响应
      final result = contactsListEndpoint.parseResponse(json, 'xmpp.example.com');

      // 验证结果
      expect(result.contacts.length, 2);
      expect(result.hasMore, true);
      expect(result.nextCursor, 456);

      // 验证第一个联系人
      final contact1 = result.contacts[0];
      expect(contact1.uid, 123);  // ✅ 'id' 正确映射到 uid
      expect(contact1.nickname, '张三');
      expect(contact1.userBareJid, '123@xmpp.example.com');

      // 验证第二个联系人
      final contact2 = result.contacts[1];
      expect(contact2.uid, 456);  // ✅ 'id' 正确映射到 uid
      expect(contact2.nickname, '李四');
    });

    test('不使用 uid 或 userId 字段', () {
      // 模拟错误的 API 响应（使用 'uid' 字段）
      final json = {
        'code': 0,
        'message': 'success',
        'data': [
          {
            'uid': 999,     // ❌ 这个字段会被忽略
            'userId': 888,  // ❌ 这个字段也会被忽略
            'nickname': '测试用户',
          },
        ],
        'has_more': false,
      };

      final result = contactsListEndpoint.parseResponse(json, 'xmpp.example.com');

      // uid 和 userId 字段被忽略，id 字段默认为 0
      expect(result.contacts[0].uid, 0);  // 因为没有 'id' 字段
    });

    test('构建查询参数', () {
      final params = ContactsListParams(
        classId: 10,
        keyword: '张',
        cursor: 100,
        limit: 20,
      );

      final queryParams = contactsListEndpoint.buildQueryParams?.call(params);
      expect(queryParams, isNotNull);

      expect(queryParams!['classId'], '10');
      expect(queryParams['keyword'], '张');
      expect(queryParams['cursor'], '100');
      expect(queryParams['limit'], '20');
    });

    test('空搜索词不包含在参数中', () {
      final params = ContactsListParams(
        keyword: '',
        limit: 50,
      );

      final queryParams = contactsListEndpoint.buildQueryParams?.call(params);
      expect(queryParams, isNotNull);

      expect(queryParams!.containsKey('keyword'), false);
      expect(queryParams['limit'], '50');
    });
  });

  group('contactsSearchEndpoint', () {
    test('搜索端点复用相同的解析逻辑', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': [
          {
            'id': 789,
            'nickname': '王五',
          },
        ],
        'has_more': false,
      };

      final result = contactsSearchEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.contacts.length, 1);
      expect(result.contacts[0].uid, 789);  // ✅ 'id' 正确映射
    });

    test('搜索参数构建', () {
      final params = ContactsSearchParams(
        keyword: '张三',
        cursor: 50,
        limit: 30,
      );

      final queryParams = contactsSearchEndpoint.buildQueryParams?.call(params);
      expect(queryParams, isNotNull);

      expect(queryParams!['keyword'], '张三');
      expect(queryParams['cursor'], '50');
      expect(queryParams['limit'], '30');
    });
  });
}
