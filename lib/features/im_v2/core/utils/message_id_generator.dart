import 'dart:math';

/// Generates unique message IDs for XMPP messages
///
/// Format: {timestamp_hex}-{random_hex}
/// Example: 18c5a3b2f00-a1b2c3d4e5f6
///
/// Properties:
/// - Unique: Combines timestamp with cryptographic random
/// - Sortable: Timestamp prefix allows chronological sorting
/// - Compact: Hex encoding is shorter than decimal
/// - Compatible: Safe for XMPP message IDs
class MessageIdGenerator {
  // Private constructor - use static methods
  MessageIdGenerator._();

  static Random? _random;
  static int _lastEffectiveTimestamp = 0;

  /// Generate a unique message ID
  ///
  /// Format: {timestamp_hex}-{random_hex}
  /// - timestamp_hex: 11 characters (milliseconds since epoch in hex)
  /// - random_hex: 12 characters (48 bits of randomness)
  static String generate() {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final random = _getSecureRandom();

    // Ensure monotonically increasing effective timestamp
    final effectiveTimestamp = timestamp > _lastEffectiveTimestamp
        ? timestamp
        : _lastEffectiveTimestamp + 1;
    _lastEffectiveTimestamp = effectiveTimestamp;

    // Generate 48 bits of randomness (6 bytes = 12 hex chars)
    final randomPart = _generateRandomHex(random, 12);

    // Convert timestamp to hex (padded to 11 chars for consistency)
    final timestampHex = effectiveTimestamp.toRadixString(16).padLeft(11, '0');

    return '$timestampHex-$randomPart';
  }

  /// Generate a shorter ID for local use (not XMPP)
  ///
  /// Format: {timestamp_base36}-{random_hex}
  /// Shorter but still unique
  static String generateShort() {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final random = _getSecureRandom();

    // Ensure monotonically increasing effective timestamp
    final effectiveTimestamp = timestamp > _lastEffectiveTimestamp
        ? timestamp
        : _lastEffectiveTimestamp + 1;
    _lastEffectiveTimestamp = effectiveTimestamp;

    // Base36 is more compact than hex
    final timestampPart = effectiveTimestamp.toRadixString(36);
    // 8 hex chars = 32 bits of randomness
    final randomPart = _generateRandomHex(random, 8);

    return '$timestampPart-$randomPart';
  }

  /// Generate a UUID v4-like ID
  ///
  /// Format: xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx
  /// Compatible with standard UUID format
  static String generateUuid() {
    final random = _getSecureRandom();

    // Generate 32 random hex characters
    final hex = _generateRandomHex(random, 32);

    // Format as UUID v4
    // Set version to 4 (position 12)
    // Set variant to 10xx (position 16)
    final version = '4';
    final variant = (int.parse(hex[16], radix: 16) & 0x3 | 0x8).toRadixString(16);

    return '${hex.substring(0, 8)}-'
        '${hex.substring(8, 12)}-'
        '$version${hex.substring(13, 16)}-'
        '$variant${hex.substring(17, 20)}-'
        '${hex.substring(20, 32)}';
  }

  /// Parse timestamp from generated ID
  ///
  /// Returns the DateTime when the ID was generated
  /// Only works with IDs from generate() or generateShort()
  static DateTime? parseTimestamp(String id) {
    final parts = id.split('-');
    if (parts.isEmpty) return null;

    try {
      final timestampPart = parts[0];

      // Try hex first (standard generate())
      if (timestampPart.length == 11) {
        final timestamp = int.parse(timestampPart, radix: 16);
        return DateTime.fromMillisecondsSinceEpoch(timestamp);
      }

      // Try base36 (generateShort())
      final timestamp = int.parse(timestampPart, radix: 36);
      return DateTime.fromMillisecondsSinceEpoch(timestamp);
    } catch (_) {
      return null;
    }
  }

  /// Check if a string looks like a valid generated ID
  static bool isValidFormat(String id) {
    // Standard format: 11hex-12hex
    final standardPattern = RegExp(r'^[0-9a-f]{11}-[0-9a-f]{12}$');
    if (standardPattern.hasMatch(id)) return true;

    // Short format: base36-8hex
    final shortPattern = RegExp(r'^[0-9a-z]+-[0-9a-f]{8}$');
    if (shortPattern.hasMatch(id)) return true;

    // UUID format
    final uuidPattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    if (uuidPattern.hasMatch(id)) return true;

    return false;
  }

  /// Compare two IDs by their timestamps (for sorting)
  ///
  /// Returns negative if id1 < id2, positive if id1 > id2, 0 if equal
  /// Only works reliably with IDs from generate() or generateShort()
  static int compareByTimestamp(String id1, String id2) {
    final time1 = parseTimestamp(id1);
    final time2 = parseTimestamp(id2);

    if (time1 == null && time2 == null) return id1.compareTo(id2);
    if (time1 == null) return 1; // nulls sort last
    if (time2 == null) return -1;

    return time1.compareTo(time2);
  }

  /// Get a cryptographically secure random generator
  static Random _getSecureRandom() {
    _random ??= Random.secure();
    return _random!;
  }

  /// Generate random hex string of specified length
  static String _generateRandomHex(Random random, int length) {
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }

  /// Reset internal state (for testing only)
  static void resetForTesting() {
    _random = null;
    _lastEffectiveTimestamp = 0;
  }

  /// Inject a specific random for testing
  static void setRandomForTesting(Random random) {
    _random = random;
  }
}

// =============================================================================
// 用途说明
// =============================================================================
//
// 为什么需要客户端生成消息ID？
//
// 在 XMPP 协议中，消息ID由客户端生成，而非服务器下发。
// 服务器只是转发消息，不会分配新的ID。
//
// 主要用途：
//
// 1. 消息回执追踪 (XEP-0184)
//    - 发送消息时带上ID
//    - 对方收到后发送回执，引用这个ID
//    - 通过ID匹配，更新消息状态为"已送达"或"已读"
//
// 2. 消息编辑/撤回 (XEP-0308/XEP-0424)
//    - 编辑或撤回消息时，需要引用原消息ID
//    - <replace id="original-message-id">
//
// 3. 本地数据库主键
//    - 消息发送前就存入本地数据库（状态：pending）
//    - 即使网络断开，消息记录也不会丢失
//    - 网络恢复后可以重试发送
//
// 4. Pending状态追踪
//    - pending: 等待发送
//    - sent: 已发送到服务器
//    - delivered: 对方已收到
//    - read: 对方已阅读
//    - failed: 发送失败
//
// 使用示例：
//
// ```dart
// // 创建消息
// final message = ImMessage(
//   id: MessageIdGenerator.generate(),  // 客户端生成唯一ID
//   body: 'Hello',
//   status: MessageStatus.pending,
//   toJid: 'alice@server.com',
// );
//
// // 先保存到本地（即使网络断了也有记录）
// await repository.saveMessageToLocal(message);
//
// // 发送到服务器
// await xmpp.sendMessage(message);
//
// // 收到回执时，通过ID匹配更新状态
// onReceiptReceived: (receiptId) {
//   repository.updateMessageStatus(receiptId, MessageStatus.delivered);
// }
// ```
//
// 注意：服务器可能会添加额外的ID（如MAM归档ID），但不会替换客户端ID。
// =============================================================================
