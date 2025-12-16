/// 班级群同步服务
///
/// 进入 IM 页面时检查是否有新的班级群需要加入
/// 防止用户错过班级群邀请
///
/// 触发时机：
/// - 进入 ConversationListPage 时
/// - 距离上次检查超过 5 分钟
///
/// 流程：
/// 1. 检查上次同步时间
/// 2. 调用 /api/v1/classes 获取班级列表
/// 3. 对比本地群组，找出有 classBareJid 但未加入的班级
/// 4. 调用 JoinGroupUseCase 加入缺失的群聊
/// 5. 创建会话条目（确保会话列表显示）
/// 6. 触发班级成员同步
/// 7. 触发 MAM 历史消息同步
///
/// 昵称规则：
/// - 群聊不下发真实 JID 时，nickname 用于身份识别
/// - nickname = bareJid 的 localpart（如 123@domain → 123）
/// - 其他成员通过 localpart 重建 bareJid，再映射到 uid 获取信息
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../shared/domain/entities/class_info.dart';
import '../../../../shared/domain/repositories/class_repository.dart';
import '../../core/im_logger.dart';
import '../../core/jid_helper.dart';
import '../../data/coordinators/data_sync_coordinator.dart';
import '../../data/coordinators/mam_sync_manager.dart';
import '../../data/database/daos/conversations_dao.dart';
import '../../domain/repositories/group_repository.dart';
import '../../domain/usecases/join_group_usecase.dart';

/// 班级群同步服务
class ClassGroupSyncService {
  /// 同步间隔（分钟）
  static const int syncIntervalMinutes = 5;

  /// SharedPreferences key
  static const String _lastSyncKey = 'im_class_group_last_sync_time';

  /// 同步锁，防止重复触发
  static bool _isSyncing = false;

  /// 检查并同步班级群
  ///
  /// [classRepository] 班级仓库
  /// [groupRepository] 群组仓库
  /// [joinGroupUseCase] 加入群组用例
  /// [currentUserBareJid] 当前用户的 IM bareJid（用于提取 localpart 作为 nickname）
  /// [force] 是否强制同步（忽略时间间隔检查）
  /// [conversationsDao] 会话 DAO（可选，用于创建会话条目）
  /// [dataSyncCoordinator] 数据同步协调器（可选，用于同步班级成员）
  /// [mamSyncManager] MAM 同步管理器（可选，用于同步历史消息）
  ///
  /// 返回同步结果（成功加入的群数量）
  ///
  /// 注意：
  /// - nickname 使用 bareJid 的 localpart，不是业务昵称
  /// - 因为群聊不下发真实 JID 时，需要通过 nickname 识别成员身份
  /// - 提供 conversationsDao/dataSyncCoordinator/mamSyncManager 可确保：
  ///   - 会话列表能正确显示新加入的群
  ///   - 班级群成员能正确同步
  ///   - 历史消息能正确加载
  static Future<ClassGroupSyncResult> checkAndSync({
    required ClassRepository classRepository,
    required GroupRepository groupRepository,
    required JoinGroupUseCase joinGroupUseCase,
    required String currentUserBareJid,
    bool force = false,
    ConversationsDao? conversationsDao,
    DataSyncCoordinator? dataSyncCoordinator,
    MamSyncManager? mamSyncManager,
  }) async {
    // 防止重复触发
    if (_isSyncing) {
      imLog('同步正在进行中，跳过', tag: 'ClassGroupSync');
      return const ClassGroupSyncResult.skipped('同步正在进行中');
    }

    // 验证参数
    if (currentUserBareJid.isEmpty) {
      imLogWarn('当前用户 JID 为空，跳过同步', tag: 'ClassGroupSync');
      return const ClassGroupSyncResult.skipped('未登录 IM');
    }

    try {
      _isSyncing = true;

      // 1. 检查是否需要同步
      if (!force) {
        final shouldSync = await _shouldSync();
        if (!shouldSync) {
          imLog('距离上次同步不足 $syncIntervalMinutes 分钟，跳过', tag: 'ClassGroupSync');
          return const ClassGroupSyncResult.skipped('距离上次同步不足 5 分钟');
        }
      }

      imLog('开始班级群同步检查...', tag: 'ClassGroupSync');

      // 2. 获取班级列表
      final List<ClassInfo> classes;
      try {
        classes = await classRepository.getClasses();
        imLog('获取到 ${classes.length} 个班级', tag: 'ClassGroupSync');
      } catch (e, stack) {
        imLogError('获取班级列表失败', tag: 'ClassGroupSync', error: e, stackTrace: stack);
        return ClassGroupSyncResult.failure('获取班级列表失败: $e');
      }

      // 3. 筛选有 IM 群但本地未加入的班级
      final List<ClassInfo> classesToJoin = [];
      for (final classInfo in classes) {
        // 跳过没有 IM 群的班级
        if (classInfo.classBareJid == null || classInfo.classBareJid!.isEmpty) {
          continue;
        }

        // 规范化 JID（强制小写）
        final normalizedJid = JidHelper.normalizeBareJid(classInfo.classBareJid!);

        // 检查本地是否已有该群组
        final existingGroup = await groupRepository.getGroupByJid(normalizedJid);
        if (existingGroup == null || !existingGroup.isJoined) {
          classesToJoin.add(classInfo);
          imLog(
            '发现未加入的班级群: ${classInfo.name} -> $normalizedJid',
            tag: 'ClassGroupSync',
          );
        }
      }

      if (classesToJoin.isEmpty) {
        imLog('没有需要加入的班级群', tag: 'ClassGroupSync');
        await _updateLastSyncTime();
        return const ClassGroupSyncResult.success(0);
      }

      // 4. 提取 nickname（bareJid 的 localpart）
      // 重要：群聊中 nickname 用于身份识别，必须是 localpart
      final nickname = JidHelper.getJidLocalpart(currentUserBareJid) ?? 'user';
      imLog('使用 nickname: $nickname (from $currentUserBareJid)', tag: 'ClassGroupSync');

      // 5. 加入缺失的群聊
      int joinedCount = 0;
      final List<String> failedClasses = [];

      for (final classInfo in classesToJoin) {
        final normalizedJid = JidHelper.normalizeBareJid(classInfo.classBareJid!);

        imLog(
          '尝试加入班级群: ${classInfo.name} ($normalizedJid)',
          tag: 'ClassGroupSync',
        );

        // 使用班级名称作为群组显示名称
        final result = await joinGroupUseCase.execute(
          JoinGroupRequest(
            groupBareJid: normalizedJid,
            nickname: nickname,
            displayName: classInfo.name,  // ⭐ 班级群使用班级名称
          ),
        );

        if (result.success) {
          joinedCount++;
          imLog('成功加入班级群: ${classInfo.name}', tag: 'ClassGroupSync');

          // ⭐ 后处理：确保会话列表显示、成员同步、历史消息加载
          await _postJoinProcessing(
            roomBareJid: normalizedJid,
            classId: classInfo.id.toString(),
            conversationsDao: conversationsDao,
            dataSyncCoordinator: dataSyncCoordinator,
            mamSyncManager: mamSyncManager,
            groupRepository: groupRepository,
          );
        } else {
          failedClasses.add(classInfo.name);
          imLogWarn(
            '加入班级群失败: ${classInfo.name} - ${result.errorMessage}',
            tag: 'ClassGroupSync',
          );
        }
      }

      // 6. 更新同步时间
      await _updateLastSyncTime();

      imLog(
        '班级群同步完成: 成功 $joinedCount/${classesToJoin.length}',
        tag: 'ClassGroupSync',
      );

      if (failedClasses.isNotEmpty) {
        return ClassGroupSyncResult.partial(
          joinedCount,
          '部分班级群加入失败: ${failedClasses.join(", ")}',
        );
      }

      return ClassGroupSyncResult.success(joinedCount);
    } finally {
      _isSyncing = false;
    }
  }

  /// 检查是否需要同步
  static Future<bool> _shouldSync() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastSyncTime = prefs.getInt(_lastSyncKey);

      if (lastSyncTime == null) {
        return true; // 从未同步过
      }

      final lastSync = DateTime.fromMillisecondsSinceEpoch(lastSyncTime);
      final now = DateTime.now();
      final diff = now.difference(lastSync);

      return diff.inMinutes >= syncIntervalMinutes;
    } catch (e) {
      imLogError('检查同步时间失败', tag: 'ClassGroupSync', error: e);
      return true; // 出错时默认需要同步
    }
  }

  /// 更新上次同步时间
  static Future<void> _updateLastSyncTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastSyncKey, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      imLogError('更新同步时间失败', tag: 'ClassGroupSync', error: e);
    }
  }

  /// 获取上次同步时间（用于调试）
  static Future<DateTime?> getLastSyncTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastSyncTime = prefs.getInt(_lastSyncKey);
      if (lastSyncTime == null) return null;
      return DateTime.fromMillisecondsSinceEpoch(lastSyncTime);
    } catch (e) {
      return null;
    }
  }

  /// 清除同步时间（用于测试）
  static Future<void> clearLastSyncTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastSyncKey);
      imLog('已清除同步时间', tag: 'ClassGroupSync');
    } catch (e) {
      imLogError('清除同步时间失败', tag: 'ClassGroupSync', error: e);
    }
  }

  /// 加入群组后的后处理
  ///
  /// 确保：
  /// 1. 会话列表能正确显示（创建 Conversations 条目）
  /// 2. 班级成员能正确同步（调用 DataSyncCoordinator）
  /// 3. 历史消息能正确加载（调用 MamSyncManager）
  ///
  /// 优化策略：
  /// - 有成员缓存 → 异步更新（快速响应）
  /// - 无成员缓存 → 同步等待（确保首次显示正确）
  static Future<void> _postJoinProcessing({
    required String roomBareJid,
    required String classId,
    ConversationsDao? conversationsDao,
    DataSyncCoordinator? dataSyncCoordinator,
    MamSyncManager? mamSyncManager,
    GroupRepository? groupRepository,
  }) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);

    // 1. 创建会话条目（确保会话列表显示）
    if (conversationsDao != null) {
      try {
        await conversationsDao.ensureExists(normalizedJid);
        imLog('✅ 创建会话条目: $normalizedJid', tag: 'ClassGroupSync');
      } catch (e) {
        imLogWarn('创建会话条目失败: $e', tag: 'ClassGroupSync');
      }
    } else {
      imLogWarn('⚠️ 未提供 conversationsDao，会话列表可能不显示', tag: 'ClassGroupSync');
    }

    // 2. 智能同步班级成员（⭐ 优化：缓存优先 + 按需同步）
    if (dataSyncCoordinator != null) {
      // 检查是否已有成员缓存（通过 memberSyncTime 判断）
      final hasCachedMembers = await _checkHasCachedMembers(
        normalizedJid,
        groupRepository,
      );

      if (hasCachedMembers) {
        // 有缓存：异步更新（不阻塞，UI 立即显示缓存数据）
        imLog('📦 检测到成员缓存，后台异步更新', tag: 'ClassGroupSync');
        Future(() async {
          try {
            final memberCount = await dataSyncCoordinator.syncClassGroupMembers(
              normalizedJid,
              classId,
            );
            imLog('✅ 后台更新班级成员: $memberCount 人', tag: 'ClassGroupSync');
          } catch (e) {
            imLogWarn('后台更新失败: $e', tag: 'ClassGroupSync');
          }
        });
      } else {
        // 无缓存：同步等待（确保首次显示正确）
        imLog('🔄 首次加载，同步等待成员信息', tag: 'ClassGroupSync');
        try {
          final memberCount = await dataSyncCoordinator.syncClassGroupMembers(
            normalizedJid,
            classId,
          );
          imLog('✅ 首次同步班级成员: $memberCount 人', tag: 'ClassGroupSync');
        } catch (e) {
          imLogWarn('首次同步失败: $e', tag: 'ClassGroupSync');
          // 同步失败不影响加入群组流程
        }
      }
    } else {
      imLogWarn('⚠️ 未提供 dataSyncCoordinator，成员列表可能不完整', tag: 'ClassGroupSync');
    }

    // 3. 触发历史消息同步（异步执行，不阻塞）
    // 调用 checkForGaps() 来检测新会话并创建同步任务
    if (mamSyncManager != null) {
      Future(() async {
        try {
          await mamSyncManager.checkForGaps();
          imLog('✅ 触发历史消息检查: $normalizedJid', tag: 'ClassGroupSync');
        } catch (e) {
          imLogWarn('触发历史消息检查失败: $e', tag: 'ClassGroupSync');
        }
      });
    } else {
      imLogWarn('⚠️ 未提供 mamSyncManager，历史消息可能延迟加载', tag: 'ClassGroupSync');
    }
  }

  /// 检查是否已有成员缓存
  ///
  /// 判断策略：
  /// 1. 通过 Groups 表的 memberSyncTime 字段判断
  /// 2. memberSyncTime > 0 → 有缓存
  /// 3. memberSyncTime == 0 → 无缓存（从未同步过）
  ///
  /// 注意：不设置过期时间，因为：
  /// - 有缓存时会异步更新，保证数据最新
  /// - Riverpod StreamProvider 会自动刷新 UI
  static Future<bool> _checkHasCachedMembers(
    String roomBareJid,
    GroupRepository? groupRepository,
  ) async {
    if (groupRepository == null) {
      return false; // 无法检查，保守返回 false
    }

    try {
      final group = await groupRepository.getGroupByJid(roomBareJid);

      if (group == null) {
        return false; // 群组不存在，肯定无缓存
      }

      // memberSyncTime > 0 表示已同步过成员信息
      final hasSynced = group.memberSyncTime > 0;

      if (hasSynced) {
        final syncTime = DateTime.fromMillisecondsSinceEpoch(
          group.memberSyncTime * 1000,
        );
        imLog(
          '✅ 检测到成员缓存 (同步时间: ${syncTime.toIso8601String()})',
          tag: 'ClassGroupSync',
        );
      }

      return hasSynced;
    } catch (e) {
      imLogWarn('检查成员缓存失败: $e', tag: 'ClassGroupSync');
      return false; // 出错时默认无缓存
    }
  }
}

/// 同步结果
class ClassGroupSyncResult {
  /// 状态
  final ClassGroupSyncStatus status;

  /// 成功加入的群数量
  final int joinedCount;

  /// 消息（错误信息或提示）
  final String? message;

  const ClassGroupSyncResult._({
    required this.status,
    this.joinedCount = 0,
    this.message,
  });

  /// 成功
  const ClassGroupSyncResult.success(int count)
      : this._(status: ClassGroupSyncStatus.success, joinedCount: count);

  /// 部分成功
  const ClassGroupSyncResult.partial(int count, String message)
      : this._(
          status: ClassGroupSyncStatus.partial,
          joinedCount: count,
          message: message,
        );

  /// 失败
  const ClassGroupSyncResult.failure(String message)
      : this._(status: ClassGroupSyncStatus.failure, message: message);

  /// 跳过（时间间隔不足或正在同步）
  const ClassGroupSyncResult.skipped(String reason)
      : this._(status: ClassGroupSyncStatus.skipped, message: reason);

  /// 是否成功或部分成功
  bool get isSuccessful =>
      status == ClassGroupSyncStatus.success ||
      status == ClassGroupSyncStatus.partial;
}

/// 同步状态
enum ClassGroupSyncStatus {
  success,  // 完全成功
  partial,  // 部分成功
  failure,  // 失败
  skipped,  // 跳过
}
