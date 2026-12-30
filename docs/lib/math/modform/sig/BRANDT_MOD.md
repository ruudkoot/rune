# signature BRANDT_MOD

[Modular Forms and Modular Symbols](../README.md) &rsaquo; Mathematics &rsaquo; **BRANDT_MOD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/math/modform/brandt\_mod\_sig.sml](../../../../../lib/math/modform/brandt_mod_sig.sml) |

## Synopsis

```sml
signature BRANDT_MOD
structure BrandtMod :> BRANDT_MOD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BrandtMod`](../str/BrandtMod.md) |  | [lib/math/modform/brandt\_mod.sml](../../../../../lib/math/modform/brandt_mod.sml) |

Pizer-Kohel Brandt modules over definite quaternion Eichler orders: ideal
classes, Brandt/Hecke matrices in weight `2` and higher even weight `k >= 4`,
Eichler trace formula, theta series, and Hecke eigenform decomposition.

**Equivalents** Magma V2.30 H146 `BrandtModule`, `HeckeOperator`,
`BrandtMatrix`, `Dimension`, `Discriminant`, `Conductor`, `Level`,
`Weight`, `GramMatrix`, `MonodromyWeights`, `EisensteinSubspace`,
`CuspidalSubspace`, `Decomposition`, `ThetaSeries`, `qExpansion`.

## Contents

[Types](#types) &middot;
[Constructors](#constructors) &middot;
[Structure and invariants](#structure-and-invariants) &middot;
[Brandt matrices, Hecke operators, traces, and theta series](#brandt-matrices-hecke-operators-traces-and-theta-series) &middot;
[Subspaces and Hecke eigenform decomposition](#subspaces-and-hecke-eigenform-decomposition)

## Interface

<pre>
signature BRANDT_MOD =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-subspace">subspace</a>
  type <a href="#type-eigen_qexp">eigen_qexp</a> = {
    <a href="#fld-eigen_qexp.fieldpoly">fieldPoly</a> : RatPoly.t,
    <a href="#fld-eigen_qexp.coeffs">coeffs</a> : RatPoly.t vector
  }
  val <a href="#val-init">init</a> : {<a href="#fld-init.disc">disc</a> : IntInf.int, <a href="#fld-init.level">level</a> : IntInf.int, <a href="#fld-init.weight">weight</a> : int} -&gt; t
  val <a href="#val-fromorder">fromOrder</a> : QuatAlg.order_q * int -&gt; t
  val <a href="#val-discriminant">discriminant</a> : t -&gt; IntInf.int
  val <a href="#val-level">level</a> : t -&gt; IntInf.int
  val <a href="#val-fulllevel">fullLevel</a> : t -&gt; IntInf.int
  val <a href="#val-weight">weight</a> : t -&gt; int
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-classnumber">classNumber</a> : t -&gt; int
  val <a href="#val-order">order</a> : t -&gt; QuatAlg.order_q
  val <a href="#val-idealclasses">idealClasses</a> : t -&gt; QuatAlg.ideal_q list
  val <a href="#val-unitweights">unitWeights</a> : t -&gt; int vector
  val <a href="#val-mass">mass</a> : t -&gt; Rational.t
  val <a href="#val-monodromypairing">monodromyPairing</a> : t -&gt; IntMat.t
  val <a href="#val-brandtmatrix">brandtMatrix</a> : t * int -&gt; IntMat.t
  val <a href="#val-brandtmatrix0">brandtMatrix0</a> : t -&gt; RatMat.t
  val <a href="#val-heckeoperator">heckeOperator</a> : t * int -&gt; RatMat.t
  val <a href="#val-eichlertrace">eichlerTrace</a> : t * int -&gt; Rational.t
  val <a href="#val-thetaseries">thetaSeries</a> : t * int * int * int -&gt; Rational.t vector
  val <a href="#val-thetaseriesmatrix">thetaSeriesMatrix</a> : t * int -&gt; Rational.t vector vector vector
  val <a href="#val-eisensteinsubspace">eisensteinSubspace</a> : t -&gt; subspace
  val <a href="#val-cuspidalsubspace">cuspidalSubspace</a> : t -&gt; subspace
  val <a href="#val-subspacedim">subspaceDim</a> : subspace -&gt; int
  val <a href="#val-subspacebasis">subspaceBasis</a> : subspace -&gt; RatMat.t
  val <a href="#val-restricthecke">restrictHecke</a> : t * subspace * int -&gt; RatMat.t
  val <a href="#val-decompose">decompose</a> : t * subspace option -&gt; subspace list
  val <a href="#val-eigenformqexpansion">eigenformQExpansion</a> : t * subspace * int -&gt; eigen_qexp
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Brandt module `M_k(D, N)` attached to a definite Eichler order of discriminant `D`, level `N`, and even weight `k >= 2`.

### <a name="type-subspace"></a>`subspace`

```sml
type subspace
```

Hecke-invariant subspace of a Brandt module represented by a row-basis matrix over `Q`.

### <a name="type-eigen_qexp"></a>`eigen_qexp`

```sml
type eigen_qexp = {
  fieldPoly : RatPoly.t,
  coeffs : RatPoly.t vector
}
```

Normalized Hecke eigenform q-expansion over its eigenvalue field `Q[y]/(fieldPoly)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigen_qexp.fieldpoly"></a>`fieldPoly` | `RatPoly.t` | Monic irreducible defining polynomial of the Hecke eigenvalue field. |
| <a name="fld-eigen_qexp.coeffs"></a>`coeffs` | `RatPoly.t vector` | Fourier coefficients `[a_1, ..., a_maxN]` modulo `fieldPoly`. |

## Constructors

### <a name="val-init"></a>`init`

```sml
val init : {disc : IntInf.int, level : IntInf.int, weight : int} -> t
```

`init {disc, level, weight}` constructs the Brandt module `M_weight(disc, level)` over a definite Eichler order.

Requires `disc > 1` squarefree with an odd number of prime factors, `level >= 1` coprime to `disc`, and `weight >= 2` even.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters.

**Equivalents** Magma V2.30 H146 `BrandtModule`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-init.disc"></a>`disc` | `IntInf.int` |  |
| <a name="fld-init.level"></a>`level` | `IntInf.int` |  |
| <a name="fld-init.weight"></a>`weight` | `int` |  |

### <a name="val-fromorder"></a>`fromOrder`

```sml
val fromOrder : QuatAlg.order_q * int -> t
```

`fromOrder (ord, weight)` constructs the Brandt module of even weight `weight >= 2` from definite Eichler order `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ord` is not a definite Eichler order or `weight < 2` is odd.

**Equivalents** Magma V2.30 H146 `BrandtModule`.

## Structure and invariants

### <a name="val-discriminant"></a>`discriminant`

```sml
val discriminant : t -> IntInf.int
```

`discriminant bm` returns the ramified quaternion discriminant `D`.

**Equivalents** Magma V2.30 H146 `Discriminant`.

### <a name="val-level"></a>`level`

```sml
val level : t -> IntInf.int
```

`level bm` returns the auxiliary Eichler level `N` coprime to `D`.

**Equivalents** Magma V2.30 H146 `Conductor`.

### <a name="val-fulllevel"></a>`fullLevel`

```sml
val fullLevel : t -> IntInf.int
```

`fullLevel bm` returns the full modular level `D * N`.

**Equivalents** Magma V2.30 H146 `Level`.

### <a name="val-weight"></a>`weight`

```sml
val weight : t -> int
```

`weight bm` returns the even modular weight `k >= 2`.

**Equivalents** Magma V2.30 H146 `Weight`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension bm` returns the exact `Q`\-dimension of the Brandt module `bm`.

**Equivalents** Magma V2.30 H146 `Dimension`.

### <a name="val-classnumber"></a>`classNumber`

```sml
val classNumber : t -> int
```

`classNumber bm` returns the left ideal class number `h(O_{D,N})` of the underlying Eichler order.

### <a name="val-order"></a>`order`

```sml
val order : t -> QuatAlg.order_q
```

`order bm` returns the definite Eichler order `O_{D,N}` backing `bm`.

### <a name="val-idealclasses"></a>`idealClasses`

```sml
val idealClasses : t -> QuatAlg.ideal_q list
```

`idealClasses bm` returns the complete list `[I_1, ..., I_h]` of left `O_{D,N}`\-ideal class representatives.

### <a name="val-unitweights"></a>`unitWeights`

```sml
val unitWeights : t -> int vector
```

`unitWeights bm` returns `[w_1, ..., w_h]` where `w_j = |O_R(I_j)^* / {+/- 1}|`.

**Equivalents** Magma V2.30 H146 `MonodromyWeights`.

### <a name="val-mass"></a>`mass`

```sml
val mass : t -> Rational.t
```

`mass bm` returns the Eichler mass `sum_j 1 / |O_R(I_j)^*| = (1/24) * Phi(D) * Psi(N)`.

### <a name="val-monodromypairing"></a>`monodromyPairing`

```sml
val monodromyPairing : t -> IntMat.t
```

`monodromyPairing bm` returns the diagonal pairing matrix `diag(w_1, ..., w_h)` for weight `2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `weight bm <> 2`.

**Equivalents** Magma V2.30 H146 `GramMatrix`.

## Brandt matrices, Hecke operators, traces, and theta series

### <a name="val-brandtmatrix"></a>`brandtMatrix`

```sml
val brandtMatrix : t * int -> IntMat.t
```

`brandtMatrix (bm, m)` returns the exact integer weight-2 Brandt matrix `B(m)` for `m >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `weight bm <> 2` or `m < 1`.

**Equivalents** Magma V2.30 H146 `BrandtMatrix`.

### <a name="val-brandtmatrix0"></a>`brandtMatrix0`

```sml
val brandtMatrix0 : t -> RatMat.t
```

`brandtMatrix0 bm` returns the constant-term matrix `B(0)` with entries `B(0)_{i,j} = 1 / |O_R(I_j)^*|`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `weight bm <> 2`.

### <a name="val-heckeoperator"></a>`heckeOperator`

```sml
val heckeOperator : t * int -> RatMat.t
```

`heckeOperator (bm, m)` returns the exact rational Hecke/Brandt matrix `B_k(m)` for `m >= 1` and any even `k >= 2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 1`.

**Equivalents** Magma V2.30 H146 `HeckeOperator`.

### <a name="val-eichlertrace"></a>`eichlerTrace`

```sml
val eichlerTrace : t * int -> Rational.t
```

`eichlerTrace (bm, m)` evaluates Eichler's trace formula for `tr(B_2(m))` with squarefree `N` and `gcd(m, D*N) = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `weight bm <> 2`, `m < 1`, `N` is not squarefree, or `gcd(m, D*N) <> 1`.

### <a name="val-thetaseries"></a>`thetaSeries`

```sml
val thetaSeries : t * int * int * int -> Rational.t vector
```

`thetaSeries (bm, i, j, prec)` returns `[B(0)_{i,j}, B(1)_{i,j}, ..., B(prec)_{i,j}]` for weight `2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `weight bm <> 2`, `prec < 0`, or indices are out of range.

**Equivalents** Magma V2.30 H146 `ThetaSeries`.

### <a name="val-thetaseriesmatrix"></a>`thetaSeriesMatrix`

```sml
val thetaSeriesMatrix : t * int -> Rational.t vector vector vector
```

`thetaSeriesMatrix (bm, prec)` computes all `h`\-by-`h` theta series `theta_{i,j}(q)` up to `q^prec` in weight `2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `weight bm <> 2` or `prec < 0`.

## Subspaces and Hecke eigenform decomposition

### <a name="val-eisensteinsubspace"></a>`eisensteinSubspace`

```sml
val eisensteinSubspace : t -> subspace
```

`eisensteinSubspace bm` returns the 1-dimensional Eisenstein subspace for weight `2` (or zero subspace for `k >= 4`).

**Equivalents** Magma V2.30 H146 `EisensteinSubspace`.

### <a name="val-cuspidalsubspace"></a>`cuspidalSubspace`

```sml
val cuspidalSubspace : t -> subspace
```

`cuspidalSubspace bm` returns the degree-0 cuspidal subspace for weight `2` (or the full module for `k >= 4`).

**Equivalents** Magma V2.30 H146 `CuspidalSubspace`.

### <a name="val-subspacedim"></a>`subspaceDim`

```sml
val subspaceDim : subspace -> int
```

`subspaceDim sub` returns the `Q`\-dimension of subspace `sub`.

### <a name="val-subspacebasis"></a>`subspaceBasis`

```sml
val subspaceBasis : subspace -> RatMat.t
```

`subspaceBasis sub` returns the row-basis matrix of subspace `sub` inside `bm`.

### <a name="val-restricthecke"></a>`restrictHecke`

```sml
val restrictHecke : t * subspace * int -> RatMat.t
```

`restrictHecke (bm, sub, m)` returns the matrix of `B_k(m)` restricted to Hecke-invariant subspace `sub`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `m < 1` or `sub` is not invariant.

### <a name="val-decompose"></a>`decompose`

```sml
val decompose : t * subspace option -> subspace list
```

`decompose (bm, subOpt)` decomposes `bm` (or `subOpt`) into Hecke-irreducible eigenspaces.

**Equivalents** Magma V2.30 H146 `Decomposition`.

### <a name="val-eigenformqexpansion"></a>`eigenformQExpansion`

```sml
val eigenformQExpansion : t * subspace * int -> eigen_qexp
```

`eigenformQExpansion (bm, sub, maxN)` extracts `[a_1, ..., a_maxN]` from Hecke-irreducible cuspidal subspace `sub`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is zero, not Hecke-irreducible, or `maxN < 0`.

**Equivalents** Magma V2.30 H146 `qExpansion`.

---

<sub>Generated by runedoc from lib/math/modform/brandt\_mod\_sig.sml; do not edit.</sub>
