# Thermal sampling benchmark

**Run:** [Core Tests, 10 December 2026](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48523075310)  
**Factorio:** 2.1.25 headless, Base + Space Age  
**Runner:** GitHub-hosted Ubuntu, AMD EPYC 7763, 4 allocated cores

## Method

The benchmark measures the real `executor.check_warehouse_power()` function, excluding inventory visits and count probes.

It creates separate generated worlds containing exactly 40, 200 or 1,000 `freezing-warehouse` entities and their normal power proxies. Each freezer has its normal scheduler entry and thermal state. The benchmark verifies the indexed freezer count and one thermal state per freezer.

For each world:

- Proxy buffers start full and drain naturally without an external power supply.
- The real on-tick power pass continues to run.
- The inventory scheduler and count-probe pass are disabled after setup.
- Each speed (1×, 2×, 4× and 8×) receives 120 warm-up ticks followed by 1,200 profiled calls.
- The profiler surrounds only `executor.check_warehouse_power()`.

The profiler reports aggregate elapsed time for the 1,200 calls. Per-tick cost is aggregate time divided by 1,200.

The estimated one-core share is derived as:

`ms_per_tick × 60 × game_speed ÷ 1000 × 100`

This estimates the share of one core needed to sustain the target `60 × game_speed` ticks per real-time second. It is not a measurement of whole-game UPS or actual wall-clock utilisation. The headless test runner runs as fast as possible; changing `game.speed` does not change the measured per-game-tick cost.

## Results

| Freezers | Speed | Profiler total (ms / 1,200 ticks) | ms / tick | Estimated one-core share |
|---:|---:|---:|---:|---:|
| 40 | 1× | 63.732 | 0.05311 | 0.32% |
| 40 | 2× | 62.338 | 0.05195 | 0.62% |
| 40 | 4× | 61.427 | 0.05119 | 1.23% |
| 40 | 8× | 61.778 | 0.05148 | 2.47% |
| 200 | 1× | 303.440 | 0.25287 | 1.52% |
| 200 | 2× | 305.295 | 0.25441 | 3.05% |
| 200 | 4× | 305.781 | 0.25482 | 6.12% |
| 200 | 8× | 303.200 | 0.25267 | 12.13% |
| 1,000 | 1× | 1,485.958 | 1.23830 | 7.43% |
| 1,000 | 2× | 1,485.704 | 1.23809 | 14.86% |
| 1,000 | 4× | 1,484.324 | 1.23694 | 29.69% |
| 1,000 | 8× | 1,489.528 | 1.24127 | 59.58% |

## Interpretation

The cost scales approximately linearly with the number of indexed freezers:

- Mean cost at 40 freezers: **0.05193 ms/tick**.
- Mean cost at 200 freezers: **0.25369 ms/tick** (4.89× the 40-freezer cost for 5× the freezers).
- Mean cost at 1,000 freezers: **1.23865 ms/tick** (23.85× the 40-freezer cost for 25× the freezers).
- Incremental cost is approximately **1.24–1.30 microseconds per freezer per game tick**.

At ordinary 1× speed, even 1,000 freezers consume about 7.4% of one core by this estimate. At 8×, the same workload consumes about 59.6% of one core. That is material at the extreme workload, although it is not a nonlinear scaling problem.

## Decision

**Do not pace or cap thermal sampling.** `cold.sample()` only credits recovery when it observes consecutive ticks; missed or unknown intervals receive no recovery credit. Reducing the sampling cadence would therefore change preservation behaviour and under-credit cold recovery. It is not a safe way to bring this loop under the inventory scheduler's budget.

The measured cost does justify a separate hot-path optimisation investigation for very large freezer counts. Preserve per-tick sampling and its outage guarantees; first investigate the per-freezer lookup and call overhead. No runtime change is made by this benchmark.

These are hardware-specific measurements from one CI runner, not a universal performance guarantee or a CI timing threshold.
