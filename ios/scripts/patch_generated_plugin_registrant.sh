#!/bin/bash
# ============================================================================
# iOS Build Phase 脚本：从 GeneratedPluginRegistrant 移除 jpush_flutter
# iOS 使用原生 APNs，不需要极光推送
# ============================================================================
#
# 此脚本会在每次 Xcode 构建时自动运行，确保 jpush_flutter 不会被注册
#
# 配置方法已自动完成，无需手动操作

set -e

# 支持从命令行和 Xcode Build Phase 两种方式调用
if [ -z "$SRCROOT" ]; then
    # 从命令行调用，使用脚本所在目录的父目录
    SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
    SRCROOT="$(dirname "$SCRIPT_DIR")"
fi

REGISTRANT_FILE="${SRCROOT}/Runner/GeneratedPluginRegistrant.m"

echo "📍 Checking: $REGISTRANT_FILE"

if [ ! -f "$REGISTRANT_FILE" ]; then
    echo "⚠️  GeneratedPluginRegistrant.m not found"
    exit 0
fi

# 检查是否包含未注释的 jpush_flutter (注意行首可能有空格)
if grep -q "@import jpush_flutter" "$REGISTRANT_FILE" || grep -E -q "^[[:space:]]*\[JPushPlugin " "$REGISTRANT_FILE"; then
    echo "🔧 Patching GeneratedPluginRegistrant.m to remove jpush_flutter..."

    # 创建临时文件
    TEMP_FILE=$(mktemp)

    # 使用 awk 处理文件
    awk '
        # 匹配 jpush_flutter 的 #if block 开始
        /^#if __has_include\(<jpush_flutter/ {
            print "// jpush_flutter disabled - iOS uses native APNs"
            print "// " $0
            in_jpush_block = 1
            next
        }

        # 在 jpush block 内部，注释所有行直到 #endif
        in_jpush_block && /^#endif/ {
            print "// " $0
            in_jpush_block = 0
            next
        }

        in_jpush_block {
            print "// " $0
            next
        }

        # 注释掉 JPushPlugin 注册行 (支持行首空格)
        /^[[:space:]]*\[JPushPlugin registerWithRegistrar:/ {
            sub(/\[JPushPlugin/, "// [JPushPlugin")
            print $0 " // Disabled: iOS uses native APNs"
            next
        }

        # 其他行原样输出
        { print }
    ' "$REGISTRANT_FILE" > "$TEMP_FILE"

    # 替换原文件
    mv "$TEMP_FILE" "$REGISTRANT_FILE"

    echo "✅ Patched GeneratedPluginRegistrant.m - jpush_flutter disabled"
else
    echo "ℹ️  GeneratedPluginRegistrant.m already patched or jpush_flutter not present"
fi
