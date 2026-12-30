# signature MAGMA_ROOT_SYS

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ROOT_SYS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_root\_sys\_sig.sml](../../../../../lib/compat/magma/lie/magma_root_sys_sig.sml) |

## Synopsis

```sml
signature MAGMA_ROOT_SYS
structure MagmaRootSys :> MAGMA_ROOT_SYS where type root_sys = RootSys.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRootSys`](../str/MagmaRootSys.md) | Typed Magma V2.30 root system compatibility facade (`H106`: [`MagmaRootSys`](../str/MagmaRootSys.md)), dispatching directly to `RootSys`. | [lib/compat/magma/lie/magma\_root\_sys.sml](../../../../../lib/compat/magma/lie/magma_root_sys.sml) |

Typed Magma V2.30 root system compatibility facade (`H106`: [`MagmaRootSys`](../str/MagmaRootSys.md)),
wrapping [`ROOT_SYS`](../../../math/lie/sig/ROOT_SYS.md) over `Q`, real cyclotomic subfields, and [`AlgClosure`](../../../math/algebra/str/AlgClosure.md).

**Equivalents** Magma V2.30 `H106` (`Root Systems`), [`RootSystem`](#val-rootsystem), [`Rank`](#val-rank),
[`Dimension`](#val-dimension), [`SimpleRoots`](#val-simpleroots), [`SimpleCoroots`](#val-simplecoroots), [`PositiveRoots`](#val-positiveroots),
[`NegativeRoots`](#val-negativeroots), [`Roots`](#val-roots), [`Coroots`](#val-coroots), [`NumPosRoots`](#val-numposroots), [`RootPosition`](#val-rootposition),
[`RootHeight`](#val-rootheight), [`HighestRoot`](#val-highestroot), [`ExtraspecialPairs`](#val-extraspecialpairs), [`LieConstant_N`](#val-lieconstant_n),
[`CoxeterForm`](#val-coxeterform), [`SimpleReflectionMatrices`](#val-simplereflectionmatrices), [`SimpleReflectionPermutations`](#val-simplereflectionpermutations),
[`DominantWeight`](#val-dominantweight), [`WeightOrbit`](#val-weightorbit), [`Dual`](#val-dual).

## Contents

[Types](#types) &middot;
[Construction and root/coroot access](#construction-and-rootcoroot-access) &middot;
[Reflections, dominance reduction, orbits, and duality](#reflections-dominance-reduction-orbits-and-duality)

## Interface

<pre>
signature MAGMA_ROOT_SYS =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxliedim">maxLieDim</a> : int,
    <a href="#fld-budget.maxroots">maxRoots</a> : int,
    <a href="#fld-budget.maxweylorder">maxWeylOrder</a> : int,
    <a href="#fld-budget.maxpbwdegree">maxPbwDegree</a> : int,
    <a href="#fld-budget.maxweightdim">maxWeightDim</a> : int,
    <a href="#fld-budget.maxkllength">maxKlLength</a> : int,
    <a href="#fld-budget.maxkmheight">maxKmHeight</a> : int
  }
  type <a href="#type-cyc_val">cyc_val</a> = {
    <a href="#fld-cyc_val.conductor">conductor</a> : int,
    <a href="#fld-cyc_val.coeffs">coeffs</a> : Rational.t vector
  }
  type <a href="#type-root_sys">root_sys</a>
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-rootsystem">RootSystem</a> : budget -&gt; string -&gt; root_sys
  val <a href="#val-rootsystemfromcartanmatrix">RootSystemFromCartanMatrix</a> : budget -&gt; IntMat.t -&gt; root_sys
  val <a href="#val-rootsystemfrommatrices">RootSystemFromMatrices</a> : budget -&gt; RatMat.t * RatMat.t -&gt; root_sys
  val <a href="#val-rank">Rank</a> : root_sys -&gt; int
  val <a href="#val-dimension">Dimension</a> : root_sys -&gt; int
  val <a href="#val-numposroots">NumPosRoots</a> : root_sys -&gt; int
  val <a href="#val-cartanmatrix">CartanMatrix</a> : root_sys -&gt; IntMat.t
  val <a href="#val-coxetermatrix">CoxeterMatrix</a> : root_sys -&gt; IntMat.t
  val <a href="#val-iscrystallographic">IsCrystallographic</a> : root_sys -&gt; bool
  val <a href="#val-isirreducible">IsIrreducible</a> : root_sys -&gt; bool
  val <a href="#val-simpleroots">SimpleRoots</a> : root_sys -&gt; RatMat.t
  val <a href="#val-simplecoroots">SimpleCoroots</a> : root_sys -&gt; RatMat.t
  val <a href="#val-simplerootscyc">SimpleRootsCyc</a> : root_sys -&gt; cyc_val MatCtx.mat
  val <a href="#val-simplecorootscyc">SimpleCorootsCyc</a> : root_sys -&gt; cyc_val MatCtx.mat
  val <a href="#val-roots">Roots</a> : root_sys -&gt; Rational.t vector vector
  val <a href="#val-coroots">Coroots</a> : root_sys -&gt; Rational.t vector vector
  val <a href="#val-positiveroots">PositiveRoots</a> : root_sys -&gt; Rational.t vector vector
  val <a href="#val-negativeroots">NegativeRoots</a> : root_sys -&gt; Rational.t vector vector
  val <a href="#val-rootposition">RootPosition</a> : root_sys * Rational.t vector -&gt; int option
  val <a href="#val-rootheight">RootHeight</a> : root_sys * int -&gt; IntInf.int
  val <a href="#val-highestroot">HighestRoot</a> : root_sys -&gt; int
  val <a href="#val-extraspecialpairs">ExtraspecialPairs</a> : root_sys -&gt; (int * int) vector
  val <a href="#val-lieconstant_n">LieConstant_N</a> : root_sys * int * int -&gt; IntInf.int
  val <a href="#val-coxeterform">CoxeterForm</a> : root_sys -&gt; RatMat.t
  val <a href="#val-simplereflectionmatrices">SimpleReflectionMatrices</a> : root_sys -&gt; RatMat.t vector
  val <a href="#val-simplereflectionpermutations">SimpleReflectionPermutations</a> : root_sys -&gt; Perm.t vector
  val <a href="#val-dominantweight">DominantWeight</a> : root_sys * Rational.t vector -&gt; Rational.t vector * int vector
  val <a href="#val-weightorbit">WeightOrbit</a> :
      budget -&gt; root_sys * Rational.t vector
      -&gt; (Rational.t vector list, Rational.t vector list) MathError.decision
  val <a href="#val-dual">Dual</a> : root_sys -&gt; root_sys
  val <a href="#val-directsum">DirectSum</a> : root_sys * root_sys -&gt; root_sys
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxLieDim : int,
  maxRoots : int,
  maxWeylOrder : int,
  maxPbwDegree : int,
  maxWeightDim : int,
  maxKlLength : int,
  maxKmHeight : int
}
```

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../../../math/lie/sig/LIE_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxliedim"></a>`maxLieDim` | `int` |  |
| <a name="fld-budget.maxroots"></a>`maxRoots` | `int` |  |
| <a name="fld-budget.maxweylorder"></a>`maxWeylOrder` | `int` |  |
| <a name="fld-budget.maxpbwdegree"></a>`maxPbwDegree` | `int` |  |
| <a name="fld-budget.maxweightdim"></a>`maxWeightDim` | `int` |  |
| <a name="fld-budget.maxkllength"></a>`maxKlLength` | `int` |  |
| <a name="fld-budget.maxkmheight"></a>`maxKmHeight` | `int` |  |

### <a name="type-cyc_val"></a>`cyc_val`

```sml
type cyc_val = {
  conductor : int,
  coeffs : Rational.t vector
}
```

Exact cyclotomic value matching [`ROOT_SYS.cyc_val`](../../../math/lie/sig/ROOT_SYS.md#type-cyc_val).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cyc_val.conductor"></a>`conductor` | `int` |  |
| <a name="fld-cyc_val.coeffs"></a>`coeffs` | `Rational.t vector` |  |

### <a name="type-root_sys"></a>`root_sys`

```sml
type root_sys
```

Root system handle ([`ROOT_SYS.t`](../../../math/lie/sig/ROOT_SYS.md#type-t), refined via `where type`).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Construction and root/coroot access

### <a name="val-rootsystem"></a>`RootSystem`

```sml
val RootSystem : budget -> string -> root_sys
```

`RootSystem bdg name` constructs the finite root system named by `name`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 [`RootSystem`](#val-rootsystem).

### <a name="val-rootsystemfromcartanmatrix"></a>`RootSystemFromCartanMatrix`

```sml
val RootSystemFromCartanMatrix : budget -> IntMat.t -> root_sys
```

`RootSystemFromCartanMatrix bdg mat` constructs the crystallographic root system for finite Cartan matrix `mat`.

### <a name="val-rootsystemfrommatrices"></a>`RootSystemFromMatrices`

```sml
val RootSystemFromMatrices : budget -> RatMat.t * RatMat.t -> root_sys
```

`RootSystemFromMatrices bdg (simpleRoots, simpleCoroots)` constructs a rational root system from simple root/coroot matrices.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : root_sys -> int
```

`Rank rs` returns the semisimple rank of `rs`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : root_sys -> int
```

`Dimension rs` returns the ambient space dimension of `rs`.

### <a name="val-numposroots"></a>`NumPosRoots`

```sml
val NumPosRoots : root_sys -> int
```

`NumPosRoots rs` returns the number `N` of positive roots of `rs`.

### <a name="val-cartanmatrix"></a>`CartanMatrix`

```sml
val CartanMatrix : root_sys -> IntMat.t
```

`CartanMatrix rs` returns the integral Cartan matrix of crystallographic `rs`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `rs` is non-crystallographic.

### <a name="val-coxetermatrix"></a>`CoxeterMatrix`

```sml
val CoxeterMatrix : root_sys -> IntMat.t
```

`CoxeterMatrix rs` returns the Coxeter matrix of `rs`.

### <a name="val-iscrystallographic"></a>`IsCrystallographic`

```sml
val IsCrystallographic : root_sys -> bool
```

`IsCrystallographic rs` tests whether `rs` is crystallographic.

### <a name="val-isirreducible"></a>`IsIrreducible`

```sml
val IsIrreducible : root_sys -> bool
```

`IsIrreducible rs` tests whether `rs` is irreducible.

### <a name="val-simpleroots"></a>`SimpleRoots`

```sml
val SimpleRoots : root_sys -> RatMat.t
```

`SimpleRoots rs` returns the rational simple roots matrix of `rs`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `rs` is non-crystallographic.

### <a name="val-simplecoroots"></a>`SimpleCoroots`

```sml
val SimpleCoroots : root_sys -> RatMat.t
```

`SimpleCoroots rs` returns the rational simple coroots matrix of `rs`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `rs` is non-crystallographic.

### <a name="val-simplerootscyc"></a>`SimpleRootsCyc`

```sml
val SimpleRootsCyc : root_sys -> cyc_val MatCtx.mat
```

`SimpleRootsCyc rs` returns the exact cyclotomic simple roots matrix (supporting `H_3`, `H_4`, `I_2(m)`).

### <a name="val-simplecorootscyc"></a>`SimpleCorootsCyc`

```sml
val SimpleCorootsCyc : root_sys -> cyc_val MatCtx.mat
```

`SimpleCorootsCyc rs` returns the exact cyclotomic simple coroots matrix.

### <a name="val-roots"></a>`Roots`

```sml
val Roots : root_sys -> Rational.t vector vector
```

`Roots rs` returns all `2*N` rational roots of `rs`.

### <a name="val-coroots"></a>`Coroots`

```sml
val Coroots : root_sys -> Rational.t vector vector
```

`Coroots rs` returns all `2*N` rational coroots of `rs`.

### <a name="val-positiveroots"></a>`PositiveRoots`

```sml
val PositiveRoots : root_sys -> Rational.t vector vector
```

`PositiveRoots rs` returns the `N` positive rational roots of `rs`.

### <a name="val-negativeroots"></a>`NegativeRoots`

```sml
val NegativeRoots : root_sys -> Rational.t vector vector
```

`NegativeRoots rs` returns the `N` negative rational roots of `rs`.

### <a name="val-rootposition"></a>`RootPosition`

```sml
val RootPosition : root_sys * Rational.t vector -> int option
```

`RootPosition (rs, v)` returns `SOME idx` if `v` is a root of `rs`, else `NONE`.

### <a name="val-rootheight"></a>`RootHeight`

```sml
val RootHeight : root_sys * int -> IntInf.int
```

`RootHeight (rs, idx)` returns the integer height of 0-based root `idx`.

### <a name="val-highestroot"></a>`HighestRoot`

```sml
val HighestRoot : root_sys -> int
```

`HighestRoot rs` returns the 0-based index of the highest root for irreducible crystallographic `rs`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if undefined.

### <a name="val-extraspecialpairs"></a>`ExtraspecialPairs`

```sml
val ExtraspecialPairs : root_sys -> (int * int) vector
```

`ExtraspecialPairs rs` returns canonical extraspecial root index pairs of `rs`.

### <a name="val-lieconstant_n"></a>`LieConstant_N`

```sml
val LieConstant_N : root_sys * int * int -> IntInf.int
```

`LieConstant_N (rs, i, j)` returns the Chevalley structure constant `N_{alpha_i, alpha_j}`.

### <a name="val-coxeterform"></a>`CoxeterForm`

```sml
val CoxeterForm : root_sys -> RatMat.t
```

`CoxeterForm rs` returns a Weyl-invariant symmetric Gram matrix on root space.

## Reflections, dominance reduction, orbits, and duality

### <a name="val-simplereflectionmatrices"></a>`SimpleReflectionMatrices`

```sml
val SimpleReflectionMatrices : root_sys -> RatMat.t vector
```

`SimpleReflectionMatrices rs` returns rational simple reflection matrices `[s_1, ..., s_r]`.

### <a name="val-simplereflectionpermutations"></a>`SimpleReflectionPermutations`

```sml
val SimpleReflectionPermutations : root_sys -> Perm.t vector
```

`SimpleReflectionPermutations rs` returns right-action simple reflection permutations on `{1, ..., 2*N}`.

### <a name="val-dominantweight"></a>`DominantWeight`

```sml
val DominantWeight : root_sys * Rational.t vector -> Rational.t vector * int vector
```

`DominantWeight (rs, w)` returns `(dominant, word)` for fundamental-weight vector `w`.

### <a name="val-weightorbit"></a>`WeightOrbit`

```sml
val WeightOrbit :
    budget -> root_sys * Rational.t vector
    -> (Rational.t vector list, Rational.t vector list) MathError.decision
```

`WeightOrbit bdg (rs, w)` computes the Weyl-group orbit of fundamental-weight vector `w`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : root_sys -> root_sys
```

`Dual rs` returns the dual root system of `rs`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : root_sys * root_sys -> root_sys
```

`DirectSum (rs1, rs2)` forms the orthogonal direct sum `rs1 (+) rs2`.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_root\_sys\_sig.sml; do not edit.</sub>
