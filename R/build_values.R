# Build step (run once; validate.R is the check):
#   Rscript --no-environ R/build_values.R           -> runs the Node harness into results/, writes expected/paper_values.json
#   Rscript --no-environ R/build_values.R --gate    -> copies results/gate_counts.json into the gate block
source("R/common.R")
check_versions()
source("R/analysis.R")
args <- commandArgs(TRUE)
dir.create("expected", showWarnings = FALSE)
if ("--gate" %in% args) {
  v <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)
  v$gate <- fromJSON("results/gate_counts.json", simplifyVector = FALSE)
  writeLines(toJSON(v, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null", null = "null"), "expected/paper_values.json")
  cat("gate block written\n"); quit(status = 0)
}
R <- list()
for (variant in c("original", "fixed")) {
  out <- file.path("results", variant); dir.create(out, recursive = TRUE, showWarnings = FALSE)
  rc <- system2("node", c("harness/predict.cjs", out, "--app", file.path("app", variant)))
  if (rc != 0) stop("node harness failed")
  rd <- function(f) fromJSON(file.path(out, f), simplifyVector = FALSE)
  R[[variant]] <- compute_all(read_corpus("corpus/Main_task_Cochrane_test_RobotReviewer_subset.json.gz"),
                   read_corpus("corpus/Main_task_Cochrane_test.json.gz"),
                   rd("predictions_h2h.json"), rd("predictions_full.json"), rd("d5_check.json"))
}
src <- read.table("SOURCE_SHA256", col.names = c("sha256", "path"), colClasses = "character")
v <- c(list(inputs = list(allmeta_commit = "72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1",
                          robbr_hf_commit = "690b5351baae2afb90a0911b496ca902108352c6",
                          fix_branch = "f1000/p39-rob",
                          files = setNames(as.list(src$sha256), src$path),
                          note = "Table 8 values: RoBBR paper arXiv:2411.18831v2; percentages")),
       R)
writeLines(toJSON(v, auto_unbox = TRUE, pretty = TRUE, digits = NA, na = "null", null = "null"), "expected/paper_values.json")
cat("expected/paper_values.json written\n")
