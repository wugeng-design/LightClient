/// 通知管理 UseCase 集合
///
/// Phase 5: 连接 & 通知 UseCase
///
/// 包含：
/// - UpdateBadgeCountUseCase: 更新未读角标
/// - ToggleNotificationSettingUseCase: 切换通知设置（免打扰）
/// - ShowLocalNotificationUseCase: 显示本地通知（接口预留）
/// - HandlePushNotificationUseCase: 处理推送通知（接口预留）
///
/// 架构位置：
/// ```
/// UI → UseCase → ConversationRepository → Database
///                        ↓
///               NotificationService (待实现)
/// ```
library;

import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/conversation_repository.dart';

// ===========================================================================
// UpdateBadgeCountUseCase
// ===========================================================================

/// 更新未读角标 UseCase
///
/// 管理会话的未读消息计数。
///
/// 操作类型：
/// - increment: 增加未读数（收到新消息时）
/// - reset: 重置为0（进入会话时）
/// - set: 设置为指定值（同步场景）
///
/// 使用场景：
/// - 收到新消息时增加未读数
/// - 用户进入会话详情页时重置未读数
/// - 历史消息同步后设置未读数
///
/// 示例：
/// ```dart
/// // 收到新消息
/// await updateBadgeUseCase.execute(
///   UpdateBadgeParams.increment(conversationJid: 'user@example.com'),
/// );
///
/// // 进入会话详情
/// await updateBadgeUseCase.execute(
///   UpdateBadgeParams.reset(conversationJid: 'user@example.com'),
/// );
/// ```
class UpdateBadgeCountUseCase extends UseCase<UpdateBadgeParams, void> {
  final ConversationRepository _repository;

  UpdateBadgeCountUseCase(this._repository);

  @override
  Future<Result<void>> execute(UpdateBadgeParams params) async {
    try {
      switch (params.operation) {
        case BadgeOperation.increment:
          await _repository.incrementUnreadCount(params.conversationBareJid);

        case BadgeOperation.reset:
          await _repository.resetUnreadCount(params.conversationBareJid);

        case BadgeOperation.set:
          // 设置指定值需要先重置再增加（如果 Repository 不支持直接设置）
          // 这里假设 set 操作用于同步场景，暂时使用 reset + 多次 increment
          // 实际实现可能需要扩展 Repository 接口
          if (params.count != null && params.count! > 0) {
            // TODO: 扩展 Repository 支持直接设置未读数
            await _repository.resetUnreadCount(params.conversationBareJid);
            for (var i = 0; i < params.count!; i++) {
              await _repository.incrementUnreadCount(params.conversationBareJid);
            }
          } else {
            await _repository.resetUnreadCount(params.conversationBareJid);
          }
      }

      return Result.success(null);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 角标操作类型
enum BadgeOperation {
  /// 增加未读数（+1）
  increment,

  /// 重置未读数（=0）
  reset,

  /// 设置未读数（=count）
  set,
}

/// 更新角标参数
class UpdateBadgeParams {
  /// 会话 JID
  final String conversationBareJid;

  /// 操作类型
  final BadgeOperation operation;

  /// 未读数（仅 set 操作时有效）
  final int? count;

  const UpdateBadgeParams({
    required this.conversationBareJid,
    required this.operation,
    this.count,
  });

  /// 工厂构造：增加未读数
  factory UpdateBadgeParams.increment({required String conversationBareJid}) {
    return UpdateBadgeParams(
      conversationBareJid: conversationBareJid,
      operation: BadgeOperation.increment,
    );
  }

  /// 工厂构造：重置未读数
  factory UpdateBadgeParams.reset({required String conversationBareJid}) {
    return UpdateBadgeParams(
      conversationBareJid: conversationBareJid,
      operation: BadgeOperation.reset,
    );
  }

  /// 工厂构造：设置未读数
  factory UpdateBadgeParams.set({
    required String conversationBareJid,
    required int count,
  }) {
    return UpdateBadgeParams(
      conversationBareJid: conversationBareJid,
      operation: BadgeOperation.set,
      count: count,
    );
  }
}

// ===========================================================================
// ToggleNotificationSettingUseCase
// ===========================================================================

/// 切换通知设置 UseCase
///
/// 管理会话的免打扰状态。
///
/// 使用场景：
/// - 用户在会话设置中切换免打扰
/// - 群聊设置页面切换通知
///
/// 示例：
/// ```dart
/// // 开启免打扰
/// await toggleNotificationUseCase.execute(
///   NotificationSettingParams(
///     conversationJid: 'group@conference.example.com',
///     isMuted: true,
///   ),
/// );
/// ```
class ToggleNotificationSettingUseCase
    extends UseCase<NotificationSettingParams, void> {
  final ConversationRepository _repository;

  ToggleNotificationSettingUseCase(this._repository);

  @override
  Future<Result<void>> execute(NotificationSettingParams params) async {
    try {
      await _repository.setMuted(
        params.conversationBareJid,
        params.isMuted,
      );
      return Result.success(null);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 通知设置参数
class NotificationSettingParams {
  /// 会话 JID
  final String conversationBareJid;

  /// 是否免打扰
  final bool isMuted;

  const NotificationSettingParams({
    required this.conversationBareJid,
    required this.isMuted,
  });

  /// 工厂构造：开启免打扰
  factory NotificationSettingParams.mute({
    required String conversationBareJid,
  }) {
    return NotificationSettingParams(
      conversationBareJid: conversationBareJid,
      isMuted: true,
    );
  }

  /// 工厂构造：关闭免打扰
  factory NotificationSettingParams.unmute({
    required String conversationBareJid,
  }) {
    return NotificationSettingParams(
      conversationBareJid: conversationBareJid,
      isMuted: false,
    );
  }
}

// ===========================================================================
// 便捷 UseCase（接受 String 参数）
// ===========================================================================

/// 增加未读数 UseCase（便捷版）
///
/// 直接接受会话 JID，无需构造 Params 对象。
class IncrementBadgeUseCase extends UseCase<String, void> {
  final ConversationRepository _repository;

  IncrementBadgeUseCase(this._repository);

  @override
  Future<Result<void>> execute(String conversationBareJid) async {
    try {
      await _repository.incrementUnreadCount(conversationBareJid);
      return Result.success(null);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 重置未读数 UseCase（便捷版）
///
/// 直接接受会话 JID，无需构造 Params 对象。
class ResetBadgeUseCase extends UseCase<String, void> {
  final ConversationRepository _repository;

  ResetBadgeUseCase(this._repository);

  @override
  Future<Result<void>> execute(String conversationBareJid) async {
    try {
      await _repository.resetUnreadCount(conversationBareJid);
      return Result.success(null);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 开启免打扰 UseCase（便捷版）
class MuteNotificationUseCase extends UseCase<String, void> {
  final ConversationRepository _repository;

  MuteNotificationUseCase(this._repository);

  @override
  Future<Result<void>> execute(String conversationBareJid) async {
    try {
      await _repository.setMuted(conversationBareJid, true);
      return Result.success(null);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 关闭免打扰 UseCase（便捷版）
class UnmuteNotificationUseCase extends UseCase<String, void> {
  final ConversationRepository _repository;

  UnmuteNotificationUseCase(this._repository);

  @override
  Future<Result<void>> execute(String conversationBareJid) async {
    try {
      await _repository.setMuted(conversationBareJid, false);
      return Result.success(null);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

// ===========================================================================
// 本地通知服务接口（待实现）
// ===========================================================================

/// 本地通知服务接口
///
/// Phase 5 预留接口，待后续实现 flutter_local_notifications 集成。
///
/// 实现时需要：
/// 1. 创建 LocalNotificationService 实现类
/// 2. 配置 Android/iOS 通知渠道
/// 3. 处理通知点击事件
abstract class LocalNotificationService {
  /// 显示本地通知
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  });

  /// 取消通知
  Future<void> cancel(int id);

  /// 取消所有通知
  Future<void> cancelAll();

  /// 初始化通知服务
  Future<void> initialize();
}

/// 显示本地通知 UseCase
///
/// Phase 5 预留，待 LocalNotificationService 实现后启用。
///
/// 使用场景：
/// - 收到新消息时显示通知（应用在后台）
/// - 群聊 @ 提醒
/// - 系统公告
class ShowLocalNotificationUseCase
    extends UseCase<ShowNotificationParams, void> {
  final LocalNotificationService? _notificationService;

  ShowLocalNotificationUseCase(this._notificationService);

  @override
  Future<Result<void>> execute(ShowNotificationParams params) async {
    if (_notificationService == null) {
      return Result.failureMessage(
        '本地通知服务未初始化，请先实现 LocalNotificationService',
      );
    }

    try {
      await _notificationService.show(
        id: params.id,
        title: params.title,
        body: params.body,
        payload: params.payload,
      );
      return Result.success(null);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 显示通知参数
class ShowNotificationParams {
  /// 通知 ID（用于更新或取消）
  final int id;

  /// 通知标题
  final String title;

  /// 通知内容
  final String body;

  /// 附加数据（点击通知时传递）
  final String? payload;

  const ShowNotificationParams({
    required this.id,
    required this.title,
    required this.body,
    this.payload,
  });

  /// 从消息创建通知参数
  factory ShowNotificationParams.fromMessage({
    required String senderName,
    required String messageBody,
    required String conversationJid,
  }) {
    return ShowNotificationParams(
      id: conversationJid.hashCode,
      title: senderName,
      body: messageBody,
      payload: conversationJid,
    );
  }
}

// ===========================================================================
// 推送通知处理接口（待实现）
// ===========================================================================

/// 推送通知数据
class PushNotificationData {
  /// 消息类型
  final String type;

  /// 发送者 JID
  final String? senderJid;

  /// 会话 JID
  final String? conversationJid;

  /// 消息内容
  final String? messageBody;

  /// 原始数据
  final Map<String, dynamic> rawData;

  const PushNotificationData({
    required this.type,
    this.senderJid,
    this.conversationJid,
    this.messageBody,
    required this.rawData,
  });

  factory PushNotificationData.fromMap(Map<String, dynamic> data) {
    return PushNotificationData(
      type: data['type'] as String? ?? 'unknown',
      senderJid: data['sender_jid'] as String?,
      conversationJid: data['conversation_jid'] as String?,
      messageBody: data['message'] as String?,
      rawData: data,
    );
  }
}

/// 处理推送通知 UseCase
///
/// Phase 5 预留，待 FCM/APNs 集成后启用。
///
/// 使用场景：
/// - 应用在后台收到推送通知
/// - 用户点击推送通知
/// - 静默推送数据同步
class HandlePushNotificationUseCase
    extends UseCase<PushNotificationData, PushNotificationResult> {
  HandlePushNotificationUseCase();

  @override
  Future<Result<PushNotificationResult>> execute(
    PushNotificationData params,
  ) async {
    // Phase 5 预留实现
    // 待 FCM 集成后实现以下逻辑：
    // 1. 解析推送数据
    // 2. 根据类型执行对应操作（跳转会话、同步消息等）
    // 3. 返回处理结果

    return Result.failureMessage('推送通知服务未实现，请先集成 FCM/APNs');
  }
}

/// 推送通知处理结果
class PushNotificationResult {
  /// 是否成功处理
  final bool handled;

  /// 需要跳转的目标（如会话 JID）
  final String? navigationTarget;

  /// 处理消息
  final String? message;

  const PushNotificationResult({
    required this.handled,
    this.navigationTarget,
    this.message,
  });
}
