# signature MOD_AB_VAR

[Modular Forms and Modular Symbols](../README.md) &rsaquo; Mathematics &rsaquo; **MOD_AB_VAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/math/modform/mod\_ab\_var\_sig.sml](../../../../../lib/math/modform/mod_ab_var_sig.sml) |

## Synopsis

```sml
signature MOD_AB_VAR
structure ModAbVar :> MOD_AB_VAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ModAbVar`](../str/ModAbVar.md) |  | [lib/math/modform/mod\_ab\_var.sml](../../../../../lib/math/modform/mod_ab_var.sml) |

William Stein's modular abelian varieties `J_0(N)`, `J_1(N)`, and `A_f`
backed by [`ModSym`](../str/ModSym.md) homology lattices: isogeny decomposition, Hecke and
Atkin-Lehner operators, endomorphisms, torsion bounds, component groups,
modular degree, and L-series.

**Equivalents** Magma V2.30 H148 `JZero`, `JOne`, `ModularAbelianVariety`,
`Dimension`, `Level`, `Decomposition`, `HeckeOperator`,
`AtkinLehnerOperator`, `EndomorphismAlgebra`, `TorsionMultiple`,
`TorsionLowerBound`, `ComponentGroupOrder`, `TamagawaNumber`,
`ModularDegree`, [`LSeries`](../../realinf/str/LSeries.md).

## Contents

[Types](#types) &middot;
[Constructors](#constructors) &middot;
[Basic invariants, homology, and operators](#basic-invariants-homology-and-operators) &middot;
[Torsion, component groups, Tamagawa numbers, modular degree, and L-series](#torsion-component-groups-tamagawa-numbers-modular-degree-and-l-series)

## Interface

<pre>
signature MOD_AB_VAR =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-isogeny_factor">isogeny_factor</a> = {
    <a href="#fld-isogeny_factor.variety">variety</a> : t,
    <a href="#fld-isogeny_factor.multiplicity">multiplicity</a> : int,
    <a href="#fld-isogeny_factor.newlevel">newLevel</a> : int
  }
  type <a href="#type-l_series_data">l_series_data</a> = {
    <a href="#fld-l_series_data.conductor">conductor</a> : IntInf.int,
    <a href="#fld-l_series_data.degree">degree</a> : int,
    <a href="#fld-l_series_data.rootnumber">rootNumber</a> : int option,
    <a href="#fld-l_series_data.spec">spec</a> : LSeries.spec
  }
  val <a href="#val-jzero">jZero</a> : int -&gt; t
  val <a href="#val-jone">jOne</a> : int -&gt; t
  val <a href="#val-fromnewform">fromNewform</a> : ModSym.space * ModSym.subspace -&gt; t
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-level">level</a> : t -&gt; int
  val <a href="#val-issimple">isSimple</a> : t -&gt; bool
  val <a href="#val-integralhomology">integralHomology</a> : t -&gt; IntMat.t
  val <a href="#val-isogenydecomposition">isogenyDecomposition</a> : t -&gt; isogeny_factor list
  val <a href="#val-heckeoperator">heckeOperator</a> : t * int -&gt; RatMat.t
  val <a href="#val-atkinlehner">atkinLehner</a> : t * int -&gt; RatMat.t
  val <a href="#val-endomorphismalgebradim">endomorphismAlgebraDim</a> : t -&gt; int
  val <a href="#val-frobeniuscard">frobeniusCard</a> : t * int -&gt; IntInf.int
  val <a href="#val-torsionmultiple">torsionMultiple</a> : t * int -&gt; IntInf.int
  val <a href="#val-cuspidaltorsionorder">cuspidalTorsionOrder</a> : t -&gt; IntInf.int
  val <a href="#val-componentgroup">componentGroup</a> : t * IntInf.int -&gt; ModSS.component_group_data
  val <a href="#val-modulardegree">modularDegree</a> : t -&gt; IntInf.int
  val <a href="#val-lseriesdata">lSeriesData</a> : t -&gt; l_series_data
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Modular abelian variety over `Q` (`J_0(N)`, `J_1(N)`, or an optimal quotient `A_f`).

### <a name="type-isogeny_factor"></a>`isogeny_factor`

```sml
type isogeny_factor = {
  variety : t,
  multiplicity : int,
  newLevel : int
}
```

Simple factor and multiplicity `(factor, mult)` in an isogeny decomposition `A ~ prod A_i^{e_i}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isogeny_factor.variety"></a>`variety` | `t` | Simple modular abelian variety factor `A_f`. |
| <a name="fld-isogeny_factor.multiplicity"></a>`multiplicity` | `int` | Isogeny multiplicity `e_i >= 1` (e.g. from oldforms). |
| <a name="fld-isogeny_factor.newlevel"></a>`newLevel` | `int` | Exact conductor level `M \| N` of the attached newform `f`. |

### <a name="type-l_series_data"></a>`l_series_data`

```sml
type l_series_data = {
  conductor : IntInf.int,
  degree : int,
  rootNumber : int option,
  spec : LSeries.spec
}
```

L-series invariants and analytic [`LSeries.spec`](../../realinf/sig/L_SERIES.md#type-spec) attached to a modular abelian variety.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-l_series_data.conductor"></a>`conductor` | `IntInf.int` | Analytic conductor `N(A) = prod N_i^{m_i * d_i}`. |
| <a name="fld-l_series_data.degree"></a>`degree` | `int` | Motivic L-function degree `2 * dim(A)`. |
| <a name="fld-l_series_data.rootnumber"></a>`rootNumber` | `int option` | Global sign in `{~1, 1}` when determined by Atkin-Lehner. |
| <a name="fld-l_series_data.spec"></a>`spec` | `LSeries.spec` | Analytic Dokchitser `LSeries.spec` for `L(A, s)`. |

## Constructors

### <a name="val-jzero"></a>`jZero`

```sml
val jZero : int -> t
```

`jZero level` constructs the modular Jacobian `J_0(level)` backed by [`ModSym`](../str/ModSym.md) homology lattices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `level < 1`.

**Equivalents** Magma V2.30 H148 `JZero`.

### <a name="val-jone"></a>`jOne`

```sml
val jOne : int -> t
```

`jOne level` constructs the modular Jacobian `J_1(level)` over `Q` across all even Nebentypus orbits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `level < 1`.

**Equivalents** Magma V2.30 H148 `JOne`.

### <a name="val-fromnewform"></a>`fromNewform`

```sml
val fromNewform : ModSym.space * ModSym.subspace -> t
```

`fromNewform (ms, eigSub)` constructs the optimal quotient `A_f` attached to a Hecke-irreducible cuspidal eigenspace `eigSub` of `ms`.

Requires `ModSym.getWeight ms = 2` and `ModSym.getSign ms = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ms` does not have weight `2` and sign `+1` or `eigSub` is zero.

**Equivalents** Magma V2.30 H148 `ModularAbelianVariety`.

## Basic invariants, homology, and operators

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension a` returns the dimension `g = dim(a)` of modular abelian variety `a`.

**Equivalents** Magma V2.30 H148 `Dimension`.

### <a name="val-level"></a>`level`

```sml
val level : t -> int
```

`level a` returns the ambient modular level `N` of `a`.

**Equivalents** Magma V2.30 H148 `Level`.

### <a name="val-issimple"></a>`isSimple`

```sml
val isSimple : t -> bool
```

`isSimple a` returns `true` iff `a` is simple over `Q` (non-zero and indecomposable up to isogeny).

**Equivalents** Magma V2.30 H148 `IsSimple`.

### <a name="val-integralhomology"></a>`integralHomology`

```sml
val integralHomology : t -> IntMat.t
```

`integralHomology a` returns a canonical saturated integral basis of `H_1(a, Z)^+` when `a` is a `J_0`\-variety.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `a` has nontrivial Nebentypus (`J_1` non-`J_0` part).

### <a name="val-isogenydecomposition"></a>`isogenyDecomposition`

```sml
val isogenyDecomposition : t -> isogeny_factor list
```

`isogenyDecomposition a` splits `a` into simple modular abelian varieties `A_f` with multiplicities.

**Equivalents** Magma V2.30 H148 `Decomposition`.

### <a name="val-heckeoperator"></a>`heckeOperator`

```sml
val heckeOperator : t * int -> RatMat.t
```

`heckeOperator (a, m)` returns the `dim(a)`\-by-`dim(a)` rational matrix of Hecke operator `T_m` (`m >= 1`) on `a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 1`.

**Equivalents** Magma V2.30 H148 `HeckeOperator`.

### <a name="val-atkinlehner"></a>`atkinLehner`

```sml
val atkinLehner : t * int -> RatMat.t
```

`atkinLehner (a, q)` returns the Atkin-Lehner involution `W_q` on `a` for exact Hall divisor `q || level a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` if `q` is not a Hall divisor or `a` is not a `J_0`\-variety.

**Equivalents** Magma V2.30 H148 `AtkinLehnerOperator`.

### <a name="val-endomorphismalgebradim"></a>`endomorphismAlgebraDim`

```sml
val endomorphismAlgebraDim : t -> int
```

`endomorphismAlgebraDim a` returns `dim_Q End_Q^0(a) = sum m_i^2 * dim(A_{f_i})`.

**Equivalents** Magma V2.30 H148 `EndomorphismAlgebra`.

## Torsion, component groups, Tamagawa numbers, modular degree, and L-series

### <a name="val-frobeniuscard"></a>`frobeniusCard`

```sml
val frobeniusCard : t * int -> IntInf.int
```

`frobeniusCard (a, ell)` computes `#a(F_ell) = det(1 - T_ell + ell * <ell>)` at good prime `ell` not dividing `level a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ell` is not a good prime for `a`.

### <a name="val-torsionmultiple"></a>`torsionMultiple`

```sml
val torsionMultiple : t * int -> IntInf.int
```

`torsionMultiple (a, primeBound)` computes a proven upper multiple of `|a(Q)_tors|` via odd good Frobenius traces up to `primeBound`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `primeBound < 3`.

**Equivalents** Magma V2.30 H148 `TorsionMultiple`.

### <a name="val-cuspidaltorsionorder"></a>`cuspidalTorsionOrder`

```sml
val cuspidalTorsionOrder : t -> IntInf.int
```

`cuspidalTorsionOrder a` returns the exact Ogg-Mazur / rational cuspidal torsion lower bound on `|a(Q)_tors|`.

For `J_0(p)` with prime `p`, returns `numerator((p - 1) / 12)`.

**Equivalents** Magma V2.30 H148 `TorsionLowerBound`.

### <a name="val-componentgroup"></a>`componentGroup`

```sml
val componentGroup : t * IntInf.int -> ModSS.component_group_data
```

`componentGroup (a, p)` computes the geometric and `F_p`\-rational component groups and Tamagawa number `c_p` at `p || level a`.

Uses the Mestre-Oesterle / Ribet / Conrad-Stein monodromy pairing on [`ModSS`](../str/ModSS.md).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Unsupported` if `p` does not exactly divide `level a` or `a` is not a `J_0`\-variety.

**Equivalents** Magma V2.30 H148 `ComponentGroupOrder`, `TamagawaNumber`.

### <a name="val-modulardegree"></a>`modularDegree`

```sml
val modularDegree : t -> IntInf.int
```

`modularDegree a` computes the exact algebraic modular degree of optimal quotient `a` of `J_0(N)`.

Computed as the Pfaffian of the unimodular intersection pairing restricted to the saturated integral homology `H_1(a^v, Z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` if `a` is zero or not a `J_0`\-variety.

**Equivalents** Magma V2.30 H148 `ModularDegree`.

### <a name="val-lseriesdata"></a>`lSeriesData`

```sml
val lSeriesData : t -> l_series_data
```

`lSeriesData a` builds the analytic conductor, degree, root number, and Dokchitser [`LSeries.spec`](../../realinf/sig/L_SERIES.md#type-spec) of `L(a, s)`.

**Equivalents** Magma V2.30 H148 [`LSeries`](../../realinf/str/LSeries.md).

---

<sub>Generated by runedoc from lib/math/modform/mod\_ab\_var\_sig.sml; do not edit.</sub>
