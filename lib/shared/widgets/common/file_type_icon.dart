import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 文件类型枚举
enum FileType {
  word,
  excel,
  ppt,
  pdf,
  text,
  video,
  image,
  folder,
  unknown,
}

/// 文件类型图标组件
///
/// 基于 Figma 设计稿，使用 SVG 资源渲染文件类型图标
/// 支持 Word、Excel、PPT、PDF、Text、Video、Image、Folder、Unknown 类型
class FileTypeIcon extends StatelessWidget {
  const FileTypeIcon({
    super.key,
    required this.type,
    this.size = 28,
  });

  /// 通过文件名自动识别类型
  factory FileTypeIcon.fromFileName(String fileName, {double size = 28}) {
    return FileTypeIcon(
      type: _getFileType(fileName),
      size: size,
    );
  }

  /// 文件类型
  final FileType type;

  /// 图标大小（默认 28）
  final double size;

  @override
  Widget build(BuildContext context) {
    final config = _getConfig(type);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          // 基础文档/文件夹形状
          Positioned.fill(
            left: type == FileType.folder ? 0 : size * 0.0714,
            right: type == FileType.folder ? 0 : size * 0.0714,
            child: SvgPicture.asset(
              config.baseAsset,
              fit: BoxFit.fill,
            ),
          ),

          // 折角（仅文档类型）
          if (config.foldAsset != null)
            Positioned(
              top: 0,
              right: size * 0.0714,
              width: size * 0.2857, // 8/28
              height: size * 0.2857,
              child: SvgPicture.asset(
                config.foldAsset!,
                fit: BoxFit.fill,
              ),
            ),

          // 文件夹标签
          if (type == FileType.folder)
            Positioned(
              top: size * 0.0714,
              left: size * 0.0357,
              width: size * 0.5, // 14/28
              height: size * 0.1429, // 4/28
              child: SvgPicture.asset(
                'assets/file_type_icons/ic_folder_tab.svg',
                fit: BoxFit.fill,
              ),
            ),

          // 符号/字母
          if (config.symbolAsset != null)
            Positioned(
              left: config.symbolLeft != null ? size * config.symbolLeft! : null,
              top: config.symbolTop != null ? size * config.symbolTop! : null,
              width: size * config.symbolWidth,
              height: size * config.symbolHeight,
              child: SvgPicture.asset(
                config.symbolAsset!,
                fit: BoxFit.contain,
              ),
            ),
        ],
      ),
    );
  }

  /// 根据文件名获取文件类型
  static FileType _getFileType(String fileName) {
    final extension = fileName.split('.').last.toLowerCase();

    switch (extension) {
      case 'doc':
      case 'docx':
        return FileType.word;
      case 'xls':
      case 'xlsx':
        return FileType.excel;
      case 'ppt':
      case 'pptx':
        return FileType.ppt;
      case 'pdf':
        return FileType.pdf;
      case 'txt':
      case 'md':
      case 'rtf':
        return FileType.text;
      case 'mp4':
      case 'mov':
      case 'avi':
      case 'mkv':
      case 'wmv':
      case 'flv':
        return FileType.video;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'bmp':
      case 'webp':
      case 'svg':
        return FileType.image;
      default:
        return FileType.unknown;
    }
  }

  /// 获取文件类型配置
  _FileTypeConfig _getConfig(FileType type) {
    switch (type) {
      case FileType.word:
        return const _FileTypeConfig(
          baseAsset: 'assets/file_type_icons/ic_file_word_base.svg',
          foldAsset: 'assets/file_type_icons/ic_fold_word.svg',
          symbolAsset: 'assets/file_type_icons/ic_letter_w.svg',
          symbolLeft: 0.2643,
          symbolTop: 0.4287,
          symbolWidth: 0.4714,
          symbolHeight: 0.357,
        );
      case FileType.excel:
        return const _FileTypeConfig(
          baseAsset: 'assets/file_type_icons/ic_file_excel_base.svg',
          foldAsset: 'assets/file_type_icons/ic_fold_excel.svg',
          symbolAsset: 'assets/file_type_icons/ic_letter_x.svg',
          symbolLeft: 0.3365,
          symbolTop: 0.4287,
          symbolWidth: 0.327,
          symbolHeight: 0.357,
        );
      case FileType.ppt:
        return const _FileTypeConfig(
          baseAsset: 'assets/file_type_icons/ic_file_ppt_base.svg',
          foldAsset: 'assets/file_type_icons/ic_fold_ppt.svg',
          symbolAsset: 'assets/file_type_icons/ic_letter_p.svg',
          symbolLeft: 0.3712,
          symbolTop: 0.4287,
          symbolWidth: 0.2775,
          symbolHeight: 0.357,
        );
      case FileType.pdf:
        return const _FileTypeConfig(
          baseAsset: 'assets/file_type_icons/ic_file_pdf_base.svg',
          foldAsset: 'assets/file_type_icons/ic_fold_pdf.svg',
          symbolAsset: 'assets/file_type_icons/ic_pdf_symbol.svg',
          symbolLeft: 0.2857,
          symbolTop: 0.3929,
          symbolWidth: 0.393,
          symbolHeight: 0.393,
        );
      case FileType.text:
        return const _FileTypeConfig(
          baseAsset: 'assets/file_type_icons/ic_file_text_base.svg',
          foldAsset: 'assets/file_type_icons/ic_fold_text.svg',
          symbolAsset: 'assets/file_type_icons/ic_letter_t.svg',
          symbolLeft: 0.3537,
          symbolTop: 0.4287,
          symbolWidth: 0.2926,
          symbolHeight: 0.357,
        );
      case FileType.video:
        return const _FileTypeConfig(
          baseAsset: 'assets/file_type_icons/ic_file_video_base.svg',
          foldAsset: 'assets/file_type_icons/ic_fold_video.svg',
          symbolAsset: 'assets/file_type_icons/ic_play_symbol.svg',
          symbolLeft: 0.3571,
          symbolTop: 0.3929,
          symbolWidth: 0.25,
          symbolHeight: 0.393,
        );
      case FileType.image:
        return const _FileTypeConfig(
          baseAsset: 'assets/file_type_icons/ic_file_image_base.svg',
          foldAsset: 'assets/file_type_icons/ic_fold_image.svg',
          symbolAsset: 'assets/file_type_icons/ic_image_symbol.svg',
          symbolLeft: 0.1786,
          symbolTop: 0.3571,
          symbolWidth: 0.643,
          symbolHeight: 0.4286,
        );
      case FileType.folder:
        return const _FileTypeConfig(
          baseAsset: 'assets/file_type_icons/ic_file_folder_base.svg',
          symbolWidth: 0,
          symbolHeight: 0,
        );
      case FileType.unknown:
        return const _FileTypeConfig(
          baseAsset: 'assets/file_type_icons/ic_file_unknown_base.svg',
          foldAsset: 'assets/file_type_icons/ic_fold_unknown.svg',
          symbolAsset: 'assets/file_type_icons/ic_question_symbol.svg',
          symbolLeft: 0.3571,
          symbolTop: 0.3571,
          symbolWidth: 0.2858,
          symbolHeight: 0.4643,
        );
    }
  }
}

/// 文件类型配置
class _FileTypeConfig {
  const _FileTypeConfig({
    required this.baseAsset,
    this.foldAsset,
    this.symbolAsset,
    this.symbolLeft,
    this.symbolTop,
    required this.symbolWidth,
    required this.symbolHeight,
  });

  final String baseAsset;
  final String? foldAsset;
  final String? symbolAsset;
  final double? symbolLeft;
  final double? symbolTop;
  final double symbolWidth;
  final double symbolHeight;
}
