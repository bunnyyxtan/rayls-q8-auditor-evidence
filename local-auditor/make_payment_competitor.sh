#!/usr/bin/env bash
# Builds zz_competitor_payment_test.go from Rayls' unchanged 05_auditor_relayer_test.go:
# same flow under a new test name, plus added steps right after Rayls' step 12:
#  12b. read the payment back from the on-chain Payment event data (not the prover
#       output), check it equals what Rayls' steps scanned, and have the auditor's
#       recovered key decrypt it;
#  12c. a fresh outsider view key (a competitor who reads the chain and knows Bob's
#       public spend key from the registry) scans the same on-chain event.
# Rayls' own file is not edited. Run from enygma_retail_payments/test.
# ASCII only on purpose: the insertion point is the line that logs Bob's key result.
set -euo pipefail
SRC=05_auditor_relayer_test.go
OUT=zz_competitor_payment_test.go
export A1="Bob's key   "
export A2="len(bobAuditNotes))"
n=$(grep -F "$A1" "$SRC" | grep -cF "$A2" || true)
[ "$n" = 1 ] || { echo "insertion line found $n times in $SRC, want 1"; exit 1; }
export BLOCK=$(cat <<'GOBLOCK'

	// --- Added by the week-2 check. Read the payment back from the chain log, not
	// from the prover's output, then let the auditor and an outsider scan it. ---
	t.Log("Step 12b - rebuild the payment note from the on-chain Payment event data")
	abiBytes := func(d []byte, slot int) []byte {
		off := new(big.Int).SetBytes(d[slot*32 : slot*32+32]).Int64()
		n := new(big.Int).SetBytes(d[off : off+32]).Int64()
		return d[off+32 : off+32+n]
	}
	var chainEvents []dvpcore.OnChainErc20Event
	for _, lg := range txReceipt.Logs {
		if lg.Topics[0] != paymentSig {
			continue
		}
		chainEvents = append(chainEvents, dvpcore.OnChainErc20Event{
			Commitment: lg.Topics[2].Big(),
			CipherText: abiBytes(lg.Data, 0),
			EncTxData:  abiBytes(lg.Data, 1),
		})
	}
	if len(chainEvents) != 1 {
		t.Fatalf("expected 1 Payment event in the relayed tx, got %d", len(chainEvents))
	}
	if !bytes.Equal(chainEvents[0].CipherText, paymentResult.CipherText) || !bytes.Equal(chainEvents[0].EncTxData, paymentResult.EncTxData) {
		t.Fatalf("on-chain Payment event data differs from the prover output")
	}
	t.Logf("  on-chain event: cipherText %d bytes, encTxData %d bytes, equal to what the test scanned", len(chainEvents[0].CipherText), len(chainEvents[0].EncTxData))

	chainAud, cerr := dvpcore.ScanForErc20Notes(recoveredBobDK, bobAuditSpendKey, chainEvents)
	if cerr != nil || len(chainAud) != 1 || chainAud[0].Amount.Cmp(paymentAmt) != 0 {
		t.Fatalf("auditor scan of the on-chain event: %v, %d notes", cerr, len(chainAud))
	}
	t.Logf("  auditor, from the on-chain event -> 1 note, amount=%s", chainAud[0].Amount)

	t.Log("Step 12c - outsider: a fresh view key, plus Bob's public spend key, scans the on-chain event")
	outsider, oerr := rpcore.NewViewKeyPair()
	if oerr != nil {
		t.Fatalf("outsider key: %v", oerr)
	}
	outNotes, oerr := dvpcore.ScanForErc20Notes(outsider.DecapsKey, bobAuditSpendKey, chainEvents)
	if oerr != nil {
		t.Logf("  outsider scan returned an error: %v", oerr)
	}
	if len(outNotes) != 0 {
		t.Fatalf("outsider key decrypted %d note(s) from Bob's payment", len(outNotes))
	}
	t.Logf("  outsider key -> %d notes", len(outNotes))
GOBLOCK
)
awk '
  { sub(/func TestAuditedPaymentViaRelayer\(/, "func TestCompetitorCannotReadPayment(") ; print }
  index($0, ENVIRON["A1"]) && index($0, ENVIRON["A2"]) { print ENVIRON["BLOCK"] }
' "$SRC" > "$OUT"
grep -q 'Step 12c' "$OUT" && grep -q 'func TestCompetitorCannotReadPayment(' "$OUT" && echo "generated $OUT from $SRC"
