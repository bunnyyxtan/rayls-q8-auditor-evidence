#!/usr/bin/env bash
# Local-only run of Rayls' auditor test. Hardhat node on 127.0.0.1:8545, chain 31337.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
E="${E:-$HERE/Enygma}"
LOG="${LOG:-$HERE/logs}"; mkdir -p "$LOG"
export GOTOOLCHAIN=auto
stamp() { date -u +%Y-%m-%dT%H:%M:%SZ; }

echo "$(stamp) start" | tee "$LOG/run.txt"
if ss -ltn | grep -q ':8545 '; then echo "port 8545 busy, refusing" | tee -a "$LOG/run.txt"; exit 1; fi

cd "$E/enygma_dvp"
echo "$(stamp) npm ci" | tee -a "$LOG/run.txt"
npm ci --no-audit --no-fund > "$LOG/npm-ci.txt" 2>&1 || { echo "npm ci failed" | tee -a "$LOG/run.txt"; tail -20 "$LOG/npm-ci.txt"; exit 1; }

echo "$(stamp) hardhat node" | tee -a "$LOG/run.txt"
# the node ran out of heap at Node's ~2 GB default during init; WSL has ~6 GB free
NODE_OPTIONS=--max-old-space-size=4096 nohup npx hardhat node --hostname 127.0.0.1 --port 8545 > "$LOG/hardhat-node.txt" 2>&1 &
echo $! > "$LOG/hardhat.pid"
for i in $(seq 1 60); do
  CID=$(curl -s -X POST -H 'Content-Type: application/json' --data '{"jsonrpc":"2.0","id":1,"method":"eth_chainId","params":[]}' http://127.0.0.1:8545 | sed -n 's/.*"result":"\(0x[0-9a-f]*\)".*/\1/p')
  [ -n "$CID" ] && break; sleep 2
done
echo "$(stamp) chain id $CID" | tee -a "$LOG/run.txt"
# enygma_dvp/hardhat.config.js sets chainId 1337; Hardhat's default is 31337.
case "$CID" in 0x539|0x7a69) ;; *) echo "not a local hardhat chain (want 0x539 or 0x7a69), refusing" | tee -a "$LOG/run.txt"; exit 1;; esac

cd "$E/enygma_retail_payments"
echo "$(stamp) go version: $(go version)" | tee -a "$LOG/run.txt"
echo "$(stamp) setup.sh" | tee -a "$LOG/run.txt"
bash setup.sh > "$LOG/setup.txt" 2>&1 || { echo "setup.sh failed" | tee -a "$LOG/run.txt"; tail -40 "$LOG/setup.txt"; exit 1; }
# check that setup produced its deploy receipts before going on
[ -f build/receipts.json ] || { echo "deploy wrote no build/receipts.json, stopping" | tee -a "$LOG/run.txt"; tail -25 "$LOG/setup.txt"; exit 1; }
echo "$(stamp) receipts ok" | tee -a "$LOG/run.txt"

if [ "${FULL:-0}" = 1 ]; then
  # gnark prover + relayer, started the way shield_demo/run.sh starts them (demo/dev settings).
  # The relayer's dev key is read from Rayls' own demo script at run time, never written here.
  BIN="$(mktemp -d)"
  RELAYER_KEY=$(sed -n 's/^RELAYER_KEY=//p' shield_demo/run.sh | head -1)
  receipt_addr() { python3 -c "import json; print(json.load(open('build/receipts.json'))['$1']['contractAddress'])"; }
  (cd gnark_circuits && go build -o "$BIN/gnark_server" ./cmd/server) > "$LOG/build-gnark.txt" 2>&1 || { echo "gnark build failed" | tee -a "$LOG/run.txt"; exit 1; }
  (cd gnark_circuits && nohup "$BIN/gnark_server" > "$LOG/gnark-server.txt" 2>&1 &)
  (cd relayer && go build -o "$BIN/relayer" .) > "$LOG/build-relayer.txt" 2>&1 || { echo "relayer build failed" | tee -a "$LOG/run.txt"; exit 1; }
  (cd relayer && RELAYER_PRIVATE_KEY="$RELAYER_KEY" RELAYER_API_KEY=test-api-key-dev-only \
     RELAYER_FEE_SPEND_PRIVATE_KEY=123456789 RELAYER_MIN_FEE=1 \
     RELAYER_FEE_NOTES_PATH="$E/enygma_retail_payments/build/relayer_fee_notes.jsonl" \
     RELAYER_REGISTRY_SPEND_LIMIT_WEI=1000000000000000000 RELAYER_REGISTRY_GAS_PRICE_WEI=1000000000 \
     RELAYER_REGISTRY_SPEND_PATH="$E/enygma_retail_payments/build/relayer_registry_spend.jsonl" \
     RELAYER_TAG_REGISTRY_ADDR="$(cd .. && receipt_addr TagRegistry)" \
     RELAYER_TAG_CHANNEL_REGISTRY_ADDR="$(cd .. && receipt_addr TagChannelRegistry)" \
     nohup "$BIN/relayer" > "$LOG/relayer.txt" 2>&1 &)
  for port in 8082 8090; do
    for i in $(seq 1 90); do ss -ltn | grep -q ":$port " && break; sleep 2; done
    ss -ltn | grep -q ":$port " && echo "$(stamp) port $port up" | tee -a "$LOG/run.txt" || { echo "port $port never came up" | tee -a "$LOG/run.txt"; tail -20 "$LOG/gnark-server.txt" "$LOG/relayer.txt"; exit 1; }
  done
fi

cd test
TEST="${TEST:-TestAuditorViewKeyRecovery}"
echo "$(stamp) go version in test/: $(go version)" | tee -a "$LOG/run.txt"
# my own check lives outside Rayls' tree; copy it in next to their tests
cp "$HERE/competitor_test.go" ./zz_competitor_test.go
bash "$HERE/make_payment_competitor.sh" >> "$LOG/run.txt" 2>&1 || { echo "generator failed" | tee -a "$LOG/run.txt"; exit 1; }
echo "$(stamp) go test $TEST" | tee -a "$LOG/run.txt"
CC=/usr/bin/clang go test -run "^${TEST}\$" -v -count=1 -timeout 300s > "$LOG/test-$TEST.txt" 2>&1
echo "$(stamp) test exit $?" | tee -a "$LOG/run.txt"
# "PASS" with "no tests to run" is not a pass: require this test's own PASS line
grep -q -- "^--- PASS: $TEST " "$LOG/test-$TEST.txt" && echo "$(stamp) $TEST: PASS line present" | tee -a "$LOG/run.txt" || echo "$(stamp) $TEST: NO PASS LINE" | tee -a "$LOG/run.txt"
tail -40 "$LOG/test-$TEST.txt"
echo "$(stamp) hardhat left running, pid $(cat "$LOG/hardhat.pid")" | tee -a "$LOG/run.txt"
