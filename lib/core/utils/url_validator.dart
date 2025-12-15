/// URL 验证工具
///
/// 提供统一的 URL 验证逻辑，防止无效 URL 导致异常
library;

/// URL 验证器
class UrlValidator {
  UrlValidator._();

  /// 检查是否为有效的网络图片 URL
  ///
  /// 返回 true 的条件：
  /// - 非空
  /// - 以 http:// 或 https:// 开头
  static bool isValidNetworkUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    return url.startsWith('http://') || url.startsWith('https://');
  }

  /// 检查是否为有效的图片 URL（支持本地和网络）
  ///
  /// 支持格式：
  /// - http:// 或 https:// 网络 URL
  /// - file:// 本地文件 URL
  /// - 以 / 开头的绝对路径
  static bool isValidImageUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    return url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('file://') ||
        url.startsWith('/');
  }

  /// 获取安全的网络 URL
  ///
  /// 如果 URL 无效，返回 null
  static String? getSafeNetworkUrl(String? url) {
    return isValidNetworkUrl(url) ? url : null;
  }

  /// 获取安全的网络 URL，带默认值
  ///
  /// 如果 URL 无效，返回默认占位图 URL（如果提供）
  static String? getSafeNetworkUrlOrDefault(String? url, String? defaultUrl) {
    if (isValidNetworkUrl(url)) return url;
    if (isValidNetworkUrl(defaultUrl)) return defaultUrl;
    return null;
  }
}
