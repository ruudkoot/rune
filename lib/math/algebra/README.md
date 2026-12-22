# Core Algebra and Algebraic Domains

<!-- Area: Mathematics, time, and finance -->

Structured mathematical error taxonomy (`MathError`), resource budgets
(`MathBudget`), SML algebraic hierarchy (`MathAlg`, `MathPrimeFieldFn`), first-class
runtime ring and field dictionaries (`RingCtx`), arbitrary-precision bit and root
helpers (`MathBits`), and bounded PARI/GP data-file parsing (`MathData`).

Built purely in Standard ML '97 over Rune's GMP-backed `IntInf`, `lib/rational`,
`lib/collections`, and `lib/io`, with zero C FFI.

## Modules

- `MathError` (`MATH_ERROR`): Structured exception taxonomy (`Error`) and rigor/provenance types.
- `MathBudget` (`MATH_BUDGET`): Pre-allocation resource ceilings including `strict16MiB`.
- `MathAlg` (`MATH_ALG`), `MathPrimeFieldFn`: Static `IntRing`, `RatField`, `Gf2Field`, and prime fields `F_p`.
- `RingCtx` (`RING_CTX`): First-class runtime domain dictionaries (`ring_ctx`, `euclidean_ctx`, `field_ctx`, `finite_field_ctx`, `valued_field_ctx`).
- `MathBits` (`MATH_BITS`): Exact integer digits, bitwise ops, valuations, `logInt`, `sqrtInt`, `sqrtnInt`, `isSquare`, `isPower`, `isPolygonal`.
- `MathData` (`MATH_DATA`): Budgeted pure-SML reader for PARI/GP data literals and optional external data packages.

## Quick start

    (* Load via `rune --library rational --library collections --library io --library math/algebra` *)
    val (s, r) = MathBits.sqrtInt (IntInf.fromInt 1000)
