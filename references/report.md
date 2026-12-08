# Stage 5：整合与汇报

## §1 整合（每票过 Stage 4 后立即做，按依赖序）

1. 在主仓库的 feature 分支上，按 `project.md` 记的整合策略（merge / rebase / cherry-pick）把该票 worker 分支整合进来。用了哪种、为什么，写进 `decisions.md`。
2. **有冲突就停**，把冲突文件和双方票号报给我。coordinator 不改业务代码去解冲突。
3. 整合后在 feature 分支上重跑该票的 `verification`，确认整合没弄坏。记采集点 `integrated`。
4. 线程和 worktree 先不动，列进汇报。
5. **不自动 push。**
6. 全部票结算后，在 feature 分支上跑一次 `project.md` 的完整测试命令，结果进汇报。

## §2 汇报模板（写到卷宗 `report.md`，并在对话里给我一屏摘要 + 路径）

```markdown
# t3-flow 汇报：<run-id>

**结论**：N/M 票通过并整合到 `<feature 分支>@<短 sha>`（未 push）。<一句话说失败/终止的票>

## 票
| 票 | 档 | 结果 | 返工轮数 | 不过的门/项 | 证据 | 整合 commit | 线程 |
|---|---|---|---|---|---|---|---|
| 01 <标题> | qwen / claude / qwen→claude | 通过 / 失败 / 终止 | 0 | 无 / G5 claims 不符 … | verify/01/result.md | abc1234 / 无 | <链接> |

## Qwen 这一轮表现
- 派给 Qwen 的票：N 张；一次过：a 张；返工后过：b 张；换成 Claude：c 张；终止：d 张。
- 返工的根因分类（每类几次、举一例）：没读规约 / 前提错 / 只改了眼前的文件 / 越界 / 测试写弱 / 其他。
- 省下的：这 N 张票 worker 的 token（本地，见下表）。多花的：coordinator 为返工多做的验证回合数。
- 我的判断：这类票以后还该不该派给 Qwen，分档规则要不要改。

## 没验到的东西
<逐条列：材料没覆盖、grill 后仍未决的部分；没做 Figma 还原度的界面票、够不到的组件状态、目视判定的颜色、没覆盖到真实请求的路径、缺工具跳过的检查、eval host 未生效的票。没有就写「无」，不省略本节>

## 决定与偏离
<分档、串行化、拆票、限流、eval host、整合方式、返工、换档：引用 decisions.md 的条目>

## 数据
墙钟：总 <h:mm>（其中等我审 <h:mm>）
| 阶段 | 墙钟 | 等我审 |
|---|---|---|
| 0 前置 | | |
| 1 grill | | |
| 2 spec+tickets | | |
| 3–4 编排+验证 | | |
| 5 整合+汇报 | | |

token（来自 transcript jsonl，按 message.id 去重）
| 角色 | 算谁的 | input | cache_create | cache_read | output | 请求数 |
|---|---|---|---|---|---|---|
| coordinator | Claude 额度 | | | | | |
| claude worker 合计 | Claude 额度 | | | | | |
| qwen worker 合计 | 本地 | | | | | |
| worker 01 | | | | | | |
| … | | | | | | |

最终全量测试：`<命令>` → 退出码 <n>

## 待你处理
- push：`<feature 分支>`，未推
- 可清理 worktree：<路径 | 大小 | 票>（等你点头再删；T3 建的 worktree 在 `~/.t3/worktrees/` 下）
- 保留中的线程 / worktree（失败票、被换档的 Qwen 分支）：<路径 | 原因>
```

墙钟、token 只从 `timeline.tsv` 和 jsonl 算，不估算。算不出的填 `n/a` 并写原因。
