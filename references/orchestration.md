# Stage 3：T3 Code 编排

本文件讲**做什么、为什么**。下面的命令和旗标是 2026-12-08 在 t3 v0.1.14 上实测过的；Stage 0 存进卷宗 `t3/` 的 `--help` 快照对不上时，停，报告给我。

实测过的事实（写在这里是为了不用再试）：
- `t3 thread start --provider <id> --model <slug> --worktree <base> --branch <name> --title <t> --output-schema <file> --wait --json <项目路径> -`：从 stdin 读消息，建一个新 worktree（在 `~/.t3/worktrees/<项目名>/…`），分支从 `<base>` 的 tip 起，worker 在里面跑完一个回合后返回。
- 返回的 JSON：`threadId`、`status`、`reply`、`output`（按 schema 填的对象）。
- `t3 thread show --json <id>` 的 `.thread` 里有 `worktreePath`、`branch`、`providerInstanceId`、`runtimeMode`、`link`。
- 线程默认是 `full-access`：worker 改文件、跑命令、提交都不会停下来等批准。
- `t3 thread send --wait --json --output-schema <file> <id> -`：给同一个线程发后续消息，worker 带着之前的上下文继续干。
- Claude 档用 `--provider claudeAgent --model <slug> --option effort=<档>`。
- `--help` 写的退出码：0 回合结束，1 运行失败，2 在等人回答。1 和 2 没实测过。

## §1 T3 规则

- worker 只能是 T3 线程，用 `scripts/run-worker.sh` 起。它失败（建 worktree、起线程、等待）就停下报告，不拿 Claude Code 自带的子代理、Workflow 或自己建的 worktree 去顶。
- 全程用同一个 `t3` 可执行文件。
- **证明 Qwen worker 真的走了本地。** `run-worker.sh` 会在 `workers/NN.ollama` 记下 ollama 日志里 `/v1/messages` 的请求数（起之前、结束后）。本 Run 第一个 qwen 档 worker 结束后看这个文件：
  - `after` 大于 `before`，且 `workers/NN.thread.json` 的 `providerInstanceId` 是 `claude_qwen4`：通过，记进 `decisions.md`。
  - 请求数没涨：这张票其实是 Claude 做的，在花额度。停，报告给我。
  - 同一时间我自己也在用本地模型时，请求数会混进来；拿不准就看该 worker 的 transcript（dossier.md §4）里有没有 Anthropic 的 usage。
- T3 Code 的 Workflows（Labs 功能）不用。原因：coordinator 要留在我看得到、能对话的主窗口里。

## §2 波次

1. 每张冻结票对应一个 T3 线程。blocking 边决定先后，不增不减（§2.3 的串行化除外，且要记录）。
2. **ready 的定义**：所有上游票已过 Stage 4 并整合回 feature 分支。下游 worktree 要从含上游代码的 feature 分支起。
   原因（实测）：上游的修复没整合进来时，下游 worker 在自己的 worktree 里跑验证会失败，它会交回「succeeded，但验证命令没过，不是我的问题」。
3. **文件重叠检查**（每波起之前做）：把本波 ready 票之间、以及它们与仍在跑的票之间的 `expected-paths` 求交（目录前缀包含也算重叠）。有重叠就串行，把「哪两票、重叠了哪些路径、谁先」记进 `decisions.md`。
4. **每波 ready 的票并行起，blocked 的等**，限流有三条：
   - qwen 档同时在跑的不超过 `qwen-par`。排队的票等前面的 worker 结束再起。
   - **有 Qwen worker 在跑时，coordinator 不跑测试、类型检查、构建**（G3 的 pre-commit 重跑、G4、端上复验都等它停下）。只做读 diff 这类不占内存的事。原因：模型常驻 24 GB 以上，worker 自己还要跑一遍测试，再叠一份就把 48 GB 的机器拖进 swap。起每个 Qwen worker 前记一次 `sysctl -n vm.swapusage`，已用超过 4 GB 就先不起，报告给我。
   - claude 档不限并发。
   - 磁盘：起波前查余量，起完会跌破 `disk` 阈值就只起放得下的数量。
   每次限流在 `decisions.md` 记一行。

## §3 起 worker：每票一步

**先写 worker 的提示词**到卷宗 `prompts/NN.md`。它是 worker 唯一能看到的东西，所以要自己够用：

1. 第一行：`You are a worker on ticket NN. Do exactly this ticket and nothing else.`
2. 冻结票 `tickets/NN.md` 的全文（票原文 + 元信息），原样贴入。
3. 固定的规则段：
   - 先读票，再干活。调用 `skills.implement` 清单里的 skill，只用清单里的；实现完成后调用 `skills.review` 清单自查。
   - 只改 `expected-paths`。`tool-generated-paths` 里的改动不提交。
   - 只写代码和自己票的证据，证据目录为 worktree 内的 `.scratch/t3-flow/<run-id>/evidence/NN/`。**不碰任何共享 .md**（卷宗、进度文档、README/CHANGELOG 等），除非该文件明列在 `expected-paths` 里。
   - 工作必须提交成 commit 落在当前分支上。
   - **禁止 `--no-verify`**；**禁止任何文件级质量豁免**：不新增 lint/类型/测试的 disable、ignore、skip 标记，不放宽 lint/analyzer/覆盖率配置。
   - 结束前跑票里的 `verification`。有一条没过就交回 `outcome: "failed"` 并写明原因，不要用 succeeded 加一段说明。
   - `claims` 里逐条列出这次改动依赖的事实，以及在哪里能核对（`file:line` 或一条命令）。没核对过的不要写成事实。
4. 提示词用英文写规则段、票原文保持原样。原因：规则段是固定文本，英文对两档 worker 都稳。

票内容走提示词，不往 worktree 里拷文件。原因：T3 的 worktree 在 `thread start` 那一步才建，agent 同时就开始跑，没有「建完 worktree、起 agent 之前」的空档。

**起 worker**（Bash 的 run_in_background）：

```bash
~/.claude/skills/t3-flow/scripts/run-worker.sh <仓库路径> <卷宗路径> NN <provider> <model> <feature 分支> t3flow/<run-id>-NN [effort]
```

- base **必须显式传当前 feature 分支**。
- 起后约 30 秒内 `workers/NN.thread.json` 会出现。读它，核三件事，任一不对就停，这个 worker 的产出不采信：
  - `head_ok` 为 true（worker 分支是从此刻 feature 分支的 tip 起的）。`ticket_base` 记进 `workers.tsv`，G1 用它。
  - `providerInstanceId` 等于这张票的档对应的 provider。
  - `runtimeMode` 是 `full-access`。不是的话 worker 会停在审批上。
- 核对通过后记采集点 `worker_started`，在 `workers.tsv` 补齐线程 id、链接、worktree 路径、分支。把线程链接报给我一次，我可以在手机上看。

## §4 等结果

- 不轮询。`run-worker.sh` 在后台跑到 worker 这个回合结束才退出，它退出时 harness 会把 coordinator 唤醒。原因：每次唤醒都是一个完整回合；前台 Bash 最长 600 秒，worker 可能跑得更久。
- 被唤醒后读 `workers/NN.exit` 和 `workers/NN.result.json`：
  - 退出码 0 只代表回合结束。`output.outcome` 是 `succeeded` 也只代表 worker 自己这么说，不等于通过。
  - `output.outcome` 是 `failed`：读 `failed_reason`。原因是票本身做不了（依赖缺失、票写错）就 relay 给我；是它自己没做对，按 verification.md §9 走返工。
  - 退出码 1：运行失败。读 `workers/NN.err` 和 `t3 thread show --messages 5 <id>`，relay 给我。
  - 退出码 2：worker 在等人回答。`t3 thread show --messages 3 <id>` 读它问了什么。票里有答案的，用 `t3 thread send` 回答；要我拍板的，原文 relay 给我，等我答复后再回。
  - 没有 `output`（worker 没按 schema 交回）：发一条后续消息要它只交回结果对象；再没有就按失败处理。
- 记采集点 `worker_done`，进 Stage 4 验证该票（首次进入时 Read `verification.md`）。
- worker 长时间没结束：不 stop、不 abandon、不另起一个。Qwen 单票超过 30 分钟、Claude 单票超过 60 分钟时，`t3 thread show --messages 3 <id>` 看一眼它在做什么，报告给我，由我决定。原因：`t3` 的 CLI 没有停线程的命令，停要我在界面里点。
- 结算后线程和 worktree 都留着：验证失败的留给我查；整合完成的列进汇报，等我点头再清。

## §5 eval host（`eval-host=on`，或 auto 且 `surface` 含 `app` 或 `web` 的票 ≥ 3）

原因：每票冷建一次又慢又占磁盘。这条没实跑过，首次启用在 `decisions.md` 标 experimental，并记录它实际是否生效。

- Stage 3 起第一波的同时，coordinator 自己建**一个**长驻 worktree（`git worktree add`，base = feature 分支，不起 agent），在里面用 `project.md` 的启动命令，每个涉及的端各起**一条**长驻运行进程。worker 永远不碰它。这是唯一允许 coordinator 自己建 worktree 的地方，里面不写代码。
- 某张界面票过了 G1–G5 后：
  1. eval host 以 detached 方式切到该票 worker 分支的 commit。不能直接 checkout 那个分支，因为它已在 worker worktree 里检出。
  2. 只触发热重载，不冷建。
  3. 在这里做 Figma 还原度（如适用）和端上复验。
  4. 做完切回 feature 分支 tip。
- 改动涉及热重载覆盖不到的部分（原生代码、依赖、资源清单）时，做一次热重启或增量构建，并在证据里注明。
- 热重载后界面没反映改动、或长驻进程挂了：回退到该票在自己 worktree 里构建，`decisions.md` 记原因。不要带着「可能没生效」去判 pass。
- 关闭时机：全部界面票验完后停进程。worktree 留到 Stage 5 一起列给我。
- 内存：eval host、本地开发库和 Qwen 同时开会很紧。启用 eval host 时 `qwen-par` 按 1 算。
