# signature MAGMA_MOD_BRDT

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_BRDT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_modform\_sig.sml](../../../../../lib/compat/magma/arith/magma_modform_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_BRDT
structure MagmaModBrdt :> MAGMA_MOD_BRDT where type brandt = BrandtMod.t and type subspace = BrandtMod.subspace
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModBrdt`](../str/MagmaModBrdt.md) | Magma V2.30 typed Brandt Modules compatibility facade (`H146`). | [lib/compat/magma/arith/magma\_modform.sml](../../../../../lib/compat/magma/arith/magma_modform.sml) |

Magma V2.30 Brandt Modules compatibility facade (`H146`).

**Equivalents** Magma V2.30 `H146` ([`BrandtModule`](#val-brandtmodule), [`HeckeOperator`](#val-heckeoperator),
[`BrandtMatrix`](#val-brandtmatrix), [`Dimension`](#val-dimension), [`Discriminant`](#val-discriminant), [`Conductor`](#val-conductor), [`Level`](#val-level),
[`Weight`](#val-weight), [`GramMatrix`](#val-grammatrix), [`MonodromyWeights`](#val-monodromyweights), [`EisensteinSubspace`](#val-eisensteinsubspace),
[`CuspidalSubspace`](#val-cuspidalsubspace), [`Decomposition`](#val-decomposition), [`ThetaSeries`](#val-thetaseries), [`qExpansion`](#val-qexpansion)).

## Interface

<pre>
signature MAGMA_MOD_BRDT =
sig
  type <a href="#type-brandt">brandt</a>
  type <a href="#type-subspace">subspace</a>
  type <a href="#type-eigen_qexp">eigen_qexp</a> = BrandtMod.eigen_qexp
  val <a href="#val-brandtmodule">BrandtModule</a> : {<a href="#fld-brandtmodule.disc">disc</a> : IntInf.int, <a href="#fld-brandtmodule.level">level</a> : IntInf.int, <a href="#fld-brandtmodule.weight">weight</a> : int} -&gt; brandt
  val <a href="#val-brandtmodulefromorder">BrandtModuleFromOrder</a> : QuatAlg.order_q * int -&gt; brandt
  val <a href="#val-discriminant">Discriminant</a> : brandt -&gt; IntInf.int
  val <a href="#val-conductor">Conductor</a> : brandt -&gt; IntInf.int
  val <a href="#val-level">Level</a> : brandt -&gt; IntInf.int
  val <a href="#val-weight">Weight</a> : brandt -&gt; int
  val <a href="#val-dimension">Dimension</a> : brandt -&gt; int
  val <a href="#val-classnumber">ClassNumber</a> : brandt -&gt; int
  val <a href="#val-quaternionorder">QuaternionOrder</a> : brandt -&gt; QuatAlg.order_q
  val <a href="#val-idealclasses">IdealClasses</a> : brandt -&gt; QuatAlg.ideal_q list
  val <a href="#val-monodromyweights">MonodromyWeights</a> : brandt -&gt; int vector
  val <a href="#val-mass">Mass</a> : brandt -&gt; Rational.t
  val <a href="#val-grammatrix">GramMatrix</a> : brandt -&gt; IntMat.t
  val <a href="#val-brandtmatrix">BrandtMatrix</a> : brandt * int -&gt; IntMat.t
  val <a href="#val-brandtmatrixzero">BrandtMatrixZero</a> : brandt -&gt; RatMat.t
  val <a href="#val-heckeoperator">HeckeOperator</a> : brandt * int -&gt; RatMat.t
  val <a href="#val-eichlertrace">EichlerTrace</a> : brandt * int -&gt; Rational.t
  val <a href="#val-thetaseries">ThetaSeries</a> : brandt * int * int * int -&gt; Rational.t vector
  val <a href="#val-thetaseriesmatrix">ThetaSeriesMatrix</a> : brandt * int -&gt; Rational.t vector vector vector
  val <a href="#val-eisensteinsubspace">EisensteinSubspace</a> : brandt -&gt; subspace
  val <a href="#val-cuspidalsubspace">CuspidalSubspace</a> : brandt -&gt; subspace
  val <a href="#val-subspacedimension">SubspaceDimension</a> : subspace -&gt; int
  val <a href="#val-subspacebasis">SubspaceBasis</a> : subspace -&gt; RatMat.t
  val <a href="#val-restrictheckeoperator">RestrictHeckeOperator</a> : brandt * subspace * int -&gt; RatMat.t
  val <a href="#val-decomposition">Decomposition</a> : brandt * subspace option -&gt; subspace list
  val <a href="#val-qexpansion">qExpansion</a> : brandt * subspace * int -&gt; eigen_qexp
end
</pre>

### <a name="type-brandt"></a>`brandt`

```sml
type brandt
```

Brandt module handle ([`BrandtMod.t`](../../../math/modform/sig/BRANDT_MOD.md#type-t), refined via `where type`).

### <a name="type-subspace"></a>`subspace`

```sml
type subspace
```

Hecke-invariant subspace of a Brandt module ([`BrandtMod.subspace`](../../../math/modform/sig/BRANDT_MOD.md#type-subspace), refined via `where type`).

### <a name="type-eigen_qexp"></a>`eigen_qexp`

```sml
type eigen_qexp = BrandtMod.eigen_qexp
```

Normalized Hecke eigenform q-expansion ([`BrandtMod.eigen_qexp`](../../../math/modform/sig/BRANDT_MOD.md#type-eigen_qexp)).

### <a name="val-brandtmodule"></a>`BrandtModule`

```sml
val BrandtModule : {disc : IntInf.int, level : IntInf.int, weight : int} -> brandt
```

`BrandtModule spec` constructs the Brandt module `M_weight(disc, level)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-brandtmodule.disc"></a>`disc` | `IntInf.int` |  |
| <a name="fld-brandtmodule.level"></a>`level` | `IntInf.int` |  |
| <a name="fld-brandtmodule.weight"></a>`weight` | `int` |  |

### <a name="val-brandtmodulefromorder"></a>`BrandtModuleFromOrder`

```sml
val BrandtModuleFromOrder : QuatAlg.order_q * int -> brandt
```

`BrandtModuleFromOrder (ord, weight)` builds a Brandt module from definite Eichler order `ord`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : brandt -> IntInf.int
```

`Discriminant bm` returns the ramified quaternion discriminant `D`.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : brandt -> IntInf.int
```

`Conductor bm` returns the auxiliary Eichler level `N`.

### <a name="val-level"></a>`Level`

```sml
val Level : brandt -> IntInf.int
```

`Level bm` returns the full modular level `D * N`.

### <a name="val-weight"></a>`Weight`

```sml
val Weight : brandt -> int
```

`Weight bm` returns the even modular weight `k >= 2`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : brandt -> int
```

`Dimension bm` returns the `Q`\-dimension of `bm`.

### <a name="val-classnumber"></a>`ClassNumber`

```sml
val ClassNumber : brandt -> int
```

`ClassNumber bm` returns the left ideal class number `h(O_{D,N})`.

### <a name="val-quaternionorder"></a>`QuaternionOrder`

```sml
val QuaternionOrder : brandt -> QuatAlg.order_q
```

`QuaternionOrder bm` returns the definite Eichler order backing `bm`.

### <a name="val-idealclasses"></a>`IdealClasses`

```sml
val IdealClasses : brandt -> QuatAlg.ideal_q list
```

`IdealClasses bm` returns left ideal class representatives `[I_1, ..., I_h]`.

### <a name="val-monodromyweights"></a>`MonodromyWeights`

```sml
val MonodromyWeights : brandt -> int vector
```

`MonodromyWeights bm` returns `[w_1, ..., w_h]` with `w_j = |O_R(I_j)^* / {+/- 1}|`.

### <a name="val-mass"></a>`Mass`

```sml
val Mass : brandt -> Rational.t
```

`Mass bm` returns the Eichler mass `sum_j 1 / |O_R(I_j)^*|`.

### <a name="val-grammatrix"></a>`GramMatrix`

```sml
val GramMatrix : brandt -> IntMat.t
```

`GramMatrix bm` returns the diagonal monodromy pairing matrix `diag(w_1, ..., w_h)`.

### <a name="val-brandtmatrix"></a>`BrandtMatrix`

```sml
val BrandtMatrix : brandt * int -> IntMat.t
```

`BrandtMatrix (bm, m)` returns the exact integer weight-2 Brandt matrix `B(m)`.

### <a name="val-brandtmatrixzero"></a>`BrandtMatrixZero`

```sml
val BrandtMatrixZero : brandt -> RatMat.t
```

`BrandtMatrixZero bm` returns the constant-term matrix `B(0)`.

### <a name="val-heckeoperator"></a>`HeckeOperator`

```sml
val HeckeOperator : brandt * int -> RatMat.t
```

`HeckeOperator (bm, m)` returns the rational Hecke/Brandt matrix `B_k(m)`.

### <a name="val-eichlertrace"></a>`EichlerTrace`

```sml
val EichlerTrace : brandt * int -> Rational.t
```

`EichlerTrace (bm, m)` evaluates Eichler's trace formula for `tr(B_2(m))`.

### <a name="val-thetaseries"></a>`ThetaSeries`

```sml
val ThetaSeries : brandt * int * int * int -> Rational.t vector
```

`ThetaSeries (bm, i, j, prec)` returns `[B(0)_{i,j}, ..., B(prec)_{i,j}]`.

### <a name="val-thetaseriesmatrix"></a>`ThetaSeriesMatrix`

```sml
val ThetaSeriesMatrix : brandt * int -> Rational.t vector vector vector
```

`ThetaSeriesMatrix (bm, prec)` computes all `h x h` theta series up to `q^prec`.

### <a name="val-eisensteinsubspace"></a>`EisensteinSubspace`

```sml
val EisensteinSubspace : brandt -> subspace
```

`EisensteinSubspace bm` returns the Eisenstein subspace of `bm`.

### <a name="val-cuspidalsubspace"></a>`CuspidalSubspace`

```sml
val CuspidalSubspace : brandt -> subspace
```

`CuspidalSubspace bm` returns the cuspidal subspace of `bm`.

### <a name="val-subspacedimension"></a>`SubspaceDimension`

```sml
val SubspaceDimension : subspace -> int
```

`SubspaceDimension sub` returns the `Q`\-dimension of `sub`.

### <a name="val-subspacebasis"></a>`SubspaceBasis`

```sml
val SubspaceBasis : subspace -> RatMat.t
```

`SubspaceBasis sub` returns the row-basis matrix of `sub`.

### <a name="val-restrictheckeoperator"></a>`RestrictHeckeOperator`

```sml
val RestrictHeckeOperator : brandt * subspace * int -> RatMat.t
```

`RestrictHeckeOperator (bm, sub, m)` restricts `B_k(m)` to invariant subspace `sub`.

### <a name="val-decomposition"></a>`Decomposition`

```sml
val Decomposition : brandt * subspace option -> subspace list
```

`Decomposition (bm, subOpt)` decomposes `bm` (or `subOpt`) into Hecke-irreducible eigenspaces.

### <a name="val-qexpansion"></a>`qExpansion`

```sml
val qExpansion : brandt * subspace * int -> eigen_qexp
```

`qExpansion (bm, sub, maxN)` extracts `[a_1, ..., a_maxN]` from eigenspace `sub`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_modform\_sig.sml; do not edit.</sub>
