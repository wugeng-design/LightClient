/// IM 会话上下文 Provider
///
/// 职责：
/// - 存储 IM 模块所需的用户上下文信息
/// - 由 Auth 模块主动注入，IM 模块被动使用
/// - 解耦 IM 对 Auth Provider 的依赖
///
/// 设计原则：
/// - Auth 是主动方：登录/登出/切换时主动调用 initialize/cleanup
/// - IM 是被动方：只读取 session 信息，不监听 Auth 状态
/// - 单向依赖：Auth → IM，IM 不依赖 Auth Provider
///
/// 使用方式：
/// ```dart
/// // Auth 登录成功后
/// ref.read(imSessionProvider.notifier).initialize(
///   userId: user.id,
///   userBareJid: user.bareJid!,
/// );
///
/// // Auth 登出时
/// ref.read(imSessionProvider.notifier).cleanup();
///
/// // IM 模块使用
/// final session = ref.watch(imSessionProvider);
/// if (session != null) {
///   final myJid = session.userBareJid;
/// }
/// ```
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/im_logger.dart';

// =============================================================================
// 状态定义
// =============================================================================

/// IM 会话状态
///
/// 由 Auth 注入，包含 IM 模块所需的用户上下文信息
class ImSession {
  /// 业务用户 ID
  ///
  /// 用于：
  /// - 数据库隔离（每个用户独立数据库）
  /// - 群成员中识别"自己"
  final int userId;

  /// 用户的 XMPP bareJid
  ///
  /// 用于：
  /// - XMPP 连接时的用户名
  /// - 消息发送者识别
  final String userBareJid;

  /// 会话初始化时间
  final DateTime initializedAt;

  const ImSession({
    required this.userId,
    required this.userBareJid,
    required this.initializedAt,
  });

  /// 是否已初始化（有效会话）
  bool get isValid => userId > 0 && userBareJid.isNotEmpty;

  @override
  String toString() =>
      'ImSession(userId: $userId, userBareJid: $userBareJid)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ImSession &&
          runtimeType == other.runtimeType &&
          userId == other.userId &&
          userBareJid == other.userBareJid;

  @override
  int get hashCode => userId.hashCode ^ userBareJid.hashCode;
}

// =============================================================================
// Provider 定义
// =============================================================================

/// IM 会话 Provider
///
/// - null 表示未初始化（用户未登录或已登出）
/// - 非 null 表示已初始化（用户已登录）
final imSessionProvider =
    StateNotifierProvider<ImSessionNotifier, ImSession?>((ref) {
  return ImSessionNotifier();
});

// =============================================================================
// Notifier 实现
// =============================================================================

/// IM 会话 Notifier
class ImSessionNotifier extends StateNotifier<ImSession?> {
  ImSessionNotifier() : super(null);

  /// 初始化 IM 会话
  ///
  /// 由 Auth 登录成功后调用
  ///
  /// [userId] 业务用户 ID
  /// [userBareJid] 用户的 XMPP bareJid
  void initialize({
    required int userId,
    required String userBareJid,
  }) {
    // 检查是否是同一用户（避免重复初始化）
    if (state != null &&
        state!.userId == userId &&
        state!.userBareJid == userBareJid) {
      imLog('ImSession 已初始化，跳过重复初始化', tag: 'ImSession');
      return;
    }

    // 如果是不同用户，先清理旧会话
    if (state != null && state!.userId != userId) {
      imLog(
        'ImSession 用户切换: ${state!.userId} → $userId',
        tag: 'ImSession',
      );
    }

    state = ImSession(
      userId: userId,
      userBareJid: userBareJid,
      initializedAt: DateTime.now(),
    );

    imLog(
      'ImSession 已初始化: userId=$userId, bareJid=$userBareJid',
      tag: 'ImSession',
    );
  }

  /// 清理 IM 会话
  ///
  /// 由 Auth 登出时调用
  void cleanup() {
    if (state == null) {
      imLog('ImSession 已清理，跳过重复清理', tag: 'ImSession');
      return;
    }

    imLog('ImSession 已清理: userId=${state!.userId}', tag: 'ImSession');
    state = null;
  }

  /// 检查会话是否已初始化
  bool get isInitialized => state != null && state!.isValid;

  /// 获取当前用户 ID（未初始化返回 null）
  int? get userId => state?.userId;

  /// 获取当前用户 bareJid（未初始化返回 null）
  String? get userBareJid => state?.userBareJid;
}

// =============================================================================
// 便捷 Provider
// =============================================================================

/// 当前 IM 用户 ID Provider
///
/// 返回当前用户 ID，未初始化时返回 0
/// 用于需要 userId 但不需要完整 session 的场景
final imUserIdProvider = Provider<int>((ref) {
  final session = ref.watch(imSessionProvider);
  return session?.userId ?? 0;
});

/// 当前 IM 用户 bareJid Provider
///
/// 返回当前用户 bareJid，未初始化时返回空字符串
/// 用于需要 bareJid 但不需要完整 session 的场景
final imUserBareJidProvider = Provider<String>((ref) {
  final session = ref.watch(imSessionProvider);
  return session?.userBareJid ?? '';
});

/// IM 会话是否已初始化 Provider
///
/// 用于 UI 层判断是否显示 IM 相关功能
final isImSessionInitializedProvider = Provider<bool>((ref) {
  final session = ref.watch(imSessionProvider);
  return session != null && session.isValid;
});

/// 缓存上次使用的 IM Token（用于手动重试）
///
/// 在以下场景更新：
/// - Auth 登录后获取 IM Token 时
/// - Debug 页面手动获取 Token 时
///
/// 用于：
/// - 会话列表顶部连接 Banner 的密码自动填充
/// - Debug 连接表单的密码自动填充
final lastUsedImTokenProvider = StateProvider<String?>((ref) => null);
