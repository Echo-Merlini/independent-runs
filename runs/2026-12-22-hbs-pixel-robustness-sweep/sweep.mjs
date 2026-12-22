// HBS pixel-method robustness sweep. CC0-1.0, Echo-Merlini. Same payload, image and library as babyblueviper1's
// examples/media-embed-hbs-20261222 (invinoveritas@0a4d8bed), varying only the pixel settings and the copies made.
// "decodes" = the HBS integrity check passes and the SHA-256 and block height are the ones embedded (Fede's definition).
import {readFileSync as R, writeFileSync as W, readdirSync} from "node:fs"; import sharp from "sharp";
import {encodeHbsImage, decodeHbsImage} from "@tunnckocore/hbs/img";
const sha = "e81b0d573337e3b9b8ef36d727fc77801545ce25121eb6f9f60557f1bbcc5dd2";
const P = {schema:"invinoveritas.media_registration_pointer.v1", sha256:sha, btc_block:980577,
  signature_event_id:"76ec67b4d6caf6457a02faab597f69e21d8263372bacc9957ce63f45d7c59fc6", check:"https://api.babyblueviper.com/media/"+sha};
const dir = "./node_modules/@tunnckocore/hbs/dist/bitmaps/";
const fonts = {};
for (const f of readdirSync(dir).filter(f => f.endsWith(".js"))) {
  const m = await import(dir + f); for (const [k, v] of Object.entries(m)) if (v && typeof v === "object") fonts[k] = v;
}
console.log("fonts:", Object.keys(fonts).join(", "));
const base = await sharp(R("original.jpg")).resize(40, 40, {fit: "cover"}).png().toBuffer();
const ok = x => { const q = x?.payload ?? x?.data ?? x?.value; return !!(x && x.valid && !x.truncated && q?.sha256 === sha && Number(q?.btc_block) === 980577); };
const copies = async (img, w, h) => {
  const out = [["untouched", img]];
  for (const q of [95, 85, 75, 60]) out.push([`jpeg q${q}`, await sharp(img).jpeg({quality: q}).toBuffer()]);
  for (const s of [0.75, 0.5, 0.33]) {
    const small = await sharp(img).resize(Math.round(w * s), Math.round(h * s)).png().toBuffer();
    out.push([`scale ${s}`, small]);
    out.push([`scale ${s} then back up`, await sharp(small).resize(w, h, {kernel: "nearest"}).png().toBuffer()]);
  }
  return out;
};
// Clean-up before decoding (ours, CC0): snap near-black to black and near-white to white, then decode with THEIR decoder.
// If this recovers the payload, the information survived the copy and only the shipped decoder's strictness lost it.
const snap = async (buf, lo, hi) => {
  const {data, info} = await sharp(buf).ensureAlpha().raw().toBuffer({resolveWithObject: true});
  for (let i = 0; i < data.length; i += 4) {
    const s = data[i] + data[i + 1] + data[i + 2];
    if (s < lo * 3) { data[i] = data[i + 1] = data[i + 2] = 0; }
    else if (data[i] > hi && data[i + 1] > hi && data[i + 2] > hi) { data[i] = data[i + 1] = data[i + 2] = 255; }
    data[i + 3] = 255;
  }
  return sharp(data, {raw: {width: info.width, height: info.height, channels: 4}}).png().toBuffer();
};
const CLEAN = [[24, 200], [48, 180], [80, 160]];
const rows = [];
for (const [fname, bitmap] of Object.entries(fonts)) for (const size of [2, 3, 4, 6, 8]) for (const gap of [1, 3, 5]) {
  const O = {bitmap, size, gap}; let made;
  try { made = await encodeHbsImage(P, {...O, baseImage: base}); } catch (e) { rows.push({font: fname, size, gap, copy: "encode", result: "ENCODE ERROR " + e.message.slice(0, 60)}); continue; }
  for (const [label, buf] of await copies(made.image, made.outputWidth, made.outputHeight)) {
    let r; try { r = await decodeHbsImage(buf, O); } catch (e) { r = {err: e.message}; }
    let clean = "";
    if (!ok(r)) for (const [lo, hi] of CLEAN) {
      let c; try { c = await decodeHbsImage(await snap(buf, lo, hi), O); } catch (e) { c = null; }
      if (ok(c)) { clean = `${lo}/${hi}`; break; }
    }
    rows.push({font: fname, size, gap, w: made.outputWidth, copy: label, result: ok(r) ? "decodes" : (clean ? "after clean-up " + clean : (r?.err ? "error" : "no"))});
  }
}
W("sweep.json", JSON.stringify(rows, null, 1));
const copiesOrder = [...new Set(rows.map(r => r.copy))].filter(c => c !== "encode");
let md = "| font | size | gap | image px | " + copiesOrder.join(" | ") + " |\n|" + "---|".repeat(4 + copiesOrder.length) + "\n";
const keys = [...new Set(rows.map(r => `${r.font}|${r.size}|${r.gap}`))];
for (const k of keys) { const [f, s, g] = k.split("|"); const rs = rows.filter(r => `${r.font}|${r.size}|${r.gap}` === k);
  md += `| ${f} | ${s} | ${g} | ${rs[0].w ?? "-"} | ` + copiesOrder.map(c => { const r = rs.find(x => x.copy === c); return r ? (r.result === "decodes" ? "✅" : r.result.startsWith("after") ? "🧹" : r.result === "no" ? "✗" : "err") : "-"; }).join(" | ") + " |\n"; }
md += "\n✅ their decoder reads it · 🧹 their decoder reads it only after our clean-up (snap near-black/near-white) · ✗ neither\n";
W("sweep.md", md); console.log(md);
