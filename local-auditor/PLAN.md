# Plan: can the auditor open a record, and can a competitor?

Written 10 Dec 2026, before any code is downloaded or run.

## Question

Enygma Public's docs say each account's view key is encrypted to the deployment's auditor at registration, and that the auditor can read every shielded payment. Can I show that flow working with Rayls' own open-source code, and show that a party without the auditor key (a "competitor") cannot open the same record?

## Setup

- Code: github.com/raylsnetwork/Enygma, folders `enygma_dvp` and `enygma_retail_payments`, at the commit recorded in `RUN.md` when cloned.
- Chain: a local Hardhat node only. No Rayls testnet, no mainnet, no real funds, no new testnet accounts.
- Keys: every key is generated locally by the test. None of them is the Rayls testnet auditor key.

## Checks

1. Rayls' own test `TestAuditorViewKeyRecovery` (`enygma_retail_payments/test/04_auditor_test.go`) runs unchanged and passes: users register with audit ciphertexts, the auditor reads them back from the registry contract and recovers each user's view key, and a tampered ciphertext is rejected.
2. Competitor check, added by me in a separate file next to the test, not by editing Rayls' code: a second, independently generated ML-KEM-768 key (the competitor) tries `AuditorDecryptViewKey` on the same on-chain ciphertexts. Expected: it fails.
3. If time allows: the shield demo's audit view (`shield_demo/engine/audit.go`) decrypts a payment record end to end.

## What would count against the docs

- Check 1 fails for a reason that is not my setup.
- Check 2 succeeds, meaning a non-auditor key opens the record.

Either result goes to a moderator by DM first, not into the article.

## Limits, stated before running

- A local run of the open-source code. It does not show what the Rayls testnet auditor holds or does, or that the deployed contracts match this commit.
- It tests key escrow and decryption, not timing, metadata or network-level privacy.
- Time box: about 3 hours. If it does not run, I record why and drop it.
