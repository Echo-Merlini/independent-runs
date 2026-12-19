#!/bin/bash
#SBATCH -J lsp-stagec2
#SBATCH -A f202600071inoviaverticecriativox
#SBATCH -p normal-x86
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -c 8
#SBATCH -t 00:20:00
#SBATCH -o /projects/F202600071INOVIAVERTICECRIATIVO/stage-c/logs/slurm-%j.out
# ERC-8373 lean_sphincs.v1, stage C2: the same 45 verify checks as Forge's stage B4 (three message-derivation mutants),
# through EthLib's Python bindings, in the environment stage C built. No rebuild. Scope register 2026-12-17.
set -uo pipefail
P=/projects/F202600071INOVIAVERTICECRIATIVO; S=$P/stage-c; PIN=c4474ed422d83b6b735ef802ee43960abe1b788f
R=$S/runs/c2-$SLURM_JOB_ID; mkdir -p $R
export PATH=$S/tools/uv-x86_64-unknown-linux-gnu:$PATH UV_CACHE_DIR=$S/uv-cache UV_PYTHON_INSTALL_DIR=$S/uv-python UV_PYTHON=3.12 UV_OFFLINE=1
cd $S/EthLib
{ echo "job $SLURM_JOB_ID host $(hostname) start $(date -u +%FT%TZ)"; git rev-parse HEAD; echo "status lines: $(git status --short | wc -l)"; } | tee $R/env.txt
test "$(git rev-parse HEAD)" = "$PIN" || { echo "HEAD is not the pin" | tee -a $R/env.txt; exit 2; }
( cd $S/run && sha256sum -c SHA256SUMS-c2 ) > $R/inputs-check.txt 2>&1; echo "inputs check exit $?" | tee -a $R/steps.txt
uv run --no-sync python -I $S/run/lsp_producer.py $S/run/requests-stage-b4.txt > $R/py-b4.txt 2> $R/py-err-b4.txt
echo "producer b4 exit $? stderr_bytes $(wc -c < $R/py-err-b4.txt) last: $(tail -1 $R/py-b4.txt)" | tee -a $R/steps.txt
sed '0,/ false$/s// true/' $S/run/requests-stage-b4.txt > $R/requests-b4-neg.txt
diff $S/run/requests-stage-b4.txt $R/requests-b4-neg.txt > $R/neg.diff
uv run --no-sync python -I $S/run/lsp_producer.py $R/requests-b4-neg.txt > $R/py-neg.txt 2> $R/py-err-neg.txt
echo "negative exit $? (want 1); diff lines $(grep -c '^[<>]' $R/neg.diff) (want 2)" | tee -a $R/steps.txt
echo "status lines after: $(git status --short | wc -l)" | tee -a $R/steps.txt
cd $R && sha256sum $(ls | grep -v SHA256SUMS) > SHA256SUMS
