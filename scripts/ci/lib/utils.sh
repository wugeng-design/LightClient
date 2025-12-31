#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# 通用工具函数
# ═══════════════════════════════════════════════════════════════════════════════

# 颜色定义 (如果未定义)
: "${RED:=\033[0;31m}"
: "${GREEN:=\033[0;32m}"
: "${YELLOW:=\033[1;33m}"
: "${BLUE:=\033[0;34m}"
: "${CYAN:=\033[0;36m}"
: "${NC:=\033[0m}"

# ─────────────────────────────────────────────────────────────────────────────
# 全局锁 - 防止脚本重复运行
# ─────────────────────────────────────────────────────────────────────────────
acquire_lock() {
    mkdir -p "$PID_DIR"

    # 检查是否有正在运行的后台构建
    local running_builds=""
    for platform in android ios macos; do
        local pid_file="$PID_DIR/${platform}.pid"
        if [[ -f "$pid_file" ]]; then
            local pid
            pid=$(cat "$pid_file" 2>/dev/null)
            if [[ -n "$pid" ]] && ps -p "$pid" > /dev/null 2>&1; then
                local elapsed
                elapsed=$(ps -o etime= -p "$pid" 2>/dev/null | xargs)
                running_builds="$running_builds\n    ${YELLOW}$platform${NC} (PID: $pid, 运行: $elapsed)"
            fi
        fi
    done

    if [[ -n "$running_builds" ]]; then
        echo ""
        echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo -e "${RED}  ⚠️  已有构建正在运行!${NC}"
        echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo ""
        echo -e "  正在运行的构建:$running_builds"
        echo ""
        echo -e "  ${CYAN}操作建议:${NC}"
        echo -e "    查看状态: ./scripts/ci/quick_build.sh status"
        echo -e "    查看日志: ./scripts/ci/quick_build.sh logs <platform>"
        echo -e "    停止构建: ./scripts/ci/quick_build.sh kill"
        echo ""
        exit 1
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# Git 信息获取
# ─────────────────────────────────────────────────────────────────────────────
get_commit_hash() {
    # 获取短 commit hash (7位)
    git -C "$PROJECT_DIR" rev-parse --short=7 HEAD 2>/dev/null || echo "unknown"
}

get_git_branch() {
    git -C "$PROJECT_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown"
}

# ─────────────────────────────────────────────────────────────────────────────
# 通知和输出
# ─────────────────────────────────────────────────────────────────────────────
notify() {
    local title="$1"
    local message="$2"
    local sound="${3:-default}"

    # macOS 通知
    if [[ "$(uname)" == "Darwin" ]]; then
        osascript -e "display notification \"$message\" with title \"$title\" sound name \"$sound\"" 2>/dev/null || true
    fi
}

print_status() {
    echo -e "${CYAN}[$1]${NC} $2"
}

# ─────────────────────────────────────────────────────────────────────────────
# 包名生成
# 依赖: BUILD_VERSION, BUILD_NUM (由 prepare_build_context 设置)
# ─────────────────────────────────────────────────────────────────────────────
generate_package_name() {
    local platform=$1
    local mode=$2
    local env=$3
    local sign_type=$4  # android: signed/unsigned, ios: adhoc/appstore, macos: devid/unsigned

    # 使用构建上下文中的版本信息 (优先) 或从 pubspec.yaml 读取 (兜底)
    local version="${BUILD_VERSION:-}"
    local build_num="${BUILD_NUM:-}"

    if [[ -z "$version" ]]; then
        version=$(grep 'version:' "$PROJECT_DIR/pubspec.yaml" | sed 's/version: //' | cut -d'+' -f1 | tr -d ' ')
    fi
    if [[ -z "$build_num" ]]; then
        build_num=$(grep 'version:' "$PROJECT_DIR/pubspec.yaml" | sed 's/version: //' | cut -d'+' -f2 | tr -d ' ')
    fi

    local commit="${BUILD_COMMIT:-$(get_commit_hash)}"

    # 格式: AriseEdx-1.0.0+109-abc1234-release-prod-signed
    echo "AriseEdx-${version}+${build_num}-${commit}-${mode}-${env}-${sign_type}"
}

# ─────────────────────────────────────────────────────────────────────────────
# 批次输出目录 (all 模式)
# ─────────────────────────────────────────────────────────────────────────────
setup_batch_output_dir() {
    local build_num=$1
    local mode=$2
    local env=$3

    # 获取版本和 commit
    local version=$(grep 'version:' "$PROJECT_DIR/pubspec.yaml" | sed 's/version: //' | cut -d'+' -f1 | tr -d ' ')
    local commit=$(get_commit_hash)

    # 目录名: 1.0.0+112-abc1234-release-prod
    local batch_name="${version}+${build_num}-${commit}-${mode}-${env}"
    BUILD_DIR="$PROJECT_DIR/build_output/${batch_name}"

    mkdir -p "$BUILD_DIR"
    echo -e "${CYAN}📂 输出目录: build_output/${batch_name}/${NC}"
}
