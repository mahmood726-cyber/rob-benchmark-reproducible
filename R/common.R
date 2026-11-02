# Shared settings and metric functions (base R + jsonlite only). Version checks fail closed.
.libPaths(c(normalizePath(file.path("..", "Rlib"), mustWork = FALSE), .libPaths()))
if (nzchar(Sys.getenv("P39_RLIB"))) .libPaths(c(Sys.getenv("P39_RLIB"), .libPaths()))
PINS <- c(R = "4.6.0", jsonlite = "2.0.0")
NODE_MAJOR <- "v24"
check_versions <- function() {
  got <- c(R = paste(R.version$major, R.version$minor, sep = "."),
           jsonlite = tryCatch(as.character(packageVersion("jsonlite")), error = function(e) "MISSING"))
  bad <- names(PINS)[got[names(PINS)] != PINS]
  nv <- tryCatch(system2("node", "--version", stdout = TRUE), error = function(e) "MISSING")
  if (!startsWith(nv[1], NODE_MAJOR)) bad <- c(bad, "node")
  if (length(bad)) { cat("VERSION CHECK FAILED:", paste(bad, collapse = ", "), "| R", got["R"], "jsonlite", got["jsonlite"], "node", nv[1], "\n"); quit(status = 3) }
  suppressPackageStartupMessages(library(jsonlite))
  invisible(c(got, node = nv[1]))
}

SEED <- 20261102L
B <- 2000L
RR_DOMS <- c("allocation", "detection", "performance", "sequence")
ALL_DOMS <- c("sequence", "allocation", "performance", "detection", "attrition", "reporting")
LABELS <- c("low", "high", "unclear")

read_corpus <- function(f) {
  con <- gzfile(f, "rb"); on.exit(close(con))
  txt <- rawToChar(readBin(con, "raw", n = 2e8))
  x <- fromJSON(txt, simplifyVector = FALSE)
  if (!is.null(names(x))) x <- unname(x)
  x
}
sha256 <- function(f) {
  # base R has no sha256: use certutil (Windows) or sha256sum
  if (.Platform$OS.type == "windows") {
    out <- system2("certutil", c("-hashfile", shQuote(normalizePath(f)), "SHA256"), stdout = TRUE)
    tolower(gsub(" ", "", out[2]))
  } else strsplit(system2("sha256sum", shQuote(f), stdout = TRUE), " ")[[1]][1]
}

# --- binary metrics (positive class = low); 0/0 -> 0 as in the app --------
dv <- function(a, b) if (a + b == 0) 0 else a / (a + b)
f1 <- function(p, r) if (p + r == 0) 0 else 2 * p * r / (p + r)
binary_metrics <- function(gold, pred) {
  g <- gold == "low"; p <- pred == "low"
  tp <- sum(g & p); fp <- sum(!g & p); tn <- sum(!g & !p); fn <- sum(g & !p); n <- length(g)
  precLow <- dv(tp, fp); recLow <- dv(tp, fn); precNon <- dv(tn, fn); recNon <- dv(tn, fp)
  f1Low <- f1(precLow, recLow); f1Non <- f1(precNon, recNon)
  acc <- (tp + tn) / n; pg <- (tp + fn) / n; pp <- (tp + fp) / n; pe <- pg * pp + (1 - pg) * (1 - pp)
  list(n = n, tp = tp, fp = fp, tn = tn, fn = fn, accuracy = acc, sensitivity_low = recLow, specificity_low = recNon,
       precision_low = precLow, precision_nonlow = precNon, f1_low = f1Low, f1_nonlow = f1Non,
       macroF1 = (f1Low + f1Non) / 2, kappa = if (pe == 1) NA_real_ else (acc - pe) / (1 - pe))
}
three_way <- function(gold, pred) {
  m <- function(x) ifelse(x == "unclear", "some", x); cls <- c("low", "some", "high")
  cm <- table(factor(m(gold), cls), factor(m(pred), cls)); n <- sum(cm)
  po <- sum(diag(cm)) / n; pe <- 0
  for (i in 1:3) pe <- pe + (sum(cm[i, ]) / n) * (sum(cm[, i]) / n)
  list(acc3way = po, kappa3way = if (pe == 1) NA_real_ else (po - pe) / (1 - pe))
}
wilson <- function(x, n, z = qnorm(0.975)) {
  p <- x / n; den <- 1 + z^2 / n; c0 <- (p + z^2 / (2 * n)) / den; h <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / den
  c(c0 - h, c0 + h)
}
# Stratified percentile bootstrap. One set.seed per corpus set; domains in the given order; for each domain all B
# index vectors are drawn in turn (sample.int(n, n, replace = TRUE)); Average_b = mean over domains of MacroF1_b.
bootstrap <- function(rows_by_dom, doms) {
  set.seed(SEED, kind = "Mersenne-Twister", normal.kind = "Inversion", sample.kind = "Rejection")
  mf <- matrix(NA_real_, B, length(doms), dimnames = list(NULL, doms)); kp <- mf
  for (d in doms) {
    g <- rows_by_dom[[d]]$gold; p <- rows_by_dom[[d]]$pred; n <- length(g)
    for (b in seq_len(B)) { ix <- sample.int(n, n, replace = TRUE); m <- binary_metrics(g[ix], p[ix]); mf[b, d] <- m$macroF1; kp[b, d] <- m$kappa }
  }
  q <- function(v) unname(quantile(v[!is.na(v)], c(0.025, 0.975), type = 7))
  out <- list()
  for (d in doms) out[[d]] <- list(macroF1_ci = q(mf[, d]), kappa_ci = q(kp[, d]), kappa_boot_na = sum(is.na(kp[, d])))
  out$avg_ci <- q(rowMeans(mf))
  out
}
# JavaScript Number.prototype.toFixed: round half up on the exact decimal expansion of the double
js_tofixed <- function(v, f) {
  s <- sprintf("%.40f", abs(v)); parts <- strsplit(s, ".", fixed = TRUE)[[1]]
  keep <- as.numeric(paste0(parts[1], substr(parts[2], 1, f))); nxt <- as.integer(substr(parts[2], f + 1, f + 1))
  if (nxt >= 5) keep <- keep + 1
  sign(v) * keep / 10^f
}
near <- function(a, r, tol = 1e-9) {
  if (is.null(a) || is.null(r)) return(FALSE)
  if (is.logical(r) || is.character(r)) return(identical(a, r))
  if (length(a) != length(r)) return(FALSE)
  if (all(is.na(a) & is.na(r))) return(TRUE)
  if (any(is.na(a)) || any(is.na(r))) return(FALSE)
  all(abs(a - r) <= tol * pmax(1, abs(r)))
}
roundtrip <- function(x) fromJSON(toJSON(x, auto_unbox = TRUE, digits = NA, na = "null", null = "null"), simplifyVector = FALSE)
flatten <- function(x, prefix = "") {
  out <- list()
  for (nm in names(x)) {
    key <- if (nzchar(prefix)) paste0(prefix, ".", nm) else nm; v <- x[[nm]]
    if (is.list(v) && !is.null(names(v))) out <- c(out, flatten(v, key))
    else if (is.list(v)) { for (i in seq_along(v)) { vi <- v[[i]]; k2 <- paste0(key, "[", i, "]")
        if (is.list(vi) && !is.null(names(vi))) out <- c(out, flatten(vi, k2)) else out[[k2]] <- unlist(vi) } }
    else out[[key]] <- v
  }
  out
}
