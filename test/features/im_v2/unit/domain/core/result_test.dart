import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Failure', () {
    test('generic factory creates failure with message', () {
      final failure = Failure.generic('Something went wrong');

      expect(failure.message, 'Something went wrong');
      expect(failure.code, isNull);
      expect(failure.exception, isNull);
    });

    test('fromException factory captures exception details', () {
      final exception = FormatException('Invalid format');
      final stackTrace = StackTrace.current;
      final failure = Failure.fromException(exception, stackTrace);

      expect(failure.message, contains('FormatException'));
      expect(failure.exception, exception);
      expect(failure.stackTrace, stackTrace);
    });

    test('equality works correctly', () {
      final failure1 = Failure(message: 'error', code: 'E001');
      final failure2 = Failure(message: 'error', code: 'E001');
      final failure3 = Failure(message: 'other', code: 'E001');

      expect(failure1, equals(failure2));
      expect(failure1, isNot(equals(failure3)));
    });

    test('toString returns readable format', () {
      final failure = Failure(message: 'error', code: 'E001');

      expect(failure.toString(), contains('error'));
      expect(failure.toString(), contains('E001'));
    });
  });

  group('Result.success', () {
    test('creates Success with data', () {
      final result = Result.success(42);

      expect(result.isSuccess, isTrue);
      expect(result.isFailure, isFalse);
      expect(result.dataOrNull, 42);
      expect(result.failureOrNull, isNull);
    });

    test('fold calls onSuccess', () {
      final result = Result.success('hello');
      var called = false;

      final value = result.fold(
        onSuccess: (data) {
          called = true;
          return data.toUpperCase();
        },
        onFailure: (failure) => 'error',
      );

      expect(called, isTrue);
      expect(value, 'HELLO');
    });

    test('map transforms data', () {
      final result = Result.success(10);
      final mapped = result.map((data) => data * 2);

      expect(mapped.isSuccess, isTrue);
      expect(mapped.dataOrNull, 20);
    });

    test('mapFailure does nothing on success', () {
      final result = Result.success(10);
      var called = false;

      final mapped = result.mapFailure((f) {
        called = true;
        return f;
      });

      expect(called, isFalse);
      expect(mapped, result);
    });

    test('flatMap chains operations', () {
      final result = Result.success(10);
      final chained = result.flatMap((data) => Result.success(data.toString()));

      expect(chained.isSuccess, isTrue);
      expect(chained.dataOrNull, '10');
    });

    test('getOrElse returns data', () {
      final result = Result.success(42);

      expect(result.getOrElse(0), 42);
    });

    test('getOrElseCompute returns data without calling compute', () {
      final result = Result.success(42);
      var called = false;

      final value = result.getOrElseCompute((failure) {
        called = true;
        return 0;
      });

      expect(called, isFalse);
      expect(value, 42);
    });

    test('onSuccess executes action', () {
      final result = Result.success(42);
      var capturedValue = 0;

      result.onSuccess((data) => capturedValue = data);

      expect(capturedValue, 42);
    });

    test('onFailure does nothing on success', () {
      final result = Result.success(42);
      var called = false;

      result.onFailure((failure) => called = true);

      expect(called, isFalse);
    });

    test('equality works correctly', () {
      final result1 = Result.success(42);
      final result2 = Result.success(42);
      final result3 = Result.success(43);

      expect(result1, equals(result2));
      expect(result1, isNot(equals(result3)));
    });

    test('toString returns readable format', () {
      final result = Result.success('data');

      expect(result.toString(), 'Success(data)');
    });
  });

  group('Result.failure', () {
    test('creates Failure with error info', () {
      final failure = Failure.generic('error');
      final result = Result<int>.failure(failure);

      expect(result.isSuccess, isFalse);
      expect(result.isFailure, isTrue);
      expect(result.dataOrNull, isNull);
      expect(result.failureOrNull, failure);
    });

    test('failureMessage creates failure with message', () {
      final result = Result<int>.failureMessage('Something went wrong');

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, 'Something went wrong');
    });

    test('failureException creates failure from exception', () {
      final exception = StateError('Invalid state');
      final result = Result<int>.failureException(exception);

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.exception, exception);
    });

    test('fold calls onFailure', () {
      final failure = Failure.generic('error');
      final result = Result<int>.failure(failure);
      var called = false;

      final value = result.fold(
        onSuccess: (data) => 'success',
        onFailure: (f) {
          called = true;
          return f.message;
        },
      );

      expect(called, isTrue);
      expect(value, 'error');
    });

    test('map preserves failure', () {
      final failure = Failure.generic('error');
      final result = Result<int>.failure(failure);
      var called = false;

      final mapped = result.map((data) {
        called = true;
        return data * 2;
      });

      expect(called, isFalse);
      expect(mapped.isFailure, isTrue);
      expect(mapped.failureOrNull, failure);
    });

    test('mapFailure transforms failure', () {
      final failure = Failure(message: 'error', code: 'E001');
      final result = Result<int>.failure(failure);

      final mapped = result.mapFailure(
        (f) => Failure(message: 'Transformed: ${f.message}', code: f.code),
      );

      expect(mapped.isFailure, isTrue);
      expect(mapped.failureOrNull?.message, 'Transformed: error');
    });

    test('flatMap preserves failure', () {
      final failure = Failure.generic('error');
      final result = Result<int>.failure(failure);
      var called = false;

      final chained = result.flatMap((data) {
        called = true;
        return Result.success(data.toString());
      });

      expect(called, isFalse);
      expect(chained.isFailure, isTrue);
    });

    test('getOrElse returns default value', () {
      final result = Result<int>.failureMessage('error');

      expect(result.getOrElse(42), 42);
    });

    test('getOrElseCompute calls compute function', () {
      final result = Result<int>.failureMessage('error');

      final value = result.getOrElseCompute((failure) => failure.message.length);

      expect(value, 5); // 'error'.length
    });

    test('onSuccess does nothing on failure', () {
      final result = Result<int>.failureMessage('error');
      var called = false;

      result.onSuccess((data) => called = true);

      expect(called, isFalse);
    });

    test('onFailure executes action', () {
      final result = Result<int>.failureMessage('error');
      Failure? capturedFailure;

      result.onFailure((failure) => capturedFailure = failure);

      expect(capturedFailure?.message, 'error');
    });

    test('equality works correctly', () {
      final failure = Failure.generic('error');
      final result1 = Result<int>.failure(failure);
      final result2 = Result<int>.failure(failure);
      final result3 = Result<int>.failureMessage('other');

      expect(result1, equals(result2));
      expect(result1, isNot(equals(result3)));
    });

    test('toString returns readable format', () {
      final result = Result<int>.failureMessage('error');

      expect(result.toString(), contains('Failure'));
      expect(result.toString(), contains('error'));
    });
  });

  group('FutureResultExtension', () {
    test('foldAsync works with Future<Result>', () async {
      final futureResult = Future.value(Result.success(42));

      final value = await futureResult.foldAsync(
        onSuccess: (data) => data * 2,
        onFailure: (failure) => 0,
      );

      expect(value, 84);
    });

    test('mapAsync transforms success', () async {
      final futureResult = Future.value(Result.success(10));

      final mapped = await futureResult.mapAsync((data) => data.toString());

      expect(mapped.isSuccess, isTrue);
      expect(mapped.dataOrNull, '10');
    });

    test('mapAsync preserves failure', () async {
      final futureResult = Future.value(Result<int>.failureMessage('error'));

      final mapped = await futureResult.mapAsync((data) => data.toString());

      expect(mapped.isFailure, isTrue);
    });

    test('flatMapAsync chains async operations', () async {
      final futureResult = Future.value(Result.success(10));

      final chained = await futureResult.flatMapAsync(
        (data) async => Result.success('Value: $data'),
      );

      expect(chained.isSuccess, isTrue);
      expect(chained.dataOrNull, 'Value: 10');
    });

    test('flatMapAsync preserves failure', () async {
      final futureResult = Future.value(Result<int>.failureMessage('error'));

      final chained = await futureResult.flatMapAsync(
        (data) async => Result.success('Value: $data'),
      );

      expect(chained.isFailure, isTrue);
    });
  });

  group('runCatching', () {
    test('returns success when no exception', () async {
      final result = await runCatching(() async => 42);

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, 42);
    });

    test('returns failure when exception thrown', () async {
      final result = await runCatching<int>(() async {
        throw FormatException('Invalid');
      });

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.exception, isA<FormatException>());
    });

    test('captures stack trace', () async {
      final result = await runCatching<int>(() async {
        throw StateError('Bad state');
      });

      expect(result.failureOrNull?.stackTrace, isNotNull);
    });
  });

  group('runCatchingSync', () {
    test('returns success when no exception', () {
      final result = runCatchingSync(() => 42);

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, 42);
    });

    test('returns failure when exception thrown', () {
      final result = runCatchingSync<int>(() {
        throw ArgumentError('Invalid argument');
      });

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.exception, isA<ArgumentError>());
    });
  });

  group('Type safety', () {
    test('Success type is preserved through map', () {
      final Result<int> intResult = Result.success(42);
      final Result<String> stringResult = intResult.map((i) => i.toString());

      expect(stringResult, isA<Success<String>>());
    });

    test('Failure type is converted through map', () {
      final Result<int> intResult = Result.failureMessage('error');
      final Result<String> stringResult = intResult.map((i) => i.toString());

      expect(stringResult, isA<Failure$<String>>());
    });

    test('exhaustive pattern matching with sealed class', () {
      final Result<int> result = Result.success(42);

      // This should compile because sealed class ensures exhaustiveness
      final description = switch (result) {
        Success(data: final d) => 'Got $d',
        Failure$(failure: final f) => 'Error: ${f.message}',
      };

      expect(description, 'Got 42');
    });
  });
}
