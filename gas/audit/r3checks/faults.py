"""Fault injection for the round-3 constraints change. usage: faults.py <verifier_dir> <id> | list
Applies fault <id> to <verifier_dir>/src (each replacement must match exactly once)."""
import sys
from pathlib import Path

AIR = 'src/leanvm/LeanVmAir.sol'
LOG = 'src/leanvm/LeanVmGroupedLogUp.sol'
F = {
    'drop2': ('drop one execution constraint (value -> 0)', AIR,
              '_zero(e, flagDeref.mul(U.at(flat, 6).sub(nu[2])));', '_zero(e, 0);'),
    'drop3': ('drop one extension constraint (value -> 0)', AIR,
              '_zero(e, U.at(shift, 1).mul(U.at(flat, 2).sub(ONE)));', '_zero(e, 0);'),
    'drop4': ('drop one Poseidon constraint (value -> 0)', AIR,
              '_bool(e, U.at(flat, 9));', '_zero(e, 0);'),
    'drop01': ('kinds 0/1: address offset step skipped (LogUp denominator i>0 wrong)', LOG,
               'term = term.add(step);', ''),
    'bus00': ('reuse air[0] for both bus values', LOG,
              'uint256 fp = U.at(air, 1);', 'uint256 fp = U.at(air, 0);'),
    'skipShift': ('skip hoisted check of shift (execution AIR)', AIR,
                  'U.inBounds(flat.length > 19 && shift.length > 1 && betaEq.length > 15);',
                  'U.inBounds(flat.length > 19 && betaEq.length > 15);'),
    'skipBeta': ('skip hoisted check of betaEq (extension AIR)', AIR,
                 'U.inBounds(flat.length > 28 && shift.length > 12 && betaEq.length > 15);',
                 'U.inBounds(flat.length > 28 && shift.length > 12);'),
    'offPos': ('Poseidon flat bound off by one (> 108)', AIR,
               'flat.length > 109 ||', 'flat.length > 108 ||'),
    'offHelper': ('kinds 0/1 helper bound off by one (f.length > 19)', LOG,
                  'U.inBounds(f.length > 20);', 'U.inBounds(f.length > 19);'),
    'offBad': ('kinds 0/1 f >= 2*bad - 1', LOG,
               'f.length >= 2 * bad);', 'f.length + 1 >= 2 * bad);'),
    'betaIdx': ('wrong betaEq index in kind-2 fingerprint (12 -> 13)', LOG,
                'fp = U.at(beta, 12).mul(U.at(f, 0))', 'fp = U.at(beta, 13).mul(U.at(f, 0))'),
    'betaRun': ('run addition adds beta[1] instead of beta[0]', LOG,
                ': term.add(U.at(beta, 0));', ': term.add(U.at(beta, 1));'),
    'karSign': ('Karatsuba cross term sign (+p1 -> -p1)', AIR,
                '.sub(p0).sub(p2).add(p1));', '.sub(p0).sub(p2).sub(p1));'),
    'dbl': ('extension domain: one doubling too few', AIR,
            'domain = _double(_double(_double(domain).add(U.at(flat, 0))));',
            'domain = _double(_double(domain).add(U.at(flat, 0)));'),
    'dbl5': ('isEe * 5 as 4 isEe + isEe -> 2 isEe + isEe', AIR,
             '_double(_double(isEe)).add(isEe)', '_double(isEe).add(isEe)'),
    'mle': ('integerMle revert threshold n > 32', LOG, 'if (n > 31) revert', 'if (n > 32) revert'),
    'last1': ('kind 1: 2 beta[15] -> beta[15]', LOG, 'if (kind == 1) last = last.add(last);', ''),
    'neg': ('kind 3/4 numerator not negated', LOG, 'if (kind != 2) numerator = EF.sub(0, numerator);', ''),
}
if sys.argv[1] == 'list':
    for k, v in F.items(): print(k, '|', v[0])
    sys.exit(0)
root, fid = Path(sys.argv[1]), sys.argv[2]
desc, path, old, new = F[fid]
p = root / path
s = p.read_text()
assert s.count(old) == 1, (fid, s.count(old))
p.write_text(s.replace(old, new))
print('applied', fid)
