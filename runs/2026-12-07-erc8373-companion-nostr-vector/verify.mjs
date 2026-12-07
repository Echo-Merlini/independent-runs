// Standalone check of one ERC-8373 companion over a Nostr event id (ethereum/ERCs#2332).
// Needs only @noble/post-quantum (>= 0.5, FIPS 204 final) and node:crypto. No network.
//   npm i @noble/post-quantum && node verify.mjs companion-nostr-vector.json
import fs from 'node:fs';
import { createHash } from 'node:crypto';
import { ml_dsa65 } from '@noble/post-quantum/ml-dsa.js';

const v = JSON.parse(fs.readFileSync(process.argv[2] || 'companion-nostr-vector.json', 'utf8'));
const hb = (h) => Uint8Array.from(Buffer.from(h, 'hex'));
const sha = (b) => createHash('sha256').update(b).digest();
const jcs = (x) => Array.isArray(x) ? '[' + x.map(jcs).join(',') + ']'
  : x && typeof x === 'object' ? '{' + Object.keys(x).sort().map((k) => JSON.stringify(k) + ':' + jcs(x[k])).join(',') + '}'
  : JSON.stringify(x);
const verify = (sig, msg, pk, opts) => { try { return ml_dsa65.verify(sig, msg, pk, opts); } catch { return false; } };

const out = [];
const check = (name, got) => { out.push([name, got]); };

// 1. The message: the NIP-01 event id, recomputed from the full preimage, as 32 raw bytes.
const e = v.message_source.event_preimage;
const id = sha(Buffer.from(JSON.stringify([0, e.pubkey, e.created_at, e.kind_number, e.tags, e.content]), 'utf8')).toString('hex');
check('event id recomputes to message_hex', id === v.message_hex);

// 2. The key: from the authenticated binding, never from the envelope.
const st = v.binding.statement;
check('binding content-address = sha256(JCS(statement))', sha(Buffer.from(jcs(st), 'utf8')).toString('hex') === v.binding.content_address);
check('statement pq_pubkey = public_key_hex', st.pq_pubkey === v.public_key_hex);
check('statement algorithm = ML-DSA-65', st.algorithm === 'ML-DSA-65');

// 3. The anchor inclusion: sorted-pair sha256 from the leaf to the root (the root's on-chain anchor is checked separately).
let h = hb(v.binding.anchor.leaf);
for (const p of v.binding.anchor.proof) { const q = hb(p); h = sha(Buffer.compare(h, q) <= 0 ? Buffer.concat([h, q]) : Buffer.concat([q, h])); }
check('anchor leaf = content-address', v.binding.anchor.leaf === v.binding.content_address);
check('Merkle proof folds to root', h.toString('hex') === v.binding.anchor.root);

// 4. The signature: pure ML-DSA-65, empty context, the 32 raw bytes. Then the negatives.
const msg = hb(v.message_hex), pk = hb(v.public_key_hex), sig = hb(v.signature_hex);
check('valid: pure, empty context, raw bytes', verify(sig, msg, pk) === true);
check('negative: message as hex text', verify(sig, Buffer.from(v.message_hex, 'utf8'), pk) === false);
check('negative: context "ERC-8373"', verify(sig, msg, pk, { context: Buffer.from('ERC-8373', 'utf8') }) === false);
const pk0 = v.negative_controls.find((n) => n.id === 'retired_key_epoch_0').public_key_hex;
check('negative: retired key_epoch 0', verify(sig, msg, hb(pk0)) === false);
const bad = Uint8Array.from(sig); bad[100] ^= 1;
check('negative: one flipped signature byte', verify(bad, msg, pk) === false);

for (const [n, ok] of out) console.log((ok ? 'ok   ' : 'FAIL ') + n);
const fails = out.filter(([, ok]) => !ok).length;
console.log(fails ? `${fails} FAILED` : `all ${out.length} checks pass`);
process.exit(fails ? 1 : 0);
