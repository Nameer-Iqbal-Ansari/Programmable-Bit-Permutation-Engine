# nl_state_engine — mathematical definition

A deterministic autonomous state machine. No inputs. 34-bit state.

## Transition function

```
S' = PERM(S) xor NL(S)
```

**PERM** — output bit `i` takes input bit `PERM[i]`:

```
i       :  0  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15 16
PERM[i] : 22 25 33 26  8  0  1 27  7 16  5  9  4 20 18  2 19

i       : 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33
PERM[i] :  6 21 13 31 10 12 15 11 24 17 23 32 28 14 29 30  3
```

`PERM` is a single cycle of length 34 over the bit positions, with no fixed
points. Every bit position therefore lies on the cycle that carries the three
positions `NL` writes, so no subset of the state evolves independently of the
rest.

**NL** — zero everywhere except three bit positions, all terms over the
*pre-transition* state `S`:

```
NL(S)[0]  = (S[5] & S[11]) xor CUBIC xor 1
NL(S)[7]  = (S[13] & S[21])
NL(S)[19] = (S[3] & S[28])
```

Two variants, selected by `NL_DEGREE`:

| `NL_DEGREE` | `CUBIC` | Algebraic degree |
|---|---|---|
| 3 | `S[2] & S[9] & S[17]` | 3 |
| 2 | `0` | 2 |

Nothing else differs between them: same `PERM`, same quadratic terms, same
constant. The constant `1` removes the all-zero fixed point.

## Conventions

- Bit 0 is the least significant bit.
- One **step** is one application of `S -> S'`.
- State space is `2^34 = 17179869184`.
- Reset state is all zeros. Any 34-bit value is a legal seed.

## Reference implementation

`model/nl_state_model.c` — standalone, no dependencies.

```
gcc -O3 -o nl_state_model model/nl_state_model.c
./nl_state_model <seed_hex> <steps> [degree]     degree is 3 or 2, default 3
```

First eight states from seed `0x000000000`, `NL_DEGREE = 3`:

```
000000001
000000021
000000421
000200421
000240421
000244421
040244421
140244421
```

The C model is the authority. The RTL is checked against it over 4000 steps
across two seeds, for both degree settings.

## Known properties

Established by exhaustive scan of all `2^34` states:

| | `NL_DEGREE = 3` | `NL_DEGREE = 2` |
|---|---|---|
| Fixed points (`S' = S`) | 0 | 0 |
| States on 2-cycles | 0 | 2 |

The map is a bijection at both degrees, so every state lies on a cycle and no
state has a tail. `PERM` is linear, so a collision would need
`PERM(S1 xor S2)` to have support within `{0, 7, 19}`, restricting
`S1 xor S2` to the three bit positions `{22, 27, 13}`; exhaustive search over
those differences and the nine state bits `NL` reads finds none.

Nothing else about the cycle structure has been computed.

## RTL note

`src/nl_state_engine.sv` wraps `bit_permuter`, whose permutation table is
runtime programmable and defaults to the identity mapping. The table above
must be loaded through the configuration interface before the engine
implements this definition; `tb/nl_state_engine_tb.sv` shows the sequence.
The C model has no such step and always implements the definition directly.
