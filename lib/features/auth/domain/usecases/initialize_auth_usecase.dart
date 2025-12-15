/// 认证初始化用例 (Initialize Auth Use Case)
///
/// 在Clean Architecture中的作用：
/// - 这是Domain层的业务逻辑，封装了应用启动时的认证检查流程
/// - 作为业务规则的具体实现，独立于UI和外部依赖
/// - 协调Repository进行数据操作，处理业务逻辑验证
///
/// 功能职责：
/// - 处理应用启动时的认证检查
/// - 验证本地Token的有效性
/// - 协调Token刷新流程
/// - 处理认证异常和错误情况
/// - 管理认证状态的初始化

import '../entities/auth_session.dart';
import '../repositories/auth_repository.dart';
import '../../../../core/core.dart';

class InitializeAuthUseCase {
  final AuthRepository _authRepository;

  InitializeAuthUseCase({required AuthRepository authRepository}) : _authRepository = authRepository;

  /// 执行认证初始化
  Future<AuthSession?> execute() async {
    try {
      Logger.info('🔍 InitializeAuthUseCase: 开始认证初始化...');

      // 获取当前会话
      final currentSession = await _authRepository.getCurrentSession();

      if (currentSession == null) {
        Logger.info('❌ InitializeAuthUseCase: 未找到有效会话');
        return null;
      }

      // 检查会话是否有效
      if (!currentSession.isValid) {
        Logger.info('❌ InitializeAuthUseCase: 会话已过期');

        // 尝试使用RefreshToken刷新
        if (currentSession.refreshToken.isNotEmpty) {
          try {
            final newSession = await _authRepository.refreshToken(currentSession.refreshToken);
            Logger.info('✅ InitializeAuthUseCase: Token刷新成功');
            return newSession;
          } catch (e) {
            Logger.warning('❌ InitializeAuthUseCase: Token刷新失败', error: e);
            await _authRepository.clearSession();
            return null;
          }
        } else {
          Logger.info('❌ InitializeAuthUseCase: 没有RefreshToken');
          await _authRepository.clearSession();
          return null;
        }
      }

      Logger.info('✅ InitializeAuthUseCase: 认证初始化成功');
      return currentSession;
    } catch (e) {
      Logger.error('💥 InitializeAuthUseCase: 认证初始化失败', error: e);
      return null;
    }
  }
}
