# ![Proxima 比邻星 RV32IM | 基于 SystemVerilog 的 RISC-V 处理器设计](docs/figures/proxima.png "比邻星 RV32IM · OpenROAD 标准单元布局局部图 · Nangate45 · 仅核心")

[English](README.md) · **简体中文** · [架构](#架构) · [验证与时序](#验证与时序) · [快速开始](#快速开始) · [设计笔记](#设计笔记)

**Proxima RV32IM（比邻星）** 是一个用 SystemVerilog 实现的开源 RISC-V 处理器项目，面向 32 位裸机程序。仓库提供三种单核实现，分别为单发射乱序核、五级顺序流水线和多周期参考核。

三个核心共用一套提交接口。即便执行时序不同，测试平台也能按指令退休顺序逐条比对寄存器写回和访存操作。

## 架构

![乱序核连接独立的指令和数据缓存，四条执行路径共享结果总线，通过 16 项重排序缓冲区按序退休。](docs/figures/core.svg)

当一条指令等待操作数时，乱序核可以先发射后续与它无关的算术指令。加载和存储指令则必须等到重排序缓冲区队首才能发射。这样做保留了程序中的访存顺序，也限制了核心隐藏访存延迟的能力。

| 组件 | 设计参数 |
|---|---|
| [前端](rtl/frontend/rv32_ooo_frontend.sv) | 8 项取指队列，最多 1 个在途请求，顺序取指，支持重定向恢复 |
| [乱序后端](rtl/backend/rv32_ooo_backend.sv) | 单分派、单发射，64 个物理寄存器，8 项发射队列，16 项重排序缓冲区 |
| [L1 缓存](rtl/core/rv32_ooo_l1_top.sv) | 指令和数据缓存各 32 KiB，直接映射，缓存行长 32 字节。数据缓存采用写回和写分配策略 |

[乱序核 RTL](rtl/core/rv32_ooo_core.sv) · [五级流水线 RTL](rtl/core/rv32_pipeline_core.sv) · [参考核 RTL](rtl/core/rv32_reference_core.sv) · [完整规格](FEATURES.md#中文)

## 验证与时序

[工作负载报告](docs/results/ooo-l1-baseline.md)测量了接入两个 L1 缓存的乱序核。[物理设计报告](docs/results/ooo-core-timing.md)仅覆盖乱序核本身。

| 测量项目 | 报告结果 |
|---|---|
| [Spike 差分验证](docs/verification/rv32-spike-verification.md) | 六个程序全部通过。从启动到停机，累计比对 3,652,225 条退休记录。 |
| 每周期退休指令数 | 六个程序在各自测量区间内的 IPC 为 0.208373–0.296710 |
| 建立时间 | 200 MHz 目标下，最差建立时间裕量为 +0.5010 ns |
| 映射面积 | 布局修复前共 50,304 个标准单元，面积合计 98,060.368 µm² |

时序分析采用 Nangate45 典型工艺角、布局后估算的寄生参数和理想时钟。测量阶段位于时钟树综合和布线之前，最高时钟频率仍待测量。

## 快速开始

安装 Make 和 Icarus Verilog 后，在仓库根目录运行 RTL 回归测试。

```sh
make test
```

回归测试所需的输入均随仓库提供。复现六个工作负载的性能数据需要另行准备 ELF 文件。[环境配置指南](docs/manual.zh-CN.md#快速运行)介绍仿真、交叉编译、Spike 和静态时序分析工具的使用方法。

## 设计笔记

我保留了五级流水线，方便在研究乱序执行时与顺序核做对照。

[**第三拍用在了哪里？**](docs/notes/fetch-interval.zh-CN.md) 取指命中后只需两拍就能收到响应，为什么相邻请求之间却隔了三拍？这篇笔记从接口握手入手，附带可独立运行的测试。

## 为什么叫 Proxima？

项目的名字取自[比邻星](https://science.nasa.gov/sun/facts/)，离太阳最近的恒星。我喜欢这个名字，因为它让我想到人类走出太阳系的第一步。这个项目从单核起步，我希望最终能做出一颗支持缓存一致性的多核处理器。

[技术手册](docs/manual.zh-CN.md) · [设计与验证文档](docs/README.md#文档索引) · [Apache License 2.0](LICENSE)
