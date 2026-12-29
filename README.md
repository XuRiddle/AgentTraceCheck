# AgentTraceCheck | Agent 事件轨迹校验工具

[![Native trace checks](https://github.com/XuRiddle/AgentTraceCheck/actions/workflows/ci.yml/badge.svg)](https://github.com/XuRiddle/AgentTraceCheck/actions/workflows/ci.yml)

**人工接管后，旧任务到底只是尝试提交，还是已经产生了外部副作用？**

AgentTraceCheck 用 MoonBit 按原始顺序读取本地 JSONL，检查任务授权、接管、恢复和提交结果。它只读文件，不启动 Agent、调用工具、联系模型或修复日志。不同框架可将事件导出为同一份 [v1 协议](docs/protocol.md)。

## 运行第一组对照

需要 MoonBit 原生工具链与 C 编译器。已验证的版本及 Windows、Linux 安装步骤见 [构建与复现](docs/development.md)。在仓库根目录运行以下命令。

```sh
moon build
moon run cmd/main -- examples/takeover-denied.jsonl
moon run cmd/main -- examples/takeover-committed.jsonl
moon run cmd/main -- --json examples/resume-stale.jsonl
```

前两份文件只差最后一行的事件类型。任务 A 在代际 1 启动，人工在代际 2 接管。旧任务的尝试可以正常记录，最终结果决定判定。

| 物理行 | [被拒绝](examples/takeover-denied.jsonl) | [提交生效](examples/takeover-committed.jsonl) |
| --- | --- | --- |
| 1 | `task_started`，A | `task_started`，A |
| 2 | `human_takeover` | `human_takeover` |
| 3 | `effect_attempted`，a1 | `effect_attempted`，a1 |
| 4 | `effect_denied`，a1 | `effect_committed`，a1 |
| 结果 | **PASS**，退出 0 | **VIOLATION R001**，退出 1 |

第 4 行违规时，原生 CLI 给出以下报告。

```text
VIOLATION R001 at line 4 seq=4 event_id=e4 type=effect_committed task_id=A attempt_id=a1 epoch=1
  effect committed during human control (related line 1)
  accepted_events=3 mode=manual epoch=2 tasks=1 attempts=1 committed=0 denied=0
```

恢复到代际 3 后，[新任务 B 可以提交](examples/resume-new.jsonl)，[旧任务 A 的提交](examples/resume-stale.jsonl) 会在第 5 行触发 `R002`。[接管前已经发出的请求](examples/inflight-committed.jsonl) 也要在生效时重新检查授权。

## 用于回归测试

编译后可直接运行 `moon build` 输出的可执行文件 `main.exe`，也可以将它重命名为 `agenttracecheck`（Windows 保留 `.exe`）。命令语法为 `agenttracecheck [--json] <trace>`，支持 `--help` 和 `--version`。默认输出人类可读文本，`--json` 在标准输出中只写一行 JSON。CI 可直接读取进程退出码。

| 退出码 | JSON status | 含义 |
| --- | --- | --- |
| `0` | `pass` | 所有记录通过，且没有缺结果的尝试 |
| `1` | `violation` | 已记录的实际提交违反授权或唯一性规则 |
| `2` | `invalid` | 格式、顺序、状态或配对无效，证据不完整，或文件与参数有误 |

校验遇到首个问题即停止。报告同时保留物理行号和声明的 `seq`。统计只覆盖已接受的事件。完整的 [规则与报告字段](docs/diagnostics.md) 解释了如何定位关联行，以及为什么某些日志无法给出合规结论。

- [事件协议](docs/protocol.md) 与 [单行 JSON Schema](docs/event-v1.schema.json) 供日志导出器使用。
- [合成样例](examples/) 与 [预期结果表](examples/expected.csv) 可直接用于回归。
- [开发记录与复现步骤](docs/development.md) 包含工程结构、库接口、验证范围和局限。

## 范围

v1 处理单个授权域，每个任务表示一个最多生效一次的逻辑副作用。工具无法发现从未写入日志的提交，不能替代运行时权限检查或外部系统的幂等控制。

[moonbitlang/workflow 0.11.1](https://mooncakes.io/docs/moonbitlang/workflow@0.11.1) 支持工作流编排、基于 Journal 的恢复和回放候选校验。AgentTraceCheck 检查一份已经导出的事件序列，不决定是否重新执行任务。现有 Journal 需要先映射到本协议。两者的具体区别见 [技术对照](docs/development.md#与-moonbitlangworkflow-的关系)。

## 许可与说明

[MIT](LICENSE)。本仓库使用虚构测试数据，代码与技术文档有 AI 辅助。赛事正式申报材料由参赛者本人独立撰写。
