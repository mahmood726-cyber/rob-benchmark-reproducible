# PREREG - P39 rob-benchmark-reproducible

Pre-registration for the reproduction and benchmark of the allmeta `rob/` web page
(automated risk-of-bias suggestions) against RobotReviewer on RoBBR.
Written 2 Nov 2026 and committed BEFORE the engine is run on any corpus record in this lane.

## 0. What was seen before this document

- The allmeta repository already contains a benchmark (`benchmark/run_rob_benchmark.mjs`), a committed
  results file (`benchmark/data/rob/rob-benchmark-results.json`) and a page footer quoting
  "allmeta 62.6 vs RobotReviewer 56.7" Macro-F1 on n=99. Those committed numbers were READ (they are public
  in the repository). They were not re-computed in this lane before this commit.
- RoBBR paper Table 8 (arXiv:2411.18831v2, CC BY 4.0) was read on arxiv.org; the RobotReviewer row is
  Avg 56.7 +/- 8.4; Allocation concealment 75.0 (n=32); Blinding of outcome assessment 39.1 (n=19);
  Blinding of participants and personnel 43.8 (n=18); Random sequence generation 68.9 (n=30).
  GPT-4o: 65.6 +/- 8.5 (83.6, 59.1, 41.9, 77.8). Sonnet-3.5: 67.5 +/- 8.4 (77.0, 82.5, 41.9, 68.8).
  LR 53.1 +/- 9.7 (71.9, 50.4, 51.8, 38.4). SVM 44.8 +/- 8.6 (45.9, 55.2, 41.9, 36.0).
- No re-tuning of the engine is planned or allowed in this lane. If a defect is found, it is reported; any app
  change goes on a local branch with a failing test first, and both the original and changed results are reported.

## 1. Frozen inputs

| item | identity |
|---|---|
| allmeta source | github.com/mahmood726-cyber/allmeta, branch main, commit 72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1 |
| engine | `shared/rob-core.js` sha256 f91bc3876d1cc12f768e54da13f1a01ec84901c0488983869216f483ca2f9761 (VERSION "rob-core-v1") |
| page | `rob/index.html` sha256 1007fb80848542ef8133c46e0f0dedb66741aa507cc34cef5cd8e80d3a1d90c9 |
| RR subset (head-to-head set) | RoBBR `Main_task_Cochrane_test_RobotReviewer_subset.json`, HF dataset RoBBR-Benchmark/RoBBR commit 690b5351baae2afb90a0911b496ca902108352c6, git blob e8d73bec3525a9e8da3b6c5745ce658e9f7ea5e1, sha256 7b42fcef9a81697fdaf57e6c690305376069d74493526a80b698178189858ba4 (committed in allmeta as .gz, sha256 be2a7533...93fb) |
| full Cochrane test | RoBBR `Main_task_Cochrane_test.json`, same HF commit, sha256 607484bd10f90723fa7eb3415745af819f22d37546b3ea2675f11dcc7a2663b4 (equals the HF LFS oid; local copy fetched 8 Jun 2026 by `benchmark/fetch_rob_corpus.mjs`, which reads `resolve/main`, i.e. an unpinned revision) |
| RobotReviewer comparator | published aggregate numbers only (RoBBR Table 8), transcribed in `benchmark/data/rob/robotreviewer-baseline.json`. No per-record RobotReviewer outputs exist in the RoBBR dataset or code repository, so a paired comparison is NOT possible and is not attempted. RobotReviewer itself (GPL-3.0) is not re-run in this lane. |

The train split is not used.

## 2. Population: kinds of item (enumerated before any count is reported)

Each corpus record is one (paper x bias-domain) judgement. Every record is assigned exactly one kind:

- K1 included: bias string maps (via the engine's own `canonicalDomain`) to a scored domain, label in {low, high, unclear}, non-empty `full_paper`.
  For the head-to-head set the scored domains are the 4 RobotReviewer domains (sequence, allocation, performance, detection);
  for the full test, the 6 canonical RoB-1 domains (+ attrition, reporting).
- K2 refused by the domain map: `canonicalDomain` returns null (e.g. "other bias", ROBINS-I variants). Excluded; listed by bias string with counts.
- K3 mapped to a domain outside the scored set (head-to-head only: attrition/reporting). Excluded; listed.
- K4 invalid label (not low/high/unclear). Excluded; listed.
- K5 empty or missing `full_paper`. KEPT in K1 if K1 otherwise holds (the engine returns "unclear", which is its real behaviour) but counted and listed separately.
- Controls: the planted defects (section 6) are synthetic, live only under `controls/`, and never enter a denominator.

Reported per file: total records, records per kind, unique papers (`paper_doi`), papers per domain, gold label distribution per domain,
and the overlap of the head-to-head set with the full test (records and papers).

## 3. Quantities (per scored domain)

Binary judgement as in RoBBR Table 8: gold "low" vs "high"/"unclear"; app "low" vs anything else. Positive class = low.

- confusion counts tp, fp, tn, fn; n
- accuracy; sensitivity for low (recall of low); specificity for low (recall of non-low)
- per-class precision, recall and F1 (a 0/0 is 0, the app's convention); Macro-F1 = mean of the two class F1s
- Cohen's kappa, unweighted (undefined when expected agreement = 1; reported as NA)
- Average Macro-F1 = arithmetic mean of the per-domain Macro-F1s (this is how Table 8's Avg is formed: (75.0+39.1+43.8+68.9)/4 = 56.7)
- Full test only: 3-way accuracy and 3-way unweighted Cohen's kappa (unclear mapped to "some")

95% intervals:
- accuracy: Wilson score interval
- Macro-F1, kappa and Average Macro-F1: percentile bootstrap, B = 2000, records resampled with replacement within each domain
  (stratified by domain for the average). R `set.seed(20261102)`, RNGkind Mersenne-Twister / Inversion / Rejection.
  Resamples where kappa is undefined are dropped from the kappa interval and their number is reported.
  Seeded, so the gate recomputes them exactly (same tolerance as deterministic quantities).

Comparison with RobotReviewer (descriptive; no paired test is possible):
- per-domain difference app minus RobotReviewer (published point), and the Average difference
- whether the app's Average lies inside RobotReviewer's published 95% interval (56.7 +/- 8.4 = [48.3, 65.1]),
  and whether 56.7 lies inside the app's bootstrap interval for its Average.
- Wording rule: if either containment holds, the paper may NOT say the app "beats" RobotReviewer; it says the averages are
  not distinguishable at this sample size and reports each domain, including domains where the app is lower.
- The same differences are reported against GPT-4o and Sonnet-3.5 (published points).

## 4. The gate (reproduction, N/N)

`Rscript --no-environ R/validate.R` recomputes everything from frozen inputs and prints passed/total. Checks:

- G1 frozen-input hashes: every file in section 1 (corpus files, engine, page, baseline, app snapshot) matches its sha256.
- G2 engine re-run: the page's own scripts are loaded in Node the way the page loads them (the `<script src>` tags of
  `rob/index.html`, in order, into a context with `window`), every record is re-predicted, and the per-record judgement equals
  the frozen `results/predictions_*.json`. One check per record. The same records are also predicted through the benchmark's
  `require()` route and must agree (one check per record).
- G3 independent metrics: R recomputes every quantity in section 3 (except bootstrap) from the frozen predictions and gold
  labels and compares with the Node-side metrics. One check per scalar.
- G4 paper values: every number in `expected/paper_values.json` is recomputed by R from frozen inputs. One check per number.
- G5 original claim: the committed allmeta `rob-benchmark-results.json` (rounded values) is compared, value by value, with the
  recomputation rounded the same way (JavaScript toFixed). A mismatch is a FAILED check and a finding.
- G6 comparator transcription: `robotreviewer-baseline.json` equals the Table 8 numbers in section 0, value by value.
- G7 D5 check (the RapidMeta "_d5 constant" defect class: a RoB 2 domain judge that returns the same verdict whatever the
  signalling answers): for each RoB 2 domain judge in the engine, enumerate every combination of its signalling answers in
  {Y, PY, PN, N, NI} and record the set of verdicts; and record the set of D5 verdicts produced by `suggestRoB2` over the
  full-test papers. Pass = the D5 judge returns at least 2 distinct verdicts over its answer space AND at least 2 distinct D5
  verdicts are observed on real papers. Verdict sets reachable from the page's answer pre-fill for every domain are
  reported as a finding (not gated).

Tolerance: 1e-9 relative to max(1, |reference|) for every scalar; per-record judgements and counts exact; hashes exact.
Version checks fail closed: R 4.6.0, jsonlite 2.0.0, Node.js v24.

Pass = every check passes (N/N). Anything less is reported as the exact count and is not called a pass.

## 5. Fresh-copy rule

After the archive is committed, `git archive HEAD` is unpacked OUTSIDE the lane and `Rscript --no-environ R/validate.R` is run
there; its output is recorded.

## 6. Planted defects (each must make the gate FAIL)

Run by `R/validate.R` on in-memory or temporary copies; never written over frozen inputs.

- PD1 flip one app judgement: the first head-to-head record in the allocation domain has its predicted judgement flipped
  (low <-> high). G2/G3/G4 must fail.
- PD2 drop one study: the first record of the head-to-head set is removed. G1 and the n-dependent checks must fail.
- PD3 perturb one app value: the Node-side Macro-F1 of the head-to-head allocation domain is multiplied by (1 + 1e-8). G3 must fail.
- PD4 constant D5: in a copy of the engine the D5 judge is replaced by `function () { return "some"; }`. G7 must fail.

Gate result is reported with planted-defect results as k/4 rejected.

## 7. Licences (to be recorded in the archive)

- RoBBR dataset: CC BY-NC 4.0 (HF dataset card metadata `license: cc-by-nc-4.0`; RoBBR GitHub `LICENSE.md` section
  "License for Dataset: Creative Commons Attribution-NonCommercial 4.0 International"). RoBBR code: MIT. RoBBR paper: CC BY 4.0.
- RobotReviewer: GPL-3.0 (github.com/ijmarshall/robotreviewer `LICENSE.txt`).
- RoBBR is NOT CC BY: it does not qualify as a worked-example source under the lane rule; no worked example is drawn from it.

## Amendments

### A1 (2 Nov 2026, before any result): implementation details fixed before the first run

- Bootstrap draw order: one `set.seed(20261102, kind = "Mersenne-Twister", normal.kind = "Inversion", sample.kind = "Rejection")`
  per corpus set; domains in the order allocation, detection, performance, sequence (head-to-head) and sequence, allocation,
  performance, detection, attrition, reporting (full test); for each domain all 2000 index vectors `sample.int(n, n, TRUE)` are drawn
  in turn; Average_b = mean of the domains' Macro-F1_b; percentile interval = `quantile(type = 7)`.
- G1 also checks the sha256 of the decompressed corpus content against the RoBBR values in section 1.
- G2 also requires the regenerated `d5_check.json` to be identical to the frozen one, and the gold label copied into the prediction
  files to equal the corpus label for every record.
- G5 rounding: JavaScript `toFixed` is round-half-up on the exact decimal expansion of the double; implemented in R as `js_tofixed`.
  The original benchmark's Average is the mean of the already-rounded per-domain Macro-F1s, rounded again; G5 reproduces that.
  The original `n` (head-to-head) is the total number of records in the file; the original `recordsUsed` (full test) counts every
  record with a mapped domain whatever its label (K1 + K4). The original scores a K4 (invalid) label as non-low; this lane excludes
  K4 records from the metrics, so if K4 > 0, G5 can fail for that reason, which is then reported.
- Harness: only the page's `<script src>` files are executed (`../shared/rob-core.js`, `../shared/ma-studies-v1.js`); the inline
  UI script is not executed (it renders the page and calls `window.RobCore`; it does not alter the engine).
- PD4 is implemented by inserting `return "some";` at the top of the D5 judge in memory (the frozen engine file is not changed).

### A2 (2 Nov 2026, POST HOC - after seeing the first gate result): corrected page added as a second variant

Reason. The pre-registered gate on the original page (allmeta 72fe82d) gave 2731/2740: all 9 failures are G5 checks on the
full-test "Blinding of participants and personnel" domain and the full-test average, where the allmeta committed
`rob-benchmark-results.json` (fp 4, tn 80; Macro-F1 69.3; average 60.9) does not equal a re-run of the committed engine (fp 8, tn 76;
66.5; 60.4). The repository's own `run_rob_benchmark.mjs`, run unchanged from a clean clone, gives the same 66.5 / 60.4
(`original_benchmark/rerun_clean_clone.log`). Root cause, found by listing the 4 extra false "low" records: the negation guard reads
only the 28 characters BEFORE a match, but the cue "participants ... blinded" spans a gap that can contain the negation
("Field workers and participants were not blinded", 10.1186/1475-2875-13-208; "Participants and field staff were not blinded",
10.1371/journal.pntd.0007323), so the engine suggested LOW risk where the paper states participants were not blinded.

Change. A failing unit test was committed first (allmeta local branch `f1000/p39-rob`, commit 575d91e; 3 failures on 72fe82d), then
the fix (commit 45a6d1a: a negation word inside the matched span of a `neg:true` cue skips that cue). With the fix the full-test
numbers equal the committed results file exactly; the head-to-head set is unchanged (0 of 99 predictions change).

Archive changes. `app/` becomes `app/original/` (72fe82d, pre-registered) and `app/fixed/` (45a6d1a; only `shared/rob-core.js`
differs, sha256 af85e829e7f8741d9144fe27d3282c9fd54bd653eace725da0960ec7c87d8ba6); `app/fix.patch` is the diff. Results are kept
per variant (`results/original/`, `results/fixed/`); `expected/paper_values.json` holds both. The gate is run on both variants
with all checks and the four planted defects. BOTH results are reported: the original page with its pre-registered count
(not N/N) and the fixed page. The fixed page is required to be N/N; the original is reported, not required to pass.
No cue weight or pattern was tuned to the benchmark; the only engine change is the negation fix.

### A3 (2 Nov 2026, POST HOC): pre-registered code result, and a harness correction for PD2

The pre-registered code (archive commit 236505b) was run unchanged on baseimage; its logs are in `results/prereg_run/`.
It printed `GATE CHECKS: 2731/2740 passed` (the 9 G5 failures described in A2) and then stopped with an R error at planted
defect PD2: dropping one record makes the corpus and the frozen predictions differ in length, and the recomputation asserts equal
lengths, so the gate script ended before reporting any planted-defect result. Correction (validate.R, after the result): a
refused recomputation is recorded as a failing check (`G3 recomputation_possible`) instead of ending the run. No metric,
tolerance or check definition changed. With A2's archive layout the G1 group has 13 instead of 10 checks (both page variants
are hashed), so the original page's count under the final script is 2734/2743 (the same 9 failures).
