# Proxima RV32IM Technical Manual

[Project home](../README.md) · **English** · [简体中文](manual.zh-CN.md)

## Overview

Proxima RV32IM is a SystemVerilog processor project for bare-metal execution and microarchitecture experiments. It includes a multicycle reference core, a five-stage in-order pipeline, and a single-dispatch/single-issue out-of-order (OoO) core, with a common architectural commit interface for differential verification.

The current baseline integrates register renaming, dynamic issue, out-of-order completion, in-order retirement, recovery, RV32M arithmetic, and separate L1 instruction/data caches. Loads and stores issue only at the reorder-buffer (ROB) head; more aggressive memory scheduling is future work.

| Implementation | Role |
|---|---|
| `rv32_reference_core` | Multicycle in-order reference |
| `rv32_pipeline_core` | Five-stage in-order implementation |
| `rv32_ooo_core` | Single-dispatch/single-issue OoO implementation |
| `rv32_pipeline_l1_top` / `rv32_ooo_l1_top` | Pipeline/OoO integration with split L1 caches |

The OoO configuration has a 16-entry ROB, 64 physical registers, an eight-entry issue queue, and an eight-entry fetch queue. Each L1 is a parameterized 32 KiB direct-mapped blocking cache with 32-byte lines; the D-cache uses write-back and write-allocate.

See [FEATURES.md](../FEATURES.md#english) for the complete component inventory, verification coverage, and focused test commands.

## Architecture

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

Green nodes are integrated components; blue is the external memory environment. Arithmetic operations can execute out of order, while memory issue and architectural retirement remain ordered.

## Measured baseline

| Measurement | Result |
|---|---|
| External correctness | Six RV32IM workloads passed offline Spike comparison; 3,652,225 retirement events compared |
| Workload IPC | 0.208373–0.296710 in the measured regions of interest |
| Core-only timing | 200 MHz target met; worst setup slack +0.5010 ns |
| Mapped core area | 98,060.368 µm², 50,304 standard cells |

IPC is instructions per cycle, measured with split L1 caches and the documented simulation-memory configuration. The timing result uses Nangate45 typical, estimated post-placement parasitics, and an ideal clock; it excludes L1 caches and is pre-clock-tree/pre-route. The tested clock target is not an identified maximum frequency or a final system frequency. The area is mapped cell area, not die area.

[Workload results](results/ooo-l1-baseline.md) · [Timing constraints and critical path](results/ooo-core-timing.md) · [Spike comparison scope](verification/rv32-spike-verification.md)

## Quick start

The simulation flow uses Icarus Verilog. Python 3 and a RISC-V bare-metal GCC/binutils toolchain are needed for software images; Spike is needed for independent ISA comparison. Verilator is an alternative benchmark engine. Core synthesis/timing requires Yosys with the slang frontend, OpenROAD, and the Nangate45 platform files.

On x86-64 Ubuntu 22.04 (including WSL), start with Bash, `build-essential`, Python 3, Perl, Git, curl, CA certificates, and the runtime packages `libmpc3`, `zlib1g`, and `libyaml-0-2`. From the repository root, run the first command once and source the environment in each new shell.

```bash
./scripts/setup.sh
source ../.tools/env.sh
./scripts/setup.sh --check
```

Setup reuses installed tools and downloads missing simulation and Spike dependencies into `../.tools` without changing shell profiles. Set `RV32_TOOLS_DIR` to change that location or `OSS_CAD_SUITE` to reuse a local suite. Use `--rtl-only` to skip the cross-compiler and Spike. If the tools are already on PATH, you can run the tests directly.

```bash
# Directed unit, integration, and internal commit-differential regressions
make BUILD_DIR=/tmp/rv32-test test

# Independent Spike comparison on a repository-owned C test
make BUILD_DIR=/tmp/rv32-spike test-spike PROGRAM=sw/tests/smoke.c

# Optional, if all six external ELF files are in ../benchmarks at setup time
make test-benchmarks BENCH_ENGINE=verilator
```

Setup detects an existing OpenROAD installation and Nangate45 files via `ORFS_ROOT` or PATH and `NANGATE45_DIR`. Install these separately to run core-only timing.

```bash
make BUILD_DIR=/tmp/rv32-sta sta-ooo NANGATE45_DIR=/path/to/Nangate45 OOO_PERIOD=5
```

Supply `CAD_ENV=/path/to/env.sh` when a simulation/CAD tool environment needs initialization. The [feature inventory](../FEATURES.md#english) lists focused tests and the six-workload batch command. External workload binaries are local inputs and are not redistributed; their measurement conditions are recorded in the results report.

## Scope and next directions

This is an RV32IM little-endian bare-metal baseline, not a privileged operating-system platform. Synchronous exceptions are reported precisely and halt the core; no privileged trap handler, virtual memory, Linux, or multicore coherence is implemented. FENCE.I and the A/F/D/C/V extensions are not supported.

Unified L2, a load/store queue with early loads and store-to-load forwarding, advanced branch prediction, superscalar issue, full ISA compliance certification, and physical signoff remain outside this version. These are extension directions, not claims about the measured baseline.

## Repository and documentation

```text
rtl/         Processor RTL, shared types, and L1 caches
tb/          Unit/integration testbenches and simulation memory models
sw/          Bare-metal startup, linker script, and test programs
scripts/     ELF conversion, Spike comparison, synthesis, and timing tools
docs/        Design notes, verification references, and measured results
FEATURES.md  Detailed component inventory and test commands
```

[Documentation index](README.md) · [Pipeline design](design/rv32-pipeline-core.md) · [OoO design](design/rv32-ooo-core.md)

## License

[Apache License 2.0](../LICENSE). External test inputs are not included in the project distribution.
