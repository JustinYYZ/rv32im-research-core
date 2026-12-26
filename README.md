# ![Proxima RV32IM | RISC-V processor design in SystemVerilog](docs/figures/proxima.png "Proxima RV32IM · OpenROAD cell placement detail · Nangate45 · Core only")

**English** · [简体中文](README.zh-CN.md) · [Architecture](#architecture) · [Verification](#verification-and-timing) · [Getting started](#getting-started) · [Design notes](#design-notes)

**Proxima RV32IM** is an open-source RISC-V processor design in SystemVerilog for 32-bit bare-metal programs. Each of the three implementations runs as a single core.

The single-issue out-of-order core, five-stage pipeline and multicycle reference core share a retirement interface. This lets the testbench compare register writes and memory operations instruction by instruction, regardless of execution timing.

## Architecture

![The out-of-order core connects split L1 caches to a single-issue pipeline. Four execution paths share a result bus, and a 16-entry reorder buffer tracks retirement.](docs/figures/core.svg)

The out-of-order core can issue an independent arithmetic instruction while an older instruction waits for an operand. Loads and stores wait until they reach the head of the reorder buffer. This keeps memory operations in program order and limits how much memory latency the core can hide.

| Configuration | Implementation |
|---|---|
| [Frontend](rtl/frontend/rv32_ooo_frontend.sv) | Eight-entry fetch queue, one outstanding request, sequential fetch with redirect recovery |
| [Out-of-order backend](rtl/backend/rv32_ooo_backend.sv) | Single dispatch and issue, 64 physical registers, eight issue slots and 16 reorder buffer entries |
| [L1 subsystem](rtl/core/rv32_ooo_l1_top.sv) | Separate 32 KiB instruction and data caches, direct mapped, 32-byte lines, write-back and write-allocate on the data side |

[Out-of-order core](rtl/core/rv32_ooo_core.sv) · [Five-stage pipeline](rtl/core/rv32_pipeline_core.sv) · [Reference core](rtl/core/rv32_reference_core.sv) · [Full specifications](FEATURES.md#english)

## Verification and timing

The [workload report](docs/results/ooo-l1-baseline.md) covers the out-of-order core with both L1 caches. The [physical design report](docs/results/ooo-core-timing.md) covers the core alone.

| Measurement | Reported result |
|---|---|
| [Differential verification against Spike](docs/verification/rv32-spike-verification.md) | All six programs passed. The checker compared 3,652,225 retirement events from startup through halt. |
| Instructions retired per cycle | 0.208373–0.296710 across the six measured regions |
| Setup timing | +0.5010 ns worst slack at a 200 MHz target |
| Mapped cell area | 98,060.368 µm² across 50,304 standard cells before placement repair |

The timing estimate uses Nangate45 typical, placement-based parasitics and an ideal clock before clock-tree synthesis and routing. The study did not determine a maximum clock frequency.

## Getting started

Run the RTL regression suite from the repository root with Make and Icarus Verilog on PATH.

```sh
make test
```

The tests use only repository inputs. Reproducing the six workload measurements requires separate ELF files. The [setup guide](docs/manual.md#quick-start) covers simulation, cross-compilation, Spike and static timing analysis.

## Design notes

I kept the five-stage pipeline as an in-order point of comparison for the out-of-order design.

[**Where does the third cycle go?**](docs/notes/fetch-interval.md) An L1 instruction hit returns in two cycles. Why are consecutive requests three cycles apart? The note traces the handshake and includes a standalone test.

## Why Proxima?

I named the project after [Proxima Centauri](https://science.nasa.gov/sun/facts/), the nearest star to the Sun. For me, the name captures the idea of venturing beyond the solar system. My own starting point is a single core, with the longer-term goal of building a multicore processor with coherent caches.

[Technical manual](docs/manual.md) · [Design and verification documentation](docs/README.md) · [Apache License 2.0](LICENSE)
