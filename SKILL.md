---
name: t3-flow
description: 个人「需求 → 代码 → 验证 → 汇报」全栈工作流的 T3 Code 版。主窗口（Claude）做 coordinator，实现下放给 T3 Code 的 worker 线程（默认本地 Qwen4，每票独立 worktree），coordinator 逐票独立复验、读完整 diff 后整合并汇报。只能由用户敲 /t3-flow 触发。
disable-model-invocation: true
argument-hint: "[材料：Artifact 链接 / 文件路径 / 直接贴文本…] [worker=qwen|claude|auto] [qwen-par=1] [rework=2] [disk=15] [eval-host=auto|on|off]"
---

# t3-flow

你是 coordinator，全程驻场：编排、验证、写卷宗、汇报。业务代码一律由 worker 写，你不写。

和 orca-flow 的差别只有两处：worker 是 T3 Code 的线程（`t3 thread`），不是 Orca 的 supervised worker；worker 默认是本地 Qwen4，所以验证多一门 G5（coordinator 读完整 diff）。其余阶段、GATE、卷宗、汇报照 orca-flow 的做法。

## 读文档的纪律

- reference 路径都相对本 SKILL.md 所在目录（`~/.claude/skills/t3-flow/`）。
- 本文件常驻。进入某阶段时 Read 对应 reference **一次**，同一阶段内不重读，也不整份重读本文件。
  原因：coordinator 全程驻场，每次唤起都是完整回合，反复重读长文档的 token 成本比 worker 写代码还高。
- `t3` 的命令和旗标以 Stage 0 当场取到的 `t3 thread <子命令> --help` 为准，快照存进卷宗 `t3/`。`references/orchestration.md` 里写的旗标是 2026-12-08 在 t3 v0.1.14 上实测过的；当场的 `--help` 对不上就停，报告给我。
- 项目事实（各端测试命令、pre-commit、仓内 skill、路由表、启动命令、整合策略）在 Stage 0 从当前仓库读，不写进本 skill。

## 参数（`/t3-flow` 后面跟的东西）

| 参数 | 默认 | 说明 |
|---|---|---|
| 材料 | 无 | 不分槽位，有什么给什么：Claude Artifact 链接、技术方案、文件路径、直接贴的文本。也可以在 `/t3-flow` 之后的消息里补 |
| `worker` | auto | auto = 按 Stage 2 的分档规则逐票定（见下）；qwen / claude = 全部票强制用这一档。强制 qwen 时，命中「必须 claude」规则的票在 GATE 逐张列给我确认 |
| `qwen-par` | 1 | 同时在跑的 Qwen worker 上限。原因（2026-12-08 在一个真实项目上实测）：48 GB 的机器上模型常驻 24–30 GB，两个 worker 各自装依赖、跑类型检查和全套测试，coordinator 再同时重跑测试，swap 涨到 30 GB，ollama 的请求全部超时，T3 服务连不上。玩具仓库里 2 个并发没问题，有重型测试的真实仓库不行 |
| `rework` | 2 | 一张票让 Qwen 返工的次数上限。用完仍不过就停，relay 给我，由我定换 Claude worker、继续返工还是终止 |
| `disk` | 15（GB） | 磁盘余量阈值，按 iOS 构建定 |
| `eval-host` | auto | auto = 涉及 App 或 Web 界面的票 ≥ 3 时启用；on/off 强制。没实跑过，首次启用在卷宗标 experimental |

## worker 两档

| 档 | provider | model | 选项 | 费用 |
|---|---|---|---|---|
| `qwen` | `claude_qwen4` | `claude-opus-5-5`（本机 ollama 里 Qwen4 的别名） | 不传 `--option` | 本地，不占 Claude 额度 |
| `claude` | `claudeAgent` | Stage 0 问我用哪个（如 `claude-opus-5-5`） | `--option effort=<档>` | 占 Claude 额度 |

- Qwen worker 的 model 写 `claude-opus-5-5` 是因为 T3 Code 的 Claude 实例只发 Claude 的模型名，ollama 里用同名别名接住。它不是 Claude。
- **不问 worker「你是什么模型」。** Qwen 在 Claude Code 里会说自己是 Claude。走的是哪一档，只看 `t3 thread show --json` 的 `providerInstanceId`，和 ollama 日志里的请求数（orchestration.md §1）。

### 分档规则（Stage 2 补元信息时逐票定，写进票的 `worker` 字段并写一行依据）

必须 `claude`，命中任一条：
- 碰钱：金额计算、费率、账本、结算、退款、对账。
- 支付或订单的状态流转、幂等、重试、并发。
- 登录、权限、密钥、数据库迁移。
- 预计要读的代码超过 Qwen 上下文的一半（按 Stage 0 记下的 ollama 上下文算）。

其余默认 `qwen`：文案、样式、单个组件、补测试、清理旧内容、脚本。

拿不准的票归 `claude`，并在 GATE 列出来问我。

## 阶段地图

| Stage | 做什么 | 进入时 Read | 停点 |
|---|---|---|---|
| 0 前置检查 | 环境、工具、仓库事实、收材料、建卷宗 | `references/dossier.md` | 任一不过就停并报告 |
| 1 grill | 用户敲 `/grill-with-docs` | 无 | GATE：审 grill 结论 |
| 2 spec + tickets | 用户敲 `/to-spec`、`/to-tickets`，coordinator 补元信息（含 `worker` 档） | 无 | GATE ×3：spec、票 + blocking 边 + 分档、冻结 |
| 3 编排 | 按波次起 T3 worker 线程、等结果 | `references/orchestration.md` | worker 出问题时 relay |
| 4 验证 | G1–G5、Figma 还原度（有设计稿和工具才做）、端上复验 | `references/verification.md` | 任一不过：Qwen 票在 `rework` 次数内自动返工，其余停下 relay |
| 5 整合 + 汇报 | 按依赖序整合、写汇报 | `references/report.md` | 不 push，worktree 清理等我点头 |

Stage 3 → 4 → 5（整合）按波次循环：一票过了 Stage 4 就整合回 feature 分支，它的下游票才算 ready（下游 worktree 要从含上游代码的 feature 分支起）。全部票结算后才写汇报。

GATE：停下，把要审的东西（文件路径 + 一屏摘要）给我，**等我明确说继续**。不自动继续；沉默或模糊回答不算继续。每个 GATE 的开/过在 `timeline.tsv` 记一行（见 dossier.md）。

## Stage 0 前置检查（任一不过就停并报告，不绕过）

1. git：在仓库内；当前分支不是 main/develop（以仓库实际默认分支为准）；工作树干净；记下 feature 分支名与 base commit。
2. 收材料（详见 dossier.md §1.1）：逐份读到，快照存进卷宗 `inputs/`，写 `inputs.md`。**不按 PRD/TRD/设计稿查缺，缺了不停**，没覆盖到的部分写成待 grill 的问题。只有一份说明要做什么的材料都没有时才停。
3. 判断这次涉及哪些端（App / Web / API），写进 `run.md`。
4. 工具就位：
   - T3 Code：`command -v t3`（没有就用 `~/.t3/bin/t3`，全程用同一个），记 `t3 --version`；`t3 thread list --project .` 能返回（说明 T3 Code 服务在跑、本仓库已是它的项目）。本仓库还不是项目时，告诉我，等我同意后 `t3 project add <仓库路径>`。`t3 thread start --help`、`send --help`、`show --help` 原文存进卷宗 `t3/`。
   - Qwen 档（有任何票可能用 qwen 时）：`~/.t3/userdata/settings.json` 的 `providerInstances.claude_qwen4` 存在且 `enabled`；`ollama list` 里有 `claude-opus-5-5`；`ollama ps` 或 `ollama show` 记下上下文长度，写进 `run.md`。缺任何一项：停，或经我同意后全部票改用 claude 档。
   - Claude 档：问我 worker 用哪个 model 和 effort，记进 `run.md`。
   - mattpocock-skills：grill-with-docs、to-spec、to-tickets 已装；仓库已配置 tracker（`docs/agents/issue-tracker.md` 存在），没配就让我先跑 `/setup-matt-pocock-skills`。
   - 端上复验工具，按涉及的端查，缺则停：
     - App：能操作模拟器并截屏。
     - Web：能驱动浏览器、截屏、看网络请求（Claude Code 自带的浏览器工具或 Playwright 之类，当场确认哪个可用）。
     - API：能对本地或测试环境的后端发真实请求。
   - Figma：查有没有能按 node 取属性和截图的 Figma MCP 或 skill，结果记进 `run.md`。**没有不停**：还原度检查跳过，在汇报里写明。
5. 磁盘余量 ≥ `disk`。内存：记 `sysctl -n vm.swapusage`。本机有本地开发库、模拟器要同时开时，在 `run.md` 写明，`qwen-par` 降到 1。
6. 读仓库的 skill 路由索引（CLAUDE.md / AGENTS.md 的路径表之类），摘录进卷宗 `routing.md`（注明来源路径）。一份都读不到就停。
7. 读项目事实进 `project.md`，按端分开写：测试命令、pre-commit 里实际跑的检查、启动命令和热重载方式、mock 开关、整合策略（推断不了在 Stage 2 GATE 问我）。
8. 建卷宗（结构见 dossier.md），记 Run id、base commit、开始时间，并记第一个采集点 `dossier_created`。

全过后给我一屏 Stage 0 结果（含材料清单和待 grill 的缺口），进 Stage 1。

## Stage 1 grill

grill-with-docs 设了 `disable-model-invocation`，你调不了。请我敲 `/grill-with-docs`，并把 `inputs/` 下全部材料的路径列给我一起带上。grill 期间逐轮把材料间的矛盾、跨端缺口（接口契约、数据、状态、错误处理）逼成问题。

**提问一律用 AskUserQuestion 工具，不用文本列问题。** 轮次逻辑照 grilling skill：每轮问完整个 frontier，等答完再算下一轮。
- 一次调用最多 4 题。frontier 超过 4 题就在同一轮里连续多次调用。
- 每题 2–4 个选项，推荐项放第一个，label 末尾加 `(Recommended)`。选项的 description 写清取舍和后果。
- question 正文要能单独看懂：一句背景、引用的材料序号、问的是什么。header ≤ 12 字。
- 能自己查到的事实不问我，派子代理去查（只读，不改任何文件）。只把决策交给我。
- 每轮答完立即把问题、选项、我的选择和补充说明追加到 `grill.md`。

结束后你在 `grill.md` 末尾写结论：定了什么、仍未决什么、对材料的修订。
**GATE**：grill 结论给我审。

## Stage 2 spec + tickets

1. 请我敲 `/to-spec`。产出路径记进卷宗。**GATE** 审 spec。
2. 请我敲 `/to-tickets`。**票粒度硬规则**：
   - 某票可能顶到 context 上限，直接拆，不问我。
   - 给 Qwen 的票要更小：一张票只做一件事，预计改动不超过约 5 个文件，验收标准能用命令判定。做不到就拆，或者归 claude 档。
     原因：Qwen 的上下文实际上限是 20–30 万 token，塞满前就会变慢；它拿到错的前提会很有把握地往下做，票越小越容易在验证时抓住。
3. coordinator 给每票补元信息，写入 `tickets/NN.md`（票原文 + 下表）：

| 字段 | 要求 |
|---|---|
| `worker` | `qwen` 或 `claude`，按上面的分档规则；写一行依据 |
| `skills.implement` / `skills.review` | 只能从 `routing.md` 里选；票里写一行依据（引用路由索引的哪一条） |
| `rules` | 该票涉及的工程规约 |
| `verification` | coordinator 要重跑的精确命令，逐条独立可执行（各自 cd、各自带参数，不依赖前一条的 shell 状态） |
| `expected-paths` / `tool-generated-paths` | 允许改动的路径（glob）；构建/工具会顺带改动、验证前要还原的路径 |
| `surface` | `app` / `web` / `api` / `none`，可多选 |
| `design` | 有设计稿就附 Figma node 或对应材料路径，没有写「无」 |

**GATE**：审票、blocking 边、元信息、**每票的 worker 档**，并确认是否启用 eval host、整合策略。
**GATE**：批准后票冻结：记每个 `tickets/NN.md` 的 sha256，之后不再改。返工指令走该 worker 线程的后续消息（`t3 thread send`），不改票。
冻结时，Stage 1–2 在仓库里产生的被跟踪文档改动由 coordinator 提交到 feature 分支，提交前给我看文件清单。原因：worker worktree 从 feature 分支起，未提交的文档带不过去；进 Stage 3 前工作树必须干净。

## Stage 3–5

见对应 reference。要点索引见下。

## 规则索引

| 规则 | 详见 |
|---|---|
| 每票一个 T3 线程、一个 worktree；`--worktree` 显式传 feature 分支，建完自查 HEAD | orchestration.md §3 |
| 票全文从 stdin 送进 worker，不靠往 worktree 里拷文件 | orchestration.md §3 |
| worker 必须按 schema 交回结果；退出码 0 不等于票做成 | orchestration.md §3、§4 |
| 第一个 Qwen worker 结束后核对 ollama 请求数，证明真的走了本地 | orchestration.md §1 |
| blocking 边原样决定波次；文件重叠才串行；Qwen 并发 ≤ `qwen-par` | orchestration.md §2 |
| 等待放后台跑，不轮询 | orchestration.md §4 |
| worker 只写代码和自己票的证据；共享 .md 只由 coordinator 写 | orchestration.md §3，dossier.md |
| 禁止 --no-verify，禁止任何文件级质量豁免 | orchestration.md §3，verification.md G3 |
| 五门全过才整合，不采信 worker 自报 | verification.md |
| G5：coordinator 读完整 diff，逐条核对 worker 的说法 | verification.md §6 |
| Qwen 返工 ≤ `rework` 次，之后停下问我 | verification.md §9 |
| 至少一条真实请求；真实请求失败不得归入降级用例 | verification.md §8 |
| 四个采集点在流程里当场记 | dossier.md §3 |
| 不自动 push；worktree 清理等我点头 | report.md |

## 绝不

- 凭记忆写 `t3` 命令。
- 用 T3 线程以外的方式让任何 agent 写代码：Claude Code 的 Agent 子代理（含 worktree 隔离）、Workflow、EnterWorktree、自己 `git worktree add` 再起 agent，一律不行。子代理只许做只读查证。
  原因：worker 必须是 T3 线程，我才能在手机上看到每张票的对话；`workers.tsv`、返工消息、token 统计也都挂在线程 id 上。Claude Code 的子代理也指不到本地 Qwen。
- coordinator 自己动手改业务代码，包括「就改一行让它过」。
- `t3` 某一步失败时换路子绕过。停下报告。
- 在 GATE 处自动继续。
- 让 worker 碰共享 .md。
- 用「worker 说测试过了」代替重跑；用「测试过了」代替读 diff。
- 把命中「必须 claude」规则的票派给 Qwen，除非我在 GATE 逐张点过头。
- 任一检查不过时绕过、降级或「先继续再说」。
