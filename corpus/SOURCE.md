# Corpus provenance and licences

## RoBBR (gold labels)

Wang J, Cao W, Bao L, Zheng Y, Pasternak G, Wang K, Wang X, Paturi R, Bergen L. Measuring Risk of Bias in Biomedical
Reports: The RoBBR Benchmark. EMNLP 2025 (main); arXiv:2411.18831 (v2, 19 Sep 2025; paper licence CC BY 4.0).
Dataset: Hugging Face `RoBBR-Benchmark/RoBBR`, commit 690b5351baae2afb90a0911b496ca902108352c6 (lastModified 2025-09-07).

| file here | RoBBR file | content sha256 (decompressed) | check against the source |
|---|---|---|---|
| `Main_task_Cochrane_test_RobotReviewer_subset.json.gz` | `Main_task_Cochrane_test_RobotReviewer_subset.json` | 7b42fcef9a81697fdaf57e6c690305376069d74493526a80b698178189858ba4 | git blob id e8d73bec3525a9e8da3b6c5745ce658e9f7ea5e1 equals the Hugging Face tree entry (non-LFS file) |
| `Main_task_Cochrane_test.json.gz` | `Main_task_Cochrane_test.json` | 607484bd10f90723fa7eb3415745af819f22d37546b3ea2675f11dcc7a2663b4 | equals the Hugging Face LFS oid |

The first file is the copy committed (gzipped) in allmeta; the second was fetched on 8 Jun 2026 by allmeta's
`benchmark/fetch_rob_corpus.mjs` (which reads `resolve/main`, an unpinned revision) and is identical to the commit above.
Both are recompressed here with gzip; the files are otherwise unchanged.

**Licence: CC BY-NC 4.0** (Creative Commons Attribution-NonCommercial 4.0 International). Read on 2 Nov 2026 in two places:
the Hugging Face dataset card metadata (`license: cc-by-nc-4.0`) and the RoBBR GitHub repository `LICENSE.md`, section
"License for Dataset" (the code in that repository is MIT). Redistribution here is for non-commercial research reproducibility,
with attribution. The labels are the published Cochrane review authors' RoB-1 judgements as extracted by the RoBBR authors;
the `full_paper` texts are the RoBBR authors' extraction of the trial reports.
CC BY-NC is NOT CC BY: this corpus does not qualify as an openly licensed worked-example source, and the archive cannot be
released under a licence that removes the NonCommercial condition for these two files.

## RobotReviewer (comparator)

Marshall IJ, Kuiper J, Wallace BC. RobotReviewer: evaluation of a system for automatically assessing bias in clinical trials.
J Am Med Inform Assoc 2016;23:193-201. Software: github.com/ijmarshall/robotreviewer, licence GNU GPL v3 (`LICENSE.txt`, read
2 Nov 2026). RobotReviewer was NOT run here. The comparator is the RobotReviewer row of RoBBR Table 8 (published aggregate
Macro-F1 per domain on the subset above), transcribed in `original_benchmark/robotreviewer-baseline.json` and checked value by
value against the paper (gate group G6). No per-record RobotReviewer outputs are published in the RoBBR dataset or code
repository (tree listing checked 2 Nov 2026), so no paired comparison is possible.
