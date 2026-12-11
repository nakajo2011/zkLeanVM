#!/bin/sh
# Make test/r3audit/x{new,old}: the transitive sources of LeanVmGroupedLogUp (new = src/, old =
# test/r3checks/orig = byte-identical HEAD~1) with ONLY fractions (and old virtualBus) made internal,
# so the audit test can read the LogUp numerators/denominators element-wise. Run from verifier/.
set -e
for side in new old; do
  [ $side = new ] && S=src || S=test/r3checks/orig
  D=test/r3audit/x$side; rm -rf $D; mkdir -p $D/field $D/leanvm $D/transcript
  for f in field/KoalaBear.sol field/KoalaBearExt5.sol field/KoalaBearExt5Shared.sol field/KoalaBearPackedField.sol \
           leanvm/LeanVmAir.sol leanvm/LeanVmAirLinear.sol leanvm/LeanVmGroupedLogUp.sol leanvm/LeanVmPolynomial.sol \
           leanvm/LeanVmPackedPolynomial.sol leanvm/LeanVmPoseidonAirConstants.sol leanvm/LeanVmTranscript.sol leanvm/LeanVmUnchecked.sol transcript/KeccakChallenger.sol; do
    [ -f $S/$f ] && cp $S/$f $D/$f
  done
  sed -i 's/^\(    ) private pure returns (uint256\[\] memory nums, uint256\[\] memory dens) {\)$/    ) internal pure returns (uint256[] memory nums, uint256[] memory dens) {/' $D/leanvm/LeanVmGroupedLogUp.sol
done
sed -i '/function virtualBus/,/returns (uint256 numerator, uint256 fp)/s/        private$/        internal/' test/r3audit/xold/leanvm/LeanVmGroupedLogUp.sol
# Show that the copies differ from their sources in visibility only.
for side in new old; do [ $side = new ] && S=src || S=test/r3checks/orig
  for f in $(cd test/r3audit/x$side && find . -name '*.sol'); do diff $S/$f test/r3audit/x$side/$f || true; done; done
