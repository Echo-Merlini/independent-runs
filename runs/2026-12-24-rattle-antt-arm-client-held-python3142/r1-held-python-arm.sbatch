#!/bin/bash
#SBATCH -J r1-held-python
#SBATCH -A f202600071inoviaverticecriativoa
#SBATCH -p normal-arm
#SBATCH -N 1
#SBATCH --exclusive
#SBATCH -t 20:00:00
#SBATCH -o /projects/F202600071INOVIAVERTICECRIATIVO/rattle-replay/logs/r1-%j.out
# R1 (window 2, Tiago's go 22 Dec): confirm the corrected cause of anthropics/rattle#1542 on the aarch64 machine that failed.
# Claim under test: the self-imports come from CPython gh-143706 (sys.argv empty while __main__ is imported in forkserver
# workers; 3.13.8/3.14.1 to 3.14.2, fixed in 3.14.3), and #1554 (pool initializer) fixes it on any version.
# Same inputs as WP2g (2367020): Mathlib 56a00585 BUILT FROM SOURCE here, Rattle 3237c149, aarch64 AnTT from WP0. Then
# `run.sh held` three times on that one tree, each with a fresh Rattle copy and a fresh work folder:
#   a  CPython 3.14.2, Rattle unpatched  -> expected: no verdict, self-imports present (the original failure, as a control)
#   b  CPython 3.14.2, Rattle + #1554    -> expected: PASSED 562,741, 0 self-imports
#   c  CPython 3.14.11, Rattle unpatched -> expected: PASSED 562,741, 0 self-imports
# A result that differs from the expectation is a finding, not a reason to rerun. Out of memory or time = NOT RUN, said so.
# Before each run, a 20-line probe records what a forkserver worker sees in sys.argv at import (the bug itself).
set -uo pipefail
R=/projects/F202600071INOVIAVERTICECRIATIVO/rattle-replay; A=$R/aarch64; PY=$A/python-r1; W=/tmp/r1-$SLURM_JOB_ID; O=$R/runs/r1-held-python-arm-$SLURM_JOB_ID
PIN=3237c1496bb7566637d2bacf51c67d8c984d4e56; MLPIN=56a005855ea17e0b0958f73ec801ae140b0a1679
mkdir -p $O $W
trap 'kill $WATCH 2>/dev/null; for t in $W/work-*; do [ -d $t ] && rsync -a $t $O/; done; [ -d $W/mathlib4/.lake ] && rsync -a $W/mathlib4/ $A/mathlib4-src-r1/; (cd $O && sha256sum $(ls -p | grep -v / | grep -v SHA256SUMS) > SHA256SUMS 2>/dev/null); rm -rf $W' EXIT
log() { echo "$(date -u +%FT%TZ) $*" | tee -a $O/steps.txt; }
log "job $SLURM_JOB_ID host $(hostname) arch $(uname -m)"; free -g | head -2 >> $O/steps.txt
( while sleep 30; do a=$(awk '/MemAvailable/{print int($2/1048576)}' /proc/meminfo); echo "$(date -u +%FT%TZ) memavail ${a}G" >> $O/mem.txt
  if [ "$a" -lt 2 ]; then echo "$(date -u +%FT%TZ) MEMORY GUARD: ${a}G, stopping" | tee -a $O/steps.txt; pkill -TERM -u $USER -f 'lake|antt|lean |python3|tr run'; fi; done ) & WATCH=$!
P2=$(grep 'cpython-3.14.2-' $PY/pythons.txt)/bin/python3.14; P11=$(grep 'cpython-3.14.11-' $PY/pythons.txt)/bin/python3.14
for p in $P2 $P11; do [ -x $p ] || { log "missing python $p (run r1-prep-login.sh first)"; exit 2; }; done
log "pythons: $(cat $PY/pythons.sha256 | tr '\n' ' '); fix diff sha256 $(sha256sum < $PY/rattle-pr1554-check.py.diff | cut -c1-16)"
# The probe: a forkserver worker imports this file as __main__'s module; what argv does it see at import?
cat > $W/argv_probe.py <<'EOF'
import sys, multiprocessing as mp
SEEN = list(sys.argv)
def ask(_): return SEEN
if __name__ == "__main__":
    out = {}
    for m in ("fork", "spawn", "forkserver"):
        with mp.get_context(m).Pool(1) as pool: out[m] = pool.map(ask, [0])[0]
    print(sys.version.split()[0], "default", mp.get_start_method(), "parent", SEEN)
    for m, v in out.items(): print(f"  {m:10s} worker argv at import: {v}  {'SAME' if v == SEEN else 'DIFFERENT'}")
EOF
for p in $P2 $P11; do (cd $W && $p argv_probe.py --marker xyz) >> $O/argv-probe.txt 2>&1; done
log "argv probe:"; cat $O/argv-probe.txt >> $O/steps.txt
rsync -a --exclude='.lake/build' $R/src/mathlib4/ $W/mathlib4/ && cp -a $A/elan $W/elan
export ELAN_HOME=$W/elan XDG_CACHE_HOME=$W/xdg-none PATH="$W/elan/bin:$A/cargo/bin:$PATH" RUSTUP_HOME=$A/rustup CARGO_HOME=$A/cargo
unset RUSTFLAGS CARGO_ENCODED_RUSTFLAGS
T=$ELAN_HOME/toolchains/leanprover--lean4---v4.35.0
module purge >/dev/null 2>&1; module load GCC/15.2.0
C=$(command -v gcc); AR=$(command -v ar)
printf '#!/bin/sh\nexec %s -L%s -L%s "$@"\n' "$C" "$T/lib" "$T/lib/lean" > $W/lean-cc.sh; chmod +x $W/lean-cc.sh
export LEAN_CC=$W/lean-cc.sh LEAN_AR="$AR" LIBRARY_PATH="$T/lib:$T/lib/lean" CC=$(basename $C)
ulimit -s hard
cd $W/mathlib4; test "$(git rev-parse HEAD)" = $MLPIN || { log "mathlib not at pin"; exit 2; }
LEAN_NUM_THREADS=8 /usr/bin/time -v -o $O/build.time lake build Mathlib > $O/build.log 2>&1; bs=$?
log "Mathlib from source: exit $bs ($(grep -c 'Built ' $O/build.log) jobs, $(grep Elapsed $O/build.time | sed 's/.*: //'), peak $(awk '/Maximum resident/{printf "%.1f GiB", $NF/1048576}' $O/build.time))"
[ $bs -eq 0 ] || exit 1
( cd $W/mathlib4 && find .lake/build .lake/packages/*/.lake/build -type f \( -name '*.olean' -o -name '*.olean.server' -o -name '*.olean.private' -o -name '*.ilean' \) -print0 | xargs -0 -P 16 -n 200 sha256sum | LC_ALL=C sort -k2 ) > $O/olean.sha256
log "compiled files: $(wc -l < $O/olean.sha256), list sha256 $(sha256sum < $O/olean.sha256 | cut -c1-16) (WP2g, LC_ALL=C: compare)"
run() { # $1 label, $2 python, $3 patched yes/no
  local L=$1 PYB=$2 RT=$W/rattle-$1
  cp -a $R/src/rattle $RT && mkdir -p $RT/antt/target/release && cp $A/antt-bin/antt $A/antt-bin/antt-core $RT/antt/target/release/
  test "$(git -C $RT rev-parse HEAD)" = $PIN || { log "$L: rattle not at pin"; return; }
  [ "$3" = yes ] && { git -C $RT apply $PY/rattle-pr1554-check.py.diff || { log "$L: fix did not apply"; return; }; }
  log "$L: check.py sha256 $(sha256sum < $RT/antt/mathlib/tools/check.py | cut -c1-16), patched=$3, python $($PYB -c 'import sys,multiprocessing as m; print(sys.version.split()[0], m.get_start_method())')"
  mkdir -p $W/bin-$L && ln -sf $PYB $W/bin-$L/python3 && ln -sf $PYB $W/bin-$L/python
  PATH="$W/bin-$L:$PATH" JOBS=4 ANTT=$RT/antt /usr/bin/time -v -o $O/held-$L.time bash $RT/antt/mathlib/tools/run.sh held $W/mathlib4 $W/work-$L > $O/held-$L.log 2>&1; local s=$?
  log "$L: held exit $s, $(grep 'Elapsed' $O/held-$L.time | sed 's/.*: //'), peak RSS $(awk '/Maximum resident/{printf "%.1f GiB", $NF/1048576}' $O/held-$L.time), last: $(tail -1 $O/held-$L.log | cut -c1-200)"
  [ -f $W/work-$L/tables/roots.txt ] && log "$L: roots $(wc -l < $W/work-$L/tables/roots.txt) lines, sha256 $(sha256sum < $W/work-$L/tables/roots.txt | cut -c1-16) (theirs 0aad476f7afdd4c4)"
  log "$L: self-imports in the tree: $(grep -rl --include=*.antt -E '^from proof\.' $W/work-$L/tree/src 2>/dev/null | while read f; do m=proof.$(echo ${f#$W/work-$L/tree/src/} | sed 's#/#.#g; s#\.antt$##'); grep -q "^from $m use" $f && echo $f; done | wc -l)"
  rsync -a $W/work-$L $O/ && rm -rf $W/work-$L $RT
}
run a-py3142-unpatched $P2 no
run b-py3142-fix1554 $P2 yes
run c-py31411-unpatched $P11 no
log "R1 done"
