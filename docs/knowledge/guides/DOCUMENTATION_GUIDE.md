# 文档存放规则指南

> 本文档定义项目中各类文档的存放位置和用途

---

## 目录结构概览

```
ariseEdx/
├── docs/                           # 项目文档
│   ├── knowledge/                  # 📚 长期知识库（跨任务引用）
│   │   ├── architecture/           # 系统架构文档
│   │   ├── guides/                 # 开发指南和规范
│   │   ├── modules/                # 模块专属知识
│   │   ├── testing/                # 测试相关文档
│   │   └── vendor/                 # 第三方库文档
│   └── README.md                   # 项目 README
│
├── openspec/                       # OpenSpec 规范驱动开发
│   ├── specs/                      # 🎯 当前真相（已实现的能力）
│   │   └── [capability]/spec.md
│   ├── changes/                    # 🚧 进行中的变更
│   │   ├── [change-id]/            # 每个变更一个目录
│   │   │   ├── proposal.md         # 提案（为什么、什么）
│   │   │   ├── tasks.md            # 任务清单
│   │   │   ├── design.md           # 技术设计（可选）
│   │   │   ├── reference/          # 支持文档
│   │   │   └── specs/              # 规范增量
│   │   └── archive/                # 📁 已完成变更存档
│   │       └── [archived-id]/      # 归档的变更
│   └── project.md                  # 项目约定
```

---

## 文档放置决策树

```
新建文档？
│
├─ 是当前任务的支持文档吗？
│   └─ ✅ 是 → openspec/changes/<change-id>/reference/
│
├─ 是长期参考知识吗？
│   ├─ 系统架构相关？ → docs/knowledge/architecture/
│   ├─ 开发规范/流程？ → docs/knowledge/guides/
│   ├─ 特定模块知识？ → docs/knowledge/modules/<module>/
│   ├─ 测试相关？ → docs/knowledge/testing/
│   └─ 第三方库？ → docs/knowledge/vendor/<library>/
│
├─ 是已完成工作的存档吗？
│   └─ ✅ 是 → openspec/changes/archive/<id>/ (通过 openspec archive 命令)
│
└─ 是能力规范吗？
    └─ ✅ 是 → openspec/specs/<capability>/
```

---

## 详细说明

### 1. `docs/knowledge/` - 长期知识库

**用途**: 跨任务、长期有效的参考文档

| 子目录 | 内容 | 示例 |
|--------|------|------|
| `architecture/` | 系统架构、设计模式 | ARCHITECTURE.md, AUTH_GUIDE.md |
| `guides/` | 开发规范、流程指南 | DEVELOPMENT_GUIDE.md, 本文档 |
| `modules/<name>/` | 模块专属知识（类层级、设计决策） | modules/im/CLASS_HIERARCHY.md |
| `testing/` | 测试策略、测试指南 | TEST_STRUCTURE.md |
| `vendor/<lib>/` | 第三方库使用文档 | vendor/whixp/USAGE_GUIDE.md |

**特点**:
- ✅ 长期有效，定期更新
- ✅ 可被多个任务引用
- ✅ 不与特定变更绑定

### 2. `openspec/changes/<id>/` - 进行中的变更

**用途**: 当前正在进行的任务文档

| 文件 | 必需 | 内容 |
|------|------|------|
| `proposal.md` | ✅ | 为什么做、做什么、影响范围 |
| `tasks.md` | ✅ | 实现任务清单 |
| `design.md` | 可选 | 技术设计决策 |
| `reference/` | 可选 | 支持文档（设计稿、分析、规范等） |
| `specs/` | ✅ | 规范增量（ADDED/MODIFIED/REMOVED） |

**特点**:
- ✅ 任务进行时使用
- ✅ 任务完成后归档
- ✅ 与 OpenSpec 工作流集成

### 3. `openspec/changes/archive/` - 已完成变更存档

**用途**: 已完成工作的存档，记录开发历程

| 命名格式 | 内容 | 示例 |
|----------|------|------|
| `YYYY-MM-DD-<id>/` | 归档的变更 | `2025-11-archive-im-v2/` |
| 包含 | proposal.md + tasks.md + reference/ | 完整变更历史 |

**特点**:
- ✅ 已完成的工作
- ✅ 保留历史记录
- ✅ 通过 `openspec archive` 命令创建
- ❌ 不再主动更新

### 4. `openspec/specs/` - 能力规范

**用途**: 记录系统当前具备的能力（真相来源）

**特点**:
- ✅ 反映已实现的功能
- ✅ 由 `openspec archive` 更新
- ❌ 不直接手动修改

---

## 生命周期示例

### 任务：实现 IM v3

```
1️⃣ 任务开始 - 创建 openspec/changes/add-im-v3/
   ├── proposal.md (为什么做 IM v3)
   ├── tasks.md (实现任务清单)
   ├── design.md (技术架构)
   └── reference/ (支持文档)
       ├── architecture/
       ├── design/
       └── specs/

2️⃣ 任务进行中 - 更新 tasks.md 进度，补充 reference/

3️⃣ 任务完成 - 执行 openspec archive add-im-v3
   - changes/add-im-v3/ → changes/archive/YYYY-MM-DD-add-im-v3/
   - specs/ 更新为新的真相

4️⃣ 长期知识沉淀
   - 值得长期保留的知识 → docs/knowledge/modules/im/
   - 历史记录保留在 → openspec/changes/archive/
```

---

## 常见错误

### ❌ 错误 1: 在 lib/ 下放文档
```
lib/features/im_v2/ARCHITECTURE.md  ← 错！
```
**正确**: `docs/knowledge/modules/im/` 或 `openspec/changes/<id>/reference/`

### ❌ 错误 2: 长期知识放 openspec/changes
```
openspec/changes/add-im-v3/reference/CLASS_HIERARCHY.md  ← 错！（这是长期知识）
```
**正确**: `docs/knowledge/modules/im/CLASS_HIERARCHY.md`

### ❌ 错误 3: 已完成工作不归档
```
任务完成后文档仍在 openspec/changes/  ← 错！
```
**正确**: 执行 `openspec archive <change-id>` 归档

---

## 快速判断表

| 问题 | 答案 | 存放位置 |
|------|------|----------|
| 这是当前任务的临时文档吗？ | 是 | `openspec/changes/<id>/reference/` |
| 这是长期有效的架构知识吗？ | 是 | `docs/knowledge/architecture/` |
| 这是特定模块的专属知识吗？ | 是 | `docs/knowledge/modules/<module>/` |
| 这是开发规范或指南吗？ | 是 | `docs/knowledge/guides/` |
| 这是已完成工作的记录吗？ | 是 | `openspec/changes/archive/<id>/` |
| 这是系统当前具备的能力规范吗？ | 是 | `openspec/specs/<capability>/` |

---

## 与 CLAUDE.md 的关系

`CLAUDE.md` 中已引用的关键文档：
- `@docs/knowledge/architecture/ARCHITECTURE.md` - 系统架构
- `@docs/knowledge/guides/DEVELOPMENT_GUIDE.md` - 开发规范
- `@docs/knowledge/modules/im/CLASS_HIERARCHY.md` - IM 类层级（长期知识）
- `@docs/knowledge/guides/DOCUMENTATION_GUIDE.md` - 本文档
- `@openspec/changes/archive/2025-11-archive-im-v2/reference/IM_DEVELOPMENT_GUIDE.md` - IM 开发指南（存档）
- `@openspec/changes/archive/2025-01-archive-im-v1/reference/design/IM_DESIGN_AND_DECISION.md` - IM 设计决策（存档）

---

**最后更新**: 2025-12-01
**维护者**: AriseEdx 开发组
