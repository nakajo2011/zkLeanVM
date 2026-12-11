"""Tiny evaluator for straight-line Yul bodies (let/assign, add sub mul mod shl shr and or not), used to sanity-check
generated kernels against a Python reference before compiling them."""
import re, random
P = 0x7f000001; U = (1 << 256) - 1
F = {"add": lambda x, y: (x + y) & U, "sub": lambda x, y: (x - y) & U, "mul": lambda x, y: (x * y) & U,
     "mod": lambda x, y: x % y if y else 0, "shl": lambda s, x: (x << s) & U if s < 256 else 0, "shr": lambda s, x: x >> s if s < 256 else 0,
     "and": lambda x, y: x & y, "or": lambda x, y: x | y, "not": lambda x: U ^ x, "addmod": lambda x, y, m: (x + y) % m if m else 0,
     "mulmod": lambda x, y, m: (x * y) % m if m else 0, "xor": lambda x, y: x ^ y}
TOK = re.compile(r"\s*(0x[0-9a-fA-F]+|\d+|[A-Za-z_][A-Za-z_0-9]*|:=|[(),{}])")
def run(body, env):
    toks = TOK.findall(re.sub(r"//[^\n]*", "", body)); i = 0; env = dict(env)
    def expr():
        nonlocal i
        t = toks[i]; i += 1
        if t[0].isdigit(): return int(t, 0)
        if i < len(toks) and toks[i] == "(":
            i += 1; args = []
            while toks[i] != ")":
                args.append(expr())
                if toks[i] == ",": i += 1
            i += 1; return F[t](*args)
        return env[t]
    while i < len(toks):
        t = toks[i]
        if t in ("{", "}"): i += 1; continue
        if t == "let":
            name = toks[i + 1]; i += 2
            if i < len(toks) and toks[i] == ":=": i += 1; env[name] = expr()
            else: env[name] = 0
            continue
        name = t; assert toks[i + 1] == ":=", toks[i:i + 3]; i += 2; env[name] = expr()
    return env["out"]
def pack(c): return sum(x << (224 - 32 * k) for k, x in enumerate(c))
def unpack(w): return [(w >> (224 - 32 * k)) & 0xffffffff for k in range(5)]
def mulref(a, b):
    A, Bv = unpack(a), unpack(b); c = [0] * 9
    for i in range(5):
        for j in range(5): c[i + j] += A[i] * Bv[j]
    o = [c[0] + c[5] - c[8], c[1] + c[6], c[2] - c[5] + c[7] + c[8], c[3] - c[6] + c[8], c[4] - c[7]]
    return pack([x % P for x in o])
def ref(kind, a, b, c=0):
    if kind in ("mul", "square"): return mulref(a, b)
    if kind == "muladd": return pack([(x + y) % P for x, y in zip(unpack(mulref(a, b)), unpack(c))])
    if kind == "eq":
        m = unpack(mulref(a, b)); A, Bv = unpack(a), unpack(b)
        return pack([((1 if k == 0 else 0) - A[k] - Bv[k] + 2 * m[k]) % P for k in range(5)])
def check(body, kind, n=300, seed=1, wide=False):
    r = random.Random(seed); vals = [0, 1, P - 1, P - 2]
    for t in range(n):
        def el():
            hi = (1 << 31) - 1 if wide else P - 1
            lanes = [r.choice(vals) if r.random() < 0.3 else r.randint(0, hi) for _ in range(5)]
            return pack(lanes) | r.getrandbits(96)
        a = el(); b = a if kind == "square" else el(); c = el() if kind == "muladd" else 0
        got = run(body, {"a": a, "b": b, "c": c})
        if got != ref(kind, a, b, c): return False, (hex(a), hex(b), hex(c), hex(got))
    return True, None
