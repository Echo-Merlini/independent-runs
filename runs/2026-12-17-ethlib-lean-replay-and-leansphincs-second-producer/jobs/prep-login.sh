#!/bin/bash
# Stage C prep, LOGIN node (internet). Run only AFTER the replay job (2356739) has ended, so its checkout is not copied mid-run.
set -euo pipefail
P=/projects/F202600071INOVIAVERTICECRIATIVO
S=$P/stage-c
E=$P/ethlib-replay
PIN=c4474ed422d83b6b735ef802ee43960abe1b788f
mkdir -p $S/tools $S/run $S/logs
exec > >(tee $S/logs/prep-login.log) 2>&1
echo "prep start $(date -u +%FT%TZ) on $(hostname)"
# 1. Separate copy of the replay checkout (the replay's evidence stays untouched).
if [ ! -d $S/EthLib ]; then cp -a $E/EthLib $S/EthLib; fi
cd $S/EthLib
test "$(git rev-parse HEAD)" = "$PIN"; echo "HEAD $PIN ok"
echo "status lines: $(git status --short | wc -l)"; git status --short | head
# 2. uv 0.13.6, checked against the digest verified on the Mac (release checksum file + build attestation).
cd $S/tools
echo "f29c3e94ffabd7e6f3ba521dba169a9b7ec12100bf3257087f0f24f6123f3645  uv-x86_64-unknown-linux-gnu.tar.gz" | sha256sum -c -
tar xzf uv-x86_64-unknown-linux-gnu.tar.gz
export PATH=$S/tools/uv-x86_64-unknown-linux-gnu:$PATH
export UV_CACHE_DIR=$S/uv-cache UV_PYTHON_INSTALL_DIR=$S/uv-python UV_PYTHON=3.12
uv --version
# 3. Python 3.12 and every dependency into the cache; the project itself (the native extension) is built on the compute node.
uv python install 3.12
cd $S/EthLib
uv sync --frozen --extra test --no-install-project
# Build-isolation requirements of setup.py (pyproject: setuptools>=84.2.1, wheel), so the offline build can resolve them.
uv venv $S/warm-build-env && uv pip install --python $S/warm-build-env "setuptools>=84.2.1" wheel
.venv/bin/python --version
echo "status lines after sync: $(git status --short | wc -l)"
echo "prep end $(date -u +%FT%TZ)"
