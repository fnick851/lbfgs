# Installs EdSurvey, which 2 test files of Dire need. pak also installs the
# system libraries that the dependencies of EdSurvey need.
options(repos = "https://cloud.r-project.org", Ncpus = 4)
tryCatch({
  if (!requireNamespace("pak", quietly = TRUE)) install.packages("pak")
  pak::pkg_install("EdSurvey")
}, error = function(e) message("pak did not install EdSurvey: ", conditionMessage(e)))
if (!requireNamespace("EdSurvey", quietly = TRUE)) install.packages("EdSurvey")
library(EdSurvey)
for (p in c("EdSurvey", "NAEPprimer", "Dire")) cat(p, as.character(packageVersion(p)), "\n")
