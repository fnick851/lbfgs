#!/bin/sh
# Usage: install-edsurvey.sh
# Installs the system libraries that the dependencies of EdSurvey need
# (cmake for nloptr, libxml2 for xml2), and then EdSurvey.
set -eu
if command -v dnf > /dev/null; then
  dnf install -y cmake libxml2-devel libcurl-devel openssl-devel
  dnf install -y NLopt-devel || true
else
  apt-get update
  apt-get install -y cmake libxml2-dev libcurl4-openssl-dev libssl-dev
  apt-get install -y libnlopt-dev || true
fi
Rscript "$(dirname "$0")/install-edsurvey.R"
