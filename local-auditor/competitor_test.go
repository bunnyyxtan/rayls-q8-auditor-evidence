package tests

// TestCompetitorCannotOpenEscrow is my own check, added next to Rayls'
// 04_auditor_test.go without changing it. It uses only Rayls' exported calls.
//
// On a fresh local Hardhat node it registers Alice and Bob with their view
// keys escrowed to an auditor, reads Alice's escrow back from UserRegistry,
// and tries to open it with three keys:
//
//  1. the auditor's key           -> expected to recover Alice's view key
//  2. an unrelated ML-KEM-768 key  -> a "competitor" outside the pool; expected to fail
//  3. Bob's own view key           -> a registered member of the same pool; expected to fail
//
// Run on a fresh node:
//
//	cd test && CC=/usr/bin/clang go test -run TestCompetitorCannotOpenEscrow -v -count=1

import (
	"bytes"
	"strings"
	"testing"

	rpcore "github.com/raylsnetwork/enygma_retail_payments/src/core"

	"github.com/ethereum/go-ethereum/common"
)

func TestCompetitorCannotOpenEscrow(t *testing.T) {
	if !chainAvailable() {
		t.Skip("hardhat node not available")
	}
	client := mustDial(t)
	defer client.Close()
	registryAddr := common.HexToAddress(loadOnchainReceipts(t)["UserRegistry"].ContractAddress)
	aliceAuth := hardhatAuth(t, client)
	bobAuth := hardhatBobAuth(t, client)

	auditor, err := rpcore.NewAuditorKeyPair()
	if err != nil {
		t.Fatalf("auditor key: %v", err)
	}
	competitor, err := rpcore.NewAuditorKeyPair()
	if err != nil {
		t.Fatalf("competitor key: %v", err)
	}
	if bytes.Equal(auditor.EncapsKey, competitor.EncapsKey) {
		t.Fatal("auditor and competitor keys are identical")
	}
	t.Logf("auditor and competitor: two independent ML-KEM-768 keys (%d-byte public keys)", len(auditor.EncapsKey))

	aliceSpend, err := rpcore.NewSpendKeyPair()
	if err != nil {
		t.Fatalf("alice spend key: %v", err)
	}
	aliceView, err := rpcore.NewViewKeyPair()
	if err != nil {
		t.Fatalf("alice view key: %v", err)
	}
	bobSpend, err := rpcore.NewSpendKeyPair()
	if err != nil {
		t.Fatalf("bob spend key: %v", err)
	}
	bobView, err := rpcore.NewViewKeyPair()
	if err != nil {
		t.Fatalf("bob view key: %v", err)
	}

	aMl, aAes, err := rpcore.EncryptViewKeyForAuditor(auditor.EncapsKey, aliceView.DecapsKey)
	if err != nil {
		t.Fatalf("escrow alice: %v", err)
	}
	bMl, bAes, err := rpcore.EncryptViewKeyForAuditor(auditor.EncapsKey, bobView.DecapsKey)
	if err != nil {
		t.Fatalf("escrow bob: %v", err)
	}
	if err := rpcore.Register(client, aliceAuth, registryAddr, aliceSpend.PublicKey, aliceView.EncapsKey, aMl, aAes,
		attest(t, client, registryAddr, auditor, aliceAuth.From, aliceSpend.PublicKey, aliceView.EncapsKey, aMl, aAes)); err != nil {
		if strings.Contains(err.Error(), "AlreadyRegistered") || strings.Contains(err.Error(), "45ed80e9") {
			t.Skip("needs a fresh Hardhat node")
		}
		t.Fatalf("register alice: %v", err)
	}
	if err := rpcore.Register(client, bobAuth, registryAddr, bobSpend.PublicKey, bobView.EncapsKey, bMl, bAes,
		attest(t, client, registryAddr, auditor, bobAuth.From, bobSpend.PublicKey, bobView.EncapsKey, bMl, bAes)); err != nil {
		t.Fatalf("register bob: %v", err)
	}
	t.Logf("registered Alice %s and Bob %s with escrows to the auditor", aliceAuth.From.Hex(), bobAuth.From.Hex())

	gotMl, gotAes, err := rpcore.LookupAuditCiphertexts(client, registryAddr, aliceAuth.From)
	if err != nil {
		t.Fatalf("read alice escrow: %v", err)
	}
	t.Logf("Alice's escrow read from UserRegistry: mlKemCt %d bytes, aesCt %d bytes", len(gotMl), len(gotAes))

	// 1. auditor
	dk, err := rpcore.AuditorDecryptViewKey(auditor.DecapsKey, gotMl, gotAes)
	if err != nil {
		t.Fatalf("auditor could not open Alice's escrow: %v", err)
	}
	if !bytes.Equal(dk.EncapsulationKey().Bytes(), aliceView.EncapsKey) {
		t.Fatal("auditor recovered a key that is not Alice's view key")
	}
	t.Log("1. auditor key: opened, recovered Alice's view key (matches her registered public view key)")

	// 2. competitor outside the pool
	if _, err := rpcore.AuditorDecryptViewKey(competitor.DecapsKey, gotMl, gotAes); err == nil {
		t.Fatal("competitor key opened Alice's escrow")
	} else {
		t.Logf("2. competitor key: refused (%v)", err)
	}

	// 3. Bob, a registered member, using his own view key
	if _, err := rpcore.AuditorDecryptViewKey(bobView.DecapsKey, gotMl, gotAes); err == nil {
		t.Fatal("Bob's view key opened Alice's escrow")
	} else {
		t.Logf("3. Bob's own view key: refused (%v)", err)
	}
	t.Log("=== ONLY THE AUDITOR KEY OPENED THE ESCROW ===")
}
