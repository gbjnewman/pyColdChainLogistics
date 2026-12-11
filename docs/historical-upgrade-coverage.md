# Historical upgrade coverage

## Verification boundary

The [Mod Portal download history](https://mods.factorio.com/mod/pyColdChainLogistics/downloads) lists 1.0.1 as the first Py Cold Chain Logistics release for Factorio 2.1. The earlier 0.4.0 release targets Factorio 2.0. Upstream Fridge's 1.0.0 is a different mod ID, not an earlier Py Cold Chain Logistics 1.x release.

The release-source regression suite targets the following repository snapshots, with their original mod ID and version. The test source is reconstructed from Git, not from downloaded release ZIPs.

| Version | Git source |
| --- | --- |
| 1.0.1 | [1aa55da](https://github.com/gbjnewman/pyColdChainLogistics/commit/1aa55da2e2aebf8196df66d77791e7a38e94334a) |
| 1.0.2 | [019b385](https://github.com/gbjnewman/pyColdChainLogistics/commit/019b38553759d02c373eb653189fd6bdc2e2ff55) |
| 1.1.0 | [a68e9c1](https://github.com/gbjnewman/pyColdChainLogistics/commit/a68e9c1f4c05dade9f70f8312c2198096bb6c5ad) |
| 1.2.0 | [361c87a](https://github.com/gbjnewman/pyColdChainLogistics/commit/361c87adbabede45fe4a465480f21ed8a8ee162f) |

The 1.0.1 snapshot is the parent of the version bump to 1.0.2. A recursive Git tree comparison against the existing 1.0.2 fixture source found only `info.json` and `changelog.txt` differences. The 1.0.1 test nevertheless loads the actual historical version, so the engine supplies its real old version to configuration-change handlers. This does not establish byte-for-byte correspondence with the historical Mod Portal ZIP.

Run the suite with `bash scripts/test_save_migrations.sh "$PWD/<configured-test-data-dir>"`. It generates populated saves from each source, upgrades using the candidate and reloads using the real engine. Existing fixture assertions cover identities, settings, inventories, spoil ticks, quality, power charge, requests, blueprints, research, recipe access and preservation after reload. The existing migration matrix covers Base, Space Age, standalone PyIndustry, Full Py and PyHardMode.

## Earlier identifiers

[PR #74](https://github.com/gbjnewman/pyColdChainLogistics/pull/74) introduced independent synthetic seeds containing the old identifiers and runtime state. The pre-0.3 same-mod fixture and the Cold Chain Rework switch both passed generation, upgrade and reload in Base and Space Age on [Core Tests run 48692691876](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48692691876), commit `5b664b1cbfe3176d196efc69ed580d2f6f0f9914`. All nine CI jobs passed on that commit. The fixture also exposed and exercises the production fix for runtime-setting events before the scheduler queue exists.

These cases prove the specified prototype mappings and legacy research/rate behaviour under Factorio 2.1, not all historical save contents or optional mod combinations. The archived Py 0.4.0 source ([2232d50](https://github.com/gbjnewman/pyColdChainLogistics/commit/2232d5005b7736fb2ce6ab16f2d38c8556ce6c78)) declares Factorio 2.0, as does [Cold Chain Rework 1.0.x](https://mods.factorio.com/mod/coldchainrework/downloads). A genuine cross-engine save upgrade has not been reproduced. Retain the migration code and investigate concrete older-save problems if reported; do not represent the synthetic tests as proof of full release-save compatibility. No runtime version rejection is added.
