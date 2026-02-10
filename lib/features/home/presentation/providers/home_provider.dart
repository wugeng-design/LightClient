import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/logging/logger.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/domain/entities/lesson.dart';
import '../../../../shared/utils/role_utils.dart';

/// Home page status enum
enum HomeStatus { initial, loading, loaded, error }

/// Home state data class
class HomeState {
  const HomeState({
    required this.status,
    this.lessons = const [],
    this.error,
    this.currentDate,
  });

  final HomeStatus status;
  final List<Lesson> lessons;
  final String? error;

  /// 当前日期（用于判断"今天"标签，日期变化时触发 UI 刷新）
  final DateTime? currentDate;

  bool get isLoading => status == HomeStatus.loading;
  bool get isLoaded => status == HomeStatus.loaded;
  bool get isError => status == HomeStatus.error;
  bool get isEmpty => isLoaded && lessons.isEmpty;

  HomeState copyWith({
    HomeStatus? status,
    List<Lesson>? lessons,
    String? error,
    DateTime? currentDate,
  }) {
    return HomeState(
      status: status ?? this.status,
      lessons: lessons ?? this.lessons,
      error: error ?? this.error,
      currentDate: currentDate ?? this.currentDate,
    );
  }
}

/// Home state notifier
class HomeNotifier extends StateNotifier<HomeState> {
  HomeNotifier(this._ref) : super(const HomeState(status: HomeStatus.initial)) {
    _initCurrentDate();
    _scheduleMidnightRefresh();
    loadLessons();
  }

  final Ref _ref;
  Timer? _midnightTimer;

  /// 初始化当前日期
  void _initCurrentDate() {
    state = state.copyWith(currentDate: _getDateOnly(DateTime.now()));
  }

  /// 安排午夜刷新（计算到下一个 00:00:00 的时间）
  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();

    final now = DateTime.now();
    // 计算下一个午夜时间（明天 00:00:00）
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    // 增加 1 秒缓冲，确保跨越午夜
    final durationUntilMidnight = nextMidnight.difference(now) + const Duration(seconds: 1);

    Logger.info('HomeNotifier: Scheduled midnight refresh in ${durationUntilMidnight.inMinutes} minutes');

    _midnightTimer = Timer(durationUntilMidnight, () {
      _onMidnightReached();
    });
  }

  /// 午夜到达时触发
  void _onMidnightReached() {
    Logger.info('HomeNotifier: Midnight reached, refreshing UI...');
    state = state.copyWith(currentDate: _getDateOnly(DateTime.now()));
    // 重新安排下一个午夜刷新
    _scheduleMidnightRefresh();
  }

  /// 获取日期部分（去除时间）
  DateTime _getDateOnly(DateTime dateTime) {
    return DateTime(dateTime.year, dateTime.month, dateTime.day);
  }

  /// 判断两个日期是否相同
  bool _isSameDate(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  /// App 恢复前台时调用
  /// - Timer 始终重置（系统时间可能被调整）
  /// - State 只在日期变化时更新（避免无效 UI 刷新）
  void onAppResumed() {
    // 始终重置 Timer（时间可能被调整，到午夜的时长需要重新计算）
    _scheduleMidnightRefresh();

    // 只在日期变化时更新 state
    final newDate = _getDateOnly(DateTime.now());
    final currentDate = state.currentDate;
    if (currentDate == null || !_isSameDate(currentDate, newDate)) {
      Logger.info('HomeNotifier: Date changed on app resumed, refreshing UI...');
      state = state.copyWith(currentDate: newDate);
    }
  }

  /// Load homepage lessons
  Future<void> loadLessons() async {
    try {
      if (!mounted) return;

      // 检查用户是否已登录，未登录时不加载（避免登出时触发无效请求）
      final user = _ref.read(currentUserProvider);
      if (user == null) {
        Logger.info('HomeNotifier: User not logged in, skip loading lessons');
        return;
      }

      state = state.copyWith(status: HomeStatus.loading);
      Logger.info('HomeNotifier: Loading homepage lessons...');

      final lessonRepository = _ref.read(lessonRepositoryProvider);
      final lessons = await lessonRepository.getHomepageLessons();

      if (!mounted) return;
      state = HomeState(
        status: HomeStatus.loaded,
        lessons: lessons,
        currentDate: _getDateOnly(DateTime.now()),
      );

      Logger.info('HomeNotifier: Loaded ${lessons.length} lessons');
    } catch (e) {
      Logger.error('HomeNotifier: Failed to load lessons', error: e);
      if (!mounted) return;
      state = HomeState(
        status: HomeStatus.error,
        error: e.toString(),
        currentDate: state.currentDate,
      );
    }
  }

  /// Refresh lessons (pull to refresh)
  ///
  /// 与 loadLessons 的区别：
  /// - loadLessons: 首次加载，会设置 loading/error 状态
  /// - refresh: 下拉刷新，失败时保留旧数据，返回错误信息让 UI 显示 SnackBar
  ///
  /// 返回值：
  /// - null: 刷新成功
  /// - String: 刷新失败的错误信息
  Future<String?> refresh() async {
    try {
      // 检查用户是否已登录
      final user = _ref.read(currentUserProvider);
      if (user == null) {
        Logger.info('HomeNotifier: User not logged in, skip refresh');
        return null;
      }

      Logger.info('HomeNotifier: Refreshing homepage lessons...');
      final lessonRepository = _ref.read(lessonRepositoryProvider);
      final lessons = await lessonRepository.getHomepageLessons();

      if (!mounted) return null;

      Logger.info('HomeNotifier: Refreshed ${lessons.length} lessons');

      // 刷新成功，更新数据
      state = HomeState(
        status: HomeStatus.loaded,
        lessons: lessons,
        currentDate: _getDateOnly(DateTime.now()),
      );
      return null; // 成功
    } catch (e) {
      Logger.error('HomeNotifier: Failed to refresh lessons', error: e);

      // 如果有旧数据，保留旧数据，返回错误让 UI 显示 SnackBar
      if (state.lessons.isNotEmpty) {
        return e.toString();
      }

      // 如果没有旧数据，设置 error 状态显示全屏错误页
      if (!mounted) return null;
      state = HomeState(
        status: HomeStatus.error,
        error: e.toString(),
        currentDate: state.currentDate,
      );
      return null; // 已经显示了 error state，不需要额外 toast
    }
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    super.dispose();
  }
}

/// Home provider
///
/// 监听 currentUserProvider 确保用户切换时重建，避免旧用户数据残留
final homeProvider = StateNotifierProvider<HomeNotifier, HomeState>((ref) {
  // 监听用户变化，用户切换时 Provider 会被自动重建
  ref.watch(currentUserProvider);
  return HomeNotifier(ref);
});

/// Home notifier provider (for calling methods)
final homeNotifierProvider = Provider<HomeNotifier>((ref) {
  return ref.watch(homeProvider.notifier);
});
