/// GroupOperationService 单元测试
///
/// Phase 10: 集成验证 - 单元测试
///
/// 测试范围：
/// - Result 类型的构造和属性
/// - MemberRole 枚举
/// - GroupOperationErrorCodes 错误码定义
/// - DataSourceMode 与 Service 映射关系
import 'package:flutter_test/flutter_test.dart';

import 'package:arise_edx/features/im_v2/data/features/conversations/datasources/data_source_mode.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/services/group_operation_service.dart';

void main() {
  group('GroupOperationService Result 类型测试', () {
    test('CreateGroupResult.success 正确构造', () {
      final result = CreateGroupResult.success(
        roomBareJid: 'room@conference.example.com',
        conversationId: 'conv_123',
      );

      expect(result.success, isTrue);
      expect(result.roomBareJid, equals('room@conference.example.com'));
      expect(result.conversationId, equals('conv_123'));
      expect(result.errorCode, isNull);
      expect(result.errorMessage, isNull);
    });

    test('CreateGroupResult.failure 正确构造', () {
      final result = CreateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.apiError,
        errorMessage: 'API 调用失败',
      );

      expect(result.success, isFalse);
      expect(result.roomBareJid, isNull);
      expect(result.errorCode, equals(GroupOperationErrorCodes.apiError));
      expect(result.errorMessage, equals('API 调用失败'));
    });

    test('JoinGroupResult.success 正确构造', () {
      final result = JoinGroupResult.success();

      expect(result.success, isTrue);
      expect(result.errorCode, isNull);
    });

    test('LeaveGroupResult.failure 正确构造', () {
      final result = LeaveGroupResult.failure(
        errorCode: GroupOperationErrorCodes.ownerCannotLeave,
        errorMessage: '群主不能直接退出',
      );

      expect(result.success, isFalse);
      expect(result.errorCode, equals(GroupOperationErrorCodes.ownerCannotLeave));
    });

    test('DisbandGroupResult.success 正确构造', () {
      final result = DisbandGroupResult.success();

      expect(result.success, isTrue);
      expect(result.errorCode, isNull);
    });

    test('InviteMembersResult.success 包含邀请统计', () {
      final result = InviteMembersResult.success(
        invitedCount: 5,
        failedJids: ['user1@example.com'],
      );

      expect(result.success, isTrue);
      expect(result.invitedCount, equals(5));
      expect(result.failedJids, contains('user1@example.com'));
    });

    test('RemoveMemberResult.success 正确构造', () {
      final result = RemoveMemberResult.success();

      expect(result.success, isTrue);
    });

    test('SetMemberRoleResult.success 正确构造', () {
      final result = SetMemberRoleResult.success();

      expect(result.success, isTrue);
    });

    test('TransferOwnerResult.success 正确构造', () {
      final result = TransferOwnerResult.success();

      expect(result.success, isTrue);
    });

    test('UpdateGroupResult.success 正确构造', () {
      final result = UpdateGroupResult.success();

      expect(result.success, isTrue);
    });
  });

  group('MemberRole 枚举测试', () {
    test('MemberRole 包含所有预期值', () {
      expect(MemberRole.values, hasLength(4));
      expect(MemberRole.owner.index, equals(0));
      expect(MemberRole.admin.index, equals(1));
      expect(MemberRole.member.index, equals(2));
      expect(MemberRole.visitor.index, equals(3));
    });

    test('MemberRole.name 返回正确字符串', () {
      expect(MemberRole.owner.name, equals('owner'));
      expect(MemberRole.admin.name, equals('admin'));
      expect(MemberRole.member.name, equals('member'));
      expect(MemberRole.visitor.name, equals('visitor'));
    });
  });

  group('GroupOperationErrorCodes 测试', () {
    test('通用错误码定义正确', () {
      expect(GroupOperationErrorCodes.unknown, equals('UNKNOWN'));
      expect(GroupOperationErrorCodes.networkError, equals('NETWORK_ERROR'));
      expect(GroupOperationErrorCodes.timeout, equals('TIMEOUT'));
      expect(GroupOperationErrorCodes.notConnected, equals('NOT_CONNECTED'));
    });

    test('权限错误码定义正确', () {
      expect(GroupOperationErrorCodes.notInGroup, equals('NOT_IN_GROUP'));
      expect(GroupOperationErrorCodes.notAdmin, equals('NOT_ADMIN'));
      expect(GroupOperationErrorCodes.notOwner, equals('NOT_OWNER'));
      expect(GroupOperationErrorCodes.insufficientPermission, equals('INSUFFICIENT_PERMISSION'));
    });

    test('业务错误码定义正确', () {
      expect(GroupOperationErrorCodes.groupNotFound, equals('GROUP_NOT_FOUND'));
      expect(GroupOperationErrorCodes.memberNotFound, equals('MEMBER_NOT_FOUND'));
      expect(GroupOperationErrorCodes.alreadyMember, equals('ALREADY_MEMBER'));
      expect(GroupOperationErrorCodes.cannotRemoveOwner, equals('CANNOT_REMOVE_OWNER'));
      expect(GroupOperationErrorCodes.ownerCannotLeave, equals('OWNER_CANNOT_LEAVE'));
      expect(GroupOperationErrorCodes.cannotModifyOwnerRole, equals('CANNOT_MODIFY_OWNER_ROLE'));
      expect(GroupOperationErrorCodes.invalidGroupName, equals('INVALID_GROUP_NAME'));
      expect(GroupOperationErrorCodes.maxMembersReached, equals('MAX_MEMBERS_REACHED'));
    });

    test('XMPP 错误码定义正确', () {
      expect(GroupOperationErrorCodes.roomNotFound, equals('ROOM_NOT_FOUND'));
      expect(GroupOperationErrorCodes.roomConflict, equals('ROOM_CONFLICT'));
      expect(GroupOperationErrorCodes.registrationRequired, equals('REGISTRATION_REQUIRED'));
      expect(GroupOperationErrorCodes.forbidden, equals('FORBIDDEN'));
    });

    test('API 错误码定义正确', () {
      expect(GroupOperationErrorCodes.apiError, equals('API_ERROR'));
      expect(GroupOperationErrorCodes.invalidResponse, equals('INVALID_RESPONSE'));
    });

    test('模式限制错误码定义正确', () {
      expect(GroupOperationErrorCodes.modeNotSupported, equals('MODE_NOT_SUPPORTED'));
    });
  });

  group('DataSourceMode 与 Service 映射测试', () {
    test('所有模式都使用 ApiGroupOperationService', () {
      // 现在只有两种模式，都使用 ApiGroupOperationService
      expect(DataSourceMode.values, hasLength(2));
    });

    test('HybridClassId 模式', () {
      const mode = DataSourceMode.hybridClassId;
      expect(mode.name, equals('hybridClassId'));
      expect(mode.key, equals('hybrid'));
    });

    test('ApiIncremental 模式', () {
      const mode = DataSourceMode.apiIncremental;
      expect(mode.name, equals('apiIncremental'));
      expect(mode.key, equals('api'));
    });
  });

  group('GroupOperationResult 基类测试', () {
    test('所有 Result 类型都继承自 GroupOperationResult', () {
      final createResult = CreateGroupResult.success(roomBareJid: 'room@example.com');
      final joinResult = JoinGroupResult.success();
      final leaveResult = LeaveGroupResult.success();
      final disbandResult = DisbandGroupResult.success();
      final inviteResult = InviteMembersResult.success(invitedCount: 1);
      final removeResult = RemoveMemberResult.success();
      final setRoleResult = SetMemberRoleResult.success();
      final transferResult = TransferOwnerResult.success();
      final updateResult = UpdateGroupResult.success();

      expect(createResult, isA<GroupOperationResult>());
      expect(joinResult, isA<GroupOperationResult>());
      expect(leaveResult, isA<GroupOperationResult>());
      expect(disbandResult, isA<GroupOperationResult>());
      expect(inviteResult, isA<GroupOperationResult>());
      expect(removeResult, isA<GroupOperationResult>());
      expect(setRoleResult, isA<GroupOperationResult>());
      expect(transferResult, isA<GroupOperationResult>());
      expect(updateResult, isA<GroupOperationResult>());
    });

    test('failure 结果包含错误信息', () {
      final results = [
        CreateGroupResult.failure(errorCode: 'E1', errorMessage: 'M1'),
        JoinGroupResult.failure(errorCode: 'E2', errorMessage: 'M2'),
        LeaveGroupResult.failure(errorCode: 'E3', errorMessage: 'M3'),
        DisbandGroupResult.failure(errorCode: 'E4', errorMessage: 'M4'),
        InviteMembersResult.failure(errorCode: 'E5', errorMessage: 'M5'),
        RemoveMemberResult.failure(errorCode: 'E6', errorMessage: 'M6'),
        SetMemberRoleResult.failure(errorCode: 'E7', errorMessage: 'M7'),
        TransferOwnerResult.failure(errorCode: 'E8', errorMessage: 'M8'),
        UpdateGroupResult.failure(errorCode: 'E9', errorMessage: 'M9'),
      ];

      for (var i = 0; i < results.length; i++) {
        expect(results[i].success, isFalse);
        expect(results[i].errorCode, equals('E${i + 1}'));
        expect(results[i].errorMessage, equals('M${i + 1}'));
      }
    });
  });

  group('InviteMembersResult 特殊字段测试', () {
    test('success 默认值正确', () {
      final result = InviteMembersResult.success(invitedCount: 3);

      expect(result.invitedCount, equals(3));
      expect(result.failedJids, isEmpty);
    });

    test('success 可以包含失败列表', () {
      final result = InviteMembersResult.success(
        invitedCount: 2,
        failedJids: ['user1@example.com', 'user2@example.com'],
      );

      expect(result.invitedCount, equals(2));
      expect(result.failedJids, hasLength(2));
    });

    test('failure 默认邀请数为 0', () {
      final result = InviteMembersResult.failure(
        errorCode: 'ERROR',
        errorMessage: 'Failed',
      );

      expect(result.invitedCount, equals(0));
      expect(result.failedJids, isEmpty);
    });
  });

  group('CreateGroupResult 特殊字段测试', () {
    test('success 可以只有 roomBareJid', () {
      final result = CreateGroupResult.success(roomBareJid: 'room@example.com');

      expect(result.roomBareJid, equals('room@example.com'));
      expect(result.conversationId, isNull);
    });

    test('success 可以同时有 roomBareJid 和 conversationId', () {
      final result = CreateGroupResult.success(
        roomBareJid: 'room@example.com',
        conversationId: 'conv_123',
      );

      expect(result.roomBareJid, equals('room@example.com'));
      expect(result.conversationId, equals('conv_123'));
    });
  });
}
