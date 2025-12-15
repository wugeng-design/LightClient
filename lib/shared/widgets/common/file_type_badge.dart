import 'package:flutter/material.dart';

import 'file_type_icon.dart';

/// 文件类型徽章（旧版）
///
/// @deprecated 请使用 [FileTypeIcon] 代替
///
/// 根据文件扩展名显示对应的彩色图标徽章
/// 支持 Word、Excel、PPT、PDF 等常见格式
@Deprecated('使用 FileTypeIcon.fromFileName() 代替')
class FileTypeBadge extends StatelessWidget {
  const FileTypeBadge({
    super.key,
    required this.fileName,
    this.size = 28,
  });

  /// 文件名（用于提取扩展名）
  final String fileName;

  /// 徽章大小
  final double size;

  @override
  Widget build(BuildContext context) {
    // 委托给新的 FileTypeIcon 实现
    return FileTypeIcon.fromFileName(fileName, size: size);
  }
}
