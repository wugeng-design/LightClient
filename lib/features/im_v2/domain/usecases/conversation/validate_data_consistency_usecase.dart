import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/im_logger.dart';
import '../../../data/features/conversations/datasources/consistency_validation_service.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source.dart';

/// 验证数据一致性 UseCase
///
/// 用于同步完成后验证不同数据源的数据一致性
///
/// 使用场景：
/// - 同步完成后自动执行（根据采样率）
/// - 开发者工具手动触发
/// - 问题排查时定位数据差异
///
/// 使用方式：
/// ```dart
/// // 同步完成后调用
/// final useCase = ref.read(validateDataConsistencyUseCaseProvider);
/// final report = await useCase.execute();
///
/// // 强制执行（开发者工具）
/// final report = await useCase.forceExecute();
/// ```
class ValidateDataConsistencyUseCase {
  ValidateDataConsistencyUseCase(this._validationService);

  final ConsistencyValidationService _validationService;

  static const String _tag = 'ValidateDataConsistency';

  /// 执行验证（根据采样率）
  ///
  /// 条件满足时执行验证，返回验证报告
  /// 条件不满足时返回 null
  Future<ConsistencyReport?> execute() async {
    imLog('🔍 执行数据一致性验证...', tag: _tag);
    return _validationService.validateIfNeeded();
  }

  /// 强制执行验证
  ///
  /// 忽略采样率，直接执行验证
  /// 用于开发者工具或问题排查
  Future<ConsistencyReport?> forceExecute() async {
    imLog('🔍 强制执行数据一致性验证...', tag: _tag);
    return _validationService.forceValidate();
  }
}

/// Provider
final validateDataConsistencyUseCaseProvider =
    Provider<ValidateDataConsistencyUseCase>((ref) {
  final validationService = ref.watch(consistencyValidationServiceProvider);
  return ValidateDataConsistencyUseCase(validationService);
});
