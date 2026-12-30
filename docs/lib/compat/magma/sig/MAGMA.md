# signature MAGMA

[Magma V2.30 Unified Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/magma\_sig.sml](../../../../../lib/compat/magma/magma_sig.sml) |

## Synopsis

```sml
signature MAGMA
structure Magma :> MAGMA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Magma`](../str/Magma.md) | Unified cross-domain Magma V2.30 polymorphic intrinsic dispatcher ([`Magma`](../str/Magma.md)), dispatching strictly to all nine typed domain facades under `lib/compat/magma/*` with zero mathematical algorithms implemented here. | [lib/compat/magma/magma.sml](../../../../../lib/compat/magma/magma.sml) |

Unified cross-domain Magma V2.30 polymorphic intrinsic dispatcher ([`MAGMA`](MAGMA.md)).

Dispatches Magma's 25 heavily overloaded cross-domain intrinsics over
[`MagmaVal.t`](../sig/MAGMA_VAL.md#type-t) directly into the nine typed domain facades under
`lib/compat/magma/*` with zero mathematical algorithms implemented in the
compatibility layer.

**Equivalents** Magma V2.30 [`Order`](#val-order), [`Dimension`](#val-dimension), [`Rank`](#val-rank), [`Basis`](#val-basis), [`Generators`](#val-generators),
[`Kernel`](#val-kernel), [`Image`](#val-image), [`Quotient`](#val-quotient), [`Substructure`](#val-substructure), [`Ideal`](#val-ideal), [`Factorization`](#val-factorization),
[`Roots`](#val-roots), [`MinimalPolynomial`](#val-minimalpolynomial), [`CharacteristicPolynomial`](#val-characteristicpolynomial), [`Discriminant`](#val-discriminant),
[`Norm`](#val-norm), [`Trace`](#val-trace), [`AutomorphismGroup`](#val-automorphismgroup), [`IsIsomorphic`](#val-isisomorphic), [`Evaluate`](#val-evaluate), [`Points`](#val-points),
[`Divisor`](#val-divisor), [`LSeries`](#val-lseries), [`HeckeOperator`](#val-heckeoperator), [`WeightDistribution`](#val-weightdistribution).

## Contents

[Cardinality, dimension, rank, bases, and generators](#cardinality-dimension-rank-bases-and-generators) &middot;
[Subspaces, morphisms, quotients, substructures, and ideals](#subspaces-morphisms-quotients-substructures-and-ideals) &middot;
[Factorization, roots, polynomials, and algebraic invariants](#factorization-roots-polynomials-and-algebraic-invariants) &middot;
[Symmetries, evaluation, geometry, arithmetic, and coding](#symmetries-evaluation-geometry-arithmetic-and-coding)

## Interface

<pre>
signature MAGMA =
sig
  val <a href="#val-order">Order</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-dimension">Dimension</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-rank">Rank</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-basis">Basis</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-generators">Generators</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-kernel">Kernel</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-image">Image</a> : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-quotient">Quotient</a> : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-substructure">Substructure</a> : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-ideal">Ideal</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-factorization">Factorization</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-roots">Roots</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-characteristicpolynomial">CharacteristicPolynomial</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-discriminant">Discriminant</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-norm">Norm</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-trace">Trace</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-automorphismgroup">AutomorphismGroup</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-isisomorphic">IsIsomorphic</a> : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-evaluate">Evaluate</a> : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-points">Points</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-divisor">Divisor</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-lseries">LSeries</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
  val <a href="#val-heckeoperator">HeckeOperator</a> : MagmaVal.ctx * MagmaVal.t * IntInf.int -&gt; MagmaVal.t
  val <a href="#val-weightdistribution">WeightDistribution</a> : MagmaVal.ctx * MagmaVal.t -&gt; MagmaVal.t
end
</pre>

## Cardinality, dimension, rank, bases, and generators

### <a name="val-order"></a>`Order`

```sml
val Order : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Order (ctx, v)` returns the order or cardinality of group, element, code, graph, tableau, character table, or container `v`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`Order`](#val-order) is not defined on `v` or `Budget` if bounded enumeration hits `ctx` ceilings.

**Equivalents** Magma V2.30 [`Order`](#val-order).

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Dimension (ctx, v)` returns the algebraic, vector-space, Krull, affine, or Riemann-Roch dimension of `v`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`Dimension`](#val-dimension) is not defined on `v` or `Budget` on budget exhaustion.

**Equivalents** Magma V2.30 [`Dimension`](#val-dimension).

### <a name="val-rank"></a>`Rank`

```sml
val Rank : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Rank (ctx, v)` returns the matrix, lattice, root-datum, Coxeter, torsion-free abelian, or analytic L-series rank of `v`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`Rank`](#val-rank) is not defined on `v`.

**Equivalents** Magma V2.30 [`Rank`](#val-rank).

### <a name="val-basis"></a>`Basis`

```sml
val Basis : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Basis (ctx, v)` returns a canonical basis of ideal, lattice, code, modular-form space, number field, matrix row space, or algebra `v`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`Basis`](#val-basis) is not defined on `v` or `Budget` on budget exhaustion.

**Equivalents** Magma V2.30 [`Basis`](#val-basis).

### <a name="val-generators"></a>`Generators`

```sml
val Generators : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Generators (ctx, v)` returns the defining generators, vertices, or equations of `v`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`Generators`](#val-generators) is not defined on `v`.

**Equivalents** Magma V2.30 [`Generators`](#val-generators).

## Subspaces, morphisms, quotients, substructures, and ideals

### <a name="val-kernel"></a>`Kernel`

```sml
val Kernel : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Kernel (ctx, v)` returns the left nullspace, dual code, or character kernel of `v`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`Kernel`](#val-kernel) is not defined on `v`.

**Equivalents** Magma V2.30 [`Kernel`](#val-kernel).

### <a name="val-image"></a>`Image`

```sml
val Image : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -> MagmaVal.t
```

`Image (ctx, f, x)` computes the image of `x` under map, matrix, permutation, group action, or code encoder `f`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `(f, x)` is not a supported image pair.

**Equivalents** Magma V2.30 [`Image`](#val-image).

### <a name="val-quotient"></a>`Quotient`

```sml
val Quotient : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -> MagmaVal.t
```

`Quotient (ctx, a, b)` computes the quotient group, colon ideal, Lie quotient, exact scalar/polynomial quotient, or L-function quotient `a / b`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DivByZero`, or `Budget` on invalid quotient arguments.

**Equivalents** Magma V2.30 `quo`, `ColonIdeal`, `ExactQuotient`.

### <a name="val-substructure"></a>`Substructure`

```sml
val Substructure : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -> MagmaVal.t
```

`Substructure (ctx, parent, gens)` builds the subgroup, sublattice, subcode, Lie subalgebra, subscheme, or enlarged ideal spanned by `gens` in `parent`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `(parent, gens)` is unsupported or invalid.

**Equivalents** Magma V2.30 [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus).

### <a name="val-ideal"></a>`Ideal`

```sml
val Ideal : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Ideal (ctx, v)` builds a polynomial ideal from generators, a polynomial, or a scheme's defining equations.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v` cannot define a polynomial ideal.

**Equivalents** Magma V2.30 `ideal`.

## Factorization, roots, polynomials, and algebraic invariants

### <a name="val-factorization"></a>`Factorization`

```sml
val Factorization : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Factorization (ctx, v)` computes the exact prime or irreducible factorization of integer or polynomial `v`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v` is zero or unsupported.

**Equivalents** Magma V2.30 [`Factorization`](#val-factorization).

### <a name="val-roots"></a>`Roots`

```sml
val Roots : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Roots (ctx, v)` returns exact roots with multiplicities for polynomials, embeddings for number fields, or simple roots for root data.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`Roots`](#val-roots) is not defined on `v`.

**Equivalents** Magma V2.30 [`Roots`](#val-roots).

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`MinimalPolynomial (ctx, v)` returns the monic minimal polynomial of a matrix, finite-field element, number field, number-field element, or algebra element.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`MinimalPolynomial`](#val-minimalpolynomial) is not defined on `v`.

**Equivalents** Magma V2.30 [`MinimalPolynomial`](#val-minimalpolynomial).

### <a name="val-characteristicpolynomial"></a>`CharacteristicPolynomial`

```sml
val CharacteristicPolynomial : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`CharacteristicPolynomial (ctx, v)` returns the characteristic polynomial of a matrix, graph, finite-field element, number-field element, or algebra element.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`CharacteristicPolynomial`](#val-characteristicpolynomial) is not defined on `v`.

**Equivalents** Magma V2.30 [`CharacteristicPolynomial`](#val-characteristicpolynomial).

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Discriminant (ctx, v)` returns the exact discriminant of a polynomial, number field, lattice, elliptic curve, hyperelliptic curve, or Brandt module.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`Discriminant`](#val-discriminant) is not defined on `v`.

**Equivalents** Magma V2.30 [`Discriminant`](#val-discriminant).

### <a name="val-norm"></a>`Norm`

```sml
val Norm : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Norm (ctx, v)` returns the absolute norm of a scalar, finite-field element, Galois-ring element, or number-field element.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`Norm`](#val-norm) is not defined on `v`.

**Equivalents** Magma V2.30 [`Norm`](#val-norm).

### <a name="val-trace"></a>`Trace`

```sml
val Trace : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Trace (ctx, v)` returns the trace of a scalar, square matrix, finite-field element, Galois-ring element, or number-field element.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`Trace`](#val-trace) is not defined on `v`.

**Equivalents** Magma V2.30 [`Trace`](#val-trace).

## Symmetries, evaluation, geometry, arithmetic, and coding

### <a name="val-automorphismgroup"></a>`AutomorphismGroup`

```sml
val AutomorphismGroup : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`AutomorphismGroup (ctx, v)` computes the automorphism group of a group, lattice, linear code, or algebraic graph.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`AutomorphismGroup`](#val-automorphismgroup) is not defined on `v`.

**Equivalents** Magma V2.30 [`AutomorphismGroup`](#val-automorphismgroup).

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -> MagmaVal.t
```

`IsIsomorphic (ctx, a, b)` tests isomorphism, isometry, or code equivalence of two objects of the same domain.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `(a, b)` is not a supported isomorphism pair.

**Equivalents** Magma V2.30 [`IsIsomorphic`](#val-isisomorphic), `IsIsometric`, `IsEquivalent`.

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : MagmaVal.ctx * MagmaVal.t * MagmaVal.t -> MagmaVal.t
```

`Evaluate (ctx, f, x)` evaluates polynomial, L-function, modular form, or dynamic map `f` at argument `x`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `(f, x)` is not a supported evaluation pair.

**Equivalents** Magma V2.30 [`Evaluate`](#val-evaluate).

### <a name="val-points"></a>`Points`

```sml
val Points : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Points (ctx, v)` enumerates lattice points of a polytope or rational points of a scheme or elliptic curve.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if [`Points`](#val-points) is unsupported or exceeds `ctx` ceilings.

**Equivalents** Magma V2.30 [`Points`](#val-points), `RationalPoints`, `PointSearch`.

### <a name="val-divisor"></a>`Divisor`

```sml
val Divisor : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`Divisor (ctx, v)` returns the canonical divisor of a function field, passes through a divisor, or returns integer divisors of an integer.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`Divisor`](#val-divisor) is not defined on `v`.

**Equivalents** Magma V2.30 [`Divisor`](#val-divisor), `CanonicalDivisor`, `Divisors`.

### <a name="val-lseries"></a>`LSeries`

```sml
val LSeries : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`LSeries (ctx, v)` attaches the motivic L-function to an elliptic curve, hyperelliptic curve, modular form, number field, or even lattice.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if [`LSeries`](#val-lseries) is not defined on `v`.

**Equivalents** Magma V2.30 [`LSeries`](#val-lseries).

### <a name="val-heckeoperator"></a>`HeckeOperator`

```sml
val HeckeOperator : MagmaVal.ctx * MagmaVal.t * IntInf.int -> MagmaVal.t
```

`HeckeOperator (ctx, v, n)` applies or builds the `n`\-th Hecke operator matrix `T_n` on a modular-form space, modular form, or Brandt module.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v` is unsupported or `n < 1`.

**Equivalents** Magma V2.30 [`HeckeOperator`](#val-heckeoperator).

### <a name="val-weightdistribution"></a>`WeightDistribution`

```sml
val WeightDistribution : MagmaVal.ctx * MagmaVal.t -> MagmaVal.t
```

`WeightDistribution (ctx, v)` computes the exact Hamming weight distribution `[ <w, A_w>, ... ]` of linear code `v`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v` is not a linear code.

**Equivalents** Magma V2.30 [`WeightDistribution`](#val-weightdistribution).

---

<sub>Generated by runedoc from lib/compat/magma/magma\_sig.sml; do not edit.</sub>
