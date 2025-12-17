/// IM应用数据库
///
/// Phase 16: 使用 JID 作为数据隔离标识
/// 使用 Drift 管理 IM 功能的本地数据库
/// 支持 Web 和 Native 平台（使用条件导入）

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint, kReleaseMode;

import '../../core/im_debug_settings.dart';
import 'tables.dart';
import 'database_connection.dart';

part 'app_database.g.dart';

/// IM应用数据库
///
/// Phase 16: 每个 userBareJid 有独立的数据库实例
/// 通过 [userBareJid] 参数实现数据隔离，目录结构：im/{jidHash}/db/im.db
@DriftDatabase(tables: [
  Messages,
  Conversations,
  Groups,
  GroupMembers,
  UploadTasks,
  RetractedOriginals,
  MamSyncTasks,
  ConversationSyncMeta,
  // v7 用户数据表
  ImUserCache,
  ImRoster,
])
class AppDatabase extends _$AppDatabase {
  /// 当前数据库关联的用户 bareJid
  final String? userBareJid;

  /// 创建用户专属的数据库实例
  ///
  /// [userBareJid] 用户的 XMPP bareJid，用于数据隔离。Native平台会创建独立的数据库目录。
  AppDatabase({this.userBareJid}) : super(openDatabaseConnection(userBareJid: userBareJid));

  /// 默认构造函数（兼容旧代码，不推荐使用）
  @Deprecated('使用 AppDatabase(userBareJid: xxx) 替代，以支持多用户数据隔离')
  AppDatabase.legacy() : userBareJid = null, super(openDatabaseConnection());

  /// 测试用构造函数（接受自定义executor）
  AppDatabase.forTesting(super.executor) : userBareJid = null;

  /// 数据库版本
  ///
  /// 变更历史：
  /// - v1: 初始版本 (Phase 16)
  /// - v2: JID 命名规范化重构
  /// - v3: MAM 去重优化 - ConversationSyncMeta 添加中断恢复字段，Messages 添加 stanzaId 索引
  /// - v4: Phase 6 改进 - Messages 添加 stanzaIdBy 字段，更新索引为 (stanzaId, stanzaIdBy) 联合索引
  /// - v5: Groups 表新增 classId（业务班级ID）和 memberSyncTime（成员同步时间）字段
  /// - v6: 新增 ImUserProfiles 表（通讯录+群成员共用用户信息），Contacts 表废弃
  /// - v7: 用户数据表重构 - 新增 ImUserCache（用户详情）和 ImRoster（好友关系），
  ///       废弃 Contacts 和 ImUserProfiles（职责分离：详情表 vs 关系表）
  /// - v8: 删除废弃表（Contacts, ImUserProfiles），清理代码，仅保留 v7 表结构
  /// - v9: GroupMembers 表添加 leftAt 字段（软删除），用于保留已退群成员的历史信息
  /// - v10: Groups 表添加 businessName 字段（业务侧名称），与 name 字段分离，避免 XMPP 覆盖
  /// - v11: Groups 表 classId 字段类型修改（TextColumn → IntColumn），与业务系统 int 类型保持一致
  /// - v12: Groups 表 name 字段重命名为 xmppName，与 businessName 清晰区分（XMPP 侧 vs 业务侧）
  /// - v13: GroupMembers 表删除 nickname 字段（防止暴露技术 ID，改用 ImUserCache.nickname）
  /// - v14: Messages 表添加 retryCount 字段，支持自动重发失败消息
  ///
  /// ⚠️ 注意：版本号递增时，Debug 模式自动删库重建，Release 需要写迁移
  @override
  int get schemaVersion => 14;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _createIndexes();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          debugPrint('📦 [IM数据库] 检测到 schema 变化 ($from → $to)');

          // Debug/Profile 模式下，检查是否启用了破坏性迁移
          if (!kReleaseMode && ImDebugSettings.destructiveMigrationEnabled) {
            debugPrint('🗑️ [IM数据库] 破坏性迁移已启用，删库重建...');
            // 删除所有表
            for (final table in allTables) {
              await m.deleteTable(table.actualTableName);
            }
            // 重新创建
            await m.createAll();
            await _createIndexes();
            debugPrint('✅ [IM数据库] 重建完成');
          } else {
            // 未启用破坏性迁移，抛出异常提示手动处理
            // 可在 IM Debug 页面 → 工具箱 → 启用"schema 变化时清空数据库"
            throw StateError(
              'IM 数据库需要迁移 v$from → v$to\n\n'
              '解决方案：\n'
              '1. 打开 IM Debug 页面 → 工具箱\n'
              '2. 启用「schema 变化时清空数据库」\n'
              '3. 重启应用',
            );
          }
        },
      );

  /// 创建索引以提高查询性能
  ///
  /// 所有索引统一在这里管理，使用 IF NOT EXISTS 确保幂等性
  Future<void> _createIndexes() async {
    // === Messages 表索引 ===
    // 会话内消息查询（分页）- 按会话和时间倒序
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_messages_conversation ON messages(to_jid, timestamp DESC)',
    );
    // 发送者消息查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_messages_from ON messages(from_jid, timestamp DESC)',
    );
    // 时间排序查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_messages_timestamp ON messages(timestamp DESC)',
    );
    // 未读消息查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_messages_is_read ON messages(is_read)',
    );
    // 按类型和时间查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_messages_type_timestamp ON messages(type, timestamp)',
    );
    // v14: 失败消息查询（用于自动重发）
    // 索引条件：status='failed' AND is_sent_by_me=true AND is_deleted=false
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_messages_failed_retry '
      'ON messages(status, is_sent_by_me, is_deleted, retry_count, timestamp)',
    );

    // === ⭐ Phase 1-6: stanzaId 去重索引 ===
    // Phase 6 改进: 添加 stanza_id_by 字段，符合 XEP-0359 规范
    // XEP-0359: stanza-id 的唯一性在 (id, by) 元组范围内保证
    //
    // 联合索引（去重查询最优）- 针对 _findByStanzaId() 查询优化，查询性能 <5ms
    // 索引字段: (to_jid, stanza_id, stanza_id_by)
    // - to_jid: 会话范围
    // - stanza_id: 消息唯一 ID
    // - stanza_id_by: 生成实体（完整元组，符合 XEP-0359）
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_messages_conversation_stanza '
      'ON messages(to_jid, stanza_id, stanza_id_by) '
      'WHERE stanza_id IS NOT NULL',
    );

    // === ImUserCache 表索引 ===
    // 通过 uid 关联业务系统
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_im_user_cache_uid ON im_user_cache(uid)',
    );
    // 增量同步查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_im_user_cache_updated ON im_user_cache(updated_at)',
    );

    // === ImRoster 表索引 ===
    // 通过 uid 关联业务系统
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_im_roster_uid ON im_roster(uid)',
    );
    // 增量同步查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_im_roster_updated ON im_roster(updated_at)',
    );

    // === GroupMembers 表索引 ===
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_group_members_group ON group_members(room_bare_jid)',
    );

    // === UploadTasks 表索引 ===
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_upload_tasks_status ON upload_tasks(status)',
    );

    // === MamSyncTasks 表索引 ===
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_mam_sync_tasks_conversation ON mam_sync_tasks(conversation_bare_jid)',
    );
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_mam_sync_tasks_status ON mam_sync_tasks(status)',
    );
  }

}

