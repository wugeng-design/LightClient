#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# 交互界面函数
# ═══════════════════════════════════════════════════════════════════════════════
#
# 依赖变量:
#   - PROJECT_DIR, BUILD_DIR, LOG_DIR, PID_DIR
#   - BUILD_MODE, SERVER_ENV, DIST_CHANNEL
#   - FORCE_DIST, FORCE_DEVID, AUTO_INCREMENT, AUTO_UPLOAD, AUTO_NOTARIZE, XCODE_HANDOFF
#   - 颜色变量 (RED, GREEN, YELLOW, BLUE, CYAN, NC)
#
# 依赖函数:
#   - start_build, show_status, kill_builds, quick_verify
#   - get_max_build_number, sync_build_numbers
#   - check_asc_config
#
# ═══════════════════════════════════════════════════════════════════════════════

# ─────────────────────────────────────────────────────────────────────────────
# 主菜单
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
            if [[ "$BUILD_MODE" == "release" ]]; then
                AUTO_INCREMENT=true  # Android 也需要构建号递增，多端一致
            fi
            _ask_debug_features
            select_env
            # 设置批次目录（使用下一个构建号）
            local next_build=$(get_build_number_from_file "android")
            [[ "$AUTO_INCREMENT" == "true" ]] && next_build=$((next_build + 1))
            setup_batch_output_dir "$next_build" "$BUILD_MODE" "$SERVER_ENV"
            start_build android "$BUILD_MODE"
            ;;
        2)
            select_mode
            select_distribution ios
            select_env
            # 设置批次目录
            local next_build=$(get_build_number_from_file "ios")
            [[ "$AUTO_INCREMENT" == "true" ]] && next_build=$((next_build + 1))
            setup_batch_output_dir "$next_build" "$BUILD_MODE" "$SERVER_ENV"
            start_build ios "$BUILD_MODE"
            ;;
        3)
            select_mode
            select_distribution macos
            select_env
            # 设置批次目录
            local next_build=$(get_build_number_from_file "macos")
            [[ "$AUTO_INCREMENT" == "true" ]] && next_build=$((next_build + 1))
            setup_batch_output_dir "$next_build" "$BUILD_MODE" "$SERVER_ENV"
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
                echo -e "${CYAN}📦 统一构建号: ${SYNC_BUILD_NUM} (全平台同步)${NC}"
            else
                SYNC_BUILD_NUM=$(get_build_number_from_file "ios")
            fi
            # 创建批次目录
            setup_batch_output_dir "$SYNC_BUILD_NUM" "$BUILD_MODE" "$SERVER_ENV"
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

# ─────────────────────────────────────────────────────────────────────────────
# 选择函数
# ─────────────────────────────────────────────────────────────────────────────

select_mode() {
    echo ""
    echo "  选择构建模式:"
    echo "    1) debug   - 本地调试 (不可分发)"
    echo "    2) release - 分发包 (内测/正式)"
    echo ""
    read -p "选择 [1-2，默认2]: " mode_choice

    case $mode_choice in
        1) BUILD_MODE="debug" ;;
        *) BUILD_MODE="release" ;;  # 默认 release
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

select_notarize() {
    echo ""
    echo -e "  ${CYAN}macOS 签名公证方式？${NC}"
    echo "    1) 命令行公证   - 自动签名 + 提交公证 (需先 setup-notary)"
    echo "    2) Xcode 公证   - 只编译，用 Xcode Archive 签名公证"
    echo "    3) 仅签名       - Developer ID 签名，不公证 (macOS 13+ 可能被阻止)"
    echo ""
    read -r -p "  选择 [1-3，默认2]: " notarize_choice

    case $notarize_choice in
        1)
            if check_notarization_config; then
                AUTO_NOTARIZE=true
                XCODE_HANDOFF=false
                echo -e "  ${GREEN}→ 命令行自动公证${NC}"
            else
                echo -e "  ${YELLOW}⚠️ 未配置公证凭据，改用 Xcode 公证${NC}"
                echo -e "     配置命令行公证: ${CYAN}./scripts/ci/quick_build.sh setup-notary${NC}"
                XCODE_HANDOFF=true
                FORCE_DEVID=false
                echo -e "  ${GREEN}→ 只编译，请用 Xcode 完成签名公证${NC}"
            fi
            ;;
        3)
            AUTO_NOTARIZE=false
            XCODE_HANDOFF=false
            echo -e "  ${GREEN}→ 仅 Developer ID 签名，不公证${NC}"
            ;;
        *)
            # 默认 Xcode 公证
            XCODE_HANDOFF=true
            FORCE_DEVID=false  # 跳过脚本签名
            echo -e "  ${GREEN}→ 只编译，请用 Xcode 完成签名公证${NC}"
            ;;
    esac
}

# 选择分发对象 (iOS/macOS 专用)
select_distribution() {
    local platform=$1

    # debug 模式不支持 IPA 构建，跳过分发选项
    if [[ "$BUILD_MODE" == "debug" ]]; then
        echo ""
        echo -e "  ${YELLOW}⚠️ debug 模式仅支持本地调试，不可分发${NC}"
        echo -e "  ${CYAN}   如需分发，请选择 release 模式${NC}"
        FORCE_DIST=""
        FORCE_DEVID=false
        _ask_debug_features
        return
    fi

    if [[ "$platform" == "all" ]]; then
        # 全平台：统一询问
        echo ""
        echo -e "  ${CYAN}分发方式？${NC}"
        echo "    1) 开发机     - 本地调试，Xcode 直连"
        echo "    2) 直接分发   - iOS 蒲公英/OTA (需注册设备)，macOS DMG"
        echo "    3) TestFlight - iOS TestFlight，macOS DMG"
        echo "    4) 正式上架   - iOS App Store，macOS DMG"
        echo ""
        read -r -p "  选择 [1-4，默认1]: " dist_choice

        case $dist_choice in
            2)
                FORCE_DIST="adhoc"
                FORCE_DEVID=true
                AUTO_INCREMENT=true
                echo -e "  ${GREEN}→ 直接分发: iOS Ad Hoc，macOS Developer ID${NC}"
                _ask_debug_features
                select_notarize
                ;;
            3)
                FORCE_DIST="appstore"
                FORCE_DEVID=true
                AUTO_INCREMENT=true
                echo -e "  ${GREEN}→ TestFlight: iOS TestFlight，macOS Developer ID${NC}"
                _ask_debug_features
                select_upload
                select_notarize
                ;;
            4)
                FORCE_DIST="appstore"
                FORCE_DEVID=true
                AUTO_INCREMENT=true
                DIST_CHANNEL="appstore"
                echo -e "  ${GREEN}→ 正式上架: iOS App Store，macOS Developer ID${NC}"
                echo -e "  ${CYAN}   构建号将自动递增${NC}"
                select_upload
                select_notarize
                ;;
            *)
                FORCE_DIST=""
                FORCE_DEVID=false
                echo -e "  ${GREEN}→ 开发机: 本地调试模式${NC}"
                _ask_debug_features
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
                _ask_debug_features
                ;;
            3)
                FORCE_DIST="appstore"
                AUTO_INCREMENT=true
                echo -e "  ${GREEN}→ TestFlight: 构建 IPA${NC}"
                echo -e "  ${CYAN}   构建号将自动递增${NC}"
                _ask_debug_features
                select_upload
                ;;
            4)
                FORCE_DIST="appstore"
                AUTO_INCREMENT=true
                DIST_CHANNEL="appstore"
                echo -e "  ${GREEN}→ App Store: 构建 IPA (无调试功能)${NC}"
                echo -e "  ${CYAN}   构建号将自动递增${NC}"
                select_upload
                ;;
            *)
                FORCE_DIST=""
                echo -e "  ${GREEN}→ 自己调试: 构建 .app${NC}"
                _ask_debug_features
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
                _ask_debug_features
                select_notarize
                ;;
            *)
                FORCE_DEVID=false
                echo -e "  ${GREEN}→ 自己调试: 无签名，仅本机${NC}"
                _ask_debug_features
                ;;
        esac
    fi
}

# 内部函数：询问是否包含调试功能
_ask_debug_features() {
    echo ""
    echo -e "  ${CYAN}包含调试功能？${NC}"
    echo "    1) 是 - 内部测试版 (环境切换、调试按钮)"
    echo "    2) 否 - 正式版 (无调试功能)"
    echo ""
    read -r -p "  选择 [1-2，默认1]: " debug_choice

    if [[ "$debug_choice" == "2" ]]; then
        DIST_CHANNEL="appstore"
        echo -e "  ${GREEN}→ 正式版: 无调试功能${NC}"
    else
        DIST_CHANNEL="internal"
        echo -e "  ${GREEN}→ 内部测试版: 包含调试功能${NC}"
    fi
    # 只在 iOS/macOS 分发时显示（由 select_distribution 设置 AUTO_INCREMENT）
    if [[ "$AUTO_INCREMENT" == "true" ]]; then
        echo -e "  ${CYAN}   构建号将自动递增${NC}"
    fi
}
