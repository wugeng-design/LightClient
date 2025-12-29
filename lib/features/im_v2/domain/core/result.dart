/// Result<T> - 统一的操作结果类型
///
/// 用于 UseCase 层返回操作结果，替代直接抛出异常。
/// 强制调用方处理成功和失败两种情况。
///
/// 使用示例:
/// ```dart
/// final result = await useCase.execute(params);
/// result.fold(
///   onSuccess: (data) => print('成功: $data'),
///   onFailure: (error) => print('失败: ${error.message}'),
/// );
/// ```
library;

/// 操作失败的错误信息
class Failure {
  const Failure({
    required this.message,
    this.code,
    this.exception,
    this.stackTrace,
  });

  /// 创建一个通用错误
  factory Failure.generic(String message) => Failure(message: message);

  /// 从异常创建
  factory Failure.fromException(Object exception, [StackTrace? stackTrace]) {
    return Failure(
      message: exception.toString(),
      exception: exception,
      stackTrace: stackTrace,
    );
  }

  /// 人类可读的错误消息
  final String message;

  /// 可选的错误码（用于 i18n 或特定错误处理）
  final String? code;

  /// 原始异常（如果有）
  final Object? exception;

  /// 堆栈跟踪（用于调试）
  final StackTrace? stackTrace;

  @override
  String toString() => 'Failure(message: $message, code: $code)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Failure &&
          runtimeType == other.runtimeType &&
          message == other.message &&
          code == other.code;

  @override
  int get hashCode => message.hashCode ^ code.hashCode;
}

/// 操作结果类型 - Success 或 Failure
sealed class Result<T> {
  const Result._();

  /// 创建成功结果
  const factory Result.success(T data) = Success<T>;

  /// 创建失败结果
  const factory Result.failure(Failure failure) = Failure$<T>;

  /// 快捷方式：从消息创建失败结果
  factory Result.failureMessage(String message) =>
      Result.failure(Failure.generic(message));

  /// 快捷方式：从异常创建失败结果
  factory Result.failureException(Object exception, [StackTrace? stackTrace]) =>
      Result.failure(Failure.fromException(exception, stackTrace));

  /// 是否成功
  bool get isSuccess;

  /// 是否失败
  bool get isFailure;

  /// 获取成功数据（如果是 Success）
  T? get dataOrNull;

  /// 获取失败信息（如果是 Failure）
  Failure? get failureOrNull;

  /// 模式匹配 - 强制处理两种情况
  R fold<R>({
    required R Function(T data) onSuccess,
    required R Function(Failure failure) onFailure,
  });

  /// 转换成功数据
  Result<R> map<R>(R Function(T data) transform);

  /// 转换失败信息
  Result<T> mapFailure(Failure Function(Failure failure) transform);

  /// 链式操作 - 成功时执行另一个可能失败的操作
  Result<R> flatMap<R>(Result<R> Function(T data) transform);

  /// 获取数据，失败时返回默认值
  T getOrElse(T defaultValue);

  /// 获取数据，失败时通过函数计算默认值
  T getOrElseCompute(T Function(Failure failure) compute);

  /// 成功时执行副作用
  Result<T> onSuccess(void Function(T data) action);

  /// 失败时执行副作用
  Result<T> onFailure(void Function(Failure failure) action);
}

/// 成功结果
final class Success<T> extends Result<T> {
  const Success(this.data) : super._();

  /// 成功返回的数据
  final T data;

  @override
  bool get isSuccess => true;

  @override
  bool get isFailure => false;

  @override
  T? get dataOrNull => data;

  @override
  Failure? get failureOrNull => null;

  @override
  R fold<R>({
    required R Function(T data) onSuccess,
    required R Function(Failure failure) onFailure,
  }) =>
      onSuccess(data);

  @override
  Result<R> map<R>(R Function(T data) transform) =>
      Result.success(transform(data));

  @override
  Result<T> mapFailure(Failure Function(Failure failure) transform) => this;

  @override
  Result<R> flatMap<R>(Result<R> Function(T data) transform) => transform(data);

  @override
  T getOrElse(T defaultValue) => data;

  @override
  T getOrElseCompute(T Function(Failure failure) compute) => data;

  @override
  Result<T> onSuccess(void Function(T data) action) {
    action(data);
    return this;
  }

  @override
  Result<T> onFailure(void Function(Failure failure) action) => this;

  @override
  String toString() => 'Success($data)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Success<T> &&
          runtimeType == other.runtimeType &&
          data == other.data;

  @override
  int get hashCode => data.hashCode;
}

/// 失败结果
///
/// 注意：类名使用 `Failure$` 避免与 [Failure] 类冲突
final class Failure$<T> extends Result<T> {
  const Failure$(this.failure) : super._();

  /// 失败信息
  final Failure failure;

  @override
  bool get isSuccess => false;

  @override
  bool get isFailure => true;

  @override
  T? get dataOrNull => null;

  @override
  Failure? get failureOrNull => failure;

  @override
  R fold<R>({
    required R Function(T data) onSuccess,
    required R Function(Failure failure) onFailure,
  }) =>
      onFailure(failure);

  @override
  Result<R> map<R>(R Function(T data) transform) => Failure$<R>(failure);

  @override
  Result<T> mapFailure(Failure Function(Failure failure) transform) =>
      Failure$(transform(failure));

  @override
  Result<R> flatMap<R>(Result<R> Function(T data) transform) =>
      Failure$<R>(failure);

  @override
  T getOrElse(T defaultValue) => defaultValue;

  @override
  T getOrElseCompute(T Function(Failure failure) compute) => compute(failure);

  @override
  Result<T> onSuccess(void Function(T data) action) => this;

  @override
  Result<T> onFailure(void Function(Failure failure) action) {
    action(failure);
    return this;
  }

  @override
  String toString() => 'Failure($failure)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Failure$<T> &&
          runtimeType == other.runtimeType &&
          failure == other.failure;

  @override
  int get hashCode => failure.hashCode;
}

/// Result 扩展方法 - 用于 Future<Result<T>>
extension FutureResultExtension<T> on Future<Result<T>> {
  /// 异步 fold
  Future<R> foldAsync<R>({
    required R Function(T data) onSuccess,
    required R Function(Failure failure) onFailure,
  }) async {
    final result = await this;
    return result.fold(onSuccess: onSuccess, onFailure: onFailure);
  }

  /// 异步 map
  Future<Result<R>> mapAsync<R>(R Function(T data) transform) async {
    final result = await this;
    return result.map(transform);
  }

  /// 异步 flatMap
  Future<Result<R>> flatMapAsync<R>(
    Future<Result<R>> Function(T data) transform,
  ) async {
    final result = await this;
    return result.fold(
      onSuccess: (data) => transform(data),
      onFailure: (failure) => Future.value(Result.failure(failure)),
    );
  }
}

/// 用于捕获异常并转换为 Result 的辅助函数
Future<Result<T>> runCatching<T>(Future<T> Function() block) async {
  try {
    final data = await block();
    return Result.success(data);
  } catch (e, stackTrace) {
    return Result.failureException(e, stackTrace);
  }
}

/// 同步版本的 runCatching
Result<T> runCatchingSync<T>(T Function() block) {
  try {
    final data = block();
    return Result.success(data);
  } catch (e, stackTrace) {
    return Result.failureException(e, stackTrace);
  }
}
