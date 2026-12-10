#!/usr/bin/env bash
# Sparse-clone the two Enygma folders and record versions. Run from WSL.
set -euo pipefail
cd "$(dirname "$0")"
echo "== port 8545 in use?"
if ss -ltn | grep -q ':8545 '; then ss -ltnp | grep ':8545 ' || true; echo "PORT_8545_BUSY"; else echo "PORT_8545_FREE"; fi
if [ ! -d Enygma ]; then
  git clone --filter=blob:none --no-checkout --depth 1 https://github.com/raylsnetwork/Enygma.git
  cd Enygma
  git sparse-checkout init --cone
  git sparse-checkout set enygma_dvp enygma_retail_payments enygma_gnark_shared
  git checkout
  cd ..
fi
echo "== commit"; git -C Enygma log -1 --format='%H %cI'
du -sh Enygma
echo "== go.mod go lines"; grep -h '^go \|^toolchain' Enygma/enygma_retail_payments/test/go.mod Enygma/enygma_retail_payments/src/go.mod Enygma/enygma_dvp/src/go.mod 2>/dev/null || true
echo "== enygma_dvp package.json"; head -40 Enygma/enygma_dvp/package.json 2>/dev/null || ls Enygma/enygma_dvp
