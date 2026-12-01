# rob-benchmark-reproducible

Pre-registered, frozen reproduction of the risk-of-bias suggestion engine of the allmeta `rob/` web page against gold
Cochrane RoB-1 judgements (RoBBR) and against RobotReviewer's published results on the same subset.

- **Original page**: allmeta `rob/index.html` + `shared/rob-core.js`, commit 72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1 (main).
- **Corrected page**: local branch `f1000/p39-rob` (not pushed): 575d91e (failing test) and 45a6d1a (fix). Only
  `shared/rob-core.js` differs (`app/fix.patch`).

There is no R package implementing this engine, so R is not an oracle of the suggestions. The gate is reproduction: every
reported number is recomputed from frozen inputs (corpus, per-record predictions) by an independent R implementation of the
metrics, the page's engine is re-run in Node.js and must reproduce every per-record judgement, and every number in
`expected/paper_values.json` is checked.

## One command

    Rscript --no-environ R/validate.R

Exit status 0 = GATE PASS (corrected page N/N, planted defects rejected on both pages, gate counts equal to
`expected/paper_values.json`). Version checks fail closed (R 4.6.0, jsonlite 2.0.0, Node.js v24). Packages are read from the
R library, `../Rlib`, or the folder in the environment variable `P39_RLIB`. Run time about 1 minute; peak memory about 0.4 GB.

Result (2 Nov 2026, baseimage, R 4.6.0, Node v24.13.0): corrected page **2,743 of 2,743** checks; original page **2,734 of
2,743** (the 9 failures are the stale full-test participants/personnel values and full-test average in allmeta's committed results
file, see below); planted defects **4 of 4** rejected on each page; gate counts equal `expected/paper_values.json`; GATE PASS.
The pre-registered code itself (commit 236505b, run unchanged) gave **2,731 of 2,740** on the original page and stopped at
planted defect PD2 (`results/prereg_run/`, PREREG A3). Checks by group: `results/<variant>/checks_by_group.csv`.
Fresh copy: `git archive` of commit 00276f7 unpacked outside the lane and `Rscript --no-environ R/validate.R` run there: the same
counts, GATE PASS, exit 0, and `verify_archive.py` 55 files, 0 problems (`results/fresh_copy_validate.log`).

## Population (kinds before counts)

Each record is one paper x bias-domain judgement.

| set | records | K1 included | K2 refused by the domain map | K3 outside scored domains | K4 invalid label | K5 empty text (inside K1) | papers |
|---|---|---|---|---|---|---|---|
| RobotReviewer subset (head-to-head) | 99 | 99 | 0 | 0 | 0 | 0 | 69 |
| Full Cochrane test (6 RoB-1 domains) | 906 | 793 | 113 | 0 | 0 | 0 | 127 |

The 113 K2 records carry 23 bias labels that are not RoB-1 domains (e.g. "baseline characteristics" 20, "recruitment bias" 13,
"loss of clusters" 11; cluster-trial, interrupted-time-series and observational-study items); they are listed in
`expected/paper_values.json`. All 99 head-to-head records (69 papers) are also in the full test. Synthetic controls (12 one-sentence
cue checks, 729 grid texts for the D5 check, four planted defects) are never in a denominator.

## Head-to-head (RobotReviewer subset; binary low vs high/unclear; Macro-F1 %, 95% bootstrap CI)

| domain | n | app | app 95% CI | RobotReviewer | GPT-4o | Sonnet-3.5 | app - RobotReviewer |
|---|---|---|---|---|---|---|---|
| allocation concealment | 32 | 60.0 | 42.3 to 75.0 | 75.0 | 83.6 | 77.0 | -15.0 |
| blinding of outcome assessment | 19 | 45.7 | 26.9 to 68.0 | 39.1 | 59.1 | 82.5 | +6.6 |
| blinding of participants/personnel | 18 | 73.4 | 41.9 to 100.0 | 43.8 | 41.9 | 41.9 | +29.6 |
| random sequence generation | 30 | 71.3 | 52.4 to 86.6 | 68.9 | 77.8 | 68.8 | +2.4 |
| average | 99 | 62.6 | 51.0 to 71.7 | 56.7 (+/- 8.4) | 65.6 | 67.5 | +5.9 |

Identical on both pages. The app's average lies inside RobotReviewer's published 95% interval (48.3 to 65.1) and 56.7 lies
inside the app's interval, so the averages are not distinguishable at this sample size (PREREG wording rule: "beats" is not
allowed). The app is lower than RobotReviewer on allocation concealment, and RobotReviewer's published point lies inside the
app's interval in all four domains. The app is lower than GPT-4o on 3 of 4 domains and on the average, and lower than
Sonnet-3.5 on 2 of 4 domains and on the average. Comparators are published aggregates only (RoBBR Table 8); no per-record
RobotReviewer outputs exist, so no paired test was possible. Kappa: 0.229, 0.038, 0.471, 0.450 (CIs in
`results/*/table1_head_to_head.csv`; 4 of 2000 performance resamples had undefined kappa).

## Full Cochrane test (6 domains; corrected page)

Macro-F1 (95% CI): sequence 76.1 (67.9-83.1), allocation 67.4 (58.6-75.2), participants/personnel 69.3 (59.7-77.8),
outcome assessment 55.1 (47.7-62.7), incomplete outcome data 47.9 (40.1-56.0), selective reporting 49.7 (40.8-58.7);
average 60.9 (57.3-64.0). Kappa for incomplete outcome data is -0.007 and for selective reporting 0.042 (no better than
chance). The original page differs only for participants/personnel: 66.5 (56.8-75.1), kappa 0.344; average 60.4 (56.8-63.6).
Full tables: `results/<variant>/table2_full_test.csv`.

## Defect found and corrected

The negation guard read only the 28 characters before a cue match. The cue "participants ... blinded" spans a gap, so
"Field workers and participants were not blinded" matched it and the page suggested LOW risk of performance bias where the
paper says participants were not blinded (4 records, 2 papers in the full test). The repository's committed results file had
been produced by an engine without this behaviour, so it did not reproduce from the committed engine (pre-registered gate:
9 failing checks, all on this domain and the full-test average). The fix (a negation word inside the matched span skips a
negatable cue) reproduces the committed file exactly and changes no head-to-head prediction.

## RoB 2 D5 check (RapidMeta "_d5 constant" defect class)

The page's D5 judge ("Selection of the reported result") returns low, some concerns or high over its 25 answer
combinations, and on the 127 full-test papers the page suggested D5 low 78, some 43, high 6: the constant-verdict defect is
absent. Finding (not gated): the page's RoB 2 judges are simplified (D1 3, D2 3, D3 2, D4 2, D5 2 signalling questions, not
the full Sterne 2019 sets); the D3 judge has no "high" outcome, and with the page's pre-fill (4.1 always "PN") D4 cannot
reach "high". Both can only under-state risk until the reviewer overrides them. The planted constant-D5 engine is rejected.

## Layout

| path | content |
|---|---|
| PREREG.md | pre-registration and amendments (A1 before any result; A2 post hoc) |
| SOURCE_SHA256 | frozen inputs and their sha256 |
| app/original, app/fixed, app/fix.patch | page snapshots (rob/index.html and its two scripts) and the diff |
| corpus/ | the two RoBBR files (gzip) and SOURCE.md (provenance, licences) |
| original_benchmark/ | allmeta's own benchmark script, committed results and RobotReviewer baseline; its unchanged re-run from a clean clone |
| harness/ | `load_page.cjs` (runs the page's `<script src>` files in a Node vm with `window`), `predict.cjs` |
| R/ | `common.R`, `analysis.R`, `build_values.R`, `validate.R`, `make_tables.R` |
| results/original, results/fixed | per-record predictions, Node metrics, D5 check, gate checks, tables |
| results/prereg_run/ | logs of the pre-registered code (commit 236505b) run unchanged (lane path replaced by `<prereg_run>`) |
| results/spec_*_fix.log | allmeta `rob/tests/rob_core_spec.mjs` before (3 failures) and after the fix (all pass) |
| results/validate_run.log, results/fresh_copy_validate.log | the final gate run in the lane and in a fresh copy |
| expected/paper_values.json | every reported number, both pages, and the gate counts |
| MANIFEST.sha256, verify_archive.py | inventory and its checker (`python -I verify_archive.py`) |

## Limits

- RobotReviewer was not run; the comparison uses its published aggregate numbers, so differences are descriptive only.
- The head-to-head set is small (18-32 records per domain); intervals are wide.
- The benchmark scores the RoB-1 domain suggestions (`predict`). The page shows RoB 2 / ROBINS-I verdicts built from those
  suggestions through simplified judges; those verdicts are not benchmarked against gold RoB 2 judgements (none in RoBBR).
- The engine's cues are described as written from the Cochrane Handbook without fitting to RoBBR labels; the allmeta history
  (one commit, test files present locally before it) cannot confirm or refute this.
- The page UI (confirm/override, export, traffic-light figure) is not validated here.
- Gold labels are Cochrane authors' judgements as extracted by RoBBR, for one outcome-level judgement per record.

## Licences

Archive tooling and allmeta snapshot: MIT (`LICENSE`). RoBBR corpus files: CC BY-NC 4.0 (non-commercial; see
`corpus/SOURCE.md`). RoBBR paper: CC BY 4.0. RobotReviewer software: GPL-3.0 (not included).

Cite the validated source via the allmeta release v1.10.0 (https://github.com/mahmood726-cyber/allmeta/releases/tag/v1.10.0; DOI 10.5281/zenodo.24515927). The validated bytes are allmeta commit 72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1 (original) and the correction 45a6d1a, merged upstream as d452ee7ff17876bf3be8ec95802fb9f12332d770 (pull request #507); both are ancestors of v1.10.0, which is not byte-identical to the validated pages. See the paper's refreeze trace (13 Nov 2026).
