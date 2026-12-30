# signature MAGMA_ALG_GEN

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_GEN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_gen\_sig.sml](../../../../../lib/compat/magma/alg/magma_alg_gen_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_GEN
structure MagmaAlgGen :> MAGMA_ALG_GEN where type 'k alg = 'k GenAlg.t and type 'k ideal = 'k GenAlg.ideal
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgGen`](../str/MagmaAlgGen.md) | Typed Magma V2.30 general algebra compatibility facade (`H88`: `AlgGen`), dispatching directly to `GenAlg` and `NcalgBudget`. | [lib/compat/magma/alg/magma\_alg\_gen.sml](../../../../../lib/compat/magma/alg/magma_alg_gen.sml) |

Typed Magma V2.30 general algebra compatibility facade (`H88`: `AlgGen`),
wrapping [`GEN_ALG`](../../../math/ncalg/sig/GEN_ALG.md) over arbitrary runtime `'k RingCtx.field_ctx`.

Exposes exact Magma V2.30 intrinsic names, tuple returns, and explicit
resource budgets with zero `compat/pari*` dependency.

**Equivalents** Magma V2.30 `H88` (`Algebras`), [`Algebra`](#val-algebra), [`Dimension`](#val-dimension),
[`Subalgebra`](#val-subalgebra), [`Ideal`](#val-ideal), [`LeftIdeal`](#val-leftideal), [`RightIdeal`](#val-rightideal), [`Quotient`](#val-quotient), [`Centre`](#val-centre),
[`Centroid`](#val-centroid), [`DerivationAlgebra`](#val-derivationalgebra), [`LeftNucleus`](#val-leftnucleus), [`MidNucleus`](#val-midnucleus),
[`RightNucleus`](#val-rightnucleus), [`Annihilator`](#val-annihilator), [`DirectSum`](#val-directsum), [`TensorProduct`](#val-tensorproduct).

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Subalgebras, ideals, quotients, and operator algebras](#subalgebras-ideals-quotients-and-operator-algebras)

## Interface

<pre>
signature MAGMA_ALG_GEN =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-budget.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-budget.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-budget.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-budget.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-budget.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-budget.maxgrouporder">maxGroupOrder</a> : int
  }
  type 'k <a href="#type-alg">alg</a>
  type 'k <a href="#type-ideal">ideal</a>
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-algebra">Algebra</a> : budget -&gt; 'k RingCtx.field_ctx * 'k vector vector vector -&gt; 'k alg
  val <a href="#val-dimension">Dimension</a> : 'k alg -&gt; int
  val <a href="#val-basis">Basis</a> : 'k alg -&gt; 'k vector vector
  val <a href="#val-isassociative">IsAssociative</a> : 'k alg -&gt; bool
  val <a href="#val-iscommutative">IsCommutative</a> : 'k alg -&gt; bool
  val <a href="#val-isunitary">IsUnitary</a> : 'k alg -&gt; bool * 'k vector option
  val <a href="#val-islie">IsLie</a> : 'k alg -&gt; bool
  val <a href="#val-isjordan">IsJordan</a> : 'k alg -&gt; bool
  val <a href="#val-representationmatrix">RepresentationMatrix</a> : 'k alg * 'k vector * string -&gt; 'k MatCtx.mat
  val <a href="#val-subalgebra">Subalgebra</a> : budget -&gt; 'k alg * 'k vector list -&gt; 'k alg * ('k vector, 'k vector) MathMap.hom
  val <a href="#val-ideal">Ideal</a> : budget -&gt; 'k alg * 'k vector list -&gt; 'k ideal
  val <a href="#val-leftideal">LeftIdeal</a> : budget -&gt; 'k alg * 'k vector list -&gt; 'k ideal
  val <a href="#val-rightideal">RightIdeal</a> : budget -&gt; 'k alg * 'k vector list -&gt; 'k ideal
  val <a href="#val-quotient">Quotient</a> : 'k alg * 'k ideal -&gt; 'k alg * ('k vector, 'k vector) MathMap.hom
  val <a href="#val-centre">Centre</a> : 'k alg -&gt; 'k alg * ('k vector, 'k vector) MathMap.hom
  val <a href="#val-centroid">Centroid</a> : 'k alg -&gt; 'k MatCtx.mat list
  val <a href="#val-derivationalgebra">DerivationAlgebra</a> : 'k alg -&gt; 'k MatCtx.mat list
  val <a href="#val-leftnucleus">LeftNucleus</a> : 'k alg -&gt; 'k VecSpace.t
  val <a href="#val-midnucleus">MidNucleus</a> : 'k alg -&gt; 'k VecSpace.t
  val <a href="#val-rightnucleus">RightNucleus</a> : 'k alg -&gt; 'k VecSpace.t
  val <a href="#val-annihilator">Annihilator</a> : 'k alg * 'k VecSpace.t -&gt; 'k VecSpace.t
  val <a href="#val-directsum">DirectSum</a> : 'k alg * 'k alg -&gt; 'k alg
  val <a href="#val-tensorproduct">TensorProduct</a> : budget -&gt; 'k alg * 'k alg -&gt; 'k alg
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit algebra resource budget matching [`NCALG_BUDGET.t`](../../../math/ncalg/sig/NCALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxalgdim"></a>`maxAlgDim` | `int` |  |
| <a name="fld-budget.maxgbdegree"></a>`maxGbDegree` | `int` |  |
| <a name="fld-budget.maxgbpolys"></a>`maxGbPolys` | `int` |  |
| <a name="fld-budget.maxgboverlaps"></a>`maxGbOverlaps` | `int` |  |
| <a name="fld-budget.maxresolutiondeg"></a>`maxResolutionDeg` | `int` |  |
| <a name="fld-budget.maxclifforddim"></a>`maxCliffordDim` | `int` |  |
| <a name="fld-budget.maxgrouporder"></a>`maxGroupOrder` | `int` |  |

### <a name="type-alg"></a>`alg`

```sml
type 'k alg
```

General algebra handle ([`GEN_ALG.t`](../../../math/ncalg/sig/GEN_ALG.md#type-t), refined via `where type`).

### <a name="type-ideal"></a>`ideal`

```sml
type 'k ideal
```

Ideal handle ([`GEN_ALG.ideal`](../../../math/ncalg/sig/GEN_ALG.md#val-ideal), refined via `where type`).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default algebra resource budget.

## Construction and inspection

### <a name="val-algebra"></a>`Algebra`

```sml
val Algebra : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k alg
```

`Algebra bdg (ctx, table)` constructs a general algebra with `e_i * e_j = table[i][j]`.

**Equivalents** Magma V2.30 [`Algebra`](#val-algebra).

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'k alg -> int
```

`Dimension a` returns the dimension of `a`.

**Equivalents** Magma V2.30 [`Dimension`](#val-dimension).

### <a name="val-basis"></a>`Basis`

```sml
val Basis : 'k alg -> 'k vector vector
```

`Basis a` returns the standard basis vectors of `a`.

### <a name="val-isassociative"></a>`IsAssociative`

```sml
val IsAssociative : 'k alg -> bool
```

`IsAssociative a` tests whether `a` is associative.

### <a name="val-iscommutative"></a>`IsCommutative`

```sml
val IsCommutative : 'k alg -> bool
```

`IsCommutative a` tests whether `a` is commutative.

### <a name="val-isunitary"></a>`IsUnitary`

```sml
val IsUnitary : 'k alg -> bool * 'k vector option
```

`IsUnitary a` returns `(true, SOME one)` if `a` has a two-sided identity, else `(false, NONE)`.

### <a name="val-islie"></a>`IsLie`

```sml
val IsLie : 'k alg -> bool
```

`IsLie a` tests whether `a` is a Lie algebra.

### <a name="val-isjordan"></a>`IsJordan`

```sml
val IsJordan : 'k alg -> bool
```

`IsJordan a` tests whether `a` is a Jordan algebra.

### <a name="val-representationmatrix"></a>`RepresentationMatrix`

```sml
val RepresentationMatrix : 'k alg * 'k vector * string -> 'k MatCtx.mat
```

`RepresentationMatrix (a, x, side)` returns left (`"Left"`) or right (`"Right"`) multiplication matrix of `x`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `side` is neither `"Left"` nor `"Right"`.

## Subalgebras, ideals, quotients, and operator algebras

### <a name="val-subalgebra"></a>`Subalgebra`

```sml
val Subalgebra : budget -> 'k alg * 'k vector list -> 'k alg * ('k vector, 'k vector) MathMap.hom
```

`Subalgebra bdg (a, gens)` returns `(subalg, inclusion)` for the subalgebra generated by `gens`.

### <a name="val-ideal"></a>`Ideal`

```sml
val Ideal : budget -> 'k alg * 'k vector list -> 'k ideal
```

`Ideal bdg (a, gens)` constructs the two-sided ideal generated by `gens`.

### <a name="val-leftideal"></a>`LeftIdeal`

```sml
val LeftIdeal : budget -> 'k alg * 'k vector list -> 'k ideal
```

`LeftIdeal bdg (a, gens)` constructs the left ideal generated by `gens`.

### <a name="val-rightideal"></a>`RightIdeal`

```sml
val RightIdeal : budget -> 'k alg * 'k vector list -> 'k ideal
```

`RightIdeal bdg (a, gens)` constructs the right ideal generated by `gens`.

### <a name="val-quotient"></a>`Quotient`

```sml
val Quotient : 'k alg * 'k ideal -> 'k alg * ('k vector, 'k vector) MathMap.hom
```

`Quotient (a, id)` returns `(quot, projection)` for `a / id`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `id` is not two-sided.

### <a name="val-centre"></a>`Centre`

```sml
val Centre : 'k alg -> 'k alg * ('k vector, 'k vector) MathMap.hom
```

`Centre a` returns `(centerAlg, inclusion)` for `Z(a)`.

### <a name="val-centroid"></a>`Centroid`

```sml
val Centroid : 'k alg -> 'k MatCtx.mat list
```

`Centroid a` returns a matrix basis of the centroid of `a`.

### <a name="val-derivationalgebra"></a>`DerivationAlgebra`

```sml
val DerivationAlgebra : 'k alg -> 'k MatCtx.mat list
```

`DerivationAlgebra a` returns a matrix basis of `Der(a)`.

### <a name="val-leftnucleus"></a>`LeftNucleus`

```sml
val LeftNucleus : 'k alg -> 'k VecSpace.t
```

`LeftNucleus a` returns the left nucleus of `a`.

### <a name="val-midnucleus"></a>`MidNucleus`

```sml
val MidNucleus : 'k alg -> 'k VecSpace.t
```

`MidNucleus a` returns the middle nucleus of `a`.

### <a name="val-rightnucleus"></a>`RightNucleus`

```sml
val RightNucleus : 'k alg -> 'k VecSpace.t
```

`RightNucleus a` returns the right nucleus of `a`.

### <a name="val-annihilator"></a>`Annihilator`

```sml
val Annihilator : 'k alg * 'k VecSpace.t -> 'k VecSpace.t
```

`Annihilator (a, sub)` returns the two-sided annihilator of subspace `sub` in `a`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : 'k alg * 'k alg -> 'k alg
```

`DirectSum (a1, a2)` constructs `a1 (+) a2`.

### <a name="val-tensorproduct"></a>`TensorProduct`

```sml
val TensorProduct : budget -> 'k alg * 'k alg -> 'k alg
```

`TensorProduct bdg (a1, a2)` constructs `a1 (x) a2`.

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_gen\_sig.sml; do not edit.</sub>
