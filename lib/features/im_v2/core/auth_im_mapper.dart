/// Auth → IM 账号映射器
///
/// 职责：
/// - 将业务系统用户映射到 IM 账号
/// - 后续打通后从后端获取映射关系
///
/// 当前状态：
/// - 业务系统 (teacher1) 和 IM 系统 (user1) 独立
/// - 暂时使用本地映射或手动输入
/// - 后续会通过 API 获取关联的 IM 账号
///
/// 使用方式：
/// ```dart
/// final mapper = ref.watch(authImMapperProvider);
/// final imCredentials = await mapper.getImCredentials(userId);
/// ```
library;

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'im_logger.dart';
import '../../../shared/domain/entities/user.dart';
import 'im_config.dart';

/// IM 凭证
class ImCredentials {
  final String bareJid;
  final String? password;
  final bool isAutoMapped;

  const ImCredentials({
    required this.bareJid,
    this.password,
    this.isAutoMapped = false,
  });

  @override
  String toString() => 'ImCredentials(bareJid: $bareJid, isAutoMapped: $isAutoMapped)';
}

/// Auth → IM 账号映射器
///
/// 当前实现：
/// - Debug 模式：从 ImConfig.debugCredentials 查找
/// - 生产模式：返回 null，需要用户手动登录 IM
///
/// 后续实现：
/// - 通过 API 查询业务用户关联的 IM 账号
/// - 支持自动登录 IM
class AuthImMapper {
  final ImConfig _config;

  AuthImMapper({required ImConfig config}) : _config = config;

  /// 根据业务系统用户获取 IM 凭证
  ///
  /// [user] 业务系统用户
  /// 返回 IM 凭证，如果无法映射则返回 null
  ///
  /// TODO: 后续从后端 API 获取映射关系
  /// API: GET /api/im/credentials?userId={userId}
  /// Response: { jid: "user1@domain", password: "..." }
  Future<ImCredentials?> getImCredentials(User? user) async {
    if (user == null) return null;

    // TODO: Phase N - 调用后端 API 获取映射关系
    // try {
    //   final response = await _api.getImCredentials(user.id);
    //   return ImCredentials(
    //     jid: response.jid,
    //     password: response.password,
    //     isAutoMapped: true,
    //   );
    // } catch (e) {
    //   debugPrint('❌ AuthImMapper: 获取 IM 凭证失败 - $e');
    // }

    // 当前：Debug 模式使用本地映射
    if (!kReleaseMode) {
      return _getDebugCredentials(user);
    }

    // 生产模式：暂无映射，需手动登录 IM
    return null;
  }

  /// Debug 模式：尝试从 debugCredentials 获取
  ImCredentials? _getDebugCredentials(User user) {
    // 策略 1：尝试用 email 前缀查找（去掉 @domain）
    final emailPrefix = JidHelper.getJidLocalpart(user.email) ?? user.email;
    if (_config.debugCredentials.containsKey(emailPrefix)) {
      final password = _config.debugCredentials[emailPrefix]!;
      final userBareJid = _config.buildJid(emailPrefix);
      imLog('Debug 映射 (by email) - $emailPrefix → $userBareJid', tag: 'AuthMapper');
      return ImCredentials(
        bareJid: userBareJid,
        password: password,
        isAutoMapped: true,
      );
    }

    // 策略 2：尝试用 user_id 格式查找 (user1, user2...)
    final userIdKey = 'user${user.id}';
    if (_config.debugCredentials.containsKey(userIdKey)) {
      final password = _config.debugCredentials[userIdKey]!;
      final userBareJid = _config.buildJid(userIdKey);
      imLog('Debug 映射 (by id) - $userIdKey → $userBareJid', tag: 'AuthMapper');
      return ImCredentials(
        bareJid: userBareJid,
        password: password,
        isAutoMapped: true,
      );
    }

    imLogWarn('无法为用户 ${user.id} (${user.email}) 找到 IM 凭证', tag: 'AuthMapper');
    return null;
  }

  /// 根据业务用户 ID 构建 JID
  ///
  /// 当前：简单拼接 userId@domain
  /// 后续：可能需要从后端获取真实 JID
  String buildJidFromUserId(int userId) {
    // TODO: 后续可能需要更复杂的映射逻辑
    return _config.buildJid('user$userId');
  }

  /// 检查是否可以自动映射
  ///
  /// 用于 UI 判断是否显示 IM 登录入口
  bool canAutoMap(User? user) {
    if (user == null) return false;

    if (!kReleaseMode) {
      // 尝试 email 前缀
      final emailPrefix = JidHelper.getJidLocalpart(user.email) ?? user.email;
      if (_config.debugCredentials.containsKey(emailPrefix)) {
        return true;
      }
      // 尝试 user_id 格式
      final userIdKey = 'user${user.id}';
      if (_config.debugCredentials.containsKey(userIdKey)) {
        return true;
      }
    }

    // TODO: 后续检查后端是否有映射关系
    return false;
  }
}

/// AuthImMapper Provider
final authImMapperProvider = Provider<AuthImMapper>((ref) {
  final config = ref.watch(imConfigProvider);
  return AuthImMapper(config: config);
});

// ===========================================================================
// 后续打通时启用
// ===========================================================================
//
// /// 当前用户的 IM 凭证 Provider
// ///
// /// 自动监听 AuthState 变化，尝试获取 IM 凭证
// /// 返回 null 表示需要手动登录 IM
// final currentUserImCredentialsProvider = FutureProvider<ImCredentials?>((ref) async {
//   final authState = ref.watch(authProvider);  // 需要导入 auth_provider
//   final mapper = ref.watch(authImMapperProvider);
//   return mapper.getImCredentials(authState.user);
// });
