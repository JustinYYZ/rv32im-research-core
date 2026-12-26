[Proxima RV32IM](../../README.md) / Design notes · [简体中文](fetch-interval.zh-CN.md)

# Where does the third cycle go?

I planned to add an L2 cache behind the split L1 caches. Before working on the miss path, I wanted to understand the cost of a hit. **If every fetch hits in L1, how often can the cache accept a new request?**

In an isolated frontend test, I warmed the instruction cache and held `fetch_ready` high. The I-cache accepted 256 sequential requests. **All 255 intervals were exactly three cycles long.**

![On a hit, the I-cache accepts A at t, returns A at t+2 and accepts B at t+3.](../figures/fetch-hit.svg)

At `t + 2`, the [frontend](../../rtl/frontend/rv32_ooo_frontend.sv) still marks A as outstanding. The [I-cache](../../rtl/cache/rv32_icache.sv) only accepts a request in `IDLE`. Both sides wait one more cycle.

The response latency is two cycles, from accepting A to returning A. The request interval is three cycles, from accepting A to accepting B. The latter determines the steady-state fetch rate.

## Measurement boundaries

The warm-up ends after 256 instructions leave the fetch queue. The testbench then redirects the PC to the starting address. A request can still be in flight. The frontend discards its stale response, but the cache must finish serving it.

Timing starts when the cache accepts the first request at the starting address after the redirect. It stops at the 256th handshake. The testbench continues until the final instruction leaves the queue and excludes any further requests from the interval count.

## Reproduce the measurement

With Make and Icarus Verilog on PATH, run this command from the repository root.

```sh
make test-ooo-fetch-stream
```

The [testbench](../../tb/cache/rv32_ooo_fetch_stream_tb.sv) initializes its own memory and checks all 256 instructions as they leave the queue. The first and last handshakes were 765 cycles apart, giving **0.333333 requests/cycle**. [Tool setup](../manual.md#quick-start)

## Open question

Accepting B on the edge that returns A would reduce the expected hit interval from three cycles to two while keeping at most one request in flight. The frontend would also need to reserve a fetch queue slot for B.

The isolated test measures request spacing. To assess the effect on program execution, the next comparison would hold the rest of the design fixed and check cycle counts and retirement traces on the [six workloads](../results/ooo-l1-baseline.md).
