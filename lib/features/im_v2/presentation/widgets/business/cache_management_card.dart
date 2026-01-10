/// 缓存管理卡片
///
/// Phase 16: 使用 userId 隔离缓存目录
/// v21: 从 bareJid 改为 userId，与 StorageManager 保持一致
///
/// 功能：
/// - 显示当前缓存大小
/// - 提供清理缓存功能
/// - 显示缓存使用情况
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../data/features/media/processing/file_cache_service.dart';
import '../../providers/user/im_session_provider.dart' show imUserIdProvider;

/// 缓存管理卡片
///
/// 用于设置页面或调试页面展示文件缓存状态
class CacheManagementCard extends ConsumerStatefulWidget {
  const CacheManagementCard({super.key});

  @override
  ConsumerState<CacheManagementCard> createState() => _CacheManagementCardState();
}

class _CacheManagementCardState extends ConsumerState<CacheManagementCard> {
  FileCacheService? _cacheService;

  String _cacheSize = '计算中...';
  bool _isClearing = false;
  bool _isCleaning = false;

  @override
  void initState() {
    super.initState();
    _initCacheService();
  }

  void _initCacheService() {
    // v21: 使用 userId（由 ImSession 提供）作为缓存隔离键
    final userId = ref.read(imUserIdProvider);
    if (userId > 0) {
      _cacheService = FileCacheService(userId: userId);
      _loadCacheSize();
    } else {
      setState(() {
        _cacheSize = '未连接';
      });
    }
  }

  Future<void> _loadCacheSize() async {
    if (_cacheService == null) {
      setState(() => _cacheSize = '未连接');
      return;
    }

    try {
      final sizeBytes = await _cacheService!.getCacheSize();
      if (mounted) {
        setState(() {
          _cacheSize = _formatSize(sizeBytes);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cacheSize = '获取失败';
        });
      }
    }
  }

  Future<void> _clearCache() async {
    if (_cacheService == null) return;

    setState(() {
      _isClearing = true;
    });

    try {
      await _cacheService!.clearCache();
      await _loadCacheSize();

      if (mounted) {
        AppToast.success(context, '缓存已清理');
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, '清理失败: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isClearing = false;
        });
      }
    }
  }

  Future<void> _cleanExpiredFiles() async {
    if (_cacheService == null) return;

    setState(() {
      _isCleaning = true;
    });

    try {
      final count = await _cacheService!.cleanExpiredFiles();
      await _loadCacheSize();

      if (mounted) {
        AppToast.success(context, '已清理 $count 个过期文件');
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, '清理失败: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isCleaning = false;
        });
      }
    }
  }

  /// 确认清空缓存
  Future<void> _confirmClearCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空文件缓存'),
        content: const Text(
          '确定要清空所有文件缓存吗？\n\n这将删除所有已下载的文件，下次查看时需要重新下载。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('清空'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _clearCache();
    }
  }

  /// 格式化文件大小
  String _formatSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    } else if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
    } else {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题
            Row(
              children: [
                Icon(
                  Icons.storage,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  '文件缓存管理',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 缓存大小信息
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '当前缓存大小',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _cacheSize,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: _loadCacheSize,
                    tooltip: '刷新',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 缓存限制信息
            Text(
              '最大缓存: ${_formatSize(FileCacheService.kMaxCacheSize)} • '
              '过期时间: ${FileCacheService.kCacheExpiration.inDays}天',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),

            // 操作按钮
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isCleaning ? null : _cleanExpiredFiles,
                    icon: _isCleaning
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_delete),
                    label: const Text('清理过期'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isClearing ? null : _confirmClearCache,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                    ),
                    icon: _isClearing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Icon(Icons.delete_sweep),
                    label: const Text('清空全部'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
