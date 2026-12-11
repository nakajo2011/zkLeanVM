"""Ordered KECCAK256 input sequence of the verification tx: original vs candidate (audit of v/merkle).

usage (gas container, cwd verifier/):
  python3 -I ../gas/audit/keccak_seq.py <orig_dir> <cand_dir> <calldata.bin>...
orig_dir / cand_dir hold <Name>.json or <Name>.sol/<Name>.json (deploy bytecode), as shape_fuzz.py.
For each fixture both deployments run the tx under a JS tracer recording every KECCAK256 in
execution order as (contract, size, input bytes) and the digest left on the stack. Prints whether
the sequences are identical, the count, total hashed bytes, tx gasUsed of both and the delta.
"""
import hashlib, json, socket, subprocess, sys, time, urllib.request
from pathlib import Path

orig_dir, cand_dir = Path(sys.argv[1]), Path(sys.argv[2])
fixtures = [Path(p) for p in sys.argv[3:]]
NAMES = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds", "LeanVmGroupedTerminalVerifier")

TRACER = r"""{
 seq: [], want: false,
 step: function(log, db) {
   if (this.want) { this.seq[this.seq.length - 1].push(log.stack.peek(0).toString(16)); this.want = false; }
   var op = log.op.toString();
   if (op == 'KECCAK256' || op == 'SHA3') {
     var off = log.stack.peek(0).valueOf(); var sz = log.stack.peek(1).valueOf();
     this.seq.push([toHex(log.contract.getAddress()), sz, toHex(log.memory.slice(off, off + sz))]);
     this.want = true;
   }
 },
 fault: function(log, db) {},
 result: function(ctx, db) { return {seq: this.seq, gasUsed: ctx.gasUsed}; }
}"""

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
    with urllib.request.urlopen(req, timeout=3600) as r: o = json.load(r)
    if "error" in o: raise RuntimeError(o["error"])
    return o["result"]

node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun",
                         "--gas-limit", "1000000000", "--steps-tracing"])
ok = True
try:
    for _ in range(200):
        try: sender = rpc("eth_accounts", [])[0]; break
        except OSError: time.sleep(0.1)
    def send(tx):
        h = rpc("eth_sendTransaction", [dict(tx, **{"from": sender, "gas": hex(900_000_000)})])
        while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.05)
        assert int(r["status"], 16) == 1, "reverted"
        return h, r
    def deploy(code, *args):
        return send({"data": code + "".join(x[2:].rjust(64, "0") for x in args)})[1]["contractAddress"]
    def deploy_all(d):
        claims = deploy(load(d, NAMES[1]), deploy(load(d, NAMES[0])))
        return deploy(load(d, NAMES[3]), claims, deploy(load(d, NAMES[2])))
    A, B = deploy_all(orig_dir), deploy_all(cand_dir)
    for fx in fixtures:
        data = "0x" + fx.read_bytes().hex()
        res = []
        for addr in (A, B):
            h, r = send({"to": addr, "data": data})
            t = rpc("debug_traceTransaction", [h, {"tracer": TRACER}])
            res.append((int(r["gasUsed"], 16), t["seq"]))
        (ga, sa), (gb, sb) = res
        # contract addresses differ between deployments: compare (size, input, digest) only
        ka = [(x[1], x[2], x[3] if len(x) > 3 else None) for x in sa]
        kb = [(x[1], x[2], x[3] if len(x) > 3 else None) for x in sb]
        same = ka == kb
        ok &= same
        first = next((i for i, (x, y) in enumerate(zip(ka, kb)) if x != y), None)
        dig = hashlib.sha256(json.dumps(ka).encode()).hexdigest()[:16]
        print(json.dumps({"fixture": str(fx), "keccak_sequence_identical": same, "count": [len(ka), len(kb)],
                          "bytes": [sum(x[0] for x in ka), sum(x[0] for x in kb)], "first_diff": first,
                          "seq_sha256_16": dig, "tx_gas": [ga, gb], "delta": gb - ga}), flush=True)
finally:
    node.terminate()
sys.exit(0 if ok else 1)
