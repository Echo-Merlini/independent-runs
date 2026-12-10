#!/bin/sh
# Inside the Foundry container, --network none. Local anvil (Prague) only, anvil's public test keys.
set -eu
export PATH="/w/bin:$PATH" FOUNDRY_DISABLE_NIGHTLY_WARNING=1 FOUNDRY_OFFLINE=true HOME=/w/home
mkdir -p /w/out
cd /w/repo
forge build --offline >/w/out/build.txt 2>&1 || { cat /w/out/build.txt; exit 1; }
anvil --hardfork prague --port 8545 --silent >/dev/null 2>&1 &
RPC=http://127.0.0.1:8545
for i in 1 2 3 4 5 6 7 8 9 10; do cast block-number --rpc-url $RPC >/dev/null 2>&1 && break; sleep 1; done
SPONSOR_PK=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
EOA_PK=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d
SAFE_PK=0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a
SETUP_PK=0x7c852118294e51e653712a81e05800f419141751be58f605c371e15141b007a6   # deploys mocks, so the sponsor's nonce is untouched
EOA=$(cast wallet address $EOA_PK); SAFE=$(cast wallet address $SAFE_PK); SPONSOR=$(cast wallet address $SPONSOR_PK)
dep() { forge create --offline --broadcast --rpc-url $RPC --private-key $SETUP_PK "$@" 2>/dev/null | awk '/Deployed to/{print $3}'; }
REG=$(dep contracts/Mocks.sol:Registry721); SWP=$(dep contracts/Mocks.sol:Sweeper)
cast send --rpc-url $RPC $REG "mint(address,uint256)" $EOA 1 --private-key $SETUP_PK >/dev/null
# the compromise: EOA delegated to the sweeper (sent by the setup key, so the EOA's nonce is the auth's)
cast send --rpc-url $RPC $(cast wallet address $SETUP_PK) --auth $(cast wallet sign-auth $SWP --private-key $EOA_PK --nonce $(cast nonce $EOA --rpc-url $RPC) --chain 31337 --rpc-url $RPC) --private-key $SETUP_PK >/dev/null
cat > /w/out/setup.json <<EOF
{"eoa":"$EOA","safe":"$SAFE","sponsor":"$SPONSOR","registry":"$REG","sweeper":"$SWP","eoa_code":"$(cast code $EOA --rpc-url $RPC)","eoa_pk":"$EOA_PK","sponsor_pk":"$SPONSOR_PK"}
EOF
echo "setup: EOA $(cast code $EOA --rpc-url $RPC | cut -c1-10)… owner(1)=$(cast call $REG 'ownerOf(uint256)(address)' 1 --rpc-url $RPC)"
node /w/exec.mjs
