#!/bin/sh
# Runs inside the Foundry container with --network none. Local anvil only.
set -u
cd /w
export FOUNDRY_DISABLE_NIGHTLY_WARNING=1
forge build --offline >/w/out/build.txt 2>&1 || { cat /w/out/build.txt; exit 1; }
anvil --hardfork prague --order fifo --port 8545 --silent >/dev/null 2>&1 &
RPC=http://127.0.0.1:8545
for i in 1 2 3 4 5 6 7 8 9 10; do cast block-number --rpc-url $RPC >/dev/null 2>&1 && break; sleep 1; done
# anvil's public test keys (local chain 31337 only)
SPONSOR_PK=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
EOA_PK=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d
SAFE_PK=0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a
EOA=$(cast wallet address $EOA_PK); SAFE=$(cast wallet address $SAFE_PK)
dep() { forge create --offline --broadcast --rpc-url $RPC --private-key $SPONSOR_PK "$@" 2>/dev/null | awk '/Deployed to/{print $3}'; }
REG=$(dep contracts/Mocks.sol:Registry721); SWP=$(dep contracts/Mocks.sol:Sweeper)
ANC=$(dep contracts/Mocks.sol:Anchor); RD=$(dep contracts/RescueDelegate.sol:RescueDelegate --constructor-args $SAFE)
S() { cast send --rpc-url $RPC "$@" >/dev/null; }
S $REG "mint(address,uint256)" $EOA 1 --private-key $SPONSOR_PK
S $ANC "anchor(bytes32,bytes32)" $(cast keccak owner-genesis) $(cast --format-bytes32-string genesis) --private-key $EOA_PK
S $(cast wallet address $SPONSOR_PK) --auth $(cast wallet sign-auth $SWP --private-key $EOA_PK --nonce $(cast nonce $EOA --rpc-url $RPC) --chain 31337 --rpc-url $RPC) --private-key $SPONSOR_PK   # the compromise: EOA delegated to the sweeper
echo "{\"eoa\":\"$EOA\",\"safe\":\"$SAFE\",\"registry\":\"$REG\",\"anchor\":\"$ANC\",\"rescue_delegate\":\"$RD\",\"sweeper\":\"$SWP\",\"eoa_code\":\"$(cast code $EOA --rpc-url $RPC)\"}" > /w/out/setup.json
SNAP=$(cast rpc evm_snapshot --rpc-url $RPC | tr -d '"')
cast rpc evm_setAutomine false --rpc-url $RPC >/dev/null
H() { cast send --rpc-url $RPC --async "$@"; }
mine() { cast rpc evm_mine --rpc-url $RPC >/dev/null; }
auth() { cast wallet sign-auth $RD --private-key $EOA_PK --nonce $1 --chain 31337 --rpc-url $RPC; }
rescue() { H $EOA "rescue(address,uint256[])" $REG "[1]" --auth "$1" --private-key $SPONSOR_PK --gas-limit 300000; }
term() { H $ANC "anchor(bytes32,bytes32)" $(cast keccak "$1") $(cast --format-bytes32-string "$2") --private-key $EOA_PK --gas-limit 100000 --nonce $3; }
safegen() { H $ANC "anchor(bytes32,bytes32)" $(cast keccak safe-genesis) $(cast --format-bytes32-string genesis) --private-key $SAFE_PK --gas-limit 100000; }
rec() { echo "$1 $2 $(cast rpc eth_getTransactionReceipt $3 --rpc-url $RPC | tr -d '\n')" >> /w/out/receipts.txt; }
: > /w/out/receipts.txt
reset() { cast rpc evm_revert $SNAP --rpc-url $RPC >/dev/null; SNAP=$(cast rpc evm_snapshot --rpc-url $RPC | tr -d '"'); cast rpc evm_setAutomine false --rpc-url $RPC >/dev/null; }
N() { cast nonce $EOA --rpc-url $RPC; }

# S1 clean rescue, SAFE binds next block
reset; n=$(N); a=$(auth $n); t1=$(rescue "$a"); mine; t2=$(safegen); mine
rec S1 rescue $t1; rec S1 safe_genesis $t2
# S2 attacker front-runs in the same block with terminal_owner; rescue auth signed for the next nonce
reset; n=$(N); a=$(auth $((n+1))); t0=$(term attacker-kill terminal_owner $n); t1=$(rescue "$a"); mine; t2=$(safegen); mine
rec S2 attacker_terminal $t0; rec S2 rescue $t1; rec S2 safe_genesis $t2
# S3 attacker anchors terminal_owner in the block after the rescue, before SAFE binds (same block as SAFE genesis)
reset; n=$(N); a=$(auth $n); t1=$(rescue "$a"); mine; t0=$(term attacker-kill terminal_owner $((n+1))); t2=$(safegen); mine
rec S3 rescue $t1; rec S3 attacker_terminal $t0; rec S3 safe_genesis $t2
# S4 defender anchors terminal_incident first, then rescues (no fleet recovery authority)
reset; n=$(N); t0=$(term defender-incident terminal_incident $n); mine; a=$(auth $((n+1))); t1=$(rescue "$a"); mine; t2=$(safegen); mine
rec S4 defender_terminal $t0; rec S4 rescue $t1; rec S4 safe_genesis $t2
# S5 attacker front-run with a plain EOA tx while the rescue auth was pre-signed for the current nonce
reset; n=$(N); a=$(auth $n); t0=$(term attacker-noise none $n); t1=$(rescue "$a"); mine
rec S5 attacker_tx $t0; rec S5 rescue $t1
echo "{\"S5_owner_after\":\"$(cast call $REG 'ownerOf(uint256)(address)' 1 --rpc-url $RPC)\"}" > /w/out/s5.json
echo done
