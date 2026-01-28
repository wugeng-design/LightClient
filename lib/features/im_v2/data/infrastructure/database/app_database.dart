/// IM应用数据库
///
/// v21: 使用 userId 作为数据隔离标识（替代 bareJid）
/// 使用 Drift 管理 IM 功能的本地数据库
/// 支持 Web 和 Native 平台（使用条件导入）

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint, kReleaseMode;

import '../../../core/logging/im_debug_settings.dart';
import 'tables.dart';
import 'database_connection.dart';

part 'app_database.g.dart';

/// IM应用数据库
///
/// v21: 每个 userId 有独立的数据库实例
/// 通过 [userId] 参数实现数据隔离，目录结构：users/{userId}/im/db/im.db
@DriftDatabase(tables: [
  Messages,
  Conversations,
  Groups,
  GroupMembers,
  UploadTasks,
  RetractedOriginals,
  MamSyncTasks,
  ConversationSyncMeta,
  // v18 XMPP 用户数据表（纯 XMPP 协议数据）
  VCards,   // vCard 用户信息（XEP-0054）
  Roster,   // 好友关系（XEP-0144）
  // v15 业务 API 数据表（与 XMPP 表独立，双数据源并存）
  ApiGroups,
  ApiGroupMembers,
  ApiUsers, // v18 业务用户信息
  // v19 MUC 邀请表
  MucInvitations, // MUC 群组邀请（防止重连丢失）
])
class AppDatabase extends _$AppDatabase {
  /// 当前数据库关联的业务用户 ID
  final int? userId;

  /// 创建用户专属的数据库实例
  ///
  /// v21: [userId] 业务用户 ID，用于数据隔离。Native平台会创建独立的数据库目录。
  /// 路径：users/{userId}/im/db/im.db
  AppDatabase({this.userId}) : super(openDatabaseConnection(userId: userId));

  /// 默认构造函数（兼容旧代码，不推荐使用）
  @Deprecated('使用 AppDatabase(userId: xxx) 替代，以支持多用户数据隔离')
  AppDatabase.legacy() : userId = null, super(openDatabaseConnection());

  /// 测试用构造函数（接受自定义executor）
  AppDatabase.forTesting(super.executor) : userId = null;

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
  /// - v13: GroupMembers 表删除 nickname 字段（防止暴露技术 ID，改用 ImContacts.nickname）
  /// - v14: Messages 表添加 retryCount 字段，支持自动重发失败消息
  /// - v15: 新增业务 API 数据表（双数据源并存）
  ///       - ApiGroups: 业务群列表（与 Groups 独立）
  ///       - ApiGroupMembers: 业务群成员（与 GroupMembers 独立）
  ///       设计原则：XMPP 表和业务表完全隔离，互不覆盖
  /// - v16: ImUserCache 添加 role 字段（业务角色）
  /// - v17: ImUserCache 重命名为 ImContacts
  /// - v18: 数据层架构重构 - XMPP/业务数据完全分离
  ///       XMPP 表重命名（纯协议数据）：
  ///       - ImContacts → VCards（vCard 用户信息，XEP-0054）
  ///       - ImRoster → Roster（好友关系，XEP-0144）
  ///       - GroupMembers 清理业务字段（uid, businessRole → affiliation, role, nick）
  ///       业务表新增/更新：
  ///       - ApiUsers：业务用户信息（替代 SharedDatabase.UserProfiles）
  ///       - ApiGroupMembers 添加 businessRole 字段
  ///       设计原则：XMPP 表只存协议数据，业务数据存 Api* 表
  /// - v19: XMPP 数据完整性增强
  ///       - 新增 MucInvitations 表：MUC 群组邀请持久化（防止重连丢失）
  ///       - 新增 SaveVCard action：VCard 响应入库
  ///       - 新增 UpdateGroupMemberNickname action：MUC 昵称变更处理
  ///       - 放宽 MUC 成员保存条件：role/affiliation 允许默认值
  /// - v20: 数据库字段命名清理
  ///       - Groups 表 xmppName → name（v18 后 Groups 为纯 XMPP 表，无需前缀区分）
  ///       - 业务群名存储在 ApiGroups.title，与 Groups.name 独立
  ///
  /// ⚠️ 注意：版本号递增时，Debug 模式自动删库重建，Release 需要写迁移
  @override
  /// v22: ApiGroups 添加 syncedMemberVersion 字段
  ///       用于区分"API 返回的版本"和"已同步的版本"
  ///       - memberVersion: API 返回的服务器版本
  ///       - syncedMemberVersion: 本地成功同步后的版本
  /// v23: Messages 添加 localFilePath 字段
  ///       保留发送媒体消息的本地文件路径，上传成功后不覆盖
  ///       用于优先从本地加载（服务器处理可能有延迟）
  /// v24: Conversations 添加 hiddenAt 字段
  ///       用于持久化会话隐藏状态（左滑删除）
  ///       - null: 会话正常显示
  ///       - 有值: 会话被隐藏，收到晚于此时间的新消息后自动取消隐藏
  /// v25: ApiUsers 添加 isSystemAccount 字段
  ///       用于标识系统账号（如"系统通知"）
  ///       系统账号没有真实的用户 ID（uid=0）
  /// v26: Messages 添加 localThumbnailPath 字段
  ///       发送视频时保存本地生成的缩略图路径
  ///       上传成功前用于 UI 显示缩略图
  @override
  int get schemaVersion => 26;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _createIndexes();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          debugPrint('📦 [IM数据库] 检测到 schema 变化 ($from → $to)');

          // 旧版本：使用破坏性迁移或抛出异常
          if (from < 25) {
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
              return; // 重建后无需增量迁移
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
          }

          // v26: Messages 添加 localThumbnailPath 字段
          if (from < 26) {
            debugPrint('📦 [IM数据库] 迁移 v25 → v26: 添加 local_thumbnail_path 列');
            await executor.runCustom(
              'ALTER TABLE messages ADD COLUMN local_thumbnail_path TEXT',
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

    // === v18: VCards 表索引（XMPP vCard 数据） ===
    // 增量同步查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_vcards_updated ON v_cards(updated_at)',
    );

    // === v18: Roster 表索引（XMPP 好友关系） ===
    // 按订阅状态查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_roster_subscription ON roster(subscription)',
    );
    // 增量同步查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_roster_updated ON roster(updated_at)',
    );

    // === v18: ApiUsers 表索引（业务用户信息） ===
    // 通过业务 uid 查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_api_users_uid ON api_users(uid)',
    );
    // 增量同步查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_api_users_updated ON api_users(updated_at)',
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

    // === v15: ApiGroups 表索引（业务 API 群列表） ===
    // 按社群分组查询
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_api_groups_community ON api_groups(community_id)',
    );
    // 按状态过滤（active/frozen/hidden）
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_api_groups_status ON api_groups(status)',
    );

    // === v15: ApiGroupMembers 表索引（业务 API 群成员） ===
    // 按群查询成员
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_api_group_members_room ON api_group_members(room_bare_jid)',
    );
    // 按活跃状态过滤
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_api_group_members_active ON api_group_members(room_bare_jid, is_active)',
    );
  }

}

