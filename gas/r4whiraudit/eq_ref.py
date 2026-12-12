"""Big-integer reference for the round-4 arithmetic kernels, driven over anvil (gas container).
usage (cwd verifier/, after `forge build`): python3 -I eq_ref.py <seed> <n_random_eq> <n_random_horner> <out.json>
 - eq: exhaustive lane grid {0,1,p-2,p-1}^10 for one pair (v=2) x cycled over {0,1,2,p-2,p-1,rnd};
       grid-sampled v=3 (pair + odd coordinate) and v=4/5 with pairs offset 1; then n_random_eq random
       canonical cases over v=0..11 and every pair offset. new (shared cache, evaluateBaseEqFrom) and
       old (HEAD~1 per-suffix cache) must both equal the reference prod_k((1-r_k)+(2r_k-1)x^(2^k)) in
       F_p[X]/(X^5+X^2-1).
 - horner: lengths 0..1024 (every residue mod 8 + boundaries), worst-case all lanes p-1 at z=p-1, and
       random canonical; reference sum c_i z^i lane-wise; both must accept, and reject a 1-lane change."""
import json, random, socket, subprocess, sys, time, urllib.request
from pathlib import Path
P = 2130706433
seed, n_eq, n_h, outp = int(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3]), Path(sys.argv[4])
rng = random.Random(seed)

def mul(a, b):
    c = [0] * 9
    for i in range(5):
        if a[i]:
            for j in range(5): c[i + j] += a[i] * b[j]
    # X^5 = 1 - X^2
    for k in range(8, 4, -1):
        v = c[k]; c[k] = 0
        c[k - 5] += v; c[k - 3] -= v
    return tuple(x % P for x in c[:5])

def eq_ref(r, x):
    out = (1, 0, 0, 0, 0); y = x
    for rk in r:
        t = tuple(((1 if i == 0 else 0) - rk[i] + (2 * rk[i] - (1 if i == 0 else 0)) * y) % P for i in range(5))
        out = mul(out, t); y = y * y % P
    return out

def pack(t): return (t[0] << 224) | (t[1] << 192) | (t[2] << 160) | (t[3] << 128) | (t[4] << 96)

def enc_args(*args):
    # ABI: each arg is int or list[int]
    head, tail = [], b''
    base = 32 * len(args)
    for a in args:
        if isinstance(a, int): head.append(a.to_bytes(32, 'big'))
        else:
            head.append((base + len(tail)).to_bytes(32, 'big'))
            tail += len(a).to_bytes(32, 'big') + b''.join(v.to_bytes(32, 'big') for v in a)
    return b''.join(head) + tail

def dec_two_arrays(b):
    def arr(off):
        n = int.from_bytes(b[off:off + 32], 'big')
        return [int.from_bytes(b[off + 32 + 32 * i:off + 64 + 32 * i], 'big') for i in range(n)]
    return arr(int.from_bytes(b[0:32], 'big')), arr(int.from_bytes(b[32:64], 'big'))

art = json.loads(Path('out/R4EqBatch.sol/R4EqBatch.json').read_text())
code = art['bytecode']['object']
sel = {k.split('(')[0]: v for k, v in art['methodIdentifiers'].items()}
with socket.socket() as s:
    s.bind(('127.0.0.1', 0)); port = s.getsockname()[1]
url = f'http://127.0.0.1:{port}'
def rpc(m, p):
    req = urllib.request.Request(url, json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': m, 'params': p}).encode(), {'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=900) as r: return json.load(r)
node = subprocess.Popen(['anvil', '--silent', '--host', '127.0.0.1', '--port', str(port), '--hardfork', 'cancun',
                         '--gas-limit', '30000000000', '--disable-code-size-limit'])
res = {'eq_cases': 0, 'eq_grid_cases': 0, 'eq_mismatch_new': [], 'eq_mismatch_old': [], 'horner_points': 0,
       'horner_vectors': 0, 'horner_fail': []}
try:
    for _ in range(300):
        try: sender = rpc('eth_accounts', [])['result'][0]; break
        except OSError: time.sleep(0.1)
    tx = rpc('eth_sendTransaction', [{'from': sender, 'data': code if code.startswith('0x') else '0x' + code, 'gas': hex(29_000_000)}])['result']
    while (rcpt := rpc('eth_getTransactionReceipt', [tx])['result']) is None: time.sleep(0.05)
    assert int(rcpt['status'], 16) == 1, rcpt
    addr = rcpt['contractAddress']
    def call(name, *args):
        r = rpc('eth_call', [{'to': addr, 'data': sel[name] and '0x' + sel[name] + enc_args(*args).hex(), 'gas': hex(25_000_000_000)}, 'latest'])
        if 'error' in r: raise RuntimeError(r['error'])
        return bytes.fromhex(r['result'][2:])
    L = [0, 1, P - 2, P - 1]
    XS = [0, 1, 2, P - 2, P - 1]
    def run_eq(cases, v, pairs, grid=False):
        # cases: list of (point(list of 5-tuples), x)
        for s in range(0, len(cases), 1500):
            chunk = cases[s:s + 1500]
            flat = [pack(c) for pt, _ in chunk for c in pt]
            xs = [x for _, x in chunk]
            nw, od = dec_two_arrays(call('eqBatch', flat, v, pairs, xs))
            for (pt, x), a, b in zip(chunk, nw, od):
                ref = pack(eq_ref(pt[2 * pairs:], x))
                if a != ref and len(res['eq_mismatch_new']) < 20: res['eq_mismatch_new'].append([v, pairs, [hex(pack(c)) for c in pt], x, hex(a), hex(ref)])
                if b != ref and len(res['eq_mismatch_old']) < 20: res['eq_mismatch_old'].append([v, pairs, [hex(pack(c)) for c in pt], x, hex(b), hex(ref)])
            res['eq_cases'] += len(chunk)
            if grid: res['eq_grid_cases'] += len(chunk)
    # 1. exhaustive lane grid, one pair.
    cases = []
    for m in range(4 ** 10):
        lanes = [L[(m >> (2 * i)) & 3] for i in range(10)]
        x = XS[m % 5] if m % 6 else rng.randrange(P)
        cases.append(([tuple(lanes[:5]), tuple(lanes[5:])], x))
    run_eq(cases, 2, 0, True)
    print('grid v=2 done', res['eq_cases'], flush=True)
    # 2. grid-sampled v=3 (odd coordinate), v=4/5 with pairs = 1, v=6 pairs = 2.
    for v, pairs, cnt in ((3, 0, 60000), (3, 1, 20000), (4, 1, 40000), (5, 1, 40000), (6, 2, 20000), (7, 3, 20000)):
        cases = [([tuple(rng.choice(L) for _ in range(5)) for _ in range(v)], rng.choice(XS + [rng.randrange(P)])) for _ in range(cnt)]
        run_eq(cases, v, pairs, True)
    print('grid sampled done', res['eq_cases'], flush=True)
    # 3. random canonical.
    done = 0
    while done < n_eq:
        v = rng.randrange(0, 12); pairs = rng.randrange(0, v // 2 + 1)
        cnt = min(1500, n_eq - done)
        def coord():
            return tuple(rng.choice(L) if rng.random() < 0.1 else rng.randrange(P) for _ in range(5))
        cases = [([coord() for _ in range(v)], rng.choice(XS) if rng.random() < 0.05 else rng.randrange(P)) for _ in range(cnt)]
        run_eq(cases, v, pairs); done += cnt
    print('random eq done', res['eq_cases'], flush=True)
    # 4. horner.
    def lanes_ref(cs, z):
        acc = [0] * 5; pw = 1
        for c in cs:
            for i in range(5): acc[i] += c[i] * pw
            pw = pw * z % P
        return pack(tuple(a % P for a in acc))
    def run_h(cs, zs):
        cw = [pack(c) for c in cs]
        ex = [lanes_ref(cs, z) for z in zs]
        b = call('hornerBatch', cw, zs, ex)
        okn, oko = int.from_bytes(b[:32], 'big'), int.from_bytes(b[32:64], 'big')
        if not (okn == 1 and oko == 1): res['horner_fail'].append(['accept', len(cs), okn, oko])
        if zs:
            k = rng.randrange(len(zs)); lane = rng.randrange(5)
            ex[k] = pack(tuple((((ex[k] >> (224 - 32 * i)) & 0xffffffff) + (1 if i == lane else 0)) % P for i in range(5)))
            b = call('hornerBatch', cw, zs, ex)
            if int.from_bytes(b[:32], 'big') != 0 or int.from_bytes(b[32:64], 'big') != 0: res['horner_fail'].append(['reject', len(cs)])
        res['horner_points'] += len(zs); res['horner_vectors'] += 1
    worst = (P - 1,) * 5
    for n in list(range(0, 41)) + [255, 256, 257, 511, 512, 513, 1015, 1016, 1017, 1023, 1024]:
        run_h([worst] * n, [P - 1, P - 2, 0, 1])
        run_h([tuple(rng.randrange(P) for _ in range(5)) for _ in range(n)], [rng.randrange(P) for _ in range(64)])
    done = 0
    while done < n_h:
        n = rng.randrange(0, 1025) if rng.random() < 0.3 else rng.randrange(0, 64)
        zs = [rng.randrange(P) for _ in range(400 if n < 64 else 40)]
        cs = [tuple(rng.choice(L) if rng.random() < 0.1 else rng.randrange(P) for _ in range(5)) for _ in range(n)]
        run_h(cs, zs); done += len(zs)
    print('horner done', res['horner_points'], flush=True)
finally:
    node.terminate()
res['ok'] = not (res['eq_mismatch_new'] or res['eq_mismatch_old'] or res['horner_fail'])
outp.write_text(json.dumps(res, indent=1))
print(json.dumps({k: (v if not isinstance(v, list) else len(v)) for k, v in res.items()}))
