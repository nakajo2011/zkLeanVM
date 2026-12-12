// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
import { Diag654Accept2 } from "./Diag654Accept2.t.sol";
import { Codes } from "./Codes.sol";
import { Vm } from "forge-std/Vm.sol";
contract Meter2 {
    function m(address a, bytes calldata d, uint256 lim) external returns (bool ok, uint256 used, bytes memory o) {
        bytes memory dd = d;
        uint256 g0 = gasleft(); (ok, o) = a.call{ gas: lim }(dd); used = g0 - gasleft();
    }
}
contract Deploy654 is Diag654Accept2 {
    address constant A = address(0xA11CE); address constant B = address(0xB0B);
    function setCodes() internal { vm.etch(A, Codes.NEW); vm.etch(B, Codes.ORIG); }
    function d654() internal pure returns (bytes memory) {
        uint256 s = rnd(654, 0x5eed + 13); Input memory x = valid(s); return mutate(x, s, s % 5);
    }
    function testDeploy654() external {
        setCodes();
        bytes memory d = d654();
        Meter2 mt = new Meter2();
        uint256[6] memory lims = [uint256(1_000_000), 3_000_000, 10_000_000, 100_000_000, 300_000_000, 1_000_000_000];
        for (uint256 i; i < 6; ++i) {
            (bool o1, uint256 u1, bytes memory r1) = mt.m(A, d, lims[i]);
            (bool o2, uint256 u2, bytes memory r2) = mt.m(B, d, lims[i]);
            emit log(string.concat(vm.toString(lims[i]), " new ", vm.toString(o1), " ", vm.toString(r1), " ", vm.toString(u1), " | orig ", vm.toString(o2), " ", vm.toString(r2), " ", vm.toString(u2)));
        }
    }
    function testDeployCrafted() external {
        setCodes();
        sweep(A, B, vm.envOr("NIN", uint256(4)), vm.envOr("RLO", uint256(159)), vm.envOr("RHI", uint256(160)));
    }
}
