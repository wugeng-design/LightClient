/// 头像缓存 Provider
///
/// 提供头像的懒加载缓存功能
///
/// 使用方式：
/// ```dart
/// final cachedPath = ref.watch(avatarCacheProvider(AvatarCacheParams(
///   bareJid: 'user@server',
///   url: 'https://example.com/avatar.png',
///   size: 40,
/// )));
///
/// cachedPath.when(
///   data: (path) => path != null
///       ? Image.file(File(path))
///       : PlaceholderWidget(),
///   loading: () => PlaceholderWidget(),
///   error: (_, __) => PlaceholderWidget(),
/// );
/// ```
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/features/avatars/services/avatar_cache_service.dart';

/// 头像缓存参数
class AvatarCacheParams {
  const AvatarCacheParams({
    required this.bareJid,
    required this.url,
    required this.size,
  });

  /// 用户/群组 bareJid
  final String bareJid;

  /// 头像 URL
  final String url;

  /// 目标尺寸（像素）
  final int size;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AvatarCacheParams &&
          runtimeType == other.runtimeType &&
          bareJid == other.bareJid &&
          url == other.url &&
          size == other.size;

  @override
  int get hashCode => bareJid.hashCode ^ url.hashCode ^ size.hashCode;

  @override
  String toString() => 'AvatarCacheParams(bareJid: $bareJid, size: $size)';
}

/// 头像缓存服务 Provider
final avatarCacheServiceProvider = Provider<AvatarCacheService>((ref) {
  return AvatarCacheService.instance;
});

/// 头像缓存 Provider
///
/// 返回缓存的头像文件路径
/// - 如果缓存存在，直接返回路径
/// - 如果缓存不存在，下载并缓存后返回路径
/// - 下载失败返回 null
final avatarCacheProvider =
    FutureProvider.family<String?, AvatarCacheParams>((ref, params) async {
  final service = ref.watch(avatarCacheServiceProvider);

  // 1. 检查缓存
  final cached = await service.getCachedPath(params.bareJid, params.size);
  if (cached != null) {
    return cached;
  }

  // 2. 下载并缓存
  return service.downloadAndCache(params.bareJid, params.url, params.size);
});

/// 同步版本：获取已缓存的头像路径
///
/// 如果缓存不存在返回 null，不会触发下载
/// 用于不想等待异步加载的场景
final cachedAvatarPathProvider =
    Provider.family<String?, AvatarCacheParams>((ref, params) {
  final asyncValue = ref.watch(avatarCacheProvider(params));
  return asyncValue.valueOrNull;
});

/// 清除指定会话的头像缓存
Future<void> clearAvatarCache(String bareJid) async {
  await AvatarCacheService.instance.clearCache(bareJid);
}

/// 清除所有头像缓存
Future<void> clearAllAvatarCache() async {
  await AvatarCacheService.instance.clearAllCache();
}

/// 获取缓存统计信息
Future<CacheStats> getAvatarCacheStats() async {
  return AvatarCacheService.instance.getCacheStats();
}
