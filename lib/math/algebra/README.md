# Core Algebra and Algebraic Domains

<!-- Area: Mathematics -->

Structured mathematical error taxonomy (`MathError`), resource budgets
(`MathBudget`), SML algebraic hierarchy (`MathAlg`, `MathPrimeFieldFn`),
first-class runtime domain dictionaries (`RingCtx`), first-class mathematical
maps and homomorphisms (`MathMap`), modular rings (`Zn`), Conway-default finite
fields (`FiniteField`), finite Galois rings (`GaloisRing`), immutable dynamic
algebraic closures (`AlgClosure`), discrete valuation rings (`ValRing`), finite
nearfields (`NearField`), finitely generated abelian groups (`AbelianGroup`),
right-action permutations (`Perm`), arbitrary-precision bit and root helpers
(`MathBits`), and REPL pretty-printing (`MathAlgebraRepl`).

Built purely in Standard ML '97 over Rune's GMP-backed `IntInf`, `lib/rational`,
and `lib/random`, with zero C FFI, zero hidden `ref` caches, and zero I/O.

## Modules

- `MathError` (`MATH_ERROR`): Structured exception taxonomy (`Error`), rigor/provenance types, `rand_mode`, `decision`, and `verified`.
- `MathBudget` (`MATH_BUDGET`): Pre-allocation resource ceilings including `strict16MiB`.
- `MathAlg` (`MATH_ALG`), `MathPrimeFieldFn`: Static `IntRing`, `RatField`, `Gf2Field`, prime fields `F_p`, and static hierarchy signatures `EQ_TYPE` through `NEAR_FIELD`.
- `RingCtx` (`RING_CTX`): First-class runtime domain dictionaries (`ring_ctx`, `ring_caps`, `integral_domain_ctx`, `ufd_ctx`, `pid_ctx`, `euclidean_ctx`, `dedekind_ctx`, `field_ctx`, `ordered_field_ctx`, `finite_field_ctx`, `valued_field_ctx`, `group_ctx`, `module_ctx`, `algebra_ctx`).
- `MathMap` (`MATH_MAP`): First-class immutable maps, homomorphisms, and isomorphisms with diagrammatic right-action composition and preimage/kernel/image witnesses.
- `Zn` (`ZN`): Modular integer rings `Z/nZ`, Chinese Remainder Theorem, centered lifting, and `RingCtx`/`FieldCtx` adapters.
- `FiniteField` (`FINITE_FIELD_MOD`): Arbitrary finite fields `F_{p^n}` with canonical Conway polynomials by default, external lookup hooks, sparse option, Frobenius maps, discrete logarithms, and Conway-compatible subfield embeddings.
- `GaloisRing` (`GALOIS_RING`): Finite Galois rings `GR(p^k, r)` with Hensel-lifted defining polynomials, Teichmuller lifts, Frobenius automorphisms, trace, and norm.
- `AlgClosure` (`ALG_CLOSURE`): Immutable D5 / Steel dynamic triangular algebraic closure over any exact `RingCtx.field_ctx`.
- `ValRing` (`VAL_RING`): Exact discrete valuation rings `Z_(p)`, `K[t]_(f)`, and `K[t]_(oo)` with Euclidean division and `RingCtx.euclidean_ctx` adapters.
- `NearField` (`NEAR_FIELD_MOD`): Finite right nearfields covering all Dickson pairs `DN(q, v)` and all seven exceptional Zassenhaus nearfields.
- `AbelianGroup` (`ABELIAN_GROUP`): Finitely generated abelian groups `Z^r (+) (+) Z/d_i Z` in ascending invariant order with exact Smith presentations, element arithmetic, subgroups, quotients, homomorphisms, row-HNF subgroup lattices, and character duality.
- `Perm` (`PERM`): Finite permutations on `{1, ..., n}` with Magma/GAP right-action multiplication, disjoint cycles, conjugation, commutators, Lehmer coding, and `RingCtx.group_ctx`.
- `MathBits` (`MATH_BITS`): Exact integer digits, bitwise ops, valuations, `logInt`, `sqrtInt`, `sqrtnInt`, `isSquare`, `isPower`, `isPolygonal`.
- `MathAlgebraRepl` (`MATH_ALGEBRA_REPL`): Automatic `Compiler.addPrettyPrinter` hooks and display options for `Zn` and `FiniteField`.

## Quick start

    (* Load via `rune --library rational --library random --library math/algebra` *)
    val (s, r) = MathBits.sqrtInt (IntInf.fromInt 1000)
