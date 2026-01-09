# Tasks: 测试基础设施建设

> **状态: ✅ 已归档 (核心目标完成)**
> 归档日期: 2026-01-09
>
> 测试数量从 24 个提升到 864 个，核心目标达成。
> CI/CD 部分未实施，2 个测试文件需同步更新（eventBusProvider、vcardsDao）。

---

## 1. 紧急修复 - 让测试跑起来 (Day 1-2)

- [ ] 1.1 修复 pubspec.yaml 依赖路径
  - **File**: `pubspec.yaml:42-44`
  - **Change**: `../../flutter_chat_ui` → `../flutter_chat_ui`
  - **Change**: `../../whixp` → `../whixp`
  - **验证**: `flutter pub get` 成功

- [ ] 1.2 验证依赖安装成功
  - **Run**: `flutter pub get`
  - **Expected**: 无错误，所有依赖正确解析
  - **验证**: `flutter doctor` 检查环境

- [ ] 1.3 运行现有测试并记录基线
  - **Run**: `flutter test --reporter=expanded | tee test_baseline.txt`
  - **统计**: 通过/失败/跳过数量
  - **生成**: 基线报告文档

- [ ] 1.4 修复失败的测试用例
  - **分析**: `test_baseline.txt` 中的失败原因
  - **修复**: 逐个修复失败的测试
  - **或**: 标记 `@skip` 并记录 TODO
  - **目标**: 所有24个测试通过

## 2. CI/CD 搭建 - 自动化测试 (Day 3-5)

- [ ] 2.1 创建 GitHub Actions 工作流
  - **File**: `.github/workflows/test.yml`
  - **Trigger**: `push`, `pull_request`
  - **Jobs**: test (运行测试 + 生成覆盖率)
  - **参考**: GitHub Actions Flutter 示例

- [ ] 2.2 配置覆盖率工具
  - **Install**: lcov (CI 环境)
  - **Run**: `flutter test --coverage`
  - **Generate**: `coverage/lcov.info`

- [ ] 2.3 生成覆盖率报告
  - **Run**: `genhtml coverage/lcov.info -o coverage/html`
  - **Upload**: Codecov / 作为 Artifact 保存
  - **可视化**: HTML 报告可访问

- [ ] 2.4 设置覆盖率门禁
  - **Threshold**: 60% (可配置)
  - **Action**: 低于门禁 → CI 失败
  - **Script**: 解析 lcov 文件，计算总覆盖率

- [ ] 2.5 配置 PR 状态检查
  - **Branch Protection**: main 分支保护
  - **Require**: CI 测试通过才能合并
  - **Display**: PR 页面显示测试结果

## 3. 测试工具引入 - Mock 能力 (Day 6-8)

- [ ] 3.1 添加 mockito 依赖
  - **File**: `pubspec.yaml` (dev_dependencies)
  - **Add**: `mockito: ^5.4.4`
  - **Add**: `build_runner: ^2.8.0`
  - **Run**: `flutter pub get`

- [ ] 3.2 配置 Mock 代码生成
  - **Create**: `build.yaml` (如需自定义配置)
  - **Run**: `flutter pub run build_runner build --delete-conflicting-outputs`
  - **验证**: Mock 文件生成成功

- [ ] 3.3 启用 Patrol E2E 框架
  - **File**: `pubspec.yaml:188-191`
  - **Uncomment**: `integration_test`, `patrol`
  - **Verify**: `patrol.yaml` 配置正确
  - **Run**: 示例 E2E 测试验证

- [ ] 3.4 添加测试辅助工具
  - **Add**: `fake_async: ^1.3.1` (时间控制)
  - **Add**: `http_mock_adapter: ^0.6.1` (网络 Mock)
  - **Update**: `pubspec.yaml`

## 4. 测试规范建立 - 文档体系 (Day 9-10)

- [ ] 4.1 编写测试编写指南
  - **File**: `docs/testing/TESTING_GUIDE.md`
  - **Content**:
    - 单元测试编写规范
    - Widget 测试编写规范
    - 集成测试编写规范
    - E2E 测试编写规范
    - 测试命名规范
    - 测试组织结构

- [ ] 4.2 编写 Mock 使用指南
  - **File**: `docs/testing/MOCK_GUIDE.md`
  - **Content**:
    - mockito 基础使用
    - Mock XMPP 连接示例
    - Mock 数据库示例
    - Mock 网络请求示例
    - fake_async 时间控制示例

- [ ] 4.3 创建测试数据工厂
  - **File**: `test/helpers/test_data_factory.dart`
  - **Content**:
    - `TestDataFactory.createUser()` - 创建测试用户
    - `TestDataFactory.createMessage()` - 创建测试消息
    - `TestDataFactory.createConversation()` - 创建测试会话
    - `TestDataFactory.createPresence()` - 创建在线状态

- [ ] 4.4 编写 IM 手工测试清单
  - **File**: `docs/testing/IM_MANUAL_TEST.md`
  - **Content**:
    - 发版前必测场景清单
    - 异常场景清单
    - 性能测试清单
    - 测试记录模板

## 5. IM 测试补充 - Level 1 单元测试 (Day 11-12)

- [ ] 5.1 补充消息状态测试
  - **File**: `test/features/im_v2/unit/domain/message_status_test.dart`
  - **Coverage**: 消息状态机 (pending → sent → delivered → read)
  - **Coverage**: 状态转换边界情况

- [ ] 5.2 补充会话排序测试
  - **File**: `test/features/im_v2/unit/domain/conversation_sort_test.dart`
  - **Coverage**: 按最后消息时间排序
  - **Coverage**: 置顶会话优先
  - **Coverage**: 未读数影响排序

- [ ] 5.3 补充未读数计算测试
  - **File**: `test/features/im_v2/unit/domain/unread_counter_test.dart`
  - **Coverage**: 单聊未读数计算
  - **Coverage**: 群聊未读数计算
  - **Coverage**: 免打扰会话未读数

- [ ] 5.4 补充消息映射测试
  - **File**: `test/features/im_v2/unit/data/message_mapper_test.dart`
  - **Coverage**: XMPP Stanza → ImMessage 转换
  - **Coverage**: 各种消息类型 (文本、图片、文件等)
  - **Coverage**: 特殊字段处理 (reply, media 等)

- [ ] 5.5 补充数据库查询测试
  - **File**: `test/features/im_v2/unit/data/database_query_test.dart`
  - **Coverage**: 消息分页查询逻辑
  - **Coverage**: 会话列表查询逻辑
  - **Coverage**: 未读数聚合查询

## 6. (可选) Mock 集成测试 - Level 2 (Week 2)

- [ ] 6.1 创建 Mock 辅助类
  - **File**: `test/helpers/mock_xmpp_connection.dart`
  - **Generate**: `@GenerateMocks([XmppConnection])`

- [ ] 6.2 编写消息接收流程测试
  - **File**: `test/features/im_v2/integration/message_receive_flow_test.dart`
  - **Flow**: Mock Stanza → Processor → Database → Event

- [ ] 6.3 编写消息发送流程测试
  - **File**: `test/features/im_v2/integration/message_send_flow_test.dart`
  - **Flow**: UI → Repository → Mock XMPP → 状态更新

- [ ] 6.4 编写在线状态流程测试
  - **File**: `test/features/im_v2/integration/presence_flow_test.dart`
  - **Flow**: Presence Stanza → Processor → Provider

## 7. 验收 - 确保目标达成 (Day 13-14)

- [ ] 7.1 验证所有测试可运行
  - **Run**: `flutter test`
  - **Expected**: 24个现有测试 + 5个新增单元测试 = 29个测试
  - **Result**: 全部通过

- [ ] 7.2 验证 CI 自动化
  - **Push**: 提交代码到分支
  - **Check**: GitHub Actions 自动运行测试
  - **Verify**: PR 页面显示测试结果

- [ ] 7.3 验证覆盖率报告
  - **Run**: `flutter test --coverage`
  - **Generate**: `genhtml coverage/lcov.info -o coverage/html`
  - **Open**: `coverage/html/index.html`
  - **Check**: 覆盖率数据准确

- [ ] 7.4 验证测试文档完整性
  - **Check**: `docs/testing/TESTING_GUIDE.md` 内容完整
  - **Check**: `docs/testing/MOCK_GUIDE.md` 示例可运行
  - **Check**: `docs/testing/IM_MANUAL_TEST.md` 清单完整

- [ ] 7.5 验证覆盖率达标
  - **Run**: 覆盖率统计脚本
  - **Target**: 整体覆盖率 ≥ 60% (从14%提升)
  - **Target**: IM 单元测试层覆盖率 ≥ 70%

- [ ] 7.6 团队培训
  - **培训**: 如何编写单元测试
  - **培训**: 如何使用 Mock 工具
  - **培训**: 如何查看覆盖率报告
  - **培训**: 如何执行手工测试清单

## Progress Tracking

**总任务数**: 36 个
**已完成**: 0 个
**进行中**: 0 个
**待开始**: 36 个

**预计工时**: 80 人时 (2周，1人全职)
**实际工时**: (待填写)

## Notes

- Task 6.x (Mock 集成测试) 为可选任务，优先完成 Task 1-5
- IM 功能测试 (真实 XMPP 服务器) 暂不纳入此 Change
- 手工测试清单用于短期补充自动化测试的不足
