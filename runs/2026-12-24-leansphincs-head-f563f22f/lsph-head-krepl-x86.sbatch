#!/bin/bash
#SBATCH -J lsph-head-krepl
#SBATCH -A f202600071inoviaverticecriativox
#SBATCH -p dev-x86
#SBATCH -N 1
#SBATCH --exclusive
#SBATCH -t 02:00:00
#SBATCH -o /projects/F202600071INOVIAVERTICECRIATIVO/lean-sphincs-replay/logs/lsph-head-krepl-%j.out
# lean-sphincs HEAD f563f22f, follow-up to x86 job 2370979: its replay.sh copy (lean-sphincs-replay/, older than the
# arm-replay/ copy) counted leanchecker's segfaults as "failed to replay", so its own KernelReplay step never ran. The
# 6 modules are the same 6 parents as at d06a1ad1 (lean4#17082). Same follow-up as krepl 2358467 (below), on 2370979's
# saved build. Scope register 24 Dec. Original header:
# lean-sphincs d06a1ad1: replay EXACTLY the 6 parent modules whose leanchecker run crashed (2358372, 2358416), with
# leanVM's single-module kernel replay (formal/tools/KernelReplay.lean at leanVM 1dc25498, Apache-2.0), which reads the
# module system's exported/server/private olean parts. Controls: the unchecked fixture must be rejected; three child
# modules that leanchecker accepted must be accepted here too. Scope register 2026-12-17 (F15 next step).
set -uo pipefail
B=/projects/F202600071INOVIAVERTICECRIATIVO/lean-sphincs-replay; PIN=f563f22fd4c0b08921627a74915a1b9e7422285d
W=/tmp/lsphk-$SLURM_JOB_ID; R=$B/runs/lsph-head-krepl-$SLURM_JOB_ID; mkdir -p $R
trap 'rm -rf $W' EXIT
log() { echo "$(date -u +%FT%TZ) $*" | tee -a $R/steps.txt; }
log "job $SLURM_JOB_ID host $(hostname)"
mkdir -p $W
/usr/bin/time -v -o $R/stage.time bash -c "cp -a $B/elan $W/elan && cp -a $B/xdg-cache $W/xdg-cache && rsync -a $B/lean-sphincs-f563f22f/ $W/lean-sphincs/ && mkdir -p $W/lean-sphincs/formal/.lake/build && rsync -a $B/lean-sphincs/formal/.lake/packages/ $W/lean-sphincs/formal/.lake/packages/ && rsync -a $B/runs/lsph-head-2370979/lake-build/ $W/lean-sphincs/formal/.lake/build/"
log "staged $(du -sh $W | cut -f1)"
export ELAN_HOME=$W/elan XDG_CACHE_HOME=$W/xdg-cache MATHLIB_CACHE_DIR=$W/xdg-cache/mathlib PATH="$W/elan/bin:$PATH"
module purge >/dev/null 2>&1; module load Clang/18.1.8-GCCcore-13.3.0
T=$ELAN_HOME/toolchains/leanprover--lean4---v4.36.0
export CURL_CA_BUNDLE=/etc/pki/tls/certs/ca-bundle.crt
printf '#!/bin/sh\nexec %s -L%s -L%s "$@"\n' "$(command -v clang)" "$T/lib" "$T/lib/lean" > $W/lean-cc.sh; chmod +x $W/lean-cc.sh
export LEAN_CC="$W/lean-cc.sh" LEAN_AR="$(command -v llvm-ar)" LIBRARY_PATH="$T/lib:$T/lib/lean"
ulimit -s unlimited
cd $W/lean-sphincs/formal
{ git rev-parse HEAD; echo "status lines: $(git status --short | wc -l)"; lean --version; sha256sum $B/KernelReplay.lean $B/ReplayFixture.lean; } | tee $R/env.txt
test "$(git rev-parse HEAD)" = $PIN || { log "HEAD is not the pin"; exit 2; }
# The 6 modules: read from 2370979's replay.log (core dumps), checked against the d06a1ad1 list.
MODS=$(grep "dumped core" $B/runs/lsph-head-2370979/replay.log | awk '{print $1}' | sort | tr '\n' ' ')
log "modules: $MODS"
[ "$(echo $MODS | wc -w)" = 6 ] || { log "expected 6 crashed modules"; exit 2; }
# Their own olean are restored from 2370979; dependency packages (VCVio etc.) rebuild here as they did there.
lake build $MODS > $R/build.log 2>&1; log "build exit $? ($(grep -c 'Built ' $R/build.log) modules built)"
# Compile the replay tool with the project's own Lean.
mkdir -p $W/kr; cp $B/KernelReplay.lean $W/kr/
(cd $W/kr && LEAN_PATH= lean --root=. --c=KernelReplay.c KernelReplay.lean && leanc -O2 -o kernel-replay KernelReplay.c) > $R/kr-build.log 2>&1; log "kernel-replay tool build exit $?"
SP=$(lake env printenv LEAN_PATH)
run() {  # module -> logs accepted / rejected / crashed
  local m=$1 s=0 b=$SECONDS
  LEAN_NUM_THREADS=1 timeout 600 $W/kr/kernel-replay replay "$SP" "$m" > $R/kr-out.$m 2> $R/kr-err.$m || s=$?
  if [ $s -eq 0 ]; then log "$m accepted in $((SECONDS-b)) s"
  elif [ $s -eq 124 ]; then log "$m over the 600 s budget"
  elif [ $s -ge 128 ]; then log "$m crashed (not checked): exit $s"
  else log "$m rejected: $(head -c 300 $R/kr-err.$m | tr '\n' ' ')"; fi
}
# Negative control: the unchecked fixture, compiled into a scratch folder inside the project root.
fx=$PWD/.replay-fixture-$$; mkdir -p $fx; cp $B/ReplayFixture.lean $fx/; lake env lean -o $fx/ReplayFixture.olean $fx/ReplayFixture.lean
s=0; LEAN_NUM_THREADS=1 $W/kr/kernel-replay replay "$fx:$SP" ReplayFixture > $R/kr-fixture.out 2> $R/kr-fixture.err || s=$?
rm -rf $fx; log "negative control: exit $s (must be 1): $(head -c 200 $R/kr-fixture.err | tr '\n' ' ')"
# Positive controls: children that leanchecker accepted in 2358372.
for m in Proof.Certificates.H30.B20.UCheck Proof.Certificates.H30.B20.HeavyCoverData Proof.Quantum.Sponge.Oracle.Hardwired.Mixed; do run $m; done
# The six.
for m in $MODS; do run $m; done
git status --short > $R/status-after.txt; log "status lines after: $(wc -l < $R/status-after.txt)"
(cd $R && sha256sum $(ls -p | grep -v / | grep -v SHA256SUMS) > SHA256SUMS)
