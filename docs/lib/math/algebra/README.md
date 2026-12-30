# Core Algebra and Algebraic Domains

Structured mathematical error taxonomy ([`MathError`](str/MathError.md)), resource budgets
([`MathBudget`](str/MathBudget.md)), SML algebraic hierarchy ([`MathAlg`](str/MathAlg.md), [`MathPrimeFieldFn`](fun/MathPrimeFieldFn.md)),
first-class runtime domain dictionaries ([`RingCtx`](str/RingCtx.md)), first-class mathematical
maps and homomorphisms ([`MathMap`](str/MathMap.md)), modular rings ([`Zn`](str/Zn.md)), Conway-default finite
fields ([`FiniteField`](str/FiniteField.md)), finite Galois rings ([`GaloisRing`](str/GaloisRing.md)), immutable dynamic
algebraic closures ([`AlgClosure`](str/AlgClosure.md)), discrete valuation rings ([`ValRing`](str/ValRing.md)), finite
nearfields ([`NearField`](str/NearField.md)), finitely generated abelian groups ([`AbelianGroup`](str/AbelianGroup.md)),
right-action permutations ([`Perm`](str/Perm.md)), arbitrary-precision bit and root helpers
([`MathBits`](str/MathBits.md)), and REPL pretty-printing ([`MathAlgebraRepl`](str/MathAlgebraRepl.md)).

Built purely in Standard ML '97 over Rune's GMP-backed `IntInf`, `lib/rational`,
and `lib/random`, with zero C FFI, zero hidden `ref` caches, and zero I/O.

\#\# Modules

- [`MathError`](str/MathError.md) ([`MATH_ERROR`](sig/MATH_ERROR.md)): Structured exception taxonomy (`Error`), rigor/provenance types, `rand_mode`, `decision`, and `verified`.
- [`MathBudget`](str/MathBudget.md) ([`MATH_BUDGET`](sig/MATH_BUDGET.md)): Pre-allocation resource ceilings including `strict16MiB`.
- [`MathAlg`](str/MathAlg.md) ([`MATH_ALG`](sig/MATH_ALG.md)), [`MathPrimeFieldFn`](fun/MathPrimeFieldFn.md): Static `IntRing`, `RatField`, `Gf2Field`, prime fields `F_p`, and static hierarchy signatures [`EQ_TYPE`](sig/EQ_TYPE.md) through [`NEAR_FIELD`](sig/NEAR_FIELD.md).
- [`RingCtx`](str/RingCtx.md) ([`RING_CTX`](sig/RING_CTX.md)): First-class runtime domain dictionaries (`ring_ctx`, `ring_caps`, `integral_domain_ctx`, `ufd_ctx`, `pid_ctx`, `euclidean_ctx`, `dedekind_ctx`, `field_ctx`, `ordered_field_ctx`, `finite_field_ctx`, `valued_field_ctx`, `group_ctx`, `module_ctx`, `algebra_ctx`).
- [`MathMap`](str/MathMap.md) ([`MATH_MAP`](sig/MATH_MAP.md)): First-class immutable maps, homomorphisms, and isomorphisms with diagrammatic right-action composition and preimage/kernel/image witnesses.
- [`Zn`](str/Zn.md) ([`ZN`](sig/ZN.md)): Modular integer rings `Z/nZ`, Chinese Remainder Theorem, centered lifting, and [`RingCtx`](str/RingCtx.md)/`FieldCtx` adapters.
- [`FiniteField`](str/FiniteField.md) ([`FINITE_FIELD_MOD`](sig/FINITE_FIELD_MOD.md)): Arbitrary finite fields `F_{p^n}` with canonical Conway polynomials by default, external lookup hooks, sparse option, Frobenius maps, discrete logarithms, and Conway-compatible subfield embeddings.
- [`GaloisRing`](str/GaloisRing.md) ([`GALOIS_RING`](sig/GALOIS_RING.md)): Finite Galois rings `GR(p^k, r)` with Hensel-lifted defining polynomials, Teichmuller lifts, Frobenius automorphisms, trace, and norm.
- [`AlgClosure`](str/AlgClosure.md) ([`ALG_CLOSURE`](sig/ALG_CLOSURE.md)): Immutable D5 / Steel dynamic triangular algebraic closure over any exact [`RingCtx.field_ctx`](sig/RING_CTX.md#type-field_ctx).
- [`ValRing`](str/ValRing.md) ([`VAL_RING`](sig/VAL_RING.md)): Exact discrete valuation rings `Z_(p)`, `K[t]_(f)`, and `K[t]_(oo)` with Euclidean division and [`RingCtx.euclidean_ctx`](sig/RING_CTX.md#type-euclidean_ctx) adapters.
- [`NearField`](str/NearField.md) ([`NEAR_FIELD_MOD`](sig/NEAR_FIELD_MOD.md)): Finite right nearfields covering all Dickson pairs `DN(q, v)` and all seven exceptional Zassenhaus nearfields.
- [`AbelianGroup`](str/AbelianGroup.md) ([`ABELIAN_GROUP`](sig/ABELIAN_GROUP.md)): Finitely generated abelian groups `Z^r (+) (+) Z/d_i Z` in ascending invariant order with exact Smith presentations, element arithmetic, subgroups, quotients, homomorphisms, row-HNF subgroup lattices, and character duality.
- [`Perm`](str/Perm.md) ([`PERM`](sig/PERM.md)): Finite permutations on `{1, ..., n}` with Magma/GAP right-action multiplication, disjoint cycles, conjugation, commutators, Lehmer coding, and [`RingCtx.group_ctx`](sig/RING_CTX.md#type-group_ctx).
- [`MathBits`](str/MathBits.md) ([`MATH_BITS`](sig/MATH_BITS.md)): Exact integer digits, bitwise ops, valuations, `logInt`, `sqrtInt`, `sqrtnInt`, `isSquare`, `isPower`, `isPolygonal`.
- [`MathAlgebraRepl`](str/MathAlgebraRepl.md) ([`MATH_ALGEBRA_REPL`](sig/MATH_ALGEBRA_REPL.md)): Automatic `Compiler.addPrettyPrinter` hooks and display options for [`Zn`](str/Zn.md) and [`FiniteField`](str/FiniteField.md).

\#\# Quick start

```sml
(* Load via `rune --library rational --library random --library math/algebra` *)
val (s, r) = MathBits.sqrtInt (IntInf.fromInt 1000)
```

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`ABELIAN_GROUP`](sig/ABELIAN_GROUP.md) | Finitely generated abelian groups `Z^r (+) Z/d_1 Z (+) ... (+) Z/d_k Z` following Rune's global Magma/GAP convention: torsion invariants in ascending divisibility order `d_1 \| d_2 \| ... \| d_k` (`d_i > 1`), row-HNF subgroups, element arithmetic, presentations, homomorphisms, subgroup lattices, and character duality. |
| [`ALG_CLOSURE`](sig/ALG_CLOSURE.md) | Constructive algebraic closure `Kbar` of an exact field `K` using immutable D5 / Steel lazy triangular splitting systems with zero hidden mutable state. |
| [`COMM_RING`](sig/COMM_RING.md) | Commutative unital ring. |
| [`DEDEKIND_DOMAIN`](sig/DEDEKIND_DOMAIN.md) | Commutative Dedekind domain with fractional ideal arithmetic and prime factorization. |
| [`EQ_TYPE`](sig/EQ_TYPE.md) | Types equipped with mathematical equality, total ordering, and ASCII formatting. |
| [`EUCLIDEAN_DOMAIN`](sig/EUCLIDEAN_DOMAIN.md) | Euclidean domain with division with remainder and extended GCD. |
| [`FIELD`](sig/FIELD.md) | Exact field with total multiplicative inversion on nonzero elements. |
| [`FINITE_FIELD`](sig/FINITE_FIELD.md) | Static finite field `F_q`. |
| [`FINITE_FIELD_MOD`](sig/FINITE_FIELD_MOD.md) | Arbitrary finite fields `F_{p^n}` with canonical Conway-polynomial default construction (Magma/GAP compatible subfield embedding lattice), pure lookup hook for external Conway tables, sparse irreducible option, Frobenius, discrete logarithms, subfield embeddings, extensions, and `FiniteFieldCtx` adapters. |
| [`GALOIS_RING`](sig/GALOIS_RING.md) | Finite Galois rings `GR(p^k, r) = (Z/p^k Z)[t]/(f(t))` where `f` is monic of degree `r` and irreducible modulo `p`, including Teichmuller lifts, Frobenius automorphisms, trace/norm, and residue-field reduction. |
| [`GROUP`](sig/GROUP.md) | Group with exact inverses. |
| [`INTEGRAL_DOMAIN`](sig/INTEGRAL_DOMAIN.md) | Commutative integral domain (no nonzero zero-divisors) with exact divisibility. |
| [`LOCAL_RING`](sig/LOCAL_RING.md) | Local ring with unique maximal ideal and discrete or general valuation test. |
| [`MATH_ALG`](sig/MATH_ALG.md) | Canonical static ring and field structures shared by `lib/math/*` and `lib/logic`. |
| [`MATH_ALGEBRA_REPL`](sig/MATH_ALGEBRA_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`Zn.ring`](sig/ZN.md#type-ring), [`Zn.elem`](sig/ZN.md#type-elem), [`FiniteField.field`](sig/FINITE_FIELD_MOD.md#type-field), and [`FiniteField.elt`](sig/FINITE_FIELD_MOD.md#type-elt). |
| [`MATH_BITS`](sig/MATH_BITS.md) | Exact integer bit, radix-digit, shift, valuation, and integer-root operations over Rune's GMP-backed `IntInf.int`. |
| [`MATH_BUDGET`](sig/MATH_BUDGET.md) | Explicit resource budgets preventing DoS allocation across polynomial, matrix, factoring, number-field, modular-form, and data-loading algorithms. |
| [`MATH_ERROR`](sig/MATH_ERROR.md) | Structured error taxonomy, mathematical rigor markers, randomized algorithm modes, and semi-decidable outcome types shared across all `lib/math/*` libraries. |
| [`MATH_MAP`](sig/MATH_MAP.md) | First-class immutable mathematical maps, structure-preserving homomorphisms, and bijective isomorphisms with optional preimage/section, kernel, and image witnesses across all `lib/math/*` algebraic domains. |
| [`MONOID`](sig/MONOID.md) | Associative unital monoid. |
| [`NEAR_FIELD`](sig/NEAR_FIELD.md) | Right nearfield: additive group with one-sided right distributivity `(a + b) * c = a * c + b * c` and nonzero multiplicative group. |
| [`NEAR_FIELD_MOD`](sig/NEAR_FIELD_MOD.md) | Finite right nearfields: Dickson nearfields `DN(q, v)` for all valid Dickson pairs `(q, v)` and all seven exceptional Zassenhaus nearfields of orders `5^2, 7^2, 11^2, 11^2, 23^2, 29^2, 59^2`. |
| [`ORDERED_FIELD`](sig/ORDERED_FIELD.md) | Totally ordered field (`Q`, real algebraic subfields). |
| [`PERM`](sig/PERM.md) | Finite permutations on `{1, ..., n}` following Rune's global Magma/GAP right-action convention: `compose (p, q)` satisfies `i^(p * q) = (i^p)^q = q(p(i))`. |
| [`PID`](sig/PID.md) | Principal ideal domain with Bezout extended GCD. |
| [`RING`](sig/RING.md) | Unital associative ring (not necessarily commutative). |
| [`RING_CTX`](sig/RING_CTX.md) | First-class immutable runtime algebraic domain dictionaries ([`RingCtx`](str/RingCtx.md) v2) covering rings, integral domains, UFDs, PIDs, Euclidean domains, Dedekind domains, fields, ordered/finite/valued fields, groups, modules, and algebras with optional capability probes (`ring_caps`). |
| [`SEMI_RING`](sig/SEMI_RING.md) | Unital semiring. |
| [`UFD`](sig/UFD.md) | Unique factorization domain with GCD, LCM, and irreducible factorization. |
| [`VALUED_FIELD`](sig/VALUED_FIELD.md) | Discrete valuation field (such as `Q_p` or Laurent series `K((x))`). |
| [`VAL_RING`](sig/VAL_RING.md) | Discrete valuation rings `Z_(p)` (localization of `Z` at prime `p`) and `K[t]_(f)` / `K[t]_(oo)` (localizations of univariate rational function fields), supporting exact valuations, uniformizers, Euclidean arithmetic, and `EuclideanCtx` adapters. |
| [`ZN`](sig/ZN.md) | Modular integer rings `Z/nZ` with runtime modulus `n >= 1`, Chinese Remainder Theorem, centered lifting, and first-class [`RingCtx`](str/RingCtx.md) / `FieldCtx` adapters. |

## Functors

| Functor |  |
| --- | --- |
| [`MathPrimeFieldFn`](fun/MathPrimeFieldFn.md) | MathPrimeFieldFn: static finite prime field F\_p = Z/pZ. |

---

<sub>Generated by runedoc; do not edit.</sub>
