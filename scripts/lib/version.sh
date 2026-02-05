#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# 版本号管理函数
# ═══════════════════════════════════════════════════════════════════════════════
#
# 依赖变量:
#   - PROJECT_DIR: 项目根目录
#   - BUILD_NUMBER_FILE: .buildnumber 文件路径
#   - BUILD_MODE: 构建模式 (debug/release)
#
# ═══════════════════════════════════════════════════════════════════════════════

# 将 BUILD_MODE 和 SERVER_ENV 映射到 .buildnumber 的环境名
mode_to_env() {
    local build_mode=$1

    # debug 模式总是用 dev 构建号
    if [[ "$build_mode" == "debug" ]]; then
        echo "dev"
        return
    fi

    # release 模式根据 SERVER_ENV 选择
    # 注意：staging 用小构建号，production 用大构建号
    # 这样正式发布的构建号总是比测试版大（Apple 要求递增）
    case "${SERVER_ENV:-production}" in
        production) echo "staging" ;;
        staging) echo "production" ;;
        dev) echo "dev" ;;
        *) echo "staging" ;;
    esac
}

# 从 .buildnumber 读取构建号
get_build_number_from_file() {
    local platform=$1
    local env=$(mode_to_env "$BUILD_MODE")
    local build_key="${platform}_${env}"

    if [[ -f "$BUILD_NUMBER_FILE" ]]; then
        grep "^$build_key=" "$BUILD_NUMBER_FILE" 2>/dev/null | cut -d'=' -f2
    else
        echo ""
    fi
}

# 获取所有平台中最大的构建号
get_max_build_number() {
    local env=$(mode_to_env "$BUILD_MODE")
    local max_build=0

    for platform in android ios macos; do
        local build_key="${platform}_${env}"
        local current=$(grep "^$build_key=" "$BUILD_NUMBER_FILE" 2>/dev/null | cut -d'=' -f2)
        if [[ -n "$current" && "$current" -gt "$max_build" ]]; then
            max_build=$current
        fi
    done

    echo "$max_build"
}

# 同步所有平台的构建号到指定值
sync_build_numbers() {
    local new_build=$1
    local env=$(mode_to_env "$BUILD_MODE")
    local commit=$(get_commit_hash)
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')

    for platform in android ios macos; do
        local build_key="${platform}_${env}"
        if [[ "$OSTYPE" == "darwin"* ]]; then
            sed -i '' "s/^$build_key=.*/$build_key=$new_build/" "$BUILD_NUMBER_FILE"
            sed -i '' "s/^last_update_$build_key=.*/last_update_$build_key=$timestamp,$commit/" "$BUILD_NUMBER_FILE"
        else
            sed -i "s/^$build_key=.*/$build_key=$new_build/" "$BUILD_NUMBER_FILE"
            sed -i "s/^last_update_$build_key=.*/last_update_$build_key=$timestamp,$commit/" "$BUILD_NUMBER_FILE"
        fi
    done
}

# 递增 .buildnumber 中的构建号
increment_build_number() {
    local platform=$1
    local env=$(mode_to_env "$BUILD_MODE")
    local build_key="${platform}_${env}"
    local commit=$(get_commit_hash)
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')

    if [[ ! -f "$BUILD_NUMBER_FILE" ]]; then
        echo "❌ Build 号文件不存在: $BUILD_NUMBER_FILE" >&2
        return 1
    fi

    local current_build=$(grep "^$build_key=" "$BUILD_NUMBER_FILE" | cut -d'=' -f2)
    if [[ -z "$current_build" ]]; then
        echo "❌ 无法读取 $platform $env 的 Build 号" >&2
        return 1
    fi

    local new_build=$((current_build + 1))

    # 更新文件
    if [[ "$OSTYPE" == "darwin"* ]]; then
        sed -i '' "s/^$build_key=.*/$build_key=$new_build/" "$BUILD_NUMBER_FILE"
        sed -i '' "s/^last_update_$build_key=.*/last_update_$build_key=$timestamp,$commit/" "$BUILD_NUMBER_FILE"
    else
        sed -i "s/^$build_key=.*/$build_key=$new_build/" "$BUILD_NUMBER_FILE"
        sed -i "s/^last_update_$build_key=.*/last_update_$build_key=$timestamp,$commit/" "$BUILD_NUMBER_FILE"
    fi

    echo "$new_build"
}

# 获取版本信息
get_version_info() {
    # 返回: version build_num commit
    # 版本号从 pubspec.yaml 读取，构建号从 .buildnumber 读取
    local version=$(grep 'version:' "$PROJECT_DIR/pubspec.yaml" | sed 's/version: //' | cut -d'+' -f1)
    # 优先使用 .buildnumber 中的统一构建号，回退到 pubspec.yaml
    local build_num=$(get_max_build_number)
    if [[ -z "$build_num" || "$build_num" == "0" ]]; then
        build_num=$(grep 'version:' "$PROJECT_DIR/pubspec.yaml" | sed 's/version: //' | cut -d'+' -f2)
    fi
    local commit=$(get_commit_hash)
    echo "$version $build_num $commit"
}
