#!/bin/bash
# 获取当前 Build 号脚本（支持 iOS 和 macOS 独立管理）
# 用法: ./get_build_number.sh <平台> <环境>
# 平台: ios, macos
# 环境: production, staging, dev

set -e

# 切换到项目根目录
cd "$(dirname "$0")/.."

BUILD_FILE=".buildnumber"

if [ -z "$1" ] || [ -z "$2" ]; then
  echo "用法: $0 <平台> <环境>" >&2
  echo "平台: ios, macos" >&2
  echo "环境: production, staging, dev" >&2
  exit 1
fi

PLATFORM="$1"
ENV="$2"

# 验证平台
case "$PLATFORM" in
  ios|macos)
    ;;
  *)
    echo "错误: 无效的平台 '$PLATFORM'" >&2
    exit 1
    ;;
esac

# 验证环境
case "$ENV" in
  production|staging|dev)
    ;;
  *)
    echo "错误: 无效的环境 '$ENV'" >&2
    exit 1
    ;;
esac

# 读取 Build 号
if [ ! -f "$BUILD_FILE" ]; then
  echo "错误: Build 号文件不存在" >&2
  exit 1
fi

BUILD_KEY="${PLATFORM}_${ENV}"
BUILD_NUMBER=$(grep "^$BUILD_KEY=" "$BUILD_FILE" | cut -d'=' -f2)

if [ -z "$BUILD_NUMBER" ]; then
  echo "错误: 无法读取 Build 号" >&2
  exit 1
fi

echo "$BUILD_NUMBER"
