#!/bin/bash

# whixp核心功能测试统一脚本
#
# 功能：运行所有Week 1核心功能测试（连接、消息、Presence）
# 使用：./run_core_tests.sh [options]

set -e  # 遇到错误立即退出

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# 默认配置
SERVER="114.55.60.47"
PORT="5222"
DOMAIN="114.55.60.47"
USER1="test1"
PASSWORD1="test1password"
USER2="test2"
PASSWORD2="test2password"
RUN_ALL=true
RUN_CONNECTION=false
RUN_MESSAGING=false
RUN_PRESENCE=false
RUN_PROTOCOL=true

# 打印帮助
print_help() {
    cat <<EOF
whixp核心功能测试统一脚本

使用方法:
    ./run_core_tests.sh [options]

选项:
    -h, --help              显示此帮助信息
    --server HOST           XMPP服务器地址 (默认: $SERVER)
    --port PORT             XMPP服务器端口 (默认: $PORT)
    --domain DOMAIN         XMPP域名 (默认: $DOMAIN)
    --user1 USER            测试用户1 (默认: $USER1)
    --password1 PASS        测试用户1密码 (默认: $PASSWORD1)
    --user2 USER            测试用户2 (默认: $USER2)
    --password2 PASS        测试用户2密码 (默认: $PASSWORD2)
    --connection            只运行连接测试
    --messaging             只运行消息测试
    --presence              只运行Presence测试
    --no-protocol           跳过协议验证器测试
    --all                   运行所有测试 (默认)

示例:
    # 运行所有测试
    ./run_core_tests.sh

    # 只运行连接测试
    ./run_core_tests.sh --connection

    # 使用自定义服务器
    ./run_core_tests.sh --server my.xmpp.server --domain example.com

    # 运行消息和Presence测试，跳过协议验证
    ./run_core_tests.sh --messaging --presence --no-protocol
EOF
}

# 解析命令行参数
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            print_help
            exit 0
            ;;
        --server)
            SERVER="$2"
            shift 2
            ;;
        --port)
            PORT="$2"
            shift 2
            ;;
        --domain)
            DOMAIN="$2"
            shift 2
            ;;
        --user1)
            USER1="$2"
            shift 2
            ;;
        --password1)
            PASSWORD1="$2"
            shift 2
            ;;
        --user2)
            USER2="$2"
            shift 2
            ;;
        --password2)
            PASSWORD2="$2"
            shift 2
            ;;
        --connection)
            RUN_ALL=false
            RUN_CONNECTION=true
            shift
            ;;
        --messaging)
            RUN_ALL=false
            RUN_MESSAGING=true
            shift
            ;;
        --presence)
            RUN_ALL=false
            RUN_PRESENCE=true
            shift
            ;;
        --no-protocol)
            RUN_PROTOCOL=false
            shift
            ;;
        --all)
            RUN_ALL=true
            shift
            ;;
        *)
            echo -e "${RED}未知选项: $1${NC}"
            print_help
            exit 1
            ;;
    esac
done

# 如果指定了具体测试，则只运行那些测试
if [ "$RUN_ALL" = false ]; then
    if [ "$RUN_CONNECTION" = false ] && [ "$RUN_MESSAGING" = false ] && [ "$RUN_PRESENCE" = false ]; then
        echo -e "${RED}错误: 必须至少选择一个测试${NC}"
        print_help
        exit 1
    fi
fi

# 打印标题
echo -e "${BOLD}${CYAN}═══════════════════════════════════════════════════════════${NC}"
echo -e "${BOLD}${CYAN}   whixp核心功能测试套件${NC}"
echo -e "${BOLD}${CYAN}═══════════════════════════════════════════════════════════${NC}"
echo ""
echo -e "${BOLD}测试配置:${NC}"
echo -e "  服务器: ${CYAN}$SERVER:$PORT${NC}"
echo -e "  域名: ${CYAN}$DOMAIN${NC}"
echo -e "  用户1: ${CYAN}$USER1@$DOMAIN${NC}"
echo -e "  用户2: ${CYAN}$USER2@$DOMAIN${NC}"
echo ""

# 获取脚本所在目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"

# 检查package_config.json
if [ ! -f "$PROJECT_ROOT/.dart_tool/package_config.json" ]; then
    echo -e "${RED}错误: 未找到 .dart_tool/package_config.json${NC}"
    echo -e "${YELLOW}请先运行: cd $PROJECT_ROOT && flutter pub get${NC}"
    exit 1
fi

# 测试结果统计
TOTAL_TESTS=0
PASSED_TESTS=0
FAILED_TESTS=0
FAILED_TEST_NAMES=()

# 运行单个测试
run_test() {
    local test_name="$1"
    local test_file="$2"
    shift 2
    local test_args=("$@")

    echo ""
    echo -e "${BOLD}${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}运行: $test_name${NC}"
    echo -e "${BOLD}${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

    TOTAL_TESTS=$((TOTAL_TESTS + 1))

    if dart --packages="$PROJECT_ROOT/.dart_tool/package_config.json" \
        "$SCRIPT_DIR/$test_file" "${test_args[@]}"; then
        PASSED_TESTS=$((PASSED_TESTS + 1))
        echo -e "${GREEN}✅ $test_name - 通过${NC}"
    else
        FAILED_TESTS=$((FAILED_TESTS + 1))
        FAILED_TEST_NAMES+=("$test_name")
        echo -e "${RED}❌ $test_name - 失败${NC}"
    fi
}

# 运行协议验证器测试
if [ "$RUN_PROTOCOL" = true ]; then
    echo -e "${BOLD}${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}${YELLOW}Phase 1: 协议验证器测试${NC}"
    echo -e "${BOLD}${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

    run_test "连接协议验证器" "protocol/validate_connection.dart"
    run_test "消息协议验证器" "protocol/validate_messaging.dart"
    run_test "Presence协议验证器" "protocol/validate_presence.dart"
fi

# 运行功能测试
echo ""
echo -e "${BOLD}${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BOLD}${YELLOW}Phase 2: 功能测试${NC}"
echo -e "${BOLD}${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

# 连接测试
if [ "$RUN_ALL" = true ] || [ "$RUN_CONNECTION" = true ]; then
    run_test "连接和认证测试" "functional/test_connection.dart" \
        --server "$SERVER" \
        --port "$PORT" \
        --username "$USER1" \
        --password "$PASSWORD1" \
        --domain "$DOMAIN"
fi

# 消息测试
if [ "$RUN_ALL" = true ] || [ "$RUN_MESSAGING" = true ]; then
    run_test "消息收发测试" "functional/test_messaging.dart" \
        --server "$SERVER" \
        --port "$PORT" \
        --sender "$USER1" \
        --sender-password "$PASSWORD1" \
        --receiver "$USER2" \
        --receiver-password "$PASSWORD2" \
        --domain "$DOMAIN"
fi

# Presence测试
if [ "$RUN_ALL" = true ] || [ "$RUN_PRESENCE" = true ]; then
    run_test "Presence管理测试" "functional/test_presence.dart" \
        --server "$SERVER" \
        --port "$PORT" \
        --user1 "$USER1" \
        --password1 "$PASSWORD1" \
        --user2 "$USER2" \
        --password2 "$PASSWORD2" \
        --domain "$DOMAIN"
fi

# 打印测试报告
echo ""
echo -e "${BOLD}${CYAN}═══════════════════════════════════════════════════════════${NC}"
echo -e "${BOLD}${CYAN}   测试报告${NC}"
echo -e "${BOLD}${CYAN}═══════════════════════════════════════════════════════════${NC}"
echo ""
echo -e "${BOLD}测试统计:${NC}"
echo -e "  总计: ${BOLD}$TOTAL_TESTS${NC} 个测试"
echo -e "  通过: ${GREEN}${BOLD}$PASSED_TESTS${NC} 个"
echo -e "  失败: ${RED}${BOLD}$FAILED_TESTS${NC} 个"
echo ""

if [ ${#FAILED_TEST_NAMES[@]} -gt 0 ]; then
    echo -e "${RED}${BOLD}失败的测试:${NC}"
    for test_name in "${FAILED_TEST_NAMES[@]}"; do
        echo -e "  ${RED}❌ $test_name${NC}"
    done
    echo ""
fi

if [ $FAILED_TESTS -eq 0 ]; then
    echo -e "${GREEN}${BOLD}✅ 所有测试通过！${NC}"
    echo ""
    exit 0
else
    echo -e "${RED}${BOLD}❌ 有 $FAILED_TESTS 个测试失败${NC}"
    echo ""
    exit 1
fi
