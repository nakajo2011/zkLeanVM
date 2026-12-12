"""Original vs candidate on fresh valid proofs (one anvil, both deployments).

usage: check.py <baseline_dir> <candidate_out_dir> <n_mutations> <seed> <calldata.bin>...

Per calldata: both builds must ACCEPT with identical returndata (the program id); tx gas of both is
reported; then `n_mutations` byte-level mutations (gas/harness/diff.py's generator, copied because
diff.py runs on import) must get the same accept/reject and returndata from both. Also prints the
verifier-visible shape of each proof (describe.py). One JSON line per proof, then a summary line.
Exit 1 on any divergence or on a proof that either build rejects.
The RPC / deploy / mutation code below is copied from gas/harness/diff.py (frozen) unchanged in behaviour.
"""
import json, random, socket, subprocess, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from describe import describe, signature  # noqa: E402

base_dir, cand_dir, n_mut, seed = Path(sys.argv[1]), Path(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
fixtures = [Path(p) for p in sys.argv[5:]]
NAMES = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds", "LeanVmGroupedTerminalVerifier")
P = 2130706433  # KoalaBear


def load(d, n):
    f = d / f"{n}.json"
    if not f.exists(): f = d / f"{n}.sol/{n}.json"
    a = json.loads(f.read_text()); b = a["bytecode"]
    return b["object"] if isinstance(b, dict) else b


with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"


def rpc(method, params):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(), {"Content-Type": "application/json"})
    # Unlike diff.py: retried on a dropped connection (anvil drops some concurrent multi-MB requests).
    for attempt in range(6):
        try:
            with urllib.request.urlopen(req, timeout=1200) as r: out = json.load(r)
            break
        except OSError:
            if attempt == 5: raise
            time.sleep(2 ** attempt)
    if "error" in out: raise RuntimeError(out["error"])
    return out["result"]


def mutations(data, rng, n):
    """Identical to diff.py's generator."""
    L = len(data)
    yield "truncate1", data[:-1]
    yield "truncate32", data[:-32]
    yield "extend1", data + b"\x00"
    yield "extend32", data + b"\x00" * 32
    yield "extend32nz", data + b"\x01" * 32
    yield "selector", bytes([data[0] ^ 1]) + data[1:]
    kinds = ("bit", "byte", "addp", "zero32", "swap32", "copy32", "inc", "ff32")
    for i in range(n):
        k = kinds[i % len(kinds)]; b = bytearray(data)
        off = 4 + (i * (L - 4) // n + rng.randrange(max(1, (L - 4) // n))) % (L - 4)
        if k == "bit": b[off] ^= 1 << rng.randrange(8)
        elif k == "byte": b[off] = (b[off] + rng.randrange(1, 256)) % 256
        elif k == "inc":
            b[off] = (b[off] + 1) % 256
        elif k == "addp":
            off = min(off, L - 4)
            for o in (off, off - off % 4, 4 + (off - 4) - (off - 4) % 4):
                v = int.from_bytes(b[o:o + 4], "big")
                if v + P < 2 ** 32: b[o:o + 4] = (v + P).to_bytes(4, "big"); off = o; break
            else: b[off] ^= 0x80
        else:
            w = 4 + ((off - 4) // 32) * 32
            if w + 32 > L: w = L - 32
            if k == "zero32": b[w:w + 32] = bytes(32)
            elif k == "ff32": b[w:w + 32] = b"\xff" * 32
            else:
                w2 = 4 + rng.randrange((L - 36) // 32) * 32
                if k == "swap32": b[w:w + 32], b[w2:w2 + 32] = b[w2:w2 + 32], b[w:w + 32]
                else: b[w:w + 32] = b[w2:w2 + 32]
        if bytes(b) != data: yield f"{k}@{off}", bytes(b)


node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun", "--gas-limit", "4000000000",
                         "--no-request-size-limit"])  # unlike diff.py: calldata above ~1 MB
failures = []; rows = []; fx_data = [None, []]
try:
    for _ in range(200):
        try: sender = rpc("eth_accounts", [])[0]; break
        except OSError: time.sleep(0.1)

    def send(tx):
        h = rpc("eth_sendTransaction", [dict(tx, **{"from": sender, "gas": hex(3_500_000_000)})])
        while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.02)
        return r

    def deploy(code, *args):
        r = send({"data": code + "".join(x[2:].rjust(64, "0") for x in args)})
        assert int(r["status"], 16) == 1, "deploy reverted"
        return r["contractAddress"]

    def deploy_all(d):
        claims = deploy(load(d, NAMES[1]), deploy(load(d, NAMES[0])))
        return deploy(load(d, NAMES[3]), claims, deploy(load(d, NAMES[2])))

    A, B = deploy_all(base_dir), deploy_all(cand_dir)

    def call(addr, data):
        try: return (True, rpc("eth_call", [{"from": sender, "to": addr, "data": "0x" + data.hex(), "gas": hex(3_500_000_000)}, "latest"]))
        except RuntimeError as e:
            err = e.args[0] if e.args and isinstance(e.args[0], dict) else {}
            if data == fx_data[0]: fx_data[1].append(str(e.args[0])[:300])  # why a valid proof was rejected
            return (False, err.get("data"))  # revert data must agree too

    for fx in fixtures:
        data = fx.read_bytes(); rng = random.Random(seed); name = fx.parent.name; fx_data[:] = [data, []]
        d = describe(data)
        ra, rb = call(A, data), call(B, data)
        row = {"name": name, "path": str(fx), "orig_accepts": ra[0], "cand_accepts": rb[0], "returndata_equal": ra == rb,
               "program_id": ra[1] if ra[0] else None}
        if not (ra[0] and rb[0] and ra == rb):
            failures.append({"name": name, "path": str(fx), "kind": "VALID", "orig": ra, "cand": rb, "errors": fx_data[1]})
        if ra[0]:
            row["orig_tx_gas"] = int(send({"to": A, "data": "0x" + data.hex()})["gasUsed"], 16)
        if rb[0]:
            row["cand_tx_gas"] = int(send({"to": B, "data": "0x" + data.hex()})["gasUsed"], 16)
        if ra[0] and rb[0]:
            row["delta"] = row["cand_tx_gas"] - row["orig_tx_gas"]
            row["saving_pct"] = round(-100 * row["delta"] / row["orig_tx_gas"], 2)
        muts = list(mutations(data, rng, n_mut)); acc = 0; div = 0; acc_labels = []

        def one(m):
            return m[0], call(A, m[1]), call(B, m[1])

        with ThreadPoolExecutor(8 if len(data) < 400_000 else 3) as ex:
            for label, x, y in ex.map(one, muts):
                acc += x[0]
                if x[0]: acc_labels.append(label)
                if x != y:
                    div += 1; failures.append({"name": name, "path": str(fx), "kind": label, "orig": x, "cand": y})
        row.update(mutations=len(muts), orig_accepts_mutated=acc, accepted_labels=acc_labels[:12], mutation_divergences=div, shape=d, signature=signature(d))
        rows.append(row)
        print(json.dumps(row), flush=True)
finally:
    node.terminate()
print(json.dumps({"summary": True, "proofs": len(rows), "failures": failures[:20], "n_failures": len(failures), "ok": not failures}))
sys.exit(1 if failures else 0)
