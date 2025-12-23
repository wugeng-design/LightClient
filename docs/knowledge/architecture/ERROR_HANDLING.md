# 错误处理架构

## 概述

本文档说明了AriseEdx应用中401错误和认证拦截器的处理架构，包括并发处理、请求排队、刷新逻辑等。

## 核心流程

### **1. 请求拦截** 📤
```
新请求 → 检查是否正在刷新 → 等待刷新完成 → 添加Token → 发送请求
```

### **2. 三种刷新失败场景** 🎯

| 场景 | 失败处理 | 用户影响 | 后续行为 |
|------|----------|----------|----------|
| **主动刷新失败** | 不踢出用户 | 无感知 | 继续正常运行 |
| **401触发刷新失败** | 改为未登录态 | 需要重新登录 | 所有请求失败 |
| **refreshToken请求401** | 直接登出 | 立即登出 | 清理所有状态 |

### **3. 401错误处理** 🔒

#### **处理逻辑**
```
401错误 → 检查请求类型
         ↓
    refreshToken请求 → 直接登出
         ↓
    其他请求 → 检查是否正在刷新
              ↓
        正在刷新 → 加入等待队列
              ↓
        未在刷新 → 开始刷新Token
```

#### **关键实现**
```dart
@override
void onError(DioException err, ErrorInterceptorHandler handler) {
  if (err.response?.statusCode == 401) {
    if (_isRefreshTokenRequest(err.requestOptions)) {
      _handleRefreshToken401Error(err, handler); // 直接登出
    } else {
      _handle401ErrorWithLock(err, handler); // 正常刷新逻辑
    }
  }
}
```

## 智能拦截器实现

### **1. Dio Lock机制** 🔒

**解决方案**：
```dart
// 使用Dio内置的等待机制
if (_isRefreshing) {
  await _waitForRefresh(); // 简单等待刷新完成
}
```

### **2. 智能401错误处理** 🧠

**处理流程**：
```
1. 检测到401错误
2. 如果正在刷新，加入等待队列
3. 第一个401请求：尝试刷新Token
4. 刷新成功 → 通知所有等待请求 → 重试所有请求
5. 刷新失败 → 通知所有等待请求失败 → 改为未登录态
```

### **3. 并发401请求处理** 🔄

**场景**：多个请求同时遇到401错误
```
请求A (401) → 开始刷新Token
请求B (401) → 加入等待队列
请求C (401) → 加入等待队列

刷新成功 → 通知A、B、C → 所有请求重试
刷新失败 → 通知A、B、C失败 → 改为未登录态
```

## 核心实现

### **请求处理** 📤
```dart
Future<void> _getTokenWithDioLock(RequestOptions options) async {
  if (_isRefreshing) {
    await _waitForRefresh();
  }
  
  final token = await authNotifier.getCurrentToken();
  if (token != null) {
    options.headers['Authorization'] = 'Bearer $token';
  }
}
```

### **401错误处理** 🔒
```dart
@override
void onError(DioException err, ErrorInterceptorHandler handler) {
  if (err.response?.statusCode == 401) {
    if (_isRefreshTokenRequest(err.requestOptions)) {
      _handleRefreshToken401Error(err, handler); // 直接登出
    } else {
      _handle401ErrorWithLock(err, handler); // 正常刷新逻辑
    }
  }
}
```

## 并发处理

### **关键场景**
- **多个401请求**: 第一个触发刷新，其他等待
- **刷新失败**: 统一通知所有等待请求失败
- **refreshToken请求401**: 直接登出用户

### **核心特性**
- **单例刷新**: 避免重复刷新操作
- **请求排队**: 新请求等待，401请求重试
- **统一通知**: 刷新结果统一处理
- **用户体验**: 无感知刷新，快速响应

## 优势分析

### **用户体验优化** 🎯
- **主动刷新失败无影响**: 用户无感知，继续正常使用
- **401错误智能处理**: 自动尝试刷新Token，失败则改为未登录态
- **refreshToken请求401直接登出**: 避免无限循环，立即登出用户

### **开发体验优化** 👨‍💻
- **代码简化**: 移除复杂的Completer管理
- **错误处理**: 更优雅的错误处理机制
- **维护性**: 使用Dio标准机制，更易维护

## 总结

错误处理架构实现了智能并发处理、请求排队机制、区分处理逻辑，确保应用在各种网络环境下提供稳定可靠的认证体验。

---

**版本**: v1.0  
**更新**: 2025-01-23  
**维护团队**: AriseEdx开发组
