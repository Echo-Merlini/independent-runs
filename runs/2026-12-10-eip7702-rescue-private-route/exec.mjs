// Runs inside the Foundry container (--network none), local anvil only, anvil's public test keys.
// Asks the real MCP server for a plan over stdio, then runs the plan's own cli strings, substituting
// only the keys, <AUTH> and <RAW_TX>. The "private route" is the local anvil (eth_sendRawTransaction);
// relay privacy and revert-dropping cannot be exercised offline and are NOT claimed by this run.
import { execSync, spawnSync } from "node:child_process";
import fs from "node:fs";

const RPC = "http://127.0.0.1:8545";
const SETUP = JSON.parse(fs.readFileSync("/w/out/setup.json", "utf8"));
const { eoa, safe, registry: wrap, sponsor, eoa_pk, sponsor_pk } = SETUP;
const results = [];
const check = (name, ok, detail = "") => { results.push({ name, ok: !!ok, detail }); console.log(`${ok ? "PASS" : "FAIL"} ${name}${detail ? "  " + detail : ""}`); };
const sh = (cmd, env = {}) => execSync(cmd, { shell: "/bin/sh", encoding: "utf8", env: { ...process.env, ...env } }).trim();
const tryRun = (cmd, env = {}) => { const r = spawnSync("/bin/sh", ["-c", cmd], { encoding: "utf8", env: { ...process.env, ...env } }); return { code: r.status, out: (r.stdout || "").trim(), err: (r.stderr || "").trim() }; };
const rpc = (m, p = []) => sh(`cast rpc ${m} ${p.map((x) => `'${x}'`).join(" ")} --rpc-url ${RPC}`);

function plan(args) {
  const reqs = [
    { jsonrpc: "2.0", id: 1, method: "initialize", params: {} },
    { jsonrpc: "2.0", id: 2, method: "tools/call", params: { name: "build_rescue_plan", arguments: args } },
  ].map((r) => JSON.stringify(r)).join("\n") + "\n";
  const r = spawnSync("node", ["/w/repo/mcp/server.mjs"], { input: reqs, encoding: "utf8", timeout: 60000 });
  const line = r.stdout.trim().split("\n").map((l) => JSON.parse(l)).find((m) => m.id === 2);
  const c = line.result.content[0].text;
  if (line.result.isError) return { error: c };
  return JSON.parse(c);
}
const step = (p, n) => p.steps.find((s) => s.n === n);
const fill = (cli, v) => cli.replaceAll("<EOA_KEY>", eoa_pk).replaceAll("<SPONSOR_KEY>", sponsor_pk)
  .replaceAll("<AUTH>", v.auth ?? "<AUTH>").replaceAll("<RAW_TX>", v.raw ?? "<RAW_TX>");
const owner = () => sh(`cast call ${wrap} "ownerOf(uint256)(address)" 1 --rpc-url ${RPC}`).toLowerCase();
const DEAD = { ETH_RPC_URL: "http://127.0.0.1:1" };   // step 3 must not need any RPC

// ---------- static checks on the plan itself ----------
{
  const p1 = plan({ eoa, safe, wrap, ids: [1], sponsor, chainId: 1, eoaNonce: 5, sponsorNonce: 0, maxFeeGwei: 30 });
  const txt = JSON.stringify(p1);
  check("mainnet default private route is Flashbots Protect", p1.parameters.privateRpc === "https://rpc.flashbots.net");
  check("no public `cast send` of the rescue anywhere in the plan", !/cast send[^"]*--auth/.test(txt));
  check("auth signed for the EOA's current nonce (sponsor-sent)", step(p1, 2).cli.includes("--nonce 5 --chain 1"));
  check("rescue tx uses the sponsor nonce after the deploy", step(p1, 3).cli.includes("--nonce 1 --chain 1"));
  check("step 3 is mktx (build offline), step 5 publishes to the private route",
    step(p1, 3).cli.startsWith("cast mktx ") && step(p1, 5).cli === "cast publish <RAW_TX> --rpc-url https://rpc.flashbots.net");
  const p2 = plan({ eoa, safe, wrap, ids: [1], sponsor, chainId: 8453 });
  check("unknown chain: no default route, placeholder + do-not-fall-back note",
    p2.parameters.privateRpc === "<PRIVATE_RPC>" && /Do not fall back to a public RPC/.test(step(p2, 5).note));
  const p3 = plan({ eoa, safe, wrap, ids: [] });
  check("empty ids refused", !!p3.error && /non-empty/.test(p3.error));
}

// anvil snapshots are single-use: take a fresh one after every revert, and check the revert happened
let SNAP0 = rpc("evm_snapshot").replaceAll('"', "");
const revert = () => {
  const ok = rpc("evm_revert", [SNAP0]).replaceAll('"', "") === "true";
  SNAP0 = rpc("evm_snapshot").replaceAll('"', "");
  if (!ok || owner() !== eoa.toLowerCase()) throw new Error("reset to the post-setup state failed");
};

// ---------- R1: clean rescue, following the plan ----------
{
  const p = plan({ eoa, safe, wrap, ids: [1], sponsor, rpc: RPC, privateRpc: RPC });
  const v = {};
  const out1 = sh(fill(step(p, 1).cli, v), { FOUNDRY_DISABLE_NIGHTLY_WARNING: "1" });
  const deployed = (out1.match(/Deployed to:\s*(0x[0-9a-fA-F]{40})/) || [])[1];
  check("R1 delegate deployed where the plan predicted", deployed && deployed.toLowerCase() === p.parameters.rescueDelegate.toLowerCase(), `${deployed}`);
  v.auth = sh(fill(step(p, 2).cli, v));
  const mk = tryRun(fill(step(p, 3).cli, v), DEAD);
  v.raw = mk.out;
  check("R1 step 3 builds the signed type-4 tx with no RPC reachable", mk.code === 0 && /^0x04/.test(v.raw), mk.code ? mk.err.slice(0, 200) : `${v.raw.slice(0, 10)}…`);
  check("R1 step 4 says FRESH", sh(fill(step(p, 4).cli, v)) === "FRESH");
  sh(fill(step(p, 5).cli, v));
  const conf = tryRun(fill(step(p, 6).cli, v));
  check("R1 step 6: receipt ok and token at SAFE", conf.code === 0 && owner() === safe.toLowerCase() && /status\s+1/.test(conf.out), owner());
  check("R1 EOA now delegated to the rescue delegate", sh(`cast code ${eoa} --rpc-url ${RPC}`).toLowerCase() === "0xef0100" + p.parameters.rescueDelegate.slice(2).toLowerCase());
}

// ---------- R2: stolen key front-runs after the tx is built; plan detects STALE, re-sign, rescue lands ----------
revert();
{
  const p = plan({ eoa, safe, wrap, ids: [1], sponsor, rpc: RPC, privateRpc: RPC });
  const v = {};
  sh(fill(step(p, 1).cli, v), { FOUNDRY_DISABLE_NIGHTLY_WARNING: "1" });
  v.auth = sh(fill(step(p, 2).cli, v));
  v.raw = tryRun(fill(step(p, 3).cli, v), DEAD).out;
  // attacker: any transaction from the EOA (here a zero-value self-call... the EOA is delegated to the sweeper)
  sh(`cast send ${sponsor} --value 0 --private-key ${eoa_pk} --rpc-url ${RPC}`);
  check("R2 step 4 says STALE after the attacker's tx", sh(fill(step(p, 4).cli, v)) === "STALE");
  // follow the plan's note: back to step 2 with the new nonce, same sponsor nonce (stale tx never sent)
  const p2 = plan({ eoa, safe, wrap, ids: [1], sponsor, rpc: RPC, privateRpc: RPC,
                    sponsorNonce: Number(p.parameters.rescueTxSponsorNonce) - 1 });
  check("R2 re-plan keeps the delegate and sponsor nonce, bumps the auth nonce",
    p2.parameters.rescueDelegate === p.parameters.rescueDelegate && p2.parameters.rescueTxSponsorNonce === p.parameters.rescueTxSponsorNonce &&
    Number(p2.parameters.authNonce) === Number(p.parameters.authNonce) + 1);
  const w = {}; w.auth = sh(fill(step(p2, 2).cli, w)); w.raw = tryRun(fill(step(p2, 3).cli, w), DEAD).out;
  check("R2 step 4 FRESH after re-signing", sh(fill(step(p2, 4).cli, w)) === "FRESH");
  sh(fill(step(p2, 5).cli, w));
  check("R2 rescue lands after re-signing", tryRun(fill(step(p2, 6).cli, w)).code === 0 && owner() === safe.toLowerCase(), owner());
}

// ---------- R3: what revert protection is for: the stale tx, sent anyway, reverts and saves nothing ----------
revert();
{
  const p = plan({ eoa, safe, wrap, ids: [1], sponsor, rpc: RPC, privateRpc: RPC });
  const v = {};
  sh(fill(step(p, 1).cli, v), { FOUNDRY_DISABLE_NIGHTLY_WARNING: "1" });
  v.auth = sh(fill(step(p, 2).cli, v));
  v.raw = tryRun(fill(step(p, 3).cli, v), DEAD).out;
  sh(`cast send ${sponsor} --value 0 --private-key ${eoa_pk} --rpc-url ${RPC}`);
  sh(`cast publish ${v.raw} --rpc-url ${RPC}`);
  const h = sh(`cast keccak ${v.raw}`);
  const rc = JSON.parse(rpc("eth_getTransactionReceipt", [h]));
  check("R3 stale tx sent anyway: status 0 (a revert-protected route would not include it)", rc && rc.status === "0x0", `tx ${h.slice(0, 10)}… status ${rc?.status}`);
  check("R3 token NOT at SAFE", owner() !== safe.toLowerCase(), owner());
  check("R3 EOA still delegated to the sweeper", sh(`cast code ${eoa} --rpc-url ${RPC}`).toLowerCase() === SETUP.eoa_code.toLowerCase());
}

fs.writeFileSync("/w/out/results.json", JSON.stringify(results, null, 2));
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} checks passed`);
process.exit(bad ? 1 : 0);
