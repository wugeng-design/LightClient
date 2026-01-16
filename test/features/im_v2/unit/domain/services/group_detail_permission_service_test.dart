/// 群详情权限服务单元测试
///
/// 验证 [GroupDetailPermissionService] 的权限判断逻辑。
import 'package:arise_edx/features/im_v2/data/features/conversations/datasources/data_source_mode.dart';
import 'package:arise_edx/features/im_v2/domain/entities/group.dart';
import 'package:arise_edx/features/im_v2/domain/services/group_detail_permission_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GroupDetailPermissionService service;

  setUp(() {
    service = const GroupDetailPermissionService();
  });

  // ===========================================================================
  // canManageMembers 测试
  // ===========================================================================

  group('canManageMembers', () {
    test('班级群始终返回 false，即使是业务管理员和群主', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: 123, // 班级群
        isCommunityGroup: false,
        isAnnouncementGroup: false,
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission = service.evaluate(context);
      expect(permission.canManageMembers, isFalse);
    });

    test('公告群始终返回 false，即使是业务管理员', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: null,
        isCommunityGroup: false,
        isAnnouncementGroup: true, // 公告群
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission = service.evaluate(context);
      expect(permission.canManageMembers, isFalse);
    });

    test('社区群始终返回 false，即使是业务管理员', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: null,
        isCommunityGroup: true, // 社区群
        isAnnouncementGroup: false,
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission = service.evaluate(context);
      expect(permission.canManageMembers, isFalse);
    });

    group('apiIncremental 模式', () {
      test('业务管理员可以管理成员', () {
        final context = GroupDetailPermissionContext(
          mode: DataSourceMode.apiIncremental,
          classId: null,
          isCommunityGroup: false,
          isAnnouncementGroup: false,
          isBusinessAdmin: true,
          xmppRole: GroupRole.member, // XMPP 角色不影响 API 模式
        );

        final permission = service.evaluate(context);
        expect(permission.canManageMembers, isTrue);
      });

      test('非业务管理员不能管理成员', () {
        final context = GroupDetailPermissionContext(
          mode: DataSourceMode.apiIncremental,
          classId: null,
          isCommunityGroup: false,
          isAnnouncementGroup: false,
          isBusinessAdmin: false,
          xmppRole: GroupRole.owner, // 即使是群主
        );

        final permission = service.evaluate(context);
        expect(permission.canManageMembers, isFalse);
      });
    });

    group('hybridClassId 模式', () {
      test('服务器不支持，始终返回 false', () {
        final context = GroupDetailPermissionContext(
          mode: DataSourceMode.hybridClassId,
          classId: null,
          isCommunityGroup: false,
          isAnnouncementGroup: false,
          isBusinessAdmin: true,
          xmppRole: GroupRole.owner,
        );

        final permission = service.evaluate(context);
        expect(permission.canManageMembers, isFalse);
      });

      test('即使是业务管理员 + XMPP 群主也返回 false', () {
        final context = GroupDetailPermissionContext(
          mode: DataSourceMode.hybridClassId,
          classId: null,
          isCommunityGroup: false,
          isAnnouncementGroup: false,
          isBusinessAdmin: true,
          xmppRole: GroupRole.owner,
        );

        final permission = service.evaluate(context);
        expect(permission.canManageMembers, isFalse);
      });
    });
  });

  // ===========================================================================
  // canShowGroupActions 测试
  // ===========================================================================

  group('canShowGroupActions', () {
    test('班级群不显示群操作按钮', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: 123,
        isCommunityGroup: false,
        isAnnouncementGroup: false,
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission = service.evaluate(context);
      expect(permission.canShowGroupActions, isFalse);
    });

    test('公告群不显示群操作按钮', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: null,
        isCommunityGroup: false,
        isAnnouncementGroup: true,
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission = service.evaluate(context);
      expect(permission.canShowGroupActions, isFalse);
    });

    test('社区群不显示群操作按钮', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: null,
        isCommunityGroup: true, // 社区群
        isAnnouncementGroup: false,
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission = service.evaluate(context);
      expect(permission.canShowGroupActions, isFalse);
    });

    group('apiIncremental 模式', () {
      test('普通群始终显示群操作按钮（所有人可退出）', () {
        final context = GroupDetailPermissionContext(
          mode: DataSourceMode.apiIncremental,
          classId: null,
          isCommunityGroup: false,
          isAnnouncementGroup: false,
          isBusinessAdmin: false, // 非管理员
          xmppRole: GroupRole.member,
        );

        final permission = service.evaluate(context);
        expect(permission.canShowGroupActions, isTrue);
      });
    });

    group('hybridClassId 模式', () {
      test('服务器不支持，始终返回 false', () {
        final context = GroupDetailPermissionContext(
          mode: DataSourceMode.hybridClassId,
          classId: null,
          isCommunityGroup: false,
          isAnnouncementGroup: false,
          isBusinessAdmin: true,
          xmppRole: GroupRole.owner,
        );

        final permission = service.evaluate(context);
        expect(permission.canShowGroupActions, isFalse);
      });
    });
  });

  // ===========================================================================
  // canDisbandGroup 测试
  // ===========================================================================

  group('canDisbandGroup', () {
    test('班级群不允许解散', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: 123,
        isCommunityGroup: false,
        isAnnouncementGroup: false,
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission = service.evaluate(context);
      expect(permission.canDisbandGroup, isFalse);
    });

    test('公告群不允许解散', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: null,
        isCommunityGroup: false,
        isAnnouncementGroup: true,
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission = service.evaluate(context);
      expect(permission.canDisbandGroup, isFalse);
    });

    test('社区群不允许解散', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: null,
        isCommunityGroup: true, // 社区群
        isAnnouncementGroup: false,
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission = service.evaluate(context);
      expect(permission.canDisbandGroup, isFalse);
    });

    group('apiIncremental 模式', () {
      test('业务管理员可以解散群', () {
        final context = GroupDetailPermissionContext(
          mode: DataSourceMode.apiIncremental,
          classId: null,
          isCommunityGroup: false,
          isAnnouncementGroup: false,
          isBusinessAdmin: true,
          xmppRole: GroupRole.member,
        );

        final permission = service.evaluate(context);
        expect(permission.canDisbandGroup, isTrue);
      });

      test('非业务管理员不能解散群', () {
        final context = GroupDetailPermissionContext(
          mode: DataSourceMode.apiIncremental,
          classId: null,
          isCommunityGroup: false,
          isAnnouncementGroup: false,
          isBusinessAdmin: false,
          xmppRole: GroupRole.owner, // XMPP 角色在 API 模式不影响
        );

        final permission = service.evaluate(context);
        expect(permission.canDisbandGroup, isFalse);
      });
    });

    group('hybridClassId 模式', () {
      test('服务器不支持，始终返回 false', () {
        final context = GroupDetailPermissionContext(
          mode: DataSourceMode.hybridClassId,
          classId: null,
          isCommunityGroup: false,
          isAnnouncementGroup: false,
          isBusinessAdmin: true,
          xmppRole: GroupRole.owner,
        );

        final permission = service.evaluate(context);
        expect(permission.canDisbandGroup, isFalse);
      });

      test('即使是群主也返回 false', () {
        final context = GroupDetailPermissionContext(
          mode: DataSourceMode.hybridClassId,
          classId: null,
          isCommunityGroup: false,
          isAnnouncementGroup: false,
          isBusinessAdmin: false,
          xmppRole: GroupRole.owner,
        );

        final permission = service.evaluate(context);
        expect(permission.canDisbandGroup, isFalse);
      });
    });
  });

  // ===========================================================================
  // canRefresh 测试
  // ===========================================================================

  group('canRefresh', () {
    test('apiIncremental 模式支持刷新', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: null,
        isCommunityGroup: false,
        isAnnouncementGroup: false,
        isBusinessAdmin: false,
        xmppRole: GroupRole.member,
      );

      final permission = service.evaluate(context);
      expect(permission.canRefresh, isTrue);
    });

    test('班级群支持刷新', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.hybridClassId,
        classId: 123, // 班级群
        isCommunityGroup: false,
        isAnnouncementGroup: false,
        isBusinessAdmin: false,
        xmppRole: GroupRole.member,
      );

      final permission = service.evaluate(context);
      expect(permission.canRefresh, isTrue);
    });

    test('hybridClassId 模式非班级群不支持刷新', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.hybridClassId,
        classId: null, // 非班级群
        isCommunityGroup: false,
        isAnnouncementGroup: false,
        isBusinessAdmin: false,
        xmppRole: GroupRole.member,
      );

      final permission = service.evaluate(context);
      expect(permission.canRefresh, isFalse);
    });
  });

  // ===========================================================================
  // GroupDetailPermissionContext 测试
  // ===========================================================================

  group('GroupDetailPermissionContext', () {
    test('isClassGroup 当 classId 不为 null 时返回 true', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: 123,
        isCommunityGroup: false,
        isAnnouncementGroup: false,
        isBusinessAdmin: false,
        xmppRole: GroupRole.member,
      );

      expect(context.isClassGroup, isTrue);
    });

    test('isClassGroup 当 classId 为 null 时返回 false', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: null,
        isCommunityGroup: false,
        isAnnouncementGroup: false,
        isBusinessAdmin: false,
        xmppRole: GroupRole.member,
      );

      expect(context.isClassGroup, isFalse);
    });

    test('toString 返回可读格式', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: 123,
        isCommunityGroup: true,
        isAnnouncementGroup: true,
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final str = context.toString();
      expect(str, contains('apiIncremental'));
      expect(str, contains('123'));
      expect(str, contains('isCommunityGroup: true'));
      expect(str, contains('isAnnouncementGroup: true'));
      expect(str, contains('isBusinessAdmin: true'));
      expect(str, contains('owner'));
    });
  });

  // ===========================================================================
  // GroupDetailPermission 测试
  // ===========================================================================

  group('GroupDetailPermission', () {
    test('none 返回全部禁用的权限', () {
      final permission = GroupDetailPermission.none;

      expect(permission.canManageMembers, isFalse);
      expect(permission.canShowGroupActions, isFalse);
      expect(permission.canDisbandGroup, isFalse);
      expect(permission.canRefresh, isFalse);
    });

    test('toString 返回可读格式', () {
      const permission = GroupDetailPermission(
        canManageMembers: true,
        canShowGroupActions: true,
        canDisbandGroup: false,
        canRefresh: true,
      );

      final str = permission.toString();
      expect(str, contains('canManageMembers: true'));
      expect(str, contains('canShowGroupActions: true'));
      expect(str, contains('canDisbandGroup: false'));
      expect(str, contains('canRefresh: true'));
    });
  });

  // ===========================================================================
  // 边界情况测试
  // ===========================================================================

  group('边界情况', () {
    test('同时是班级群和公告群，仍然全部禁用', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: 123, // 班级群
        isCommunityGroup: false,
        isAnnouncementGroup: true, // 同时是公告群
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission = service.evaluate(context);

      expect(permission.canManageMembers, isFalse);
      expect(permission.canShowGroupActions, isFalse);
      expect(permission.canDisbandGroup, isFalse);
      // 班级群支持刷新
      expect(permission.canRefresh, isTrue);
    });

    test('社区群即使是业务管理员也全部禁用', () {
      final context = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: null,
        isCommunityGroup: true, // 社区群
        isAnnouncementGroup: false,
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission = service.evaluate(context);

      expect(permission.canManageMembers, isFalse);
      expect(permission.canShowGroupActions, isFalse);
      expect(permission.canDisbandGroup, isFalse);
      // 社区群支持刷新（apiIncremental 模式）
      expect(permission.canRefresh, isTrue);
    });

    test('服务是无状态的，可以重复使用', () {
      final context1 = GroupDetailPermissionContext(
        mode: DataSourceMode.apiIncremental,
        classId: null,
        isCommunityGroup: false,
        isAnnouncementGroup: false,
        isBusinessAdmin: true,
        xmppRole: GroupRole.member,
      );

      final context2 = GroupDetailPermissionContext(
        mode: DataSourceMode.hybridClassId,
        classId: null,
        isCommunityGroup: false,
        isAnnouncementGroup: false,
        isBusinessAdmin: true,
        xmppRole: GroupRole.owner,
      );

      final permission1 = service.evaluate(context1);
      final permission2 = service.evaluate(context2);

      // 两个结果独立
      // apiIncremental: 业务管理员可管理
      expect(permission1.canManageMembers, isTrue);
      expect(permission1.canDisbandGroup, isTrue);

      // hybridClassId: 服务器不支持，全部禁用
      expect(permission2.canManageMembers, isFalse);
      expect(permission2.canDisbandGroup, isFalse);
    });
  });
}
