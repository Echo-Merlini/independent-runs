#!/usr/bin/env python3
"""Independent check of the ERC-8547 leaf vectors at 938abc7 (assets/eip-8547/test-vectors.json).

Recomputes, from the vector's own `message` and `signature` and the formulas in erc-8547@938abc7.md L48-54,
with a stdlib-only Keccak-256 written here and nothing from the author's code:
  pq-leaf-v1  leaf(utf8(message))            = keccak256(0x00 || utf8(message))                     -> messageLeaf
  pq-leaf-v2  attestationLeaf(message, sig)  = keccak256(0x03 || keccak256(utf8(message)) || keccak256(sig)) -> attestationLeafV2
  keccak256(signature) -> signatureHash, keccak256(0x02) -> emptyRoot
Then each formula MUTANT (wrong prefix, unhashed parts, swapped order, sha256) must NOT reproduce attestationLeafV2,
so the vector tells those variants apart.
"""
import hashlib, json, sys

# Keccak-256 (the pre-FIPS padding Ethereum uses), stdlib only, so this runs offline in an isolated container.
_RC = [0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000, 0x000000000000808B,
       0x0000000080000001, 0x8000000080008081, 0x8000000000008009, 0x000000000000008A, 0x0000000000000088,
       0x0000000080008009, 0x000000008000000A, 0x000000008000808B, 0x800000000000008B, 0x8000000000008089,
       0x8000000000008003, 0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A,
       0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008]
_ROT = [[0, 36, 3, 41, 18], [1, 44, 10, 45, 2], [62, 6, 43, 15, 61], [28, 55, 25, 21, 56], [27, 20, 39, 8, 14]]
_M = (1 << 64) - 1

def _f(A):
    for rc in _RC:
        C = [A[x][0] ^ A[x][1] ^ A[x][2] ^ A[x][3] ^ A[x][4] for x in range(5)]
        Dd = [C[(x - 1) % 5] ^ (((C[(x + 1) % 5] << 1) | (C[(x + 1) % 5] >> 63)) & _M) for x in range(5)]
        A = [[A[x][y] ^ Dd[x] for y in range(5)] for x in range(5)]
        B = [[0] * 5 for _ in range(5)]
        for x in range(5):
            for y in range(5):
                r = _ROT[x][y]
                B[y][(2 * x + 3 * y) % 5] = ((A[x][y] << r) | (A[x][y] >> (64 - r))) & _M if r else A[x][y]
        A = [[B[x][y] ^ ((~B[(x + 1) % 5][y]) & B[(x + 2) % 5][y]) for y in range(5)] for x in range(5)]
        A[0][0] ^= rc
    return A

def k(data):
    rate = 136
    msg = bytearray(data) + b"\x01"
    msg += b"\x00" * ((-len(msg)) % rate)
    msg[-1] |= 0x80
    A = [[0] * 5 for _ in range(5)]
    for off in range(0, len(msg), rate):
        blk = msg[off:off + rate]
        for i in range(rate // 8):
            x, y = i % 5, i // 5
            A[x][y] ^= int.from_bytes(blk[8 * i:8 * i + 8], "little")
        A = _f(A)
    out = b"".join(A[i % 5][i // 5].to_bytes(8, "little") for i in range(4))
    return out

assert k(b"").hex() == "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470", "keccak self-test"
hx = lambda b: "0x" + b.hex()
d = json.load(open(sys.argv[1]))
msg = d["message"].encode("utf-8")
sig = bytes.fromhex(d["signature"][2:])

checks = {
    "messageLeaf (pq-leaf-v1)": (hx(k(b"\x00" + msg)), d["messageLeaf"]),
    "attestationLeafV2 (pq-leaf-v2)": (hx(k(b"\x03" + k(msg) + k(sig))), d["attestationLeafV2"]),
    "signatureHash": (hx(k(sig)), d["signatureHash"]),
    "emptyRoot": (hx(k(b"\x02")), d["emptyRoot"]),
}
bad = 0
for name, (got, exp) in checks.items():
    ok = got == exp.lower(); bad += not ok
    print(("OK  " if ok else "BAD ") + name)

mutants = {
    "prefix 0x00 instead of 0x03": k(b"\x00" + k(msg) + k(sig)),
    "prefix 0x01 instead of 0x03": k(b"\x01" + k(msg) + k(sig)),
    "no prefix": k(k(msg) + k(sig)),
    "message unhashed": k(b"\x03" + msg + k(sig)),
    "signature unhashed": k(b"\x03" + k(msg) + sig),
    "both unhashed (leaf(message||sig) style)": k(b"\x03" + msg + sig),
    "order swapped (sig first)": k(b"\x03" + k(sig) + k(msg)),
    "sha256 outer": hashlib.sha256(b"\x03" + k(msg) + k(sig)).digest(),
    "v1 leaf reused as v2": k(b"\x00" + msg),
}
v2 = d["attestationLeafV2"].lower()
for name, val in mutants.items():
    killed = hx(val) != v2; bad += not killed
    print(("KILLED   " if killed else "SURVIVED ") + name)
print(f"{len(checks)} recomputed, {len(mutants)} formula mutants; " + ("all good" if not bad else f"{bad} problem(s)"))
sys.exit(1 if bad else 0)
