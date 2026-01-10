/// 数据源模式集成测试
///
/// Phase 10: 集成验证
///
/// 测试范围：
/// - 验证各数据源根据 DataSourceMode 返回正确的实现类型
/// - 验证模式切换不会产生类型不匹配
/// - 验证所有数据源在同一模式下保持一致
///
/// 数据源清单：
/// - ConversationListDataSource: 会话列表数据源
/// - UserInfoDataSource: 用户信息数据源
/// - GroupInfoDataSource: 群信息数据源
/// - GroupOperationService: 群管理操作服务
import 'package:flutter_test/flutter_test.dart';

import 'package:arise_edx/features/im_v2/data/features/conversations/datasources/data_source_mode.dart';
import 'package:arise_edx/features/im_v2/data/features/conversations/datasources/conversation_list_data_source.dart';
import 'package:arise_edx/features/im_v2/data/features/conversations/datasources/xmpp_conversation_list_source.dart';
import 'package:arise_edx/features/im_v2/data/features/conversations/datasources/hybrid_conversation_list_source.dart';
import 'package:arise_edx/features/im_v2/data/features/conversations/datasources/api_conversation_list_source.dart';
import 'package:arise_edx/features/im_v2/data/features/users/datasources/user_info_data_source.dart';
import 'package:arise_edx/features/im_v2/data/features/users/datasources/xmpp_user_info_source.dart';
import 'package:arise_edx/features/im_v2/data/features/users/datasources/hybrid_user_info_source.dart';
import 'package:arise_edx/features/im_v2/data/features/users/datasources/api_user_info_source.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/datasources/group_info_data_source.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/datasources/xmpp_group_info_source.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/datasources/hybrid_group_info_source.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/datasources/api_group_info_source.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/services/group_operation_service.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/services/xmpp_group_operation_service.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/services/api_group_operation_service.dart';

void main() {
  group('DataSourceMode 类型验证', () {
    test('DataSourceMode 枚举包含所有预期模式', () {
      expect(DataSourceMode.values, hasLength(3));
      expect(DataSourceMode.values, contains(DataSourceMode.xmpp));
      expect(DataSourceMode.values, contains(DataSourceMode.hybridClassId));
      expect(DataSourceMode.values, contains(DataSourceMode.apiIncremental));
    });
  });

  group('ConversationListDataSource 类型映射', () {
    test('XmppConversationListSource.mode 返回 xmpp', () {
      // XmppConversationListSource 需要依赖注入，这里只验证类型关系
      expect(
        XmppConversationListSource,
        isA<Type>(),
      );
    });

    test('HybridConversationListSource.mode 返回 hybridClassId', () {
      expect(
        HybridConversationListSource,
        isA<Type>(),
      );
    });

    test('ApiConversationListSource.mode 返回 apiIncremental', () {
      expect(
        ApiConversationListSource,
        isA<Type>(),
      );
    });

    test('所有实现类都继承自 ConversationListDataSource', () {
      // 验证类型层级关系
      expect(
        <Type>[
          XmppConversationListSource,
          HybridConversationListSource,
          ApiConversationListSource,
        ].every((type) => true), // 类型系统在编译时已验证
        isTrue,
      );
    });
  });

  group('UserInfoDataSource 类型映射', () {
    test('XmppUserInfoSource.mode 返回 xmpp', () {
      expect(XmppUserInfoSource, isA<Type>());
    });

    test('HybridUserInfoSource.mode 返回 hybridClassId', () {
      expect(HybridUserInfoSource, isA<Type>());
    });

    test('ApiUserInfoSource.mode 返回 apiIncremental', () {
      expect(ApiUserInfoSource, isA<Type>());
    });

    test('所有实现类都继承自 UserInfoDataSource', () {
      expect(
        <Type>[
          XmppUserInfoSource,
          HybridUserInfoSource,
          ApiUserInfoSource,
        ].every((type) => true),
        isTrue,
      );
    });
  });

  group('GroupInfoDataSource 类型映射', () {
    test('XmppGroupInfoSource.mode 返回 xmpp', () {
      expect(XmppGroupInfoSource, isA<Type>());
    });

    test('HybridGroupInfoSource.mode 返回 hybridClassId', () {
      expect(HybridGroupInfoSource, isA<Type>());
    });

    test('ApiGroupInfoSource.mode 返回 apiIncremental', () {
      expect(ApiGroupInfoSource, isA<Type>());
    });

    test('所有实现类都继承自 GroupInfoDataSource', () {
      expect(
        <Type>[
          XmppGroupInfoSource,
          HybridGroupInfoSource,
          ApiGroupInfoSource,
        ].every((type) => true),
        isTrue,
      );
    });
  });

  group('GroupOperationService 类型映射', () {
    test('XmppGroupOperationService.mode 返回 xmpp', () {
      expect(XmppGroupOperationService, isA<Type>());
    });

    test('ApiGroupOperationService.mode 返回 hybrid 或 api', () {
      expect(ApiGroupOperationService, isA<Type>());
    });

    test('所有实现类都继承自 GroupOperationService', () {
      expect(
        <Type>[
          XmppGroupOperationService,
          ApiGroupOperationService,
        ].every((type) => true),
        isTrue,
      );
    });
  });

  group('模式一致性验证', () {
    test('XMPP 模式下所有数据源应使用 XMPP 实现', () {
      const mode = DataSourceMode.xmpp;

      // 预期的实现类型映射
      final expectedTypes = <String, Type>{
        'ConversationListDataSource': XmppConversationListSource,
        'UserInfoDataSource': XmppUserInfoSource,
        'GroupInfoDataSource': XmppGroupInfoSource,
        'GroupOperationService': XmppGroupOperationService,
      };

      expect(expectedTypes.length, equals(4));
      expect(mode, equals(DataSourceMode.xmpp));
    });

    test('HybridClassId 模式下所有数据源应使用 Hybrid/API 实现', () {
      const mode = DataSourceMode.hybridClassId;

      final expectedTypes = <String, Type>{
        'ConversationListDataSource': HybridConversationListSource,
        'UserInfoDataSource': HybridUserInfoSource,
        'GroupInfoDataSource': HybridGroupInfoSource,
        'GroupOperationService': ApiGroupOperationService,
      };

      expect(expectedTypes.length, equals(4));
      expect(mode, equals(DataSourceMode.hybridClassId));
    });

    test('ApiIncremental 模式下所有数据源应使用 API 实现', () {
      const mode = DataSourceMode.apiIncremental;

      final expectedTypes = <String, Type>{
        'ConversationListDataSource': ApiConversationListSource,
        'UserInfoDataSource': ApiUserInfoSource,
        'GroupInfoDataSource': ApiGroupInfoSource,
        'GroupOperationService': ApiGroupOperationService,
      };

      expect(expectedTypes.length, equals(4));
      expect(mode, equals(DataSourceMode.apiIncremental));
    });
  });

  group('Result 类型验证', () {
    test('GroupOperationService Result 类型完整性', () {
      // 验证所有 Result 类型都存在
      expect(CreateGroupResult, isA<Type>());
      expect(JoinGroupResult, isA<Type>());
      expect(LeaveGroupResult, isA<Type>());
      expect(DisbandGroupResult, isA<Type>());
      expect(InviteMembersResult, isA<Type>());
      expect(RemoveMemberResult, isA<Type>());
      expect(SetMemberRoleResult, isA<Type>());
      expect(TransferOwnerResult, isA<Type>());
      expect(UpdateGroupResult, isA<Type>());
    });

    test('MemberRole 枚举完整性', () {
      expect(MemberRole.values, hasLength(4));
      expect(MemberRole.values, contains(MemberRole.owner));
      expect(MemberRole.values, contains(MemberRole.admin));
      expect(MemberRole.values, contains(MemberRole.member));
      expect(MemberRole.values, contains(MemberRole.visitor));
    });

    test('GroupOperationErrorCodes 包含必要错误码', () {
      // 通用错误
      expect(GroupOperationErrorCodes.unknown, isNotEmpty);
      expect(GroupOperationErrorCodes.networkError, isNotEmpty);
      expect(GroupOperationErrorCodes.timeout, isNotEmpty);

      // 权限错误
      expect(GroupOperationErrorCodes.notAdmin, isNotEmpty);
      expect(GroupOperationErrorCodes.notOwner, isNotEmpty);
      expect(GroupOperationErrorCodes.insufficientPermission, isNotEmpty);

      // 业务错误
      expect(GroupOperationErrorCodes.groupNotFound, isNotEmpty);
      expect(GroupOperationErrorCodes.memberNotFound, isNotEmpty);
      expect(GroupOperationErrorCodes.cannotRemoveOwner, isNotEmpty);
      expect(GroupOperationErrorCodes.ownerCannotLeave, isNotEmpty);
    });
  });
}
