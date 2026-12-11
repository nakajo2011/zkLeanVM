#!/bin/sh
# mkvar.sh <variant>: project copy of verifier/src under var/<variant>, where each letter of
# <variant> moves one library's ext5 add/sub back to the out-of-line KoalaBearExt5Shared
# (bit-identical for every input): A LeanVmAir, G LeanVmGroupedLogUp (both -> Constraints),
# F LeanVmWhirFolding, R LeanVmWhirArithmetic (both -> WhirRounds). "inl" = source as is.
v=$1; d=/work/gas/r3config/var/$v
rm -rf $d; mkdir -p $d; cp -r /work/verifier/src $d/src; ln -s /work/verifier/lib $d/lib
cp /work/verifier/remappings.txt $d/
L=$d/src/leanvm
imp='import { KoalaBearExt5Shared as Shared } from "..\/field\/KoalaBearExt5Shared.sol";'
case $v in *A*) sed -i "s/using { E.add, E.sub,/using { Shared.add, Shared.sub,/; /^import { KoalaBearExt5 as E }/a $imp" $L/LeanVmAir.sol;; esac
case $v in *G*) sed -i "s/using { EF.add, EF.sub,/using { Shared.add, Shared.sub,/; s/\bEF\.\(add\|sub\)(/Shared.\1(/g; /^import { KoalaBearExt5 as EF }/a $imp" $L/LeanVmGroupedLogUp.sol;; esac
case $v in *F*) sed -i "s/\bEF\.\(add\|sub\)(/Shared.\1(/g; /^import { KoalaBearExt5 as EF }/a $imp" $L/LeanVmWhirFolding.sol;; esac
case $v in *R*) sed -i "s/\bEF\.\(add\|sub\)(/Shared.\1(/g; /^import { KoalaBearExt5 as EF }/a $imp" $L/LeanVmWhirArithmetic.sol;; esac
cd $d && diff -r /work/verifier/src src | grep -c '^[<>]' 
