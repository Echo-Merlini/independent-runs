# ERC-8373 companion over a Nostr event id

One real companion for ethereum/ERCs#2332 ("companions as the fifth signature role"): an ML-DSA-65 signature over the 32 raw bytes of a Nostr event id, made by the in-force key of a published binding.

## The case

- **Binding:** BotENS, agent `8` on registry `0x8b5af3a59f81c7e16617e8eb824bc6ffb792a2c3`, `key_epoch` 1 (current), ML-DSA-65, content-address `81aec9936425763f34c69a6e986377a911675bf7046f29070bb25492b17a6601`. Served at `https://gateway.ensub.org/pq/agent/0x8b5af3a59f81c7e16617e8eb824bc6ffb792a2c3/8/binding`. The key is derived from a master seed by the gateway and never leaves it.
- **Anchor:** the content-address is a leaf of Merkle root `a187b1336a56b15619837f099a477f8709c2837d202366d63884d4f83c4a658c`, recorded on **Base Sepolia (testnet)**, chain 84532, tx `0x3a3bc56fcd75ded5e480d8000f9cfb3dc5d61d3743a1c1488a1d260fb625fa1a`. The root appears in that transaction's calldata and the receipt status is success.
- **Message:** event id `14a7335db681753638bc3395afee2c7358ee53ecd15ca523fc0ca38465510445`, the event carried by case `ml-binding-carrier-nostr` in `assets/erc-8373/pq-key-binding-v1.signature-vectors.json` (read at ethereum/ERCs `3bec87c`), recomputed from its NIP-01 preimage.
- **Scope:** this pins the companion contract (pure operation, empty context, decoded id bytes, key from the binding). It makes no claim that the agent authored that event.

## Run it

```
npm i @noble/post-quantum
node verify.mjs companion-nostr-vector.json
```

11 checks, no network: the event id, the binding's content-address and key, the Merkle inclusion, the valid signature, and four negatives (hex text as the message, the `ERC-8373` context, the agent's retired epoch-0 key, one flipped signature byte). `replay.txt` is our run with `@noble/post-quantum` 0.7.1; the signature was made with 0.4.1 in the gateway.

Five vector mutants (event field, statement field, proof element, wrong key, truncated signature) each make the script exit 1.

To check the anchor on chain:

```
curl -s -X POST https://sepolia.base.org -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"eth_getTransactionByHash","params":["0x3a3bc56fcd75ded5e480d8000f9cfb3dc5d61d3743a1c1488a1d260fb625fa1a"]}'
```

and look for the root in `input`.
