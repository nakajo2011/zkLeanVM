"""txgas.py with each of the four contracts taken from its own artifact.
usage: mixgas.py V.json C.json E.json W.json calldata.bin [nolimit] -> JSON line"""
import json, socket, subprocess, sys, time, urllib.request
from pathlib import Path
paths = dict(zip(("V", "C", "E", "W"), map(Path, sys.argv[1:5])))
data = Path(sys.argv[5]).read_bytes()
nolimit = len(sys.argv) > 6
art = {k: json.loads(p.read_text()) for k, p in paths.items()}
runtime = {k: (len(a["deployedBytecode"]["object"]) - 2) // 2 for k, a in art.items()}
with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"
def rpc(method, params):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        out = json.load(r)
    if "error" in out: raise RuntimeError(out["error"])
    return out["result"]
cmd = ["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun", "--gas-limit", "1000000000"]
if nolimit: cmd.append("--disable-code-size-limit")
node = subprocess.Popen(cmd)
try:
    for _ in range(100):
        try: sender = rpc("eth_accounts", [])[0]; break
        except OSError: time.sleep(0.1)
    def send(tx):
        h = rpc("eth_sendTransaction", [dict(tx, **{"from": sender, "gas": hex(900_000_000)})])
        while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.05)
        assert int(r["status"], 16) == 1, "reverted"
        return r
    def deploy(a, *args):
        return send({"data": a["bytecode"]["object"] + "".join(x[2:].rjust(64, "0") for x in args)})["contractAddress"]
    try:
        claims = deploy(art["E"], deploy(art["C"]))
        addr = deploy(art["V"], claims, deploy(art["W"]))
    except AssertionError:
        print(json.dumps({"tx_gas": None, "runtime_bytes": runtime, "deploy": "failed"})); sys.exit(0)
    used = int(send({"to": addr, "data": "0x" + data.hex()})["gasUsed"], 16)
    bad = bytearray(data); bad[len(bad) // 2] ^= 1
    try: rpc("eth_call", [{"from": sender, "to": addr, "data": "0x" + bad.hex(), "gas": hex(900_000_000)}, "latest"]); rejected = False
    except RuntimeError: rejected = True
    assert rejected
finally:
    node.terminate()
cd = sum(4 if b == 0 else 16 for b in data)
print(json.dumps({"tx_gas": used, "execution_gas": used - 21000 - cd, "runtime_bytes": runtime, "rejects_corrupted": rejected}))
