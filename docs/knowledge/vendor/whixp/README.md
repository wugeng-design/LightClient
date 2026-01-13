# whixp文档

**目的**: whixp第三方库的集成文档、质量保证计划和已知问题修复说明

---

## 📚 文档列表

### 传输层文档

#### [XMPP_TRANSPORT_COMPARISON.md](./XMPP_TRANSPORT_COMPARISON.md)
XMPP over TCP vs WebSocket 的详细对比：
- Stream 开启/关闭方式差异
- TLS 加密流程差异
- 解析模式差异
- 防火墙穿透能力
- whixp 中的实现

**适合阅读对象**: IM 开发者、架构师

---

#### [XMPP_LIBRARY_DECISION.md](./XMPP_LIBRARY_DECISION.md)
XMPP 库选型决策记录 (whixp vs Strophe.js)：
- 候选方案对比
- Mobile 上使用 Strophe.js 的可行性分析
- 选择 whixp 的核心原因
- Strophe.js 在项目中的角色定位
- 风险与缓解措施

**适合阅读对象**: 架构师、技术决策者

---

#### [WEBSOCKET_IMPLEMENTATION_PLAN.md](./WEBSOCKET_IMPLEMENTATION_PLAN.md)
whixp WebSocket 支持实现方案：
- TCP vs WebSocket 架构对比
- 统一点分析 (XmlElement 层)
- 解析器设计 (StreamParser vs FrameParser)
- Transport 重构方案
- 实施步骤和验证清单

**适合阅读对象**: IM 开发者、whixp 贡献者

---

### 质量保证

#### [WHIXP_QUALITY_ASSURANCE_PLAN.md](./WHIXP_QUALITY_ASSURANCE_PLAN.md)
完整的whixp质量保证计划，包括：
- 测试范围和策略
- 三层测试方法（协议合规、功能、性能）
- 工具设计和实施计划
- 成功标准和风险管理

**适合阅读对象**: 技术负责人、QA工程师

---

#### [WHIXP_USAGE_IN_PROJECT.md](./WHIXP_USAGE_IN_PROJECT.md)
whixp库在项目中的使用分析：
- 项目中使用whixp的位置
- 依赖关系分析
- 潜在问题识别
- 升级和维护建议

**适合阅读对象**: 架构师、后端开发者

---

### MAM修复文档

#### [WEB_MAM_FIX.md](./WEB_MAM_FIX.md)
Web端MAM历史消息查询修复详细说明：

**修复的问题**:
1. ❌ 使用错误的IQ type（"get"而非"set"）
2. ❌ 缺少X-Data表单
3. ❌ 缺少FORM_TYPE字段
4. ❌ 参数格式错误
5. ❌ 混淆MAM的end和RSM的before

**修复方案**:
- ✅ 修正MAM 2.0查询XML格式
- ✅ 实现临时message handler接收MAM消息
- ✅ 支持fin标记和limit两种完成方式
- ✅ 添加deleteHandler方法定义

**适合阅读对象**: Web端开发者、问题排查者

**相关代码**: `arise_edx/lib/features/im/data/datasources/xmpp_datasource_web.dart`

---

#### [WEB_MAM_TESTING_GUIDE.md](./WEB_MAM_TESTING_GUIDE.md)
Web端MAM功能测试指南：

**内容**:
1. 测试前准备（构建配置）
2. 在Chrome DevTools中测试
3. Web应用实际测试
4. 预期结果验证
5. 常见问题排查

**适合阅读对象**: QA工程师、Web端开发者

---

## 🎯 文档使用场景

### 场景1: 了解whixp质量问题
**目标**: 理解为什么需要对whixp进行质量测试

**阅读顺序**:
1. 阅读 `WEB_MAM_FIX.md` 了解实际遇到的问题
2. 阅读 `WHIXP_QUALITY_ASSURANCE_PLAN.md` 了解系统化解决方案

---

### 场景2: 修复Web端MAM问题
**目标**: 理解和验证Web端MAM修复

**阅读顺序**:
1. 阅读 `WEB_MAM_FIX.md` 了解问题和修复方案
2. 阅读 `WEB_MAM_TESTING_GUIDE.md` 学习如何测试
3. 查看 `test/xmpp/mam/test_mam_web_debug.html` 对比测试工具

---

### 场景3: 评估whixp在项目中的使用
**目标**: 了解whixp的依赖范围和潜在风险

**阅读顺序**:
1. 阅读 `WHIXP_USAGE_IN_PROJECT.md` 了解使用情况
2. 阅读 `WHIXP_QUALITY_ASSURANCE_PLAN.md` 了解质量保证措施

---

### 场景4: 实施whixp质量测试
**目标**: 开始系统化测试whixp库

**阅读顺序**:
1. 阅读 `WHIXP_QUALITY_ASSURANCE_PLAN.md` 了解整体计划
2. 查看 `arise_edx/test/vendor/whixp/` 测试脚本和工具

---

## 🔍 关键发现

### MAM FORM_TYPE Bug

**问题**: whixp库在构建MAM 2.0查询时，FORM_TYPE字段缺少必需的`var`属性

**位置**: `whixp/lib/src/plugins/mam/mam.dart:135`

**影响**:
- Native端: MAM查询被服务器拒绝，历史消息功能完全不可用
- Web端: 更严重，查询格式完全错误且误解了MAM协议

**解决方案**:
- Native端: 创建 `MamQueryHelper` 类绕过whixp实现
- Web端: 完全重写MAM查询构建和消息接收逻辑

**规范参考**: [XEP-0313 Section 3.1](https://xmpp.org/extensions/xep-0313.html)

**上报状态**:
- [ ] 向whixp仓库提交issue
- [ ] 提交PR修复
- [ ] 跟踪修复进度

---

## 📊 问题统计

| 严重程度 | 数量 | 已解决 | 进行中 | 待处理 |
|---------|------|--------|--------|--------|
| 🔴 严重 | 1    | 0      | 1      | 0      |
| 🟡 中等 | 0    | 0      | 0      | 0      |
| 🟢 轻微 | 0    | 0      | 0      | 0      |
| 待验证  | 4    | -      | -      | 4      |

**详细问题跟踪**: 见下方"关键发现"章节

---

## 🔗 相关资源

### 项目内资源

**测试工具**:
- `test/vendor/whixp/` - whixp质量测试工具和计划
- `test/xmpp/` - XMPP对比测试工具

**修复代码**:
- `arise_edx/lib/features/im_v1/data/datasources/xmpp_datasource_native.dart` - Native端MAM修复
- `arise_edx/lib/features/im_v1/data/datasources/xmpp_datasource_web.dart` - Web端MAM修复

---

### 外部资源

**XMPP规范**:
- [XEP-0313: Message Archive Management](https://xmpp.org/extensions/xep-0313.html)
- [XEP-0004: Data Forms](https://xmpp.org/extensions/xep-0004.html)
- [RFC 6120: XMPP Core](https://xmpp.org/rfcs/rfc6120.html)
- [RFC 6121: XMPP IM](https://xmpp.org/rfcs/rfc6121.html)

**第三方库**:
- [whixp GitHub](https://github.com/vsevex/whixp) - Dart XMPP库
- [whixp pub.dev](https://pub.dev/packages/whixp) - 包发布页面
- [Strophe.js](https://strophe.im/strophejs/) - Web端使用的JavaScript XMPP库

---

## 💡 经验总结

### 第三方库集成的最佳实践

1. **不要盲目信任第三方库**
   - 即使是发布的库也可能存在协议合规性问题
   - 需要进行系统化的测试和验证

2. **建立质量保证机制**
   - 在集成前进行充分测试
   - 建立协议验证工具
   - 记录已知问题和workaround

3. **完善的文档很重要**
   - 记录问题发现过程
   - 详细说明修复方案
   - 提供测试指南

4. **持续监控和更新**
   - 定期检查库的更新
   - 运行回归测试
   - 评估是否需要fork或替换

---

## 📞 问题反馈

### 内部
如果发现新的whixp问题，请：
1. 在 `test/vendor/whixp/known_issues.md` 中记录
2. 创建测试用例复现问题
3. 实现workaround（如果可能）
4. 更新相关文档

### 外部
向whixp upstream报告问题：
- GitHub Issues: https://github.com/vsevex/whixp/issues
- 提供详细的复现步骤和规范引用
- 如可能，提交PR修复

---

**最后更新**: 2025-11-25
**维护者**: 项目团队
**状态**: 📝 持续更新中
