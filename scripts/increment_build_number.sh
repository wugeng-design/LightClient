#!/bin/bash
# 自动递增 Build 号脚本（支持 iOS 和 macOS 独立管理）
# 用法: ./increment_build_number.sh <平台> <环境>
# 平台: ios, macos
# 环境: production, staging, dev

set -e

# 切换到项目根目录
cd "$(dirname "$0")/.."

# 配置文件路径
BUILD_FILE=".buildnumber"

# 检查参数
if [ -z "$1" ] || [ -z "$2" ]; then
  echo "用法: $0 <平台> <环境>"
  echo ""
  echo "平台选项:"
  echo "  ios    - iOS 平台"
  echo "  macos  - macOS 平台"
  echo ""
  echo "环境选项:"
  echo "  production  - Release 构建 (3 位 Build 号)"
  echo "  staging     - Profile 构建 (4 位 Build 号)"
  echo "  dev         - Debug 构建 (5 位 Build 号)"
  echo ""
  echo "示例:"
  echo "  $0 ios staging"
  echo "  $0 macos production"
  exit 1
fi

PLATFORM="$1"
ENV="$2"

# 验证平台参数
case "$PLATFORM" in
  ios|macos)
    ;;
  *)
    echo "❌ 错误: 无效的平台 '$PLATFORM'"
    echo "   有效选项: ios, macos"
    exit 1
    ;;
esac

# 验证环境参数
case "$ENV" in
  production|staging|dev)
    ;;
  *)
    echo "❌ 错误: 无效的环境 '$ENV'"
    echo "   有效选项: production, staging, dev"
    exit 1
    ;;
esac

# 检查 Build 文件是否存在
if [ ! -f "$BUILD_FILE" ]; then
  echo "❌ 错误: Build 号文件不存在: $BUILD_FILE"
  exit 1
fi

# 构建键名
BUILD_KEY="${PLATFORM}_${ENV}"

# 读取当前 Build 号
CURRENT_BUILD=$(grep "^$BUILD_KEY=" "$BUILD_FILE" | cut -d'=' -f2)

if [ -z "$CURRENT_BUILD" ]; then
  echo "❌ 错误: 无法读取 $PLATFORM $ENV 环境的 Build 号"
  exit 1
fi

# 递增 Build 号
NEW_BUILD=$((CURRENT_BUILD + 1))

# 验证 Build 号范围
case "$ENV" in
  production)
    if [ "$NEW_BUILD" -ge 1000 ]; then
      echo "❌ 错误: Production Build 号超出范围 (100-999)"
      echo "   当前: $CURRENT_BUILD, 新: $NEW_BUILD"
      exit 1
    fi
    ;;
  staging)
    if [ "$NEW_BUILD" -ge 10000 ]; then
      echo "❌ 错误: Staging Build 号超出范围 (1000-9999)"
      echo "   当前: $CURRENT_BUILD, 新: $NEW_BUILD"
      exit 1
    fi
    ;;
  dev)
    if [ "$NEW_BUILD" -ge 100000 ]; then
      echo "❌ 错误: Dev Build 号超出范围 (10000-99999)"
      echo "   当前: $CURRENT_BUILD, 新: $NEW_BUILD"
      exit 1
    fi
    ;;
esac

# 获取 Git commit hash
GIT_COMMIT=$(git rev-parse --short HEAD 2>/dev/null || echo "unknown")
GIT_BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown")

# 更新 Build 文件
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

# 使用 sed 更新 Build 号和时间戳
if [[ "$OSTYPE" == "darwin"* ]]; then
  # macOS
  sed -i '' "s/^$BUILD_KEY=.*/$BUILD_KEY=$NEW_BUILD/" "$BUILD_FILE"
  sed -i '' "s/^last_update_$BUILD_KEY=.*/last_update_$BUILD_KEY=$TIMESTAMP,$GIT_COMMIT/" "$BUILD_FILE"
else
  # Linux
  sed -i "s/^$BUILD_KEY=.*/$BUILD_KEY=$NEW_BUILD/" "$BUILD_FILE"
  sed -i "s/^last_update_$BUILD_KEY=.*/last_update_$BUILD_KEY=$TIMESTAMP,$GIT_COMMIT/" "$BUILD_FILE"
fi

echo "✅ Build 号已递增"
echo ""
echo "平台: $PLATFORM"
echo "环境: $ENV"
echo "旧 Build 号: $CURRENT_BUILD"
echo "新 Build 号: $NEW_BUILD"
echo "Git Commit: $GIT_COMMIT"
echo "Git Branch: $GIT_BRANCH"
echo "更新时间: $TIMESTAMP"
echo ""
echo "💡 下一步:"
echo "   1. 提交 .buildnumber 文件到 Git"
echo "   2. 执行构建命令:"
case "$ENV" in
  production)
    echo "      flutter build $PLATFORM --release --build-number=$NEW_BUILD --dart-define=GIT_COMMIT=$GIT_COMMIT"
    ;;
  staging)
    echo "      flutter build $PLATFORM --profile --build-number=$NEW_BUILD --dart-define=GIT_COMMIT=$GIT_COMMIT"
    ;;
  dev)
    echo "      flutter build $PLATFORM --debug --build-number=$NEW_BUILD --dart-define=GIT_COMMIT=$GIT_COMMIT"
    ;;
esac
echo ""
