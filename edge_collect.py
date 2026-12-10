"""Read-only collector: public entry/exit edges of Enygma Public testnet vaults.

Saves raw explorer API pages for:
  - ERC-20 token transfers into/out of each vault (shields show as transfers in)
  - vault logs (PartialWithdrawal = unshield, with recipient and amount)
  - registry logs (UserRegistered / UsernameSet: address <-> username)
Checks the chain ID first and refuses any other chain.
Usage: python edge_collect.py <outdir>
"""
import json, os, sys, time, urllib.request

EXPLORER = "https://testnet-explorer.rayls.com/api/v2"
RPC = "https://testnet-rpc.rayls.com"
EXPECTED_CHAIN_ID = 7295799
TARGETS = {
    "usdr_vault": "0x1Edb224cf8637F92efaDAF47Ef9e70C044D75584",
    "rls_vault": "0x97b5d78DBe06D8c8c843f87b5Aa2d8587b890795",
    "shared_vault": "0x9C5Ad5e5Ea5b5910E7fD1E1CC7b70ce0e4bF06c2",
    "registry": "0xA473291FFb33e2276F364fAE169f03c4406719e9",
}
UA = {"User-Agent": "Mozilla/5.0", "Content-Type": "application/json"}


def http(url, body=None):
    last = None
    for attempt in range(5):
        try:
            req = urllib.request.Request(url, data=body, headers=UA)
            return json.load(urllib.request.urlopen(req, timeout=60))
        except Exception as e:  # retry transient explorer errors
            last = e
            time.sleep(2 + attempt * 2)
    raise last


def chain_guard():
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "eth_chainId", "params": []}).encode()
    got = int(http(RPC, body)["result"], 16)
    if got != EXPECTED_CHAIN_ID:
        sys.exit(f"refusing: chain id {got} != {EXPECTED_CHAIN_ID}")
    block = int(http(RPC, json.dumps({"jsonrpc": "2.0", "id": 2, "method": "eth_blockNumber", "params": []}).encode())["result"], 16)
    return got, block


def collect(path_suffix, out_file):
    items, params, pages = [], "", 0
    while True:
        d = http(f"{EXPLORER}{path_suffix}{params}")
        items.extend(d.get("items", []))
        pages += 1
        nxt = d.get("next_page_params")
        if not nxt:
            break
        params = "?" + "&".join(f"{k}={v}" for k, v in nxt.items())
    with open(out_file, "w", encoding="utf8") as f:
        json.dump(items, f)
    return len(items), pages


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    chain_id, block = chain_guard()
    meta = {"chain_id": chain_id, "rpc_block_at_start": block,
            "started_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}
    for name, addr in TARGETS.items():
        if name != "registry":
            n, p = collect(f"/addresses/{addr}/token-transfers", f"{out}/{name}_token_transfers.json")
            meta[f"{name}_token_transfers"] = n
            print(name, "token transfers", n, "pages", p, flush=True)
        n, p = collect(f"/addresses/{addr}/logs", f"{out}/{name}_logs.json")
        meta[f"{name}_logs"] = n
        print(name, "logs", n, "pages", p, flush=True)
    meta["finished_utc"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    with open(f"{out}/meta.json", "w") as f:
        json.dump(meta, f, indent=1)
    print(json.dumps(meta, indent=1))


if __name__ == "__main__":
    main()
