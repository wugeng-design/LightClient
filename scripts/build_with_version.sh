#!/bin/bash
# 带版本管理的构建脚本（支持 iOS 和 macOS）
# 自动递增 Build 号、获取 Git commit 并构建
# 用法: ./build_with_version.sh <平台> <环境>

set -e

# 切换到项目根目录
cd "$(dirname "$0")/.."

# 检查参数
if [ -z "$1" ] || [ -z "$2" ]; then
  echo "🏗️  Flutter 构建脚本（带版本管理）"
  echo "========================================"
  echo ""
  echo "用法: $0 <平台> <环境>"
  echo ""
  echo "平台选项:"
  echo "  ios    - iOS 平台"
  echo "  macos  - macOS 平台"
  echo ""
  echo "环境选项:"
  echo "  production  - Release 构建 (3 位 Build 号: 100-999)"
  echo "  staging     - Profile 构建 (4 位 Build 号: 1000-9999)"
  echo "  dev         - Debug 构建 (5 位 Build 号: 10000-99999)"
  echo ""
  echo "示例:"
  echo "  $0 ios staging       # 构建 iOS Staging 环境"
  echo "  $0 macos production  # 构建 macOS Production 环境"
  exit 1
fi

PLATFORM="$1"
ENV="$2"

# 验证平台
case "$PLATFORM" in
  ios|macos)
    ;;
  *)
    echo "❌ 错误: 无效的平台 '$PLATFORM'"
    exit 1
    ;;
esac

# 验证环境并设置构建模式
case "$ENV" in
  production)
    BUILD_MODE="release"
    CONFIGURATION="Release"
    ;;
  staging)
    BUILD_MODE="profile"
    CONFIGURATION="Profile"
    ;;
  dev)
    BUILD_MODE="debug"
    CONFIGURATION="Debug"
    ;;
  *)
    echo "❌ 错误: 无效的环境 '$ENV'"
    exit 1
    ;;
esac

echo "🏗️  构建 $PLATFORM $ENV 环境"
echo "========================================"
echo ""

# 1. 递增 Build 号
echo "1️⃣  递增 Build 号..."
scripts/increment_build_number.sh "$PLATFORM" "$ENV"
BUILD_NUMBER=$(scripts/get_build_number.sh "$PLATFORM" "$ENV")

# 获取 Git 信息
GIT_COMMIT=$(git rev-parse --short HEAD 2>/dev/null || echo "unknown")
GIT_BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown")

echo ""

# 2. 清理（可选）
read -p "是否清理构建缓存? (y/N): " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
  echo "2️⃣  清理构建缓存..."
  flutter clean > /dev/null 2>&1
  echo "   ✅ 完成"
else
  echo "2️⃣  跳过清理"
fi
echo ""

# 3. 获取依赖
echo "3️⃣  获取依赖..."
flutter pub get > /dev/null 2>&1
echo "   ✅ 完成"
echo ""

# 4. 安装 Pods (仅 iOS/macOS)
echo "4️⃣  安装 CocoaPods..."
if [ "$PLATFORM" = "ios" ]; then
  cd ios && pod install > /dev/null 2>&1 && cd ..
elif [ "$PLATFORM" = "macos" ]; then
  cd macos && pod install > /dev/null 2>&1 && cd ..
fi
echo "   ✅ 完成"
echo ""

# 5. 构建
echo "5️⃣  开始构建 ($BUILD_MODE 模式, Build 号: $BUILD_NUMBER, Commit: $GIT_COMMIT)..."
echo ""

# 构建命令
DART_DEFINES="--dart-define=GIT_COMMIT=$GIT_COMMIT --dart-define=GIT_BRANCH=$GIT_BRANCH"

# 苹果审核模式：禁用 IM Debug 功能
# 用法: APPLE_REVIEW=1 scripts/build_with_version.sh ios staging
if [ "$APPLE_REVIEW" = "1" ]; then
  echo "⚠️  苹果审核模式：IM Debug 功能已禁用"
  DART_DEFINES="$DART_DEFINES --dart-define=APPLE_REVIEW_MODE=true"
fi

if [ "$BUILD_MODE" = "release" ]; then
  flutter build $PLATFORM --release --build-number="$BUILD_NUMBER" $DART_DEFINES --no-codesign
elif [ "$BUILD_MODE" = "profile" ]; then
  flutter build $PLATFORM --profile --build-number="$BUILD_NUMBER" $DART_DEFINES --no-codesign
else
  flutter build $PLATFORM --debug --build-number="$BUILD_NUMBER" $DART_DEFINES --no-codesign
fi

echo ""
echo "========================================"
echo "✅ 构建完成！"
echo ""
echo "📋 构建信息:"
echo "   平台: $PLATFORM"
echo "   环境: $ENV"
echo "   Build 号: $BUILD_NUMBER"
echo "   构建模式: $BUILD_MODE"
echo "   Git Commit: $GIT_COMMIT"
echo "   Git Branch: $GIT_BRANCH"
echo ""
echo "📦 产物位置:"
if [ "$PLATFORM" = "ios" ]; then
  echo "   build/ios/iphoneos/Runner.app"
else
  echo "   build/macos/Build/Products/$CONFIGURATION/Runner.app"
fi
echo ""
echo "🔍 验证构建:"
if [ "$PLATFORM" = "ios" ]; then
  echo "   scripts/verify_build_config.sh build/ios/iphoneos/Runner.app"
else
  echo "   scripts/verify_build_config.sh build/macos/Build/Products/$CONFIGURATION/Runner.app"
fi
echo ""
echo "📝 下一步:"
echo "   1. 验证构建配置"
echo "   2. 提交 .buildnumber 到 Git"
echo "   3. 在 Xcode 中 Archive（Product → Archive）"
echo ""
