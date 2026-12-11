            let M := 0x7f000001
            let mask := 0xffffffff00000000ffffffff00000000ffffffff
            let ae := and(shr(96, a), mask)
            let ao := and(shr(128, a), mask)
            let be := and(shr(96, b), mask)
            let bo := and(shr(128, b), mask)
            let even := mul(ae, be)
            let odd :=
                add(
                    mul(ao, bo),
                    and(shr(32, c), 0x000000000000000000000000ffffffff00000000ffffffff0000000000000000)
                )
            let cross :=
                add(
                    add(mul(ae, bo), mul(ao, be)),
                    and(c, 0x00000000ffffffff00000000ffffffff00000000000000000000000000000000)
                )
            let c0 := add(mul(shr(224, a), shr(224, b)), shr(224, c))
            let laneMask := 0xffffffffffffffff
            let c1 := shr(192, cross)
            let c2 := add(shr(192, even), shr(128, odd))
            let c3 := and(shr(128, cross), laneMask)
            let c4 := add(and(shr(128, even), laneMask), and(shr(64, odd), laneMask))
            let c5 := and(shr(64, cross), laneMask)
            let c6 := and(add(shr(64, even), odd), laneMask)
            let c7 := and(cross, laneMask)
            let c8 := and(even, laneMask)
            let bias := shl(35, M)
            out := or(
                or(
                    or(
                        shl(224, mod(add(add(c0, c5), sub(bias, c8)), M)),
                        shl(192, mod(add(c1, c6), M))
                    ),
                    or(
                        shl(160, mod(add(add(add(c2, sub(bias, c5)), c7), c8), M)),
                        shl(128, mod(add(add(c3, sub(bias, c6)), c8), M))
                    )
                ),
                shl(96, mod(add(c4, sub(bias, c7)), M))
            )
