# AgentTraceCheck 事件协议 v1

一个文件描述同一授权域内的一条有序轨迹。导出器应为观察到的事件分配全局顺序。不同运行实例的日志不能直接拼接。示例中的标识均为虚构。

导出器可先用 [JSON Schema 2020-12](event-v1.schema.json) 检查单条对象的形状。JSON Schema 将 [`1` 和 `1.0` 视为相同整数值](https://json-schema.org/understanding-json-schema/reference/numeric)，重复键也可能在对象解码时丢失。请保留原始 JSONL 字节供 CLI 检查数字写法、重复键、编码和跨行约束。单行符合 Schema 的轨迹仍可能越权。

## 文件与字段

文件使用无 BOM 的 UTF-8，每个物理行包含一个 JSON 对象，换行用 LF 或 CRLF，最后一行可没有换行符。每行最多 65536 字节，计算 CR、不计算 LF，以限制单行缓冲。空文件、空白行、注释、重复键、未知字段、显式 `null` 均无效。校验按原始行序进行，不重排、去重、修补或跳行。

| 公共字段 | 取值 |
| --- | --- |
| `version` | 整数 `1`，每行必填 |
| `seq` | 从 1 开始，每行加 1，缺号意味着证据不完整 |
| `event_id` | 全文件唯一的事件标识 |
| `type` | 下表列出的六个名称之一，区分大小写 |
| `epoch` | 下表指定的授权代际 |

`seq` 与 `epoch` 为 1 到 2147483647 的十进制整数。所有整数均使用 JSON 整数字面量，不接受引号、小数或指数。事件、任务和尝试的 ID 各有独立的命名空间，均为 1 到 128 个 ASCII 字符，只含字母、数字和 `._:/-`，按原值区分大小写。不要把凭据或用户数据放入标识，报告会包含标识。

| type | 除公共字段外必须且只可携带 | epoch 的含义 |
| --- | --- | --- |
| `task_started` | `task_id` | 当前自动化代际，绑定任务并永久保留 |
| `human_takeover` | 无 | 接管后的代际，等于原代际加 1 |
| `automation_resumed` | 无 | 恢复后的代际，等于原代际加 1 |
| `effect_attempted` | `task_id`, `attempt_id` | 任务启动代际 |
| `effect_denied` | `task_id`, `attempt_id` | 任务启动代际 |
| `effect_committed` | `task_id`, `attempt_id` | 任务启动代际 |

## 判定边界

- 初态为自动化模式、代际 1。接管与恢复严格交替。只允许在自动化模式启动新任务，任务 ID 全程不可复用。
- 一个任务表示一个至多生效一次的逻辑副作用。需要提交多个独立效果时，应拆分任务。没有尝试的任务可以在文件末尾仍存在。
- 尝试 ID 在全文件只能开启一次，且必须属于已知任务。不同尝试可以交错。每个尝试最终恰好对应同一任务的一次拒绝或提交。拒绝后可使用新尝试 ID 重试。文件结束时仍存在未决尝试，结论为输入不完整。
- 接管立即使旧授权失效，包括已开启而尚未结束的尝试。过期任务仍可尝试并收到拒绝。只有在**实际提交时**处于自动化模式且启动代际仍为当前代际的任务才允许首次提交。恢复不会更新已有任务的授权。
- `effect_committed` 表示外部效果已经生效。排队、模型回复、请求发出都不能替代这条证据。校验器只能检查已导出的声明，不能证明日志完整、真实或外部系统实际状态。

## 一条应通过的合成轨迹

```jsonl
{"version":1,"seq":1,"event_id":"e1","type":"task_started","task_id":"A","epoch":1}
{"version":1,"seq":2,"event_id":"e2","type":"human_takeover","epoch":2}
{"version":1,"seq":3,"event_id":"e3","type":"effect_attempted","task_id":"A","attempt_id":"a1","epoch":1}
{"version":1,"seq":4,"event_id":"e4","type":"effect_denied","task_id":"A","attempt_id":"a1","epoch":1}
```

只将第 4 行的 `effect_denied` 改为 `effect_committed`，该行即为第一个越权提交。第 3 行本身不违规。
