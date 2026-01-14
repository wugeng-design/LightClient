import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/data/api/endpoints/groups_endpoints.dart';
import 'package:arise_edx/features/im_v2/data/api/params/groups_params.dart';
import 'package:arise_edx/features/im_v2/data/api/api_exception.dart';

void main() {
  group('createGroupEndpoint', () {
    test('构建请求体（带描述）', () {
      final params = CreateGroupParams(
        name: '测试群组',
        memberUserIds: [100, 200, 300],
        description: '这是一个测试群',
      );

      final body = createGroupEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['name'], '测试群组');
      expect(body['memberUserIds'], [100, 200, 300]);
      expect(body['description'], '这是一个测试群');
    });

    test('构建请求体（无描述）', () {
      final params = CreateGroupParams(
        name: '测试群组',
        memberUserIds: [100],
      );

      final body = createGroupEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['name'], '测试群组');
      expect(body.containsKey('description'), false);
    });

    test('解析成功响应', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': {
          'id': '123',
          'roomBareJid': 'group123@conference.example.com',
        },
      };

      final result = createGroupEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.success, true);
      expect(result.roomBareJid, 'group123@conference.example.com');
      expect(result.conversationId, '123');
    });

    test('解析失败响应抛出异常', () {
      final json = {
        'code': 400,
        'message': '群名称不能为空',
      };

      expect(
        () => createGroupEndpoint.parseResponse(json, 'xmpp.example.com'),
        throwsA(isA<ApiException>()),
      );
    });

    test('缺少 roomBareJid 抛出异常', () {
      final json = {
        'code': 0,
        'message': 'success',
        'data': {
          'id': '123',
          // 缺少 roomBareJid
        },
      };

      expect(
        () => createGroupEndpoint.parseResponse(json, 'xmpp.example.com'),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('quitGroupEndpoint', () {
    test('解析成功响应', () {
      final json = {
        'code': 0,
        'message': '已退出群组',
      };

      final result = quitGroupEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.success, true);
    });

    test('解析失败响应抛出异常', () {
      final json = {
        'code': 403,
        'message': '群主不能退出群组',
      };

      expect(
        () => quitGroupEndpoint.parseResponse(json, 'xmpp.example.com'),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('disbandGroupEndpoint', () {
    test('构建请求体（含原因）', () {
      final params = DisbandGroupParams(
        conversationId: 'conv-123',
        reason: '活动结束',
      );

      final body = disbandGroupEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['reason'], '活动结束');
    });

    test('构建请求体（无原因）', () {
      final params = DisbandGroupParams(
        conversationId: 'conv-123',
      );

      final body = disbandGroupEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!.containsKey('reason'), false);
    });

    test('解析成功响应', () {
      final json = {
        'code': 0,
        'message': '群组已解散',
      };

      final result = disbandGroupEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.success, true);
    });
  });

  group('updateGroupNameEndpoint', () {
    test('构建请求体', () {
      final params = UpdateGroupNameParams(
        conversationId: 'conv-123',
        name: '新群名称',
      );

      final body = updateGroupNameEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['name'], '新群名称');
    });

    test('解析成功响应', () {
      final json = {
        'code': 0,
        'message': '群名称已更新',
      };

      final result = updateGroupNameEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.success, true);
    });
  });

  group('setAnnouncementEndpoint', () {
    test('构建请求体', () {
      final params = SetAnnouncementParams(
        conversationId: 'conv-123',
        announcement: '欢迎新成员！',
      );

      final body = setAnnouncementEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['announcement'], '欢迎新成员！');
    });

    test('解析成功响应', () {
      final json = {
        'code': 0,
        'message': '公告已更新',
      };

      final result = setAnnouncementEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.success, true);
    });
  });

  group('setMuteAllEndpoint', () {
    test('构建请求体（开启禁言）', () {
      final params = SetMuteAllParams(
        conversationId: 'conv-123',
        muteAll: true,
      );

      final body = setMuteAllEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['muteAll'], true);
    });

    test('构建请求体（关闭禁言）', () {
      final params = SetMuteAllParams(
        conversationId: 'conv-123',
        muteAll: false,
      );

      final body = setMuteAllEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['muteAll'], false);
    });
  });

  group('updateMyNicknameEndpoint', () {
    test('构建请求体', () {
      final params = UpdateMyNicknameParams(
        conversationId: 'conv-123',
        nickname: '群内昵称',
      );

      final body = updateMyNicknameEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['nickname'], '群内昵称');
    });
  });

  group('transferOwnerEndpoint', () {
    test('构建请求体', () {
      final params = TransferOwnerParams(
        conversationId: 'conv-123',
        newOwnerUserId: 456,
      );

      final body = transferOwnerEndpoint.buildBody?.call(params);
      expect(body, isNotNull);

      expect(body!['newOwnerUserId'], 456);
    });

    test('解析成功响应', () {
      final json = {
        'code': 0,
        'message': '群主已转让',
      };

      final result = transferOwnerEndpoint.parseResponse(json, 'xmpp.example.com');

      expect(result.success, true);
    });
  });
}
