set -uo pipefail
apt-get update -qq >/dev/null && apt-get install -y -qq curl git python3 xz-utils zstd ca-certificates >/dev/null 2>&1
cd /tmp && curl -sSfLO https://nodejs.org/dist/v22.15.0/node-v22.15.0-linux-x64.tar.xz && curl -sSfLO https://nodejs.org/dist/v22.15.0/SHASUMS256.txt
grep " node-v22.15.0-linux-x64.tar.xz$" SHASUMS256.txt | sha256sum -c - || exit 9
tar -xJf node-v22.15.0-linux-x64.tar.xz && export PATH=/tmp/node-v22.15.0-linux-x64/bin:$PATH
curl -sSfL https://raw.githubusercontent.com/leanprover/elan/v4.5.0/elan-init.sh -o /tmp/e.sh && sh /tmp/e.sh -y --default-toolchain leanprover/lean4:v4.30.0 >/dev/null 2>&1
export PATH=$HOME/.elan/bin:$PATH
lean --version >/dev/null 2>&1; export LEAN_BIN=$(elan which lean); echo "LEAN_BIN=$LEAN_BIN"
cp -r /src/ReceiptOS-CRRG /w && cd /w
echo "node-v22.15.0-linux-x64.tar.xz sha256 checked against nodejs.org SHASUMS256.txt"
python3 -P replay.py > /res/replay/replay.log 2>&1; rc=$?
echo "exit $rc" >> /res/replay/replay.log; cat /res/replay/replay.log
