# Issue tracker: Local Markdown

Issues and specs for this repo live as markdown files in `.scratch/`.

## Conventions

- One feature per directory: `.scratch/<feature-slug>/`
- The spec is `.scratch/<feature-slug>/spec.md`
- Implementation issues are one file per ticket at `.scratch/<feature-slug>/issues/<NN>-<slug>.md`, numbered from `01`, never a single combined tickets file
- Triage state is recorded as a `Status:` line near the top of each issue file, plus a `Labels:` line when a category role applies (see `triage-labels.md`)
- Comments and conversation history append to the bottom of the file under a `## Comments` heading

## 工单规范

1. **一个工单一文件**：每个工单是 `.scratch/<feature-slug>/issues/<NN>-<slug>.md` 单独文件，从 `01` 起按依赖顺序编号（阻塞者在前）；绝不合并成单个 tickets 文件。
2. **头部元信息**：文件顶部有 `Title:`、`Blocked by:`（无阻塞写 `None (can start immediately)`）、`Status:`（状态角色，见 `triage-labels.md`）、适用时 `Labels:`（类别角色 `bug`/`enhancement`）。正文写 `What to build:`（端到端可演示的行为，用户视角）与 `- [ ]` 形式的验收标准。
3. **状态角色（五态）**：`needs-triage` / `needs-info` / `ready-for-agent` / `ready-for-human` / `wontfix`。每个工单恰好一个状态角色，外加至多一个类别角色（`bug`/`enhancement`）。
4. **状态机**：未标注的工单先进入 `needs-triage`；从那里转 `needs-info`、`ready-for-agent`、`ready-for-human` 或 `wontfix`。`needs-info` 的工单在报告者回复后回到 `needs-triage`。关闭态只有两种：`done`（实现完成）和 `wontfix`（不做了）。非显而易见的状态跳转要先向维护者确认。
5. **完成与关闭**：工单的全部 `- [ ]` 验收标准勾选完成后，将 `Status:` 设为 `done`——这是实现完成的关闭终态（`wontfix` 是"不做了"的关闭态）。进入 `done` 同样触发第 7 条的提交纪律。已关闭的工单不再出现在前沿中。
6. **发布即 ready-for-agent**：`/to-spec` 发布 `spec.md` 后直接应用 `ready-for-agent`，无需额外 triage；`/to-tickets` 发布的工单默认 `Status: ready-for-agent`——它们构造上就是 agent 可领取的。
7. **阻塞与前沿（frontier）**：`Blocked by` 列出所有前置工单编号。只有当列出的每个前置工单都已完成时，工单才可开始。前沿 = 已完成阻塞全部满足、且状态为 `ready-for-agent` 的工单；按编号先后推进。
8. **状态变更即提交**：每当工单 `Status:` 行发生变更，必须先将相关代码变更提交到 git（提交信息中引用该工单路径），再更新状态。不允许在未提交相关代码的情况下关闭或推进工单状态。
9. **正文与评论**：讨论记录追加到文件底部 `## Comments` 标题下，不回写历史内容；triage 期间产生的所有评论必须以 AI 生成声明开头。

## When a skill says "publish to the issue tracker"

Create a new file under `.scratch/<feature-slug>/` (creating the directory if needed).

## When a skill says "fetch the relevant ticket"

Read the file at the referenced path. The user will normally pass the path or the issue number directly.
