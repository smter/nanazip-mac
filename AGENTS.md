# AGENTS.md

## Agent skills

### Issue tracker

Issues live as local markdown files under `.scratch/<feature-slug>/`. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five canonical triage role strings (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: root `GLOSSARY.md` + `docs/adr/`. See `docs/agents/domain.md`.

## 工单状态与提交纪律

每当工单状态（`Status:` 行）发生变更，必须将相关代码变更提交到 git，提交信息中引用该工单路径。不允许在未提交相关代码的情况下关闭或移动工单状态。
