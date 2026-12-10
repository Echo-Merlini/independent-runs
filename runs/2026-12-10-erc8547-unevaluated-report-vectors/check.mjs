// Independent check of unevaluated-report-vectors.json: its own RFC 8785 serializer (JS) and foundry's
// `cast keccak` for hashing, nothing shared with gen.py. Then mutants: each must be caught.
// Run inside the Foundry container (cast on PATH), no network: node check.mjs <vectors.json> <test-vectors.json>
import fs from "node:fs";
import { execFileSync } from "node:child_process";

const [, , VPATH, ERCV] = process.argv;
const V = JSON.parse(fs.readFileSync(VPATH, "utf8"));
const E = JSON.parse(fs.readFileSync(ERCV, "utf8"));
const kec = (s) => execFileSync("cast", ["keccak", "0x" + Buffer.from(s, "utf8").toString("hex")], { encoding: "utf8" }).trim();
const jcs = (v) => {
  if (v === null) return "null";
  if (typeof v === "number") { if (!Number.isSafeInteger(v)) throw new Error("non-integer"); return String(v); }
  if (typeof v === "string") return JSON.stringify(v);
  if (Array.isArray(v)) return "[" + v.map(jcs).join(",") + "]";
  if (typeof v === "object") return "{" + Object.keys(v).sort().map((k) => JSON.stringify(k) + ":" + jcs(v[k])).join(",") + "}";
  throw new Error("unsupported " + typeof v);
};
let pass = 0, fail = 0;
const ok = (name, c, d = "") => { c ? pass++ : fail++; console.log(`${c ? "PASS" : "FAIL"} ${name}${d ? "  " + d : ""}`); };

// known answers through this path too
ok("KAT v3.resolutionsHash via cast", kec(E.v3.resolutionsJson) === E.v3.resolutionsHash);
ok("KAT v2.walletSetHash via cast", kec(JSON.stringify(E.v2.wallets)) === E.v2.walletSetHash);

// a conformance check for one report, as a consumer would run it
const SIX = ["actionTimeAuthority", "anchorTimeAuthority", "completeness", "currentAuthority", "historicalAttribution", "integrity"];
const PAIR = { alg: "unknown_alg", binding: "unknown_profile" };
function conforms(r) {
  const why = [];
  if (JSON.stringify(Object.keys(r.results).sort()) !== JSON.stringify(SIX)) why.push("results");
  if ("unevaluated" in r) {
    const u = r.unevaluated;
    if (!Array.isArray(u) || u.length === 0) why.push("empty unevaluated present");
    else {
      for (let i = 1; i < u.length; i++) if (u[i - 1].what > u[i].what) why.push("not sorted by what");
      for (const e of u) if (PAIR[e.what] !== e.reason) why.push(`reason ${e.reason} for ${e.what}`);
      if (u.some((e) => e.what === "binding") && (r.results.actionTimeAuthority !== "unknown" || r.results.anchorTimeAuthority !== "unknown"))
        why.push("unknown profile but authority decided");
      if (u.some((e) => e.what === "alg") && r.results.integrity !== "unknown") why.push("unknown alg but integrity decided");
    }
  }
  return why;
}

for (const c of V.cases) {
  const b = jcs(c.report);
  ok(`${c.id} bytes match independent serializer`, b === c.bytes);
  ok(`${c.id} responseHash matches cast keccak`, kec(b) === c.responseHash, c.responseHash.slice(0, 12) + "…");
  ok(`${c.id} conforms`, conforms(c.report).length === 0, conforms(c.report).join("; "));
}
const H = Object.fromEntries(V.cases.map((c) => [c.id, c.responseHash]));
ok("U0 and U1 have different hashes (never bound vs unknown profile)", H.U0 !== H.U1);
ok("all conforming hashes distinct", new Set(Object.values(H)).size === V.cases.length);

for (const n of V.negative) {
  ok(`${n.id} bytes/hash recompute`, jcs(n.report) === n.bytes && kec(n.bytes) === n.responseHash);
  if (n.id === "N3") ok("N3 collides with U0: an absent-binding report can't show the unknown profile", n.responseHash === H.U0);
  else ok(`${n.id} rejected`, conforms(n.report).length > 0, conforms(n.report).join("; "));
}

// mutants of the checker's own inputs: each must turn some PASS into a detected difference
const U1 = V.cases.find((c) => c.id === "U1"), U3 = V.cases.find((c) => c.id === "U3");
const mut = [
  ["indented bytes", () => kec(JSON.stringify(U1.report, null, 2)) !== U1.responseHash],
  ["unevaluated dropped from U1", () => { const r = { ...U1.report }; delete r.unevaluated; return kec(jcs(r)) !== U1.responseHash; }],
  ["U3 order reversed", () => kec(jcs({ ...U3.report, unevaluated: [...U3.report.unevaluated].reverse() })) !== U3.responseHash],
  ["U1 value changed", () => kec(jcs({ ...U1.report, unevaluated: [{ ...U1.report.unevaluated[0], value: "pq_key_binding.v2" }] })) !== U1.responseHash],
  ["U1 authority decided", () => conforms({ ...U1.report, results: { ...U1.report.results, anchorTimeAuthority: "true" } }).length > 0],
];
for (const [name, caught] of mut) ok(`mutant caught: ${name}`, caught());

console.log(`\n${pass}/${pass + fail} checks passed`);
process.exit(fail ? 1 : 0);
