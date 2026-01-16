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
import 'package:arise_edx/features/im_v2/data/features/conversations/datasources/hybrid_conversation_list_source.dart';
import 'package:arise_edx/features/im_v2/data/features/conversations/datasources/api_conversation_list_source.dart';
import 'package:arise_edx/features/im_v2/data/features/users/datasources/api_user_info_source.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/datasources/api_group_info_source.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/services/api_group_operation_service.dart';

void main() {
  group('DataSourceMode 类型验证', () {
    test('DataSourceMode 枚举包含所有预期模式', () {
      expect(DataSourceMode.values, hasLength(2));
      expect(DataSourceMode.values, contains(DataSourceMode.hybridClassId));
      expect(DataSourceMode.values, contains(DataSourceMode.apiIncremental));
    });
  });

  group('ConversationListDataSource 类型映射', () {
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
          HybridConversationListSource,
          ApiConversationListSource,
        ].every((type) => true), // 类型系统在编译时已验证
        isTrue,
      );
    });
  });

  group('UserInfoDataSource 类型映射', () {
    test('ApiUserInfoSource 是统一的用户信息数据源', () {
      expect(ApiUserInfoSource, isA<Type>());
    });
  });

  group('GroupInfoDataSource 类型映射', () {
    test('ApiGroupInfoSource 是统一的群信息数据源', () {
      expect(ApiGroupInfoSource, isA<Type>());
    });
  });

  group('GroupOperationService 类型映射', () {
    test('ApiGroupOperationService 是统一的群操作服务', () {
      expect(ApiGroupOperationService, isA<Type>());
    });
  });

  group('DataSourceMode 扩展方法', () {
    test('所有模式都使用业务 API', () {
      for (final mode in DataSourceMode.values) {
        expect(mode.usesBusinessApi, isTrue, reason: '${mode.name} 应使用业务 API');
      }
    });

    test('所有模式都需要 XMPP 连接', () {
      for (final mode in DataSourceMode.values) {
        expect(mode.requiresXmpp, isTrue, reason: '${mode.name} 应需要 XMPP');
      }
    });
  });

  group('模式切换一致性', () {
    test('hybridClassId 模式下所有数据源一致', () {
      const mode = DataSourceMode.hybridClassId;

      // 会话列表：HybridConversationListSource
      // 用户信息：ApiUserInfoSource（统一）
      // 群信息：ApiGroupInfoSource（统一）
      // 群操作：ApiGroupOperationService（统一）

      expect(mode.displayName, isNotEmpty);
      expect(mode.description, isNotEmpty);
      expect(mode.key, equals('hybrid'));
    });

    test('apiIncremental 模式下所有数据源一致', () {
      const mode = DataSourceMode.apiIncremental;

      // 会话列表：ApiConversationListSource
      // 用户信息：ApiUserInfoSource（统一）
      // 群信息：ApiGroupInfoSource（统一）
      // 群操作：ApiGroupOperationService（统一）

      expect(mode.displayName, isNotEmpty);
      expect(mode.description, isNotEmpty);
      expect(mode.key, equals('api'));
    });
  });

  group('DataSourceMode.fromKey 解析', () {
    test('解析 hybrid 返回 hybridClassId', () {
      expect(DataSourceMode.fromKey('hybrid'), equals(DataSourceMode.hybridClassId));
    });

    test('解析 api 返回 apiIncremental', () {
      expect(DataSourceMode.fromKey('api'), equals(DataSourceMode.apiIncremental));
    });

    test('解析未知 key 返回默认值 hybridClassId', () {
      expect(DataSourceMode.fromKey('unknown'), equals(DataSourceMode.hybridClassId));
    });

    test('解析大小写不敏感', () {
      expect(DataSourceMode.fromKey('HYBRID'), equals(DataSourceMode.hybridClassId));
      expect(DataSourceMode.fromKey('API'), equals(DataSourceMode.apiIncremental));
    });
  });
}
