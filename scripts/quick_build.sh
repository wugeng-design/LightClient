#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# AriseEdx 快速后台打包脚本
# ═══════════════════════════════════════════════════════════════════════════════
#
# 特点:
#   - 后台运行，不阻塞开发
#   - 并行构建多平台
#   - 统一使用 release 模式分发
#   - --internal 控制调试功能显示
#   - 支持自动递增构建号 (--increment)
#
# 用法:
#   ./scripts/quick_build.sh                  # 交互式
#   ./scripts/quick_build.sh all --release --internal  # 内测包
#   ./scripts/quick_build.sh all --release    # 正式发布
#   ./scripts/quick_build.sh status           # 查看构建状态
#
# 构建模式:
#   --debug      本地调试 (不可分发)
#   --release    分发包 (默认)
#
# 分发渠道:
#   --internal   内测 (显示调试功能、环境切换)
#   默认         正式发布 (隐藏调试功能)
#
# iOS 签名:
#   --adhoc      Ad Hoc (限注册设备)
#   --appstore   App Store / TestFlight
#   --upload     构建后上传 TestFlight
#
# macOS 签名:
#   --devid      Developer ID (任何人可安装)
#   --xcode      只编译，用 Xcode 完成签名公证
#
# ═══════════════════════════════════════════════════════════════════════════════

set -e

# 解析脚本真实路径（处理符号链接）
SCRIPT_PATH="$0"
while [[ -L "$SCRIPT_PATH" ]]; do
    SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
    SCRIPT_PATH="$(readlink "$SCRIPT_PATH")"
    # 如果是相对路径，需要基于符号链接所在目录解析
    [[ "$SCRIPT_PATH" != /* ]] && SCRIPT_PATH="$SCRIPT_DIR/$SCRIPT_PATH"
done
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/build_output"
LOG_DIR="$PROJECT_DIR/.build_logs"
PID_DIR="$PROJECT_DIR/.build_pids"

# 颜色
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# 默认
BUILD_MODE="release"
SERVER_ENV="dev"  # 本地打包默认用开发环境，避免污染生产
DIST_CHANNEL="appstore"  # 分发渠道: internal(内测) / appstore(发布)
AUTO_INCREMENT=false  # 是否自动递增构建号 (从 .buildnumber)
BUILD_NUMBER_FILE="$PROJECT_DIR/.buildnumber"
FORCE_DEVID=false  # macOS: 强制使用 Developer ID 签名
FORCE_DIST=""      # iOS: 强制分发签名 (adhoc/appstore)，空表示按 Flutter 模式自动选择
AUTO_UPLOAD=false  # 构建完成后自动上传到 TestFlight
AUTO_NOTARIZE=false  # macOS: 构建完成后自动公证
XCODE_HANDOFF=false  # macOS: 只编译，后续用 Xcode 签名公证
SYNC_BUILD_NUM=""  # 同步的构建号 (all 模式使用)

# App Store Connect API 配置 (用于 TestFlight 上传)
# 配置方式: 在 ~/.asc_api_key/ 目录下放置:
#   - key_id.txt      (API Key ID)
#   - issuer_id.txt   (Issuer ID)
#   - AuthKey_XXX.p8  (私钥文件)
# 或设置环境变量: ASC_API_KEY, ASC_API_ISSUER, ASC_API_KEY_PATH
ASC_CONFIG_DIR="$HOME/.asc_api_key"

# ─────────────────────────────────────────────────────────────────────────────
# 加载库文件
# ─────────────────────────────────────────────────────────────────────────────
LIB_DIR="$SCRIPT_DIR/lib"
if [[ -d "$LIB_DIR" ]]; then
    source "$LIB_DIR/utils.sh"
    source "$LIB_DIR/version.sh"
    source "$LIB_DIR/signing.sh"
    source "$LIB_DIR/build.sh"
    source "$LIB_DIR/package.sh"
    source "$LIB_DIR/checks.sh"
    source "$LIB_DIR/ui.sh"
fi

# 工具函数已移至 lib/ 目录:
# - lib/utils.sh: acquire_lock, get_commit_hash, get_git_branch, notify, print_status, generate_package_name
# - lib/version.sh: mode_to_env, get_build_number_from_file, get_max_build_number, sync_build_numbers, increment_build_number, get_version_info
# - lib/signing.sh: prepare_export_options, check_asc_config, get_asc_config, upload_to_testflight, setup_asc_api, get_latest_devid_cert

# ─────────────────────────────────────────────────────────────────────────────
# 单平台构建函数 (后台执行)
# 使用 lib/build.sh 和 lib/package.sh 的模块化函数
# ─────────────────────────────────────────────────────────────────────────────
build_platform() {
    local platform=$1
    local mode=$2
    local log_file="$LOG_DIR/${platform}_build.log"
    local pid_file="$PID_DIR/${platform}.pid"

    mkdir -p "$BUILD_DIR" "$LOG_DIR" "$PID_DIR"
    cd "$PROJECT_DIR"

    # ─────────────────────────────────────────────────────────────
    # 阶段 1: 准备构建上下文
    # ─────────────────────────────────────────────────────────────
    if ! prepare_build_context "$platform" "$mode" "$log_file"; then
        rm -f "$pid_file"
        return 1
    fi

    write_build_header "$platform" "$mode" "$log_file"
    local start_time=$(date +%s)
    local success=false

    # ─────────────────────────────────────────────────────────────
    # 阶段 2: Flutter 编译
    # ─────────────────────────────────────────────────────────────
    case $platform in
        android)
            if flutter_build_android "$mode" "$log_file"; then
                # 阶段 3: 打包
                package_android "$BUILD_OUTPUT_PATH" "$mode" "$log_file"
                success=true
            fi
            ;;

        ios)
            if flutter_build_ios "$mode" "$log_file"; then
                # 阶段 3: 打包
                package_ios "$BUILD_OUTPUT_PATH" "$BUILD_OUTPUT_TYPE" "$mode" "$log_file"
                success=true
            fi
            ;;

        macos)
            if flutter_build_macos "$mode" "$log_file"; then
                # 阶段 3: 签名 + 打包
                if [[ -d "$BUILD_OUTPUT_PATH" ]]; then
                    package_macos "$BUILD_OUTPUT_PATH" "$mode" "$log_file"
                    success=true
                fi
            fi
            ;;
    esac

    # ─────────────────────────────────────────────────────────────
    # 阶段 4: 完成
    # ─────────────────────────────────────────────────────────────
    local duration=$(write_build_footer "$start_time" "$log_file")
    rm -f "$pid_file"
    send_build_notification "$platform" "$success" "$duration" "$mode"
}

# pre_build_check 已移至 lib/checks.sh

# ─────────────────────────────────────────────────────────────────────────────
# 启动后台构建
# ─────────────────────────────────────────────────────────────────────────────
start_build() {
    local platform=$1
    local mode=$2
    local pid_file="$PID_DIR/${platform}.pid"

    mkdir -p "$PID_DIR"

    # 检查是否已在构建
    if [[ -f "$pid_file" ]]; then
        local existing_pid=$(cat "$pid_file")
        if ps -p "$existing_pid" > /dev/null 2>&1; then
            echo -e "${YELLOW}⚠️  $platform 正在构建中 (PID: $existing_pid)${NC}"
            return
        fi
    fi

    # 构建前检查 (使用 || true 防止 set -e 导致脚本退出)
    local check_result=0
    pre_build_check "$platform" "$mode" || check_result=$?

    if [[ $check_result -ne 0 ]]; then
        echo ""
        echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo -e "${YELLOW}  构建检查未通过，但你仍可以继续尝试${NC}"
        echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo ""
        echo -e "  ${CYAN}说明:${NC}"
        if [[ "$platform" == "macos" ]]; then
            echo -e "    • Debug 模式需要同事的 Mac 安装 Development Provisioning Profile"
            echo -e "    • 或改用 ${GREEN}--release${NC} 模式 (任何人可安装，需 Developer ID)"
            echo ""
            echo -e "  ${CYAN}如何让同事安装 Debug 包:${NC}"
            echo -e "    1. 你发送 .provisionprofile 文件给同事"
            echo -e "    2. 同事双击安装 Provisioning Profile"
            echo -e "    3. 然后才能运行你的 .app"
            echo ""
            echo -e "  ${CYAN}Provisioning Profile 文件位置:${NC}"
            echo -e "    ~/Library/Developer/Xcode/UserData/Provisioning Profiles/"
        else
            echo -e "    • 构建可能因签名问题失败"
            echo -e "    • 建议先运行: ./scripts/quick_build.sh check"
        fi
        echo ""
        read -r -p "  是否继续构建？[y/N]: " confirm
        if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
            echo -e "${RED}已取消${NC}"
            return 1
        fi
        echo ""
    fi

    echo -e "${GREEN}🚀 启动 $platform 后台构建 ($mode 模式)...${NC}"

    # 后台启动
    (build_platform "$platform" "$mode") &
    local pid=$!
    echo $pid > "$pid_file"

    echo -e "${CYAN}   PID: $pid | 日志: ./scripts/quick_build.sh logs $platform${NC}"
}

# ─────────────────────────────────────────────────────────────────────────────
# 查看状态
# ─────────────────────────────────────────────────────────────────────────────
show_status() {
    echo ""
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  构建状态                                                         ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""

    for platform in android ios macos; do
        local pid_file="$PID_DIR/${platform}.pid"
        local log_file="$LOG_DIR/${platform}_build.log"

        if [[ -f "$pid_file" ]]; then
            local pid=$(cat "$pid_file")
            if ps -p "$pid" > /dev/null 2>&1; then
                # 正在运行
                local elapsed=$(ps -o etime= -p "$pid" | xargs)
                echo -e "  ${YELLOW}🔄 $platform${NC}: 构建中... (PID: $pid, 已运行: $elapsed)"

                # 显示最后一行日志
                if [[ -f "$log_file" ]]; then
                    local last_line=$(tail -1 "$log_file" | cut -c1-60)
                    echo -e "     ${CYAN}└─ $last_line${NC}"
                fi
            else
                rm -f "$pid_file"
                # 已完成，检查结果
                if [[ -f "$log_file" ]] && grep -q "✅" "$log_file"; then
                    echo -e "  ${GREEN}✅ $platform${NC}: 构建成功"
                else
                    echo -e "  ${RED}❌ $platform${NC}: 构建失败"
                fi
            fi
        else
            echo -e "  ${NC}⚪ $platform${NC}: 未运行"
        fi
    done

    echo ""

    # 显示已有产物
    local base_dir="$PROJECT_DIR/build_output"
    if [[ -d "$base_dir" ]]; then
        local has_output=false

        # 先显示批次目录 (按时间倒序)
        for batch_dir in $(ls -dt "$base_dir"/*/ 2>/dev/null | head -5); do
            if [[ -d "$batch_dir" ]]; then
                has_output=true
                local batch_name=$(basename "$batch_dir")
                local file_count=$(ls "$batch_dir" 2>/dev/null | wc -l | xargs)
                echo -e "${BLUE}📦 ${batch_name}/${NC} (${file_count} 个文件)"
                for file in "$batch_dir"/*; do
                    if [[ -f "$file" ]]; then
                        local size=$(du -h "$file" | cut -f1)
                        echo -e "  ${CYAN}$(basename "$file")${NC} ($size)"
                    fi
                done
                echo ""
            fi
        done

        # 再显示根目录的散落文件 (排除 .DS_Store)
        local loose_files=$(find "$base_dir" -maxdepth 1 -type f ! -name ".DS_Store" 2>/dev/null)
        if [[ -n "$loose_files" ]]; then
            has_output=true
            echo -e "${BLUE}📦 其他产物:${NC}"
            echo "$loose_files" | while read file; do
                local size=$(du -h "$file" | cut -f1)
                local mtime=$(stat -f "%Sm" -t "%m-%d %H:%M" "$file" 2>/dev/null)
                echo -e "  ${CYAN}$(basename "$file")${NC} ($size) - $mtime"
            done
        fi

        [[ "$has_output" == "false" ]] && echo -e "${YELLOW}暂无构建产物${NC}"
    fi

    echo ""
}

# ─────────────────────────────────────────────────────────────────────────────
# 查看日志
# ─────────────────────────────────────────────────────────────────────────────
show_logs() {
    local platform=$1
    local log_file="$LOG_DIR/${platform}_build.log"

    if [[ -f "$log_file" ]]; then
        echo -e "${BLUE}═══ $platform 构建日志 ═══${NC}"
        echo ""

        # 检查是否正在运行
        local pid_file="$PID_DIR/${platform}.pid"
        if [[ -f "$pid_file" ]]; then
            local pid=$(cat "$pid_file")
            if ps -p "$pid" > /dev/null 2>&1; then
                echo -e "${YELLOW}(实时日志，Ctrl+C 退出)${NC}"
                echo ""
                tail -f "$log_file"
            else
                cat "$log_file"
            fi
        else
            cat "$log_file"
        fi
    else
        echo -e "${RED}未找到 $platform 的构建日志${NC}"
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# 停止所有构建
# ─────────────────────────────────────────────────────────────────────────────
kill_builds() {
    echo -e "${YELLOW}停止所有构建...${NC}"

    for platform in android ios macos; do
        local pid_file="$PID_DIR/${platform}.pid"
        if [[ -f "$pid_file" ]]; then
            local pid=$(cat "$pid_file")
            if ps -p "$pid" > /dev/null 2>&1; then
                kill -9 "$pid" 2>/dev/null || true
                echo -e "  ${RED}已停止 $platform (PID: $pid)${NC}"
            fi
            rm -f "$pid_file"
        fi
    done

    echo -e "${GREEN}✅ 完成${NC}"
}

# check_signing 已移至 lib/checks.sh

# check_device, quick_verify 已移至 lib/checks.sh
# UI 函数已移至 lib/ui.sh

# ─────────────────────────────────────────────────────────────────────────────
# 主入口
# ─────────────────────────────────────────────────────────────────────────────
main() {
    mkdir -p "$LOG_DIR" "$PID_DIR"

    # 延迟执行的命令（先解析所有选项，最后执行）
    local PENDING_COMMAND=""
    local PENDING_ARGS=""

    # 解析参数
    while [[ $# -gt 0 ]]; do
        case $1 in
            --debug)
                BUILD_MODE="debug"
                shift
                ;;
            --profile)
                # 已废弃: profile 模式仅用于本地性能分析，不用于分发
                # 内测请用: --release --internal
                echo -e "${YELLOW}⚠️ --profile 已废弃，分发包请用 --release${NC}"
                echo -e "${CYAN}   内测包: --release --internal${NC}"
                exit 1
                ;;
            --release)
                BUILD_MODE="release"
                shift
                ;;
            --dev)
                SERVER_ENV="dev"
                shift
                ;;
            --staging)
                SERVER_ENV="staging"
                shift
                ;;
            --prod|--production)
                SERVER_ENV="production"
                shift
                ;;
            --increment|--bump)
                AUTO_INCREMENT=true
                shift
                ;;
            --devid)
                FORCE_DEVID=true
                shift
                ;;
            --upload)
                AUTO_UPLOAD=true
                shift
                ;;
            --notarize)
                AUTO_NOTARIZE=true
                FORCE_DEVID=true  # 公证需要 Developer ID 签名
                shift
                ;;
            --xcode)
                XCODE_HANDOFF=true  # 只编译，用 Xcode 完成签名公证
                shift
                ;;
            --internal)
                DIST_CHANNEL="internal"
                shift
                ;;
            --appstore|--testflight)
                FORCE_DIST="appstore"
                shift
                ;;
            --adhoc)
                FORCE_DIST="adhoc"
                shift
                ;;
            setup-asc)
                setup_asc_api
                exit 0
                ;;
            setup-notary)
                setup_notarization
                exit 0
                ;;
            notary-status)
                echo ""
                echo -e "${CYAN}公证历史记录:${NC}"
                xcrun notarytool history --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" 2>&1 | head -40
                exit 0
                ;;
            notary-staple)
                shift
                if [[ -z "$1" ]]; then
                    echo -e "${RED}用法: $0 notary-staple <dmg_path>${NC}"
                    exit 1
                fi
                echo -e "${CYAN}装订票据到: $1${NC}"
                if xcrun stapler staple "$1"; then
                    echo -e "${GREEN}✅ 票据装订成功${NC}"
                else
                    echo -e "${RED}❌ 装订失败 (可能公证未完成)${NC}"
                fi
                exit 0
                ;;
            status)
                show_status
                exit 0
                ;;
            logs)
                show_logs "$2"
                exit 0
                ;;
            kill)
                kill_builds
                exit 0
                ;;
            verify)
                quick_verify
                exit 0
                ;;
            check|preflight)
                check_signing
                exit 0
                ;;
            udid)
                echo ""
                echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
                echo -e "${BLUE}║  如何获取设备 UDID                                                ║${NC}"
                echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
                echo ""
                echo -e "${CYAN}【iOS/iPadOS】${NC}"
                echo "  方法 1: 连接 Mac，打开「访达」→ 点击设备 → 点击设备名下方信息"
                echo "  方法 2: 设置 → 通用 → 关于本机 → 长按「序列号」切换到 UDID"
                echo "  方法 3: 访问 https://udid.io 扫码获取"
                echo ""
                echo -e "${CYAN}【macOS】${NC}"
                echo "  方法 1: 终端运行: system_profiler SPHardwareDataType | grep 'Hardware UUID'"
                echo "  方法 2: 关于本机 → 系统报告 → 硬件概述 → 硬件 UUID"
                echo ""
                echo -e "${YELLOW}获取后使用:${NC}"
                echo "  $0 device <UDID>   检查设备能否安装"
                echo ""
                echo -e "${YELLOW}示例:${NC}"
                echo "  $0 device 00008030-001220EA3AE8802E"
                echo ""
                exit 0
                ;;
            device)
                shift
                if [[ -z "$1" ]]; then
                    echo -e "${RED}请提供设备 UDID${NC}"
                    echo "用法: $0 device <UDID>"
                    echo "获取 UDID: $0 udid"
                    exit 1
                fi
                check_device "$1"
                exit 0
                ;;
            android|ios|macos)
                PENDING_COMMAND="build_single"
                PENDING_ARGS="$1"
                shift
                ;;
            all)
                PENDING_COMMAND="build_all"
                shift
                ;;
            -h|--help)
                echo "用法: $0 [命令] [平台] [选项]"
                echo ""
                echo "命令:"
                echo "  android/ios/macos    后台构建指定平台"
                echo "  all                  后台构建所有平台"
                echo "  status               查看构建状态"
                echo "  logs <platform>      查看构建日志"
                echo "  kill                 停止所有构建"
                echo "  verify               快速验证编译"
                echo "  check                检查签名环境"
                echo "  device <UDID>        检查设备能否安装"
                echo "  udid                 显示如何获取设备 UDID"
                echo "  setup-asc            配置 App Store Connect API (用于 TestFlight 上传)"
                echo "  setup-notary         配置 macOS 公证凭据 (用于自动公证)"
                echo "  notary-status        查看公证历史和状态"
                echo "  notary-staple <dmg>  公证完成后装订票据"
                echo ""
                echo "构建模式:"
                echo "  --debug              debug 模式 (本地调试，不可分发)"
                echo "  --release            release 模式 (分发包，默认)"
                echo ""
                echo "服务器环境:"
                echo "  --dev                开发环境 (默认)"
                echo "  --staging            预发环境"
                echo "  --prod               正式环境"
                echo ""
                echo "版本管理:"
                echo "  --increment          自动递增构建号 (iOS/macOS，从 .buildnumber)"
                echo ""
                echo "iOS 分发选项:"
                echo "  --adhoc              Ad Hoc 分发 (内部测试，限注册设备)"
                echo "  --appstore           App Store / TestFlight 分发"
                echo "  --upload             构建后自动上传到 TestFlight (需先 setup-asc)"
                echo ""
                echo "macOS 选项:"
                echo "  --devid              Developer ID 签名 (需公证后才能任何人安装)"
                echo "  --notarize           签名并公证 (公证后任何人可安装)"
                echo "  --xcode              只编译，用 Xcode 完成签名公证"
                echo ""
                echo "分发渠道:"
                echo "  --internal           内部测试 (显示调试功能、环境切换)"
                echo "                       默认 appstore (隐藏调试功能)"
                echo ""
                echo "示例:"
                echo "  $0 all --release --staging --internal  # 内测包 (有调试功能)"
                echo "  $0 ios --release --prod                # 正式发布"
                echo "  $0 ios --release --increment           # 正式发布 (自动递增版本)"
                echo "  $0 ios --appstore --upload             # 构建并上传 TestFlight"
                echo "  $0 macos --release --devid --internal  # macOS 内测包"
                echo "  $0 macos --release --notarize          # macOS 正式发布 (自动公证)"
                echo "  $0 macos --release --xcode             # 只编译，用 Xcode 签名公证"
                exit 0
                ;;
            *)
                echo -e "${RED}未知参数: $1${NC}"
                exit 1
                ;;
        esac
    done

    # 执行延迟命令（所有选项已解析完成）
    case "$PENDING_COMMAND" in
        build_single)
            acquire_lock
            # 设置批次目录
            local next_build=$(get_build_number_from_file "$PENDING_ARGS")
            [[ "$AUTO_INCREMENT" == "true" ]] && next_build=$((next_build + 1))
            setup_batch_output_dir "$next_build" "$BUILD_MODE" "$SERVER_ENV"
            start_build "$PENDING_ARGS" "$BUILD_MODE"
            ;;
        build_all)
            acquire_lock
            # 同步构建号
            if [[ "$AUTO_INCREMENT" == "true" ]]; then
                local max_build=$(get_max_build_number)
                SYNC_BUILD_NUM=$((max_build + 1))
                sync_build_numbers "$SYNC_BUILD_NUM"
                echo -e "${CYAN}📦 统一构建号: ${SYNC_BUILD_NUM}${NC}"
            else
                SYNC_BUILD_NUM=$(get_build_number_from_file "ios")
            fi
            # 创建批次目录
            setup_batch_output_dir "$SYNC_BUILD_NUM" "$BUILD_MODE" "$SERVER_ENV"
            start_build android "$BUILD_MODE"
            start_build ios "$BUILD_MODE"
            start_build macos "$BUILD_MODE"
            echo ""
            echo -e "${GREEN}✅ 所有平台已开始后台构建${NC}"
            echo -e "${CYAN}   查看状态: $0 status${NC}"
            ;;
        "")
            # 无命令时进入交互模式
            acquire_lock
            interactive_menu
            ;;
    esac
}

main "$@"
