#!/usr/bin/env python3
"""Feeds the on-chain positions from run.sh into the ERC-8373 #2339 checker (terminal_transfer_check.gate, pinned in
checker/PIN.txt). Standard library only. The authority of a terminal record is modelled with the candidate rule
"entitled if anchored by the owner before the transfer" ({entitled_if: before_transfer}); which key authenticates an
agent_terminal record is still open in #2339, so results under that rule are labelled as such."""
import json, sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "checker"))
import terminal_transfer_check as ttc

OUT = sys.argv[1] if len(sys.argv) > 1 else "out"
setup = json.load(open(f"{OUT}/setup.json"))
EOA, SAFE, REG, ANC = (setup[k].lower() for k in ("eoa", "safe", "registry", "anchor"))
T_TRANSFER = "0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef"
pad = lambda a: "0x" + a[2:].rjust(64, "0")

sc = {}
for line in open(f"{OUT}/receipts.txt"):
    s, label, js = line.split(" ", 2)
    sc.setdefault(s, []).append((label, json.loads(js)))

def pos(r, lg):
    return {"chainId": 31337, "blockNumber": int(r["blockNumber"], 16),
            "transactionIndex": int(r["transactionIndex"], 16), "logIndex": int(lg["logIndex"], 16)}

def kind_of(lg):
    return bytes.fromhex(lg["data"][2:66]).rstrip(b"\0").decode()

print(f"setup: EOA code {setup['eoa_code'][:8]}… (0xef0100 = delegated to the sweeper)")
expect = {"S1": ("admit", "verified"), "S2": ("refuse", "refuted"), "S3": ("admit", "verified"),
          "S4": ("refuse", "refuted")}
fails = 0 if setup["eoa_code"].startswith("0xef0100") else 1
if fails: print("!! setup did not delegate the EOA to the sweeper")
results = {}
for s, rows in sorted(sc.items()):
    print(f"\n== {s}")
    transfer, terms, binding = None, [], None
    for label, r in rows:
        if r is None:
            print(f"  {label:<18} NOT INCLUDED (dropped: its nonce or authorization no longer valid)")
            continue
        st = int(r["status"], 16)
        print(f"  {label:<18} block {int(r['blockNumber'],16)} tx {int(r['transactionIndex'],16)} status {st}")
        for lg in r["logs"]:
            if lg["address"].lower() == REG and lg["topics"][0] == T_TRANSFER and lg["topics"][1] == pad(EOA):
                transfer = {"position": pos(r, lg)}
            if lg["address"].lower() == ANC:
                k, sender = kind_of(lg), "0x" + lg["topics"][1][-40:]
                if k.startswith("terminal_"):
                    terms.append({"kind": k, "position": pos(r, lg),
                                  "authority": {"entitled_if": "before_transfer"} if sender == EOA else "refuted"})
                if k == "genesis" and sender == SAFE:
                    binding = {"position": pos(r, lg)}
    if transfer is None:
        print("  rescue: NO Transfer — the identity stayed with the compromised EOA")
        results[s] = "no_transfer"
        continue
    got = ttc.gate(terms, transfer, binding, {})
    exp = expect.get(s)
    ok = got == exp
    fails += not ok
    results[s] = got
    print(f"  8373 successor admission for SAFE's genesis: {got[0]} / {got[1]}   expected {exp}  {'OK' if ok else 'BAD'}")
    if s == "S2":   # negative control: drop the rule that terminal records survive a transfer
        mut = ttc.gate(terms, transfer, binding, {}, holder_scoped=True)
        print(f"  control (holder-scoped mutant): {mut[0]} / {mut[1]} -> {'differs, so S2 depends on the rule' if mut != got else 'SAME (control failed)'}")
        fails += mut == got

s5 = json.load(open(f"{OUT}/s5.json"))["S5_owner_after"].lower()
print(f"\nS5 owner of agent #1 after the block: {s5} ({'SAFE' if s5 == SAFE else 'EOA' if s5 == EOA else '?'})")
if results.get("S5") != "no_transfer" or s5 != EOA: fails += 1
print(f"\n{'ALL AS EXPECTED' if not fails else str(fails)+' UNEXPECTED'}")
sys.exit(1 if fails else 0)
