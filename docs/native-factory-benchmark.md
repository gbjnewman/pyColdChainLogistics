# Native factory performance assessment

## Result

On 11 December 2026, the [Core Regression workflow](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48687543312/job/149654140290) executed the native whole-world benchmark at source commit `6ba5f9ee3909ad18a8bdc86ff1f5e242a52bf470` (Factorio 2.1.25). All nine jobs across Core Tests and [AAI Loader Tests](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48687543309) passed on that implementation commit.

| Pair | Control ms/tick | Candidate ms/tick | Control UPS | Candidate UPS | Control peak RSS (MiB) | Candidate peak RSS (MiB) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 0.091585 | 0.303354 | 10918.9 | 3296.5 | 439.1 | 448.6 |
| 2 | 0.097429 | 0.299115 | 10263.9 | 3343.2 | 449.3 | 450.4 |
| 3 | 0.093052 | 0.306707 | 10746.7 | 3260.4 | 450.0 | 450.8 |

Median update time was 0.093052 ms for the control and 0.303354 ms for the candidate. The median paired incremental cost was 0.211770 ms/tick, approximately 1.27% of the 16.67 ms tick budget at 60 UPS on this runner. Median process peak RSS was 449.3 and 450.4 MiB respectively; process memory includes loading and the engine, and the small difference is not a measurement of mod-only memory.

## Method

- A generated Space Age save contains 100 active native belt routes, 200 mixed-tier refrigerated steel chests, 200 fast inserters and 40 powered deep freezers. The seed reported 17,600 inventory slots, 360 scheduler entries and 2,800 delivered items after the 900-tick warmup.
- The same saved world is loaded for each of three paired 2,400-tick native `--benchmark` runs, alternating arm order. The candidate uses an unmodified committed source archive. The disposable control disables only the preservation tick handler, retaining the same prototypes, power proxies and layout. No timing instrumentation or fixture tick handler runs during measurement.
- The control is an experimental counterfactual, not a supported gameplay configuration. The measurement includes the normal native simulation and preservation runtime, not just the inventory scheduler. Preservation can change item freshness; the test does not establish equivalence of every subsequent game state.
- Run with `bash scripts/benchmark_factory.sh "$PWD/factorio-test-data-dir"` in the configured headless CI environment. No personal save is used.

## Related evidence and decision

- [PR #71](https://github.com/gbjnewman/pyColdChainLogistics/pull/71): native belt transit and moving-wagon dwell recovery match the observed scheduling intervals.
- [PR #72](https://github.com/gbjnewman/pyColdChainLogistics/pull/72): uniform and mixed-tier layouts have identical deterministic slot work, visit counts and queue sizes at 1x, 2x, 4x and 8x in the matched 200/40 storage workload.
- [Thermal sampling benchmark](thermal-sampling-benchmark.md): isolated per-tick thermal cost and the measured hot-path optimisation. Existing 50/10 and 200/40 storage fixtures and 100/1,000 AAI loader workloads cover the established component-scale cases.

The measured workload supports closing the practical logistics and factory-scale performance investigation. No additional runtime optimisation or balance change is justified by this evidence. This is not a universal UPS guarantee, a full Py megabase benchmark, or a complete automatic railway throughput test. Reopen a targeted performance investigation if representative measurements or player reports establish a concrete problem.
