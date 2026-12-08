# Stage 4：验证（coordinator 独立做，不采信 worker 自报）

worker 的回合结束只代表交付到达。每个判定都必须来自 coordinator 自己跑出来的输出、自己读过的 diff，原样存进卷宗 `verify/NN/`。worker 的结果对象、自述「测过了」只作参考，不作依据。

输入：冻结票 `tickets/NN.md`、`workers.tsv` 里该票的 worktree 路径、分支、`ticket-base`、档（qwen / claude）、`workers/NN.result.json`。

## §1 顺序

1. 先跑 G1。没 commit 时后面都没意义，直接判不过。
2. G1 过了，G2–G5 全做完再下结论，好让返工消息一次给全。
3. 五门全过才做 §7、§8（§7 只对有设计稿 Figma node 且 `run.md` 记着 Figma 工具可用的票做；§8 对 `surface` 不是 `none` 的票都做）。
4. 全过 → 该票进 Stage 5 整合。

## §2 G1 有真实 commit

`git log <ticket-base>..<worker-branch>` 非空。用 `ticket-base`，不用 Run 的 base commit，因为 feature 分支会随整合前移。
输出存 `verify/NN/g1.txt`。

## §3 G2 worktree 干净

- 在 worker worktree 里 `git status --porcelain` 为空。
- 如果只有 `tool-generated-paths` 下的改动：coordinator 只还原这些声明过的路径，再查一次。
- 任何其他未提交改动 → 不过。

输出（还原前后各一份）存 `verify/NN/g2.txt`。

## §4 G3 无质量绕过

1. **diff 内无新增豁免标记**：扫 `<ticket-base>..<worker-branch>` 的新增行。
   - 通用标记（再加上仓库自己用的）：`eslint-disable`、`@ts-ignore`、`@ts-expect-error`、`@ts-nocheck`、`noqa`、`type: ignore`、`pylint: disable`、`// ignore:`、`ignore_for_file`、`swiftlint:disable`、`@SuppressWarnings`、`nolint`/`NOLINT`、`rubocop:disable`、`istanbul ignore`、`c8 ignore`。
   - 跳过的测试：`.skip(`、`xit(`、`xdescribe(`、`@Skip`、`skip:`。
   - 对 lint / analyzer / 覆盖率阈值 / pre-commit / CI 配置的放宽。
   - 命中任何一条 → 不过，不管它在不在 `expected-paths` 里。
2. **改动在 `expected-paths` 内**：`git diff --name-only <ticket-base>..<worker-branch>` 的每个文件都要匹配 `expected-paths`。越界 → 不过。`tool-generated-paths` 被提交了，且不在 `expected-paths` 里 → 也不过。
   worker 为了拿到上游代码而合并了 feature 分支时，用三点 diff（`<feature 分支>...<worker-branch>`）看它自己的改动。
3. **重跑 pre-commit 里的检查**：按 `project.md` 记的 pre-commit 实际检查，在 worker worktree 里由 coordinator 跑一遍，全部退出 0。
   原因：`--no-verify` 事后不可检测，只能靠重跑兜底。

输出存 `verify/NN/g3.txt`。

## §5 G4 复验

票的 `verification` 每条在 worker worktree 里**独立**重跑。每条记命令、退出码、输出尾部。全部退出 0 才过。
不改命令、不跳条、不「这条环境问题先算过」。
worker 交回 succeeded 但附了「验证没过，不是我的问题」之类的说明：照样判不过。原因在哪（上游没整合、环境、它自己）由 coordinator 查清，写进返工消息或 relay 给我。
输出存 `verify/NN/g4.txt`。

## §6 G5 读完整 diff（每张票都做；qwen 档多做第 4、5 条）

原因：测试只能抓住它测到的东西。本地 Qwen 会拿着一个错的前提很有把握地往下做，测试照样是绿的。我要求它写的每一行代码和逻辑都回到主窗口验收。

1. **整份 diff 逐行读**：`git diff <ticket-base>..<worker-branch>`（worker 合并过 feature 分支时用三点 diff）。不抽样，不只读摘要。diff 存 `verify/NN/diff.patch`。
2. **对着票读**：逐条验收标准找到实现它的代码，写 `验收项 | 实现位置 file:line | 判定`。找不到实现的验收项 → 不过。票没要求的改动 → 记下，判断是必要的连带改动还是越界；越界 → 不过。
3. **逻辑自己过一遍**：改动里的每个分支、边界、单位、取整、空值、错误路径，coordinator 自己推一遍结果，不采信注释和 worker 的 summary。能跑的就写一条一次性命令实际跑出来，输出留档。
4. **（qwen 档）逐条核对 `claims`**：worker 结果对象里的每条 claim，按它给的 evidence 去查（打开 `file:line`，或跑那条命令）。
   - claim 和实际不符 → 不过，返工消息里写明哪条错了、实际是什么。
   - claim 没有可核对的 evidence → 当作没核实，coordinator 自己查。
   - 代码里依赖了某个事实但 claims 里没列（某个常量的单位、某个接口的返回形状、某个配置的含义）→ coordinator 自己查这个事实。
5. **（qwen 档）查它没动的地方**：改了函数签名、返回形状、常量、文案 key、数据库字段时，`grep` 全仓库的调用点和引用，确认都跟着改了或者不受影响。原因：小模型常只改眼前的文件。
6. 测试本身也读：新增的测试是不是真的在断言票要的行为，有没有只断言「不抛错」、断言被改成和错误实现一致、或者把原有断言删弱。

输出写 `verify/NN/g5.md`：验收项对照表、claims 核对表（qwen 档）、发现的问题（带 `file:line`）、结论。

命中「必须 claude」规则、但经我同意派给了 Qwen 的票：G5 之外，在 `g5.md` 里用一张 AED 50 的单和一张 AED 100 的单（或该票对应的两个具体输入）把改动前后的结果各算一遍，列出来。

---

五门全过后，再做下面两项。

## §7 Figma 还原度（票有设计稿 Figma node，且有 Figma 工具）

任一条件不满足就整节跳过：在 `verify/NN/result.md` 写「Figma 还原度：未做（无设计稿 / 无 Figma 工具）」，汇报的「没验到的东西」逐票列出。不拿目视对比顶替，也不判 pass。设计稿是图片或其他材料时，同样只列进「没验到」。

1. 用 Stage 0 找到的 Figma 工具，按票里的 node 取属性：颜色、字号/字重/行高、间距/内边距、圆角、组件状态（variants）。同时取 node 截图作参考。存 `verify/NN/figma/`。
2. 生成检查清单 `verify/NN/figma-checklist.md`，每项一行：元素 | 属性 | 设计值 | 判定方法。
3. 在 eval host 或该票 worktree 里运行 app，导航到对应界面，每个状态各截一张图。
4. **逐项判定** pass/fail，附截图路径和实测值或观察：
   - 尺寸、间距：优先用无障碍树给的 frame 换算。注意设计稿 px 与设备 pt、截图像素的倍率，并写明倍率。
   - 颜色：从截图取色。只能目视时标「目视」。
5. **不做纯像素 diff。**
6. 够不到的组件状态写进「未验到」，不判 pass。

## §8 端上复验（独立于 worker 的测试报告）

1. 按票的 `surface` 选方式，用 Stage 0 记在 `run.md` 里的工具：
   - `app`：在模拟器上实际操作，截屏。
   - `web`：在浏览器里实际操作，截屏，网络日志和 console 留档。
   - `api`：对本地或测试环境的后端发真实请求，留完整请求和响应。
   - 一票跨多端时每个端都做。
2. 按票的**验收标准**逐条实际操作，**每条验收项至少一份证据**：界面类是截图，`api` 是请求和响应。判 pass/fail，存 `verify/NN/e2e/`。
3. **至少一条路径走真实请求、不打 mock**。
   - 用 `project.md` 记的 mock 开关把该路径切到真实后端。
   - 留证：请求路径、状态码、响应或日志片段。
4. **真实请求失败（404、5xx、超时、mock 未命中）一律判不过，不得归入降级用例。**
5. 降级用例只有在能证明「失败是故意注入的、且注入点确实命中」时才算 pass。mock 必须有命中记录。

## §9 结论与失败处理

- 汇总写 `verify/NN/result.md`：每门、每项结果 + 证据路径。
- **任一不过，不整合，不清理 worktree。** 接下来按档分：

**qwen 档，返工次数还没到 `rework`：自动返工，不用停下问我。**
1. 写返工消息到 `prompts/NN.rework<轮次>.md`：哪一门、哪一项不过；coordinator 的证据（命令 + 输出，或 `file:line` + 实际是什么）；要它做什么。只写事实和要求，不替它写代码，不贴补丁。
2. `scripts/rework-worker.sh <卷宗> NN <轮次>`（run_in_background）。
3. 回来后整票从 G1 重验，五门全部重做，不只看上次不过的那一门。
4. 每轮在 `decisions.md` 记一行：票、轮次、不过的门、根因一句话。

**qwen 档，返工次数用完；或 claude 档任一不过：停，relay 给我。**
- 哪一门、哪一项不过
- coordinator 的证据
- worker 自己怎么说
- 你判断的根因
- qwen 档再加：每轮返工各错在哪，以及你的建议（换 Claude worker 重做 / 再给 Qwen 一轮并说明为什么这次会不同 / 终止）

**我定换 Claude worker：** 新起一个 claude 档线程，新分支 `t3flow/<run-id>-NN-c`，base 仍是当前 feature 分支，提示词用同一张冻结票。原来 Qwen 的线程和分支留着不删。`decisions.md` 记一行。它交回后整票从 G1 验。

- 等我决定期间：已在跑的 worker 继续等，但不起新波次。
- 同一个根因在两张以上 Qwen 票上出现（比如都没读某份规约）：停下告诉我。原因：这多半是提示词或票的问题，继续派只会重复。
