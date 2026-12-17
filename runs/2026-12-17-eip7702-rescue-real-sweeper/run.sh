#!/bin/bash
# Local only: anvil (Prague, chain id 31337) on 127.0.0.1, no network. The real sweeper's bytecode comes
# from mainnet/sweeper-code-25386504.hex (fetched once, read-only). No funded or real keys are used.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
export REPO="${REPO:-$HOME/eip7702-rescue}" RUN="$HERE" OUT="$HERE/out" FORK_RPC=http://127.0.0.1:8547
mkdir -p "$OUT"
( cd "$REPO" && forge build >/dev/null && git rev-parse HEAD && git diff HEAD --stat && git diff HEAD | shasum -a 256 ) > "$OUT/repo-state.txt"
( cd "$HERE" && forge build >/dev/null )
anvil --chain-id 31337 --hardfork prague --host 127.0.0.1 --port 8547 --silent > "$OUT/anvil.log" 2>&1 &
AP=$!; trap 'kill $AP 2>/dev/null' EXIT
for i in $(seq 1 30); do cast block-number --rpc-url $FORK_RPC >/dev/null 2>&1 && break; sleep 1; done
echo "local chain $(cast chain-id --rpc-url $FORK_RPC), anvil $(anvil --version | head -1)" | tee "$OUT/chain.txt"
node "$HERE/exec.mjs" 2>&1 | tee "$OUT/exec.log"
