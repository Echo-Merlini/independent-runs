// Real-sweeper check for eip7702-rescue (review by @zexoverz on trustless-ai/eip7702-rescue#1).
// Local anvil only (chain id 31337, 127.0.0.1, no network). The REAL sweeper's runtime bytecode, read once
// from mainnet at block 25386504 (one block before the CASE.md rescue; mainnet/sweeper-code-25386504.hex),
// is installed at its own address, and a fresh test EOA is delegated to it with the same designator
// mainnet had. Delegated code runs in the EOA's context, so for a fresh EOA this is the sweeper's mainnet
// behaviour; mainnet/calls.txt records the mainnet eth_calls that S0 reproduces here. The CASE.md EOA's
// key is not used, and nothing is broadcast to any public network.
// The plan steps are the MCP server's own cli strings, with only keys, <AUTH> and <RAW_TX> filled in.
import { execSync, spawnSync } from "node:child_process";
import fs from "node:fs";

const RPC = process.env.FORK_RPC;           // the local fork
const REPO = process.env.REPO;              // eip7702-rescue working tree under test
const OUT = process.env.OUT;
const SWEEPER = "0x3ae1f70cf6da80955936f5599d103fcf62162d10";
const results = [];
const check = (name, ok, detail = "") => { results.push({ name, ok: !!ok, detail }); console.log(`${ok ? "PASS" : "FAIL"} ${name}${detail ? "  " + detail : ""}`); };
const sh = (cmd, cwd = REPO) => execSync(cmd, { shell: "/bin/bash", encoding: "utf8", cwd, env: { ...process.env, FOUNDRY_DISABLE_NIGHTLY_WARNING: "1" } }).trim();
const tryRun = (cmd, env = {}) => { const r = spawnSync("/bin/bash", ["-c", cmd], { cwd: REPO, encoding: "utf8", env: { ...process.env, FOUNDRY_DISABLE_NIGHTLY_WARNING: "1", ...env } }); return { code: r.status, out: (r.stdout || "").trim(), err: (r.stderr || "").trim() }; };
const rpc = (m, p = []) => sh(`cast rpc ${m} ${p.map((x) => `'${x}'`).join(" ")} --rpc-url ${RPC}`);
const key = () => JSON.parse(sh("cast wallet new --json"))[0];
const lc = (a) => String(a).toLowerCase();

// ---------- setup on the fork ----------
check("local chain id is 31337 (no mainnet-valid signatures)", sh(`cast chain-id --rpc-url ${RPC}`) === "31337");
const recorded = fs.readFileSync(`${process.env.RUN}/mainnet/sweeper-code-25386504.hex`, "utf8").trim();
check("recorded sweeper bytecode has the recorded hash", sh(`cast keccak ${recorded}`) === "0x9f1fbe4e826b20cc2a98b1140346aeeeccd528a64fb76fea344403c733419789");
rpc("anvil_setCode", [SWEEPER, recorded]);
const sweeperCode = sh(`cast code ${SWEEPER} --rpc-url ${RPC}`);
check("real sweeper bytecode installed at its own address", lc(sweeperCode) === lc(recorded), `${(sweeperCode.length - 2) / 2} bytes`);

const K = { setup: key(), sponsor: key(), eoa: key(), safe: key() };
for (const k of Object.values(K)) rpc("anvil_setBalance", [k.address, "0xde0b6b3a7640000"]);
const eoa = K.eoa.address, safe = K.safe.address, sponsor = K.sponsor.address;
const dep = (c) => (sh(`forge create --broadcast --rpc-url ${RPC} --private-key ${K.setup.private_key} ${c}`, process.env.RUN).match(/Deployed to:\s*(0x[0-9a-fA-F]{40})/) || [])[1];
const wrap = dep("contracts/TestOnly.sol:Registry721");
const mutant = dep("contracts/TestOnly.sol:MutantNoCheck");
for (const id of [1, 2]) sh(`cast send ${wrap} "mint(address,uint256)" ${eoa} ${id} --rpc-url ${RPC} --private-key ${K.setup.private_key}`);
// the compromise: the test EOA delegated to the REAL sweeper (same designator mainnet had for the CASE EOA)
rpc("anvil_setCode", [eoa, "0xef0100" + SWEEPER.slice(2)]);
const owners = () => [1, 2].map((id) => lc(sh(`cast call ${wrap} "ownerOf(uint256)(address)" ${id} --rpc-url ${RPC}`)));
const allAt = (a) => owners().every((o) => o === lc(a));
check("setup: test EOA owns ids 1,2 and is delegated to the real sweeper", allAt(eoa) && lc(sh(`cast code ${eoa} --rpc-url ${RPC}`)) === "0xef0100" + SWEEPER.slice(2));

// ---------- S0: Zexo's observation, on the fork ----------
const rescueCd = sh(`cast calldata "rescue(address,uint256[])" ${wrap} "[1,2]"`);
const call = (to, data) => tryRun(`cast call ${to} --data ${data} --from ${K.setup.address} --rpc-url ${RPC}`);
let r = call(eoa, rescueCd);
check("S0 rescue calldata to the swept EOA: success, empty return", r.code === 0 && r.out === "0x", r.out || r.err.slice(0, 80));
r = call(eoa, "0xdeadbeef");
check("S0 junk calldata 0xdeadbeef: success, empty return (permissive fallback)", r.code === 0 && r.out === "0x", r.out || r.err.slice(0, 80));
r = call(eoa, "0x8feb1b8b");
check("S0 the sweeper's own 0x8feb1b8b from a non-owner: reverts", r.code !== 0, r.err.split("\n")[0].slice(0, 80));
const mc = fs.readFileSync(`${process.env.RUN}/mainnet/calls.txt`, "utf8");
check("S0 matches the recorded mainnet eth_calls on the CASE.md EOA (rescue 0x, junk 0x, 0x8feb1b8b reverts)",
  /0xddc8685b: 0x\n/.test(mc) && /0xdeadbeef: 0x\n/.test(mc) && /0x8feb1b8b: .*execution reverted/.test(mc) && mc.includes("0xef01003ae1f70cf6da80955936f5599d103fcf62162d10"));

// ---------- plan helpers ----------
function plan(args) {
  const reqs = [{ jsonrpc: "2.0", id: 1, method: "initialize", params: {} },
    { jsonrpc: "2.0", id: 2, method: "tools/call", params: { name: "build_rescue_plan", arguments: args } }]
    .map((x) => JSON.stringify(x)).join("\n") + "\n";
  const out = spawnSync("node", [`${REPO}/mcp/server.mjs`], { input: reqs, encoding: "utf8", timeout: 60000 });
  const m = out.stdout.trim().split("\n").map((l) => JSON.parse(l)).find((x) => x.id === 2);
  return JSON.parse(m.result.content[0].text);
}
const step = (p, n) => p.steps.find((s) => s.n === n);
const fill = (cli, v) => cli.replaceAll("<EOA_KEY>", K.eoa.private_key).replaceAll("<SPONSOR_KEY>", K.sponsor.private_key)
  .replaceAll("<AUTH>", v.auth ?? "<AUTH>").replaceAll("<RAW_TX>", v.raw ?? "<RAW_TX>");
const DEAD = { ETH_RPC_URL: "http://127.0.0.1:1" };
const receipt = (raw) => JSON.parse(rpc("eth_getTransactionReceipt", [sh(`cast keccak ${raw}`)]));
const attackerBumpsNonce = () => sh(`cast send ${K.setup.address} --value 0 --private-key ${K.eoa.private_key} --rpc-url ${RPC}`);
let SNAP = rpc("evm_snapshot").replaceAll('"', "");
const reset = () => { const ok = rpc("evm_revert", [SNAP]).replaceAll('"', "") === "true"; SNAP = rpc("evm_snapshot").replaceAll('"', "");
  if (!ok || !allAt(eoa)) throw new Error("reset failed"); };
const prepare = () => { const p = plan({ eoa, safe, wrap, ids: [1, 2], sponsor, rpc: RPC, privateRpc: RPC }); const v = {};
  sh(fill(step(p, 1).cli, v)); v.auth = sh(fill(step(p, 2).cli, v)); const mk = tryRun(fill(step(p, 3).cli, v), DEAD); v.raw = mk.out; return { p, v, mk }; };

// ---------- static: the plan routes through the checker ----------
{
  const p = plan({ eoa, safe, wrap, ids: [1, 2], sponsor, chainId: 1, eoaNonce: 5, sponsorNonce: 0, maxFeeGwei: 30 });
  check("plan: type-4 tx goes to RescueChecker, not to the EOA", lc(step(p, 3).to) === lc(p.parameters.rescueChecker) && step(p, 3).cli.startsWith(`cast mktx ${p.parameters.rescueChecker} "rescueAndCheck(`));
  check("plan: delegate at sponsor nonce 0, checker at 1, rescue tx at 2",
    lc(p.parameters.rescueDelegate) === lc(sh(`cast compute-address ${sponsor} --nonce 0`).split(/\s+/).pop()) &&
    lc(p.parameters.rescueChecker) === lc(sh(`cast compute-address ${sponsor} --nonce 1`).split(/\s+/).pop()) &&
    p.parameters.rescueTxSponsorNonce === "2");
  check("plan: no public `cast send` of the rescue anywhere", !/cast send[^"]*--auth/.test(JSON.stringify(p)));
}

// ---------- R1: fresh rescue through the plan, against the real sweeper ----------
{
  const { p, v, mk } = prepare();
  check("R1 step 1 deployed delegate and checker where the plan predicted",
    sh(`cast code ${p.parameters.rescueDelegate} --rpc-url ${RPC}`).length > 2 && sh(`cast code ${p.parameters.rescueChecker} --rpc-url ${RPC}`).length > 2);
  check("R1 step 3 built the signed type-4 tx with no RPC reachable", mk.code === 0 && /^0x04/.test(v.raw), mk.code ? mk.err.slice(0, 120) : "");
  check("R1 step 4 says FRESH", sh(fill(step(p, 4).cli, v)) === "FRESH");
  sh(fill(step(p, 5).cli, v));
  const conf = tryRun(fill(step(p, 6).cli, v));
  check("R1 status 1 and ids 1,2 at SAFE", conf.code === 0 && /status\s+1/.test(conf.out) && allAt(safe), owners().join(","));
  check("R1 EOA now delegated to the rescue delegate", lc(sh(`cast code ${eoa} --rpc-url ${RPC}`)) === "0xef0100" + lc(p.parameters.rescueDelegate).slice(2));
}

// ---------- R2: Zexo's case, the OLD route: stale rescue sent straight to the EOA succeeds and saves nothing ----------
reset();
{
  const { p, v } = prepare();
  // the pre-fix step 3: same authorization, but the transaction calls rescue on the EOA directly
  const old = sh(`cast mktx ${eoa} "rescue(address,uint256[])" ${wrap} "[1,2]" --auth ${v.auth} --nonce ${p.parameters.rescueTxSponsorNonce} ` +
    `--chain 31337 --gas-limit ${p.parameters.gasLimit} --gas-price 5gwei --priority-gas-price 1gwei --private-key ${K.sponsor.private_key}`);
  attackerBumpsNonce();
  check("R2 step 4 says STALE after the attacker's tx", sh(fill(step(p, 4).cli, v)) === "STALE");
  sh(`cast publish ${old} --rpc-url ${RPC}`);
  const rc = receipt(old);
  check("R2 OLD route, stale: status 1 (a revert-dropping relay would include it)", rc && rc.status === "0x1", `status ${rc?.status}, gas ${parseInt(rc?.gasUsed ?? "0", 16)}`);
  check("R2 OLD route, stale: nothing moved, EOA still on the sweeper", allAt(eoa) && lc(sh(`cast code ${eoa} --rpc-url ${RPC}`)) === "0xef0100" + SWEEPER.slice(2), owners().join(","));
}

// ---------- R3: the fix: the same stale rescue through RescueChecker reverts ----------
reset();
{
  const { p, v } = prepare();
  attackerBumpsNonce();
  check("R3 step 4 says STALE", sh(fill(step(p, 4).cli, v)) === "STALE");
  sh(`cast publish ${v.raw} --rpc-url ${RPC}`);      // sent anyway, to show what a relay would see
  const rc = receipt(v.raw);
  check("R3 NEW route, stale: status 0 (a revert-dropping relay would not include it)", rc && rc.status === "0x0", `status ${rc?.status}`);
  check("R3 nothing moved", allAt(eoa), owners().join(","));
  const sim = tryRun(`cast call ${p.parameters.rescueChecker} "rescueAndCheck(address,address,uint256[],address)" ${eoa} ${wrap} "[1,2]" ${safe} --from ${sponsor} --rpc-url ${RPC}`);
  check("R3 simulation names the reason: NotRescued(1, eoa)", sim.code !== 0 && /NotRescued|0x[0-9a-f]{8}/.test(sim.err) && sim.err.toLowerCase().includes(eoa.slice(2).toLowerCase()), sim.err.split("\n")[0].slice(0, 160));
}

// ---------- R4: mutant: a checker without the ownership check lets the stale rescue land with status 1 ----------
reset();
{
  const { p, v } = prepare();
  const raw = sh(`cast mktx ${mutant} "rescueAndCheck(address,address,uint256[],address)" ${eoa} ${wrap} "[1,2]" ${safe} --auth ${v.auth} ` +
    `--nonce ${p.parameters.rescueTxSponsorNonce} --chain 31337 --gas-limit ${p.parameters.gasLimit} --gas-price 5gwei --priority-gas-price 1gwei --private-key ${K.sponsor.private_key}`);
  attackerBumpsNonce();
  sh(`cast publish ${raw} --rpc-url ${RPC}`);
  const rc = receipt(raw);
  check("R4 mutant (no ownerOf check) is killed: stale tx lands with status 1, nothing moved", rc && rc.status === "0x1" && allAt(eoa), `status ${rc?.status}`);
}

// ---------- R5: stale, then re-signed per the plan: lands through the checker ----------
reset();
{
  const { p, v } = prepare();
  attackerBumpsNonce();
  check("R5 STALE detected", sh(fill(step(p, 4).cli, v)) === "STALE");
  const p2 = plan({ eoa, safe, wrap, ids: [1, 2], sponsor, rpc: RPC, privateRpc: RPC, sponsorNonce: Number(p.parameters.rescueTxSponsorNonce) - 2 });
  check("R5 re-plan keeps delegate, checker and sponsor nonce; auth nonce +1",
    p2.parameters.rescueDelegate === p.parameters.rescueDelegate && p2.parameters.rescueChecker === p.parameters.rescueChecker &&
    p2.parameters.rescueTxSponsorNonce === p.parameters.rescueTxSponsorNonce && Number(p2.parameters.authNonce) === Number(p.parameters.authNonce) + 1);
  const w = {}; w.auth = sh(fill(step(p2, 2).cli, w)); w.raw = tryRun(fill(step(p2, 3).cli, w), DEAD).out;
  check("R5 FRESH after re-signing", sh(fill(step(p2, 4).cli, w)) === "FRESH");
  sh(fill(step(p2, 5).cli, w));
  check("R5 rescue lands: status 1, ids at SAFE", receipt(w.raw)?.status === "0x1" && allAt(safe), owners().join(","));
}

fs.writeFileSync(`${OUT}/results.json`, JSON.stringify({ keys_note: "fresh throwaway keys, chain 31337 only", eoa, safe, sponsor, wrap, mutant, results }, null, 2));
const bad = results.filter((x) => !x.ok).length;
console.log(`\n${results.length - bad}/${results.length} checks passed`);
process.exit(bad ? 1 : 0);
