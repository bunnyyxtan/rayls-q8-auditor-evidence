# Q8 evidence: can an auditor read on-chain payments that competitors can't?

Scripts, logs and data behind the Rayls ambassador Deep Answer "How can a company let auditors see its on-chain payments but hide them from competitors?" (December 2026, week 2). All checks ran on 10 December 2026.

**Read the article:** [How can a company let auditors see its on-chain payments but hide them from competitors?](https://medium.com/@bunnyyxtan/let-auditors-see-on-chain-payments-hide-them-from-competitors-dce1d6671031) (Medium, 10 December 2026). Also on [Binance Square](https://www.binance.com/en/square/post/397384206635356).

**Short answer.** A company paying suppliers in stablecoins on a public chain shows every amount, counterparty and payment date to competitors. As of December 2026 it has four ways to hide them while an auditor still reads them. It can run its own permissioned chain (Rayls Sovereign, ZKsync Prividium), join a network that shares each transaction only with its parties (Canton, a Rayls Private Network), encrypt amounts on a public chain (Solana confidential balances, Zama's ERC-7984 tokens), or pay through a shielded pool with an auditor built in (Rayls Enygma Public, a testnet pilot, and Starknet Privacy). The options differ in who picks the auditor and in what a competitor can still see.

## The four options, side by side

From each project's own docs, as of 10 December 2026. Sources are in the article.

| Option | Examples | Who picks the auditor | What the auditor reads | What a competitor still sees | Status |
|---|---|---|---|---|---|
| Own permissioned chain | Rayls Sovereign, ZKsync Prividium | The chain's operator (one institution for Sovereign) | What the operator grants. Prividium has scoped roles | Nothing on the chain. Prividium posts state roots and proofs to Ethereum | Not stated on the cited pages |
| Network that shares each transaction only with its parties | Canton, Rayls Private Network | Canton: contract parties name observers. Rayls: the network operator holds the audit key | Canton: contracts it observes. Rayls: every transfer that crosses the Hub, no scoped keys | Canton: nothing it isn't entitled to. Rayls: listed participants, not amounts | Not stated on the cited pages |
| Encrypted amounts on a public chain | Solana confidential balances, Zama ERC-7984 | Solana: the token's authority sets an optional global auditor key. Both: holders can share their own key | Amounts for the token or accounts covered | Accounts, owners, counterparties, timing | Both say mainnet |
| Shielded pool with a built-in auditor | Rayls Enygma Public, Starknet Privacy | The deployment or protocol | Enygma Public: every shielded payment in the deployment. Starknet: users under a lawful request, per its docs | That a payment happened and deposits. Enygma Public withdrawals show recipient and amount | Enygma Public testnet pilot. Starknet says mainnet |

## Check 1. Auditor and outsider on Rayls' public Enygma code (local chain)

Code: [raylsnetwork/Enygma](https://github.com/raylsnetwork/Enygma) at commit `a2f3930b574609e384463b1510ef6755fcc4de03` (5 Dec 2026), module `enygma_retail_payments`. The Enygma code is not copied here; `setup.sh` clones it.

| Test | Result | Log |
|---|---|---|
| Rayls `TestAuditorViewKeyRecovery`, unchanged | PASS. Auditor recovers both escrowed view keys from the registry; tampered ciphertext rejected | [log](local-auditor/logs/test-TestAuditorViewKeyRecovery.txt) |
| Rayls `TestAuditedPaymentViaRelayer`, unchanged | PASS. Alice pays Bob 30 through the relayer; auditor decrypts Bob's note, amount 30 | [log](local-auditor/logs/test-TestAuditedPaymentViaRelayer.txt) |
| `TestCompetitorCannotReadPayment` (test 05 plus steps 12b, 12c from [`make_payment_competitor.sh`](local-auditor/make_payment_competitor.sh)) | PASS. On-chain `Payment` event data (1,088 and 92 bytes) equals what was scanned; auditor decrypts 30 from it; a fresh outsider key finds 0 notes | [log](local-auditor/logs/test-TestCompetitorCannotReadPayment.txt) |
| [`TestCompetitorCannotOpenEscrow`](local-auditor/competitor_test.go) | PASS. Only the auditor key opens Alice's escrowed view key; an unrelated key and Bob's view key fail | [log](local-auditor/logs/test-TestCompetitorCannotOpenEscrow.txt) |

Full record: [RUN.md](local-auditor/RUN.md). Plan: [PLAN.md](local-auditor/PLAN.md), written before the first run but not published beforehand; steps 12b and 12c were added after the first runs.

Limits: local Hardhat chain (chain ID 1337) with keys I generated, not the Rayls testnet auditor or deployed contracts. Tests who can decrypt, not timing, network data or the public edges.

Reproduce (Linux or WSL with Go, Node 22, git, curl): `bash local-auditor/run-linux.sh TestCompetitorCannotReadPayment 1`. `run-linux.sh` has my local paths at the top; change `WIN` and `DST` to yours.

## Check 2. Edges of the Enygma Public testnet

[`edge_collect.py`](edge_collect.py) pulls token transfers and logs for the USDr, RLS and shared vaults and the registry from the Rayls testnet explorer API (chain 7295799), read-only. [`edge_summary.py`](edge_summary.py) prints the counts: [summary.txt](data/edges-2026-12-10T07-44Z/summary.txt), with [meta.json](data/edges-2026-12-10T07-44Z/meta.json) for the block and time. [`registrations_daily.py`](registrations_daily.py) prints daily and cumulative registrations and the size of each registration's `mlKemAuditCt` field, the data behind the article's registrations chart: [registrations_daily.txt](data/edges-2026-12-10T07-44Z/registrations_daily.txt). The raw pulls are not included because they list every registered username; rerun the collector to get them.

Limits: one Rayls-run endpoint, no independent node; no linking of deposits to withdrawals was tested.

## Check 3. Solana stablecoin auditor settings

[Raw `getAccountInfo` responses](data/solana-mints-2026-12-10T07-44-26Z.json) for PYUSD and USDG from `https://api.mainnet-beta.solana.com`, slot 479,720,072. Both show `confidentialTransferMint` with `auditorElgamalPubkey: null` and `autoApproveNewAccounts: false`. Token settings only; no confidential transfer was sent or found.
