#!/bin/bash
# R1 prep, LOGIN NODE, light (window 2, Tiago's go 22 Dec): two aarch64 CPython builds for the start-method check, and
# georgemoretti's fix (anthropics/rattle#1554, head abdb5695, base = our pin 3237c149) as a patch file.
# Run with the ssh session held open from the Mac (20 Dec lesson: a nohup'd login-node process dies with the session).
# Python: python-build-standalone via uv, for aarch64 (the login node is x86, so the platform is named explicitly).
set -euo pipefail
R=/projects/F202600071INOVIAVERTICECRIATIVO/rattle-replay; A=$R/aarch64; D=$A/python-r1; mkdir -p $D
cd $D
if [ ! -x $D/uv ]; then
  curl -fsSL -o uv.tar.gz https://github.com/astral-sh/uv/releases/latest/download/uv-x86_64-unknown-linux-gnu.tar.gz
  sha256sum uv.tar.gz
  tar -xzf uv.tar.gz --strip-components=1 && rm uv.tar.gz
fi
./uv --version
export UV_PYTHON_INSTALL_DIR=$D/pythons UV_PYTHON_BIN_DIR=$D/bin UV_CACHE_DIR=$D/uv-cache
# 3.14.2: inside the gh-143706 window (regression 3.13.8/3.14.1, fixed 3.14.3). 3.14.11: latest in the changelog on 22 Dec.
for v in 3.14.2 3.14.11; do ./uv python install "cpython-$v-linux-aarch64-gnu"; done
find $D/pythons -maxdepth 1 -type d -name 'cpython-*' | sort | tee $D/pythons.txt
for p in $(cat $D/pythons.txt); do echo "$(basename $p) $(sha256sum $p/bin/python3.14 | cut -c1-16)"; done | tee $D/pythons.sha256
# The fix, pinned BY COMMIT (a later push to the PR must not change what we test): head abdb5695, base = our pin.
FIX=abdb56953e96227329e915a5c0d16c30178e4c14; PIN=3237c1496bb7566637d2bacf51c67d8c984d4e56
cd $R/src/rattle && test "$(git rev-parse HEAD)" = $PIN
git fetch -q https://github.com/anthropics/rattle.git pull/1554/head && git cat-file -e $FIX^{commit}
test "$(git merge-base $PIN $FIX)" = $PIN
git diff $PIN $FIX -- antt/mathlib/tools/check.py > $D/rattle-pr1554-check.py.diff
git diff --stat $PIN $FIX; sha256sum $D/rattle-pr1554-check.py.diff
git apply --check $D/rattle-pr1554-check.py.diff && echo "check.py fix applies to $PIN"
test "$(git rev-parse HEAD)" = $PIN && git status --short | wc -l | sed 's/^/rattle checkout status lines (0 expected): /'
echo R1-PREP-OK
