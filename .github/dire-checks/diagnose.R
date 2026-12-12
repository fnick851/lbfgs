# Usage: Rscript diagnose.R <tests/testthat dir> <output prefix>
#    or: R -d valgrind --vanilla -f diagnose.R --args <tests/testthat dir> <output prefix>
# Runs the tests of the installed Dire in the same way as tests/testthat.R and
# records, for each numeric expect_equal(), the difference and the tolerance.
# Writes <output prefix>.csv and <output prefix>.rds.
args <- commandArgs(trailingOnly = TRUE)
testdir <- args[1]
prefix <- args[2]
suppressPackageStartupMessages({
  library(testthat)
  library(Dire)
})
Sys.setenv(NOT_CRAN = "")
options(width = 220)
num <- function(x) format(x, digits = 17)

cat("== Machine\n")
cat("R:                       ", R.version.string, "\n")
cat("platform:                ", R.version$platform, "\n")
cat("Dire:                    ", as.character(packageVersion("Dire")), "\n")
cat("lbfgs:                   ", as.character(packageVersion("lbfgs")), "\n")
cat("testthat:                ", as.character(packageVersion("testthat")), "\n")
cat("capabilities long.double:", capabilities("long.double"), "\n")
cat("sizeof.longdouble:       ", .Machine$sizeof.longdouble, "\n")
cat("longdouble.digits:       ", .Machine$longdouble.digits, "\n")
cat("longdouble.eps:          ", num(.Machine$longdouble.eps), "\n")
cat("double.eps:              ", num(.Machine$double.eps), "\n")
# sum() adds in long double. With a 64-bit mantissa the result is 2^-60.
# With a 53-bit mantissa the result is 0.
cat("sum(c(1, 2^-60, -1)):    ", num(sum(c(1, 2^-60, -1))), "\n")
cat("2^-60:                   ", num(2^-60), "\n")

# the measure that all.equal() compares with the tolerance
metric <- function(a, b) {
  a <- as.vector(a)
  b <- as.vector(b)
  if (length(a) != length(b)) return(NA_real_)
  keep <- !is.na(a) & !is.na(b) & a != b
  if (!any(keep)) return(0)
  sum(abs(a[keep] - b[keep])) / sum(abs(a[keep]))
}

# the tolerance that testthat takes from the arguments after `expected`:
# an argument whose name starts "tolerance" (for example tol), or the first
# argument without a name
tolerance_of <- function(dots) {
  nm <- names(dots)
  if (is.null(nm)) nm <- rep("", length(dots))
  named <- which(nm != "" & startsWith("tolerance", nm))
  if (length(named) > 0) return(dots[[named[1]]])
  unnamed <- which(nm == "")
  if (length(unnamed) > 0) return(dots[[unnamed[1]]])
  sqrt(.Machine$double.eps)
}

rec <- new.env()
rec$rows <- list()

# Found before testthat's function, because the test environment looks in the
# global environment before the attached packages.
expect_equal <- function(object, expected, ...) {
  dots <- list(...)
  call <- sys.call()
  where <- tryCatch({
    sr <- attr(call, "srcref")
    paste0(basename(utils::getSrcFilename(sr)), ":", sr[1])
  }, error = function(e) NA_character_)
  if (length(where) != 1) where <- NA_character_
  row <- list(where = where,
              label = paste(deparse(call[[2]]), collapse = " "),
              tolerance = tolerance_of(dots),
              metric = NA_real_, all_equal = NA_character_, testthat = NA)
  if (is.numeric(object) && is.numeric(expected)) {
    row$metric <- tryCatch(metric(object, expected), error = function(e) NA_real_)
    ae <- tryCatch(all.equal(object, expected, tolerance = 0), error = function(e) conditionMessage(e))
    row$all_equal <- if (isTRUE(ae)) "TRUE" else paste(ae, collapse = " | ")
    row$testthat <- tryCatch(testthat::compare(object, expected, ...)$equal, error = function(e) NA)
    row$object <- object
    row$expected <- expected
  }
  rec$rows[[length(rec$rows) + 1L]] <- row
  testthat::expect_equal(object, expected, ...)
}

cat("\n== Tests\n")
res <- test_dir(testdir, package = "Dire", load_package = "installed",
                reporter = "check", stop_on_failure = FALSE, stop_on_warning = FALSE)

cat("\n== Result for each test\n")
df <- as.data.frame(res)
print(df[, c("file", "test", "nb", "passed", "failed", "skipped", "error", "warning")], row.names = FALSE)
cat("totals: FAIL", sum(df$failed), "| ERROR", sum(df$error), "| WARN", sum(df$warning),
    "| SKIP", sum(df$skipped), "| PASS", sum(df$passed), "\n")

cat("\n== Warnings\n")
for (t in res) {
  for (r in t$results) {
    if (inherits(r, "expectation_warning")) {
      cat(t$file, "|", t$test, "|", substr(gsub("\\s+", " ", conditionMessage(r)), 1, 300), "\n")
    }
  }
}

cat("\n== Numeric comparisons, largest ratio of difference to tolerance first\n")
cat("difference: the measure that all.equal() compares with the tolerance. result: the decision of testthat.\n")
rows <- Filter(function(r) !is.na(r$metric), rec$rows)
if (length(rows) == 0) {
  cat("no numeric comparison ran\n")
  quit(status = 0)
}
tab <- do.call(rbind, lapply(rows, function(r) {
  data.frame(where = r$where, label = substr(r$label, 1, 70), tolerance = r$tolerance,
             difference = r$metric, ratio = r$metric / r$tolerance,
             result = if (is.na(r$testthat)) "NA" else if (r$testthat) "pass" else "FAIL",
             stringsAsFactors = FALSE)
}))
tab <- tab[order(-tab$ratio), ]
print(format(tab, digits = 4), row.names = FALSE)
cat("comparisons recorded:", length(rec$rows), " numeric:", nrow(tab), "\n")
write.csv(tab, paste0(prefix, ".csv"), row.names = FALSE)
saveRDS(list(tab = tab, rows = rec$rows, results = df), paste0(prefix, ".rds"))

cat("\n== The 2 comparisons of the mml1 standard errors, with other tolerances\n")
eps <- .Machine$double.eps
candidates <- c("sqrt(eps)*20 (current)" = sqrt(eps) * 20,
                "sqrt(eps)*200" = sqrt(eps) * 200,
                "4e-06" = 4e-06,
                "5e-06" = 5e-06,
                "1e-05" = 1e-05,
                "sqrt(eps)*2000" = sqrt(eps) * 2000,
                "eps^0.25 (proposed)" = eps^0.25)
targets <- Filter(function(r) grepl("^mml1(Robust|Cluster)\\$coef\\[, \"StdErr\"\\]$", r$label), rows)
for (r in targets) {
  cat("\n", r$where, " ", r$label, "\n", sep = "")
  cat("  actual:     ", num(as.vector(r$object)), "\n")
  cat("  expected:   ", num(as.vector(r$expected)), "\n")
  cat("  difference: ", format(as.vector(r$object) - as.vector(r$expected), digits = 6), "\n")
  cat("  relative:   ", format((as.vector(r$object) - as.vector(r$expected)) / as.vector(r$expected), digits = 6), "\n")
  cat("  all.equal(tolerance = 0):", r$all_equal, "\n")
  cat("  measure that expect_equal() compares with the tolerance:", num(r$metric), "\n")
  for (i in seq_along(candidates)) {
    tol <- candidates[[i]]
    second <- testthat::compare(r$object, r$expected, tolerance = tol)$equal
    base <- isTRUE(all.equal(r$object, r$expected, tolerance = tol))
    third <- tryCatch(length(waldo::compare(r$object, r$expected, tolerance = tol)) == 0,
                      error = function(e) NA)
    cat(sprintf("  tolerance %-24s %.3e   expect_equal: %-5s all.equal: %-5s testthat 3rd edition: %s\n",
                names(candidates)[i], tol, if (second) "pass" else "FAIL",
                if (base) "pass" else "FAIL", if (isTRUE(third)) "pass" else if (is.na(third)) "NA" else "FAIL"))
  }
}
cat("\ntargets found:", length(targets), "\n")
