#!/bin/sh
# End-to-end audits of the final deploy build (verifier/out-deploy, must be built first) against
# gas/harness/baseline (original bytecode) and the frozen-settings gasopt build (gas/r3config/frozen).
# Run inside the gas container, cwd verifier/.
O=/work/gas/r3config/audit; mkdir -p $O
B=../gas/harness/baseline; G=/work/gas/r3config/frozen/verifier/out-deploy; C=out-deploy
ABI=out-deploy/LeanVmGroupedTerminalVerifier.sol/LeanVmGroupedTerminalVerifier.json
FX=$(ls testdata/*/calldata.bin testdata/*/*/calldata.bin ../gas/holdout/*/calldata.bin)
(python3 -I ../gas/audit/shape_fuzz.py $B $C $ABI 7 2500 $O/shape_fuzz.json $FX > $O/shape_fuzz.log 2>&1; echo "shape_fuzz exit $?") &
(python3 -I ../gas/audit/abi_fuzz.py $B $C $ABI 3 300 $O/abi_fuzz.json $FX > $O/abi_fuzz.log 2>&1; echo "abi_fuzz exit $?") &
(python3 -I ../gas/audit/keccak_seq.py $B $C $FX > $O/keccak_seq_vs_baseline.jsonl 2>&1; echo "keccak_seq_vs_baseline exit $?"
 python3 -I ../gas/audit/keccak_seq.py $G $C $FX > $O/keccak_seq_vs_frozen.jsonl 2>&1; echo "keccak_seq_vs_frozen exit $?") &
(python3 -I ../gas/audit/openings_fuzz.py $B $C $ABI 11 1500 $O/openings_vs_baseline.json $FX > $O/openings_vs_baseline.log 2>&1; echo "openings_vs_baseline exit $?"
 python3 -I ../gas/audit/openings_fuzz.py $G $C $ABI 12 1500 $O/openings_vs_frozen.json $FX > $O/openings_vs_frozen.log 2>&1; echo "openings_vs_frozen exit $?") &
(python3 -I ../gas/r2t_audit/tx_fuzz.py $G $C $ABI 5 5000 $O/tx_fuzz_vs_frozen.json $FX > $O/tx_fuzz.log 2>&1; echo "tx_fuzz_vs_frozen exit $?") &
(python3 -I ../gas/audit/state_compare.py $B $C $O/state_compare_vs_baseline.json $FX > $O/state_compare_vs_baseline.log 2>&1; echo "state_compare_vs_baseline exit $?"
 python3 -I ../gas/audit/state_compare.py $G $C $O/state_compare_vs_frozen.json $FX > $O/state_compare_vs_frozen.log 2>&1; echo "state_compare_vs_frozen exit $?") &
wait
