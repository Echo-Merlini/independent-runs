#!/usr/bin/env python3
"""Independent replay of escrow-composition-profile §4.2 (agent-ercs#26 @4222e867).

1. Recompute actionId, each step's EIP-712 structHash and digest from the fields.
2. Recover the signer from each signature two ways: over the raw EIP-712 digest (what an escrow using
   ECDSA.recover(digest, sig) / ecrecover does) and over the EIP-191-prefixed digest (what cast's default
   `wallet sign` and eth_account's recover_message use). Check low-s and v.
3. Re-sign each digest with the published test-only key (RFC 6979, deterministic) both ways, to identify which
   scheme produced the published bytes.
4. Run the §2.4 acceptance / §2.6 release rules as a reference model over A -> B -> C at evalTimestamp, plus
   other orderings and mutants of the rules that the sequence should catch.
"""
import json, sys
from eth_abi import encode
from eth_keys import keys
from eth_utils import keccak, to_checksum_address

V = json.load(open(sys.argv[1] if len(sys.argv) > 1 else "/w/vec.json"))
B, VEC, STEPS = V["base"], V["vectors"], V["steps"]
N = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141
h = lambda b: "0x" + b.hex()
b32 = lambda x: bytes.fromhex(x[2:])

pre = encode(["uint256", "address", "bytes32", "address", "address", "address", "uint256"],
             [B["chainId"], B["escrow"], b32(B["payoutId"]), B["actor"], B["recipient"], B["token"], B["amount"]])
action_id = keccak(pre)
dom = keccak(encode(["bytes32", "bytes32", "bytes32", "uint256", "address"],
                    [keccak(b"EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                     keccak(B["domainName"].encode()), keccak(B["domainVersion"].encode()), B["chainId"], B["escrow"]]))
TYPE = keccak(b"EscrowVerdict(bytes32 actionId,bytes32 policyHash,bytes32 evidenceRoot,address verifier,uint8 verdict,uint64 revision,uint64 issuedAt,uint64 expiresAt)")
print(f"actionId {h(action_id)}  domainSeparator {h(dom)} {'== §4.1' if h(dom) == B['domainSeparator'] else '!= §4.1'}")
verifier = to_checksum_address(VEC["expectedVerifier"])
pk = keys.PrivateKey(b32(VEC["testPrivateKey"]))
print(f"test key address {pk.public_key.to_checksum_address()} {'== expectedVerifier' if pk.public_key.to_checksum_address() == verifier else '!= expectedVerifier'}")

def prefixed(d): return keccak(b"\x19Ethereum Signed Message:\n32" + d)
def recover(sig_hex, msg_hash):
    s = bytes.fromhex(sig_hex[2:]); r, ss, v = int.from_bytes(s[:32], "big"), int.from_bytes(s[32:64], "big"), s[64]
    return keys.Signature(vrs=(v - 27, r, ss)).recover_public_key_from_msg_hash(msg_hash).to_checksum_address(), ss <= N // 2, v
def sig65(sig): return h(sig.r.to_bytes(32, "big") + sig.s.to_bytes(32, "big") + bytes([sig.v + 27]))

findings = []
for st in STEPS:
    sh = keccak(encode(["bytes32", "bytes32", "bytes32", "bytes32", "address", "uint8", "uint64", "uint64", "uint64"],
                       [TYPE, action_id, b32(B["policyHash"]), b32(B["evidenceRoot"]), verifier, st["code"], st["rev"], st["issuedAt"], st["expiresAt"]]))
    dg = keccak(b"\x19\x01" + dom + sh)
    raw_addr, lows, v = recover(st["sig"], dg)
    pre_addr, _, _ = recover(st["sig"], prefixed(dg))
    resign_raw, resign_pre = sig65(pk.sign_msg_hash(dg)), sig65(pk.sign_msg_hash(prefixed(dg)))
    scheme = "raw EIP-712 digest" if st["sig"].lower() == resign_raw.lower() else ("EIP-191-prefixed digest" if st["sig"].lower() == resign_pre.lower() else "neither deterministic re-sign")
    print(f"\nstep {st['step']} {st['verdict']} rev {st['rev']}: digest {'matches' if h(dg) == st['digest'] else 'DIFFERS from'} the published one")
    print(f"   recover over raw digest      -> {raw_addr} {'== expectedVerifier' if raw_addr == verifier else '!= expectedVerifier'}")
    print(f"   recover over EIP-191 prefix  -> {pre_addr} {'== expectedVerifier' if pre_addr == verifier else '!= expectedVerifier'}")
    print(f"   low-s {lows}, v {v}; published bytes = deterministic signature over the {scheme}")
    st["raw_ok"] = raw_addr == verifier
    if not st["raw_ok"]: findings.append(st["step"])

# ---- reference model of §2.4 acceptance and §2.6 release (stored state only) ----
ALLOW, DENY, UNCERTAIN = 1, 2, 0
def submit(state, st, t, m):
    if not (st.get("raw_ok", True) or m.get("prefixed_ok")): return state, "rejected: signer"
    if st["rev"] < 1: return state, "rejected: revision 0"
    if not st["issuedAt"] < st["expiresAt"]: return state, "rejected: issuedAt >= expiresAt"
    if st["code"] == ALLOW and st["expiresAt"] <= t and not m.get("no_expiry_first"): return state, "rejected: expired ALLOW (expiry-first)"
    if st["code"] != ALLOW and st["expiresAt"] <= t and m.get("symmetric_expiry"): return state, "rejected: expired DENY (symmetric mutant)"
    rec = dict(rev=st["rev"], verdict=st["code"], expiresAt=st["expiresAt"], issuedAt=st["issuedAt"], acceptedAt=t, conflicted=False)
    if state is None: return rec, "accepted: initialises EMPTY"
    if st["rev"] < state["rev"]: return state, "ignored: lower revision"
    if st["rev"] == state["rev"]:
        same = all(state[k] == rec[k] for k in ("verdict", "expiresAt", "issuedAt"))
        return (state, "no-op: identical") if same else (dict(state, conflicted=True), "marked conflicted")
    return rec, "accepted: higher revision replaces"
def release_ok(state, t):
    return bool(state) and not state["conflicted"] and state["verdict"] == ALLOW and t < state["expiresAt"]
VERD = {1: "ALLOW", 2: "DENY", 0: "UNCERTAIN"}
def run(order, t, m={}):
    s, log = None, []
    for k in order:
        st = next(x for x in STEPS if x["step"] == k); s, why = submit(s, st, t, m); log.append(f"{k}: {why}")
    return s, log
t = VEC["evalTimestamp"]
print("\n== reference model, A -> B -> C at t =", t)
s, log = run("A", t); print("  ", log[-1], "| release", release_ok(s, t))
s, log = run("AB", t); print("  ", log[-1], "| stored", (s["rev"], VERD[s["verdict"]]), "| release", release_ok(s, t))
s, log = run("ABC", t); print("  ", log[-1], "| stored", (s["rev"], VERD[s["verdict"]], "conflicted" if s["conflicted"] else "clear"), "| release", release_ok(s, t))
print("== other orderings at t (the end state should never release once C is in)")
for order in ("ACB", "CAB", "BCA", "CBA", "BAC"):
    s, log = run(order, t); print(f"   {order}: stored {(s['rev'], VERD[s['verdict']]) if s else None} release {release_ok(s, t)}   [{'; '.join(log)}]")
print("== mutants the sequence should catch")
for name, m in (("no expiry-first for ALLOW", {"no_expiry_first": True}), ("DENY expires like ALLOW", {"symmetric_expiry": True})):
    s, log = run("ABC", t, m); caught = release_ok(s, t) or (s and (s["rev"], s["verdict"]) != (2, DENY))
    print(f"   {name}: stored {(s['rev'], VERD[s['verdict']], s['conflicted'])} release {release_ok(s, t)} -> {'caught' if caught else 'NOT caught'}   [{'; '.join(log)}]")
if findings:
    print(f"\n!! steps {findings}: signature does not recover expectedVerifier over the raw EIP-712 digest; an escrow using ECDSA.recover(digest, sig) rejects them")
    s, log = run("ABC", t); print("   as an escrow would actually see it (signer check on the raw digest):", "; ".join(log), "| stored", s)
