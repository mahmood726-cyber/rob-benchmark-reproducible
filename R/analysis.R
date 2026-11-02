# Computes every reported number from frozen inputs: corpus (gold, from the RoBBR files), the engine's per-record
# predictions (results/predictions_*.json) and the D5 check. Used by build_values.R and validate.R.

# kinds (PREREG s2): K1 included, K2 refused by domain map, K3 mapped outside scored set, K4 invalid label;
# K5 (empty full_paper) is a flag inside K1
kinds <- function(corpus, preds, scored) {
  stopifnot(length(corpus) == length(preds))
  dom <- vapply(preds, function(p) if (is.null(p$domain)) NA_character_ else p$domain, "")
  lab <- vapply(corpus, function(r) if (is.null(r$label)) NA_character_ else as.character(r$label), "")
  bias <- vapply(corpus, function(r) as.character(r$bias), "")
  doi <- vapply(corpus, function(r) as.character(r$paper_doi), "")
  fpl <- vapply(corpus, function(r) if (is.character(r$full_paper)) nchar(r$full_paper, type = "chars") else 0L, 0L)
  k <- ifelse(is.na(dom), "K2", ifelse(!dom %in% scored, "K3", ifelse(!lab %in% LABELS, "K4", "K1")))
  list(kind = k, domain = dom, label = lab, bias = bias, doi = doi, empty_text = fpl == 0)
}
tab <- function(x) { t <- table(x); as.list(setNames(as.integer(t), names(t))) }

population <- function(corpus, K, scored) {
  inc <- K$kind == "K1"
  per <- list()
  for (d in scored) { s <- inc & K$domain == d
    per[[d]] <- list(n = sum(s), papers = length(unique(K$doi[s])), labels = tab(factor(K$label[s], LABELS))) }
  ex <- function(kk) { s <- K$kind == kk; if (!any(s)) return(list()) ; tab(K$bias[s]) }
  list(records = length(corpus), papers = length(unique(K$doi)),
       kinds = list(K1_included = sum(K$kind == "K1"), K2_refused_by_domain_map = sum(K$kind == "K2"),
                    K3_mapped_outside_scored_set = sum(K$kind == "K3"), K4_invalid_label = sum(K$kind == "K4"),
                    K5_empty_full_text_within_K1 = sum(inc & K$empty_text)),
       included_papers = length(unique(K$doi[inc])), per_domain = per,
       K2_bias_strings = ex("K2"), K3_bias_strings = ex("K3"), K4_bias_strings = ex("K4"))
}

score_set <- function(corpus, preds, scored, three) {
  K <- kinds(corpus, preds, scored)
  pred <- vapply(preds, function(p) p$pred, "")
  # gold in the prediction file must equal the corpus (it is copied by the harness)
  gold_pred_file <- vapply(preds, function(p) if (is.null(p$gold)) NA_character_ else p$gold, "")
  rows <- list(); res <- list()
  for (d in scored) {
    s <- K$kind == "K1" & K$domain == d
    rows[[d]] <- list(gold = K$label[s], pred = pred[s])
    m <- binary_metrics(K$label[s], pred[s])
    ci <- wilson(m$tp + m$tn, m$n); m$accuracy_ci <- ci
    if (three) m <- c(m, three_way(K$label[s], pred[s]))
    res[[d]] <- m
  }
  bt <- bootstrap(rows, scored)
  for (d in scored) { res[[d]]$macroF1_ci <- bt[[d]]$macroF1_ci; res[[d]]$kappa_ci <- bt[[d]]$kappa_ci; res[[d]]$kappa_boot_na <- bt[[d]]$kappa_boot_na }
  avg <- mean(vapply(scored, function(d) res[[d]]$macroF1, 0))
  list(K = K, gold_matches_prediction_file = identical(unname(gold_pred_file), unname(K$label)),
       population = population(corpus, K, scored), perDomain = res, avgMacroF1 = avg, avgMacroF1_ci = bt$avg_ci)
}

# PREREG s0 transcription of RoBBR Table 8 (percent)
TABLE8 <- list(
  RobotReviewer = list(avg = 56.7, ci95 = 8.4, allocation = 75.0, detection = 39.1, performance = 43.8, sequence = 68.9),
  LogisticRegression = list(avg = 53.1, ci95 = 9.7, allocation = 71.9, detection = 50.4, performance = 51.8, sequence = 38.4),
  SVM = list(avg = 44.8, ci95 = 8.6, allocation = 45.9, detection = 55.2, performance = 41.9, sequence = 36.0),
  `GPT-4o` = list(avg = 65.6, ci95 = 8.5, allocation = 83.6, detection = 59.1, performance = 41.9, sequence = 77.8),
  `Claude-Sonnet-3.5` = list(avg = 67.5, ci95 = 8.4, allocation = 77.0, detection = 82.5, performance = 41.9, sequence = 68.8))
TABLE8_N <- list(allocation = 32, detection = 19, performance = 18, sequence = 30)

comparison <- function(h) {
  out <- list()
  for (mdl in c("RobotReviewer", "GPT-4o", "Claude-Sonnet-3.5")) {
    t8 <- TABLE8[[mdl]]; o <- list()
    for (d in RR_DOMS) o[[paste0("diff_", d)]] <- 100 * h$perDomain[[d]]$macroF1 - t8[[d]]
    o$diff_avg <- 100 * h$avgMacroF1 - t8$avg
    o$app_avg_inside_published_ci <- (100 * h$avgMacroF1 >= t8$avg - t8$ci95) && (100 * h$avgMacroF1 <= t8$avg + t8$ci95)
    o$published_avg_inside_app_ci <- (t8$avg >= 100 * h$avgMacroF1_ci[1]) && (t8$avg <= 100 * h$avgMacroF1_ci[2])
    o$domains_app_lower <- RR_DOMS[vapply(RR_DOMS, function(d) 100 * h$perDomain[[d]]$macroF1 < t8[[d]], TRUE)]
    o$domains_published_point_inside_app_ci <- RR_DOMS[vapply(RR_DOMS, function(d)
      t8[[d]] >= 100 * h$perDomain[[d]]$macroF1_ci[1] && t8[[d]] <= 100 * h$perDomain[[d]]$macroF1_ci[2], TRUE)]
    o$beats_wording_allowed <- !(o$app_avg_inside_published_ci || o$published_avg_inside_app_ci)
    out[[mdl]] <- o
  }
  out$n_match_table8 <- all(vapply(RR_DOMS, function(d) h$perDomain[[d]]$n == TABLE8_N[[d]], TRUE))
  out
}

d5_summary <- function(d5) {
  je <- d5$judge_enumeration; ob <- d5$observed_on_full_test_papers$verdict_counts; pr <- d5$controls$prefill_reachable
  srt <- function(x) sort(names(x))
  list(judge_verdicts = lapply(je, function(x) srt(x$verdict_counts)),
       prefill_reachable = lapply(pr, srt),
       observed_full_test = lapply(ob, function(x) x[order(names(x))]),
       papers = d5$observed_on_full_test_papers$papers,
       controls_ok = sum(vapply(d5$controls$selfchecks, function(s) isTRUE(s$ok), TRUE)),
       controls_total = length(d5$controls$selfchecks),
       d5_judge_distinct = length(je$D5$verdict_counts), d5_observed_distinct = length(ob$D5))
}

compute_all <- function(h2h_corpus, full_corpus, pH, pF, d5) {
  h <- score_set(h2h_corpus, pH, RR_DOMS, FALSE)
  f <- score_set(full_corpus, pF, ALL_DOMS, TRUE)
  doiH <- unique(h$K$doi); doiF <- unique(f$K$doi)
  keyH <- paste(h$K$doi, h$K$bias); keyF <- paste(f$K$doi, f$K$bias)
  strip <- function(s) { s$K <- NULL; s }
  list(h2h = strip(h), full = strip(f),
       overlap = list(h2h_papers_in_full = sum(doiH %in% doiF), h2h_records_in_full = sum(keyH %in% keyF)),
       comparison = comparison(h), d5 = d5_summary(d5))
}
