"""Daily and cumulative Enygma Public testnet registrations, and the size of each
registration's ML-KEM audit field (data behind article image 07-registrations).

Reads registry_logs.json written by edge_collect.py. Prints counts only, no addresses.
Usage: python registrations_daily.py <edges-dir>
"""
import collections
import json
import sys


def main():
    with open(f"{sys.argv[1]}/registry_logs.json", encoding="utf8") as f:
        logs = json.load(f)
    per_day = collections.Counter()
    ct_sizes = collections.Counter()
    for log in logs:
        dec = log.get("decoded") or {}
        if (dec.get("method_call") or "").split("(")[0] != "UserRegistered":
            continue
        per_day[log["block_timestamp"][:10]] += 1
        params = {p["name"]: p["value"] for p in dec.get("parameters", [])}
        ct = params.get("mlKemAuditCt") or "0x"
        ct_sizes[(len(ct) - 2) // 2] += 1

    total = 0
    print("date        new  cumulative")
    for day in sorted(per_day):
        total += per_day[day]
        print(f"{day}  {per_day[day]:>3}  {total:>4}")
    print(f"\nUserRegistered events: {total}")
    for size, n in sorted(ct_sizes.items()):
        print(f"mlKemAuditCt of {size:,} bytes: {n}")


if __name__ == "__main__":
    main()
