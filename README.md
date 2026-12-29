# AgentTraceCheck | Agent 事件轨迹校验工具

**Status: Early repository planning notes (implementation and validation pending).**

This README was prepared with AI assistance as an initial project outline. It is not the official contest application document. The entrant will prepare the required application independently in accordance with the organizer’s rules.

## 问题与目标

异步 Agent 在调用工具、等待执行结果、人工接管、恢复自动化等过程中，可能产生顺序合法但权限已经过期的事件。仅根据最后一条回复判断任务是否成功，难以发现历史任务的迟到结果是否造成了不应发生的副作用。本项目计划用 MoonBit 实现一个独立、离线、只读的事件轨迹校验器：输入结构化事件日志，按明确的授权状态和任务代际规则回放，输出通过/失败、首个违规事件及原因。

## 三个实际使用场景

- **人工接管验收：** 检查接管之前启动的任务是否仍提交过期结果。
- **自动化回归测试：** 在持续集成中将合成事件序列作为测试样例，定位乱序、重复、缺失或非法状态转换。
- **跨运行时诊断：** 不要求 Agent 框架本身使用 MoonBit；通过统一 JSON Lines 输入对已导出的事件轨迹做一致性检查。

## 计划实现

1. 用 MoonBit 定义事件类型与可版本化的 JSONL 输入规范，每条事件包括序号、类型、任务 ID 和授权代际（epoch）。
2. 实现确定性的状态转换与校验规则：任务启动、人工接管、恢复、尝试提交、拒绝以及实际提交；区分提交尝试与已生效副作用。
3. 提供 CLI 与结构化结果，便于开发者定位首个违规事件，返回明确错误及退出状态。
4. 编写 MoonBit 单元测试和可复现的合成测试轨迹，覆盖正常和异常分支，并提供运行说明。

## Acceptance examples (proposed)

| Scenario | Expected |
|---|---|
| Start A at epoch 1, take over at epoch 2, stale A attempts, effect denied | Pass |
| Same preceding events, but stale A commits instead of being denied | Fail at the commit event |
| Resume at epoch 3, start B at epoch 3, B attempts and commits under current authority | Pass |
| Missing required fields, duplicate IDs, or invalid state transitions | Explicit diagnostic, not silent pass |

These are planned acceptance cases, not measured results. All examples will use synthetic logs. The tool does not execute tools, contact a model, or enforce runtime permissions; it checks declared traces under the documented assumptions.

## Related work and scope

MoonBit's [workflow package](https://mooncakes.io/docs/moonbitlang/workflow) already provides workflow replay and state-aware validation. AgentTraceCheck aims for a narrow, runtime-independent offline checker for human-handoff event contracts rather than a replacement for that workflow engine.

## License

MIT. This is a new standalone MoonBit project; no private project source or production event logs will be copied into this repository.
