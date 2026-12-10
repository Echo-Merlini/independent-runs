#!/bin/sh
# How this run was executed (Synology NAS, Docker, no network). Inputs: Raul's ZIP (not redistributed here, see README)
# extracted to ./run, solc 0.8.25 static build at ./tools/solc-0.8.25, the unshare stand-in at ./tools/bin/unshare.
docker run --rm --network none --read-only --tmpfs /tmp:exec --cap-drop ALL --security-opt no-new-privileges \
  -e HOME=/tmp -e PATH=/tools/bin:/usr/local/bin:/usr/bin:/bin \
  -v "$PWD/run:/work" -v "$PWD/tools:/tools:ro" -w /work ghcr.io/foundry-rs/foundry:latest \
  'FORGE_BIN=forge SOLC_BIN=/tools/solc-0.8.25 ./run-offline.sh'
