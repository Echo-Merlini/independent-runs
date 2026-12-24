#!/bin/bash
#SBATCH -J lsph-head-x86
#SBATCH -A f202600071inoviaverticecriativox
#SBATCH -p normal-x86
#SBATCH -N 1
#SBATCH --exclusive
#SBATCH -t 04:00:00
#SBATCH -o /projects/F202600071INOVIAVERTICECRIATIVO/lean-sphincs-replay/logs/lsph-head-%j.out
# lean-sphincs at their HEAD f563f22f (23 Dec; 20 commits after our d06a1ad1 run, 287 formal/ files changed, 151 proof
# modules pruned in #162) on x86. Same method as the d06a1ad1 runs (x86 2358372 + krepl 2358467): lean-sphincs built from source
# (dependency builds copied from the d06a1ad1 checkout; manifest unchanged), then replay.sh (negative control first,
# leanchecker per module), then leanVM's single-module KernelReplay.lean for parents leanchecker crashes on
# (lean4#17082), with its own negative control. Staged on node-local /tmp; build tree saved back. Scope register 24 Dec.
set -uo pipefail
B=/projects/F202600071INOVIAVERTICECRIATIVO/lean-sphincs-replay; PIN=f563f22fd4c0b08921627a74915a1b9e7422285d
SRC=$B/lean-sphincs-f563f22f; DEPS=$B/lean-sphincs/formal/.lake/packages
W=/tmp/lsph-head-$SLURM_JOB_ID; R=$B/runs/lsph-head-$SLURM_JOB_ID; mkdir -p $R
save() { [ -d $W/lean-sphincs/formal/.lake/build ] && { mkdir -p $R/lake-build; rsync -a $W/lean-sphincs/formal/.lake/build/ $R/lake-build/; }; }
trap 'kill $WATCH 2>/dev/null; save; (cd $R && sha256sum $(ls -p | grep -v / | grep -v SHA256SUMS) > SHA256SUMS 2>/dev/null); rm -rf $W' EXIT
log() { echo "$(date -u +%FT%TZ) $*" | tee -a $R/steps.txt; }
log "job $SLURM_JOB_ID host $(hostname) arch $(uname -m)"; free -g | head -2 >> $R/steps.txt; df -h /tmp | tail -1 >> $R/steps.txt
( while sleep 60; do a=$(awk '/MemAvailable/{print int($2/1048576)}' /proc/meminfo); echo "$(date -u +%FT%TZ) memavail ${a}G" >> $R/mem.txt
  if [ "$a" -lt 2 ]; then echo "$(date -u +%FT%TZ) MEMORY GUARD: ${a}G available, stopping" | tee -a $R/steps.txt; pkill -TERM -u $USER -f 'lake|leanchecker|lean '; fi; done ) & WATCH=$!
test "$(git -C $SRC rev-parse HEAD)" = $PIN || { log "source checkout is not at the pin"; exit 2; }
mkdir -p $W
/usr/bin/time -v -o $R/stage.time bash -c "cp -a $B/elan $W/elan && cp -a $B/xdg-cache $W/xdg-cache && rsync -a $SRC/ $W/lean-sphincs/ && mkdir -p $W/lean-sphincs/formal/.lake && rsync -a $DEPS/ $W/lean-sphincs/formal/.lake/packages/"
st=$?; log "staged (exit $st) $(du -sh $W | cut -f1); formal/.lake/build present: $(test -d $W/lean-sphincs/formal/.lake/build && echo yes || echo no) (no expected)"
[ $st -eq 0 ] || exit 2
export ELAN_HOME=$W/elan XDG_CACHE_HOME=$W/xdg-cache MATHLIB_CACHE_DIR=$W/xdg-cache/mathlib PATH="$W/elan/bin:$PATH"
module purge >/dev/null 2>&1; module load Clang/18.1.8-GCCcore-13.3.0
T=$ELAN_HOME/toolchains/leanprover--lean4---v4.36.0
printf '#!/bin/sh\nexec %s -L%s -L%s "$@"\n' "$(command -v clang)" "$T/lib" "$T/lib/lean" > $W/lean-cc.sh; chmod +x $W/lean-cc.sh
export LEAN_CC=$W/lean-cc.sh LEAN_AR="$(command -v llvm-ar)" LIBRARY_PATH="$T/lib:$T/lib/lean" CURL_CA_BUNDLE=/etc/pki/tls/certs/ca-bundle.crt SSL_CERT_FILE=/etc/pki/tls/certs/ca-bundle.crt
ulimit -s unlimited
cd $W/lean-sphincs/formal
{ git rev-parse HEAD; echo "status lines: $(git status --short | wc -l)"; lean --version; clang --version | head -1; nproc; echo "stack $(ulimit -s)"; sha256sum $B/replay.sh $B/ReplayFixture.lean $B/KernelReplay.lean; } > $R/env.txt 2>&1
test "$(git rev-parse HEAD)" = $PIN || { log "HEAD is not the pin"; exit 2; }
# every dependency checkout at its manifest revision (bash + git, no python needed on the node)
bad=0; n=0
while read -r name rev; do n=$((n+1)); h=$(git -C .lake/packages/$name rev-parse HEAD 2>/dev/null); [ "$h" = "$rev" ] || { bad=$((bad+1)); echo "BAD $name $h != $rev" >> $R/env.txt; }
done < <(grep -oE '"(rev|name)": *"[^"]*"' lake-manifest.json | sed -E 's/"(rev|name)": *"([^"]*)"/\1 \2/' | awk '$1=="rev"{r=$2} $1=="name"&&r!=""{print $2, r; r=""}')
echo "deps on pin: $((n-bad)) / $n" >> $R/env.txt
[ $bad -eq 0 ] && [ $n -gt 0 ] || { log "dependency check failed ($bad bad of $n)"; exit 2; }
log "$(tail -1 $R/env.txt)"
/usr/bin/time -v -o $R/build.time lake build > $R/build.log 2>&1; bs=$?
log "build exit $bs ($(grep -c 'Built ' $R/build.log) jobs, $(grep Elapsed $R/build.time | sed 's/.*: //'))"
[ $bs -eq 0 ] || exit 1
FIXTURE_DIR=$B REPLAY_JOBS=32 REPLAY_BUDGET=900 /usr/bin/time -v -o $R/replay.time bash $B/replay.sh > $R/replay.log 2>&1; rs=$?
log "replay exit $rs: $(grep -m1 '^replaying' $R/replay.log); replayed $(grep -c ' replayed in ' $R/replay.log), rejected $(grep -c 'failed to replay' $R/replay.log), over budget $(grep -c 'did not replay within' $R/replay.log), crashed (not checked) $(grep -c 'crashed (not checked)' $R/replay.log)"
grep 'crashed (not checked)' $R/replay.log | awk '{print $1}' > $R/crashed.txt
if [ -s $R/crashed.txt ]; then
  mkdir -p $W/kr; cp $B/KernelReplay.lean $W/kr/
  (cd $W/kr && LEAN_PATH= lean --root=. --c=KernelReplay.c KernelReplay.lean && leanc -O2 -o kernel-replay KernelReplay.c) > $R/kr-build.log 2>&1; log "kernel-replay tool build exit $?"
  SP=$(lake env printenv LEAN_PATH)
  fx=$PWD/.replay-fixture-kr; mkdir -p $fx; cp $B/ReplayFixture.lean $fx/; lake env lean -o $fx/ReplayFixture.olean $fx/ReplayFixture.lean
  s=0; LEAN_NUM_THREADS=1 $W/kr/kernel-replay replay "$fx:$SP" ReplayFixture > /dev/null 2> $R/kr-fixture.err || s=$?; rm -rf $fx
  log "kr negative control exit $s (must be 1): $(head -c 160 $R/kr-fixture.err | tr '\n' ' ')"
  for m in $(cat $R/crashed.txt); do s=0; b=$SECONDS
    LEAN_NUM_THREADS=1 timeout 900 $W/kr/kernel-replay replay "$SP" "$m" > /dev/null 2> $R/kr-err.$m || s=$?
    if [ $s -eq 0 ]; then log "kr $m accepted in $((SECONDS-b)) s"; else log "kr $m exit $s: $(head -c 200 $R/kr-err.$m | tr '\n' ' ')"; fi
  done
fi
git status --short > $R/status-after.txt; log "status lines after: $(wc -l < $R/status-after.txt)"
log "done"
