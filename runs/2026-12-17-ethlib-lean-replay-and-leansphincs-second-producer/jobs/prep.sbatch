#!/bin/bash
#SBATCH -J ethlib-prep
#SBATCH -A f202600071inoviaverticecriativox
#SBATCH -p dev-x86
#SBATCH -N 1
#SBATCH -c 16
#SBATCH -t 02:00:00
#SBATCH -o /projects/F202600071INOVIAVERTICECRIATIVO/ethlib-replay/logs/prep-%j.out
# EthLib c4474ed4: pinned toolchain, Mathlib's published cache, dependency checkouts. dev-x86 has internet.
# Everything goes under /projects (the /home file-count limit). Nothing here builds EthLib itself.
set -euo pipefail
B=/projects/F202600071INOVIAVERTICECRIATIVO/ethlib-replay
export ELAN_HOME=$B/elan XDG_CACHE_HOME=$B/xdg-cache MATHLIB_CACHE_DIR=$B/xdg-cache/mathlib
export PATH="$ELAN_HOME/bin:$PATH"
cd $B/EthLib
echo "host $(hostname) start $(date -u +%FT%TZ)"
test "$(git rev-parse HEAD)" = c4474ed422d83b6b735ef802ee43960abe1b788f
echo "a030e8194b480cd6d648feaebf9a230b7d940791c6070e3afffa7e8cb1e8b2e8  scripts/install_elan.sh" | sha256sum -c -
/usr/bin/curl --version | head -1
PATH="$B/shim:$PATH" bash scripts/install_elan.sh
elan --version; lean --version; lake --version
lake env true
/usr/bin/time -v lake exe cache get 2>&1 | tail -40
git status --short | wc -l | sed 's/^/status lines: /'
du -sh .lake $ELAN_HOME $XDG_CACHE_HOME
echo "end $(date -u +%FT%TZ)"
