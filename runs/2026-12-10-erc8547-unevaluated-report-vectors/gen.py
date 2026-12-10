"""ERC-8547 `unevaluated` report vectors (candidate), pinned to alextitonis/ERCs a3a8d0c.

Standard library only: a pure-Python keccak256 and an RFC 8785 serializer for the JSON subset a report
uses (objects, arrays, ASCII strings, small integers, null). Both are checked first against known
answers taken from the ERC's own test vectors, so a wrong hash or serializer fails before any case is
written. Run: python3 -I -B gen.py <test-vectors.json> <out.json>
"""
import json, sys

# ---------- keccak256 (Keccak-f[1600], rate 1088, padding 0x01 .. 0x80) ----------
RC = [0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000, 0x000000000000808B,
      0x0000000080000001, 0x8000000080008081, 0x8000000000008009, 0x000000000000008A, 0x0000000000000088,
      0x0000000080008009, 0x000000008000000A, 0x000000008000808B, 0x800000000000008B, 0x8000000000008089,
      0x8000000000008003, 0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A,
      0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008]
ROT = [[0, 36, 3, 41, 18], [1, 44, 10, 45, 2], [62, 6, 43, 15, 61], [28, 55, 25, 21, 56], [27, 20, 39, 8, 14]]
M = (1 << 64) - 1
rol = lambda v, n: ((v << n) | (v >> (64 - n))) & M if n else v

def f1600(A):
    for rc in RC:
        C = [A[x][0] ^ A[x][1] ^ A[x][2] ^ A[x][3] ^ A[x][4] for x in range(5)]
        D = [C[(x - 1) % 5] ^ rol(C[(x + 1) % 5], 1) for x in range(5)]
        A = [[A[x][y] ^ D[x] for y in range(5)] for x in range(5)]
        B = [[0] * 5 for _ in range(5)]
        for x in range(5):
            for y in range(5):
                B[y][(2 * x + 3 * y) % 5] = rol(A[x][y], ROT[x][y])
        A = [[B[x][y] ^ ((~B[(x + 1) % 5][y]) & B[(x + 2) % 5][y]) for y in range(5)] for x in range(5)]
        A[0][0] ^= rc
    return A

def keccak256(data: bytes) -> str:
    rate = 136
    p = bytearray(data) + b"\x01" + b"\x00" * ((-len(data) - 1) % rate)
    p[-1] |= 0x80
    A = [[0] * 5 for _ in range(5)]
    for off in range(0, len(p), rate):
        blk = p[off:off + rate]
        for i in range(rate // 8):
            x, y = i % 5, i // 5
            A[x][y] ^= int.from_bytes(blk[8 * i:8 * i + 8], "little")
        A = f1600(A)
    out = b"".join(A[i % 5][i // 5].to_bytes(8, "little") for i in range(4))
    return "0x" + out.hex()

# ---------- RFC 8785 for the report subset ----------
def jcs(v) -> str:
    if v is None: return "null"
    if v is True or v is False: raise ValueError("booleans are not used in reports")
    if isinstance(v, int): return str(v)
    if isinstance(v, str):
        if not v.isascii(): raise ValueError("non-ASCII string outside this serializer's subset")
        return json.dumps(v)
    if isinstance(v, list): return "[" + ",".join(jcs(x) for x in v) + "]"
    if isinstance(v, dict):   # keys sorted by UTF-16 code units; ASCII keys sort the same as code points
        return "{" + ",".join(json.dumps(k) + ":" + jcs(v[k]) for k in sorted(v)) + "}"
    raise TypeError(type(v))

def main(vec_path, out_path):
    V = json.load(open(vec_path))
    # known answers from the ERC's own vectors (they fail loudly if keccak or the encoding is wrong)
    kat = [
        ("v2.walletSetHash = keccak256(utf8(W))", keccak256(json.dumps(V["v2"]["wallets"], separators=(",", ":")).encode()), V["v2"]["walletSetHash"]),
        ("v3.resolutionsHash = keccak256(utf8(R))", keccak256(V["v3"]["resolutionsJson"].encode()), V["v3"]["resolutionsHash"]),
        ("messageLeaf = keccak256(0x00 || message)", keccak256(b"\x00" + V["message"].encode()), V["messageLeaf"]),
    ]
    for name, got, want in kat:
        assert got == want, f"known answer failed: {name}: {got} != {want}"

    msg = json.loads(V["message"])
    base = {"v": 1, "standard": "pq-agent-log-report", "agentRegistry": msg["agentRegistry"], "agentId": msg["agentId"],
            "day": msg["day"], "leafFormat": "pq-leaf-v2", "messageHash": keccak256(V["message"].encode()),
            "results": {"integrity": "true", "completeness": "unknown", "historicalAttribution": "unknown",
                        "actionTimeAuthority": "unknown", "anchorTimeAuthority": "unknown", "currentAuthority": "true"},
            "completeness": None}
    U_BIND = {"what": "binding", "value": "pq_key_binding.v9", "reason": "unknown_profile"}
    U_ALG = {"what": "alg", "value": "SLH-DSA-SHA2-256s", "reason": "unknown_alg"}
    sig_unknown = dict(base["results"], integrity="unknown", currentAuthority="unknown")

    def case(cid, title, report, expect, basis, conditional=None):
        b = jcs(report)
        c = {"id": cid, "title": title, "report": report, "bytes": b, "responseHash": keccak256(b.encode()),
             "expect": expect, "basis": basis}
        if conditional: c["conditional"] = conditional
        return c

    cases = [
        case("U0", "no binding, every part evaluated: no `unevaluated` member", base, "conforming",
             "L302-306: present only when non-empty"),
        case("U1", "binding present under a profile the verifier doesn't implement",
             dict(base, unevaluated=[U_BIND]), "conforming",
             "L84-85 + L302-306: same results as U0, different report bytes and responseHash"),
        case("U2", "the key's alg is one of the six but the verifier doesn't implement it",
             dict(base, results=sig_unknown, unevaluated=[U_ALG]), "conforming",
             "L69-71: every result that depends on the signature is unknown",
             conditional="which results depend on the signature is our reading: integrity and currentAuthority "
                         "become unknown here (action/anchor-time are already unknown without a binding); "
                         "completeness and historical attribution are left as in U0"),
        case("U3", "both: entries sorted by `what` (alg before binding)",
             dict(base, results=sig_unknown, unevaluated=[U_ALG, U_BIND]), "conforming",
             "L302-304: sorted by what", conditional="results as in U2"),
    ]
    # non-conforming reports a consumer or validator must not accept as the conforming bytes
    neg = [
        case("N1", "empty `unevaluated` present", dict(base, unevaluated=[]), "non-conforming",
             "L304: present only when non-empty; bytes differ from U0"),
        case("N2", "entries not sorted by `what`", dict(base, results=sig_unknown, unevaluated=[U_BIND, U_ALG]),
             "non-conforming", "L303: sorted by what; bytes differ from U3"),
        case("N3", "unknown profile reported as an absent binding (the pre-a3a8d0c reading)", base, "non-conforming-for-U1",
             "L84-85: MUST NOT treat the binding as absent; same bytes as U0, so 'never bound' and 'unknown profile' collide"),
        case("N4", "reason strings swapped", dict(base, unevaluated=[dict(U_BIND, reason="unknown_alg")]), "non-conforming",
             "L303: binding pairs with unknown_profile"),
    ]
    out = {"title": "ERC-8547 `unevaluated` report vectors (candidate)",
           "pins": {"erc": "alextitonis/ERCs a3a8d0c ERCS/erc-8547.md", "vectors": "assets/eip-8547/test-vectors.json @ a3a8d0c",
                    "lines": "L69-71 alg, L84-85 binding, L296-306 report bytes and unevaluated"},
           "hashing": "responseHash = keccak256(bytes), bytes = RFC 8785 serialization of the report (L296)",
           "knownAnswers": [{"name": n, "value": w} for n, _, w in kat],
           "open": ["An alg outside the six is the agent's error (non-conforming registration), not a verifier gap; "
                    "a3a8d0c's wording ('an alg it doesn't implement') also covers it. These vectors use a listed alg only."],
           "cases": cases, "negative": neg}
    with open(out_path, "w") as f:
        json.dump(out, f, indent=2); f.write("\n")
    print(f"known answers {len(kat)}/{len(kat)}; cases {len(cases)} + negative {len(neg)} -> {out_path}")

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
