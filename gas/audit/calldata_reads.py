"""Which calldata words does each build read? Multiset of (frame depth, CALLDATALOAD offset) for the
valid proof, original vs candidate. Explains the CALLDATALOAD count delta seen in opcode_diff.py.

usage (gas container, cwd verifier/): python3 -I ../gas/audit/calldata_reads.py <orig_dir> <cand_dir> <calldata.bin>
"""
import collections, json, socket, subprocess, sys, time, urllib.request
from pathlib import Path

orig_dir, cand_dir, cd = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]).read_bytes()
NAMES = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds", "LeanVmGroupedTerminalVerifier")

def load(d, n):
    f = d / f"{n}.json"
    if not f.exists(): f = d / f"{n}.sol/{n}.json"
    b = json.loads(f.read_text())["bytecode"]
    return b["object"] if isinstance(b, dict) else b

with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"
def rpc(method, params):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as r: out = json.load(r)
    if "error" in out: raise RuntimeError(out["error"])
    return out["result"]

TRACER = """{ r: {}, step: function(log) { if (log.op.toString() == 'CALLDATALOAD') {
  var k = log.getDepth() + ':' + log.stack.peek(0).toString(); this.r[k] = (this.r[k] || 0) + 1; } },
  fault: function() {}, result: function() { return this.r; } }"""
node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun", "--gas-limit", "1000000000"])
try:
    for _ in range(200):
        try: sender = rpc("eth_accounts", [])[0]; break
        except OSError: time.sleep(0.1)
    def send(tx):
        h = rpc("eth_sendTransaction", [dict(tx, **{"from": sender, "gas": hex(900_000_000)})])
        while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.02)
        assert int(r["status"], 16) == 1
        return r
    def deploy(code, *args):
        return send({"data": code + "".join(x[2:].rjust(64, "0") for x in args)})["contractAddress"]
    def deploy_all(d):
        claims = deploy(load(d, NAMES[1]), deploy(load(d, NAMES[0])))
        return deploy(load(d, NAMES[3]), claims, deploy(load(d, NAMES[2])))
    res = []
    for d in (orig_dir, cand_dir):
        a = deploy_all(d)
        t = rpc("debug_traceCall", [{"from": sender, "to": a, "data": "0x" + cd.hex(), "gas": hex(900_000_000)}, "latest", {"tracer": TRACER}])
        res.append(collections.Counter(t))
finally:
    node.terminate()
o, c = res
only_o = o - c; only_c = c - o
print("reads orig", sum(o.values()), "cand", sum(c.values()))
print("distinct (depth, offset) orig", len(o), "cand", len(c), " same set:", set(o) == set(c))
print("orig-only extra reads:", sorted(only_o.items(), key=lambda kv: (kv[0].split(':')[0], int(kv[0].split(':')[1])))[:60])
print("cand-only extra reads:", sorted(only_c.items())[:60])
