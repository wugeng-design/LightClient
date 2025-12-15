import '../../domain/entities/user.dart';
import '../../domain/repositories/user_repository.dart';
import '../datasources/user_remote_datasource.dart';

/// UserRepository 实现
///
/// - 当前用户: 通过 fetchCurrentUser 从 API 获取最新信息
/// - 其他用户: 通过 batchGetUsers 调用 API
class UserRepositoryImpl implements UserRepository {
  UserRepositoryImpl(this._remoteDatasource);

  final UserRemoteDatasource _remoteDatasource;

  @override
  Future<User> fetchCurrentUser() async {
    final dto = await _remoteDatasource.getCurrentUser();
    return dto.toEntity();
  }

  @override
  Future<User> getUserById(int userId) async {
    final dto = await _remoteDatasource.getUserById(userId);
    return dto.toEntity();
  }

  @override
  Future<List<User>> batchGetUsers(List<int> userIds) async {
    final dtos = await _remoteDatasource.batchGetUsers(userIds);
    return dtos.map((dto) => dto.toEntity()).toList();
  }

  @override
  Future<User> updateCurrentUser({
    String? nickname,
    String? avatar,
  }) async {
    final dto = await _remoteDatasource.updateCurrentUser(
      nickname: nickname,
      avatar: avatar,
    );
    return dto.toEntity();
  }
}
