import 'package:flutter/material.dart';

/// 文件类型图标配置
class _FileTypeConfig {
  const _FileTypeConfig({
    required this.backgroundColor,
    required this.icon,
    required this.label,
  });

  final Color backgroundColor;
  final IconData icon;
  final String label;
}

/// 文件类型图标 Widget
///
/// 根据文件扩展名显示对应的彩色图标
/// 支持格式：xlsx、xls、csv、txt、mp3、docx、doc、mp4、mov、pdf、jpg、png、jpeg
class FileTypeIcon extends StatelessWidget {
  const FileTypeIcon({
    super.key,
    required this.extension,
    this.size = 40,
  });

  /// 文件扩展名（不带点，如 "pdf"）
  final String extension;

  /// 图标尺寸
  final double size;

  /// 获取文件类型配置
  _FileTypeConfig _getFileTypeConfig() {
    final ext = extension.toLowerCase();

    switch (ext) {
      // PDF - 红色
      case 'pdf':
        return const _FileTypeConfig(
          backgroundColor: Color(0xFFE53935), // Red
          icon: Icons.picture_as_pdf,
          label: 'PDF',
        );

      // Word 文档 - 蓝色
      case 'doc':
      case 'docx':
        return const _FileTypeConfig(
          backgroundColor: Color(0xFF1E88E5), // Blue
          icon: Icons.description,
          label: 'DOC',
        );

      // Excel 表格 - 绿色
      case 'xls':
      case 'xlsx':
        return const _FileTypeConfig(
          backgroundColor: Color(0xFF43A047), // Green
          icon: Icons.table_chart,
          label: 'XLS',
        );

      // CSV - 浅绿色
      case 'csv':
        return const _FileTypeConfig(
          backgroundColor: Color(0xFF66BB6A), // Light Green
          icon: Icons.grid_on,
          label: 'CSV',
        );

      // TXT - 灰蓝色
      case 'txt':
        return const _FileTypeConfig(
          backgroundColor: Color(0xFF5E92F3), // Light Blue
          icon: Icons.text_snippet,
          label: 'TXT',
        );

      // 音频文件 - 紫色
      case 'mp3':
      case 'wav':
      case 'aac':
      case 'flac':
      case 'm4a':
        return const _FileTypeConfig(
          backgroundColor: Color(0xFF8E24AA), // Purple
          icon: Icons.audio_file,
          label: 'MP3',
        );

      // 视频文件 - 粉红色
      case 'mp4':
      case 'mov':
      case 'avi':
      case 'mkv':
      case 'webm':
        return const _FileTypeConfig(
          backgroundColor: Color(0xFFD81B60), // Pink
          icon: Icons.video_file,
          label: 'MP4',
        );

      // 图片文件 - 蓝色
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'webp':
      case 'bmp':
        return const _FileTypeConfig(
          backgroundColor: Color(0xFF42A5F5), // Light Blue
          icon: Icons.image,
          label: 'IMG',
        );

      // PPT - 橙红色
      case 'ppt':
      case 'pptx':
        return const _FileTypeConfig(
          backgroundColor: Color(0xFFFF6F00), // Orange
          icon: Icons.slideshow,
          label: 'PPT',
        );

      // 压缩包 - 黄色
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return const _FileTypeConfig(
          backgroundColor: Color(0xFFFDD835), // Yellow
          icon: Icons.folder_zip,
          label: 'ZIP',
        );

      // 默认文件 - 灰色
      default:
        return const _FileTypeConfig(
          backgroundColor: Color(0xFF757575), // Grey
          icon: Icons.insert_drive_file,
          label: 'FILE',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = _getFileTypeConfig();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: config.backgroundColor,
        borderRadius: BorderRadius.circular(size * 0.12),
      ),
      child: Stack(
        children: [
          // 主图标
          Center(
            child: Icon(
              config.icon,
              color: Colors.white,
              size: size * 0.5,
            ),
          ),
          // 文件类型标签（左上角）
          if (size >= 40)
            Positioned(
              top: size * 0.08,
              right: size * 0.08,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: size * 0.08,
                  vertical: size * 0.04,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(size * 0.06),
                ),
                child: Text(
                  config.label,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: size * 0.18,
                    fontWeight: FontWeight.bold,
                    height: 1.0,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 从文件名获取扩展名
String getFileExtension(String filename) {
  final parts = filename.split('.');
  return parts.length > 1 ? parts.last.toLowerCase() : '';
}
