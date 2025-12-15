/// Token刷新用例 (Refresh Token Use Case)
///
/// 在Clean Architecture中的作用：
/// - 这是Domain层的业务逻辑，封装了Token刷新的完整业务流程
/// - 作为业务规则的具体实现，独立于UI和外部依赖
/// - 协调Repository进行数据操作，处理业务逻辑验证
///
/// 功能职责：
/// - 处理Token刷新业务逻辑
/// - 验证RefreshToken的有效性
/// - 协调Token刷新流程和状态管理
/// - 处理刷新异常和错误情况
/// - 管理刷新后的用户会话

import '../entities/auth_session.dart';
import '../repositories/auth_repository.dart';
import '../../../../core/core.dart';

class RefreshTokenUseCase {
  final AuthRepository _authRepository;

  RefreshTokenUseCase({required AuthRepository authRepository}) : _authRepository = authRepository;

  /// 执行Token刷新
  Future<AuthSession> execute(String refreshToken) async {
    try {
      Logger.info('🔄 RefreshTokenUseCase: 开始刷新Token');

      // 业务逻辑验证
      if (refreshToken.isEmpty) {
        throw AppError(code: 10001, message: 'RefreshToken不能为空');
      }

      // 调用Repository刷新Token
      final newSession = await _authRepository.refreshToken(refreshToken);

      Logger.info('✅ RefreshTokenUseCase: Token刷新成功');
      return newSession;
    } catch (e) {
      Logger.error('❌ RefreshTokenUseCase: Token刷新失败', error: e);
      rethrow;
    }
  }
}
