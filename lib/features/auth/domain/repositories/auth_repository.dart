/// 认证仓库接口 (Auth Repository Interface)
///
/// 在Clean Architecture中的作用：
/// - 这是Domain层与Data层之间的抽象边界
/// - 定义了认证相关的数据访问契约，不依赖具体实现
/// - 使Domain层与外部数据源解耦，支持依赖倒置
/// - 为Use Case提供统一的数据访问接口
///
/// 功能职责：
/// - 定义认证相关的数据访问接口
/// - 抽象数据源的具体实现（API、本地存储、Mock等）
/// - 提供统一的认证数据访问方式
/// - 支持多种数据源的无缝切换
///
/// 设计模式：
/// - Repository模式：封装数据访问逻辑
/// - 依赖倒置：Domain层定义接口，Data层实现接口
/// - 单一职责：只负责认证相关的数据操作

import '../../../../shared/domain/entities/auth_result.dart';
import '../entities/auth_session.dart';

/// 认证仓库接口
abstract class AuthRepository {
  /// 用户登录
  ///
  /// [email] 用户邮箱
  /// [password] 用户密码
  ///
  /// 返回认证会话，包含用户信息和令牌
  Future<AuthSession> login(String email, String password);

  /// 用户登出
  Future<void> logout();

  /// 修改密码
  ///
  /// [oldPassword] 旧密码
  /// [newPassword] 新密码
  Future<void> changePassword(String oldPassword, String newPassword);

  /// 刷新认证令牌
  ///
  /// [refreshToken] 刷新令牌
  ///
  /// 返回新的认证会话
  Future<AuthSession> refreshToken(String refreshToken);

  /// 检查用户是否已登录
  Future<bool> isLoggedIn();

  /// 获取当前认证会话
  ///
  /// 返回当前认证会话，如果未登录则返回null
  Future<AuthSession?> getCurrentSession();

  /// 清除所有认证信息
  Future<void> clearAuthData();

  /// 清除认证会话
  Future<void> clearSession();

  /// 发送邮箱验证码
  ///
  /// [email] 用户邮箱
  ///
  /// 返回发送结果，包含脱敏后的邮箱和有效期
  Future<VerificationCodeResult> sendVerificationCode(String email);

  /// 重置密码
  ///
  /// [email] 用户邮箱
  /// [verificationCode] 邮箱验证码
  /// [newPassword] 新密码
  Future<void> resetPassword(String email, String verificationCode, String newPassword);

  /// 删除账号
  ///
  /// 永久删除用户账号及所有关联数据
  /// 此操作不可撤销
  Future<void> deleteAccount();
}
