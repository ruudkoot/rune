# Core Algebra and Algebraic Domains

<!-- Area: Mathematics -->

Structured mathematical error taxonomy (`MathError`), resource budgets
(`MathBudget`), SML algebraic hierarchy (`MathAlg`, `MathPrimeFieldFn`),
first-class runtime ring and field dictionaries (`RingCtx`), modular rings
(`Zn`), finite fields (`FiniteField`), finite abelian groups (`AbelianGroup`),
permutations (`Perm`), arbitrary-precision bit and root helpers (`MathBits`),
and REPL pretty-printing (`MathAlgebraRepl`).

Built purely in Standard ML '97 over Rune's GMP-backed `IntInf` and
`lib/rational`, with zero C FFI and zero I/O.

## Modules

- `MathError` (`MATH_ERROR`): Structured exception taxonomy (`Error`) and rigor/provenance types.
- `MathBudget` (`MATH_BUDGET`): Pre-allocation resource ceilings including `strict16MiB`.
- `MathAlg` (`MATH_ALG`), `MathPrimeFieldFn`: Static `IntRing`, `RatField`, `Gf2Field`, and prime fields `F_p`.
- `RingCtx` (`RING_CTX`): First-class runtime domain dictionaries (`ring_ctx`, `euclidean_ctx`, `field_ctx`, `finite_field_ctx`, `valued_field_ctx`).
- `Zn` (`ZN`): Modular integer rings `Z/nZ`, Chinese Remainder Theorem, centered lifting, and `RingCtx`/`FieldCtx` adapters.
- `FiniteField` (`FINITE_FIELD_MOD`): Arbitrary finite fields `F_{p^n}` with Conway/sparse polynomials, Frobenius maps, and discrete logarithms.
- `AbelianGroup` (`ABELIAN_GROUP`): Finite abelian groups, elementary divisors, subgroup lattices, and character duality.
- `Perm` (`PERM`): Finite permutations with Lehmer coding, disjoint cycles, order, and parity.
- `MathBits` (`MATH_BITS`): Exact integer digits, bitwise ops, valuations, `logInt`, `sqrtInt`, `sqrtnInt`, `isSquare`, `isPower`, `isPolygonal`.
- `MathAlgebraRepl` (`MATH_ALGEBRA_REPL`): Automatic `Compiler.addPrettyPrinter` hooks and display options for `Zn` and `FiniteField`.

## Quick start

    (* Load via `rune --library rational --library math/algebra` *)
    val (s, r) = MathBits.sqrtInt (IntInf.fromInt 1000)
