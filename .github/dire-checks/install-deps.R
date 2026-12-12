# Installs lbfgs and the packages that Dire 2.2.0 and Dire 3.0.0 need for
# their code and tests, all from CRAN.
options(repos = "https://cloud.r-project.org", Ncpus = 4)
pkgs <- c("lbfgs", "haven", "foreach", "iterators", "Rcpp", "RcppArmadillo",
          "testthat", "waldo", "withr", "doParallel",
          "data.table", "tidyr", "dplyr", "cli", "lifecycle", "mvnfast")
install.packages(pkgs)
missing <- pkgs[!vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing) > 0) stop("not installed: ", paste(missing, collapse = ", "))
for (p in pkgs) cat(p, as.character(packageVersion(p)), "\n")
