import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/logging/logger.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/domain/entities/course.dart';

/// Course detail status enum
enum CourseDetailStatus { initial, loading, loaded, error }

/// Course detail state
class CourseDetailState {
  const CourseDetailState({
    required this.status,
    this.course,
    this.error,
  });

  final CourseDetailStatus status;
  final Course? course;
  /// 错误对象（保留原始类型以便 ErrorUtils 提取业务错误消息）
  final Object? error;

  bool get isLoading => status == CourseDetailStatus.loading;
  bool get isLoaded => status == CourseDetailStatus.loaded;
  bool get isError => status == CourseDetailStatus.error;

  CourseDetailState copyWith({
    CourseDetailStatus? status,
    Course? course,
    Object? error,
  }) {
    return CourseDetailState(
      status: status ?? this.status,
      course: course ?? this.course,
      error: error ?? this.error,
    );
  }
}

/// Course detail notifier
class CourseDetailNotifier extends StateNotifier<CourseDetailState> {
  CourseDetailNotifier(this._ref, this._courseId)
      : super(const CourseDetailState(status: CourseDetailStatus.initial)) {
    loadDetail();
  }

  final Ref _ref;
  final int _courseId;

  /// Load course detail
  Future<void> loadDetail({bool silent = false}) async {
    try {
      if (!mounted) return;
      // 静默加载时不改变 loading 状态，避免页面抖动
      if (!silent) {
        state = state.copyWith(status: CourseDetailStatus.loading);
      }
      Logger.info('CourseDetailNotifier: Loading course detail $_courseId...');

      final courseRepository = _ref.read(courseRepositoryProvider);
      final detail = await courseRepository.getCourseDetail(courseId: _courseId);

      if (!mounted) return;
      state = CourseDetailState(
        status: CourseDetailStatus.loaded,
        course: detail,
      );

      Logger.info(
          'CourseDetailNotifier: Loaded course: ${detail.name} with ${detail.chapters?.length ?? 0} chapters');
    } catch (e) {
      Logger.error('CourseDetailNotifier: Failed to load detail', error: e);
      if (!mounted) return;
      state = CourseDetailState(
        status: CourseDetailStatus.error,
        error: e, // 保留原始错误对象，让 ErrorUtils 提取业务错误消息
      );
    }
  }

  /// Refresh detail
  Future<void> refresh() async {
    await loadDetail();
  }

  /// Silent refresh (不显示 loading 状态)
  Future<void> silentRefresh() async {
    await loadDetail(silent: true);
  }
}

/// Course detail provider family
///
/// 使用 autoDispose 确保页面关闭时销毁 provider，
/// 下次进入时重新创建并加载最新数据
final courseDetailProvider = StateNotifierProvider.autoDispose.family<
    CourseDetailNotifier, CourseDetailState, int>((ref, courseId) {
  return CourseDetailNotifier(ref, courseId);
});
