#!/bin/bash
# iOS 构建前脚本：移除 jpush_flutter
# iOS 使用原生 APNs，不需要极光推送

set -e

PROJECT_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
IOS_DIR="$PROJECT_ROOT/ios"

echo "🔧 Removing jpush_flutter from iOS build..."

# 1. 从 .flutter-plugins-dependencies 移除 jpush_flutter (iOS 部分)
DEPS_FILE="$PROJECT_ROOT/.flutter-plugins-dependencies"
if [ -f "$DEPS_FILE" ]; then
    # 使用 python3 修改 JSON
    python3 << 'EOF'
import json
import sys

deps_file = sys.argv[1] if len(sys.argv) > 1 else '.flutter-plugins-dependencies'

try:
    with open(deps_file, 'r') as f:
        deps = json.load(f)

    if 'plugins' in deps and 'ios' in deps['plugins']:
        original_count = len(deps['plugins']['ios'])
        deps['plugins']['ios'] = [p for p in deps['plugins']['ios'] if p.get('name') != 'jpush_flutter']

        if len(deps['plugins']['ios']) < original_count:
            with open(deps_file, 'w') as f:
                json.dump(deps, f)
            print("✅ Removed jpush_flutter from iOS plugins list")
        else:
            print("ℹ️  jpush_flutter not found in iOS plugins")
except Exception as e:
    print(f"⚠️  Error: {e}")
EOF
fi

# 2. 移除 symlink
JPUSH_SYMLINK="$IOS_DIR/.symlinks/plugins/jpush_flutter"
if [ -L "$JPUSH_SYMLINK" ] || [ -d "$JPUSH_SYMLINK" ]; then
    rm -rf "$JPUSH_SYMLINK"
    echo "✅ Removed jpush_flutter symlink"
fi

# 3. 重新生成 GeneratedPluginRegistrant
# 这需要在 flutter build 过程中自动处理

echo "🎉 Done! Run 'cd ios && pod install' to complete."
