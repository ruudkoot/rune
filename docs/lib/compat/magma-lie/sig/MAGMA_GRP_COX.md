# signature MAGMA_GRP_COX

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_COX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_grp\_cox\_sig.sml](../../../../../lib/compat/magma/lie/magma_grp_cox_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_COX
structure MagmaGrpCox :> MAGMA_GRP_COX where type grp = CoxeterGroup.t and type elt = CoxeterGroup.elt and type braid_grp = BraidGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpCox`](../str/MagmaGrpCox.md) | Typed Magma V2.30 Coxeter group compatibility facade (`H108`: [`MagmaGrpCox`](../str/MagmaGrpCox.md)), dispatching directly to [`CoxeterGroup`](#val-coxetergroup). | [lib/compat/magma/lie/magma\_grp\_cox.sml](../../../../../lib/compat/magma/lie/magma_grp_cox.sml) |

Typed Magma V2.30 Coxeter group compatibility facade (`H108`: [`MagmaGrpCox`](../str/MagmaGrpCox.md)),
wrapping [`COXETER_GROUP`](../../../math/lie/sig/COXETER_GROUP.md) across `FpCoxeter`, `PermCoxeter`, and `MatCoxeter`
realizations, Bruhat order, Kazhdan-Lusztig polynomials, and braids.

**Equivalents** Magma V2.30 `H108` (`Coxeter Groups`), [`CoxeterGroup`](#val-coxetergroup), [`Rank`](#val-rank),
[`Order`](#val-order), [`IsFinite`](#val-isfinite), [`Identity`](#val-identity), [`Generators`](#val-generators), [`Length`](#val-length), [`LongestElement`](#val-longestelement),
[`ReducedWord`](#val-reducedword), [`LeftDescentSet`](#val-leftdescentset), [`RightDescentSet`](#val-rightdescentset), [`BruhatLessOrEqual`](#val-bruhatlessorequal),
[`BruhatDescendants`](#val-bruhatdescendants), [`ReflectionSubgroup`](#val-reflectionsubgroup), [`Transversal`](#val-transversal),
[`PoincarePolynomial`](#val-poincarepolynomial), [`RPolynomial`](#val-rpolynomial), [`KazhdanLusztigPolynomial`](#val-kazhdanlusztigpolynomial),
[`BraidGroup`](#val-braidgroup).

## Contents

[Types](#types) &middot;
[Construction and realizations](#construction-and-realizations) &middot;
[Bruhat order, parabolics, Kazhdan-Lusztig polynomials, and braids](#bruhat-order-parabolics-kazhdan-lusztig-polynomials-and-braids)

## Interface

<pre>
signature MAGMA_GRP_COX =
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
  type <a href="#type-grp">grp</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-braid_grp">braid_grp</a>
  type <a href="#type-parabolic_sub">parabolic_sub</a> = {
    <a href="#fld-parabolic_sub.group">group</a> : grp,
    <a href="#fld-parabolic_sub.gens">gens</a> : int list,
    <a href="#fld-parabolic_sub.rank">rank</a> : int
  }
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-coxetergroup">CoxeterGroup</a> : budget -&gt; string -&gt; grp
  val <a href="#val-coxetergroupfp">CoxeterGroupFp</a> : budget -&gt; string -&gt; grp
  val <a href="#val-coxetergroupperm">CoxeterGroupPerm</a> : budget -&gt; string -&gt; grp
  val <a href="#val-coxetergroupmat">CoxeterGroupMat</a> : budget -&gt; string -&gt; grp
  val <a href="#val-coxetergroupfrommatrix">CoxeterGroupFromMatrix</a> : budget -&gt; IntMat.t -&gt; grp
  val <a href="#val-rank">Rank</a> : grp -&gt; int
  val <a href="#val-isfinite">IsFinite</a> : grp -&gt; bool
  val <a href="#val-order">Order</a> : grp -&gt; IntInf.int
  val <a href="#val-identity">Identity</a> : grp -&gt; elt
  val <a href="#val-generators">Generators</a> : grp -&gt; elt list
  val <a href="#val-fromword">FromWord</a> : grp * int vector -&gt; elt
  val <a href="#val-reducedword">ReducedWord</a> : grp * elt -&gt; int vector
  val <a href="#val-mul">Mul</a> : grp * elt * elt -&gt; elt
  val <a href="#val-inv">Inv</a> : grp * elt -&gt; elt
  val <a href="#val-length">Length</a> : grp * elt -&gt; int
  val <a href="#val-longestelement">LongestElement</a> : grp -&gt; elt
  val <a href="#val-leftdescentset">LeftDescentSet</a> : grp * elt -&gt; int list
  val <a href="#val-rightdescentset">RightDescentSet</a> : grp * elt -&gt; int list
  val <a href="#val-bruhatlessorequal">BruhatLessOrEqual</a> : grp * elt * elt -&gt; bool
  val <a href="#val-bruhatdescendants">BruhatDescendants</a> : budget -&gt; grp * elt -&gt; (elt list, elt list) MathError.decision
  val <a href="#val-reflectionsubgroup">ReflectionSubgroup</a> : grp * int list -&gt; parabolic_sub
  val <a href="#val-transversal">Transversal</a> : budget -&gt; grp * int list -&gt; (elt list, elt list) MathError.decision
  val <a href="#val-poincarepolynomial">PoincarePolynomial</a> : grp -&gt; IntPoly.t
  val <a href="#val-rpolynomial">RPolynomial</a> : budget -&gt; grp * elt * elt -&gt; (IntPoly.t, int) MathError.decision
  val <a href="#val-kazhdanlusztigpolynomial">KazhdanLusztigPolynomial</a> : budget -&gt; grp * elt * elt -&gt; (IntPoly.t, int) MathError.decision
  val <a href="#val-braidgroup">BraidGroup</a> : grp -&gt; braid_grp option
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

### <a name="type-grp"></a>`grp`

```sml
type grp
```

Coxeter group handle ([`COXETER_GROUP.t`](../../../math/lie/sig/COXETER_GROUP.md#type-t), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Canonical Coxeter group element ([`COXETER_GROUP.elt`](../../../math/lie/sig/COXETER_GROUP.md#type-elt), refined via `where type`).

### <a name="type-braid_grp"></a>`braid_grp`

```sml
type braid_grp
```

Artin braid group handle ([`BRAID_GROUP.t`](../../../math/group/sig/BRAID_GROUP.md#type-t), refined via `where type`).

### <a name="type-parabolic_sub"></a>`parabolic_sub`

```sml
type parabolic_sub = {
  group : grp,
  gens : int list,
  rank : int
}
```

Parabolic subgroup descriptor matching [`COXETER_GROUP.parabolic_sub`](../../../math/lie/sig/COXETER_GROUP.md#type-parabolic_sub).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parabolic_sub.group"></a>`group` | `grp` |  |
| <a name="fld-parabolic_sub.gens"></a>`gens` | `int list` |  |
| <a name="fld-parabolic_sub.rank"></a>`rank` | `int` |  |

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Construction and realizations

### <a name="val-coxetergroup"></a>`CoxeterGroup`

```sml
val CoxeterGroup : budget -> string -> grp
```

`CoxeterGroup bdg name` constructs the Coxeter group for `name` in default permutation/FP realization.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 [`CoxeterGroup`](#val-coxetergroup).

### <a name="val-coxetergroupfp"></a>`CoxeterGroupFp`

```sml
val CoxeterGroupFp : budget -> string -> grp
```

`CoxeterGroupFp bdg name` constructs the Coxeter group for `name` in `FpCoxeter` realization.

### <a name="val-coxetergroupperm"></a>`CoxeterGroupPerm`

```sml
val CoxeterGroupPerm : budget -> string -> grp
```

`CoxeterGroupPerm bdg name` constructs finite Coxeter group `name` in `PermCoxeter` root-permutation realization.

### <a name="val-coxetergroupmat"></a>`CoxeterGroupMat`

```sml
val CoxeterGroupMat : budget -> string -> grp
```

`CoxeterGroupMat bdg name` constructs the Coxeter group for `name` in `MatCoxeter` Tits reflection realization.

### <a name="val-coxetergroupfrommatrix"></a>`CoxeterGroupFromMatrix`

```sml
val CoxeterGroupFromMatrix : budget -> IntMat.t -> grp
```

`CoxeterGroupFromMatrix bdg mat` builds the Coxeter group from Coxeter matrix `mat`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : grp -> int
```

`Rank w` returns the number of simple reflections of `w`.

### <a name="val-isfinite"></a>`IsFinite`

```sml
val IsFinite : grp -> bool
```

`IsFinite w` tests whether `w` is finite.

### <a name="val-order"></a>`Order`

```sml
val Order : grp -> IntInf.int
```

`Order w` returns `|w|` for finite `w`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `w` is infinite.

### <a name="val-identity"></a>`Identity`

```sml
val Identity : grp -> elt
```

`Identity w` returns the identity element `1` of `w`.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : grp -> elt list
```

`Generators w` returns `[s_1, ..., s_r]`.

### <a name="val-fromword"></a>`FromWord`

```sml
val FromWord : grp * int vector -> elt
```

`FromWord (w, word)` constructs the canonical element for 1-based Coxeter word `word`.

### <a name="val-reducedword"></a>`ReducedWord`

```sml
val ReducedWord : grp * elt -> int vector
```

`ReducedWord (w, x)` returns the canonical shortlex-minimal 1-based reduced word of `x`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : grp * elt * elt -> elt
```

`Mul (w, x, y)` multiplies `x * y` in `w`.

### <a name="val-inv"></a>`Inv`

```sml
val Inv : grp * elt -> elt
```

`Inv (w, x)` computes `x^-1` in `w`.

### <a name="val-length"></a>`Length`

```sml
val Length : grp * elt -> int
```

`Length (w, x)` returns the Coxeter length `l(x)`.

### <a name="val-longestelement"></a>`LongestElement`

```sml
val LongestElement : grp -> elt
```

`LongestElement w` returns the longest element `w_0` of finite `w`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `w` is infinite.

### <a name="val-leftdescentset"></a>`LeftDescentSet`

```sml
val LeftDescentSet : grp * elt -> int list
```

`LeftDescentSet (w, x)` returns sorted 1-based left descents of `x`.

### <a name="val-rightdescentset"></a>`RightDescentSet`

```sml
val RightDescentSet : grp * elt -> int list
```

`RightDescentSet (w, x)` returns sorted 1-based right descents of `x`.

## Bruhat order, parabolics, Kazhdan-Lusztig polynomials, and braids

### <a name="val-bruhatlessorequal"></a>`BruhatLessOrEqual`

```sml
val BruhatLessOrEqual : grp * elt * elt -> bool
```

`BruhatLessOrEqual (w, x, y)` decides strong Bruhat order `x <= y`.

### <a name="val-bruhatdescendants"></a>`BruhatDescendants`

```sml
val BruhatDescendants : budget -> grp * elt -> (elt list, elt list) MathError.decision
```

`BruhatDescendants bdg (w, x)` enumerates `{z : z <= x}` in strong Bruhat order.

### <a name="val-reflectionsubgroup"></a>`ReflectionSubgroup`

```sml
val ReflectionSubgroup : grp * int list -> parabolic_sub
```

`ReflectionSubgroup (w, gens)` constructs standard parabolic subgroup `W_J`.

### <a name="val-transversal"></a>`Transversal`

```sml
val Transversal : budget -> grp * int list -> (elt list, elt list) MathError.decision
```

`Transversal bdg (w, gens)` enumerates minimal right coset representatives `W^J`.

### <a name="val-poincarepolynomial"></a>`PoincarePolynomial`

```sml
val PoincarePolynomial : grp -> IntPoly.t
```

`PoincarePolynomial w` returns the Poincare polynomial of finite `w`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `w` is infinite.

### <a name="val-rpolynomial"></a>`RPolynomial`

```sml
val RPolynomial : budget -> grp * elt * elt -> (IntPoly.t, int) MathError.decision
```

`RPolynomial bdg (w, x, y)` computes the Kazhdan-Lusztig `R`\-polynomial `R_{x,y}(q)`.

### <a name="val-kazhdanlusztigpolynomial"></a>`KazhdanLusztigPolynomial`

```sml
val KazhdanLusztigPolynomial : budget -> grp * elt * elt -> (IntPoly.t, int) MathError.decision
```

`KazhdanLusztigPolynomial bdg (w, x, y)` computes the Kazhdan-Lusztig polynomial `P_{x,y}(q)`.

### <a name="val-braidgroup"></a>`BraidGroup`

```sml
val BraidGroup : grp -> braid_grp option
```

`BraidGroup w` returns `SOME B_{n+1}` for type `A_n`, or `NONE` otherwise.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_grp\_cox\_sig.sml; do not edit.</sub>
