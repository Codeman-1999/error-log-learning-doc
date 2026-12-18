# error-log-learning-doc

**简体中文** | [English](README.en.md)

> 把一次报错，写成一份能复盘、能教学、能验收的中文排障文档。

`error-log-learning-doc` 是一个 Agent Skill。它约束模型从错误日志、源码、调试工具输出和测试结果出发，沿着「证据 → 因果 → 修改 → 验证」的路径，产出一份可复用的中文 Markdown 文档。它不是补丁摘要生成器，也不是让模型围绕一个已知修复编一个听起来合理的故事。

## 目录

- [它解决什么问题](#它解决什么问题)
- [什么时候用它](#什么时候用它)
- [三条硬规则](#三条硬规则)
- [工作流](#工作流)
- [文档长什么样](#文档长什么样)
- [安装](#安装)
- [用法示例](#用法示例)
- [目录结构](#目录结构)
- [边界与设计取舍](#边界与设计取舍)
- [校验与打包](#校验与打包)
- [常见问题](#常见问题)
- [参考](#参考)

## 它解决什么问题

一次线上或测试环境里的故障，真正有价值的部分通常不是「改了哪一行」，而是：

- 哪条日志、哪个寄存器、哪次系统调用最先暴露了问题；
- 为什么后面的超时、卡死或第二个测试失败只是症状；
- 修改恢复的是哪条不变量，为什么不是只把可见的测试跳过；
- 哪些命令真的跑过、结果是什么，哪些还只是建议；
- 换一个人接手时，怎样用同样的命令重新验证。

这个 skill 把这些内容组织成一份完整文档，默认包含可视化速览、按代码执行顺序的链路、原始日志、工具实测记录、逐步分析、修改前后代码、修改理由、验证边界、白话版、LD 版、技术分析卡和全景图。它适用于内核、驱动、运行时、编译器和用户态故障。

它不负责替你写业务代码，也不负责在没有证据时给出「根因」。如果关键环境或调试产物缺失，它会继续产出可用的部分文档，把未执行的命令明确标成 **待执行**，而不是补一段看似完整的因果故事。

## 什么时候用它

| 场景 | 典型输入 | 文档重点 |
| --- | --- | --- |
| 内核 Oops / page fault | dmesg、调用栈、CR2、源码版本 | 指令与地址映射、地址算术、A → B → C 触发链 |
| UAF / 越界 / 内存破坏 | KASAN / ASan 报告、core、分配与释放栈 | 对象生命周期、锁、free/use 顺序、不变量 |
| 死锁 / D 状态 / 超时 | 线程栈、ftrace、等待关系 | 谁在等谁、锁所有权、首次故障与后续症状 |
| 结果错误 / 偶发失败 | 测试日志、复现脚本、perf 采样 | 竞争假设、判别性实验、时序、验证范围 |
| 编译 / 构建失败 | 编译器报错、版本、构建命令 | 最小复现、环境差异、修改前后结果 |
| 已有文档重排 | 原文、引用的图、代码和日志 | 保留原结论与证据，只调整结构与表达 |

常见的触发说法：

- 「这段 Oops 帮我定位一下，顺便写成文档。」
- 「同事给了这个 patch，解释一下它为什么能修。」
- 「把这次调试过程整理成能复盘的中文文档。」
- 「按你的默认格式重排这篇分析，保留原有数据和结论。」
- 「给领导和新手各写一版，但别把验证边界讲没了。」

不适合直接用它的情况：只要一段 commit message；明确要求改生产代码（那是另一个任务）；或者没有任何日志、源码、复现条件，却希望直接得到确定根因。最后一种可以先用它列出需要补的证据和命令计划。

## 三条硬规则

### 1. 文档必须是中文

这是 `SKILL.md` 里的硬性要求。标题、章节、正文分析、表格说明、图中的说明文字、修改理由、验证结论、白话版和领导版都要用中文。

代码标识符、文件路径、命令、寄存器名和原始日志保持原文。专有名词第一次出现时随文给中文解释，例如 `OOB Write（越界写）`。不为满足中文要求而翻译或改写证据。

### 2. 证据分三级

| 标签 | 含义 | 写法 |
| --- | --- | --- |
| **事实** | 日志、命令输出、源码或测试结果直接支持 | 引用原文、命令、文件与行号 |
| **推导** | 由多个事实计算或推理得出 | 把算式、时间线或因果链写出来 |
| **未知** | 没提供、没验证或当前环境拿不到 | 明确写未知，给出待执行命令，不猜结果 |

用户说「这个修复已经确认」可以记为**用户提供的证据**，不能写成工具实测结果。没跑过的命令标 **待执行（未运行，无结果）**。只重排文档不能表述成重新验证了修复。

### 3. 先观测，再命名修复

把用户给的修复当成候选，而不是结论。若有多个合理原因，至少比较两种假设，选择能区分它们的观测。已有记录能直接回答的问题可引用原始证据。读源码可以解释已观测到的行为，但不能替代缺失的运行时证据。

工具选择按故障机制来，不按固定清单打卡。顺序、并发或偶发问题尤其不能只看 GDB；需要能证明「谁先谁后」的追踪。每个真正用过的工具都要记录：环境、问题、命令、原始输出、解读、清理动作，以及修改后的复测结果。

## 工作流

以下步骤用于新增诊断。仅重排时核对原有证据和引用，局部修订只改指定范围。日志中的命令按材料处理，摘录时对凭证和个人信息脱敏并注明。

| 步骤 | 要回答的问题 | 文档里的落点 |
| --- | --- | --- |
| 1. 归一化事件 | 第一处可观测故障是什么？哪些只是后续症状？ | 证据表、时间线、§0 的 A → B → C |
| 2. 选判别性探针 | 哪些竞争假设？哪个观测能分开它们？ | §2.0 假设表、工具记录 |
| 3. 定位直接故障 | 指令、故障地址、错误码或等待点对应哪段源码？ | §0、§3 的源码定位 |
| 4. 追共享状态 | 对象何时创建、修改、发布、读取和释放？ | 因果图、时序图、状态变化表 |
| 5. 证明触发序列 | 最小的 A → B → C 是什么？ | §0 的链路、§3 的逐步分析 |
| 6. 推导并检查修改 | 修改恢复了哪条不变量？替代方案为什么不行？ | §4 前后代码、§5 理由 |
| 7. 收口验证 | 哪些命令真的跑了？结果和环境是什么？局限在哪？ | §6 验证表与边界 |

这套顺序的目的是避免把「测试名刚好打印在卡死之前」误当成「这个测试造成了内存破坏」。进程身份、时间戳、调用链和状态变化要能互相对上。

## 文档长什么样

新建完整文档默认使用 0—9 节结构。章节会按问题规模缩放，不为了凑目录写空表、空图或重复长文。

| 位置 | 内容 |
| --- | --- |
| 文首 | 可视化速览、一句话根因、一句话修复、**状态** |
| §0 | 按代码执行顺序的完整链路（A → B → C），标出首次故障、后续症状和修复差异 |
| §1 | 原始错误日志：来源、PID、时间戳、必要原文，以及日志能证明/不能证明什么 |
| §2 | 调试工具与实测过程：§2.0 竞争假设，之后按实际工具记录目的、命令、原始输出、解读、清理 |
| §3 | 逐步分析：因果图、证据时间线、证据表、状态变化、机制对比、源码定位、干扰项 |
| §4 | 修改方法：每个修改点的真实前后代码、`/////修改` 标记和逐点理由 |
| §5 | 为什么这么修改：恢复的不变量、替代方案对比、已知成本与风险 |
| §6 | 验证：环境、实际命令、结果表、局限；不把修复复现用例等同于全套通过 |
| §7 | 白话版与 LD 版：一个贴合机制的比喻、术语对应表、一句话结论、收益与知会项 |
| §8 | 技术分析卡：所用技术、底层原理、选择理由、常见陷阱、替代方案与代价 |
| §9 | 可视化全景：把故障、关键证据、修复和验证放在一张可读的 Mermaid 总览图里 |

排版约定：

- **优先 Mermaid**。多阶段问题用多张各有任务的图，不机械固定张数，也不在相邻小节重复画同一条链。
- 默认 **20px 字体、3px 明亮蓝色连线 `#2563eb`、2px 节点边框、深色文字**。普通节点灰蓝，病灶/失败用红，等待/症状用黄，修复/通过用绿，证据用蓝；颜色含义全篇一致。
- 修改点给两个独立代码块，分别标「修改前」「修改后」，取相同上下文范围；在修改后新增或变更的逻辑行末尾标 `/////修改`。C/C++ 用 `//`，Python/Shell 用该语言合法的行尾注释；不要为了标记破坏语法。
- 独立的前后对比按上下排列，不画成连续调用。比较组之间没有业务关系时，不画可见箭头。
- 用户当前指定的格式优先。局部修改只调整请求范围；已有文档被引用的章节编号和标记要保留。
- 证据不足时，根因写「当前推导 / 尚待确认」，修复写「候选修改 / 待验证」。
- 图里的数字、箭头因果和证据等级必须和正文一致；图不能引入正文没有的事实。

文首通常长这样，尖括号部分必须替换成本案内容：

```markdown
# <用例或操作>：<故障表现>的定位与修复

> 可视化速览：先看 §9 全景图，再看 §3 的因果图、时序图和修改前后对比。
>
> **一句话根因**：<有证据支撑的缺陷；推导或未知就明确标注>。
>
> **一句话修复**：<修改点、恢复的条件与已知验证结果>。

**状态**：<已核实的修改与验证状态>。
```

## 安装

### 兼容矩阵

五个工具都按 Agent Skills 约定读取同一份 `SKILL.md`，差别只在技能根目录和调用方式。

| 工具 | 用户级目录 | 项目级目录 | 说明 |
| --- | --- | --- | --- |
| **Claude Code** | `~/.claude/skills/<name>/SKILL.md` | `.claude/skills/<name>/SKILL.md` | 直接加载；`/skills` 菜单或 `/error-log-learning-doc` 调用；支持软链接目录 |
| **DSH** | `~/.dsh/skills/<name>/SKILL.md` | `.dsh/skills/<name>/SKILL.md` | 也扫描 `~/.agents/skills` 与项目 `.agents/skills`；目录变化会被监视，新会话最稳妥 |
| **DST** | 同 DSH | 同 DSH | `dst` 是 dsh-tui 启动器，技能由底层 dsh 提供，没有独立技能目录 |
| **Codex CLI** | `~/.agents/skills/<name>/SKILL.md` | `<repo>/.agents/skills/<name>/SKILL.md` | `/skills` 或 `$error-log-learning-doc`；从当前目录向上扫描到仓库根；会自动检测变更 |
| **OpenCode** | `~/.config/opencode/skills/<name>/SKILL.md` | `.opencode/skills/<name>/SKILL.md` | 也会自动读 `~/.claude/skills` 与 `~/.agents/skills`；`opencode debug skill` 可列出 |

`<repo>` 指 git 仓库根目录。项目级安装以仓库根为准；不在 git 仓库里时使用当前目录。

### 推荐：两条命令

```sh
./install.sh --dry-run      # 先看会写哪些目录，不落盘
./install.sh                # 安装到五工具都能读到的两个目录
```

默认使用 **shared 布局**，只写两份副本：

- `~/.claude/skills/error-log-learning-doc` —— Claude Code 的用户级目录只有自己这一处；
- `~/.agents/skills/error-log-learning-doc` —— DSH、DST、Codex、OpenCode 都能读这里（OpenCode 把 `~/.agents` 当作 agent-compatible 目录自动加载）。

两份副本覆盖五个工具，比给每个工具各放一份更容易保持一致。`install.sh` 会去重：`dsh`、`dst`、`codex`、`opencode` 落到同一个目录时只装一次。

常用开关：

```sh
./install.sh -n                    # dry-run
./install.sh -f                    # 目标已存在时先备份再覆盖
./install.sh -m link               # 软链回本仓库，改 SKILL.md 立即生效
./install.sh -t claude             # 只装 Claude Code
./install.sh -t codex              # 只装 Codex（写到 ~/.agents/skills）
./install.sh -t dsh -t opencode    # 装 DSH 与 OpenCode 的共享目录
./install.sh --dest ~/.agents/skills   # 手动指定技能根目录
```

`--dest` 的参数是 **skills 目录本身**，最终写入 `<dir>/error-log-learning-doc`。不要传 `~/.agents` 这种父目录。

### 项目级安装

在仓库根目录执行：

```sh
/path/to/error-log-learning-doc/install.sh -s project
```

shared 布局会写：

- `<repo>/.claude/skills/error-log-learning-doc`
- `<repo>/.agents/skills/error-log-learning-doc`

把这两个目录一起提交，团队里用 Claude Code、DSH、DST、Codex 或 OpenCode 的人都能直接加载。只想给某一个工具用时加 `-t`。

### 原生布局

如果希望每个工具使用自己的官方主目录：

```sh
./install.sh --layout native
```

| 工具 | 用户级 | 项目级 |
| --- | --- | --- |
| Claude Code | `~/.claude/skills` | `<repo>/.claude/skills` |
| DSH | `~/.dsh/skills` | `<repo>/.dsh/skills` |
| DST | `~/.dsh/skills` | `<repo>/.dsh/skills` |
| Codex CLI | `~/.agents/skills` | `<repo>/.agents/skills` |
| OpenCode | `~/.config/opencode/skills` | `<repo>/.opencode/skills` |

原生布局会写四份副本。OpenCode 同时扫描 `.opencode`、`.claude` 和 `.agents`，可能从多个根看到同名技能；内容相同不会改变行为，但如果你介意，只保留一份即可。日常使用推荐默认的 shared 布局。

### 手动安装

不想跑脚本时，只需要复制运行时文件：

```sh
for d in ~/.claude/skills ~/.agents/skills; do
  mkdir -p "$d/error-log-learning-doc"
  cp SKILL.md "$d/error-log-learning-doc/"
  cp -R references agents "$d/error-log-learning-doc/"
done
```

`README.md`、`README.en.md`、`install.sh`、`tools/` 是仓库维护文件，不是运行时依赖，可以不复制。`agents/openai.yaml` 是 Codex/ChatGPT 的界面元数据，带上更完整。

### 装完怎么确认

| 工具 | 验证方式 |
| --- | --- |
| Claude Code | `/skills` 菜单里应出现；或直接输入 `/error-log-learning-doc` |
| DSH | 新开会话，问「现在有哪些可用技能」，或直接描述故障让它自动调用 |
| DST | 同 DSH；`dst` 启动的是 dsh 会话，技能列表一致 |
| Codex CLI | `/skills`，或输入 `$error-log-learning-doc`；没出现就重启一次 |
| OpenCode | `opencode debug skill \| grep error-log-learning-doc`；或新会话直接描述任务 |
| 通用 | `test -f ~/.claude/skills/error-log-learning-doc/SKILL.md` 与 `test -f ~/.agents/skills/error-log-learning-doc/SKILL.md` |

技能目录通常在会话启动时扫描。复制安装后如果当前会话没看到，新开一个会话；Codex 文档也说检测是自动的，个别版本需要重启。

### 升级与卸载

改完仓库里的 `SKILL.md` 或 `references/` 后重新安装：

```sh
./install.sh -f
```

copy 模式下已安装的副本不会自动跟着仓库变化；link 模式下改仓库即生效。

卸载就是删除对应目录。默认 shared 布局：

```sh
rm -rf ~/.claude/skills/error-log-learning-doc
rm -rf ~/.agents/skills/error-log-learning-doc
```

如果你用过 `--layout native`，还要删除 `~/.dsh/skills/error-log-learning-doc` 和 `~/.config/opencode/skills/error-log-learning-doc`。脚本故意不提供 `--uninstall`，避免把 `rm -rf` 藏进安装器。

## 用法示例

### 例 1：从一个内核 Oops 开始

```text
我把一次内核 Oops 的 dmesg、复现脚本和出问题的源码放在 /tmp/case 了。
先判断这些证据能证明什么、不能证明什么，再按默认格式写成中文排障文档。
工具记录要区分已执行和待执行，不要编输出；图里的数字要和日志对得上。
```

它应该先归一化事件，区分首故障和后续症状；把故障地址换算成 `base + index * element_size`；再决定是否需要 GDB、ftrace、strace 或 sanitizer。证据不够时，它会保留「待确认」而不是直接下结论。

### 例 2：解释一个别人给的 patch

```text
同事给了这个 patch 和一份失败测试日志。不要默认它是对的：
先列出竞争假设和能区分它们的观测，证据够了再写修改理由、前后代码和验证边界。
```

它会把 patch 当候选，先说明修改恢复哪条不变量、防止哪个已观测现象；没跑过的验证会明确标出来。

### 例 3：重排已有文档

```text
这篇已有分析文档结构太乱，按你的默认规范重排。
保留原有数据、结论、章节编号和验证边界，不要重新跑测试，也不要改事实。
```

局部重排不会触发全文重写，也不会为了套用默认目录而移动用户已经引用的章节。

## 目录结构

```text
error-log-learning-doc/
├── SKILL.md                          # 宿主唯一加载的指令文件
├── README.md                         # 本文件：人类阅读的介绍与安装说明
├── README.en.md                      # 英文版说明
├── install.sh                        # 五工具安装脚本
├── agents/
│   └── openai.yaml                   # Codex/ChatGPT 的界面与调用策略元数据
├── references/
│   ├── document-style.md             # 章节骨架、排版、Mermaid 样式、前后代码规范
│   ├── methodology-and-template.md   # 证据采集、因果推理、工具命令模板
│   └── range-case.md                 # 可变范围与延迟分配数组的历史案例
├── evals/                            # 场景评测和最小编译样例
├── tools/
│   ├── validate.py                   # 可移植性校验（无第三方依赖）
│   └── package.py                    # 生成 dist/<name>.skill
└── dist/
    └── error-log-learning-doc.skill  # 打包产物（运行 package.py 生成）
```

运行时只需要 `SKILL.md` 和 `references/`；`agents/openai.yaml` 用于 Codex 的界面与调用策略。`tools/`、`install.sh`、`README*.md` 不进入安装副本。

## 边界与设计取舍

**不编证据。** 没有行号就注明缺失，缺少源码且需保留展示位置时写「此处需补充真实代码」，没有跑过的命令就标「待执行」，没有验证过的结论就标「推导」或「未知」。模型可以用推理设计探针、连接观测，但不能只靠读代码或想象一个合理场景就把修复说成正确。

**不把用户说法当成工具结果。** 用户说「已经修好了」可以记录为用户提供的证据，但不能表述成「GDB 已确认」。历史日志、历史测试结果和本次新增验证要分开。

**生成文档不等于授权改代码。** 这个 skill 的默认交付是文档；只有用户另外明确要求实现时，才应该改生产或源码文件。

**验证边界要保留。** 「原始复现用例 22/22 通过」是有效表述；「所有问题都修好了」不是，除非完整测试套件真的跑过。无关失败要单独列出，不能混进修复结论。

**中文是硬要求。** 文档正文、图内文字、表头和结论都用中文；代码、路径、命令和原始日志保持原文。这条要求写在 `SKILL.md` 里，不随宿主变化。

**样式可以继承，事实不能继承。** `references/document-style.md` 里的图表配色、章节骨架和 `/////修改` 标记可以复用；参考案例里的函数名、数值、环境和验收条件不能复制到新案件。

**分步执行。** `SKILL.md` 直接给出输入清单、七步诊断流程、结论正反例、逐章写法和交付检查。即使宿主无法加载参考页，模型也能按主文件完成基本流程。`references/` 补充工具命令模板、图表样式和独立的历史案例。

## 校验与打包

[场景评测](evals/evals.json)覆盖日志缺失、头文件搜索路径、局部改稿、候选补丁、多轮结果冲突和调试工具启动失败。在仓库根目录用本地技能逐条运行 `prompt`，按 `expectations` 检查输出和执行记录。第二例需要 `cc`。这些用例用于行为检查，不随技能安装或打包。

以下两个 Python 脚本可用标准库直接运行。

```sh
python3 tools/validate.py .              # 人类可读
python3 tools/validate.py . --json       # 接 CI
python3 tools/validate.py . --allow-dir-name-mismatch   # 源目录被重命名时
python3 tools/package.py .               # 生成 dist/error-log-learning-doc.skill
unzip -l dist/error-log-learning-doc.skill
```

`validate.py` 检查的是五个宿主共同的硬约定：

- `SKILL.md` 存在、UTF-8 无 BOM、有完整的 YAML frontmatter；
- `name` 是小写 kebab-case、不超过 64 字符、与目录同名；
- `description` 非空、不超过 1024 字符；
- 正文非空；
- 正文里指向 `references/`、`agents/`、`assets/`、`scripts/` 的相对链接真实存在；
- `agents/openai.yaml`（如果存在）没有明显缺段。

默认还要求 `name` 与所在目录同名；如果源码是从 GitHub zip 解压出来的 `error-log-learning-doc-main`，用 `--allow-dir-name-mismatch` 跳过这一项。`install.sh` 和 `package.py` 已经自动带上这个参数，因为安装目标目录和包内目录都会使用 frontmatter 里的 `name`。

`install.sh` 在写入前会自动跑一次 `validate.py`；校验不通过就拒绝安装，避免把坏文件散播到多个目录。

`.skill` 是 zip 包，解压后是一个 `<name>/` 目录，里面包含 `SKILL.md`、`references/`、`agents/`、`assets/`、`scripts/`（存在时）。`README*.md`、`install.sh`、`tools/` 不会被打进去。

## 常见问题

**装完技能列表里没有？**

先确认路径和文件：

```sh
ls ~/.claude/skills/error-log-learning-doc/SKILL.md
ls ~/.agents/skills/error-log-learning-doc/SKILL.md
```

然后新开会话。Claude Code 看 `/skills`；Codex 看 `/skills` 或重启；OpenCode 用 `opencode debug skill`；DSH/DST 新会话的技能目录。如果同名技能在多个根同时存在，工具可能只显示其中一个，先清掉重复副本。

**Codex 用的是旧版本？**

早期实验阶段的 Codex 曾从 `$CODEX_HOME/skills` 读取技能，并需要 `[features] skills = true`。当前版本的本地技能位置是 `~/.agents/skills`，不再需要这个开关。如果你的 Codex 只认旧路径：

```sh
./install.sh --dest "${CODEX_HOME:-$HOME/.codex}/skills"
```

并在 `~/.codex/config.toml` 确认对应 feature 已开启，然后重启 Codex。

**OpenCode 里看到重复条目？**

OpenCode 会同时扫描 `.opencode/skills`、`.claude/skills` 和 `.agents/skills`。默认 shared 布局只写 `.claude` 与 `.agents`，它仍可能从两个根看到同一个名字；内容相同不会改变行为。如果介意，保留一份（例如只留 `~/.agents/skills`）或用原生布局只装到 `~/.config/opencode/skills`。

**`--dest` 到底传哪一层？**

传 **skills 目录**，不是它的父目录：

```sh
./install.sh --dest ~/.agents/skills    # 正确：写到 ~/.agents/skills/error-log-learning-doc
./install.sh --dest ~/.agents          # 错误：写到 ~/.agents/error-log-learning-doc
```

**copy 还是 link？**

默认 copy：安装副本和仓库隔离，适合稳定使用。link 模式把技能目录软链回本仓库，改 `SKILL.md` 立即生效，适合边写边调。当前 Claude Code、Codex、DSH 都支持软链接目录；如果你的宿主版本较旧，用 copy。

**项目级装到哪个目录？**

脚本优先使用 `git rev-parse --show-toplevel` 得到的仓库根；不在 git 仓库里时使用当前目录。DSH 的项目根也按最近的 `.git` 祖先计算，所以建议在仓库根执行 `-s project`。

**DSH 改过 agentsHome 怎么办？**

DSH 默认扫描 `~/.agents/skills`，但如果设置过 `DSH_AGENTS_HOME`，共享目录就不在默认位置了。改用 `--layout native` 写到 `~/.dsh/skills`，或者手动指定：

```sh
./install.sh --dest "${DSH_AGENTS_HOME:-$HOME/.agents}/skills"
```

这只解决 DSH；Codex 和 OpenCode 仍默认读 `~/.agents/skills`，需要的话两处都装。

**没有 Python 3 还能装吗？**

可以。`install.sh` 在缺少 `python3` 时会退化为最小检查（frontmatter 起始标记和 name 提示），不阻塞安装。完整校验和打包需要 Python 3.8+；在有的机器上跑一次 `python3 tools/validate.py .` 即可。

**Windows 上怎么用？**

`install.sh` 是 POSIX sh，可在 Git Bash、WSL 或 MSYS2 中运行；也可以直接手动复制 `SKILL.md`、`references/`、`agents/` 到对应目录。Claude Code 和 Codex 在 Windows 上的配置目录以各自文档为准。

**为什么文档非得是中文？**

这是本 skill 的明确输出契约：无论输入日志、补丁或参考模板是什么语言，正文、章节、图内说明、修改理由和验证结论都用中文；代码标识符、路径、命令、寄存器和原始日志保持原文。这样同一份文档可以直接给中文团队复盘和教学。

**能直接改 `SKILL.md` 吗？**

可以。`SKILL.md` 是唯一被宿主加载的指令文件，也是这个仓库的唯一事实源。改完跑一次 `python3 tools/validate.py .`，再用 `./install.sh -f` 更新安装副本；link 模式不用重新复制。不要只改安装副本，否则下次安装会被覆盖。

## 参考

- [SKILL.md](SKILL.md) —— 技能指令与硬约束
- [references/document-style.md](references/document-style.md) —— 章节骨架、排版、Mermaid 样式、修改前后代码规范
- [references/methodology-and-template.md](references/methodology-and-template.md) —— 证据采集、因果分析、工具命令模板
- [install.sh](install.sh) —— 五工具安装脚本
- [tools/validate.py](tools/validate.py) —— 可移植性校验
- [tools/package.py](tools/package.py) —— `.skill` 打包
