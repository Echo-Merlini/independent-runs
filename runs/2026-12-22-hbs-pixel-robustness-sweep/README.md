# HBS pixel method: which copies it survives (22 Dec 2026)

A parameter sweep of the pixel-embedding method in the [HBS image provenance spec](https://gist.github.com/TMerlini/ffd44a7f2e2f730cf2be51993bbfcd3e), extending babyblueviper1's one-image test ([invinoveritas `examples/media-embed-hbs-20261222` at `0a4d8bed`](https://github.com/babyblueviper1/invinoveritas/tree/0a4d8bed16f5a9bae325df0f86ef9a0465e0865a/examples/media-embed-hbs-20261222)). Same image, same 382-character payload, same library (`@tunnckocore/hbs` 0.5.1, `sharp`); only the pixel settings and the copies change.

## What this does not establish

One image, one payload, two fonts. "Survives" means the HBS integrity check passed and the embedded SHA-256 and block height came back exactly (Fede's definition); it says nothing about whether the picture carrying the payload is the one it names (anyone can paste a payload into another picture). The clean-up step is a simple pixel snap of ours, not a tolerant decoder: it shows the information survived, not how well a real tolerant decoder would do. Resizing was not tested with a decoder that re-detects the glyph grid. Run on a GitHub-hosted runner, not on the platforms (browsers, social networks) people actually copy through.

## Method

For each font the package ships (HIGHSCRIPT, LOWSCRIPT) × size 2, 3, 4, 6, 8 × gap 1, 3, 5 (30 settings): draw the payload over the 40×40 miniature, as in Fede's run, then make copies: untouched; JPEG quality 95, 85, 75, 60; downscale to 75%, 50%, 33%; each downscale scaled back up (nearest). Each copy is decoded with the package's own `decodeHbsImage`; if that fails, the copy is snapped (near-black to black, near-white to white, at three thresholds) and decoded again with the same decoder. `sweep.mjs` is the whole procedure; `workflow.yml` is how it ran; `sweep.md` / `sweep.json` are the results.

## Results (totals over the 30 settings)

| Copy | Their decoder | Their decoder after our clean-up |
|---|---|---|
| untouched | 30/30 | – |
| JPEG q95 | 0/30 | 30/30 |
| JPEG q85 | 0/30 | 29/30 |
| JPEG q75 | 0/30 | 22/30 (HIGHSCRIPT 15/15, LOWSCRIPT 7/15) |
| JPEG q60 | 0/30 | 13/30 (HIGHSCRIPT 13/15, LOWSCRIPT 0/15) |
| downscale 75 / 50 / 33 %, also scaled back up | 0/30 | 0/30 |

## What it shows

1. The pixel layer survives lossless copies (so a 100% screenshot), as Fede found.
2. JPEG does not destroy the payload; the shipped decoder reads it too strictly. It counts a glyph cell as ink if any single sampled pixel has r+g+b > 20, and needs separator markers to be > 240 on every channel; JPEG noise breaks both. After a simple snap, HIGHSCRIPT decodes at every setting down to quality 75, and at most settings down to 60.
3. Resizing loses it at every setting with this decoder: the glyph grid no longer lines up with where the decoder samples.
4. HIGHSCRIPT is clearly more robust than LOWSCRIPT under JPEG.

So "survives screenshots, platform re-encoding, and format conversion" is true for lossless copies; for JPEG it needs a tolerant decoder; for resizing it does not hold here.

## Run it

GitHub Actions, `workflow.yml` (Node 22): fetches Fede's `original.jpg` at the pinned commit (git blob `80de56d4…`), installs `@tunnckocore/hbs@0.5.1` and `sharp`, runs `node sweep.mjs`. Run 22 Dec 2026 on `ubuntu-24.04`.

Code CC0-1.0 (ours). The image is babyblueviper1's (invinoveritas, Apache-2.0) and is not copied here; HBS is tunnckoCore's.
