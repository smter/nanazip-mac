# Domain Docs

How the engineering skills should consume this repo's domain documentation when exploring the codebase.

## Before exploring, read these

- **`GLOSSARY.md`** at the repo root.
- **`docs/adr/`**: read ADRs that touch the area you're about to work in.

If any of these files don't exist, **proceed silently**. Don't flag their absence; don't suggest creating them upfront. The `/domain-modeling` skill (reached via `/grill-with-docs` and `/improve-codebase-architecture`) creates them lazily when terms or decisions actually get resolved.

## File structure

Single-context repo:

```
/
├── GLOSSARY.md
├── docs/adr/
│   ├── 0001-<decision-slug>.md
│   └── 0002-<decision-slug>.md
└── source/
```

## Use the glossary's vocabulary

When your output names a domain concept (in an issue title, a refactor proposal, a hypothesis, a test name), use the term as defined in `GLOSSARY.md`. Don't drift to synonyms the glossary explicitly avoids.

If the concept you need isn't in the glossary yet, that's a signal: either you're inventing language the project doesn't use (reconsider) or there's a real gap (note it for `/domain-modeling`).

## Flag ADR conflicts

If your output contradicts an existing ADR, surface it explicitly rather than silently overriding:

> _Contradicts ADR-0007 (<title>), but worth reopening because…_

## ADR 规范（来自 /domain-modeling）

以下要求摘自 `/domain-modeling` 技能，写 ADR 时必须遵守：

1. **克制地写 ADR**：仅当一个决策同时满足以下三条时才创建 ADR，缺一条就跳过：
   - **难以逆转**：事后改变主意的代价很大；
   - **缺少上下文会令人费解**：未来的读者会问"为什么当初这样做？"；
   - **是真实权衡的结果**：确实存在其他可选方案，且是出于特定理由选择了这一种。
2. **格式**：使用 `/domain-modeling` 技能目录下的 `ADR-FORMAT.md`；文件放在 `docs/adr/`，命名 `NNNN-<decision-slug>.md`，编号从 0001 递增。
3. **即时记录**：术语一旦敲定立即更新 `GLOSSARY.md`（使用该技能的 `GLOSSARY-FORMAT.md`），不要攒批处理；ADR 只在决策成型时写。
4. **GLOSSARY.md 不含实现细节**：它不是规格说明、草稿本或实现决策的仓库，纯粹是术语表。
