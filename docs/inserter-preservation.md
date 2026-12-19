# Inserter preservation measurements

## Finding

*Historical pre-P3 measurement:* these measurements used the former global inserter-rate setting (20, 10, 5 and 0). The rate-0 row represented full preservation and is not a level in the current shared research progression. The current Thermal Engineering rates are 1× without research, then 5×, 10× and 20×.

Inserter preservation is observation-based. The scheduler must observe the same stack in the inserter hand more than once before it can recover spoil time. A transfer that completes between observations receives no recovery.

In the generated Factorio 2.1.25 Space Age test, unchanged held stacks were revisited at 20-tick intervals. Normal active transfers were usually too short to receive a second observation. Blocked inserters received the expected preservation.

## Method

- Generated Factorio 2.1.25 Space Age world; no personal save used.
- Tested preservation rates 20, 10, 5 and 0.
- Tested fast, long-handed, bulk and stack preservation inserters.
- Ran four consecutive transfer batches per inserter type and rate.
- Used the inserter's natural pickup capacity in the test configuration: one item for fast, long-handed and bulk; five items for stack.
- Each batch had a different remaining spoil-life fraction (10%, 35%, 60% or 85%). Distinct item qualities kept the batches separate in the destination inventory; each batch's spoil tick was set explicitly.
- Sampled the inserter hand every game tick. Recorded actual held duration and scheduler observations from the inserter's scheduler entry.
- Compared each delivered stack's actual spoil-tick extension with the recovery implied by its observed intervals.
- Used a blocked fast inserter as a positive control. Its destination was filled after pickup, so the item remained in the hand for 170 ticks.

## Active transfer results

Each cell reports the number of batches (out of four) that received at least two scheduler observations, followed by their total recovered spoil ticks.

| Preservation rate | Fast (12-tick hand) | Long-handed (24-tick hand) | Bulk (12-tick hand) | Stack (12-tick hand, 5 items) |
| --- | --- | --- | --- | --- |
| 20 | 0/4; 0 ticks | 0/4; 0 ticks | 0/4; 0 ticks | 0/4; 0 ticks |
| 10 | 0/4; 0 ticks | 1/4; 18 ticks | 0/4; 0 ticks | 0/4; 0 ticks |
| 5 | 0/4; 0 ticks | 1/4; 16 ticks | 0/4; 0 ticks | 0/4; 0 ticks |
| 0 | 0/4; 0 ticks | 1/4; 20 ticks | 0/4; 0 ticks | 0/4; 0 ticks |

A single scheduler observation does not recover spoil time. Some fast, bulk and stack batches received one observation, but none received a second. The long-handed inserter's 24-tick hand interval sometimes crossed two scheduler visits; whether that happened depended on the phase of the transfer relative to the scheduler.

## Blocked-inserter control

The blocked fast inserter was held for 170 ticks and received eight observations, seven intervals of 20 ticks.

| Preservation rate | Observed interval | Recovered spoil ticks |
| --- | --- | --- |
| 20 | 7 × 20 ticks | 133 |
| 10 | 7 × 20 ticks | 126 |
| 5 | 7 × 20 ticks | 112 |
| 0 | 7 × 20 ticks | 140 |

The measured recovery exactly matched the scheduler's configured rate for every observed interval. This confirms that the preservation calculation works when a stack remains held long enough to be observed repeatedly.

## Conclusion

- Fast, bulk and stack transfers in this test completed in 12 ticks, shorter than the 20-tick observation interval. They received no active-transfer recovery.
- Long-handed transfers took 24 ticks. They occasionally spanned two observations and received recovery, but this was phase-dependent rather than guaranteed.
- Blocked inserters reliably received preservation while holding an item.
- No runtime code or polling interval was changed. Short-transit limitations are now documented in the README.

Shortening the polling interval could catch more active transfers, but would increase scheduler work. These measurements establish the limitation; they do not justify that performance cost. Reconsider only alongside factory-scale scheduler benchmarks.

## Evidence and limits

- Core regression workflow: [run 48470011753](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48470011753).
- AAI loader workflow: [run 48470011980](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48470011980).
- The measurements cover four batches per inserter type and rate in one generated Space Age configuration. They establish the observed short-transit behaviour, not a statistical guarantee for every factory layout or game speed.
