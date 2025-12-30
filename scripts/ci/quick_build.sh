#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# AriseEdx 快速后台打包脚本
# ═══════════════════════════════════════════════════════════════════════════════
#
# 特点:
#   - 后台运行，不阻塞开发
#   - 并行构建多平台
#   - 支持 debug/profile/release
#   - 支持自动递增构建号 (--increment)
#   - 注入 GIT_COMMIT/GIT_BRANCH 到编译产物
#   - 构建完成桌面通知
#
# 用法:
#   ./scripts/ci/quick_build.sh                  # 交互式
#   ./scripts/ci/quick_build.sh android          # 后台构建 Android
#   ./scripts/ci/quick_build.sh all              # 后台构建所有平台
#   ./scripts/ci/quick_build.sh status           # 查看构建状态
#   ./scripts/ci/quick_build.sh logs android     # 查看 Android 构建日志
#   ./scripts/ci/quick_build.sh kill             # 停止所有构建
#
# 模式:
#   --debug      构建 debug 包 (有完整日志)
#   --profile    构建 profile 包 (可用 DevTools)
#   --release    构建 release 包 (默认)
#
# 版本管理:
#   --increment  自动递增构建号 (iOS/macOS，从 .buildnumber 文件)
#                类似 ./arise build 的功能
#
# iOS 分发选项:
#   --adhoc      Ad Hoc 分发 (内部测试，限注册设备)
#   --appstore   App Store / TestFlight 分发
#   --upload     构建后自动上传到 TestFlight (需先运行 setup-asc)
#
# macOS 特殊选项:
#   --devid      强制使用 Developer ID 签名 (即使 profile 模式)
#                适合内部分发: profile 构建 + 任何人可安装
#
# TestFlight 上传:
#   setup-asc    配置 App Store Connect API Key (一次性)
#
# ═══════════════════════════════════════════════════════════════════════════════

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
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
AUTO_INCREMENT=false  # 是否自动递增构建号 (从 .buildnumber)
BUILD_NUMBER_FILE="$PROJECT_DIR/.buildnumber"
FORCE_DEVID=false  # macOS: 强制使用 Developer ID 签名 (即使是 profile 模式)
FORCE_DIST=""      # iOS: 强制分发签名 (adhoc/appstore)，空表示按 Flutter 模式自动选择
AUTO_UPLOAD=false  # 构建完成后自动上传到 TestFlight
SYNC_BUILD_NUM=""  # 同步的构建号 (all 模式使用)

# App Store Connect API 配置 (用于 TestFlight 上传)
# 配置方式: 在 ~/.asc_api_key/ 目录下放置:
#   - key_id.txt      (API Key ID)
#   - issuer_id.txt   (Issuer ID)
#   - AuthKey_XXX.p8  (私钥文件)
# 或设置环境变量: ASC_API_KEY, ASC_API_ISSUER, ASC_API_KEY_PATH
ASC_CONFIG_DIR="$HOME/.asc_api_key"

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
# 获取构建元信息
# ─────────────────────────────────────────────────────────────────────────────
get_commit_hash() {
    # 获取短 commit hash (7位)
    git -C "$PROJECT_DIR" rev-parse --short=7 HEAD 2>/dev/null || echo "unknown"
}

get_git_branch() {
    git -C "$PROJECT_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown"
}

# 将 BUILD_MODE 映射到 .buildnumber 的环境名
mode_to_env() {
    case "$1" in
        debug) echo "dev" ;;
        profile) echo "staging" ;;
        release) echo "production" ;;
        *) echo "dev" ;;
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

    for platform in ios macos; do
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

    for platform in ios macos; do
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

# 准备 ExportOptions.plist (根据分发方式自动选择模板)
# 用法: prepare_export_options <adhoc|appstore>
prepare_export_options() {
    local dist_type=$1
    local export_options="$PROJECT_DIR/ios/ExportOptions.plist"
    local template=""

    case "$dist_type" in
        "adhoc")
            template="$PROJECT_DIR/ios/ExportOptions-adhoc.plist"
            ;;
        "appstore")
            template="$PROJECT_DIR/ios/ExportOptions-appstore.plist"
            ;;
        *)
            # 默认使用 adhoc
            template="$PROJECT_DIR/ios/ExportOptions-adhoc.plist"
            ;;
    esac

    if [[ -f "$template" ]]; then
        cp "$template" "$export_options"
        echo "[ExportOptions] 使用模板: $(basename "$template")"
    else
        echo "[ExportOptions] ⚠️ 模板不存在: $template"
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# TestFlight 上传
# ─────────────────────────────────────────────────────────────────────────────

# 检查 App Store Connect API 配置
check_asc_config() {
    local api_key=""
    local api_issuer=""
    local api_key_path=""

    # 优先使用环境变量
    if [[ -n "${ASC_API_KEY:-}" && -n "${ASC_API_ISSUER:-}" && -n "${ASC_API_KEY_PATH:-}" ]]; then
        return 0
    fi

    # 检查配置目录
    if [[ -d "$ASC_CONFIG_DIR" ]]; then
        [[ -f "$ASC_CONFIG_DIR/key_id.txt" ]] && api_key=$(cat "$ASC_CONFIG_DIR/key_id.txt" 2>/dev/null | xargs)
        [[ -f "$ASC_CONFIG_DIR/issuer_id.txt" ]] && api_issuer=$(cat "$ASC_CONFIG_DIR/issuer_id.txt" 2>/dev/null | xargs)
        api_key_path=$(find "$ASC_CONFIG_DIR" -name "AuthKey_*.p8" 2>/dev/null | head -1)

        if [[ -n "$api_key" && -n "$api_issuer" && -n "$api_key_path" ]]; then
            return 0
        fi
    fi

    return 1
}

# 获取 ASC API 配置
get_asc_config() {
    local var_name=$1

    case "$var_name" in
        "key")
            if [[ -n "${ASC_API_KEY:-}" ]]; then
                echo "$ASC_API_KEY"
            elif [[ -f "$ASC_CONFIG_DIR/key_id.txt" ]]; then
                cat "$ASC_CONFIG_DIR/key_id.txt" | xargs
            fi
            ;;
        "issuer")
            if [[ -n "${ASC_API_ISSUER:-}" ]]; then
                echo "$ASC_API_ISSUER"
            elif [[ -f "$ASC_CONFIG_DIR/issuer_id.txt" ]]; then
                cat "$ASC_CONFIG_DIR/issuer_id.txt" | xargs
            fi
            ;;
        "key_path")
            if [[ -n "${ASC_API_KEY_PATH:-}" ]]; then
                echo "$ASC_API_KEY_PATH"
            else
                find "$ASC_CONFIG_DIR" -name "AuthKey_*.p8" 2>/dev/null | head -1
            fi
            ;;
    esac
}

# 上传 IPA 到 TestFlight
# 用法: upload_to_testflight <ipa_path> [log_file]
upload_to_testflight() {
    local ipa_path=$1
    local log_file=${2:-/dev/stdout}

    if [[ ! -f "$ipa_path" ]]; then
        echo "[$(date +%H:%M:%S)] ❌ IPA 文件不存在: $ipa_path" >> "$log_file"
        return 1
    fi

    if ! check_asc_config; then
        echo "[$(date +%H:%M:%S)] ❌ 未配置 App Store Connect API" >> "$log_file"
        echo "[$(date +%H:%M:%S)]    配置方法: ./scripts/ci/quick_build.sh setup-asc" >> "$log_file"
        return 1
    fi

    local api_key=$(get_asc_config "key")
    local api_issuer=$(get_asc_config "issuer")
    local api_key_path=$(get_asc_config "key_path")

    echo "[$(date +%H:%M:%S)] 📤 上传到 TestFlight..." >> "$log_file"
    echo "[$(date +%H:%M:%S)]    IPA: $(basename "$ipa_path")" >> "$log_file"
    echo "[$(date +%H:%M:%S)]    API Key: $api_key" >> "$log_file"

    # 使用 xcrun altool 上传
    if xcrun altool --upload-app \
        --type ios \
        --file "$ipa_path" \
        --apiKey "$api_key" \
        --apiIssuer "$api_issuer" >> "$log_file" 2>&1; then
        echo "[$(date +%H:%M:%S)] ✅ 上传成功！" >> "$log_file"
        echo "[$(date +%H:%M:%S)]    请到 App Store Connect 查看处理状态" >> "$log_file"
        return 0
    else
        echo "[$(date +%H:%M:%S)] ❌ 上传失败" >> "$log_file"
        return 1
    fi
}

# 设置 App Store Connect API
setup_asc_api() {
    echo ""
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  配置 App Store Connect API                                       ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""

    # 检查是否已配置
    if check_asc_config; then
        echo -e "${GREEN}✅ API 已配置${NC}"
        echo -e "   Key ID: $(get_asc_config 'key')"
        echo -e "   Issuer: $(get_asc_config 'issuer')"
        echo -e "   Key:    $(get_asc_config 'key_path')"
        echo ""
        read -r -p "是否重新配置？[y/N]: " reconfigure
        if [[ "$reconfigure" != "y" && "$reconfigure" != "Y" ]]; then
            return 0
        fi
    fi

    echo -e "${CYAN}步骤 1: 获取 API Key${NC}"
    echo "  1. 打开 https://appstoreconnect.apple.com/access/integrations/api"
    echo "  2. 点击 '+' 创建新 Key (需要 Admin 权限)"
    echo "  3. 下载 .p8 文件 (只能下载一次!)"
    echo "  4. 记录 Key ID 和 Issuer ID"
    echo ""

    # 创建配置目录
    mkdir -p "$ASC_CONFIG_DIR"
    chmod 700 "$ASC_CONFIG_DIR"

    echo -e "${CYAN}步骤 2: 输入配置${NC}"
    read -r -p "  API Key ID: " input_key_id
    read -r -p "  Issuer ID: " input_issuer_id
    read -r -p "  .p8 文件路径: " input_p8_path

    # 验证 .p8 文件
    if [[ ! -f "$input_p8_path" ]]; then
        echo -e "${RED}❌ .p8 文件不存在: $input_p8_path${NC}"
        return 1
    fi

    # 保存配置
    echo "$input_key_id" > "$ASC_CONFIG_DIR/key_id.txt"
    echo "$input_issuer_id" > "$ASC_CONFIG_DIR/issuer_id.txt"
    cp "$input_p8_path" "$ASC_CONFIG_DIR/"
    chmod 600 "$ASC_CONFIG_DIR"/*

    echo ""
    echo -e "${GREEN}✅ 配置已保存到 $ASC_CONFIG_DIR${NC}"
    echo ""

    # 验证配置
    echo -e "${CYAN}验证配置...${NC}"
    if check_asc_config; then
        echo -e "${GREEN}✅ 配置有效${NC}"
    else
        echo -e "${RED}❌ 配置无效，请检查${NC}"
        return 1
    fi
}

# 生成包名前缀 (不含扩展名)
# 格式: AriseEdx-版本+构建号-commit-模式-环境-签名
generate_package_name() {
    local platform=$1
    local mode=$2
    local env=$3
    local sign_type=$4

    read version build_num commit <<< "$(get_version_info)"

    # 缩短环境名称
    local env_short="$env"
    [[ "$env" == "production" ]] && env_short="prod"

    echo "AriseEdx-${version}+${build_num}-${commit}-${mode}-${env_short}-${sign_type}"
}

# ─────────────────────────────────────────────────────────────────────────────
# 辅助函数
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
# 单平台构建函数 (后台执行)
# ─────────────────────────────────────────────────────────────────────────────
build_platform() {
    local platform=$1
    local mode=$2
    local log_file="$LOG_DIR/${platform}_build.log"
    local pid_file="$PID_DIR/${platform}.pid"

    mkdir -p "$BUILD_DIR" "$LOG_DIR" "$PID_DIR"

    # 获取版本和 commit
    cd "$PROJECT_DIR"
    local version=$(grep 'version:' pubspec.yaml | sed 's/version: //' | cut -d'+' -f1)
    local build_num=$(grep 'version:' pubspec.yaml | sed 's/version: //' | cut -d'+' -f2)
    local commit=$(get_commit_hash)
    local git_branch=$(get_git_branch)

    # iOS/macOS: 始终从 .buildnumber 读取构建号 (Apple 要求递增)
    if [[ "$platform" == "ios" || "$platform" == "macos" ]]; then
        if [[ -n "$SYNC_BUILD_NUM" ]]; then
            # all 模式：使用已同步的构建号
            build_num="$SYNC_BUILD_NUM"
        elif [[ "$AUTO_INCREMENT" == "true" ]]; then
            # 递增并获取新构建号
            build_num=$(increment_build_number "$platform")
            if [[ $? -ne 0 || -z "$build_num" ]]; then
                echo "[$(date +%H:%M:%S)] ❌ 构建号递增失败" >> "$log_file"
                return 1
            fi
        else
            # 不递增，直接读取当前构建号
            local current_build=$(get_build_number_from_file "$platform")
            if [[ -n "$current_build" ]]; then
                build_num="$current_build"
            fi
        fi
    fi

    # 构建额外的 dart-define 参数
    local dart_defines="--dart-define=ENV=$SERVER_ENV"
    dart_defines="$dart_defines --dart-define=GIT_COMMIT=$commit"
    if [[ "$mode" != "release" ]]; then
        # release 模式不注入 branch (敏感信息)
        dart_defines="$dart_defines --dart-define=GIT_BRANCH=$git_branch"
    fi

    echo "════════════════════════════════════════════════════════" > "$log_file"
    echo "  $platform 构建开始 - $(date)" >> "$log_file"
    echo "  版本: $version+$build_num ($commit)" >> "$log_file"
    echo "  构建模式: $mode | 服务器环境: $SERVER_ENV" >> "$log_file"
    [[ "$AUTO_INCREMENT" == "true" ]] && echo "  自动递增: ✅ 已启用" >> "$log_file"
    echo "════════════════════════════════════════════════════════" >> "$log_file"

    local start_time=$(date +%s)
    local success=false

    case $platform in
        android)
            echo "[$(date +%H:%M:%S)] 构建 APK (ENV=$SERVER_ENV)..." >> "$log_file"
            if flutter build apk --$mode \
                $dart_defines \
                --build-name="$version" \
                --build-number="$build_num" >> "$log_file" 2>&1; then

                local apk_src="build/app/outputs/flutter-apk/app-$mode.apk"
                # Android 签名类型: signed (有 key.properties) / unsigned
                local android_sign="unsigned"
                if [[ -f "$PROJECT_DIR/android/key.properties" ]]; then
                    android_sign="signed"
                fi
                local pkg_name=$(generate_package_name "android" "$mode" "$SERVER_ENV" "$android_sign")
                local apk_dst="$BUILD_DIR/${pkg_name}.apk"
                cp "$apk_src" "$apk_dst" 2>> "$log_file"
                echo "[$(date +%H:%M:%S)] ✅ APK: $apk_dst" >> "$log_file"
                success=true
            else
                echo "[$(date +%H:%M:%S)] ❌ APK 构建失败" >> "$log_file"
            fi
            ;;

        ios)
            echo "[$(date +%H:%M:%S)] 安装 CocoaPods..." >> "$log_file"
            cd ios && pod install >> "$log_file" 2>&1 || true
            cd "$PROJECT_DIR"

            echo "[$(date +%H:%M:%S)] 构建 iOS ($mode)..." >> "$log_file"

            # 决定是否构建 IPA (分发包) 还是 .app (开发包)
            local build_ipa=false
            if [[ -n "$FORCE_DIST" ]]; then
                # 强制分发模式：任何 Flutter 模式都构建 IPA
                build_ipa=true
                echo "[$(date +%H:%M:%S)] 分发模式: $FORCE_DIST (Flutter: $mode)" >> "$log_file"
            elif [[ "$mode" != "debug" ]]; then
                # 默认: profile/release 构建 IPA
                build_ipa=true
            fi

            if [[ "$build_ipa" == "true" ]]; then
                # 准备 ExportOptions.plist (根据分发方式选择模板)
                local dist_type="${FORCE_DIST:-adhoc}"
                prepare_export_options "$dist_type" >> "$log_file"

                # 构建 IPA (分发包)
                if flutter build ipa --$mode \
                    $dart_defines \
                    --build-name="$version" \
                    --build-number="$build_num" >> "$log_file" 2>&1; then

                    # iOS 签名类型: 从 ExportOptions.plist 获取 method
                    local ios_sign="adhoc"  # 默认 Ad Hoc
                    if [[ -f "$PROJECT_DIR/ios/ExportOptions.plist" ]]; then
                        local method
                        method=$(grep -A1 "<key>method</key>" "$PROJECT_DIR/ios/ExportOptions.plist" | tail -1 | sed 's/<[^>]*>//g' | xargs)
                        case "$method" in
                            "app-store"|"app-store-connect") ios_sign="appstore" ;;
                            "ad-hoc") ios_sign="adhoc" ;;
                            "enterprise") ios_sign="enterprise" ;;
                            "development") ios_sign="dev" ;;
                            "release-testing") ios_sign="testflight" ;;
                            *) ios_sign="signed" ;;
                        esac
                    fi
                    local pkg_name
                    pkg_name=$(generate_package_name "ios" "$mode" "$SERVER_ENV" "$ios_sign")
                    local ipa_dst="$BUILD_DIR/${pkg_name}.ipa"
                    cp build/ios/ipa/*.ipa "$ipa_dst" 2>> "$log_file" || true
                    echo "[$(date +%H:%M:%S)] ✅ IPA: $ipa_dst" >> "$log_file"
                    success=true

                    # 自动上传到 TestFlight (仅 appstore 分发且启用 AUTO_UPLOAD)
                    if [[ "$AUTO_UPLOAD" == "true" && "$dist_type" == "appstore" ]]; then
                        upload_to_testflight "$ipa_dst" "$log_file"
                    elif [[ "$dist_type" == "appstore" ]]; then
                        # 提醒手动上传
                        echo "" >> "$log_file"
                        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" >> "$log_file"
                        echo "📤 下一步: 使用 Transporter 上传到 TestFlight" >> "$log_file"
                        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" >> "$log_file"
                        echo "   1. 打开 Transporter (从 App Store 下载)" >> "$log_file"
                        echo "   2. 拖入 IPA: $ipa_dst" >> "$log_file"
                        echo "   3. 点击「交付」上传" >> "$log_file"
                        echo "   4. 等待 App Store Connect 处理 (约 10-30 分钟)" >> "$log_file"
                        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" >> "$log_file"
                    fi
                else
                    echo "[$(date +%H:%M:%S)] ⚠️ IPA 失败，尝试无签名 .app..." >> "$log_file"
                    if flutter build ios --$mode --no-codesign \
                        $dart_defines >> "$log_file" 2>&1; then
                        local pkg_name
                        pkg_name=$(generate_package_name "ios" "$mode" "$SERVER_ENV" "unsigned")
                        local app_zip="$BUILD_DIR/${pkg_name}.app.zip"
                        (cd build/ios/iphoneos && zip -r "$app_zip" Runner.app) >> "$log_file" 2>&1 || true
                        echo "[$(date +%H:%M:%S)] ✅ iOS .app (无签名): $app_zip" >> "$log_file"
                        success=true
                    fi
                fi
            else
                # 构建 .app (开发包，无签名)
                if flutter build ios --$mode --no-codesign \
                    $dart_defines >> "$log_file" 2>&1; then
                    local pkg_name
                    pkg_name=$(generate_package_name "ios" "$mode" "$SERVER_ENV" "unsigned")
                    local app_zip="$BUILD_DIR/${pkg_name}.app.zip"
                    (cd build/ios/iphoneos && zip -r "$app_zip" Runner.app) >> "$log_file" 2>&1 || true
                    echo "[$(date +%H:%M:%S)] ✅ iOS .app: $app_zip" >> "$log_file"
                    success=true
                fi
            fi
            ;;

        macos)
            echo "[$(date +%H:%M:%S)] 构建 macOS..." >> "$log_file"
            cd macos && pod install >> "$log_file" 2>&1 || true
            cd "$PROJECT_DIR"

            if flutter build macos --$mode \
                $dart_defines \
                --build-name="$version" \
                --build-number="$build_num" >> "$log_file" 2>&1; then

                local app_path=$(find build/macos -name "*.app" -type d 2>/dev/null | head -1)

                if [[ -d "$app_path" ]]; then
                    # 签名 (使用 Developer ID Application)
                    echo "[$(date +%H:%M:%S)] 检查签名证书..." >> "$log_file"
                    local cert_name=$(security find-identity -v -p codesigning 2>/dev/null | grep "Developer ID Application" | head -1 | sed 's/.*"\(.*\)"/\1/')
                    local macos_sign="unsigned"

                    if [[ -n "$cert_name" ]]; then
                        echo "[$(date +%H:%M:%S)] 使用证书签名: $cert_name" >> "$log_file"
                        if codesign --deep --force --verify --verbose \
                            --sign "$cert_name" \
                            --options runtime \
                            "$app_path" >> "$log_file" 2>&1; then
                            echo "[$(date +%H:%M:%S)] ✅ 签名成功" >> "$log_file"
                            macos_sign="devid"  # Developer ID 签名
                        else
                            echo "[$(date +%H:%M:%S)] ⚠️ 签名失败，继续无签名打包" >> "$log_file"
                        fi
                    else
                        echo "[$(date +%H:%M:%S)] ⚠️ 未找到 Developer ID 证书，跳过签名" >> "$log_file"
                    fi

                    # 创建 DMG
                    echo "[$(date +%H:%M:%S)] 创建 DMG..." >> "$log_file"
                    local pkg_name=$(generate_package_name "macos" "$mode" "$SERVER_ENV" "$macos_sign")
                    local dmg_dst="$BUILD_DIR/${pkg_name}.dmg"
                    hdiutil create -volname "AriseEdx" \
                        -srcfolder "$app_path" \
                        -ov -format UDZO \
                        "$dmg_dst" >> "$log_file" 2>&1 || true

                    echo "[$(date +%H:%M:%S)] ✅ DMG: $dmg_dst" >> "$log_file"
                    success=true
                fi
            else
                echo "[$(date +%H:%M:%S)] ❌ macOS 构建失败" >> "$log_file"
            fi
            ;;
    esac

    local end_time=$(date +%s)
    local duration=$((end_time - start_time))

    echo "" >> "$log_file"
    echo "════════════════════════════════════════════════════════" >> "$log_file"
    echo "  构建完成 - 耗时: ${duration}s" >> "$log_file"
    echo "════════════════════════════════════════════════════════" >> "$log_file"

    # 清理 PID 文件
    rm -f "$pid_file"

    # 发送通知
    if [[ "$success" == "true" ]]; then
        if [[ "$platform" == "ios" && "$FORCE_DIST" == "appstore" && "$AUTO_UPLOAD" != "true" ]]; then
            notify "✅ iOS 构建成功" "请用 Transporter 上传 TestFlight" "Glass"
        else
            notify "✅ $platform 构建成功" "耗时 ${duration}s | $mode 模式" "Glass"
        fi
    else
        notify "❌ $platform 构建失败" "查看日志: logs $platform" "Basso"
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# 构建前快速检查 (显示支持的设备)
# ─────────────────────────────────────────────────────────────────────────────
pre_build_check() {
    local platform=$1
    local mode=$2

    cd "$PROJECT_DIR"

    # Android 只显示版本号
    if [[ "$platform" == "android" ]]; then
        local version=$(grep 'version:' "$PROJECT_DIR/pubspec.yaml" | sed 's/version: //' | cut -d'+' -f1)
        local build_num=$(grep 'version:' "$PROJECT_DIR/pubspec.yaml" | sed 's/version: //' | cut -d'+' -f2)
        echo ""
        echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo -e "${BLUE}  构建前检查: $platform ($mode)${NC}"
        echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo -e "  ${YELLOW}版本号:${NC} ${version}+${build_num}"
        echo ""
        return 0
    fi

    local profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
    local bundle_id="ai.walkinlight.light"
    local devices=""
    local profile_type=""
    local profile_path=""

    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}  构建前检查: $platform ($mode)${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

    # 显示版本号和构建号
    local version=$(grep 'version:' "$PROJECT_DIR/pubspec.yaml" | sed 's/version: //' | cut -d'+' -f1)
    local build_num=""
    if [[ -n "$SYNC_BUILD_NUM" ]]; then
        # all 模式：使用已同步的构建号
        build_num="$SYNC_BUILD_NUM"
        echo -e "  ${YELLOW}版本号:${NC} ${version}+${build_num} ${CYAN}(统一构建号)${NC}"
    elif [[ "$AUTO_INCREMENT" == "true" ]]; then
        # 将递增后的构建号
        local current=$(get_build_number_from_file "$platform")
        build_num=$((current + 1))
        echo -e "  ${YELLOW}版本号:${NC} ${version}+${build_num} ${CYAN}(构建号将从 ${current} 递增)${NC}"
    else
        build_num=$(get_build_number_from_file "$platform")
        echo -e "  ${YELLOW}版本号:${NC} ${version}+${build_num}"
    fi

    # 根据平台和模式确定需要的 Profile 类型
    if [[ "$platform" == "ios" ]]; then
        local ext="mobileprovision"

        # 如果强制指定了分发方式，优先使用
        if [[ -n "$FORCE_DIST" ]]; then
            case "$FORCE_DIST" in
                "adhoc")
                    profile_type="Ad Hoc"
                    echo -e "  ${CYAN}Flutter 模式:${NC} $mode"
                    echo -e "  ${CYAN}Native 编译:${NC} release (IPA 要求)"
                    echo -e "  ${CYAN}分发方式:${NC} Ad Hoc"
                    echo -e "  ${GREEN}✅ Flutter $mode + Native release + Ad Hoc 签名${NC}"
                    ;;
                "appstore")
                    profile_type="App Store"
                    echo -e "  ${CYAN}Flutter 模式:${NC} $mode"
                    echo -e "  ${CYAN}Native 编译:${NC} release (IPA 要求)"
                    echo -e "  ${CYAN}分发方式:${NC} App Store / TestFlight"
                    echo -e "  ${GREEN}✅ Flutter $mode + Native release + App Store 签名${NC}"
                    ;;
            esac
        else
            # 默认行为：根据 Flutter 模式决定
            case "$mode" in
                debug)
                    profile_type="Development"
                    echo -e "  ${CYAN}分发方式:${NC} Development (仅注册设备可安装)"
                    ;;
                profile|release)
                    # 检查 ExportOptions.plist 的 method
                    local method="ad-hoc"
                    if [[ -f "ios/ExportOptions.plist" ]]; then
                        method=$(grep -A1 "<key>method</key>" ios/ExportOptions.plist | tail -1 | sed 's/<[^>]*>//g' | xargs)
                    fi
                    case "$method" in
                        "app-store")
                            profile_type="App Store"
                            echo -e "  ${CYAN}分发方式:${NC} App Store / TestFlight (不限设备)"
                            ;;
                        "ad-hoc")
                            profile_type="Ad Hoc"
                            echo -e "  ${CYAN}分发方式:${NC} Ad Hoc (仅注册设备可安装)"
                            ;;
                        "development")
                            profile_type="Development"
                            echo -e "  ${CYAN}分发方式:${NC} Development (仅注册设备可安装)"
                            ;;
                    esac
                    ;;
            esac
        fi
    else
        # macOS
        local ext="provisionprofile"
        if [[ "$mode" == "release" || "$FORCE_DEVID" == "true" ]]; then
            # 检查是否有 Developer ID
            local devid=$(security find-identity -v -p codesigning 2>/dev/null | grep "Developer ID Application")
            if [[ -n "$devid" ]]; then
                if [[ "$FORCE_DEVID" == "true" && "$mode" != "release" ]]; then
                    echo -e "  ${CYAN}Flutter 模式:${NC} $mode"
                    echo -e "  ${CYAN}Native 编译:${NC} release (分发要求)"
                    echo -e "  ${CYAN}分发方式:${NC} Developer ID"
                    echo -e "  ${GREEN}✅ Flutter $mode + Native release + Developer ID 签名${NC}"
                else
                    echo -e "  ${CYAN}Flutter 模式:${NC} $mode"
                    echo -e "  ${CYAN}Native 编译:${NC} release"
                    echo -e "  ${CYAN}分发方式:${NC} Developer ID"
                    echo -e "  ${GREEN}✅ 任何人可安装${NC}"
                fi
                echo ""
                return 0
            elif [[ "$FORCE_DEVID" == "true" ]]; then
                echo -e "  ${RED}❌ 未找到 Developer ID 证书，无法使用 --devid${NC}"
                echo ""
                return 1
            fi
        fi
        profile_type="Development"
        echo -e "  ${CYAN}分发方式:${NC} Development (仅注册设备可安装)"
    fi

    # 查找匹配的 Profile 并提取设备
    if [[ -d "$profile_dir" ]]; then
        for profile in "$profile_dir"/*.$ext; do
            [[ ! -f "$profile" ]] && continue

            local info=$(security cms -D -i "$profile" 2>/dev/null)
            local app_id=$(echo "$info" | grep -A1 "<key>application-identifier</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)

            if [[ "$app_id" == *"$bundle_id"* ]]; then
                local has_devices=$(echo "$info" | grep -q "ProvisionedDevices" && echo "yes" || echo "no")
                local has_get_task_allow=$(echo "$info" | grep -A1 "get-task-allow" | grep -q "true" && echo "yes" || echo "no")

                # 判断 Profile 类型是否匹配
                local this_type=""
                if [[ "$has_get_task_allow" == "yes" ]]; then
                    this_type="Development"
                elif [[ "$has_devices" == "yes" ]]; then
                    this_type="Ad Hoc"
                else
                    this_type="App Store"
                fi

                if [[ "$this_type" == "$profile_type" ]]; then
                    profile_path="$profile"
                    if [[ "$has_devices" == "yes" ]]; then
                        devices=$(echo "$info" | awk '/<key>ProvisionedDevices<\/key>/,/<\/array>/' | grep -E "^\s*<string>" | sed 's/<[^>]*>//g' | xargs)
                    fi
                    break
                fi
            fi
        done
    fi

    # 显示设备信息
    if [[ "$profile_type" == "App Store" ]]; then
        echo -e "  ${GREEN}✅ TestFlight/App Store 不限设备数量${NC}"
        echo ""
        return 0
    fi

    if [[ -z "$devices" ]]; then
        echo -e "  ${RED}❌ 未找到匹配的 $profile_type Profile${NC}"
        echo -e "  ${YELLOW}   构建可能失败，建议先运行: ./scripts/ci/quick_build.sh check${NC}"
        echo ""
        return 1
    fi

    local device_count=$(echo "$devices" | wc -w | xargs)
    echo -e "  ${GREEN}✅ 支持设备: ${device_count} 台${NC}"

    if [[ "$device_count" -le 10 ]]; then
        # 直接显示设备列表 (使用 nl 自动编号)
        echo ""
        echo "$devices" | tr ' ' '\n' | grep -v '^$' | nl -w2 -s'. '  | sed 's/^/    /'
    else
        # 超过 10 台，询问用户
        echo ""
        echo -e "  ${YELLOW}设备数量较多 ($device_count 台)，如何查看？${NC}"
        echo "    1) 显示全部"
        echo "    2) 导出到文件"
        echo "    3) 打开 Profile 所在目录"
        echo "    4) 跳过，继续构建"
        echo ""
        read -p "  选择 [1-4，默认4]: " view_choice

        case "$view_choice" in
            1)
                echo ""
                echo "$devices" | tr ' ' '\n' | grep -v '^$' | nl -w2 -s'. ' | sed 's/^/    /'
                ;;
            2)
                local export_file="$BUILD_DIR/devices_${platform}_${profile_type// /_}.txt"
                mkdir -p "$BUILD_DIR"
                {
                    echo "# $platform $profile_type 已注册设备 ($(date))"
                    echo "# Profile: $(basename "$profile_path")"
                    echo ""
                    echo "$devices" | tr ' ' '\n' | grep -v '^$' | nl -w2 -s'. '
                } > "$export_file"
                echo -e "  ${GREEN}✅ 已导出到: $export_file${NC}"
                ;;
            3)
                echo -e "  ${CYAN}Profile 位置:${NC}"
                echo -e "    $profile_path"
                echo ""
                echo -e "  ${YELLOW}在 Finder 中打开...${NC}"
                open -R "$profile_path" 2>/dev/null || echo "    $profile_dir"
                ;;
            *)
                # 跳过
                ;;
        esac
    fi

    echo ""
    return 0
}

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
            echo -e "    • Profile 模式需要同事的 Mac 安装 Development Profile"
            echo -e "    • 或改用 ${GREEN}--release${NC} 模式 (任何人可安装，需 Developer ID)"
            echo ""
            echo -e "  ${CYAN}如何让同事安装 Profile 包:${NC}"
            echo -e "    1. 你发送 .provisionprofile 文件给同事"
            echo -e "    2. 同事双击安装 Profile"
            echo -e "    3. 然后才能运行你的 .app"
            echo ""
            echo -e "  ${CYAN}Profile 文件位置:${NC}"
            echo -e "    ~/Library/Developer/Xcode/UserData/Provisioning Profiles/"
        else
            echo -e "    • 构建可能因签名问题失败"
            echo -e "    • 建议先运行: ./scripts/ci/quick_build.sh check"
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

    echo -e "${CYAN}   PID: $pid | 日志: ./scripts/ci/quick_build.sh logs $platform${NC}"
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
    if [[ -d "$BUILD_DIR" ]] && ls "$BUILD_DIR"/* 1> /dev/null 2>&1; then
        echo -e "${BLUE}📦 已有产物:${NC}"
        for file in "$BUILD_DIR"/*; do
            if [[ -f "$file" ]]; then
                local size=$(du -h "$file" | cut -f1)
                local mtime=$(stat -f "%Sm" -t "%m-%d %H:%M" "$file" 2>/dev/null || stat -c "%y" "$file" 2>/dev/null | cut -d' ' -f1,2 | cut -d'.' -f1)
                echo -e "  ${CYAN}$(basename "$file")${NC} ($size) - $mtime"
            fi
        done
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

# ─────────────────────────────────────────────────────────────────────────────
# 签名环境检查 (构建前预检)
# ─────────────────────────────────────────────────────────────────────────────
check_signing() {
    echo ""
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  签名环境检查                                                     ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""

    cd "$PROJECT_DIR"

    # 获取所有签名证书
    local certs=$(security find-identity -v -p codesigning 2>/dev/null)
    local dev_cert=$(echo "$certs" | grep "Apple Development" | head -1)
    local dist_cert=$(echo "$certs" | grep "Apple Distribution" | head -1)
    local ios_dist=$(echo "$certs" | grep "iPhone Distribution" | head -1)
    local devid_cert=$(echo "$certs" | grep "Developer ID Application" | head -1)

    # Profile 目录
    local profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
    local bundle_id="ai.walkinlight.light"

    # iOS Profile 变量
    local found_dev=false found_adhoc=false found_appstore=false
    local dev_devices="" adhoc_devices=""

    # ═══════════════════════════════════════════════════════════════════════
    # 1. 证书总览
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${CYAN}[证书总览]${NC}"
    if [[ -n "$dev_cert" ]]; then
        echo -e "  ${GREEN}✅${NC} Apple Development      → iOS/macOS 开发调试"
    else
        echo -e "  ${RED}❌${NC} Apple Development"
    fi
    if [[ -n "$dist_cert" || -n "$ios_dist" ]]; then
        echo -e "  ${GREEN}✅${NC} Apple Distribution     → iOS App Store / Ad Hoc"
    else
        echo -e "  ${RED}❌${NC} Apple Distribution"
    fi
    if [[ -n "$devid_cert" ]]; then
        echo -e "  ${GREEN}✅${NC} Developer ID           → macOS 分发 (任何人可安装)"
    else
        echo -e "  ${YELLOW}⚠️${NC}  Developer ID           → macOS 分发需要"
    fi
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 2. Android
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${CYAN}[Android]${NC}"
    if [[ -f "android/key.properties" ]]; then
        local keystore_path=$(grep "storeFile=" android/key.properties 2>/dev/null | cut -d'=' -f2)
        if [[ -n "$keystore_path" && -f "android/$keystore_path" ]]; then
            echo -e "  ${GREEN}✅${NC} Keystore 已配置 → 可构建签名 APK"
        else
            echo -e "  ${YELLOW}⚠️${NC}  Keystore 文件未找到 → 仅未签名 APK"
        fi
    else
        echo -e "  ${YELLOW}⚠️${NC}  未配置 key.properties → 仅未签名 APK"
    fi
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 3. iOS (Profiles + 设备 + ExportOptions 合并)
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${CYAN}[iOS]${NC}"

    # 扫描 Profiles
    # 先收集 Profile 信息和路径
    local dev_profile_info="" adhoc_profile_info="" appstore_profile_info=""
    local dev_profile_path="" adhoc_profile_path=""
    if [[ -d "$profile_dir" ]]; then
        for profile in "$profile_dir"/*.mobileprovision; do
            [[ ! -f "$profile" ]] && continue
            local info=$(security cms -D -i "$profile" 2>/dev/null)
            local profile_name=$(echo "$info" | grep -A1 "<key>Name</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
            local app_id=$(echo "$info" | grep -A1 "<key>application-identifier</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
            local exp_date=$(echo "$info" | grep -A1 "<key>ExpirationDate</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)

            [[ "$app_id" != *"$bundle_id"* ]] && continue

            # 检查过期
            local exp_ts=$(date -j -f "%Y-%m-%dT%H:%M:%SZ" "$exp_date" "+%s" 2>/dev/null || echo "0")
            local now_ts=$(date "+%s")
            [[ "$exp_ts" -lt "$now_ts" ]] && continue

            # 类型判断
            local has_devices=$(echo "$info" | grep -q "ProvisionedDevices" && echo "yes" || echo "no")
            local has_get_task_allow=$(echo "$info" | grep -A1 "get-task-allow" | grep -q "true" && echo "yes" || echo "no")
            local devices=""
            [[ "$has_devices" == "yes" ]] && devices=$(echo "$info" | awk '/<key>ProvisionedDevices<\/key>/,/<\/array>/' | grep -E "^\s*<string>" | sed 's/<[^>]*>//g' | xargs)
            local device_count=$(echo "$devices" | wc -w | xargs)

            if [[ "$has_get_task_allow" == "yes" ]]; then
                dev_profile_info="$profile_name (${device_count} 台设备)"
                dev_profile_path="$profile"
                found_dev=true
                dev_devices="$devices"
            elif [[ "$has_devices" == "yes" ]]; then
                adhoc_profile_info="$profile_name (${device_count} 台设备)"
                adhoc_profile_path="$profile"
                found_adhoc=true
                adhoc_devices="$devices"
            else
                appstore_profile_info="$profile_name"
                found_appstore=true
            fi
        done
    fi

    # 按开发流程顺序输出: Development → Ad Hoc → App Store
    [[ -n "$dev_profile_info" ]] && echo -e "  ${GREEN}✅${NC} Development: $dev_profile_info"
    [[ -n "$adhoc_profile_info" ]] && echo -e "  ${GREEN}✅${NC} Ad Hoc: $adhoc_profile_info"
    [[ -n "$appstore_profile_info" ]] && echo -e "  ${GREEN}✅${NC} App Store/TestFlight: $appstore_profile_info (不限设备)"

    [[ "$found_dev" == "false" && "$found_adhoc" == "false" && "$found_appstore" == "false" ]] && \
        echo -e "  ${RED}❌${NC} 未找到 $bundle_id 的有效 Profile"

    # iOS 设备列表 (合并去重)
    local all_ios_devices=""
    [[ -n "$dev_devices" ]] && all_ios_devices="$dev_devices"
    [[ -n "$adhoc_devices" ]] && all_ios_devices="$all_ios_devices $adhoc_devices"
    local unique_ios=$(echo "$all_ios_devices" | tr ' ' '\n' | sort -u | grep -v '^$')
    local ios_count=$(echo "$unique_ios" | grep -c . || echo 0)

    if [[ "$ios_count" -gt 0 ]]; then
        echo ""
        if [[ "$ios_count" -le 6 ]]; then
            # 6 台及以下：直接显示列表
            echo -e "  ${YELLOW}已注册设备 ($ios_count 台):${NC}"
            echo "$unique_ios" | nl -w2 -s'. ' | sed 's/^/    /'
        else
            # 超过 6 台：折叠显示
            echo -e "  ${YELLOW}已注册设备: $ios_count 台${NC}"
            [[ -n "$adhoc_profile_path" ]] && echo -e "     查看详情: ${CYAN}$adhoc_profile_path${NC}"
            [[ -z "$adhoc_profile_path" && -n "$dev_profile_path" ]] && echo -e "     查看详情: ${CYAN}$dev_profile_path${NC}"
        fi
        echo ""
        echo -e "  ${YELLOW}💡 添加设备: developer.apple.com → Devices → 添加 UDID → 重新下载 Profile${NC}"
    fi
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 4. macOS
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${CYAN}[macOS]${NC}"

    # Developer ID 状态
    if [[ -n "$devid_cert" ]]; then
        echo -e "  ${GREEN}✅${NC} Developer ID 签名可用 → ${GREEN}--release 可分发给任何人${NC}"
    else
        echo -e "  ${YELLOW}⚠️${NC}  无 Developer ID → 仅本机可运行"
    fi

    # 查找 macOS Development Profile (macOS 用 com.apple.application-identifier)
    local macos_dev_devices="" macos_profile_path=""
    if [[ -d "$profile_dir" ]]; then
        for profile in "$profile_dir"/*.provisionprofile; do
            [[ ! -f "$profile" ]] && continue
            local info=$(security cms -D -i "$profile" 2>/dev/null)
            local app_id=$(echo "$info" | grep -A1 "<key>com.apple.application-identifier</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
            if [[ "$app_id" == *"$bundle_id"* ]]; then
                macos_profile_path="$profile"
                local has_devices=$(echo "$info" | grep -q "ProvisionedDevices" && echo "yes" || echo "no")
                [[ "$has_devices" == "yes" ]] && macos_dev_devices=$(echo "$info" | awk '/<key>ProvisionedDevices<\/key>/,/<\/array>/' | grep -E "^\s*<string>" | sed 's/<[^>]*>//g' | xargs)
                break
            fi
        done
    fi

    # 显示 debug/profile 提示和 Profile 路径
    echo -e "  ${GREEN}✅${NC} --debug/--profile → 已注册开发机可运行 ${YELLOW}(需安装 Profile)${NC}"
    if [[ -n "$macos_profile_path" ]]; then
        echo -e "     ${CYAN}$macos_profile_path${NC}"
    fi

    # 显示已注册 Mac 设备
    if [[ -n "$macos_dev_devices" ]]; then
        local macos_count=$(echo "$macos_dev_devices" | wc -w | xargs)
        echo ""
        if [[ "$macos_count" -le 6 ]]; then
            # 6 台及以下：直接显示列表
            echo -e "  ${YELLOW}已注册 Mac ($macos_count 台):${NC}"
            echo "$macos_dev_devices" | tr ' ' '\n' | grep -v '^$' | nl -w2 -s'. ' | sed 's/^/    /'
        else
            # 超过 6 台：折叠显示
            echo -e "  ${YELLOW}已注册 Mac: $macos_count 台${NC}"
            echo -e "     查看详情: ${CYAN}$macos_profile_path${NC}"
        fi
    fi
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 5. 可构建包类型
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  可构建包类型                                                     ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    # Android
    [[ -f "android/key.properties" ]] && echo -e "  ${GREEN}✅${NC} Android APK (签名)" || echo -e "  ${YELLOW}⚠️${NC}  Android APK (未签名)"
    # iOS
    echo -e "  ${GREEN}✅${NC} iOS .app (Debug) - 模拟器"
    [[ -n "$dev_cert" && "$found_dev" == "true" ]] && echo -e "  ${GREEN}✅${NC} iOS .app (Development) - 开发设备" || echo -e "  ${RED}❌${NC} iOS .app (Development)"
    [[ ( -n "$dist_cert" || -n "$ios_dist" ) && "$found_adhoc" == "true" ]] && echo -e "  ${GREEN}✅${NC} iOS IPA (Ad Hoc) - 内测" || echo -e "  ${RED}❌${NC} iOS IPA (Ad Hoc)"
    [[ ( -n "$dist_cert" || -n "$ios_dist" ) && "$found_appstore" == "true" ]] && echo -e "  ${GREEN}✅${NC} iOS IPA (App Store)" || echo -e "  ${YELLOW}⚠️${NC}  iOS IPA (App Store)"
    # macOS
    echo -e "  ${GREEN}✅${NC} macOS .app (开发机运行)"
    [[ -n "$devid_cert" ]] && echo -e "  ${GREEN}✅${NC} macOS DMG (Developer ID) - 分发" || echo -e "  ${YELLOW}⚠️${NC}  macOS DMG (无签名)"
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 6. 兼容性矩阵
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  构建模式 vs 分发渠道                                             ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "  ${CYAN}【iOS】${NC}         App Store  TestFlight  Ad Hoc  Development"
    echo -e "  ────────────────────────────────────────────────────────"
    echo -e "  --debug          ${RED}❌${NC}          ${RED}❌${NC}         ${RED}❌${NC}       ${GREEN}✅${NC}"
    [[ "$found_appstore" == "true" ]] && \
        echo -e "  --profile        ${RED}❌${NC}          ${GREEN}✅${NC}         ${GREEN}✅${NC}       ${GREEN}✅${NC}" || \
        echo -e "  --profile        ${RED}❌${NC}          ${YELLOW}⚠️${NC}         ${GREEN}✅${NC}       ${GREEN}✅${NC}"
    [[ "$found_appstore" == "true" ]] && \
        echo -e "  --release        ${GREEN}✅${NC}          ${GREEN}✅${NC}         ${GREEN}✅${NC}       ${GREEN}✅${NC}" || \
        echo -e "  --release        ${YELLOW}⚠️${NC}          ${YELLOW}⚠️${NC}         ${GREEN}✅${NC}       ${GREEN}✅${NC}"
    echo ""
    echo -e "  ${CYAN}【macOS】${NC}       App Store  Developer ID  开发机"
    echo -e "  ────────────────────────────────────────────────────────"
    echo -e "  --debug          ${RED}❌${NC}          ${RED}❌${NC}            ${GREEN}✅${NC}"
    echo -e "  --profile        ${RED}❌${NC}          ${RED}❌${NC}            ${GREEN}✅${NC}"
    [[ -n "$devid_cert" ]] && \
        echo -e "  --release        ${YELLOW}⚠️${NC}          ${GREEN}✅${NC}            ${GREEN}✅${NC}" || \
        echo -e "  --release        ${YELLOW}⚠️${NC}          ${RED}❌${NC}            ${GREEN}✅${NC}"
    echo ""
    echo -e "  ${GREEN}✅${NC}=可用  ${YELLOW}⚠️${NC}=缺少配置  ${RED}❌${NC}=Apple限制(debug/profile无法分发)"
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 7. 推荐命令
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  推荐构建命令                                                     ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    [[ "$found_adhoc" == "true" ]] && \
        echo -e "  ${GREEN}Ad Hoc 内测:${NC}   ./scripts/ci/quick_build.sh ios --release → 限 $(echo $adhoc_devices | wc -w | xargs) 台设备"
    [[ "$found_appstore" == "true" ]] && \
        echo -e "  ${GREEN}TestFlight:${NC}    ./scripts/ci/quick_build.sh ios --release --prod --increment"
    [[ -n "$devid_cert" ]] && \
        echo -e "  ${GREEN}macOS 分发:${NC}    ./scripts/ci/quick_build.sh macos --release → 任何人可安装"
    echo ""
}

# ─────────────────────────────────────────────────────────────────────────────
# 设备检查 (快速检查设备能否安装)
# ─────────────────────────────────────────────────────────────────────────────
check_device() {
    local search_udid="$1"
    cd "$PROJECT_DIR"

    # Profile 目录和 bundle ID
    local profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
    local bundle_id="ai.walkinlight.light"

    # 收集 iOS 设备列表
    local ios_devices="" found_dev=false found_adhoc=false found_appstore=false
    if [[ -d "$profile_dir" ]]; then
        for profile in "$profile_dir"/*.mobileprovision; do
            [[ ! -f "$profile" ]] && continue
            local info=$(security cms -D -i "$profile" 2>/dev/null)
            local app_id=$(echo "$info" | grep -A1 "<key>application-identifier</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
            [[ "$app_id" != *"$bundle_id"* ]] && continue

            local has_devices=$(echo "$info" | grep -q "ProvisionedDevices" && echo "yes" || echo "no")
            local has_get_task_allow=$(echo "$info" | grep -A1 "get-task-allow" | grep -q "true" && echo "yes" || echo "no")
            local devices=""
            [[ "$has_devices" == "yes" ]] && devices=$(echo "$info" | awk '/<key>ProvisionedDevices<\/key>/,/<\/array>/' | grep -E "^\s*<string>" | sed 's/<[^>]*>//g' | xargs)

            if [[ "$has_get_task_allow" == "yes" ]]; then
                found_dev=true
                ios_devices="$ios_devices $devices"
            elif [[ "$has_devices" == "yes" ]]; then
                found_adhoc=true
                ios_devices="$ios_devices $devices"
            else
                found_appstore=true
            fi
        done
    fi
    local unique_ios=$(echo "$ios_devices" | tr ' ' '\n' | sort -u | grep -v '^$')

    # 收集 macOS 设备列表
    local macos_devices=""
    for profile in "$profile_dir"/*.provisionprofile; do
        [[ ! -f "$profile" ]] && continue
        local info=$(security cms -D -i "$profile" 2>/dev/null)
        local app_id=$(echo "$info" | grep -A1 "<key>com.apple.application-identifier</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
        if [[ "$app_id" == *"$bundle_id"* ]]; then
            local has_devices=$(echo "$info" | grep -q "ProvisionedDevices" && echo "yes" || echo "no")
            [[ "$has_devices" == "yes" ]] && macos_devices=$(echo "$info" | awk '/<key>ProvisionedDevices<\/key>/,/<\/array>/' | grep -E "^\s*<string>" | sed 's/<[^>]*>//g' | xargs)
            break
        fi
    done

    # Developer ID 检查
    local devid_cert=$(security find-identity -v -p codesigning 2>/dev/null | grep "Developer ID Application" | head -1)

    # 输出结果
    echo ""
    echo -e "  设备: ${CYAN}$search_udid${NC}"
    echo ""

    # iOS 检查
    if echo "$unique_ios" | grep -qi "$search_udid"; then
        echo -e "  ${GREEN}✅ iOS 可安装${NC}"
        [[ "$found_dev" == "true" ]] && echo -e "     • Development (Xcode 直接部署)"
        [[ "$found_adhoc" == "true" ]] && echo -e "     • Ad Hoc (IPA 内测分发)"
        [[ "$found_appstore" == "true" ]] && echo -e "     • TestFlight / App Store"
    else
        echo -e "  ${RED}❌ iOS 未注册${NC} → developer.apple.com 添加设备"
    fi

    # macOS 检查
    if echo "$macos_devices" | grep -qi "$search_udid"; then
        echo -e "  ${GREEN}✅ macOS 可安装${NC}"
        echo -e "     • debug/profile (需安装 Profile)"
        [[ -n "$devid_cert" ]] && echo -e "     • release Developer ID"
    else
        if [[ -n "$devid_cert" ]]; then
            echo -e "  ${GREEN}✅ macOS 可安装${NC} (Developer ID)"
            echo -e "     • release → 任何人可安装"
        else
            echo -e "  ${RED}❌ macOS 未注册${NC} 且无 Developer ID"
        fi
    fi
    echo ""
}

# ─────────────────────────────────────────────────────────────────────────────
# 快速验证 (只编译，不打包)
# ─────────────────────────────────────────────────────────────────────────────
quick_verify() {
    echo -e "${BLUE}🔍 快速验证所有平台...${NC}"
    echo ""

    cd "$PROJECT_DIR"

    # 获取依赖
    echo -e "${CYAN}[1/4] flutter pub get${NC}"
    flutter pub get

    # 分析
    echo -e "${CYAN}[2/4] flutter analyze${NC}"
    flutter analyze --no-fatal-infos || true

    # Android 编译检查
    echo -e "${CYAN}[3/4] Android 编译检查${NC}"
    flutter build apk --debug --target-platform android-arm64 2>&1 | tail -5

    # iOS 编译检查
    echo -e "${CYAN}[4/4] iOS 编译检查${NC}"
    flutter build ios --debug --no-codesign --simulator 2>&1 | tail -5

    echo ""
    echo -e "${GREEN}✅ 验证完成${NC}"
}

# ─────────────────────────────────────────────────────────────────────────────
# 交互式菜单
# ─────────────────────────────────────────────────────────────────────────────
interactive_menu() {
    echo ""
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  AriseEdx 快速打包                                                ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo "  构建平台:"
    echo "    1) Android (APK)"
    echo "    2) iOS (IPA/.app)"
    echo "    3) macOS (DMG)"
    echo "    4) 全部并行"
    echo ""
    echo "  其他:"
    echo "    5) 快速验证 (不打包，只检查能否编译)"
    echo "    6) 查看状态"
    echo "    7) 停止所有构建"
    echo "    0) 退出"
    echo ""
    read -p "选择 [0-7]: " choice

    case $choice in
        1)
            select_mode
            select_env
            start_build android "$BUILD_MODE"
            ;;
        2)
            select_mode
            select_distribution ios
            select_env
            start_build ios "$BUILD_MODE"
            ;;
        3)
            select_mode
            select_distribution macos
            select_env
            start_build macos "$BUILD_MODE"
            ;;
        4)
            select_mode
            select_distribution all
            select_env
            # 同步构建号：取最大值+1
            if [[ "$AUTO_INCREMENT" == "true" ]]; then
                local max_build=$(get_max_build_number)
                SYNC_BUILD_NUM=$((max_build + 1))
                sync_build_numbers "$SYNC_BUILD_NUM"
                echo ""
                echo -e "${CYAN}📦 统一构建号: ${SYNC_BUILD_NUM} (iOS/macOS 同步)${NC}"
            fi
            start_build android "$BUILD_MODE"
            start_build ios "$BUILD_MODE"
            start_build macos "$BUILD_MODE"
            echo ""
            echo -e "${GREEN}所有平台已开始后台构建 (${BUILD_MODE} + ${SERVER_ENV})${NC}"
            echo -e "${CYAN}查看状态: ./scripts/ci/quick_build.sh status${NC}"
            ;;
        5)
            quick_verify
            ;;
        6)
            show_status
            ;;
        7)
            kill_builds
            ;;
        0)
            exit 0
            ;;
        *)
            echo -e "${RED}无效选择${NC}"
            ;;
    esac
}

select_mode() {
    echo ""
    echo "  选择构建模式:"
    echo "    1) debug   - 完整日志，可调试"
    echo "    2) profile - 接近真实性能，可用 DevTools"
    echo "    3) release - 正式发布"
    echo ""
    read -p "选择 [1-3，默认1]: " mode_choice

    case $mode_choice in
        2) BUILD_MODE="profile" ;;
        3) BUILD_MODE="release" ;;
        *) BUILD_MODE="debug" ;;  # 本地打包默认 debug
    esac
}

select_env() {
    echo ""
    echo "  选择服务器环境:"
    echo "    1) dev        - 开发环境 (114.55.60.47:7799)"
    echo "    2) staging    - 预发环境 (114.55.60.47:9933)"
    echo "    3) production - 正式环境 (light.walkinlight.ai)"
    echo ""
    read -r -p "选择 [1-3，默认1]: " env_choice

    case $env_choice in
        2) SERVER_ENV="staging" ;;
        3) SERVER_ENV="production" ;;
        *) SERVER_ENV="dev" ;;  # 本地打包默认 dev
    esac
}

# 选择是否上传 TestFlight
select_upload() {
    # 检查是否已配置 API
    if check_asc_config; then
        echo ""
        echo -e "  ${CYAN}构建完成后上传 TestFlight？${NC}"
        echo "    1) 是 - 自动上传"
        echo "    2) 否 - 仅构建 IPA"
        echo ""
        read -r -p "  选择 [1-2，默认2]: " upload_choice

        if [[ "$upload_choice" == "1" ]]; then
            AUTO_UPLOAD=true
            echo -e "  ${GREEN}→ 构建完成后将自动上传 TestFlight${NC}"
        fi
    else
        echo ""
        echo -e "  ${YELLOW}💡 提示: 可配置自动上传 TestFlight${NC}"
        echo -e "     运行: ${CYAN}./scripts/ci/quick_build.sh setup-asc${NC}"
    fi
}

# 选择分发对象 (iOS/macOS 专用)
select_distribution() {
    local platform=$1

    if [[ "$platform" == "all" ]]; then
        # 全平台：统一询问
        echo ""
        echo -e "  ${CYAN}分发给谁？${NC} (影响 iOS/macOS)"
        echo "    1) 自己调试       - 本地开发测试"
        echo "    2) Ad Hoc 内测    - iOS 限注册设备，macOS Developer ID"
        echo "    3) TestFlight     - iOS 需 Transporter，macOS Developer ID"
        echo ""
        read -r -p "  选择 [1-3，默认1]: " dist_choice

        case $dist_choice in
            2)
                FORCE_DIST="adhoc"
                FORCE_DEVID=true
                AUTO_INCREMENT=true
                echo -e "  ${GREEN}→ Ad Hoc: iOS 蒲公英分发，macOS Developer ID${NC}"
                echo -e "  ${CYAN}   构建号将自动递增${NC}"
                ;;
            3)
                FORCE_DIST="appstore"
                FORCE_DEVID=true
                AUTO_INCREMENT=true
                echo -e "  ${GREEN}→ TestFlight: iOS 需 Transporter 上传，macOS Developer ID${NC}"
                echo -e "  ${CYAN}   构建号将自动递增${NC}"
                ;;
            *)
                FORCE_DIST=""
                FORCE_DEVID=false
                echo -e "  ${GREEN}→ 自己调试: 本地开发模式${NC}"
                ;;
        esac

    elif [[ "$platform" == "ios" ]]; then
        echo ""
        echo -e "  ${CYAN}iOS 分发给谁？${NC}"
        echo "    1) 自己调试       - Xcode 直接装到手机"
        echo "    2) Ad Hoc 内测    - 限已注册设备 (蒲公英/fir.im)"
        echo "    3) TestFlight     - 不限设备 (需 Transporter 上传)"
        echo "    4) App Store      - 正式发布 (需 Transporter 上传)"
        echo ""
        read -r -p "  选择 [1-4，默认1]: " dist_choice

        case $dist_choice in
            2)
                FORCE_DIST="adhoc"
                AUTO_INCREMENT=true
                echo -e "  ${GREEN}→ Ad Hoc: 构建 IPA，可通过蒲公英/fir.im 分发${NC}"
                echo -e "  ${CYAN}   构建号将自动递增${NC}"
                ;;
            3|4)
                FORCE_DIST="appstore"
                AUTO_INCREMENT=true
                echo -e "  ${GREEN}→ TestFlight/App Store: 构建 IPA${NC}"
                echo -e "  ${CYAN}   构建号将自动递增${NC}"
                ;;
            *)
                FORCE_DIST=""
                echo -e "  ${GREEN}→ 自己调试: 构建 .app${NC}"
                ;;
        esac

    elif [[ "$platform" == "macos" ]]; then
        echo ""
        echo -e "  ${CYAN}macOS 分发给谁？${NC}"
        echo "    1) 自己调试     - 仅本机运行"
        echo "    2) 分发给同事   - 任何 Mac 可安装 (Developer ID)"
        echo ""
        read -r -p "  选择 [1-2，默认1]: " dist_choice

        case $dist_choice in
            2)
                FORCE_DEVID=true
                AUTO_INCREMENT=true
                echo -e "  ${GREEN}→ 分发给同事: 将使用 Developer ID 签名${NC}"
                echo -e "  ${CYAN}   构建号将自动递增${NC}"
                ;;
            *)
                FORCE_DEVID=false
                echo -e "  ${GREEN}→ 自己调试: 开发模式${NC}"
                ;;
        esac
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# 主入口
# ─────────────────────────────────────────────────────────────────────────────
main() {
    mkdir -p "$LOG_DIR" "$PID_DIR"

    # 解析参数
    while [[ $# -gt 0 ]]; do
        case $1 in
            --debug)
                BUILD_MODE="debug"
                shift
                ;;
            --profile)
                BUILD_MODE="profile"
                shift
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
                acquire_lock
                start_build "$1" "$BUILD_MODE"
                shift
                ;;
            all)
                acquire_lock
                start_build android "$BUILD_MODE"
                start_build ios "$BUILD_MODE"
                start_build macos "$BUILD_MODE"
                echo ""
                echo -e "${GREEN}✅ 所有平台已开始后台构建${NC}"
                echo -e "${CYAN}   查看状态: $0 status${NC}"
                exit 0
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
                echo ""
                echo "构建模式:"
                echo "  --debug              debug 模式 (有日志，可调试)"
                echo "  --profile            profile 模式 (可用 DevTools)"
                echo "  --release            release 模式"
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
                echo "macOS 特殊选项:"
                echo "  --devid              强制使用 Developer ID 签名 (即使 profile 模式)"
                echo "                       适合内部分发: profile 模式 + 任何人可安装"
                echo ""
                echo "示例:"
                echo "  $0 android --debug --dev           # 开发环境 debug 包"
                echo "  $0 all --debug --staging           # 预发环境 debug 包"
                echo "  $0 ios --release --prod            # 正式环境 release 包"
                echo "  $0 ios --release --increment       # 正式发布 (自动递增版本)"
                echo "  $0 ios --appstore --upload         # 构建并上传 TestFlight"
                echo "  $0 macos --profile --devid         # macOS profile + Developer ID"
                exit 0
                ;;
            *)
                echo -e "${RED}未知参数: $1${NC}"
                exit 1
                ;;
        esac
    done

    # 无参数时进入交互模式
    if [[ $# -eq 0 ]] && [[ -z "${BUILD_MODE:-}" || "$BUILD_MODE" == "release" ]]; then
        acquire_lock
        interactive_menu
    fi
}

main "$@"
