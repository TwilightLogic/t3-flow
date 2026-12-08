# t3-flow

个人用的 Claude Code skill：「需求 → 代码 → 验证 → 汇报」全栈工作流的 T3 Code 版。由我自己的另一个 skill（orca-flow，用 Orca 管 worker 的版本）改来。

- 主窗口（Claude，如 Fable 5.2 medium 或 Opus 5.5 high）做 coordinator；实现下放给 T3 Code 的 worker 线程，每票独立 worktree。
- worker 分两档：默认本地 Qwen4（不占 Claude 额度），碰钱、状态流转、登录权限这类票用 Claude。
- coordinator 独立复验（五门 + 端上复验）后再整合。第五门是读完整 diff、逐条核对 worker 的说法。
- Qwen 的票不过时自动返工，最多 2 轮，之后停下由我定。
- 只能手动敲 `/t3-flow` 触发（`disable-model-invocation: true`）。

## 实验数据

[experiments/2026-12-08-qwen4](experiments/2026-12-08-qwen4/)：8 张真实项目的小任务，本地 Qwen4 做、Claude 验收，另有 5 张和 Opus 5.5 的用时对比。结论是它能当写手，不能当把关的人。

实验后的一个修正：协调者最好是 T3 Code 里的一个 Claude 线程，用 T3 自带的 `delegate_task` 派活（跑完自动叫醒、能往原线程发返工消息）。本仓库的 `scripts/` 是从 T3 外面用命令行起 worker 的做法，worker 提问时它答不了，只当退路。

## 安装

```bash
git clone https://github.com/TwilightLogic/t3-flow.git ~/code/t3-flow
ln -s ~/code/t3-flow ~/.claude/skills/t3-flow
```

## 依赖

- [T3 Code](https://t3.codes)：桌面 App 或 `t3 serve` 在跑，`t3` CLI 可用（`~/.t3/bin/t3`）。
- 本地 Qwen4：ollama 里有 `claude-opus-5-5` 这个别名；T3 Code 里有 `claude_qwen4` 这个 Claude provider 实例，启动参数带 `--settings ~/.claude/qwen4-local.settings.json`。
- mattpocock-skills 插件：`/grill-with-docs`、`/to-spec`、`/to-tickets`。
- 目标仓库跑过一次 `/setup-matt-pocock-skills`，且 CLAUDE.md / AGENTS.md 里有 skill 路由表。

## 用法

```text
/t3-flow <Artifact 链接 / 文件路径 / 直接贴的方案…> [worker=qwen|claude|auto] [qwen-par=2] [rework=2] [disk=15] [eval-host=auto|on|off]
```

## 结构

| 文件 | 内容 |
|---|---|
| `SKILL.md` | 触发、参数、worker 两档和分档规则、阶段地图、Stage 0–2、规则索引 |
| `references/orchestration.md` | Stage 3：起 T3 worker 线程、波次、等结果、eval host |
| `references/verification.md` | Stage 4：G1–G5、Figma 还原度、端上复验、返工和换档 |
| `references/dossier.md` | 卷宗结构、采集点、token 统计 |
| `references/report.md` | Stage 5：整合与汇报模板 |
| `references/worker-result.schema.json` | worker 必须交回的结果对象 |
| `scripts/run-worker.sh` | 起一个 worker 线程并等它这个回合结束 |
| `scripts/rework-worker.sh` | 给已有的 worker 线程发返工消息并等它结束 |

## 实测过什么（2026-12-08，t3 v0.1.14，一个只有两个 Python 文件的测试仓库）

- 用 `run-worker.sh` 起 Qwen worker：建 worktree、从指定分支的 tip 起、改代码、提交、按 schema 交回结果，58 秒。
- 两个 Qwen worker 同时跑：玩具仓库里都完成（33 秒、45 秒）。在有重型测试的真实仓库上会把 48 GB 的机器拖垮，所以默认并发是 1。
- `rework-worker.sh` 返工：worker 带着上下文继续，合并上游分支、解冲突、重跑验证，34 秒。
- Claude 档 worker（`claudeAgent`）能起，期间 ollama 没有收到请求。

没实测过的：整套 `/t3-flow` 从 Stage 0 走到汇报；真实项目上的票；eval host；`t3` 退出码 1 和 2；三个以上 Qwen worker 并发。
