"""Descriptive counts from the saved Enygma Public testnet edge data (edge_collect.py output).

Only counts that can be stated exactly: registrations, unshields confirmed by
PartialWithdrawal events, and token transfers into vaults grouped by sender type.
No amount pairing, no third-party addresses printed.
Usage: python edge_summary.py <edges-dir>
"""
import collections
import json
import sys

VAULTS = {
    "usdr_vault": "0x1edb224cf8637f92efadaf47ef9e70c044d75584",
    "rls_vault": "0x97b5d78dbe06d8c8c843f87b5aa2d8587b890795",
    "shared_vault": "0x9c5ad5e5ea5b5910e7fd1e1cc7b70ce0e4bf06c2",
}
RELAYER = "0xa5f0c684eb49866a9f62f901cd85f98a19da0ac8"


def load(d, name):
    with open(f"{d}/{name}", encoding="utf8") as f:
        return json.load(f)


def event_name(log):
    return ((log.get("decoded") or {}).get("method_call") or "?").split("(")[0]


def main():
    d = sys.argv[1]
    meta = load(d, "meta.json")
    print(f"chain {meta['chain_id']}, RPC block at start {meta['rpc_block_at_start']}, pulled {meta['started_utc']} to {meta['finished_utc']}")

    users = set()
    for log in load(d, "registry_logs.json"):
        if event_name(log) == "UserRegistered":
            p = {x["name"]: x for x in log["decoded"]["parameters"]}
            users.add(p["user"]["value"].lower())
    print(f"registered accounts (distinct UserRegistered.user): {len(users)}")

    times = []
    for v, addr in VAULTS.items():
        tt = load(d, f"{v}_token_transfers.json")
        logs = load(d, f"{v}_logs.json")
        times += [t["timestamp"] for t in tt]
        pw_tx = {l["transaction_hash"] for l in logs if event_name(l) == "PartialWithdrawal"}
        outs = [t for t in tt if t["from"]["hash"].lower() == addr]
        ins = [t for t in tt if t["to"]["hash"].lower() == addr]
        out_pw = [t for t in outs if t["transaction_hash"] in pw_tx]
        in_rel = [t for t in ins if t["from"]["hash"].lower() == RELAYER]
        in_user = [t for t in ins if t["from"]["hash"].lower() != RELAYER]
        rel_amounts = collections.Counter(int(t["total"]["value"]) / 10 ** int(t["total"]["decimals"]) for t in in_rel)
        print(f"\n{v}")
        print(f"  outbound transfers {len(outs)}, of which in a PartialWithdrawal (unshield) tx: {len(out_pw)}; PartialWithdrawal events {len(pw_tx)}")
        print(f"  unshield recipients (distinct): {len({t['to']['hash'].lower() for t in out_pw})}")
        print(f"  inbound transfers {len(ins)}: from the relayer {len(in_rel)}, from other addresses {len(in_user)} ({len({t['from']['hash'].lower() for t in in_user})} distinct)")
        print(f"  relayer inbound amounts: {dict(rel_amounts.most_common(5))}")
        print(f"  tokens seen: {len({t['token'].get('symbol') for t in tt})}")
    print(f"\nwindow of vault token transfers: {min(times)} to {max(times)}")


if __name__ == "__main__":
    main()
