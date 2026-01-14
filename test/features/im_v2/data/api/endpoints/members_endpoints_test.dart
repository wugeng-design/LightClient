import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/data/api/endpoints/members_endpoints.dart';
import 'package:arise_edx/features/im_v2/data/api/params/members_params.dart';

void main() {
  group('getMembersEndpoint', () {
    test('解析 v2 API 响应，使用 userId 字段', () {
      // 模拟 v2 API 响应（使用 'userId' 字段）
      final json = {
        'code': 0,
        'message': 'success',
        'data': {
          'total': 3,
          'version': 10,
          'hasMore': false,
          'list': [
            {
              'userId': 123, // ✅ v2 API 使用 'userId'
              'userName': '张三',
              'userAvatar': 'https://cdn.example.com/avatar1.jpg',
              'bareJid': '123@xmpp.example.com',
              'role': 2, // 群主
              'roleName': '群主',
              'nickname': '三哥',
              'muted': false,
              'joinedAt': 1704067200000,
            },
            {
              'userId': 456, // ✅ v2 API 使用 'userId'
              'userName': '李四',
              'userAvatar': 'https://cdn.example.com/avatar2.jpg',
              'bareJid': '456@xmpp.example.com',
              'role': 1, // 管理员
              'roleName': '管理员',
              'muted': false,
            },
            {
              'userId': 789, // ✅ v2 API 使用 'userId'
              'userName': '王五',
              'bareJid': '789@xmpp.example.com',
              'role': 0, // 普通成员
              'muted': true,
            },
          ],
        },
      };

      // 解析响应
      final result = getMembersEndpoint.parseResponse(json, 'xmpp.example.com');

      // 验证分页信息
      expect(result.total, 3);
      expect(result.version, 10);
      expect(result.hasMore, false);
      expect(result.members.length, 3);

      // 验证第一个成员（群主）
      final member1 = result.members[0];
      expect(member1.userId, 123); // ✅ 'userId' 正确映射
      expect(member1.userName, '张三');
      expect(member1.bareJid, '123@xmpp.example.com');
      expect(member1.role, 2);
      expect(member1.isOwner, true);
      expect(member1.nickname, '三哥');
      expect(member1.displayName, '三哥'); // 优先使用群昵称

      // 验证第二个成员（管理员）
      final member2 = result.members[1];
      expect(member2.userId, 456); // ✅ 'userId' 正确映射
      expect(member2.userName, '李四');
      expect(member2.role, 1);
      expect(member2.isAdmin, true);
      expect(member2.isOwner, false);

      // 验证第三个成员（普通成员，被禁言）
      final member3 = result.members[2];
      expect(member3.userId, 789); // ✅ 'userId' 正确映射
      expect(member3.userName, '王五');
      expect(member3.muted, true);
      expect(member3.displayName, '王五'); // 无群昵称，使用用户名
    });

    test('不使用 id 或 uid 字段', () {
      // 模拟错误的 API 响应（使用 'id' 或 'uid' 字段）
      final json = {
        'code': 0,
        'message': 'success',
        'data': {
          'total': 1,
          'version': 1,
          'hasMore': false,
          'list': [
            {
              'id': 999, // ❌ 这个字段会被忽略
              'uid': 888, // ❌ 这个字段也会被忽略
              'userId': 123, // ✅ 只使用这个
              'userName': '测试用户',
              'bareJid': '123@xmpp.example.com',
            },
          ],
        },
      };

      final result = getMembersEndpoint.parseResponse(json, 'xmpp.example.com');

      // 验证只使用 userId 字段
      expect(result.members[0].userId, 123); // 使用 'userId'，不是 'id' 或 'uid'
    });

    test('bareJid 规范化为小写', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': {
          'total': 1,
          'version': 1,
          'hasMore': false,
          'list': [
            {
              'userId': 123,
              'userName': '测试用户',
              'bareJid': 'ABC123@XMPP.Example.COM', // 大写 JID
            },
          ],
        },
      };

      final result = getMembersEndpoint.parseResponse(json, 'xmpp.example.com');

      // JID 应该被规范化为小写
      expect(result.members[0].bareJid, 'abc123@xmpp.example.com');
    });

    test('构建查询参数', () {
      final params = GetMembersParams(
        conversationId: 'conv-123',
        version: 5,
        page: 2,
        pageSize: 50,
      );

      final queryParams = getMembersEndpoint.buildQueryParams?.call(params);
      expect(queryParams, isNotNull);

      expect(queryParams!['version'], '5');
      expect(queryParams['page'], '2');
      expect(queryParams['pageSize'], '50');
    });

    test('无版本号时不包含 version 参数', () {
      final params = GetMembersParams(
        conversationId: 'conv-123',
        page: 1,
        pageSize: 20,
      );

      final queryParams = getMembersEndpoint.buildQueryParams?.call(params);
      expect(queryParams, isNotNull);

      expect(queryParams!.containsKey('version'), false);
      expect(queryParams['page'], '1');
      expect(queryParams['pageSize'], '20');
    });
  });

  group('inviteMembersEndpoint', () {
    test('构建请求体', () {
      final params = InviteMembersParams(
        conversationId: 'conv-123',
        userIds: [100, 200, 300],
      );

      final body = inviteMembersEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['userIds'], [100, 200, 300]);
    });

    test('解析成功响应', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': {
          'invitedCount': 3,
        },
      };

      final result = inviteMembersEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.success, true);
      expect(result.invitedCount, 3);
    });
  });

  group('removeMemberEndpoint', () {
    test('构建请求体（含原因）', () {
      final params = RemoveMemberParams(
        conversationId: 'conv-123',
        userId: 456,
        reason: '违规发言',
      );

      final body = removeMemberEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['reason'], '违规发言');
    });

    test('解析成功响应', () {
      final json = {
        'code': 0,
        'message': 'success',
      };

      final result = removeMemberEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.success, true);
    });
  });

  group('setMemberRoleEndpoint', () {
    test('构建请求体', () {
      final params = SetMemberRoleParams(
        conversationId: 'conv-123',
        userId: 456,
        role: 1, // 管理员
      );

      final body = setMemberRoleEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['role'], 1);
    });

    test('解析成功响应', () {
      final json = {
        'code': 0,
        'message': 'success',
      };

      final result = setMemberRoleEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.success, true);
    });
  });

  group('muteMemberEndpoint', () {
    test('构建请求体（含时长）', () {
      final params = MuteMemberParams(
        conversationId: 'conv-123',
        userId: 456,
        muted: true,
        duration: 3600, // 1小时
      );

      final body = muteMemberEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['muted'], true);
      expect(body['duration'], 3600);
    });

    test('构建请求体（无时长）', () {
      final params = MuteMemberParams(
        conversationId: 'conv-123',
        userId: 456,
        muted: false,
      );

      final body = muteMemberEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['muted'], false);
      expect(body.containsKey('duration'), false);
    });

    test('解析成功响应', () {
      final json = {
        'code': 0,
        'message': 'success',
      };

      final result = muteMemberEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.success, true);
    });
  });
}
