#!/usr/bin/env python3
"""Standalone derivation for the ERC-8547 binding-authority candidates.

Derives each result from the case inputs and the rules cited below (ERC-8547 @ 3fc75c7, ERC-8373 @ 82c49657,
pq_key_binding.v2). It never reads `expected` while deriving; comparison is a separate step at the end.
It imports no implementation under review. MUTANT (env) switches one rule off, to show a case pins it.
"""
import json, os, sys

MUT = os.environ.get("MUTANT", "")

def owner_at(owners, t):
    cur = None
    for at, who in owners:                      # ownership history from registration, ascending
        if at <= t:
            cur = who
    return cur

def boundary(b):                                # 8373 L181: B = max(anchor time, activated_at)
    if MUT == "activation_ignored" or b.get("activated_at") is None:
        return b["anchor"]
    return max(b["anchor"], b["activated_at"])

def counts(b, owners):                          # 8547 L79-81: binder MUST be the owner at binding.block
    if MUT == "owner_at_binding_skipped":
        return True
    return owner_at(owners, b["anchor"]) == b["anchored_by"]

def governs(b, owners, t):                      # binding exists at t, and owner-at-the-time (8547 L85)
    if t < b["anchor"]:
        return False
    if MUT == "owner_at_time_ignored":
        return True
    return owner_at(owners, t) == b["anchored_by"]

def in_force(b, t):                             # 8373 L191: half-open, activation inclusive
    B = boundary(b)
    return t > B if MUT == "activation_exclusive" else t >= B

def authority(c, key, t):
    bindings = [b for b in (c["input"].get("binding"), c["input"].get("new_owner_binding")) if b]
    gov = [b for b in bindings if counts(b, c["input"]["owners"]) and governs(b, c["input"]["owners"], t)]
    if not gov:
        # no non-rewritable source governs at t: a file-only key is current authority only (8547 L101-103)
        return "false" if MUT == "transfer_ends_authority" and any(
            counts(b, c["input"]["owners"]) and t >= b["anchor"] for b in bindings) else "unknown"
    g = gov[-1]                                 # the latest governing binding (the new owner's, if any)
    if in_force(g, t):
        return "true" if g["key"] == key else "false"
    # governing binding not yet active: the history shows the key not yet in force (OQ2)
    return "unknown" if MUT == "pre_activation_unknown" else "false"

def derive(c):
    i = c["input"]
    out = {"currentAuthority": "true" if i["registration_key"] == i["key"] else "false",   # 8547 L193
           "actionTimeAuthority": authority(c, i["key"], i["action_time"])}                # 8547 L192
    if "anchored_at" in i:
        out["anchorTimeAuthority"] = authority(c, i["key"], i["anchored_at"])               # 8547 L194, L196-198
    return out

def main(path):
    cases = json.load(open(path))["cases"]
    derived = {c["id"]: derive(c) for c in cases}              # step 1: derive, expected unread
    bad = 0
    for c in cases:                                            # step 2: compare
        exp = c["expected"]
        diff = {k: (derived[c["id"]].get(k), v) for k, v in exp.items() if derived[c["id"]].get(k) != v}
        bad += bool(diff)
        print(("BAD " if diff else "OK  ") + c["id"] + ("  " + json.dumps(diff) if diff else ""))
    print(f"{len(cases) - bad}/{len(cases)} reproduced" + (f"  [MUTANT={MUT}]" if MUT else ""))
    return 1 if bad else 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
