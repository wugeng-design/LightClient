import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/data/api/endpoints/conversations_endpoints.dart';
import 'package:arise_edx/features/im_v2/data/api/params/conversations_params.dart';

void main() {
  group('getConversationsEndpoint', () {
    test('解析会话列表响应（带社区信息）', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': {
          'conversationList': [
            {
              'id': 1,
              'communityId': 100,
              'name': '测试群组1',
              'type': 1,
              'roomBareJid': 'group1@conference.example.com',
              'memberCount': 10,
              'memberVersion': 5,
              'muteAll': false,
              'myRole': 0,
              'myMuted': false,
            },
            {
              'id': 2,
              'communityId': null,
              'name': '临时群组',
              'type': 1,
              'roomBareJid': 'group2@conference.example.com',
              'memberCount': 5,
            },
          ],
          'communityList': [
            {
              'id': 100,
              'name': '测试社区',
              'avatar': 'https://cdn.example.com/community.jpg',
            },
          ],
          'total': 2,
          'hasMore': false,
        },
      };

      final result = getConversationsEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.conversations.length, 2);
      expect(result.communities.length, 1);
      expect(result.total, 2);
      expect(result.hasMore, false);

      // 验证第一个会话
      final conv1 = result.conversations[0];
      expect(conv1.id, 1);
      expect(conv1.communityId, 100);
      expect(conv1.name, '测试群组1');
      expect(conv1.roomBareJid, 'group1@conference.example.com');
      expect(conv1.memberCount, 10);
      expect(conv1.isGroup, true);
      expect(conv1.isCommunityGroup, true);

      // 验证第二个会话（无社区）
      final conv2 = result.conversations[1];
      expect(conv2.communityId, null);
      expect(conv2.isCommunityGroup, false);

      // 验证社区信息
      final community = result.getCommunity(100);
      expect(community, isNotNull);
      expect(community!.name, '测试社区');
    });

    test('解析 list 字段格式', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': {
          'list': [
            {
              'id': 1,
              'name': '测试群组',
              'type': 1,
              'roomBareJid': 'group@conference.example.com',
            },
          ],
          'total': 1,
          'hasMore': false,
        },
      };

      final result = getConversationsEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.conversations.length, 1);
      expect(result.conversations[0].name, '测试群组');
    });

    test('解析简化格式（data 为数组）', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': [
          {
            'id': 1,
            'name': '测试群组',
            'type': 1,
            'roomBareJid': 'group@conference.example.com',
          },
        ],
        'total': 1,
        'hasMore': false,
      };

      final result = getConversationsEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.conversations.length, 1);
      expect(result.communities.isEmpty, true);
    });

    test('roomBareJid 规范化为小写', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': {
          'list': [
            {
              'id': 1,
              'name': '测试群组',
              'type': 1,
              'roomBareJid': 'GROUP@CONFERENCE.EXAMPLE.COM', // 大写
            },
          ],
          'total': 1,
          'hasMore': false,
        },
      };

      final result = getConversationsEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.conversations[0].roomBareJid, 'group@conference.example.com');
    });

    test('验证会话类型判断', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': {
          'list': [
            {'id': 1, 'name': '单聊', 'type': 0, 'roomBareJid': 'chat1@example.com'},
            {'id': 2, 'name': '普通群', 'type': 1, 'roomBareJid': 'group1@example.com'},
            {'id': 3, 'name': '公告群', 'type': 2, 'roomBareJid': 'ann1@example.com'},
            {'id': 4, 'name': '班级群', 'type': 3, 'sourceId': 101, 'roomBareJid': 'class1@example.com'},
            {'id': 5, 'name': '系统消息', 'type': 4, 'sourceId': 1, 'roomBareJid': 'sys1@example.com'},
          ],
          'total': 5,
          'hasMore': false,
        },
      };

      final result = getConversationsEndpoint.parseResponse(json, 'xmpp.example.com');

      // 单聊 (type=0)
      expect(result.conversations[0].isSingleChat, true);
      expect(result.conversations[0].isGroup, false);

      // 普通群 (type=1)
      expect(result.conversations[1].isGroup, true);
      expect(result.conversations[1].isSingleChat, false);

      // 公告群 (type=2)
      expect(result.conversations[2].isAnnouncementGroup, true);
      expect(result.conversations[2].isGroup, true);

      // 班级群 (type=3)
      expect(result.conversations[3].isClassGroup, true);
      expect(result.conversations[3].classId, 101);

      // 系统单聊 (type=4)
      expect(result.conversations[4].isSystemChat, true);
      expect(result.conversations[4].systemAccountTypeId, 1);
    });

    test('构建查询参数', () {
      final params = GetConversationsParams(
        page: 2,
        pageSize: 30,
        communityId: 100,
      );

      final queryParams = getConversationsEndpoint.buildQueryParams?.call(params);
      expect(queryParams, isNotNull);

      expect(queryParams!['page'], '2');
      expect(queryParams['pageSize'], '30');
      expect(queryParams['communityId'], '100');
    });

    test('无社区ID时不包含 communityId 参数', () {
      final params = GetConversationsParams(
        page: 1,
        pageSize: 50,
      );

      final queryParams = getConversationsEndpoint.buildQueryParams?.call(params);
      expect(queryParams, isNotNull);

      expect(queryParams!.containsKey('communityId'), false);
    });
  });

  group('getConversationByJidEndpoint', () {
    test('解析成功响应', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': {
          'id': 123,
          'name': '测试群组',
          'type': 1,
          'roomBareJid': 'group@conference.example.com',
          'memberCount': 10,
          'myRole': 2,
        },
      };

      final result = getConversationByJidEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result, isNotNull);
      expect(result!.id, 123);
      expect(result.name, '测试群组');
      expect(result.myRole, 2);
      expect(result.isOwner, true);
    });

    test('会话不存在返回 null', () {
      final json = {
        'code': 404,
        'message': 'Conversation not found',
        'data': null,
      };

      final result = getConversationByJidEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result, isNull);
    });

    test('空 data 返回 null', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': {},
      };

      final result = getConversationByJidEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result, isNull);
    });
  });
}
