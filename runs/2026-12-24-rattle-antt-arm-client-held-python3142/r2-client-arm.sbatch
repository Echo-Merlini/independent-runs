#!/bin/bash
#SBATCH -J r2-client-arm
#SBATCH -A f202600071inoviaverticecriativoa
#SBATCH -p normal-arm
#SBATCH -N 1
#SBATCH --exclusive
#SBATCH -t 14:00:00
#SBATCH -o /projects/F202600071INOVIAVERTICECRIATIVO/rattle-replay/logs/r2-%j.out
# R2 (window 2, Tiago's go 22 Dec): `client`, the one published run.sh target not yet run on aarch64. Like WP1d on x86
# (2365953: client PASSED 57,964, each kernel 1,086,413 items, roots 582,526 / 0aad476f…), grh-lean 72fead10 is built
# ENTIRELY FROM SOURCE (Mathlib and every dependency, no cache), then run.sh client on that build. Python 3.12 (fork,
# checked), so the #1542 issue can't enter. JOBS=4 (30 GB node; WP1d peak 25 GiB at JOBS=32). Runs in parallel with R1.
set -uo pipefail
R=/projects/F202600071INOVIAVERTICECRIATIVO/rattle-replay; A=$R/aarch64; W=/tmp/r2-$SLURM_JOB_ID; O=$R/runs/r2-client-arm-$SLURM_JOB_ID
mkdir -p $O $W
trap 'kill $WATCH 2>/dev/null; for t in $W/work-*; do [ -d $t ] && rsync -a $t $O/; done; [ -d $W/grh-lean/.lake ] && rsync -a $W/grh-lean/ $A/grh-lean-src-r2/; (cd $O && sha256sum $(ls -p | grep -v / | grep -v SHA256SUMS) > SHA256SUMS 2>/dev/null); rm -rf $W' EXIT
log() { echo "$(date -u +%FT%TZ) $*" | tee -a $O/steps.txt; }
log "job $SLURM_JOB_ID host $(hostname) arch $(uname -m)"; free -g | head -2 >> $O/steps.txt
( while sleep 30; do a=$(awk '/MemAvailable/{print int($2/1048576)}' /proc/meminfo); echo "$(date -u +%FT%TZ) memavail ${a}G" >> $O/mem.txt
  if [ "$a" -lt 2 ]; then echo "$(date -u +%FT%TZ) MEMORY GUARD: ${a}G, stopping" | tee -a $O/steps.txt; pkill -TERM -u $USER -f 'lake|antt|lean |python3|tr run'; fi; done ) & WATCH=$!
rsync -a --exclude='.lake/build' $R/src/grh-lean/ $W/grh-lean/ && cp -a $A/elan $W/elan && cp -a $R/src/rattle $W/rattle && mkdir -p $W/rattle/antt/target/release && cp $A/antt-bin/antt $A/antt-bin/antt-core $W/rattle/antt/target/release/
log "staged $(du -sh $W | cut -f1); builds present: $(find $W/grh-lean -path '*/.lake/build' -maxdepth 6 | wc -l) (0 expected)"
export ELAN_HOME=$W/elan XDG_CACHE_HOME=$W/xdg-none PATH="$W/elan/bin:$A/cargo/bin:$PATH" RUSTUP_HOME=$A/rustup CARGO_HOME=$A/cargo
unset RUSTFLAGS CARGO_ENCODED_RUSTFLAGS
module purge >/dev/null 2>&1; module load Python/3.12.3-GCCcore-13.3.0 GCC/15.2.0
python3 -c 'import sys, multiprocessing as m; print(sys.version.split()[0], m.get_start_method()); sys.exit(0 if m.get_start_method() == "fork" else 1)' > $O/python.txt 2>&1 || { log "python start method is not fork: $(cat $O/python.txt)"; exit 2; }
T=$ELAN_HOME/toolchains/leanprover--lean4---v4.35.0
C=$(command -v gcc); AR=$(command -v ar)
printf '#!/bin/sh\nexec %s -L%s -L%s "$@"\n' "$C" "$T/lib" "$T/lib/lean" > $W/lean-cc.sh; chmod +x $W/lean-cc.sh
export LEAN_CC=$W/lean-cc.sh LEAN_AR="$AR" LIBRARY_PATH="$T/lib:$T/lib/lean" CC=$(basename $C)
ulimit -s hard
log "python $(cat $O/python.txt); cc $($C --version | head -1)"
cd $W/grh-lean/grh; test "$(git -C .. rev-parse HEAD)" = 72fead102f663d5c7a407964a13dc0cf9d977207 || { log "not at pin"; exit 2; }
LEAN_NUM_THREADS=8 /usr/bin/time -v -o $O/build.time lake build > $O/build.log 2>&1; bs=$?
log "grh-lean + Mathlib from source: exit $bs ($(grep -c 'Built ' $O/build.log) jobs, $(grep Elapsed $O/build.time | sed 's/.*: //'), peak $(awk '/Maximum resident/{printf "%.1f GiB", $NF/1048576}' $O/build.time)) (x86 WP1d: 9,834 jobs)"
[ $bs -eq 0 ] || exit 1
RUN=$W/rattle/antt/mathlib/tools/run.sh
JOBS=4 ANTT=$W/rattle/antt /usr/bin/time -v -o $O/client.time bash $RUN client $W/grh-lean/grh $W/work-client > $O/client.log 2>&1; s=$?
log "target client exit $s, $(grep 'Elapsed' $O/client.time | sed 's/.*: //'), peak RSS $(awk '/Maximum resident/{printf "%.1f GiB", $NF/1048576}' $O/client.time), last: $(tail -1 $O/client.log | cut -c1-200)"
[ -f $W/work-client/tables/roots.txt ] && log "client roots: $(wc -l < $W/work-client/tables/roots.txt) lines, sha256 $(sha256sum < $W/work-client/tables/roots.txt | cut -c1-16) (x86 WP1d 0aad476f7afdd4c4)"
log "R2 done (x86 WP1d: client PASSED 57,964, each kernel 1,086,413 items)"
