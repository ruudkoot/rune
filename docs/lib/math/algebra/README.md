# Core Algebra and Algebraic Domains

Structured mathematical error taxonomy ([`MathError`](str/MathError.md)), resource budgets
([`MathBudget`](str/MathBudget.md)), SML algebraic hierarchy ([`MathAlg`](str/MathAlg.md), [`MathPrimeFieldFn`](fun/MathPrimeFieldFn.md)),
first-class runtime ring and field dictionaries ([`RingCtx`](str/RingCtx.md)), modular rings
([`Zn`](str/Zn.md)), finite fields ([`FiniteField`](str/FiniteField.md)), finite abelian groups ([`AbelianGroup`](str/AbelianGroup.md)),
permutations ([`Perm`](str/Perm.md)), arbitrary-precision bit and root helpers ([`MathBits`](str/MathBits.md)),
and REPL pretty-printing ([`MathAlgebraRepl`](str/MathAlgebraRepl.md)).

Built purely in Standard ML '97 over Rune's GMP-backed `IntInf` and
`lib/rational`, with zero C FFI and zero I/O.

\#\# Modules

- [`MathError`](str/MathError.md) ([`MATH_ERROR`](sig/MATH_ERROR.md)): Structured exception taxonomy (`Error`) and rigor/provenance types.
- [`MathBudget`](str/MathBudget.md) ([`MATH_BUDGET`](sig/MATH_BUDGET.md)): Pre-allocation resource ceilings including `strict16MiB`.
- [`MathAlg`](str/MathAlg.md) ([`MATH_ALG`](sig/MATH_ALG.md)), [`MathPrimeFieldFn`](fun/MathPrimeFieldFn.md): Static `IntRing`, `RatField`, `Gf2Field`, and prime fields `F_p`.
- [`RingCtx`](str/RingCtx.md) ([`RING_CTX`](sig/RING_CTX.md)): First-class runtime domain dictionaries (`ring_ctx`, `euclidean_ctx`, `field_ctx`, `finite_field_ctx`, `valued_field_ctx`).
- [`Zn`](str/Zn.md) ([`ZN`](sig/ZN.md)): Modular integer rings `Z/nZ`, Chinese Remainder Theorem, centered lifting, and [`RingCtx`](str/RingCtx.md)/`FieldCtx` adapters.
- [`FiniteField`](str/FiniteField.md) ([`FINITE_FIELD_MOD`](sig/FINITE_FIELD_MOD.md)): Arbitrary finite fields `F_{p^n}` with Conway/sparse polynomials, Frobenius maps, and discrete logarithms.
- [`AbelianGroup`](str/AbelianGroup.md) ([`ABELIAN_GROUP`](sig/ABELIAN_GROUP.md)): Finite abelian groups, elementary divisors, subgroup lattices, and character duality.
- [`Perm`](str/Perm.md) ([`PERM`](sig/PERM.md)): Finite permutations with Lehmer coding, disjoint cycles, order, and parity.
- [`MathBits`](str/MathBits.md) ([`MATH_BITS`](sig/MATH_BITS.md)): Exact integer digits, bitwise ops, valuations, `logInt`, `sqrtInt`, `sqrtnInt`, `isSquare`, `isPower`, `isPolygonal`.
- [`MathAlgebraRepl`](str/MathAlgebraRepl.md) ([`MATH_ALGEBRA_REPL`](sig/MATH_ALGEBRA_REPL.md)): Automatic `Compiler.addPrettyPrinter` hooks and display options for [`Zn`](str/Zn.md) and [`FiniteField`](str/FiniteField.md).

\#\# Quick start

```sml
(* Load via `rune --library rational --library math/algebra` *)
val (s, r) = MathBits.sqrtInt (IntInf.fromInt 1000)
```

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`ABELIAN_GROUP`](sig/ABELIAN_GROUP.md) | Finite abelian groups (elementary divisors, subgroup lattice enumeration, and character duality). |
| [`COMM_RING`](sig/COMM_RING.md) | Commutative unital ring. |
| [`EQ_TYPE`](sig/EQ_TYPE.md) | Types equipped with mathematical equality, total ordering, and ASCII formatting. |
| [`EUCLIDEAN_DOMAIN`](sig/EUCLIDEAN_DOMAIN.md) | Euclidean domain with division with remainder and extended GCD. |
| [`FIELD`](sig/FIELD.md) | Exact field with total multiplicative inversion on nonzero elements. |
| [`FINITE_FIELD`](sig/FINITE_FIELD.md) | Static finite field `F_q`. |
| [`FINITE_FIELD_MOD`](sig/FINITE_FIELD_MOD.md) | Arbitrary finite fields `F_{p^n}` with Conway/sparse irreducible defining polynomials, Frobenius endomorphisms, discrete logarithms, subfield embeddings, extensions, and first-class `FiniteFieldCtx` adapters. |
| [`GROUP`](sig/GROUP.md) | Group with exact inverses. |
| [`INTEGRAL_DOMAIN`](sig/INTEGRAL_DOMAIN.md) | Commutative integral domain (no nonzero zero-divisors) with exact divisibility. |
| [`MATH_ALG`](sig/MATH_ALG.md) | Canonical static ring and field structures shared by `lib/math/*` and `lib/logic`. |
| [`MATH_ALGEBRA_REPL`](sig/MATH_ALGEBRA_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`Zn.ring`](sig/ZN.md#type-ring), [`Zn.elem`](sig/ZN.md#type-elem), [`FiniteField.field`](sig/FINITE_FIELD_MOD.md#type-field), and [`FiniteField.elt`](sig/FINITE_FIELD_MOD.md#type-elt). |
| [`MATH_BITS`](sig/MATH_BITS.md) | Exact integer bit, radix-digit, shift, valuation, and integer-root operations over Rune's GMP-backed `IntInf.int`. |
| [`MATH_BUDGET`](sig/MATH_BUDGET.md) | Explicit resource budgets preventing DoS allocation across polynomial, matrix, factoring, number-field, modular-form, and data-loading algorithms. |
| [`MATH_ERROR`](sig/MATH_ERROR.md) | Structured error taxonomy, mathematical rigor markers, and proof-status types shared across all `lib/math/*` libraries. |
| [`MONOID`](sig/MONOID.md) | Associative unital monoid. |
| [`ORDERED_FIELD`](sig/ORDERED_FIELD.md) | Totally ordered field (`Q`, real algebraic subfields). |
| [`PERM`](sig/PERM.md) | Finite permutations on `{1, ..., n}` with Lehmer coding, disjoint cycle decomposition, order, and parity. |
| [`RING`](sig/RING.md) | Unital associative ring (not necessarily commutative). |
| [`RING_CTX`](sig/RING_CTX.md) | First-class immutable runtime algebraic domain dictionaries ([`RingCtx`](str/RingCtx.md), `EuclideanCtx`, `FieldCtx`, `FiniteFieldCtx`, `ValuedFieldCtx`) enabling generic polynomial, matrix, series, algebra, and curve algorithms over both static SML rings and runtime-parameterized domains (`Z/nZ`, `F_q`, `Q_p`, number fields `K`, relative extensions `L/K`). |
| [`SEMI_RING`](sig/SEMI_RING.md) | Unital semiring. |
| [`VALUED_FIELD`](sig/VALUED_FIELD.md) | Discrete valuation field (such as `Q_p` or Laurent series `K((x))`). |
| [`ZN`](sig/ZN.md) | Modular integer rings `Z/nZ` with runtime modulus `n >= 1`, Chinese Remainder Theorem, centered lifting, and first-class [`RingCtx`](str/RingCtx.md) / `FieldCtx` adapters. |

## Functors

| Functor |  |
| --- | --- |
| [`MathPrimeFieldFn`](fun/MathPrimeFieldFn.md) | MathPrimeFieldFn: static finite prime field F\_p = Z/pZ. |

---

<sub>Generated by runedoc; do not edit.</sub>
