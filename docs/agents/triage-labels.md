# Triage Labels

The skills speak in terms of seven canonical triage roles: two **category** roles and five **state** roles. This file maps those roles to the actual label strings used in this repo's issue tracker.

| Label in mattpocock/skills | Label in our tracker | Meaning                                  |
| -------------------------- | -------------------- | ---------------------------------------- |
| `needs-triage`             | `needs-triage`       | Maintainer needs to evaluate this issue  |
| `needs-info`               | `needs-info`         | Waiting on reporter for more information |
| `ready-for-agent`          | `ready-for-agent`    | Fully specified, ready for an AFK agent  |
| `ready-for-human`          | `ready-for-human`    | Requires human implementation            |
| `wontfix`                  | `wontfix`            | Will not be actioned                     |

## Local tracker extra state

`done`（仅本地 markdown 工单使用）：全部验收标准已勾选、实现已完成。它不是 triage 角色，而是工单生命周期终态；等价于已关闭。

## Category roles

| Label in our tracker | Meaning                              |
| -------------------- | ------------------------------------ |
| `bug`                | Something is broken                  |
| `enhancement`        | New feature or improvement           |

Every triaged issue carries exactly one **state** role plus at most one **category** role. When a skill mentions a role (e.g. "apply the AFK-ready triage label"), use the corresponding label string from these tables.

Edit the "Label in our tracker" column to match whatever vocabulary you actually use.
