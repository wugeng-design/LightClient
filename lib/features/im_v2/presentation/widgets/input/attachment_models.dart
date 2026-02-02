/// 附件选择相关数据模型
///
/// Phase 19: 媒体消息支持
///
/// 包含：
/// - AttachmentType: 附件类型枚举
/// - OnAttachmentSelected: 选择回调类型
/// - AttachmentOption: 选项配置
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_localizations.dart';

/// 附件类型
enum AttachmentType {
  /// 图片（相册）
  image,

  /// 拍照
  camera,

  /// 视频（相册）
  video,

  /// 录制视频
  videoCamera,

  /// 文件
  file,
}

/// 附件选择回调（单文件）
///
/// [type] 附件类型
/// [file] 选择的文件（取消选择时为 null）
typedef OnAttachmentSelected = void Function(
  AttachmentType type,
  File? file,
);

/// 附件选择回调（多文件）
///
/// [type] 附件类型
/// [files] 选择的文件列表（取消选择时为空列表）
typedef OnMultipleAttachmentsSelected = void Function(
  AttachmentType type,
  List<File> files,
);

/// 多图选择限制
class MultiImageConfig {
  const MultiImageConfig._();

  /// 最大选择数量
  static const int maxCount = 9;
}

/// 附件选项配置
///
/// 用于配置附件面板中的选项按钮
class AttachmentOption {
  const AttachmentOption({
    required this.type,
    required this.iconPath,
    required this.label,
  });

  final AttachmentType type;
  final String iconPath; // SVG 图标路径（Figma 设计稿）
  final String label;

  /// 默认选项列表（根据平台生成）
  static List<AttachmentOption> defaultOptions({
    required BuildContext context,
    required bool isMobile,
  }) {
    final l10n = AppLocalizations.of(context);
    return [
      AttachmentOption(
        type: AttachmentType.image,
        iconPath: 'assets/images/icons/attachment/ic_attachment_photo.svg',
        label: l10n.album,
      ),
      if (isMobile)
        AttachmentOption(
          type: AttachmentType.camera,
          iconPath: 'assets/images/icons/attachment/ic_attachment_camera.svg',
          label: l10n.camera,
        ),
      AttachmentOption(
        type: AttachmentType.video,
        iconPath: 'assets/images/icons/attachment/ic_attachment_video.svg',
        label: l10n.video,
      ),
      AttachmentOption(
        type: AttachmentType.file,
        iconPath: 'assets/images/icons/attachment/ic_attachment_file.svg',
        label: l10n.file,
      ),
    ];
  }
}
