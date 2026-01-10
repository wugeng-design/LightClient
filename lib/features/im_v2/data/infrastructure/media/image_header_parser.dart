/// 图片头部解析器
///
/// 纯 Dart 实现，可在 isolate 中运行
/// 仅解析图片文件头部获取尺寸，不需要完整解码
///
/// 支持格式：JPEG, PNG, GIF, WebP, BMP
library;

import 'dart:typed_data';

/// 图片尺寸结果
class ImageDimensions {
  final int width;
  final int height;
  final bool isValid;

  const ImageDimensions(this.width, this.height) : isValid = true;
  const ImageDimensions.invalid()
      : width = 0,
        height = 0,
        isValid = false;

  @override
  String toString() => isValid ? '${width}x$height' : 'invalid';
}

/// 从图片数据头部解析尺寸
///
/// 只需要传入文件的前 64KB 即可（大多数情况下前几KB就够了）
/// 可在 compute() 中调用
ImageDimensions parseImageDimensions(Uint8List data) {
  if (data.length < 8) return const ImageDimensions.invalid();

  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (_isPng(data)) {
    return _parsePng(data);
  }

  // JPEG: FF D8 FF
  if (_isJpeg(data)) {
    return _parseJpeg(data);
  }

  // GIF: 47 49 46 38 (GIF8)
  if (_isGif(data)) {
    return _parseGif(data);
  }

  // WebP: 52 49 46 46 ... 57 45 42 50 (RIFF...WEBP)
  if (_isWebP(data)) {
    return _parseWebP(data);
  }

  // BMP: 42 4D (BM)
  if (_isBmp(data)) {
    return _parseBmp(data);
  }

  return const ImageDimensions.invalid();
}

// ===========================================================================
// 格式检测
// ===========================================================================

bool _isPng(Uint8List data) {
  return data.length >= 8 &&
      data[0] == 0x89 &&
      data[1] == 0x50 &&
      data[2] == 0x4E &&
      data[3] == 0x47 &&
      data[4] == 0x0D &&
      data[5] == 0x0A &&
      data[6] == 0x1A &&
      data[7] == 0x0A;
}

bool _isJpeg(Uint8List data) {
  return data.length >= 3 &&
      data[0] == 0xFF &&
      data[1] == 0xD8 &&
      data[2] == 0xFF;
}

bool _isGif(Uint8List data) {
  return data.length >= 6 &&
      data[0] == 0x47 && // G
      data[1] == 0x49 && // I
      data[2] == 0x46 && // F
      data[3] == 0x38; // 8
}

bool _isWebP(Uint8List data) {
  return data.length >= 12 &&
      data[0] == 0x52 && // R
      data[1] == 0x49 && // I
      data[2] == 0x46 && // F
      data[3] == 0x46 && // F
      data[8] == 0x57 && // W
      data[9] == 0x45 && // E
      data[10] == 0x42 && // B
      data[11] == 0x50; // P
}

bool _isBmp(Uint8List data) {
  return data.length >= 2 && data[0] == 0x42 && data[1] == 0x4D; // BM
}

// ===========================================================================
// PNG 解析
// ===========================================================================

ImageDimensions _parsePng(Uint8List data) {
  // PNG IHDR chunk 在固定位置
  // 8 bytes: signature
  // 4 bytes: chunk length
  // 4 bytes: chunk type (IHDR)
  // 4 bytes: width (big endian)
  // 4 bytes: height (big endian)
  if (data.length < 24) return const ImageDimensions.invalid();

  final width = _readBigEndian32(data, 16);
  final height = _readBigEndian32(data, 20);

  if (width > 0 && height > 0 && width < 100000 && height < 100000) {
    return ImageDimensions(width, height);
  }
  return const ImageDimensions.invalid();
}

// ===========================================================================
// JPEG 解析
// ===========================================================================

ImageDimensions _parseJpeg(Uint8List data) {
  // 查找 SOF (Start Of Frame) 标记
  // SOF0: 0xFFC0, SOF1: 0xFFC1, SOF2: 0xFFC2
  int offset = 2;

  while (offset < data.length - 8) {
    if (data[offset] != 0xFF) {
      offset++;
      continue;
    }

    final marker = data[offset + 1];

    // SOF markers (不包括 DHT, DQT 等)
    if ((marker >= 0xC0 && marker <= 0xC3) ||
        (marker >= 0xC5 && marker <= 0xC7) ||
        (marker >= 0xC9 && marker <= 0xCB) ||
        (marker >= 0xCD && marker <= 0xCF)) {
      // SOF 结构:
      // 2 bytes: marker
      // 2 bytes: length
      // 1 byte: precision
      // 2 bytes: height (big endian)
      // 2 bytes: width (big endian)
      if (offset + 9 >= data.length) break;

      final height = _readBigEndian16(data, offset + 5);
      final width = _readBigEndian16(data, offset + 7);

      if (width > 0 && height > 0 && width < 100000 && height < 100000) {
        return ImageDimensions(width, height);
      }
      break;
    }

    // 跳过其他段
    if (marker == 0xD8 || marker == 0xD9 || marker == 0x01) {
      // SOI, EOI, TEM - 无长度字段
      offset += 2;
    } else if (marker >= 0xD0 && marker <= 0xD7) {
      // RST markers - 无长度字段
      offset += 2;
    } else if (offset + 3 < data.length) {
      // 其他段有长度字段
      final segmentLength = _readBigEndian16(data, offset + 2);
      offset += 2 + segmentLength;
    } else {
      break;
    }
  }

  return const ImageDimensions.invalid();
}

// ===========================================================================
// GIF 解析
// ===========================================================================

ImageDimensions _parseGif(Uint8List data) {
  // GIF 逻辑屏幕描述符在固定位置
  // 6 bytes: signature (GIF87a or GIF89a)
  // 2 bytes: width (little endian)
  // 2 bytes: height (little endian)
  if (data.length < 10) return const ImageDimensions.invalid();

  final width = _readLittleEndian16(data, 6);
  final height = _readLittleEndian16(data, 8);

  if (width > 0 && height > 0 && width < 100000 && height < 100000) {
    return ImageDimensions(width, height);
  }
  return const ImageDimensions.invalid();
}

// ===========================================================================
// WebP 解析
// ===========================================================================

ImageDimensions _parseWebP(Uint8List data) {
  if (data.length < 30) return const ImageDimensions.invalid();

  // 检查 VP8/VP8L/VP8X chunk
  // RIFF + size(4) + WEBP = 12 bytes
  final chunkType = String.fromCharCodes(data.sublist(12, 16));

  if (chunkType == 'VP8 ') {
    // Lossy WebP
    // VP8 bitstream starts at offset 20
    // Frame tag at offset 23-25
    if (data.length < 30) return const ImageDimensions.invalid();

    // VP8 帧头: 3 bytes frame tag + 3 bytes start code (9d 01 2a)
    if (data[23] == 0x9D && data[24] == 0x01 && data[25] == 0x2A) {
      final width = _readLittleEndian16(data, 26) & 0x3FFF;
      final height = _readLittleEndian16(data, 28) & 0x3FFF;
      if (width > 0 && height > 0) {
        return ImageDimensions(width, height);
      }
    }
  } else if (chunkType == 'VP8L') {
    // Lossless WebP
    if (data.length < 25) return const ImageDimensions.invalid();

    // VP8L signature: 0x2F
    if (data[20] == 0x2F) {
      final bits = _readLittleEndian32(data, 21);
      final width = (bits & 0x3FFF) + 1;
      final height = ((bits >> 14) & 0x3FFF) + 1;
      if (width > 0 && height > 0) {
        return ImageDimensions(width, height);
      }
    }
  } else if (chunkType == 'VP8X') {
    // Extended WebP
    if (data.length < 30) return const ImageDimensions.invalid();

    // Canvas size at offset 24-29 (24-bit each, little endian)
    final width = (data[24] | (data[25] << 8) | (data[26] << 16)) + 1;
    final height = (data[27] | (data[28] << 8) | (data[29] << 16)) + 1;
    if (width > 0 && height > 0 && width < 100000 && height < 100000) {
      return ImageDimensions(width, height);
    }
  }

  return const ImageDimensions.invalid();
}

// ===========================================================================
// BMP 解析
// ===========================================================================

ImageDimensions _parseBmp(Uint8List data) {
  // BMP 信息头在固定位置
  // 14 bytes: file header
  // 4 bytes: info header size
  // 4 bytes: width (little endian, signed)
  // 4 bytes: height (little endian, signed, can be negative)
  if (data.length < 26) return const ImageDimensions.invalid();

  final width = _readLittleEndian32(data, 18);
  var height = _readLittleEndian32(data, 22);

  // BMP height 可能是负数（表示自上而下存储）
  if (height < 0) height = -height;

  if (width > 0 && height > 0 && width < 100000 && height < 100000) {
    return ImageDimensions(width, height);
  }
  return const ImageDimensions.invalid();
}

// ===========================================================================
// 字节读取工具
// ===========================================================================

int _readBigEndian16(Uint8List data, int offset) {
  return (data[offset] << 8) | data[offset + 1];
}

int _readBigEndian32(Uint8List data, int offset) {
  return (data[offset] << 24) |
      (data[offset + 1] << 16) |
      (data[offset + 2] << 8) |
      data[offset + 3];
}

int _readLittleEndian16(Uint8List data, int offset) {
  return data[offset] | (data[offset + 1] << 8);
}

int _readLittleEndian32(Uint8List data, int offset) {
  return data[offset] |
      (data[offset + 1] << 8) |
      (data[offset + 2] << 16) |
      (data[offset + 3] << 24);
}
