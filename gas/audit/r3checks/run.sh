#!/bin/sh
# Audit of the round-3 constraints change (v/r3-checks 252ddc5). Run from the worktree root. Containers only.
#   1 expose.sh        : test/r3audit/x{new,old} = src / HEAD~1 copies with fractions (old: virtualBus) internal
#   2 R3Audit.t.sol    : per-constraint vectors, LogUp nums/dens, bus reuse, sensitivity, poisoned shapes
#   3 R3AuditE2E.t.sol : LeanVmConstraints.evaluate new vs HEAD~1, 6000 runs x 50 cases + non-canonical map
#   4 R3AuditShared    : KoalaBearExt5Shared add/sub == KoalaBearExt5 add/sub for every word
#   5 faults.sh        : fault injection (faults.py) -> which tests catch each fault
#   6 instrument.py + reach.py : no non-canonical value reaches section/evaluate/AIR via verify()
#   keccak sequence + shape fuzz: gas/audit/keccak_seq.py, gas/audit/shape_fuzz.py (see out/e2e.log)
C="docker compose -f docker-compose.gas.yml run --rm -T gas"
$C '../gas/audit/r3checks/expose.sh >/dev/null && forge test --offline --match-path "test/r3audit/*" --no-match-test Debug --gas-limit 100000000000000 --fuzz-runs ${1:-2000} -vv'
