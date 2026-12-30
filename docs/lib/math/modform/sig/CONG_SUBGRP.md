# signature CONG_SUBGRP

[Modular Forms and Modular Symbols](../README.md) &rsaquo; Mathematics &rsaquo; **CONG_SUBGRP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/math/modform/cong\_subgrp\_sig.sml](../../../../../lib/math/modform/cong_subgrp_sig.sml) |

## Synopsis

```sml
signature CONG_SUBGRP
structure CongSubgrp :> CONG_SUBGRP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CongSubgrp`](../str/CongSubgrp.md) |  | [lib/math/modform/cong\_subgrp.sml](../../../../../lib/math/modform/cong_subgrp.sml) |

Congruence and finite-index subgroups of `PSL_2(Z)` via Kulkarni Farey
symbols: `Gamma_0(N)`, `Gamma_1(N)`, `Gamma(N)`, cusps, widths, elliptic
points, genus, independent generators, fundamental domains, and word
decomposition.

**Equivalents** Magma V2.30 H142 `PSL2`, `CongruenceSubgroup`, `Gamma0`,
`Gamma1`, `Gamma`, `Index`, `Level`, `Genus`, `Cusps`, `CuspWidth`,
`EllipticPoints`, `FareySymbol`, `Generators`, `FundamentalDomain`,
`FindWord`; PARI/GP `msfarey`, `mspolygon`, `mspathlog`.

## Contents

[Types](#types) &middot;
[Subgroup constructors](#subgroup-constructors) &middot;
[Invariants, cusps, elliptic points, and geometry](#invariants-cusps-elliptic-points-and-geometry) &middot;
[Membership, word problem, and subgroup relations](#membership-word-problem-and-subgroup-relations)

## Interface

<pre>
signature CONG_SUBGRP =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-mat">mat</a> = Qfb.sl2
  datatype <a href="#type-edge_label">edge_label</a> =
      <a href="#con-even">Even</a>
    | <a href="#con-odd">Odd</a>
    | <a href="#con-free">Free</a> of int
  type <a href="#type-farey_symbol">farey_symbol</a> = {
    <a href="#fld-farey_symbol.cusps">cusps</a> : Rational.t option vector,
    <a href="#fld-farey_symbol.labels">labels</a> : edge_label vector,
    <a href="#fld-farey_symbol.generators">generators</a> : mat vector
  }
  datatype <a href="#type-domain_vertex">domain_vertex</a> =
      <a href="#con-vertexcusp">VertexCusp</a> of Rational.t option
    | <a href="#con-vertexelliptic">VertexElliptic</a> of {
        <a href="#fld-vertexelliptic.re">re</a> : Rational.t,
        <a href="#fld-vertexelliptic.imfactor">imFactor</a> : Rational.t,
        <a href="#fld-vertexelliptic.rad">rad</a> : int
      }
  type <a href="#type-cusp_info">cusp_info</a> = {
    <a href="#fld-cusp_info.cusp">cusp</a> : Rational.t option,
    <a href="#fld-cusp_info.width">width</a> : int
  }
  type <a href="#type-word">word</a> = (int * int) list
  val <a href="#val-psl2z">psl2z</a> : unit -&gt; t
  val <a href="#val-gamma0">gamma0</a> : int -&gt; t
  val <a href="#val-gamma1">gamma1</a> : int -&gt; t
  val <a href="#val-gamma">gamma</a> : int -&gt; t
  val <a href="#val-frompredicate">fromPredicate</a> : {<a href="#fld-frompredicate.name">name</a> : string, <a href="#fld-frompredicate.level">level</a> : int, <a href="#fld-frompredicate.member">member</a> : mat -&gt; bool} -&gt; t
  val <a href="#val-fromfareysymbol">fromFareySymbol</a> : {<a href="#fld-fromfareysymbol.cusps">cusps</a> : Rational.t option vector, <a href="#fld-fromfareysymbol.labels">labels</a> : edge_label vector} -&gt; t
  val <a href="#val-intersect">intersect</a> : t * t -&gt; t
  val <a href="#val-name">name</a> : t -&gt; string
  val <a href="#val-level">level</a> : t -&gt; int
  val <a href="#val-index">index</a> : t -&gt; int
  val <a href="#val-cusps">cusps</a> : t -&gt; cusp_info list
  val <a href="#val-numcusps">numCusps</a> : t -&gt; int
  val <a href="#val-cuspwidth">cuspWidth</a> : t * Rational.t option -&gt; int
  val <a href="#val-cuspequivalent">cuspEquivalent</a> : t * Rational.t option * Rational.t option -&gt; mat option
  val <a href="#val-ellipticpoints">ellipticPoints</a> : t -&gt; {<a href="#fld-ellipticpoints.nu2">nu2</a> : int, <a href="#fld-ellipticpoints.nu3">nu3</a> : int}
  val <a href="#val-ellipticreps">ellipticReps</a> : t -&gt; {<a href="#fld-ellipticreps.order2">order2</a> : domain_vertex list, <a href="#fld-ellipticreps.order3">order3</a> : domain_vertex list}
  val <a href="#val-genus">genus</a> : t -&gt; int
  val <a href="#val-fareysymbol">fareySymbol</a> : t -&gt; farey_symbol
  val <a href="#val-generators">generators</a> : t -&gt; mat list
  val <a href="#val-fundamentaldomain">fundamentalDomain</a> : t -&gt; domain_vertex list
  val <a href="#val-cosetreps">cosetReps</a> : t -&gt; mat vector
  val <a href="#val-member">member</a> : t * mat -&gt; bool
  val <a href="#val-worddecomposition">wordDecomposition</a> : t * mat -&gt; word
  val <a href="#val-evalword">evalWord</a> : t * word -&gt; mat
  val <a href="#val-issubgroup">isSubgroup</a> : t * t -&gt; bool
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Finite-index subgroup of `PSL_2(Z)` represented by its Kulkarni Farey symbol and coset automaton.

### <a name="type-mat"></a>`mat`

```sml
type mat = Qfb.sl2
```

Unimodular `2`\-by-`2` integer matrix in `SL_2(Z)` representing an element of `PSL_2(Z)`.

### <a name="type-edge_label"></a>`edge_label`

```sml
datatype edge_label =
    Even
  | Odd
  | Free of int
```

Side-pairing label on a Farey interval in a Kulkarni Farey symbol.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-even"></a>`Even` |  | Self-paired order-2 elliptic interval (`g^2 = -I`). |
| <a name="con-odd"></a>`Odd` |  | Self-paired order-3 elliptic interval (`g^3 = +/- I`). |
| <a name="con-free"></a>`Free` | `int` | Freely paired interval sharing positive label `k` with its partner. |

### <a name="type-farey_symbol"></a>`farey_symbol`

```sml
type farey_symbol = {
  cusps : Rational.t option vector,
  labels : edge_label vector,
  generators : mat vector
}
```

Generalized Kulkarni Farey symbol: cusps `[-oo, x_0, ..., x_m, +oo]`, side labels, and edge matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-farey_symbol.cusps"></a>`cusps` | `Rational.t option vector` | Boundary cusps `[-oo, x_0, ..., x_m, +oo]` (`NONE` denotes `oo`). |
| <a name="fld-farey_symbol.labels"></a>`labels` | `edge_label vector` | Pairing label for each Farey interval `(cusps[i], cusps[i+1])`. |
| <a name="fld-farey_symbol.generators"></a>`generators` | `mat vector` | Side-pairing matrix attached to each Farey interval. |

### <a name="type-domain_vertex"></a>`domain_vertex`

```sml
datatype domain_vertex =
    VertexCusp of Rational.t option
  | VertexElliptic of {
      re : Rational.t,
      imFactor : Rational.t,
      rad : int
    }
```

Exact algebraic vertex of a hyperbolic fundamental domain in `H union P^1(Q)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vertexcusp"></a>`VertexCusp` | `Rational.t option` | Ideal cusp vertex in `P^1(Q)` (`NONE` \= `oo`). |
| <a name="con-vertexelliptic"></a>`VertexElliptic` | `{ re : Rational.t, imFactor : Rational.t, rad : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vertexelliptic.re"></a>`re` | `Rational.t` | Real part of the elliptic fixed point. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vertexelliptic.imfactor"></a>`imFactor` | `Rational.t` | Positive rational factor multiplying `sqrt(rad)` in the imaginary part. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vertexelliptic.rad"></a>`rad` | `int` | Squarefree radicand (`1` for order-2 points, `3` for order-3 points). |

### <a name="type-cusp_info"></a>`cusp_info`

```sml
type cusp_info = {
  cusp : Rational.t option,
  width : int
}
```

Inequivalent cusp representative paired with its exact cusp width.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cusp_info.cusp"></a>`cusp` | `Rational.t option` | Cusp representative in `P^1(Q)` (`NONE` \= `oo`). |
| <a name="fld-cusp_info.width"></a>`width` | `int` | Exact cusp width `w >= 1` in `PSL_2(Z)`. |

### <a name="type-word"></a>`word`

```sml
type word = (int * int) list
```

Compressed word `[(genIdx, exp), ...]` in the independent Farey generators (`0 <= genIdx`, `exp <> 0`).

## Subgroup constructors

### <a name="val-psl2z"></a>`psl2z`

```sml
val psl2z : unit -> t
```

`psl2z ()` constructs the full modular group `PSL_2(Z) = Gamma(1)`.

**Equivalents** Magma V2.30 H142 `PSL2(Integers())`.

### <a name="val-gamma0"></a>`gamma0`

```sml
val gamma0 : int -> t
```

`gamma0 level` constructs the congruence subgroup `Gamma_0(level)` in `PSL_2(Z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `level < 1` or `Budget` if index exceeds limit.

**Equivalents** Magma V2.30 H142 `Gamma0`.

### <a name="val-gamma1"></a>`gamma1`

```sml
val gamma1 : int -> t
```

`gamma1 level` constructs the image of `Gamma_1(level)` in `PSL_2(Z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `level < 1` or `Budget` if index exceeds limit.

**Equivalents** Magma V2.30 H142 `Gamma1`.

### <a name="val-gamma"></a>`gamma`

```sml
val gamma : int -> t
```

`gamma level` constructs the image of the principal congruence subgroup `Gamma(level)` in `PSL_2(Z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `level < 1` or `Budget` if index exceeds limit.

**Equivalents** Magma V2.30 H142 `Gamma`.

### <a name="val-frompredicate"></a>`fromPredicate`

```sml
val fromPredicate : {name : string, level : int, member : mat -> bool} -> t
```

`fromPredicate {name, level, member}` builds a finite-index subgroup of `PSL_2(Z)` via Kulkarni's algorithm.

The predicate `member` must define a finite-index subgroup invariant under negation `m |-> -m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `level < 1` or `member I` is false, or `Budget` if index exceeds limit.

**Equivalents** Magma V2.30 H142 `CongruenceSubgroup`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frompredicate.name"></a>`name` | `string` |  |
| <a name="fld-frompredicate.level"></a>`level` | `int` |  |
| <a name="fld-frompredicate.member"></a>`member` | `mat -> bool` |  |

### <a name="val-fromfareysymbol"></a>`fromFareySymbol`

```sml
val fromFareySymbol : {cusps : Rational.t option vector, labels : edge_label vector} -> t
```

`fromFareySymbol {cusps, labels}` reconstructs the unique finite-index subgroup defined by a valid Farey symbol.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if the sequence or pairing labels are invalid.

**Equivalents** Magma V2.30 H142 `FareySymbol`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromfareysymbol.cusps"></a>`cusps` | `Rational.t option vector` |  |
| <a name="fld-fromfareysymbol.labels"></a>`labels` | `edge_label vector` |  |

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : t * t -> t
```

`intersect (g1, g2)` computes the intersection `g1 cap g2` as a finite-index subgroup of `PSL_2(Z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the intersection index exceeds limit.

**Equivalents** Magma V2.30 H142 `meet`.

## Invariants, cusps, elliptic points, and geometry

### <a name="val-name"></a>`name`

```sml
val name : t -> string
```

`name g` returns the descriptive name of subgroup `g`.

### <a name="val-level"></a>`level`

```sml
val level : t -> int
```

`level g` returns the exact Wohlfahrt level (LCM of all cusp widths) of `g`.

**Equivalents** Magma V2.30 H142 `Level`.

### <a name="val-index"></a>`index`

```sml
val index : t -> int
```

`index g` returns the exact index `[PSL_2(Z) : g]`.

**Equivalents** Magma V2.30 H142 `Index`.

### <a name="val-cusps"></a>`cusps`

```sml
val cusps : t -> cusp_info list
```

`cusps g` returns all inequivalent cusps of `g` together with their exact cusp widths.

**Equivalents** Magma V2.30 H142 `Cusps`.

### <a name="val-numcusps"></a>`numCusps`

```sml
val numCusps : t -> int
```

`numCusps g` returns the exact number of inequivalent cusps of `g`.

**Equivalents** Magma V2.30 H142 `Cusps`.

### <a name="val-cuspwidth"></a>`cuspWidth`

```sml
val cuspWidth : t * Rational.t option -> int
```

`cuspWidth (g, c)` returns the exact width of cusp `c` for subgroup `g`.

**Equivalents** Magma V2.30 H142 `CuspWidth`.

### <a name="val-cuspequivalent"></a>`cuspEquivalent`

```sml
val cuspEquivalent : t * Rational.t option * Rational.t option -> mat option
```

`cuspEquivalent (g, c1, c2)` returns `SOME m` with `m in g` mapping `c1 |-> c2`, or `NONE` if inequivalent.

**Equivalents** Magma V2.30 H142 `EquivalentCusps`.

### <a name="val-ellipticpoints"></a>`ellipticPoints`

```sml
val ellipticPoints : t -> {nu2 : int, nu3 : int}
```

`ellipticPoints g` returns the counts `{nu2, nu3}` of inequivalent elliptic points of orders `2` and `3`.

**Equivalents** Magma V2.30 H142 `EllipticPoints`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticpoints.nu2"></a>`nu2` | `int` |  |
| <a name="fld-ellipticpoints.nu3"></a>`nu3` | `int` |  |

### <a name="val-ellipticreps"></a>`ellipticReps`

```sml
val ellipticReps : t -> {order2 : domain_vertex list, order3 : domain_vertex list}
```

`ellipticReps g` returns exact algebraic representatives of order-2 and order-3 elliptic points in `H`.

**Equivalents** Magma V2.30 H142 `EllipticPoints`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticreps.order2"></a>`order2` | `domain_vertex list` |  |
| <a name="fld-ellipticreps.order3"></a>`order3` | `domain_vertex list` |  |

### <a name="val-genus"></a>`genus`

```sml
val genus : t -> int
```

`genus g` returns the exact genus of the compactified modular curve `X(g)`.

**Equivalents** Magma V2.30 H142 `Genus`.

### <a name="val-fareysymbol"></a>`fareySymbol`

```sml
val fareySymbol : t -> farey_symbol
```

`fareySymbol g` returns the generalized Kulkarni Farey symbol of `g`.

**Equivalents** Magma V2.30 H142 `FareySymbol`; PARI/GP `msfarey`.

### <a name="val-generators"></a>`generators`

```sml
val generators : t -> mat list
```

`generators g` returns independent side-pairing generators of `g` in `SL_2(Z)`.

**Equivalents** Magma V2.30 H142 `Generators`.

### <a name="val-fundamentaldomain"></a>`fundamentalDomain`

```sml
val fundamentalDomain : t -> domain_vertex list
```

`fundamentalDomain g` returns certified boundary vertices of the Farey fundamental domain in `H union P^1(Q)`.

**Equivalents** Magma V2.30 H142 `FundamentalDomain`; PARI/GP `mspolygon`.

### <a name="val-cosetreps"></a>`cosetReps`

```sml
val cosetReps : t -> mat vector
```

`cosetReps g` returns a complete set of right coset representatives of `g` in `PSL_2(Z)`.

**Equivalents** Magma V2.30 H142 `CosetRepresentatives`.

## Membership, word problem, and subgroup relations

### <a name="val-member"></a>`member`

```sml
val member : t * mat -> bool
```

`member (g, m)` returns `true` iff `det(m) = 1` and `m` belongs to `g` modulo `+/- I`.

**Equivalents** Magma V2.30 H142 `in`.

### <a name="val-worddecomposition"></a>`wordDecomposition`

```sml
val wordDecomposition : t * mat -> word
```

`wordDecomposition (g, m)` expresses `m in g` as a compressed word in `generators g` modulo `+/- I`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m` is not in `g`.

**Equivalents** Magma V2.30 H142 `FindWord`; PARI/GP `mspathlog`.

### <a name="val-evalword"></a>`evalWord`

```sml
val evalWord : t * word -> mat
```

`evalWord (g, w)` evaluates compressed word `w` in `generators g` to a matrix in `SL_2(Z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any generator index is out of range.

### <a name="val-issubgroup"></a>`isSubgroup`

```sml
val isSubgroup : t * t -> bool
```

`isSubgroup (g1, g2)` returns `true` iff `g1` is contained in `g2` in `PSL_2(Z)`.

**Equivalents** Magma V2.30 H142 `subset`.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (g1, g2)` returns `true` iff `g1` and `g2` define the same subgroup of `PSL_2(Z)`.

---

<sub>Generated by runedoc from lib/math/modform/cong\_subgrp\_sig.sml; do not edit.</sub>
