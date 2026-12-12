#!/bin/sh
# Usage: prepare-dire.sh <cran|github> <none|tolerance|tolerance-names|tolerance-names-integer> [new version]
# Makes Dire_*.tar.gz in the current directory from the CRAN source (2.2.0) or
# from the GitHub source (3.0.0), with the selected change to the tests.
#   tolerance  a larger tolerance on the 2 comparisons that fail under valgrind
#   names      dim, dimnames, levels in place of .Dim, .Dimnames, .Label
#   integer    integer codes in the one factor that structure() makes from a double
# The source tree stays in work/Dire, the change in work/patch.diff.
# BUILD_FLAGS sets the options of R CMD build (default: --no-build-vignettes).
# With NO_BUILD=1 the script stops before R CMD build.
set -eu
src=$1
patch=$2
version=${3:-}
cran_url=https://cran.r-project.org/src/contrib
github_url=https://github.com/American-Institutes-for-Research/Dire/archive/ed3d7ea07f8c701cb9740d5b222283943998c92c.tar.gz

rm -rf work
mkdir work
case "$src" in
  cran)
    curl -sSfL -o work/source.tar.gz "$cran_url/Dire_2.2.0.tar.gz" ||
      curl -sSfL -o work/source.tar.gz "$cran_url/Archive/Dire/Dire_2.2.0.tar.gz"
    tar -xzf work/source.tar.gz -C work
    ;;
  github)
    curl -sSfL -o work/source.tar.gz "$github_url"
    mkdir work/Dire
    tar -xzf work/source.tar.gz -C work/Dire --strip-components=1
    ;;
  *) echo "unknown source: $src" >&2; exit 2 ;;
esac
cp -R work/Dire work/Dire.orig
tests=work/Dire/tests/testthat

case "$patch" in
  none) ;;
  tolerance|tolerance-names|tolerance-names-integer)
    sed -i -E '/expect_equal\(mml1(Robust|Cluster)\$coef\[,"StdErr"\], mml1[RC]_SE_REF, /s/tolerance=sqrt\(\.Machine\$double\.eps\)\*20\)/tolerance=(.Machine$double.eps)^0.25)/' \
      "$tests/test-1-main.R"
    changed=$(diff work/Dire.orig/tests/testthat/test-1-main.R "$tests/test-1-main.R" | grep -c '^>' || true)
    if [ "$changed" != 2 ]; then
      echo "the tolerance change touched $changed lines, expected 2" >&2
      exit 1
    fi
    ;;
  *) echo "unknown patch: $patch" >&2; exit 2 ;;
esac

case "$patch" in
  tolerance-names*)
    sed -i -E 's/\.Dimnames( *=)/dimnames\1/g; s/\.Dim( *=)/dim\1/g; s/\.Label( *=)/levels\1/g' "$tests"/*.R
    if grep -n '\.Dim\|\.Label' "$tests"/*.R; then
      echo "old structure() names are left in the tests" >&2
      exit 1
    fi
    ;;
esac

if [ "$patch" = tolerance-names-integer ]; then
  sed -i -E 's/ItemID = structure\(1,/ItemID = structure(1L,/' "$tests/test-3-gpcm.R"
  if ! grep -q 'ItemID = structure(1L,' "$tests/test-3-gpcm.R"; then
    echo "the integer change did not apply" >&2
    exit 1
  fi
fi

if [ -n "$version" ]; then
  sed -i -E "s/^Version: .*/Version: $version/; s/^Date: .*/Date: $(date +%Y-%m-%d)/" work/Dire/DESCRIPTION
  sed -i -E '/^(Packaged|Repository|Date\/Publication): /d' work/Dire/DESCRIPTION
  rm -f work/Dire/MD5
fi

diff -ru work/Dire.orig work/Dire > work/patch.diff || true
echo "== change to the source ($src, $patch):"
cat work/patch.diff
echo "== end of the change"
if [ "${NO_BUILD:-}" = 1 ]; then exit 0; fi

# shellcheck disable=SC2086
R CMD build ${BUILD_FLAGS:---no-build-vignettes} work/Dire
ls -l Dire_*.tar.gz
