import '../repositories/auth_repository.dart';

/// 删除账号用例
///
/// 负责处理账号删除的业务逻辑
/// 该操作是不可逆的，会永久删除用户所有数据
class DeleteAccountUseCase {
  DeleteAccountUseCase({required AuthRepository authRepository})
      : _authRepository = authRepository;

  final AuthRepository _authRepository;

  /// 执行账号删除
  ///
  /// 注意：此操作不可撤销
  /// - 删除服务器端用户数据
  /// - 清除本地认证信息
  /// - 清除本地缓存数据
  Future<void> execute() async {
    await _authRepository.deleteAccount();
  }
}
