/// UseCase 基类定义
///
/// 所有 IM 模块的 UseCase 都应继承此抽象类。
/// UseCase 封装单一业务操作，返回 [Result] 类型。
///
/// 使用示例:
/// ```dart
/// class PinConversationUseCase extends UseCase<PinConversationParams, void> {
///   PinConversationUseCase(this._repository);
///   final ConversationRepository _repository;
///
///   @override
///   Future<Result<void>> execute(PinConversationParams params) async {
///     return runCatching(() async {
///       await _repository.pinConversation(params.roomBareJid);
///     });
///   }
/// }
/// ```
library;

import 'result.dart';

/// UseCase 抽象基类
///
/// [Params] - 输入参数类型
/// [T] - 输出数据类型
abstract class UseCase<Params, T> {
  /// 执行用例
  ///
  /// 返回 [Result<T>]，调用方必须处理成功和失败两种情况
  Future<Result<T>> execute(Params params);
}

/// 无参数 UseCase 的参数占位符
///
/// 用于不需要输入参数的 UseCase:
/// ```dart
/// class GetConnectionStatusUseCase extends UseCase<NoParams, ConnectionStatus> {
///   @override
///   Future<Result<ConnectionStatus>> execute(NoParams params) async { ... }
/// }
///
/// // 调用
/// final result = await useCase.execute(const NoParams());
/// ```
class NoParams {
  const NoParams();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is NoParams;

  @override
  int get hashCode => 0;

  @override
  String toString() => 'NoParams()';
}

/// Stream UseCase 抽象基类
///
/// 用于需要返回数据流的场景（如实时监听）
///
/// [Params] - 输入参数类型
/// [T] - 输出数据类型
abstract class StreamUseCase<Params, T> {
  /// 执行用例，返回数据流
  ///
  /// 注意：流中的每个事件都是 [Result<T>]，可能成功也可能失败
  Stream<Result<T>> execute(Params params);
}

/// 同步 UseCase 抽象基类
///
/// 用于不需要异步操作的场景（如纯计算、验证）
///
/// [Params] - 输入参数类型
/// [T] - 输出数据类型
abstract class SyncUseCase<Params, T> {
  /// 执行用例（同步）
  Result<T> execute(Params params);
}

/// UseCase 扩展 - 提供便捷方法
extension UseCaseExtension<Params, T> on UseCase<Params, T> {
  /// 执行并在成功时调用回调
  Future<Result<T>> executeAndThen(
    Params params,
    void Function(T data) onSuccess,
  ) async {
    final result = await execute(params);
    result.onSuccess(onSuccess);
    return result;
  }

  /// 执行并转换结果
  Future<Result<R>> executeAndMap<R>(
    Params params,
    R Function(T data) transform,
  ) async {
    final result = await execute(params);
    return result.map(transform);
  }
}

/// 参数基类 - 可选，用于需要验证的参数
///
/// 使用示例:
/// ```dart
/// class PinConversationParams extends ValidatableParams {
///   PinConversationParams({required this.roomBareJid});
///   final String roomBareJid;
///
///   @override
///   Result<void> validate() {
///     if (roomBareJid.isEmpty) {
///       return Result.failureMessage('roomBareJid cannot be empty');
///     }
///     return Result.success(null);
///   }
/// }
/// ```
abstract class ValidatableParams {
  /// 验证参数
  ///
  /// 返回 [Result.success] 表示验证通过
  /// 返回 [Result.failure] 表示验证失败
  Result<void> validate();
}

/// 带验证的 UseCase 基类
///
/// 自动在执行前验证参数
abstract class ValidatedUseCase<Params extends ValidatableParams, T>
    extends UseCase<Params, T> {
  @override
  Future<Result<T>> execute(Params params) async {
    // 先验证参数
    final validation = params.validate();
    if (validation.isFailure) {
      return Result.failure(validation.failureOrNull!);
    }
    // 验证通过，执行业务逻辑
    return executeValidated(params);
  }

  /// 执行已验证的业务逻辑
  ///
  /// 子类实现此方法，参数已通过验证
  Future<Result<T>> executeValidated(Params params);
}
