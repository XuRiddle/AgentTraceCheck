# 构建、验证与开发记录

首次获取项目时先克隆仓库。已有工作副本可直接进入根目录。

```sh
git clone https://github.com/XuRiddle/AgentTraceCheck.git
cd AgentTraceCheck
```

## 依赖与安装

目标为 MoonBit native。实测 `moon 0.1.20261218 (6ec65ea)`，`moonc v1.0.0-rc3+59b6157b9`，`moonbitlang/core 1.0.0-rc3+59b6157b9`。`moon tree` 未列出第三方模块。CLI 使用标准库的 `argparse` 和实验性 `async/fs`、`async/stdio`。核心校验不依赖异步运行库。

安装 Git 和原生 C 编译环境。Windows x64 可使用 Visual Studio 的 C++ 桌面开发工具，Linux x64 可使用 GCC 和系统开发头文件。已有对应 MoonBit 工具链时直接运行 `moon version --all` 核对版本。其他平台可参考 [官方安装说明](https://www.moonbitlang.com/download/)，本项目未验证其兼容性。

Windows 或 Linux x64 也可以在仓库根目录用 PowerShell 7.4+、curl 和 tar 执行下列命令。安装脚本联网下载固定版本的官方二进制与标准库，逐包核验仓库记录的 SHA-256，只向新目录解压。环境变量只在当前进程生效。它不安装系统编译器，也不会覆盖已有目录。

```powershell
./scripts/setup-moon.ps1
moon version --all
```

再次打开 PowerShell 后，若此前安装在默认的 `.local/moon`，可在仓库根目录重新启用，无需下载。

```powershell
$env:MOON_HOME = (Resolve-Path .local/moon).Path
$env:MOON_TOOLCHAIN_ROOT = $env:MOON_HOME
$env:PATH = (Join-Path $env:MOON_HOME 'bin') + [IO.Path]::PathSeparator + $env:PATH
moon version --all
```

## 从源码复现

```sh
moon version --all
moon tree
moon fmt --check
moon check --deny-warn
moon test
moon build
moon build --release
```

上面假定 `moon` 已在当前终端可用。开发时用 `moon fmt` 写回格式，`moon fmt --check` 只检查。`moon check` 会刷新 `pkg.generated.mbti`，提交前检查接口变化。CLI 与测试从仓库根目录运行。`moon build` 输出实际产物路径，当前版本在两个实测平台都使用 `main.exe` 这个文件名，二进制格式随目标平台变化。

```sh
./_build/native/release/build/cmd/main/main.exe examples/normal.jsonl
./_build/native/release/build/cmd/main/main.exe --json examples/resume-stale.jsonl
./_build/native/release/build/cmd/main/main.exe --json examples/incomplete-attempt.jsonl
```

三个进程应依次返回 0、1、2。PowerShell 可在命令后立即查看 `$LASTEXITCODE`，Bash 查看 `$?`。负例会返回非零，开启遇错即停的脚本需显式处理。校验实际文件时，直接调用原生程序可避免构建工具的额外输出。

可将发行版可执行文件单独复制到本机的 `dist/`。该目录不纳入版本控制。运行已编译的程序无需安装 MoonBit，二进制需与操作系统和 CPU 架构匹配。

用 PowerShell 做额外的进程级和导出协议检查。PowerShell 只用于安装、CI 与测试，不参与 CLI 运行。

```powershell
./scripts/verify-schema.ps1
./scripts/verify-cli.ps1
./scripts/verify-cli.ps1 -ProfileName release
```

`verify-cli.ps1` 逐项对照 [预期表](../examples/expected.csv)，验证两种报告、退出码、首个问题、重复 JSON 输出和文件哈希，另查无参数、路径不存在及目录输入。可用 `-Binary` 指定已复制到其他目录的原生程序。[CI](../.github/workflows/ci.yml) 在 Windows 和 Ubuntu 执行固定版本构建与回归。

## 代码结构与接入

| 文件 | 职责 |
| --- | --- |
| [event.mbt](../event.mbt)、[parse.mbt](../parse.mbt) | v1 动作类型、严格 JSON 解码与字段检查 |
| [state.mbt](../state.mbt) | 不可变状态、顺序与唯一性、控制权切换、任务授权 |
| [attempt.mbt](../attempt.mbt) | 尝试归属、拒绝与提交、文件结束时的未决检查 |
| [checker.mbt](../checker.mbt) | 按字节分块读取逻辑、行边界、首个错误与终止 |
| [diagnostic.mbt](../diagnostic.mbt)、[report.mbt](../report.mbt) | 规则编号、事件位置、报告及退出码 |
| [cli.mbt](../cli.mbt)、[cmd/main](../cmd/main/) | 纯参数解析和原生文件、进程适配 |

MoonBit 调用方将根包导入为 `@trace` 后，可直接调用 `@trace.validate(text)` 获取 `Report`。需要严格检查输入编码时，构造 `@trace.Checker()`，按原序调用 `feed(bytes)`。返回 `false` 后停止读取。正常读完或已发现问题时调用 `finish()`，发生读错误时调用 `read_failed()`，不能将读失败当作正常 EOF。

需要独立测试转换时，`State::initial()` 和 `State::step(event)` 不读写文件。`step` 返回下一状态或诊断，旧状态仍可用于另一条分支。调用方必须检查 `step` 的每次返回，并在末尾调用 `check_end()`。公开签名见 [生成的接口](../pkg.generated.mbti)。

## 与 moonbitlang/workflow 的关系

对照 [moonbitlang/workflow 0.11.1 的官方文档](https://mooncakes.io/docs/moonbitlang/workflow@0.11.1) 和 [源仓库](https://github.com/moonbitlang/workflow)。两者都可以与特定 Agent 引擎解耦，也都涉及历史记录和校验。

| 问题 | moonbitlang/workflow | AgentTraceCheck |
| --- | --- | --- |
| 在何时使用 | 工作流执行、重试、恢复与复用历史结果时 | 已导出日志的验收、回归和事后分析时 |
| 依据是什么 | 调用的工作标识与 Journal 结果，`validate_replay` 可检查候选在当前状态能否复用 | 原始行序、任务启动代际、接管与恢复、尝试及最终副作用 |
| 发现异常后 | 可决定复用或重跑调用。文件 Journal 加载时可修复损坏的末行 | 报告最早可确定的问题，损坏末行也报错，输入不变 |
| 额外要求 | 调用方提供工作流和 Runner | 导出器提供 v1 事件。无需链接校验器到 Agent 进程 |

从 Journal 导出时需要额外确认接管时刻、任务的原始授权和外部系统的最终回执。调用成功不必然等于外部提交成功。若数据源没有这类证据，不应从文本回复猜测或伪造事件。当前没有内置 Journal 转换器，也没有进行两种工具的性能对比。

## 实测与限制

- 本机 Windows x64 和 Ubuntu x86-64（WSL）各通过 30 项 `moon test`。Windows 使用 Visual Studio 原生工具，WSL 因没有系统 GCC，使用隔离的 Zig 0.14.1 提供 C 编译器和归档器。Zig 不参与项目逻辑，也不是常规安装要求。
- 单元和集成测试覆盖接管前后发起尝试、恢复后重用旧 ID、多次控制权交替、乱序、错误编码、分块边界和 EOF。时序回归枚举至多 6 次控制权切换下的 50 种合法放置方式。计数上限通过注入边界状态检查，长轨迹用例实际处理 12288 条有效记录和一条重复 ID 记录。
- 两个平台的调试版与发行版都运行过 22 份虚构样例。样例覆盖 5 份通过、6 份违规和 11 份无效或不完整输入。另对照两种报告的原始输出及退出码。Schema 检查包含 80 行样例和 13 条额外反例。
- 本工具不保证真实外部动作只发生一次。未记录、被重新编号、跨文件拆分或被篡改的操作可能不可见。仅有启动、没有发起尝试的任务可以通过，因 v1 没有任务结束事件。单行有大小上限，精确查重和配对仍需随唯一事件、任务与尝试数量增长的内存。
- 所有验证均使用合成输入，没有接入真实 Agent、生产日志或外部副作用。测试结果不构成性能基准，也不证明任何行业首创性。

工程布局与命令参考 MoonBit [原生 CLI 教程](https://docs.moonbitlang.com/en/stable/tutorial/cli-quickstart.html) 和 [构建命令说明](https://docs.moonbitlang.com/en/stable/toolchain/moon/commands.html)。
