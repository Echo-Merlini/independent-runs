#!/bin/bash
#SBATCH -J ethlib-replay-local
#SBATCH -A f202600071inoviaverticecriativox
#SBATCH -p normal-x86
#SBATCH -N 1
#SBATCH --exclusive
#SBATCH -t 04:00:00
#SBATCH -o /projects/F202600071INOVIAVERTICECRIATIVO/ethlib-replay/logs/replay-local-%j.out
# EthLib c4474ed4: one complete pass, clean EthLib build plus leanchecker replay of every module (EthLib's replay.yml,
# scripts/replay.sh unchanged), run from the node's own memory instead of /projects. Scope register 2026-12-17.
# Why: in job 2356739 every module ran past replay.sh's 300 s budget. Diagnostic 2357431: EthLib.Base.Base64 replays in
# 31.7 s with its 8.1 GB of imported oleans read from /projects (Lustre), 3.1 s from node-local copies; 32 at once on
# Lustre exceed 300 s. So the toolchain and the checkout are copied to /tmp (RAM-backed: TmpDisk=0, 242 GB) first.
# Same three Rocky 8 fixes as replay.sbatch (glibc 2.28): LEAN_CC, LIBRARY_PATH, LEAN_AR. Nothing on /projects is modified.
set -euo pipefail
B=/projects/F202600071INOVIAVERTICECRIATIVO/ethlib-replay
W=/tmp/ethlib-$SLURM_JOB_ID
R=$B/runs/$SLURM_JOB_ID; mkdir -p $R
# Keep the clean build with the run (oleans, native objects, traces) for the archive, then free node memory.
trap '[ -d $W/EthLib/.lake/build ] && rsync -a $W/EthLib/.lake/build/ $R/lake-build/; rm -rf $W' EXIT
log() { echo "$(date -u +%FT%TZ) $*" | tee -a $R/steps.txt; }
log "job $SLURM_JOB_ID host $(hostname)"; df -h /tmp | tee -a $R/steps.txt; free -g | head -2 | tee -a $R/steps.txt
avail=$(df -BG --output=avail /tmp | tail -1 | tr -dc 0-9); [ "$avail" -ge 80 ] || { log "only ${avail}G free in /tmp, stopping"; exit 3; }
# 1. Stage to node memory. The toolchain whole; the checkout without EthLib's own .lake/build (rebuilt clean here).
mkdir -p $W
/usr/bin/time -v -o $R/stage.time bash -c "cp -a $B/elan $W/elan && rsync -a --exclude=/.lake/build $B/EthLib/ $W/EthLib/"
log "staged $(du -sh $W | cut -f1)"
export ELAN_HOME=$W/elan XDG_CACHE_HOME=$W/xdg-cache PATH="$W/elan/bin:$PATH"
module purge >/dev/null 2>&1; module load Clang/18.1.8-GCCcore-13.3.0
T=$ELAN_HOME/toolchains/leanprover--lean4---v4.35.0
export LEAN_CC="$(command -v clang)" LEAN_AR="$(command -v llvm-ar)" LIBRARY_PATH="$T/lib:$T/lib/lean"
cd $W/EthLib
{ git rev-parse HEAD; echo "status lines: $(git status --short | wc -l)"; lean --version; lake --version; echo "LEAN_CC=$LEAN_CC LEAN_AR=$LEAN_AR LIBRARY_PATH=$LIBRARY_PATH"; clang --version | head -1; nproc; } | tee $R/env.txt
test "$(git rev-parse HEAD)" = c4474ed422d83b6b735ef802ee43960abe1b788f
echo "84cfc7ad2facf55db54335e6194783dc3920b10ebd317f7bdb56232508a3dcab  scripts/replay.sh" | sha256sum -c - | tee -a $R/env.txt
test ! -e .lake/build
# 2. Clean build, as CI.
set +e
/usr/bin/time -v -o $R/build.time lake build --wfail > $R/build.log 2>&1; bs=$?
log "build exit $bs"
# 3. Replay, CI's script, 32 at a time, 300 s budget per module.
# Guard (careful mode): the 32 modules that all timed out from Lustre in 2357431, now from memory, 120 s cap each.
# If any of them still runs out, the full replay is skipped instead of burning the wall clock.
gs=skipped
if [ $bs -eq 0 ]; then
  find EthLib -name '*.lean' | sed 's/\.lean$//; s#/#.#g' | sort | head -32 > $R/guard32.txt
  gstart=$(date +%s)
  LEAN_NUM_THREADS=1 lake env xargs -P 32 -n 1 bash -c 's=$(date +%s); timeout 120 leanchecker "$1" >/dev/null 2>&1; echo "$1 exit $? $(( $(date +%s)-s )) s"' _ < $R/guard32.txt > $R/guard32-times.txt 2>&1
  gs=$(( 32 - $(grep -c ' exit 0 ' $R/guard32-times.txt) ))  # an empty or short file counts as failures
  log "guard32 done in $(( $(date +%s)-gstart )) s; not exit 0: $gs"
fi
rs=skipped
if [ $bs -eq 0 ] && [ "$gs" = 0 ]; then
  REPLAY_JOBS=32 /usr/bin/time -v -o $R/replay.time bash scripts/replay.sh > $R/replay.log 2>&1; rs=$?
fi
log "replay exit $rs"
log "EthLib oleans: $(find .lake/build/lib/lean/EthLib -name '*.olean' | wc -l)"
log "replayed: $(grep -c ' replayed in ' $R/replay.log) over budget: $(grep -c 'did not replay within' $R/replay.log) failed: $(grep -c 'failed to replay' $R/replay.log)"
git status --short > $R/status-after.txt; log "status lines after: $(wc -l < $R/status-after.txt)"
(cd $R && sha256sum $(ls | grep -v SHA256SUMS) > SHA256SUMS)
[ $bs -eq 0 ] && [ "$rs" = 0 ]
