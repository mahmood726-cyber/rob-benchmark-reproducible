# One-command gate:  Rscript --no-environ R/validate.R      (run from the archive root)
# Re-runs the page's engine in Node, recomputes every number from frozen inputs, compares with the frozen predictions,
# the Node-side metrics, expected/paper_values.json, the committed allmeta results and RoBBR Table 8, runs the D5 check
# and the four planted defects, and exits non-zero on any discrepancy.
source("R/common.R")
vers <- check_versions()
source("R/analysis.R")
cat("versions:", paste(names(vers), vers, collapse = " | "), "\n")
args <- commandArgs(TRUE)
dir.create("results", showWarnings = FALSE)

src <- read.table("SOURCE_SHA256", col.names = c("sha256", "path"), colClasses = "character")
ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)
H2H_GZ <- "corpus/Main_task_Cochrane_test_RobotReviewer_subset.json.gz"
FULL_GZ <- "corpus/Main_task_Cochrane_test.json.gz"
CONTENT_SHA <- c(h2h = "7b42fcef9a81697fdaf57e6c690305376069d74493526a80b698178189858ba4",
                 full = "607484bd10f90723fa7eb3415745af819f22d37546b3ea2675f11dcc7a2663b4")
gunz_sha <- function(gz) { tmp <- tempfile(); con <- gzfile(gz, "rb"); raw <- readBin(con, "raw", n = 2e8); close(con)
  writeBin(raw, tmp); s <- sha256(tmp); unlink(tmp); s }
run_node <- function(outdir, extra = character()) {
  rc <- system2("node", c("harness/predict.cjs", shQuote(outdir), extra), stdout = FALSE, stderr = FALSE)
  if (rc != 0) stop("node harness failed (rc ", rc, ")")
  list(pH = fromJSON(file.path(outdir, "predictions_h2h.json"), simplifyVector = FALSE),
       pF = fromJSON(file.path(outdir, "predictions_full.json"), simplifyVector = FALSE),
       nm = fromJSON(file.path(outdir, "node_metrics.json"), simplifyVector = FALSE),
       d5 = fromJSON(file.path(outdir, "d5_check.json"), simplifyVector = FALSE),
       files = file.path(outdir, c("predictions_h2h.json", "predictions_full.json", "node_metrics.json", "d5_check.json")))
}

# ---------------------------------------------------------------------------------------------------------------
gate <- function(variant, h2h_gz, full_gz, frozen, regen) {
  exv <- ex[[variant]]
  # frozen: list(pH, pF, nm, d5) as committed in results/ (possibly perturbed); regen: run_node() output
  ck <- list(); add <- function(g, id, pass) ck[[length(ck) + 1]] <<- data.frame(group = g, id = id, pass = isTRUE(pass))
  # G1 frozen-input hashes
  for (i in seq_len(nrow(src))) { p <- src$path[i]
    f <- if (p == H2H_GZ) h2h_gz else if (p == FULL_GZ) full_gz else p
    add("G1", p, file.exists(f) && sha256(f) == src$sha256[i]) }
  add("G1", "content:h2h", gunz_sha(h2h_gz) == CONTENT_SHA[["h2h"]])
  add("G1", "content:full", gunz_sha(full_gz) == CONTENT_SHA[["full"]])
  # G2 engine re-run: page route vs frozen, require route vs page route
  for (s in c("pH", "pF")) {
    a <- frozen[[s]]; b <- regen[[s]]
    add("G2", paste0(s, ":record_count"), length(a) == length(b))
    for (i in seq_len(max(length(a), length(b)))) {
      ok <- i <= length(a) && i <= length(b) && identical(a[[i]]$pred, b[[i]]$pred) && identical(a[[i]]$paper_doi, b[[i]]$paper_doi) && identical(a[[i]]$bias, b[[i]]$bias)
      add("G2", sprintf("%s:%d:page_vs_frozen", s, i), ok)
      add("G2", sprintf("%s:%d:require_vs_page", s, i), i <= length(b) && identical(b[[i]]$pred, b[[i]]$pred_require))
    }
  }
  add("G2", "d5_check_regenerated_identical", identical(toJSON(regen$d5, auto_unbox = TRUE, digits = NA), toJSON(frozen$d5, auto_unbox = TRUE, digits = NA)))
  # recompute everything in R from frozen inputs
  hc <- read_corpus(h2h_gz); fc <- read_corpus(full_gz)
  R <- tryCatch(compute_all(hc, fc, frozen$pH, frozen$pF, frozen$d5), error = function(e) { cat("  recomputation refused:", conditionMessage(e), "
"); NULL })
  if (is.null(R)) { add("G3", "recomputation_possible", FALSE); return(do.call(rbind, ck)) }
  add("G2", "gold_in_prediction_files_h2h", R$h2h$gold_matches_prediction_file)
  add("G2", "gold_in_prediction_files_full", R$full$gold_matches_prediction_file)
  # G3 R metrics vs Node metrics
  fields <- c("n", "tp", "fp", "tn", "fn", "accuracy", "sensitivity_low", "specificity_low", "precision_low", "precision_nonlow", "f1_low", "f1_nonlow", "macroF1", "kappa")
  for (set in c("h2h", "full")) {
    doms <- if (set == "h2h") RR_DOMS else ALL_DOMS
    fl <- if (set == "full") c(fields, "acc3way", "kappa3way") else fields
    for (d in doms) for (q in fl) { nv <- frozen$nm[[set]]$perDomain[[d]][[q]]; rv <- R[[set]]$perDomain[[d]][[q]]
      add("G3", paste(set, d, q, sep = "."), near(if (is.null(nv)) NA_real_ else nv, rv)) }
    add("G3", paste(set, "avgMacroF1", sep = "."), near(frozen$nm[[set]]$avgMacroF1, R[[set]]$avgMacroF1))
  }
  # G4 paper values (all but the gate block)
  exf <- flatten(exv[names(R)]); rf <- flatten(roundtrip(R))
  for (k in union(names(exf), names(rf))) {
    a <- rf[[k]]; e <- exf[[k]]
    if (is.null(a) && is.null(e)) next
    add("G4", k, !is.null(a) && !is.null(e) && (if (is.numeric(e) && is.numeric(a)) near(a, e) else identical(a, e)))
  }
  # G5 original committed claim (rounded as the allmeta benchmark rounds)
  oc <- fromJSON("original_benchmark/rob-benchmark-results.json", simplifyVector = FALSE)
  pct <- c("accuracy", "sensitivity_low", "specificity_low", "macroF1")
  for (set in c("h2h", "full")) {
    blk <- if (set == "h2h") oc$head_to_head else oc$full_test
    doms <- if (set == "h2h") RR_DOMS else ALL_DOMS
    rsum <- 0
    for (d in doms) { m <- R[[set]]$perDomain[[d]]; o <- blk$perDomain[[d]]
      for (q in c("n", "tp", "fp", "tn", "fn")) add("G5", paste(set, d, q, sep = "."), near(m[[q]], o[[q]]))
      for (q in pct) add("G5", paste(set, d, q, sep = "."), near(js_tofixed(m[[q]] * 100, 1), o[[q]]))
      add("G5", paste(set, d, "kappa", sep = "."), near(js_tofixed(m$kappa, 3), o$kappa))
      if (set == "full") { add("G5", paste(set, d, "acc3way", sep = "."), near(js_tofixed(m$acc3way * 100, 1), o$acc3way))
                           add("G5", paste(set, d, "kappa3way", sep = "."), near(js_tofixed(m$kappa3way, 3), o$kappa3way)) }
      rsum <- rsum + js_tofixed(m$macroF1 * 100, 1) }
    add("G5", paste(set, "avgMacroF1", sep = "."), near(js_tofixed(rsum / length(doms), 1), blk$avgMacroF1))
    if (set == "h2h") add("G5", "h2h.n_records", near(R$h2h$population$records, blk$n))
    else { add("G5", "full.recordsTotal", near(R$full$population$records, blk$recordsTotal))
           add("G5", "full.recordsUsed", near(R$full$population$kinds$K1_included + R$full$population$kinds$K4_invalid_label, blk$recordsUsed)) }
  }
  # G6 comparator transcription
  bl <- fromJSON("original_benchmark/robotreviewer-baseline.json", simplifyVector = FALSE)
  for (mdl in names(TABLE8)) for (q in names(TABLE8[[mdl]])) add("G6", paste(mdl, q, sep = "."), near(bl$models[[mdl]][[q]], TABLE8[[mdl]][[q]]))
  for (d in RR_DOMS) add("G6", paste("n", d, sep = "."), near(bl$domains_n[[d]], TABLE8_N[[d]]))
  add("G6", "RobotReviewer.avg_is_mean_of_domains", abs(mean(unlist(TABLE8$RobotReviewer[RR_DOMS])) - TABLE8$RobotReviewer$avg) < 0.05 + 1e-9)
  # G7 D5 check
  add("G7", "D5_judge_distinct_verdicts>=2", R$d5$d5_judge_distinct >= 2)
  add("G7", "D5_observed_distinct_verdicts>=2", R$d5$d5_observed_distinct >= 2)
  do.call(rbind, ck)
}

read_frozen <- function(dir) { f <- file.path(dir, c("predictions_h2h.json", "predictions_full.json", "node_metrics.json", "d5_check.json"))
  list(pH = fromJSON(f[1], simplifyVector = FALSE), pF = fromJSON(f[2], simplifyVector = FALSE),
       nm = fromJSON(f[3], simplifyVector = FALSE), d5 = fromJSON(f[4], simplifyVector = FALSE)) }
status <- 0L; counts <- list()
desc <- c(PD1 = "flip one app judgement", PD2 = "drop one study", PD3 = "app Macro-F1 x (1+1e-8)", PD4 = "constant D5 judge")
for (variant in c("original", "fixed")) {
  cat(sprintf("
=== %s page (app/%s) ===
", variant, variant))
  app <- c("--app", file.path("app", variant))
  FZ <- read_frozen(file.path("results", variant))
  td <- tempfile("p39regen"); dir.create(td); RG <- run_node(td, app)
  main <- gate(variant, H2H_GZ, FULL_GZ, FZ, RG)
  write.csv(main, file.path("results", variant, "checks.csv"), row.names = FALSE)
  summ <- aggregate(cbind(checks = 1, passed = as.integer(pass)) ~ group, data = main, FUN = sum)
  write.csv(summ, file.path("results", variant, "checks_by_group.csv"), row.names = FALSE)
  print(summ, row.names = FALSE)
  cat(sprintf("%s GATE CHECKS: %d/%d passed
", variant, sum(main$pass), nrow(main)))
  if (any(!main$pass)) { cat("failing checks:
"); print(head(main[!main$pass, ], 40), row.names = FALSE) }
  if (variant == "fixed" && !all(main$pass)) status <- 1L
  ## Planted defects: each must add failures to this variant's baseline
  nb <- sum(!main$pass); plants <- list()
  P <- FZ; i1 <- which(vapply(P$pH, function(p) identical(p$domain, "allocation"), TRUE))[1]
  P$pH[[i1]]$pred <- if (identical(P$pH[[i1]]$pred, "low")) "high" else "low"
  plants$PD1 <- gate(variant, H2H_GZ, FULL_GZ, P, RG)
  hc <- read_corpus(H2H_GZ); tmpgz <- tempfile(fileext = ".json.gz"); con <- gzfile(tmpgz, "wb")
  writeChar(as.character(toJSON(hc[-1], auto_unbox = TRUE, digits = NA, null = "null")), con, eos = NULL); close(con)
  td2 <- tempfile("p39pd2"); dir.create(td2); RG2 <- run_node(td2, c(app, "--h2h", shQuote(tmpgz)))
  plants$PD2 <- gate(variant, tmpgz, FULL_GZ, FZ, RG2)
  P <- FZ; P$nm$h2h$perDomain$allocation$macroF1 <- P$nm$h2h$perDomain$allocation$macroF1 * (1 + 1e-8)
  plants$PD3 <- gate(variant, H2H_GZ, FULL_GZ, P, RG)
  td4 <- tempfile("p39pd4"); dir.create(td4); RG4 <- run_node(td4, c(app, "--d5-constant"))
  P <- FZ; P$d5 <- RG4$d5
  plants$PD4 <- gate(variant, H2H_GZ, FULL_GZ, P, RG4)
  rej <- c()
  for (nm in names(plants)) { ch <- plants[[nm]]; nf <- sum(!ch$pass); r <- nf > nb; rej[nm] <- r
    grp <- paste(unique(ch$group[!ch$pass & !(ch$id %in% main$id[!main$pass])]), collapse = ",")
    cat(sprintf("planted %s (%s): %s (%d failing checks; new failures in %s)
", nm, desc[[nm]], if (r) "REJECTED" else "NOT REJECTED", nf, grp))
    if (!r) status <- 1L }
  cat(sprintf("%s PLANTED DEFECTS: %d/%d rejected
", variant, sum(rej), length(rej)))
  counts[[variant]] <- list(checks = list(passed = sum(main$pass), total = nrow(main)),
    by_group = setNames(lapply(seq_len(nrow(summ)), function(i) list(passed = summ$passed[i], total = summ$checks[i])), summ$group),
    failing = as.list(main$id[!main$pass]), planted = as.list(rej))
}
writeLines(toJSON(counts, auto_unbox = TRUE, pretty = TRUE), "results/gate_counts.json")
if (!is.null(ex$gate)) {
  same <- identical(toJSON(ex$gate, auto_unbox = TRUE), toJSON(counts, auto_unbox = TRUE))
  cat("expected/paper_values.json gate counts:", if (same) "MATCH" else "MISMATCH", "
")
  if (!same) status <- 1L
} else { cat("expected/paper_values.json has no gate block
"); status <- 1L }
cat("(original page: pre-registered result, expected NOT N/N - see PREREG A2; fixed page must be N/N)
")
cat(if (status == 0) "GATE PASS
" else "GATE FAIL
")
quit(status = status)
