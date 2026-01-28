/// 文件访问服务
///
/// 用于获取对象存储文件的临时访问链接
///
/// API: POST /api/v1/files/access-url
/// 请求体: {"md5": "xxx"}
/// 响应: {"code": 0, "data": {"url": "https://..."}}
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// 临时访问 URL 结果
class FileAccessResult {
  final bool success;
  final String? url;
  final String? error;

  const FileAccessResult._({
    required this.success,
    this.url,
    this.error,
  });

  factory FileAccessResult.success(String url) =>
      FileAccessResult._(success: true, url: url);

  factory FileAccessResult.failure(String error) =>
      FileAccessResult._(success: false, error: error);
}

/// 文件访问服务
///
/// 职责:
/// - 从原始 URL 解析 md5
/// - 调用 API 获取临时访问链接
/// - 缓存临时链接（避免频繁请求）
class FileAccessService {
  final Dio _dio;
  final String _baseUrl;

  /// 缓存：md5 -> (临时URL, 过期时间)
  final Map<String, _CacheEntry> _cache = {};

  /// 缓存有效期（默认 10 分钟，留 5 分钟余量）
  static const Duration _cacheDuration = Duration(minutes: 10);

  FileAccessService({
    required Dio dio,
    required String baseUrl,
  })  : _dio = dio,
        _baseUrl = baseUrl;

  /// 获取文件的临时访问 URL
  ///
  /// 支持两种场景：
  /// 1. **Lesson 附件**：直接传入 [md5]，无需解析
  /// 2. **文件消息**：从 [originalUrl] 的查询参数中解析 md5
  ///
  /// [originalUrl] 原始文件 URL（用于回退和解析 md5）
  /// [md5] 直接提供的 md5（优先使用）
  /// [forceRefresh] 是否强制刷新（跳过缓存）
  ///
  /// 返回临时访问 URL，如果失败则返回原始 URL
  Future<String> getAccessUrl(
    String originalUrl, {
    String? md5,
    bool forceRefresh = false,
  }) async {
    // 1. 确定 md5：优先使用直接传入的，否则从 URL 解析
    final effectiveMd5 = md5 ?? extractMd5FromUrl(originalUrl);
    if (effectiveMd5 == null || effectiveMd5.isEmpty) {
      debugPrint('[FileAccess] 无法获取 md5，直接返回原 URL: $originalUrl');
      return originalUrl; // 无法获取 md5，返回原始 URL
    }

    // 2. 检查缓存
    if (!forceRefresh) {
      final cached = _getFromCache(effectiveMd5);
      if (cached != null) {
        debugPrint('[FileAccess] 命中缓存: $effectiveMd5');
        return cached;
      }
    }

    // 3. 调用 API
    final result = await _fetchAccessUrl(effectiveMd5);
    if (result.success && result.url != null) {
      // 缓存结果
      _addToCache(effectiveMd5, result.url!);
      return result.url!;
    }

    // 4. 失败时返回原始 URL
    debugPrint('[FileAccess] 获取临时 URL 失败: ${result.error}');
    return originalUrl;
  }

  /// 通过 md5 直接获取临时访问 URL
  ///
  /// 适用于已知 md5 的场景（如 Lesson 附件）
  ///
  /// [md5] 文件的 md5 值
  /// [fallbackUrl] 失败时的回退 URL
  /// [forceRefresh] 是否强制刷新
  Future<String> getAccessUrlByMd5(
    String md5, {
    String? fallbackUrl,
    bool forceRefresh = false,
  }) async {
    return getAccessUrl(
      fallbackUrl ?? '',
      md5: md5,
      forceRefresh: forceRefresh,
    );
  }

  /// 批量获取临时访问 URL
  ///
  /// 适用于列表场景，减少请求次数
  Future<Map<String, String>> getAccessUrls(List<String> originalUrls) async {
    final results = <String, String>{};

    for (final url in originalUrls) {
      results[url] = await getAccessUrl(url);
    }

    return results;
  }

  /// 从 URL 中提取 md5 参数
  ///
  /// 支持格式:
  /// - https://oss.example.com/file?md5=xxx
  /// - https://oss.example.com/file?key=xxx&md5=yyy
  static String? extractMd5FromUrl(String url) {
    try {
      final uri = Uri.parse(url);
      return uri.queryParameters['md5'];
    } catch (e) {
      debugPrint('[FileAccess] URL 解析失败: $e');
      return null;
    }
  }

  /// 检查 URL 是否需要转换为临时访问 URL
  ///
  /// 返回 true 表示 URL 包含 md5 参数，需要获取临时链接
  static bool needsAccessUrl(String url) {
    return extractMd5FromUrl(url) != null;
  }

  /// 调用 API 获取临时访问 URL
  Future<FileAccessResult> _fetchAccessUrl(String md5) async {
    try {
      debugPrint('[FileAccess] 请求临时 URL: md5=$md5');
      final response = await _dio.post(
        '$_baseUrl/api/v1/files/access-url',
        data: {'md5': md5},
      );

      final data = response.data;
      debugPrint('[FileAccess] 响应: $data');

      if (data is Map<String, dynamic>) {
        final code = data['code'] as int?;
        if (code == 0) {
          final urlData = data['data'] as Map<String, dynamic>?;
          final url = urlData?['url'] as String?;
          if (url != null && url.isNotEmpty) {
            debugPrint('[FileAccess] 获取临时 URL 成功: $md5');
            return FileAccessResult.success(url);
          }
        }
        final msg = data['msg'] as String? ?? '未知错误';
        debugPrint('[FileAccess] 获取临时 URL 失败: code=$code, msg=$msg');
        return FileAccessResult.failure(msg);
      }

      return FileAccessResult.failure('响应格式错误');
    } on DioException catch (e) {
      debugPrint('[FileAccess] 请求失败: ${e.message}');
      return FileAccessResult.failure('网络请求失败: ${e.message}');
    } catch (e) {
      debugPrint('[FileAccess] 异常: $e');
      return FileAccessResult.failure('请求异常: $e');
    }
  }

  /// 从缓存获取
  String? _getFromCache(String md5) {
    final entry = _cache[md5];
    if (entry == null) return null;

    // 检查是否过期
    if (DateTime.now().isAfter(entry.expireAt)) {
      _cache.remove(md5);
      return null;
    }

    return entry.url;
  }

  /// 添加到缓存
  void _addToCache(String md5, String url) {
    _cache[md5] = _CacheEntry(
      url: url,
      expireAt: DateTime.now().add(_cacheDuration),
    );

    // 清理过期缓存（简单策略：缓存超过 100 条时清理）
    if (_cache.length > 100) {
      _cleanExpiredCache();
    }
  }

  /// 清理过期缓存
  void _cleanExpiredCache() {
    final now = DateTime.now();
    _cache.removeWhere((_, entry) => now.isAfter(entry.expireAt));
  }

  /// 清空缓存
  void clearCache() {
    _cache.clear();
  }
}

/// 缓存条目
class _CacheEntry {
  final String url;
  final DateTime expireAt;

  const _CacheEntry({
    required this.url,
    required this.expireAt,
  });
}
