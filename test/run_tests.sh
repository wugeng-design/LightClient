#!/bin/bash

# 测试运行脚本
# 功能：运行所有测试，生成测试报告

echo "🧪 开始运行测试..."

# 运行所有测试
echo "📋 运行所有测试..."
flutter test

# 运行特定模块测试
echo "🔐 运行认证拦截器测试..."
flutter test test/core/http/auth_interceptor_test.dart

echo "🌐 运行HTTP客户端测试..."
flutter test test/core/http/http_client_test.dart

# 生成测试覆盖率报告
echo "📊 生成测试覆盖率报告..."
flutter test --coverage

echo "✅ 测试完成！"
