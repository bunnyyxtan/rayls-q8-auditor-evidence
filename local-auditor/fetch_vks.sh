#!/usr/bin/env bash
# Replace Git LFS pointer files for the verifying keys with the real files,
# fetched from GitHub's LFS media endpoint, and check each one against the
# sha256 oid in its pointer. Proving keys (*PK.key) are left as pointers.
set -euo pipefail
E="$HOME/decweek02-local-auditor/Enygma"
COMMIT=$(git -C "$E" rev-parse HEAD)
DIR=enygma_retail_payments/gnark_circuits/scripts/keys
cd "$E"
for p in $(git ls-files "$DIR" | grep '\.key$'); do
  if head -c 40 "$p" | grep -q 'git-lfs'; then
    oid=$(sed -n 's/^oid sha256://p' "$p")
    curl -sSfL "https://media.githubusercontent.com/media/raylsnetwork/Enygma/$COMMIT/$p" -o "$p.dl"
    got=$(sha256sum "$p.dl" | cut -d' ' -f1)
    if [ "$got" = "$oid" ]; then mv "$p.dl" "$p"; echo "ok  $(stat -c %s "$p") bytes  $p"; else echo "HASH MISMATCH $p"; rm -f "$p.dl"; exit 1; fi
  else
    echo "already real  $p"
  fi
done
