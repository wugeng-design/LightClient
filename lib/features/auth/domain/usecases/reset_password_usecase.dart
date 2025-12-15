/// 重置密码用例 (Reset Password Use Case)
///
/// 功能职责：
/// - 处理重置密码的业务逻辑
/// - 验证输入参数
/// - 协调Repository重置密码
/// - 处理密码重置异常

import '../repositories/auth_repository.dart';
import '../../../../core/core.dart';

class ResetPasswordUseCase {
  final AuthRepository _authRepository;

  ResetPasswordUseCase({required AuthRepository authRepository})
      : _authRepository = authRepository;

  /// 执行重置密码
  ///
  /// [email] 用户邮箱
  /// [verificationCode] 邮箱验证码
  /// [newPassword] 新密码
  ///
  /// 返回重置结果
  Future<void> execute(String email, String verificationCode, String newPassword) async {
    try {
      Logger.info('🔐 ResetPasswordUseCase: 开始重置密码');
      
      // 验证输入参数
      _validateInput(email, verificationCode, newPassword);
      
      await _authRepository.resetPassword(email, verificationCode, newPassword);
      Logger.info('✅ ResetPasswordUseCase: 密码重置成功');
    } catch (e) {
      Logger.error('❌ ResetPasswordUseCase: 密码重置失败', error: e);
      rethrow;
    }
  }

  /// 验证输入参数
  void _validateInput(String email, String verificationCode, String newPassword) {
    if (email.isEmpty) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '邮箱不能为空',
      );
    }

    if (verificationCode.isEmpty) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '验证码不能为空',
      );
    }

    if (newPassword.isEmpty) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '新密码不能为空',
      );
    }

    if (!_isValidEmail(email)) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '邮箱格式不正确',
      );
    }

    // 密码要求：8-20个字符，必须包含字母和数字
    if (newPassword.length < 8 || newPassword.length > 20) {
      throw AppError.fromCode(
        BusinessErrorCodes.authPasswordWeak,
        customMessage: '密码长度必须在8-20个字符之间',
      );
    }

    if (!_hasLetterAndDigit(newPassword)) {
      throw AppError.fromCode(
        BusinessErrorCodes.authPasswordWeak,
        customMessage: '密码必须包含字母和数字',
      );
    }
  }

  /// 验证邮箱格式
  bool _isValidEmail(String email) {
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    return emailRegex.hasMatch(email);
  }

  /// 检查密码是否包含字母和数字
  bool _hasLetterAndDigit(String password) {
    final hasLetter = RegExp(r'[a-zA-Z]').hasMatch(password);
    final hasDigit = RegExp(r'[0-9]').hasMatch(password);
    return hasLetter && hasDigit;
  }
}

