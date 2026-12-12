# Source inside the gas container (cwd verifier/): exports CODE_<NAME> from gas/decoderfix_audit/build/.
for f in ../gas/decoderfix_audit/build/*.hex; do n=$(basename $f .hex | tr a-z A-Z); export CODE_$n=$(tr -d '\n' < $f); done
i=0; for f in ../gas/decoderfix_audit/seeds/*.hex; do export SEED_$i=$(tr -d '\n' < $f); i=$((i+1)); done
