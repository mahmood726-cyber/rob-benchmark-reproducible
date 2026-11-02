# Tables for the paper, written from expected/paper_values.json (no new numbers are computed here).
#   Rscript --no-environ R/make_tables.R
source("R/common.R")
check_versions()
source("R/analysis.R")
v <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)
f1 <- function(x) sprintf("%.1f", 100 * x); f3 <- function(x) if (is.null(x)) "NA" else sprintf("%.3f", x)
ci <- function(x, pct = TRUE) if (pct) sprintf("%.1f to %.1f", 100 * x[[1]], 100 * x[[2]]) else sprintf("%.3f to %.3f", x[[1]], x[[2]])
for (variant in c("original", "fixed")) {
  h <- v[[variant]]$h2h; rows <- list()
  for (d in RR_DOMS) { m <- h$perDomain[[d]]
    rows[[d]] <- data.frame(domain = d, n = m$n, tp = m$tp, fp = m$fp, tn = m$tn, fn = m$fn,
      app_macroF1 = f1(m$macroF1), app_macroF1_95ci = ci(m$macroF1_ci), app_kappa = f3(m$kappa), app_kappa_95ci = ci(m$kappa_ci, FALSE),
      kappa_boot_undefined = m$kappa_boot_na, app_accuracy = f1(m$accuracy), app_accuracy_wilson = ci(m$accuracy_ci),
      RobotReviewer = TABLE8$RobotReviewer[[d]], GPT4o = TABLE8$`GPT-4o`[[d]], Sonnet35 = TABLE8$`Claude-Sonnet-3.5`[[d]],
      app_minus_RobotReviewer = sprintf("%.1f", 100 * m$macroF1 - TABLE8$RobotReviewer[[d]])) }
  rows$avg <- data.frame(domain = "average", n = sum(sapply(RR_DOMS, function(d) h$perDomain[[d]]$n)), tp = NA, fp = NA, tn = NA, fn = NA,
    app_macroF1 = f1(h$avgMacroF1), app_macroF1_95ci = ci(h$avgMacroF1_ci), app_kappa = "", app_kappa_95ci = "", kappa_boot_undefined = NA,
    app_accuracy = "", app_accuracy_wilson = "", RobotReviewer = TABLE8$RobotReviewer$avg, GPT4o = TABLE8$`GPT-4o`$avg,
    Sonnet35 = TABLE8$`Claude-Sonnet-3.5`$avg, app_minus_RobotReviewer = sprintf("%.1f", 100 * h$avgMacroF1 - TABLE8$RobotReviewer$avg))
  write.csv(do.call(rbind, rows), file.path("results", variant, "table1_head_to_head.csv"), row.names = FALSE)
  fu <- v[[variant]]$full; rows <- list()
  for (d in ALL_DOMS) { m <- fu$perDomain[[d]]
    rows[[d]] <- data.frame(domain = d, n = m$n, gold_low = m$tp + m$fn, macroF1 = f1(m$macroF1), macroF1_95ci = ci(m$macroF1_ci),
      kappa = f3(m$kappa), kappa_95ci = ci(m$kappa_ci, FALSE), accuracy = f1(m$accuracy), accuracy_wilson = ci(m$accuracy_ci),
      sensitivity_low = f1(m$sensitivity_low), specificity_low = f1(m$specificity_low), acc3way = f1(m$acc3way), kappa3way = f3(m$kappa3way)) }
  rows$avg <- data.frame(domain = "average", n = sum(sapply(ALL_DOMS, function(d) fu$perDomain[[d]]$n)), gold_low = NA,
    macroF1 = f1(fu$avgMacroF1), macroF1_95ci = ci(fu$avgMacroF1_ci), kappa = "", kappa_95ci = "", accuracy = "", accuracy_wilson = "",
    sensitivity_low = "", specificity_low = "", acc3way = "", kappa3way = "")
  write.csv(do.call(rbind, rows), file.path("results", variant, "table2_full_test.csv"), row.names = FALSE)
}
cat("tables written\n")
