# Thermal sampling benchmark

**Matched comparison run:** [Core Tests, 10 December 2026](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48527799222)  
**Factorio:** 2.1.25 headless, Base + Space Age  
**Runner:** GitHub-hosted Ubuntu 26.04, AMD EPYC 9V74, 4 allocated cores  
**Baseline:** `9966bfba466944571e2804b2f6bc2cbeefe52ad9`  
**Candidate:** `b1bc4c25ea37313e2fc234b39b65f1f4accf7c00`

## Method

The benchmark measures the real `executor.check_warehouse_power()` function, excluding inventory visits and count probes.

It compares the pre-optimisation implementation and candidate on the same CI runner and in the same workflow run. Each revision uses a separate generated headless world containing exactly 40, 200 or 1,000 `freezing-warehouse` entities and their normal power proxies. Each freezer has its normal scheduler entry and thermal state. The benchmark verifies the indexed freezer count and one thermal state per freezer.

For each world and revision:

- Proxy buffers start full and drain naturally without an external power supply.
- The real on-tick power pass continues to run.
- The inventory scheduler and count-probe pass are disabled after setup.
- Each speed (1×, 2×, 4× and 8×) receives 120 warm-up ticks followed by 1,200 profiled calls.
- The profiler surrounds only `executor.check_warehouse_power()`.

The profiler reports aggregate elapsed time for the 1,200 calls. Per-tick cost is aggregate time divided by 1,200. The benchmark runs the baseline first and candidate second.

The estimated one-core share is derived as:

`ms_per_tick × 60 × game_speed ÷ 10`

This estimates the share of one core needed to sustain the target `60 × game_speed` ticks per real-time second. It is not a measurement of whole-game UPS or actual wall-clock utilisation. The headless test runner runs as fast as possible; changing `game.speed` does not change the measured per-game-tick cost.

## Matched results

| Freezers | Speed | Baseline (ms/tick) | Candidate (ms/tick) | Reduction |
|---:|---:|---:|---:|---:|
| 40 | 1× | 0.03743 | 0.03088 | 17.50% |
| 40 | 2× | 0.03662 | 0.03056 | 16.56% |
| 40 | 4× | 0.03576 | 0.03032 | 15.21% |
| 40 | 8× | 0.03651 | 0.03062 | 16.14% |
| 200 | 1× | 0.18636 | 0.14894 | 20.08% |
| 200 | 2× | 0.18576 | 0.15755 | 15.19% |
| 200 | 4× | 0.18193 | 0.14730 | 19.03% |
| 200 | 8× | 0.18411 | 0.14842 | 19.39% |
| 1,000 | 1× | 1.05468 | 0.80028 | 24.12% |
| 1,000 | 2× | 1.08824 | 0.78883 | 27.51% |
| 1,000 | 4× | 0.98070 | 0.78226 | 20.23% |
| 1,000 | 8× | 1.02708 | 0.77828 | 24.22% |

All 12 matched cases improved.

Mean cost across the four speeds:

| Freezers | Baseline mean (ms/tick) | Candidate mean (ms/tick) | Mean reduction |
|---:|---:|---:|---:|
| 40 | 0.03658 | 0.03059 | 16.37% |
| 200 | 0.18454 | 0.15055 | 18.42% |
| 1,000 | 1.03767 | 0.78741 | 24.12% |

At 1,000 freezers and 8×, the measured pass cost fell from 1.02708 to 0.77828 ms/tick. The corresponding estimated one-core share fell from 49.30% to 37.36%.

## Interpretation and decision

The candidate removes the per-warehouse `scheduler.entry_for()` call by resolving the same stable key through the existing scheduler index and queue. It also localises the math functions used by thermal sampling.

The improvement is consistent across all tested workload sizes and speeds. The largest workload shows a 24.12% mean reduction, with no measured case regressing.

**Retain the optimisation.** It improves the measured hot path without adding a cache, persistent field or scheduler, and without changing the per-tick sampling cadence, thermal integration formula, or outage-accounting guarantees.

This is a paired measurement on one CI runner with one measured sample per case. It is useful comparative evidence, not a universal performance guarantee or a CI timing threshold. The benchmark measures the thermal power pass only, not whole-factory UPS.
