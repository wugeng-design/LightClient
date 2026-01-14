/// 通知 API 数据源
///
/// 处理系统通知相关的 API 调用，包括标记已读等操作

import 'package:dio/dio.dart';

import '../../../../../core/logging/logger.dart';

/// 通知 API 数据源
class NotificationApi {
  NotificationApi(this._dio);

  final Dio _dio;

  static const String _basePath = '/api/v2/notifications';

  /// 标记单个通知为已读
  ///
  /// API: PUT /api/v2/notifications/:id/read
  /// 请求头: Authorization: Bearer `<access_token>`
  ///
  /// [notificationId] 通知 ID
  /// 返回 true 表示标记成功，false 表示失败
  Future<bool> markAsRead(int notificationId) async {
    try {
      Logger.info('📬 标记通知已读: $notificationId');

      final response = await _dio.put(
        '$_basePath/$notificationId/read',
      );

      Logger.info('📬 标记通知已读成功: ${response.statusCode}');
      return response.statusCode == 200;
    } on DioException catch (e) {
      Logger.error(
        '📬 标记通知已读失败',
        error: e,
        stackTrace: StackTrace.current,
      );
      Logger.debug('  statusCode: ${e.response?.statusCode}');
      Logger.debug('  response: ${e.response?.data}');
      return false;
    } catch (e, stackTrace) {
      Logger.error('📬 标记通知已读异常', error: e, stackTrace: stackTrace);
      return false;
    }
  }

  /// 批量标记通知为已读
  ///
  /// API: PUT /api/v2/notifications/batch-read
  /// 请求体: { "notificationIds": [1, 2, 3] }
  ///
  /// [notificationIds] 通知 ID 列表
  /// 返回 true 表示标记成功，false 表示失败
  Future<bool> markMultipleAsRead(List<int> notificationIds) async {
    if (notificationIds.isEmpty) return true;

    try {
      Logger.info('📬 批量标记通知已读: $notificationIds');

      final response = await _dio.put(
        '$_basePath/batch-read',
        data: {'notificationIds': notificationIds},
      );

      Logger.info('📬 批量标记通知已读成功: ${response.statusCode}');
      return response.statusCode == 200;
    } on DioException catch (e) {
      Logger.error(
        '📬 批量标记通知已读失败',
        error: e,
        stackTrace: StackTrace.current,
      );
      Logger.debug('  statusCode: ${e.response?.statusCode}');
      Logger.debug('  response: ${e.response?.data}');
      return false;
    } catch (e, stackTrace) {
      Logger.error('📬 批量标记通知已读异常', error: e, stackTrace: stackTrace);
      return false;
    }
  }

  /// 标记所有通知为已读
  ///
  /// API: PUT /api/v2/notifications/read-all
  ///
  /// 返回 true 表示标记成功，false 表示失败
  Future<bool> markAllAsRead() async {
    try {
      Logger.info('📬 标记所有通知已读');

      final response = await _dio.put('$_basePath/read-all');

      Logger.info('📬 标记所有通知已读成功: ${response.statusCode}');
      return response.statusCode == 200;
    } on DioException catch (e) {
      Logger.error(
        '📬 标记所有通知已读失败',
        error: e,
        stackTrace: StackTrace.current,
      );
      Logger.debug('  statusCode: ${e.response?.statusCode}');
      Logger.debug('  response: ${e.response?.data}');
      return false;
    } catch (e, stackTrace) {
      Logger.error('📬 标记所有通知已读异常', error: e, stackTrace: stackTrace);
      return false;
    }
  }
}
