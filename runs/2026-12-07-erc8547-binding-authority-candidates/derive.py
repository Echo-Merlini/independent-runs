#!/usr/bin/env python3
"""Standalone derivation for the ERC-8547 binding-authority candidates.

Derives each result from the case inputs and the rules cited below (ERC-8547 @ f8eb9bd, ERC-8373 @ 82c49657,
pq_key_binding.v2). It never reads `expected` while deriving; comparison is a separate step at the end.
It imports no implementation under review. MUTANT (env) switches one rule off, to show a case pins it.
A case marked `undecided` (none at f8eb9bd) is derived under each listed reading and reported, never compared.
"""
import json, os, sys

MUT = os.environ.get("MUTANT", "")

def owner_at(owners, t):
    cur = None
    for at, who in owners:                      # ownership history from registration, ascending
        if at <= t:
            cur = who
    return cur

def boundary(b):                                # 8373 L181: B = max(anchor time, activated_at); 8547 L84
    if MUT == "activation_ignored" or b.get("activated_at") is None:
        return b["anchor"]
    return max(b["anchor"], b["activated_at"])

def counts(b, owners):                          # 8547 L82-84: binder MUST be the owner at binding.block
    if MUT == "owner_at_binding_skipped":
        return True
    return owner_at(owners, b["anchor"]) == b["anchored_by"]

def transferred_away(b, owners, t):             # some change of owner away from the binder in (anchor, t]
    return any(b["anchor"] < at <= t and who != b["anchored_by"] for at, who in owners)

def governs(b, owners, t, reading):             # binding exists at t, and owner-at-the-time (8547 L87)
    if t < b["anchor"]:
        return False
    if MUT == "owner_at_time_ignored":
        return True
    if owner_at(owners, t) != b["anchored_by"]:
        return False
    # The end is final: never again after the first transfer away, even back to the binder (8547 L87-91).
    if MUT == "binding_revives_on_return" or reading == "owner-at-the-time-revival":
        return True
    return not transferred_away(b, owners, t)

def in_force(b, t):                             # 8373 L191 / 8547 L212: half-open, activation inclusive
    B = boundary(b)
    return t > B if MUT == "activation_exclusive" else t >= B

def authority(c, key, t, reading="ends-for-good"):
    i = c["input"]
    bindings = [b for b in (i.get("binding"), i.get("new_owner_binding")) if b]
    if MUT == "authority_by_key_bytes":         # any counting binding of the same key bytes, ever, counts
        if any(counts(b, i["owners"]) and t >= b["anchor"] and b["key"] == key and in_force(b, t) for b in bindings):
            return "true"
    gov = [b for b in bindings if counts(b, i["owners"]) and governs(b, i["owners"], t, reading)]
    if not gov:
        ended = any(counts(b, i["owners"]) and t >= b["anchor"] for b in bindings)
        if ended:
            # a change of owner ended the previous owner's key by itself: false, not unknown (8547 L203-207)
            return "unknown" if MUT == "transfer_leaves_unknown" else "false"
        return "unknown"                        # file-only key: current authority only (8547 L100-103)
    g = gov[-1]                                 # the latest governing binding (the new owner's, if any)
    if in_force(g, t):
        return "true" if g["key"] == key else "false"
    # governing binding not yet active: false (8547 L210)
    return "unknown" if MUT == "pre_activation_unknown" else "false"

def derive(c, reading="ends-for-good"):
    i = c["input"]
    out = {"currentAuthority": "true" if i["registration_key"] == i["key"] else "false",   # 8547 L200
           "actionTimeAuthority": authority(c, i["key"], i["action_time"], reading)}       # 8547 L198
    if "anchored_at" in i:
        out["anchorTimeAuthority"] = authority(c, i["key"], i["anchored_at"], reading)      # 8547 L199, L203-207
    return out

def main(path):
    cases = json.load(open(path))["cases"]
    pinned = [c for c in cases if not c.get("undecided")]
    derived = {c["id"]: derive(c) for c in pinned}             # step 1: derive, expected unread
    bad = 0
    for c in pinned:                                           # step 2: compare
        diff = {k: (derived[c["id"]].get(k), v) for k, v in c["expected"].items() if derived[c["id"]].get(k) != v}
        bad += bool(diff)
        print(("BAD " if diff else "OK  ") + c["id"] + ("  " + json.dumps(diff) if diff else ""))
    for c in cases:
        if c.get("undecided"):
            got = {r: {k: derive(c, r).get(k) for k in w} for r, w in c["readings"].items()}
            match = all(got[r] == w for r, w in c["readings"].items())
            print(f"UND {c['id']}  readings {json.dumps(got)}" + ("" if match else "  (readings not reproduced)"))
            bad += 0 if match else 1
    print(f"{len(pinned) - bad}/{len(pinned)} pinned reproduced, "
          f"{len(cases) - len(pinned)} undecided" + (f"  [MUTANT={MUT}]" if MUT else ""))
    return 1 if bad else 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
