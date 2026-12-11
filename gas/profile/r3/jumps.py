"""Locate executed solc safety checks (panic 0x32 bounds, 0x11 overflow, ...) by source site (measurement only).

usage (in the gas container, cwd verifier/): python3 -I ../gas/profile/bounds.py <artifact.json> <calldata.bin> <project_root>
Records every JUMP/JUMPI (pc, destination); a JUMPI into a panic block is a guard. Guards inside a shared helper
(bounds-checked index function) are attributed to each JUMP into the helper, i.e. the caller's source location.
Deploys the 4 contracts like tools/verifier-gas/profile.py, sends the tx, and runs a JS tracer that aggregates
per (contract, pc): count, gas; KECCAK256 byte sizes; per-frame peak memory; CALL/STATICCALL argument sizes.
Then maps pc -> (file, function) the same way profile.py does and writes a JSON summary.
"""
import collections, json, re, socket, subprocess, sys, time, urllib.request
from pathlib import Path

artifact, calldata_path, root, outp = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]), None
PARTS = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds")
arts = {n: json.loads((artifact.parent.parent / f"{n}.sol/{n}.json").read_text()) for n in (artifact.stem,) + PARTS}
out = artifact.parent.parent
cache = next(c for c in (json.loads(f.read_text()) for f in root.glob("*/solidity-files-cache.json")) if c["paths"]["artifacts"] == out.name)
build = {a["path"]: a["build_id"] for f in cache["files"].values() for versions in f["artifacts"].values() for profiles in versions.values() for a in profiles.values()}
def source_paths(name):
    info = json.loads((out / f"build-info/{build[f'{name}.sol/{name}.json']}.json").read_text())
    return {int(k): v for k, v in info["source_id_to_path"].items()}
spans = {}
def function_at(file, offset):
    if file not in spans:
        text = (root / file).read_text(); o = []
        for m in re.finditer(r"\bfunction (\w+)\(", text):
            i = text.find("{", m.end()); depth, j = 1, i + 1
            while depth and j < len(text): depth += (text[j] == "{") - (text[j] == "}"); j += 1
            o.append((m.start(), j, m.group(1)))
        spans[file] = (text, o)
    text, o = spans[file]
    inner = [s for s in o if s[0] <= offset < s[1]]
    return (max(inner)[2] if inner else "<file scope>")

TRACER = r"""{
 j: {},
 step: function(log, db) {
   var op = log.op.toString();
   if (op == 'JUMP' || op == 'JUMPI') {
     var k = toHex(log.contract.getAddress()) + ':' + log.getPC() + ':' + log.stack.peek(0).valueOf();
     this.j[k] = (this.j[k] || 0) + 1;
   }
 },
 fault: function(log, db) {},
 result: function(ctx, db) { return {j: this.j, gasUsed: ctx.gasUsed}; }
}"""

with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"
def rpc(method, params):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=3600) as r: o = json.load(r)
    if "error" in o: raise RuntimeError(o["error"])
    return o["result"]
node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun",
                         "--gas-limit", "1000000000", "--steps-tracing"])
try:
    for _ in range(100):
        try: sender = rpc("eth_accounts", [])[0]; break
        except OSError: time.sleep(0.1)
    def send(tx):
        h = rpc("eth_sendTransaction", [dict(tx, **{"from": sender, "gas": hex(900_000_000)})])
        while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.05)
        assert int(r["status"], 16) == 1, "reverted"
        return h, r
    def deploy(name, *args):
        return send({"data": arts[name]["bytecode"]["object"] + "".join(x[2:].rjust(64, "0") for x in args)})[1]["contractAddress"]
    address = {n: deploy(n) for n in ("LeanVmConstraints", "LeanVmWhirRounds")}
    address["LeanVmExecutionClaims"] = deploy("LeanVmExecutionClaims", address["LeanVmConstraints"])
    address[artifact.stem] = deploy(artifact.stem, address["LeanVmExecutionClaims"], address["LeanVmWhirRounds"])
    h, rec = send({"to": address[artifact.stem], "data": "0x" + calldata_path.read_bytes().hex()})
    res = rpc("debug_traceTransaction", [h, {"tracer": TRACER}])
finally:
    node.terminate()

name_of = {a.lower(): n for n, a in address.items()}
import json as _j, os as _os
_j.dump({"j": res["j"], "address": address}, open(_os.environ["JUMPS_OUT"], "w"))
