"""Coverage check of pipavlo82's ERC-8547 Phase 4 authority oracle (CC0).

Usage: python3 -I corpus_check.py <dir>
<dir> is the extracted ERC8547_ERC8373_PHASE4_INDEPENDENT_ADVERSARIAL_EVIDENCE.zip from
pipavlo82/erc8373-independent-review @0c054d7, erc8547-phase4-independent-review-20261207/.

It runs four checks:
1. Baseline: the oracle's rows as shipped (expect 18/18).
2. Mutants: each one edits one line of the oracle source in memory and reruns the rows. A mutant
   that still passes 18/18 is a behaviour the corpus cannot fail.
3. Identical fixtures: rows whose inputs are byte-identical.
4. Declared vs executed: ids in INDEPENDENT_AUTHORITY_VECTORS.json vs the rows the oracle runs.

pycryptodome is stubbed with sha3_256 so this runs offline. Leaf hashing is not under test here, and the
empty-root value printed by the oracle is NOT meaningful under the stub.
"""
import sys, types, json, hashlib, os

D = sys.argv[1]
m = types.ModuleType("Crypto"); h = types.ModuleType("Crypto.Hash"); k = types.ModuleType("Crypto.Hash.keccak")
class _K:
    def __init__(s, **kw): s.x = hashlib.sha3_256()
    def update(s, d): s.x.update(d)
    def digest(s): return s.x.digest()
k.new = lambda **kw: _K(); m.Hash = h; h.keccak = k
sys.modules.update({"Crypto": m, "Crypto.Hash": h, "Crypto.Hash.keccak": k})

src = open(os.path.join(D, "independent_authority_oracle.py")).read()
MUT = {
    "baseline": [],
    "transfer_ignored": [("if position >= transfer:", "if False:")],
    "activation_ignored": [("if ts < activation:", "if False:")],
    "anchor_always_true": [('out["anchorTimeAuthority"] = live_at(anchor, anchor_ts)', 'out["anchorTimeAuthority"] = "true"')],
    "current_always_true": [('out["currentAuthority"] = "true" if inp.get("registration_key_current") else "false"', 'out["currentAuthority"] = "true"')],
}

def load(s):
    g = {"__name__": "oracle", "__file__": os.path.join(D, "x.py")}
    exec(compile(s, "oracle", "exec"), g)
    return g

print("== mutants (oracle compares actionTimeAuthority only)")
for name, subs in MUT.items():
    s = src
    for a, b in subs:
        assert a in s, (name, a); s = s.replace(a, b)
    g = load(s); rows = g["positions"]()
    fails = [l for l, i, e in rows if g["authority"](i)["actionTimeAuthority"] != e]
    status = "baseline" if name == "baseline" else ("SURVIVES" if not fails else "killed")
    print(f"{name:22s} {len(rows)-len(fails)}/{len(rows)}  {status}  {fails}")

g = load(src); rows = g["positions"]()
print("== identical fixtures")
seen = {}
for l, i, e in rows:
    seen.setdefault(json.dumps(i, sort_keys=True), []).append(l)
for v in seen.values():
    if len(v) > 1: print("  same input:", v)
print("== fixtures with no transfer modelled")
print("  ", [l for l, i, e in rows if i.get("first_transfer") is None and "rebind" in l])

print("== declared vs executed ids")
v = [c["id"] for c in json.load(open(os.path.join(D, "INDEPENDENT_AUTHORITY_VECTORS.json")))["cases"]]
r = [l for l, i, e in rows]
print(f"  declared {len(v)}, executed {len(r)}, shared {len(set(v)&set(r))}")
print("  declared only:", sorted(set(v) - set(r)))
print("  executed only:", sorted(set(r) - set(v)))
