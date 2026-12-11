"""Find operand lanes that put the c4 coefficient sum (a4b0+a3b1+a2b2+a1b3+a0b4) exactly at 2^64+d.
Layout: a0=a1=a3=a4=b0=b1=b3=b4=v (v = p-1 or 2^31-1), a2=s, b2=t with s*t = 2^64+d-4v^2, s,t <= v.
Prints Solidity constants for verifier/test/R3MulAudit.t.sol. usage: python3 -I c4_boundary.py"""
import math, random
P = 2**31 - 2**24 + 1
def is_prime(n):
    if n < 2: return False
    for q in (2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37):
        if n % q == 0: return n == q
    d, s = n - 1, 0
    while d % 2 == 0: d //= 2; s += 1
    for a in (2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37):
        x = pow(a, d, n)
        if x in (1, n - 1): continue
        for _ in range(s - 1):
            x = x * x % n
            if x == n - 1: break
        else: return False
    return True
def rho(n):
    if n % 2 == 0: return 2
    while True:
        c = random.randrange(1, n); f = lambda x: (x * x + c) % n
        x = y = random.randrange(2, n); d = 1
        while d == 1: x = f(x); y = f(f(y)); d = math.gcd(abs(x - y), n)
        if d != n: return d
def factor(n):
    if n == 1: return []
    if is_prime(n): return [n]
    d = rho(n); return factor(d) + factor(n // d)
def divisors(n):
    ds = {1}
    for q in factor(n): ds |= {x * q for x in ds}
    return ds
random.seed(1)
for name, v in (("Q", P - 1), ("R", 2**31 - 1)):
    for d in range(-6, 7):
        n = 2**64 + d - 4 * v * v
        if n <= 0: continue
        best = next(((s, n // s) for s in sorted(divisors(n), reverse=True) if s <= v and n // s <= v), None)
        if best:
            s, t = best
            assert 4 * v * v + s * t == 2**64 + d
            print(f"{name} d={d:+d} s={s:#x} t={t:#x}")
