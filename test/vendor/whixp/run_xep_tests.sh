#!/bin/bash

# whixp XEP高级功能测试运行脚本
#
# 用法:
#   ./run_xep_tests.sh                    # 使用默认配置
#   ./run_xep_tests.sh --custom           # 使用自定义配置
#   ./run_xep_tests.sh --help             # 显示帮助

set -e  # 遇到错误立即退出

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# 打印函数
print_section() {
    echo ""
    echo -e "${BOLD}${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}${CYAN}$1${NC}"
    echo -e "${BOLD}${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
}

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

print_info() {
    echo -e "${CYAN}ℹ️  $1${NC}"
}

# 显示帮助
show_help() {
    cat << EOF
whixp XEP高级功能测试运行脚本

用法:
    $0 [选项]

选项:
    --help              显示此帮助信息
    --custom            使用自定义配置
    --file-upload       只运行文件上传测试
    --advanced          只运行高级XEP测试
    --all               运行所有测试（默认）

默认配置:
    JID:            test1@114.55.60.47
    Password:       test1password
    WebSocket:      ws://114.55.60.47:5280/ws
    测试接收者:      test2@114.55.60.47
    MUC房间:        testroom@conference.114.55.60.47

自定义配置示例:
    $0 --custom \\
        --jid=your@server.com \\
        --password=yourpass \\
        --ws=ws://server.com:5280/ws \\
        --recipient=test@server.com \\
        --muc=room@conference.server.com

EOF
    exit 0
}

# 检查依赖
check_dependencies() {
    print_section "检查依赖"

    # 检查dart
    if ! command -v dart &> /dev/null; then
        print_error "未找到dart命令，请安装Dart SDK"
        exit 1
    fi
    print_success "Dart SDK: $(dart --version 2>&1 | head -1)"

    # 检查flutter（用于文件上传测试）
    if ! command -v flutter &> /dev/null; then
        print_warning "未找到flutter命令，文件上传测试将被跳过"
        FLUTTER_AVAILABLE=false
    else
        print_success "Flutter SDK: $(flutter --version | head -1)"
        FLUTTER_AVAILABLE=true
    fi
}

# 运行高级XEP测试
run_advanced_xep_tests() {
    print_section "运行XEP高级功能测试"

    cd "$(dirname "$0")/functional"

    if [ "$USE_CUSTOM_CONFIG" = true ]; then
        print_info "使用自定义配置运行测试..."
        dart test_xep_advanced_features.dart \
            --jid="$TEST_JID" \
            --password="$TEST_PASSWORD" \
            --ws="$TEST_WS" \
            --recipient="$TEST_RECIPIENT" \
            --muc="$TEST_MUC"
    else
        print_info "使用默认配置运行测试..."
        dart test_xep_advanced_features.dart
    fi

    if [ $? -eq 0 ]; then
        print_success "XEP高级功能测试完成"
        return 0
    else
        print_error "XEP高级功能测试失败"
        return 1
    fi
}

# 运行文件上传测试
run_file_upload_tests() {
    if [ "$FLUTTER_AVAILABLE" = false ]; then
        print_warning "跳过文件上传测试（需要Flutter）"
        return 0
    fi

    print_section "运行XEP-0363文件上传测试"

    cd "$(dirname "$0")/../../.."

    print_info "运行文件上传单元测试..."
    flutter test test/features/im/unit/datasources/file_upload_test.dart --reporter expanded

    if [ $? -eq 0 ]; then
        print_success "文件上传测试完成"
        return 0
    else
        print_error "文件上传测试失败"
        return 1
    fi
}

# 生成测试报告
generate_report() {
    print_section "测试报告"

    local total_tests=0
    local passed_tests=0
    local failed_tests=0

    # 统计结果（这里简化处理）
    total_tests=$((XEP_TESTS_RESULT + FILE_TESTS_RESULT))

    if [ $XEP_TESTS_RESULT -eq 0 ]; then
        ((passed_tests++))
    else
        ((failed_tests++))
    fi

    if [ "$FLUTTER_AVAILABLE" = true ] && [ $FILE_TESTS_RESULT -eq 0 ]; then
        ((passed_tests++))
    fi

    echo ""
    echo "总测试套件: $total_tests"
    echo -e "${GREEN}通过: $passed_tests${NC}"
    if [ $failed_tests -gt 0 ]; then
        echo -e "${RED}失败: $failed_tests${NC}"
    fi
    echo ""

    if [ $failed_tests -eq 0 ]; then
        print_success "🎉 所有测试通过！"
        return 0
    else
        print_error "⚠️  部分测试失败"
        return 1
    fi
}

# 主流程
main() {
    # 默认配置
    USE_CUSTOM_CONFIG=false
    RUN_MODE="all"
    TEST_JID="test1@114.55.60.47"
    TEST_PASSWORD="test1password"
    TEST_WS="ws://114.55.60.47:5280/ws"
    TEST_RECIPIENT="test2@114.55.60.47"
    TEST_MUC="testroom@conference.114.55.60.47"

    # 解析命令行参数
    while [[ $# -gt 0 ]]; do
        case $1 in
            --help)
                show_help
                ;;
            --custom)
                USE_CUSTOM_CONFIG=true
                shift
                ;;
            --jid=*)
                TEST_JID="${1#*=}"
                shift
                ;;
            --password=*)
                TEST_PASSWORD="${1#*=}"
                shift
                ;;
            --ws=*)
                TEST_WS="${1#*=}"
                shift
                ;;
            --recipient=*)
                TEST_RECIPIENT="${1#*=}"
                shift
                ;;
            --muc=*)
                TEST_MUC="${1#*=}"
                shift
                ;;
            --file-upload)
                RUN_MODE="file-upload"
                shift
                ;;
            --advanced)
                RUN_MODE="advanced"
                shift
                ;;
            --all)
                RUN_MODE="all"
                shift
                ;;
            *)
                print_error "未知参数: $1"
                show_help
                ;;
        esac
    done

    print_section "whixp XEP高级功能测试套件"
    echo "测试开始时间: $(date '+%Y-%m-%d %H:%M:%S')"
    echo ""

    if [ "$USE_CUSTOM_CONFIG" = true ]; then
        print_info "测试配置:"
        echo "  JID: $TEST_JID"
        echo "  WebSocket: $TEST_WS"
        echo "  测试接收者: $TEST_RECIPIENT"
        echo "  MUC房间: $TEST_MUC"
    fi

    # 检查依赖
    check_dependencies

    # 运行测试
    XEP_TESTS_RESULT=0
    FILE_TESTS_RESULT=0

    case $RUN_MODE in
        "all")
            run_advanced_xep_tests || XEP_TESTS_RESULT=$?
            run_file_upload_tests || FILE_TESTS_RESULT=$?
            ;;
        "advanced")
            run_advanced_xep_tests || XEP_TESTS_RESULT=$?
            ;;
        "file-upload")
            run_file_upload_tests || FILE_TESTS_RESULT=$?
            ;;
    esac

    # 生成报告
    generate_report
    FINAL_RESULT=$?

    echo ""
    echo "测试结束时间: $(date '+%Y-%m-%d %H:%M:%S')"

    exit $FINAL_RESULT
}

# 执行主流程
main "$@"
