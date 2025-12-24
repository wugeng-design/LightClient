/// 用户缓存管理器
///
/// 统一管理所有用户敏感的业务缓存，在用户登出时清理
///
/// **清理的缓存**：
/// - ClassRepository: 班级列表缓存（内存 + SharedPreferences）
/// - HomeworkDraftService: 作业草稿
/// - ClassGroupSyncService: IM 班级群同步时间
/// - unreadMessageCountProvider: IM 未读消息数
///
/// **不清理的缓存**（全局设置）：
/// - AppConfigStorage: 语言、主题、字体等设备级设置
///
/// **使用方式**：
/// ```dart
/// // 在 AuthNotifier.logout() 中调用
/// await ref.read(userCacheManagerProvider).clearAllUserCache();
/// ```
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/logger.dart';

import '../../features/im_v2/presentation/services/class_group_sync_service.dart';
import '../../shared/di/shared_dependency_injection.dart';
import '../../shared/utils/role_utils.dart';

/// 用户缓存管理器
class UserCacheManager {
  UserCacheManager(this._ref);

  final Ref _ref;

  /// 清理所有用户敏感缓存
  ///
  /// 在用户登出时调用，防止用户数据泄漏
  Future<void> clearAllUserCache() async {
    Logger.info('[UserCacheManager] Clearing all user cache...');

    // 1. 清理班级列表缓存（内存 + SharedPreferences）
    try {
      final classRepository = _ref.read(classRepositoryProvider);
      await classRepository.clearCache();
      Logger.debug('[UserCacheManager] ClassRepository cache cleared');
    } catch (e) {
      Logger.warning('[UserCacheManager] Failed to clear ClassRepository cache: $e');
    }

    // 2. 清理作业草稿
    try {
      final homeworkDraftService = _ref.read(homeworkDraftServiceProvider);
      await homeworkDraftService.clearHomeworkDraft();
      Logger.debug('[UserCacheManager] HomeworkDraft cleared');
    } catch (e) {
      Logger.warning('[UserCacheManager] Failed to clear HomeworkDraft: $e');
    }

    // 3. 清理 IM 班级群同步时间
    try {
      await ClassGroupSyncService.clearLastSyncTime();
      Logger.debug('[UserCacheManager] ClassGroupSyncService sync time cleared');
    } catch (e) {
      Logger.warning('[UserCacheManager] Failed to clear ClassGroupSyncService: $e');
    }

    // 4. 重置 IM 未读消息数
    try {
      _ref.read(unreadMessageCountProvider.notifier).state = 0;
      Logger.debug('[UserCacheManager] Unread message count reset');
    } catch (e) {
      Logger.warning('[UserCacheManager] Failed to reset unread count: $e');
    }

    Logger.info('[UserCacheManager] All user cache cleared');
  }
}

/// UserCacheManager Provider
final userCacheManagerProvider = Provider<UserCacheManager>((ref) {
  return UserCacheManager(ref);
});
