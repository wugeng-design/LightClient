import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:flutter_test/flutter_test.dart';

// Test implementations
class TestParams {
  const TestParams(this.value);
  final int value;
}

class TestUseCase extends UseCase<TestParams, String> {
  TestUseCase({this.shouldFail = false});
  final bool shouldFail;

  @override
  Future<Result<String>> execute(TestParams params) async {
    if (shouldFail) {
      return Result.failureMessage('Test failure');
    }
    return Result.success('Result: ${params.value}');
  }
}

class TestNoParamsUseCase extends UseCase<NoParams, int> {
  @override
  Future<Result<int>> execute(NoParams params) async {
    return Result.success(42);
  }
}

class TestStreamUseCase extends StreamUseCase<TestParams, int> {
  @override
  Stream<Result<int>> execute(TestParams params) async* {
    for (var i = 0; i < params.value; i++) {
      yield Result.success(i);
    }
  }
}

class TestSyncUseCase extends SyncUseCase<TestParams, int> {
  @override
  Result<int> execute(TestParams params) {
    return Result.success(params.value * 2);
  }
}

class TestValidatableParams extends ValidatableParams {
  TestValidatableParams({required this.value});
  final int value;

  @override
  Result<void> validate() {
    if (value < 0) {
      return Result.failureMessage('Value must be non-negative');
    }
    return Result.success(null);
  }
}

class TestValidatedUseCase
    extends ValidatedUseCase<TestValidatableParams, String> {
  @override
  Future<Result<String>> executeValidated(TestValidatableParams params) async {
    return Result.success('Valid: ${params.value}');
  }
}

void main() {
  group('UseCase', () {
    test('execute returns success result', () async {
      final useCase = TestUseCase();
      final result = await useCase.execute(const TestParams(10));

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, 'Result: 10');
    });

    test('execute returns failure result', () async {
      final useCase = TestUseCase(shouldFail: true);
      final result = await useCase.execute(const TestParams(10));

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, 'Test failure');
    });
  });

  group('NoParams', () {
    test('works with UseCase', () async {
      final useCase = TestNoParamsUseCase();
      final result = await useCase.execute(const NoParams());

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, 42);
    });

    test('equality works', () {
      const params1 = NoParams();
      const params2 = NoParams();

      expect(params1, equals(params2));
      expect(params1.hashCode, equals(params2.hashCode));
    });

    test('toString returns readable format', () {
      const params = NoParams();

      expect(params.toString(), 'NoParams()');
    });
  });

  group('StreamUseCase', () {
    test('execute returns stream of results', () async {
      final useCase = TestStreamUseCase();
      final results = await useCase.execute(const TestParams(3)).toList();

      expect(results.length, 3);
      expect(results[0].dataOrNull, 0);
      expect(results[1].dataOrNull, 1);
      expect(results[2].dataOrNull, 2);
    });

    test('empty params returns empty stream', () async {
      final useCase = TestStreamUseCase();
      final results = await useCase.execute(const TestParams(0)).toList();

      expect(results, isEmpty);
    });
  });

  group('SyncUseCase', () {
    test('execute returns result synchronously', () {
      final useCase = TestSyncUseCase();
      final result = useCase.execute(const TestParams(5));

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, 10);
    });
  });

  group('UseCaseExtension', () {
    test('executeAndThen calls onSuccess', () async {
      final useCase = TestUseCase();
      String? capturedData;

      await useCase.executeAndThen(
        const TestParams(10),
        (data) => capturedData = data,
      );

      expect(capturedData, 'Result: 10');
    });

    test('executeAndThen does not call onSuccess on failure', () async {
      final useCase = TestUseCase(shouldFail: true);
      var called = false;

      await useCase.executeAndThen(
        const TestParams(10),
        (data) => called = true,
      );

      expect(called, isFalse);
    });

    test('executeAndMap transforms result', () async {
      final useCase = TestUseCase();

      final result = await useCase.executeAndMap(
        const TestParams(10),
        (data) => data.length,
      );

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, 10); // 'Result: 10'.length
    });
  });

  group('ValidatableParams', () {
    test('validate returns success for valid params', () {
      final params = TestValidatableParams(value: 10);
      final result = params.validate();

      expect(result.isSuccess, isTrue);
    });

    test('validate returns failure for invalid params', () {
      final params = TestValidatableParams(value: -1);
      final result = params.validate();

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, 'Value must be non-negative');
    });
  });

  group('ValidatedUseCase', () {
    test('executes when validation passes', () async {
      final useCase = TestValidatedUseCase();
      final result = await useCase.execute(TestValidatableParams(value: 10));

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, 'Valid: 10');
    });

    test('returns failure when validation fails', () async {
      final useCase = TestValidatedUseCase();
      final result = await useCase.execute(TestValidatableParams(value: -1));

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, 'Value must be non-negative');
    });

    test('does not execute business logic on validation failure', () async {
      var executed = false;

      final useCase = _TrackingValidatedUseCase(
        onExecute: () => executed = true,
      );
      await useCase.execute(TestValidatableParams(value: -1));

      expect(executed, isFalse);
    });
  });
}

// Helper class to track execution
class _TrackingValidatedUseCase
    extends ValidatedUseCase<TestValidatableParams, String> {
  _TrackingValidatedUseCase({required this.onExecute});
  final void Function() onExecute;

  @override
  Future<Result<String>> executeValidated(TestValidatableParams params) async {
    onExecute();
    return Result.success('Executed');
  }
}
