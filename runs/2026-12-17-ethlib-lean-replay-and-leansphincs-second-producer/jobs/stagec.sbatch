#!/bin/bash
#SBATCH -J lsp-stagec
#SBATCH -A f202600071inoviaverticecriativox
#SBATCH -p normal-x86
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -c 128
#SBATCH --exclusive
#SBATCH -t 02:00:00
#SBATCH -o /projects/F202600071INOVIAVERTICECRIATIVO/stage-c/logs/slurm-%j.out
# ERC-8373 lean_sphincs.v1, stage C: EthLib's Python bindings as the second producer. Scope register 2026-12-16.
set -uo pipefail
P=/projects/F202600071INOVIAVERTICECRIATIVO; S=$P/stage-c; PIN=c4474ed422d83b6b735ef802ee43960abe1b788f
R=$S/runs/$SLURM_JOB_ID; mkdir -p $R
export ELAN_HOME=$P/ethlib-replay/elan PATH=$P/ethlib-replay/elan/bin:$S/tools/uv-x86_64-unknown-linux-gnu:$PATH
export XDG_CACHE_HOME=$P/ethlib-replay/xdg-cache
# The same three fixes as the proof replay (runbook): Rocky 8's glibc 2.28 is too old for Lean's bundled clang and llvm-ar.
module purge >/dev/null 2>&1; module load Clang/18.1.8-GCCcore-13.3.0
T=$ELAN_HOME/toolchains/leanprover--lean4---v4.35.0
export LEAN_CC="$(command -v clang)" LEAN_AR="$(command -v llvm-ar)" LIBRARY_PATH="$T/lib:$T/lib/lean"
export CC="$(command -v clang)"     # the extension's C files (setuptools)
export UV_CACHE_DIR=$S/uv-cache UV_PYTHON_INSTALL_DIR=$S/uv-python UV_PYTHON=3.12 UV_OFFLINE=1
cd $S/EthLib
{ echo "job $SLURM_JOB_ID host $(hostname) start $(date -u +%FT%TZ)"; git rev-parse HEAD; echo "status lines: $(git status --short | wc -l)"
  lean --version; uv --version; echo "LEAN_CC=$LEAN_CC LEAN_AR=$LEAN_AR CC=$CC"; clang --version | head -1; nproc; } | tee $R/env.txt
test "$(git rev-parse HEAD)" = "$PIN" || { echo "HEAD is not the pin" | tee -a $R/env.txt; exit 2; }
step() { local n=$1; shift; echo "== $n start $(date -u +%FT%TZ)" >> $R/steps.txt; /usr/bin/time -v -o $R/$n.time "$@" > $R/$n.log 2>&1; local rc=$?; echo "== $n exit $rc $(date -u +%FT%TZ)" >> $R/steps.txt; return $rc; }
# Step 4: CI's suites job.
step lake-env lake env true || exit 1
step build-lib lake build --wfail EthLib || exit 1
step build-exports lake build --wfail Exports || exit 1
step uv-sync uv sync --frozen --extra test || exit 1
# Step 5: EthLib regenerates its own SPHINCS vectors; the checkout must stay clean.
ETHLIB_SLOW_VECTORS=1 step pytest-sphincs uv run --no-sync pytest bindings/python/tests/sphincs -v; echo "pytest exit $?" >> $R/steps.txt
git status --short > $R/status-after-pytest.txt; echo "status lines after pytest: $(wc -l < $R/status-after-pytest.txt)" >> $R/steps.txt
( cd tests/cryptography/sphincs && sha256sum -c SHA256SUMS ) > $R/sphincs-sha256sums.txt 2>&1; echo "sphincs SHA256SUMS exit $?" >> $R/steps.txt
# Step 6: our four request files through the second producer, compared with Forge's Rust outputs.
( cd $S/run && sha256sum -c SHA256SUMS-run ) > $R/inputs-check.txt 2>&1; echo "inputs check exit $?" >> $R/steps.txt
for p in "a out-a1" "b out-b1" "b2 out-b2v" "b3 out-b3"; do set -- $p
  uv run --no-sync python -I $S/run/lsp_producer.py $S/run/requests-stage-$1.txt > $R/py-$1.txt 2> $R/py-err-$1.txt; rc=$?
  cmp $R/py-$1.txt $S/run/$2.txt > $R/cmp-$1.txt 2>&1; c=$?
  echo "producer $1 exit $rc stderr_bytes $(wc -c < $R/py-err-$1.txt) cmp-vs-$2 $c" >> $R/steps.txt
done
# Step 7: one wrong expectation must fail with the known line.
sed 's/^\(verify-expect role-A0-genesis-possession .*\) true$/\1 false/' $S/run/requests-stage-b2.txt > $R/requests-b2-neg.txt
diff $S/run/requests-stage-b2.txt $R/requests-b2-neg.txt > $R/neg.diff
uv run --no-sync python -I $S/run/lsp_producer.py $R/requests-b2-neg.txt > $R/py-neg.txt 2> $R/py-err-neg.txt
echo "negative exit $? (want 1); diff lines $(grep -c '^[<>]' $R/neg.diff) (want 2)" >> $R/steps.txt
echo "end $(date -u +%FT%TZ)" >> $R/steps.txt
cd $R && sha256sum $(ls | grep -v SHA256SUMS) > SHA256SUMS
cat $R/steps.txt
