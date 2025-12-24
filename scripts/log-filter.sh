#!/bin/bash
# 过滤 Flutter 运行日志，提取关键信息
#
# 用法:
#   ./scripts/log-filter.sh           # 显示错误和警告
#   ./scripts/log-filter.sh error     # 只显示错误
#   ./scripts/log-filter.sh all       # 显示最后 100 行
#   ./scripts/log-filter.sh search "关键字"  # 搜索关键字

LOG_FILE=".flutter_run.log"

if [ ! -f "$LOG_FILE" ]; then
  echo "日志文件不存在: $LOG_FILE"
  echo "请先运行 ./arise run"
  exit 1
fi

case "$1" in
  error)
    echo "=== 错误信息 ==="
    grep -i "error\|exception\|failed\|failure" "$LOG_FILE" | tail -50
    ;;
  warning)
    echo "=== 警告信息 ==="
    grep -i "warning\|warn" "$LOG_FILE" | tail -50
    ;;
  search)
    if [ -z "$2" ]; then
      echo "用法: ./scripts/log-filter.sh search \"关键字\""
      exit 1
    fi
    echo "=== 搜索: $2 ==="
    grep -i "$2" "$LOG_FILE" | tail -50
    ;;
  all)
    echo "=== 最后 100 行 ==="
    tail -100 "$LOG_FILE"
    ;;
  *)
    echo "=== 错误和警告 ==="
    grep -i "error\|exception\|failed\|warning" "$LOG_FILE" | tail -50
    ;;
esac
