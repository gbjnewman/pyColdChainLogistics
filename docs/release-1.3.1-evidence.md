# Version 1.3.1 publication evidence

Audit date: 11 December 2026.

## Published version

The [Factorio Mod Portal downloads page](https://mods.factorio.com/mod/pyColdChainLogistics/downloads) lists 1.3.1 for Factorio 2.1 as the latest release. Its [changelog](https://mods.factorio.com/mod/pyColdChainLogistics/changelog) matches the 5 December 2026 entry in Git: the Py nuclear subgroup exclusion and scheduler probe-budget fix.

The historical [release preparation commit](https://github.com/gbjnewman/pyColdChainLogistics/commit/50d1fca10d18a5951801be0029f907d76e5a027d) is `50d1fca10d18a5951801be0029f907d76e5a027d`. It changes only the version and changelog from its parent. Its `info.json` declares mod ID `pyColdChainLogistics`, version 1.3.1, Factorio 2.1, spoiling required, and base >= 2.1.2, with optional Space Age, Factorio-Tiberium, PyPostProcessing and AAI Loaders >= 0.3.0. These are the historical repository metadata, not an independently inspected copy of the uploaded ZIP. Current main has subsequent changes, including a higher minimum engine version, and must not be treated as the published 1.3.1 source.

## Historical CI and archive

All nine historical checks succeeded on the release preparation commit: [Core Tests run 47534705081](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/47534705081) (three jobs) and [AAI run 47534708344](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/47534708344) (six jobs). The [regression job log](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/47534705081/job/145719440952) records two builds on 5 December at 15:11 UTC with identical values:

| Field | CI build evidence |
| --- | --- |
| Filename | `pyColdChainLogistics_1.3.1.zip` |
| Entries | 55 |
| Size | 5,349,018 bytes |
| SHA-256 | `cab3531098d66782fe401bd612e5e0c0dce0d525648e73a0d170629308401171` |

This checksum is for the ZIP built in historical CI, not a measured checksum of the Mod Portal download. The four surviving run artifacts are test/validation reports; their wrapper digests are not the release ZIP digest. The later engineering baseline archive at `00c8ea48` is also a different artifact.

## Missing publication evidence

The [GitHub releases list](https://github.com/gbjnewman/pyColdChainLogistics/releases) contains v1.3.0 and earlier releases, plus the engineering baseline, but no 1.3.1 release. Direct Git reference lookups for `v1.3.1` and `1.3.1` returned 404. The Mod Portal download requires login; the original uploaded ZIP was not retrieved for this audit. Its byte-for-byte identity with the historical CI build and its embedded metadata remain unverified.

Do not retroactively tag current main as 1.3.1 or publish a rebuilt archive as the historical original. If the original upload or a downloaded copy becomes available, compare its SHA-256 with the CI value above and inspect its contents against the historical commit. A retrospective tag or release requires maintainer approval and must distinguish any reconstruction from the actual upload.

## Current publication process

[PR #83](https://github.com/gbjnewman/pyColdChainLogistics/pull/83) introduced the clean-commit release builder, exact-SHA CI gate and recorded archive checksum. Its head `fbf6c60368cd7e5c168abbf4ab3228710c0e2276` passed all nine checks ([Core](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48731744946), [AAI](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48731744986)), including all 28 Python tests. This validates the builder; it does not establish the historical 1.3.1 upload's provenance.

The normal publication path is now an approved version-bump pull request. After it is merged, the Release workflow publishes only when Core Tests and AAI Loader Tests have both passed for the same main-branch push and all nine required checks pass on that exact commit. It uploads the validated ZIP to the Mod Portal, then creates the matching GitHub release/tag with `release-source.txt`. See the README's Releases section for the current workflow and recovery rules. The manual **Run workflow** input is reserved for an explicitly approved version already on `main` or recovery; the local `prepare`/upload procedure is a fallback, not the normal release path.

The historical evidence audit is complete to the extent supported by the available records. The missing original-upload checksum and missing GitHub release/tag are recorded limitations, not fabricated or silently repaired evidence.
