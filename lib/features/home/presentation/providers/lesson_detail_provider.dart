import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/logging/logger.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/domain/entities/lesson.dart';

/// Lesson detail status enum
enum LessonDetailStatus { initial, loading, loaded, error }

/// Lesson detail state
class LessonDetailState {
  const LessonDetailState({
    required this.status,
    this.lesson,
    this.error,
  });

  final LessonDetailStatus status;
  final Lesson? lesson;
  final String? error;

  bool get isLoading => status == LessonDetailStatus.loading;
  bool get isLoaded => status == LessonDetailStatus.loaded;
  bool get isError => status == LessonDetailStatus.error;

  LessonDetailState copyWith({
    LessonDetailStatus? status,
    Lesson? lesson,
    String? error,
  }) {
    return LessonDetailState(
      status: status ?? this.status,
      lesson: lesson ?? this.lesson,
      error: error ?? this.error,
    );
  }
}

/// Lesson detail notifier
class LessonDetailNotifier extends StateNotifier<LessonDetailState> {
  LessonDetailNotifier(this._ref, this._lessonId)
      : super(const LessonDetailState(status: LessonDetailStatus.initial)) {
    loadDetail();
  }

  final Ref _ref;
  final int _lessonId;

  /// Load lesson detail
  Future<void> loadDetail() async {
    try {
      if (!mounted) return;
      state = state.copyWith(status: LessonDetailStatus.loading);
      Logger.info('LessonDetailNotifier: Loading lesson detail $_lessonId...');

      final lessonRepository = _ref.read(lessonRepositoryProvider);
      final detail = await lessonRepository.getLessonDetail(lessonId: _lessonId);

      if (!mounted) return;
      state = LessonDetailState(
        status: LessonDetailStatus.loaded,
        lesson: detail,
      );

      Logger.info('LessonDetailNotifier: Loaded lesson detail: ${detail.name}');
      Logger.info('LessonDetailNotifier: content=${detail.content?.substring(0, (detail.content?.length ?? 0) > 200 ? 200 : detail.content?.length ?? 0)}...');
      Logger.info('LessonDetailNotifier: content length=${detail.content?.length ?? 0}');
    } catch (e) {
      Logger.error('LessonDetailNotifier: Failed to load detail', error: e);
      if (!mounted) return;
      state = LessonDetailState(
        status: LessonDetailStatus.error,
        error: e.toString(),
      );
    }
  }

  /// Refresh detail
  Future<void> refresh() async {
    await loadDetail();
  }
}

/// Lesson detail provider family
///
/// 使用 autoDispose 确保页面关闭时销毁 provider，
/// 下次进入时重新创建并加载最新数据
final lessonDetailProvider = StateNotifierProvider.autoDispose.family<
    LessonDetailNotifier, LessonDetailState, int>((ref, lessonId) {
  return LessonDetailNotifier(ref, lessonId);
});
