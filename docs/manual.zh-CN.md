# Proxima RV32IM 技术手册

[项目主页](../README.zh-CN.md) · [English](manual.md) · **简体中文**

## 项目简介

Proxima RV32IM 是一个面向裸机程序和微架构实验的 SystemVerilog 处理器项目，包含多周期顺序参考核、五级顺序流水线和单分派、单发射的乱序执行核心。三个实现使用公共的架构提交接口，便于按指令退休顺序进行差分验证。

当前基线已经集成寄存器重命名、动态发射、乱序完成、顺序退休、恢复机制、RV32M 乘除法以及分离式 L1 指令和数据 cache。Load/Store 仅在重排序缓冲区（ROB）队首发射，更激进的访存调度留作后续扩展。

| 实现 | 用途 |
|---|---|
| `rv32_reference_core` | 多周期顺序参考核 |
| `rv32_pipeline_core` | 五级顺序流水线 |
| `rv32_ooo_core` | 单分派、单发射的乱序执行核心 |
| `rv32_pipeline_l1_top` / `rv32_ooo_l1_top` | 流水线／OoO 与分离式 L1 的集成顶层 |

当前 OoO 配置使用 16 项 ROB、64 个物理寄存器、8 项发射队列和 8 项取指队列。两个 L1 均为参数化的 32 KiB 直接映射、阻塞式 cache，cache line 为 32 字节；D-cache 使用写回和写分配策略。

完整组件说明、验证覆盖和分项测试命令见 [FEATURES.md](../FEATURES.md#中文)。

## 架构

```mermaid
flowchart LR
    PC --> FETCH[Fetch]
    FETCH <--> L1I["L1 I-cache"]
    L1I <--> MEM[Memory]
    FETCH --> FQ["Fetch Queue"]
    FQ --> DECODE[Decode]
    DECODE --> RENAME["Rename / Dispatch"]
    RENAME --> RAT["RAT / RRAT"]
    FL["Free List"] --> RENAME
    RENAME --> PRF["Physical Register File"]
    RENAME --> ROB[ROB]
    RENAME --> IQ["Issue Queue"]
    PRF --> IQ
    IQ --> ALU[ALU]
    IQ --> MULDIV["MUL / DIV"]
    IQ --> LSU[LSU]
    LSU <--> L1D["L1 D-cache"]
    L1D <--> MEM
    ALU --> COMPLETE["CDB Arbitration"]
    MULDIV --> COMPLETE
    LSU --> COMPLETE
    COMPLETE --> PRF
    COMPLETE --> ROB
    ROB --> COMMIT[Commit]
    COMMIT --> RAT
    COMMIT --> FL
    classDef implemented fill:#dcfce7,stroke:#16a34a,color:#14532d,stroke-width:2px
    classDef external fill:#dbeafe,stroke:#2563eb,color:#1e3a8a,stroke-width:2px
    class PC,FETCH,FQ,DECODE,ALU,MULDIV,LSU,COMMIT,ROB,PRF,RAT,FL,IQ,RENAME,COMPLETE,L1I,L1D implemented
    class MEM external
```

绿色表示已集成的组件，蓝色表示外部存储器环境。算术操作可以乱序执行，访存发射和架构状态的退休仍保持顺序。

## 实测基线

| 测量项目 | 结果 |
|---|---|
| 外部正确性 | 六个 RV32IM 工作负载通过离线 Spike 差分，累计比较 3,652,225 条退休指令 |
| 工作负载 IPC | 实际测量区间内为 0.208373–0.296710 |
| 仅核心时序 | 200 MHz 目标通过，最差 setup slack 为 +0.5010 ns |
| 核心映射面积 | 98,060.368 µm²，50,304 个标准单元 |

IPC 表示每周期退休的指令数，来自包含分离式 L1 的仿真，存储器配置见结果报告。时序使用 Nangate45 typical、布局后估算寄生参数和理想时钟，排除两个 L1，尚未进行时钟树和布线。200 MHz 是已经验证的目标，不是测得的最高频率，也不是最终系统频率。面积为映射后的单元面积，不是芯片面积。

[工作负载结果](results/ooo-l1-baseline.md) · [时序约束与关键路径](results/ooo-core-timing.md) · [Spike 检查范围](verification/rv32-spike-verification.md)

## 快速运行

仿真使用 Icarus Verilog。软件镜像需要 Python 3 与 RISC-V 裸机 GCC/binutils 工具链，独立 ISA 差分需要 Spike；benchmark 可选择 Verilator。核心综合与时序需要带 slang 前端的 Yosys、OpenROAD 和 Nangate45 平台文件。

在 x86-64 Ubuntu 22.04（含 WSL）上，请先准备 Bash、`build-essential`、Python 3、Perl、Git、curl、CA 证书及运行库 `libmpc3`、`zlib1g`、`libyaml-0-2`。在仓库根目录执行以下命令，第一行只需运行一次，每次新开终端时执行第二行。

```bash
./scripts/setup.sh
source ../.tools/env.sh
./scripts/setup.sh --check
```

脚本优先复用已有工具，将缺少的仿真和 Spike 相关依赖下载到 `../.tools`，不会修改 shell 配置。可用 `RV32_TOOLS_DIR` 指定安装目录，用 `OSS_CAD_SUITE` 指向已有工具套件。只做 RTL 仿真时，加上 `--rtl-only` 可跳过交叉编译器和 Spike。工具已在 PATH 时可直接运行测试。

```bash
# 单元、集成及内部提交差分回归
make BUILD_DIR=/tmp/rv32-test test

# 使用仓库自有的 C 测试程序进行 Spike 差分
make BUILD_DIR=/tmp/rv32-spike test-spike PROGRAM=sw/tests/smoke.c

# 可选，运行 setup 时 ../benchmarks 下需有六个外部 ELF 文件
make test-benchmarks BENCH_ENGINE=verilator
```

核心时序分析还需单独准备 OpenROAD 和 Nangate45 文件。脚本可通过 `ORFS_ROOT` 或 PATH 和 `NANGATE45_DIR` 检测已有安装。

```bash
make BUILD_DIR=/tmp/rv32-sta sta-ooo NANGATE45_DIR=/path/to/Nangate45 OOO_PERIOD=5
```

仿真／CAD 工具需要初始化时可传入 `CAD_ENV=/path/to/env.sh`。[功能清单](../FEATURES.md#中文)包含分项测试和六程序批量测试命令。外部工作负载二进制作为本机输入，不随项目分发；测量条件保存在结果报告中。

## 范围与后续方向

当前版本是小端、裸机 RV32IM 基线，不是特权级操作系统平台。同步异常精确提交后使核心停止运行，未实现特权级 trap handler、虚拟内存、Linux 或多核一致性；不支持 FENCE.I 和 A/F/D/C/V 扩展。

Unified L2、支持提前 Load 与 Store-to-Load forwarding 的访存队列、复杂分支预测、超标量发射、完整 ISA 合规认证及物理签核均不属于当前版本。这些是后续扩展方向，不是现有实测基线已经具备的能力。

## 仓库与文档

```text
rtl/         处理器 RTL、公共类型和 L1 cache
tb/          单元／集成 testbench 与仿真存储器模型
sw/          裸机启动代码、链接脚本和测试程序
scripts/     ELF 转换、Spike 差分、综合与时序工具
docs/        架构说明、验证资料和实测结果
FEATURES.md  详细功能清单与测试命令
```

[文档索引](README.md#文档索引) · [流水线设计](design/rv32-pipeline-core.md) · [OoO 设计](design/rv32-ooo-core.md)

## 开源许可证

[Apache License 2.0](../LICENSE)。外部测试输入不包含在项目分发内容中。
