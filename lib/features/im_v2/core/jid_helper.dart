/// JID (Jabber ID) utility functions
///
/// Pure functions for parsing and manipulating XMPP JIDs.
/// JID format: [jidLocalpart@]jidDomain[/jidResource]
///
/// 命名规范（RFC 6122）：
/// - fullJid: 完整 JID，含 resource，如 user@server/mobile
/// - bareJid: 裸 JID，不含 resource，如 user@server
/// - jidLocalpart: @ 前面的部分，如 user
/// - jidDomain: 域名部分，如 server.com
/// - jidResource: / 后面的部分，如 mobile
///
/// 群聊特殊命名（XEP-0045 MUC）：
/// - roomBareJid: 群聊裸 JID，如 room@conference.server
/// - occupantFullJid: 群成员完整 JID，如 room@conference.server/nickname
/// - nickname: 群成员昵称（技术上是 jidResource）
///
/// Examples:
/// - user@example.com (bareJid)
/// - user@example.com/mobile (fullJid)
/// - conference.example.com (jidDomain only)
/// - room@conference.example.com/nickname (occupantFullJid)
class JidHelper {
  // Private constructor - all methods are static
  JidHelper._();

  /// Parse a JID string into its components
  ///
  /// Returns a record with (jidLocalpart, jidDomain, jidResource)
  /// Any component may be null if not present
  static ({String? jidLocalpart, String jidDomain, String? jidResource}) parseJid(
    String fullOrBareJid,
  ) {
    if (fullOrBareJid.isEmpty) {
      throw ArgumentError.value(fullOrBareJid, 'fullOrBareJid', 'JID cannot be empty');
    }

    String? jidLocalpart;
    String jidDomain;
    String? jidResource;

    // Extract jidResource (after /)
    final resourceIndex = fullOrBareJid.indexOf('/');
    String jidWithoutResource;

    if (resourceIndex != -1) {
      jidWithoutResource = fullOrBareJid.substring(0, resourceIndex);
      jidResource = fullOrBareJid.substring(resourceIndex + 1);
      if (jidResource.isEmpty) {
        throw ArgumentError.value(
          fullOrBareJid,
          'fullOrBareJid',
          'jidResource cannot be empty if / is present',
        );
      }
    } else {
      jidWithoutResource = fullOrBareJid;
    }

    // Extract jidLocalpart and jidDomain
    final atIndex = jidWithoutResource.indexOf('@');
    if (atIndex != -1) {
      jidLocalpart = jidWithoutResource.substring(0, atIndex);
      jidDomain = jidWithoutResource.substring(atIndex + 1);

      if (jidLocalpart.isEmpty) {
        throw ArgumentError.value(
          fullOrBareJid,
          'fullOrBareJid',
          'jidLocalpart cannot be empty if @ is present',
        );
      }
      if (jidDomain.isEmpty) {
        throw ArgumentError.value(fullOrBareJid, 'fullOrBareJid', 'jidDomain cannot be empty');
      }
    } else {
      jidDomain = jidWithoutResource;
      if (jidDomain.isEmpty) {
        throw ArgumentError.value(fullOrBareJid, 'fullOrBareJid', 'jidDomain cannot be empty');
      }
    }

    return (jidLocalpart: jidLocalpart, jidDomain: jidDomain, jidResource: jidResource);
  }

  /// Extract bareJid (jidLocalpart@jidDomain) from any JID
  ///
  /// Examples:
  /// - user@example.com/mobile → user@example.com
  /// - user@example.com → user@example.com
  /// - conference.example.com → conference.example.com
  static String toBareJid(String fullOrBareJid) {
    final parsed = parseJid(fullOrBareJid);
    if (parsed.jidLocalpart != null) {
      return '${parsed.jidLocalpart}@${parsed.jidDomain}';
    }
    return parsed.jidDomain;
  }

  /// Normalize a JID to lowercase for storage
  ///
  /// XMPP JIDs are case-insensitive for localpart and domain,
  /// so we normalize to lowercase for consistent storage and lookup.
  ///
  /// Examples:
  /// - Room@Conference.Server/Nick → room@conference.server/Nick
  /// - USER@Example.COM → user@example.com
  ///
  /// Note: resource part is NOT lowercased as it's case-sensitive
  static String normalizeJid(String fullOrBareJid) {
    final parsed = parseJid(fullOrBareJid);
    final localpart = parsed.jidLocalpart?.toLowerCase();
    final domain = parsed.jidDomain.toLowerCase();
    final resource = parsed.jidResource; // Keep original case

    return buildFullJid(
      jidLocalpart: localpart,
      jidDomain: domain,
      jidResource: resource,
    );
  }

  /// Normalize a bare JID to lowercase for storage
  ///
  /// Same as normalizeJid but also strips the resource part
  static String normalizeBareJid(String fullOrBareJid) {
    final parsed = parseJid(fullOrBareJid);
    final localpart = parsed.jidLocalpart?.toLowerCase();
    final domain = parsed.jidDomain.toLowerCase();

    if (localpart != null) {
      return '$localpart@$domain';
    }
    return domain;
  }

  /// Get the jidDomain part of a JID
  static String getJidDomain(String fullOrBareJid) {
    return parseJid(fullOrBareJid).jidDomain;
  }

  /// Get the jidLocalpart of a JID (null if not present)
  static String? getJidLocalpart(String fullOrBareJid) {
    return parseJid(fullOrBareJid).jidLocalpart;
  }

  /// Get the jidResource part of a JID (null if not present)
  static String? getJidResource(String fullJid) {
    return parseJid(fullJid).jidResource;
  }

  /// Check if JID has a jidResource part (i.e., is a fullJid)
  static bool hasJidResource(String fullOrBareJid) {
    return fullOrBareJid.contains('/');
  }

  /// Check if JID is a fullJid (has jidResource)
  static bool isFullJid(String jid) {
    return hasJidResource(jid);
  }

  /// Check if JID is a bareJid (no jidResource)
  static bool isBareJid(String jid) {
    return !hasJidResource(jid);
  }

  /// Check if two JIDs are equal (case-insensitive for jidLocalpart and jidDomain)
  ///
  /// Note: jidResource comparison is case-sensitive
  static bool equalsFullJid(String fullJid1, String fullJid2) {
    final p1 = parseJid(fullJid1);
    final p2 = parseJid(fullJid2);

    final localEqual = p1.jidLocalpart?.toLowerCase() == p2.jidLocalpart?.toLowerCase();
    final domainEqual = p1.jidDomain.toLowerCase() == p2.jidDomain.toLowerCase();
    final resourceEqual = p1.jidResource == p2.jidResource;

    return localEqual && domainEqual && resourceEqual;
  }

  /// Check if two JIDs have the same bareJid
  static bool equalsBareJid(String jid1, String jid2) {
    return toBareJid(jid1).toLowerCase() == toBareJid(jid2).toLowerCase();
  }

  /// Check if JID is likely a group/MUC JID (roomBareJid or occupantFullJid)
  ///
  /// Heuristic: jidDomain contains 'conference', 'muc', or 'room'
  static bool isGroupJid(String fullOrBareJid) {
    final jidDomain = getJidDomain(fullOrBareJid).toLowerCase();
    return jidDomain.contains('conference') ||
        jidDomain.contains('muc') ||
        jidDomain.contains('room');
  }

  /// Validate JID format
  ///
  /// Basic validation, not RFC 6122 compliant
  static bool isValidJid(String fullOrBareJid) {
    if (fullOrBareJid.isEmpty) return false;

    // Check for multiple @ or / in wrong places
    final atCount = '@'.allMatches(fullOrBareJid).length;
    final slashCount = '/'.allMatches(fullOrBareJid).length;

    if (atCount > 1 || slashCount > 1) return false;

    // / should come after @
    if (atCount == 1 && slashCount == 1) {
      final atIndex = fullOrBareJid.indexOf('@');
      final slashIndex = fullOrBareJid.indexOf('/');
      if (slashIndex < atIndex) return false;
    }

    try {
      parseJid(fullOrBareJid);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Create a fullJid from components
  static String buildFullJid({
    String? jidLocalpart,
    required String jidDomain,
    String? jidResource,
  }) {
    if (jidDomain.isEmpty) {
      throw ArgumentError.value(jidDomain, 'jidDomain', 'jidDomain cannot be empty');
    }

    final buffer = StringBuffer();

    if (jidLocalpart != null && jidLocalpart.isNotEmpty) {
      buffer.write(jidLocalpart);
      buffer.write('@');
    }

    buffer.write(jidDomain);

    if (jidResource != null && jidResource.isNotEmpty) {
      buffer.write('/');
      buffer.write(jidResource);
    }

    return buffer.toString();
  }

  /// Add or replace jidResource in a JID, returning a fullJid
  static String withJidResource(String bareJid, String jidResource) {
    final parsed = parseJid(bareJid);
    return buildFullJid(
      jidLocalpart: parsed.jidLocalpart,
      jidDomain: parsed.jidDomain,
      jidResource: jidResource,
    );
  }

  /// Remove jidResource from a JID (equivalent to toBareJid)
  static String withoutJidResource(String fullJid) => toBareJid(fullJid);

  /// Extract nickname from MUC occupantFullJid
  ///
  /// Example: room@conference.example.com/nickname → nickname
  static String? getNickname(String occupantFullJid) {
    return getJidResource(occupantFullJid);
  }

  /// Check if JID is an occupantFullJid (group JID with jidResource)
  static bool isOccupantFullJid(String jid) {
    return isGroupJid(jid) && hasJidResource(jid);
  }

  // ===========================================================================
  // Debug 校验方法（仅在 debug 模式下生效）
  // ===========================================================================

  /// 校验参数确实是 bareJid（不含 resource）
  ///
  /// 在 debug 模式下，如果传入 fullJid 会抛出 AssertionError。
  /// 在 release 模式下不执行任何操作。
  ///
  /// 用法：
  /// ```dart
  /// void doSomething(String userBareJid) {
  ///   JidHelper.assertBareJid(userBareJid, 'userBareJid');
  ///   // ...
  /// }
  /// ```
  static void assertBareJid(String jid, [String? paramName]) {
    assert(() {
      if (hasJidResource(jid)) {
        final name = paramName ?? 'jid';
        throw AssertionError(
          'JID 格式错误: 参数 "$name" 应该是 bareJid（不含 resource），'
          '但收到了 fullJid: "$jid"。'
          '\n期望格式: user@domain'
          '\n实际格式: user@domain/resource',
        );
      }
      return true;
    }());
  }

  /// 校验参数确实是 fullJid（含 resource）
  ///
  /// 在 debug 模式下，如果传入 bareJid 会抛出 AssertionError。
  /// 在 release 模式下不执行任何操作。
  static void assertFullJid(String jid, [String? paramName]) {
    assert(() {
      if (!hasJidResource(jid)) {
        final name = paramName ?? 'jid';
        throw AssertionError(
          'JID 格式错误: 参数 "$name" 应该是 fullJid（含 resource），'
          '但收到了 bareJid: "$jid"。'
          '\n期望格式: user@domain/resource'
          '\n实际格式: user@domain',
        );
      }
      return true;
    }());
  }

  /// 校验参数是有效的 JID 格式
  ///
  /// 在 debug 模式下，如果格式无效会抛出 AssertionError。
  static void assertValidJid(String jid, [String? paramName]) {
    assert(() {
      if (!isValidJid(jid)) {
        final name = paramName ?? 'jid';
        throw AssertionError(
          'JID 格式错误: 参数 "$name" 不是有效的 JID: "$jid"',
        );
      }
      return true;
    }());
  }

  /// 校验参数是群聊 JID（roomBareJid 或 occupantFullJid）
  static void assertGroupJid(String jid, [String? paramName]) {
    assert(() {
      if (!isGroupJid(jid)) {
        final name = paramName ?? 'jid';
        throw AssertionError(
          'JID 格式错误: 参数 "$name" 应该是群聊 JID（domain 含 conference/muc/room），'
          '但收到: "$jid"',
        );
      }
      return true;
    }());
  }

  /// 校验参数已规范化（小写）
  ///
  /// 在 debug 模式下，如果 localpart 或 domain 含大写字母会抛出 AssertionError。
  static void assertNormalized(String jid, [String? paramName]) {
    assert(() {
      final normalized = normalizeBareJid(jid);
      final bare = toBareJid(jid);
      if (bare != normalized) {
        final name = paramName ?? 'jid';
        throw AssertionError(
          'JID 未规范化: 参数 "$name" 应该已小写化，'
          '\n收到: "$jid"'
          '\n期望: "$normalized"',
        );
      }
      return true;
    }());
  }

  // ===========================================================================
  // 班级群检测（AriseEdx 业务逻辑）
  // ===========================================================================

  /// 班级群 JID 正则表达式
  ///
  /// 格式: classXX@domain（XX 是数字，表示 classId）
  /// 例如: class123@conference.example.com
  static final _classGroupPattern = RegExp(r'^class(\d+)@', caseSensitive: false);

  /// 检测是否是班级群 JID
  ///
  /// 格式: classXX@domain（XX 是数字）
  /// 例如: class123@conference.example.com → true
  ///
  /// [bareJid] 群组的 bareJid（roomBareJid）
  /// 返回 true 如果匹配班级群格式
  static bool isClassGroupJid(String bareJid) {
    final normalized = normalizeBareJid(bareJid);
    return _classGroupPattern.hasMatch(normalized);
  }

  /// 从班级群 JID 提取 classId
  ///
  /// 格式: classXX@domain（XX 是 classId）
  /// 例如: class123@conference.example.com → "123"
  ///
  /// [bareJid] 群组的 bareJid（roomBareJid）
  /// 返回 classId 字符串，如果不是班级群则返回 null
  static String? extractClassId(String bareJid) {
    final normalized = normalizeBareJid(bareJid);
    final match = _classGroupPattern.firstMatch(normalized);
    return match?.group(1);
  }

  // ===========================================================================
  // 向后兼容的别名（已废弃，将在未来版本移除）
  // ===========================================================================

  @Deprecated('Use parseJid() instead')
  static ({String? localpart, String domain, String? resource}) parse(String jid) {
    final result = parseJid(jid);
    return (localpart: result.jidLocalpart, domain: result.jidDomain, resource: result.jidResource);
  }

  @Deprecated('Use toBareJid() instead')
  static String toBare(String jid) => toBareJid(jid);

  @Deprecated('Use getJidDomain() instead')
  static String getDomain(String jid) => getJidDomain(jid);

  @Deprecated('Use getJidLocalpart() instead')
  static String? getLocalpart(String jid) => getJidLocalpart(jid);

  @Deprecated('Use getJidResource() instead')
  static String? getResource(String jid) => getJidResource(jid);

  @Deprecated('Use hasJidResource() instead')
  static bool hasResource(String jid) => hasJidResource(jid);

  @Deprecated('Use equalsFullJid() instead')
  static bool equals(String jid1, String jid2) => equalsFullJid(jid1, jid2);

  @Deprecated('Use equalsBareJid() instead')
  static bool isSameBare(String jid1, String jid2) => equalsBareJid(jid1, jid2);

  @Deprecated('Use isValidJid() instead')
  static bool isValid(String jid) => isValidJid(jid);

  @Deprecated('Use buildFullJid() instead')
  static String build({String? localpart, required String domain, String? resource}) =>
      buildFullJid(jidLocalpart: localpart, jidDomain: domain, jidResource: resource);

  @Deprecated('Use withJidResource() instead')
  static String withResource(String jid, String resource) => withJidResource(jid, resource);

  @Deprecated('Use withoutJidResource() instead')
  static String withoutResource(String jid) => withoutJidResource(jid);

  @Deprecated('Use getNickname() instead')
  static String? getMucNickname(String jid) => getNickname(jid);

  @Deprecated('Use isOccupantFullJid() instead')
  static bool isMucOccupant(String jid) => isOccupantFullJid(jid);
}
