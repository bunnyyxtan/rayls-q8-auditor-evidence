#!/usr/bin/env bash
# Copy the clone to the Linux disk for speed, then run run.sh there. Logs stay on the Windows side.
set -euo pipefail
WIN=/mnt/c/Bunnyy/Hackathons/rayls/dec-week-02/local-auditor
DST="$HOME/decweek02-local-auditor"
mkdir -p "$DST"
# stop only our own leftover node (exact args from run.sh), never other 8545 users
pkill -f 'hardhat node --hostname 127.0.0.1 --port 8545' && sleep 2 || true
pkill -f '/gnark_server$' || true; pkill -f '/relayer$' || true
rsync -a --delete --exclude node_modules "$WIN/Enygma/" "$DST/Enygma/"
echo "copied to $DST/Enygma, commit $(git -C "$DST/Enygma" log -1 --format=%h)"
bash "$WIN/fetch_vks.sh" | tee "$WIN/logs/fetch_vks.txt"
E="$DST/Enygma" LOG="$WIN/logs" TEST="${1:-TestAuditorViewKeyRecovery}" FULL="${2:-0}" bash "$WIN/run.sh"
