"""Independent reference + structured vectors for the audit of fullRoundPair's CRT MDS (commit 5da1624).
usage (container, cwd verifier/): python3 -I ../gas/r4audit/gen.py  -> writes test/r4audit/R4AuditVectors.sol

The 16x16 circulant is taken from the AUTHOR'S comment row only to cross-check: the reference row below is
typed independently from the pre-change (HEAD~1) dense code, and both are asserted equal.
Each case is a pre-round state s (16 packed ext5) and offset; expected = keccak of the 16 output words of two
full rounds (+rc lane 0, cube, dense MDS with % p per lane). The inputs are built backwards (ext5 cube root,
MDS inverse mod p) so that the CUBE VECTOR entering round 1 or round 2 is a chosen pattern:
  sweep   : v * e_(j, lane), j < 16, lane < 5, v in {1, p-1}, entering round 1 (offset 0) and round 2 (offset 0)
            -> NEW == REF on these is the column-by-column recovery of the matrix (round bijective).
  struct  : per output index i < 8: N_i max (T = 2p-1 everywhere it is read), N_i min (T = 1; the T = -1 case of
            a p-2 bias in lane c4), each with all lanes equal or lanes rotated; all p-1, all 0, all 1, halves,
            even/odd alternation; entering round 1 and round 2, at offsets 0 and 64.
"""
import hashlib, re, sys
from pathlib import Path

P = 0x7F000001
SRC = Path("src/leanvm/LeanVmPoseidonAirConstants.sol").read_text()
BLOB = bytes.fromhex(re.search(r'hex"([0-9a-f]+)"', SRC).group(1))
W = [int.from_bytes(BLOB[4 * i:4 * i + 4], "big") for i in range(len(BLOB) // 4)]

# Pre-change dense code (HEAD~1 fullRoundPair): mload(base + 32k) multiplied by these, k = 0..15.
ROW = [1, 1, 51, 1, 11, 17, 2, 1, 101, 63, 15, 2, 67, 22, 13, 3]
M = [[ROW[(j - i) % 16] for j in range(16)] for i in range(16)]  # y_i = sum_k ROW[k] x_(i+k)

def emul(a, b):
    c = [0] * 9
    for i in range(5):
        for j in range(5):
            c[i + j] += a[i] * b[j]
    for k in range(8, 4, -1):  # X^5 = 1 - X^2
        c[k - 5] += c[k]; c[k - 3] -= c[k]
    return [v % P for v in c[:5]]

def epow(a, e):
    r = [1, 0, 0, 0, 0]
    while e:
        if e & 1: r = emul(r, a)
        a = emul(a, a); e >>= 1
    return r

E3 = pow(3, -1, P ** 5 - 1)
def cube(a): return emul(emul(a, a), a)
def croot(a):
    r = epow(a, E3); assert cube(r) == a; return r

def matvec(m, xs):  # xs: 16 ext5, per lane
    return [[sum(m[i][j] * xs[j][k] for j in range(16)) % P for k in range(5)] for i in range(16)]

def inv(m):
    n = 16; a = [row[:] + [int(i == j) for j in range(n)] for i, row in enumerate(m)]
    for c in range(n):
        r = next(r for r in range(c, n) if a[r][c] % P)
        a[c], a[r] = a[r], a[c]
        iv = pow(a[c][c], -1, P); a[c] = [v * iv % P for v in a[c]]
        for r in range(n):
            if r != c and a[r][c]:
                f = a[r][c]; a[r] = [(v - f * w) % P for v, w in zip(a[r], a[c])]
    return [row[n:] for row in a]

MI = inv(M)
assert all(sum(M[i][k] * MI[k][j] for k in range(16)) % P == int(i == j) for i in range(16) for j in range(16))

def rc(off, i): return W[off + i]
def addrc(x, r): return [(x[0] + r) % P] + x[1:]
def rnd(state, off): return matvec(M, [cube(addrc(s, rc(off, i))) for i, s in enumerate(state)])
def pair(state, off): return rnd(rnd(state, off), off + 16)

def pre_round(cubes, off):  # state s with cube(s + rc) == cubes
    return [addrc(croot(c), P - rc(off, i) % P) for i, c in enumerate(cubes)]

def state_for(cubes, off, which):
    if which == 1: return pre_round(cubes, off)
    s1 = pre_round(cubes, off + 16)          # state entering round 2
    x = matvec(MI, s1)                        # round-1 cube vector
    return pre_round(x, off)

def pack(e): return sum(v << (224 - 32 * k) for k, v in enumerate(e))

# ---- CRT claim, re-derived from ROW (not from the new source) -------------------------------------
cyc = [ROW[k] + ROW[k + 8] for k in range(8)]
neg = [ROW[k + 8] - ROW[k] for k in range(8)]
assert cyc == [102, 64, 66, 3, 78, 39, 15, 4], cyc
assert neg == [100, 62, -36, 1, 56, 5, 11, 2], neg
assert sum(abs(v) for v in neg) == 273 and sum(ROW) == 371

cases = []  # (tag, offset, state)
Z = [0] * 5
for which in (1, 2):
    for j in range(16):
        for ln in range(5):
            for v in (1, P - 1):
                cv = [Z[:] for _ in range(16)]; cv[j][ln] = v
                cases.append((f"sweep r{which} j{j} l{ln} v{v}", 0, state_for(cv, 0, which)))

def pat_N(i, hi, lo):  # per position value pattern making T read by output i extreme
    x = [None] * 16
    for k in range(8):
        m = i + k
        if k == 2:  # read as T_(m+8) = x_m - x_(m+8) + p
            x[m % 16], x[(m + 8) % 16] = hi, lo
        else:       # T_m = x_(m+8) - x_m + p
            x[m % 16], x[(m + 8) % 16] = lo, hi
    return x

patterns = []
for i in range(8):
    for tag, hi, lo in (("Nmax", P - 1, 0), ("Nmin", 0, P - 1)):
        x = pat_N(i, hi, lo)
        patterns.append((f"{tag} i{i} same", [[x[j]] * 5 for j in range(16)]))
        xs = [pat_N((i + ln) % 8, hi, lo) for ln in range(5)]
        patterns.append((f"{tag} i{i} rot", [[xs[ln][j] for ln in range(5)] for j in range(16)]))
for tag, f in (("allpm1", lambda j: P - 1), ("all0", lambda j: 0), ("all1", lambda j: 1),
               ("half_hi", lambda j: P - 1 if j < 8 else 0), ("half_lo", lambda j: 0 if j < 8 else P - 1),
               ("even", lambda j: P - 1 if j % 2 == 0 else 0), ("odd", lambda j: P - 1 if j % 2 else 0),
               ("half_hi1", lambda j: P - 1 if j < 8 else 1)):
    patterns.append((tag, [[f(j)] * 5 for j in range(16)]))
# T = -1 under a p-2 bias in lane c4 (index 4): x_j = p-1, x_(j+8) = 0 in lane 4 only, other lanes 0.
for j in range(8):
    cv = [Z[:] for _ in range(16)]; cv[j][4] = P - 1
    patterns.append((f"Tminus1 j{j}", cv))
for off in (0, 64):
    for which in (1, 2):
        for tag, cv in patterns:
            cases.append((f"{tag} r{which} o{off}", off, state_for(cv, off, which)))

# ---- emit: per case 16 input words, then sha256 of the 16 expected output words; offsets separately ----
def emit(sel):
    data = bytearray()
    for tag, off, st in sel:
        out = pair(st, off)
        data += off.to_bytes(32, "big")
        data += b"".join(pack(e).to_bytes(32, "big") for e in st)
        data += hashlib.sha256(b"".join(pack(e).to_bytes(32, "big") for e in out)).digest()
    return "0x" + data.hex()
# Read by R4AuditTest through vm.ffi(cat) when R4A_VEC=1 (a bytes literal this size stalls via-IR compilation).
# Layout per case (18 words): offset, 16 pre-round state words, sha256(16 expected output words).
sweep = [c for c in cases if c[0].startswith("sweep")]
struct = [c for c in cases if not c[0].startswith("sweep")]
Path("test/r4audit/sweep.hex").write_text(emit(sweep))
Path("test/r4audit/struct.hex").write_text(emit(struct))
Path("test/r4audit/struct_tags.txt").write_text("\n".join(t for t, _, _ in struct) + "\n")
print("sweep", len(sweep), "struct", len(struct))
