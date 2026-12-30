# signature MAGMA_GRP_PSL2

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_PSL2**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_hyp\_mod\_sig.sml](../../../../../lib/compat/magma/arith/magma_crv_hyp_mod_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_PSL2
structure MagmaGrpPSL2 :> MAGMA_GRP_PSL2 where type grp = CongSubgrp.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpPSL2`](../str/MagmaGrpPSL2.md) | Magma V2.30 typed Congruence Subgroups of `PSL_2(R)` compatibility facade (`H142`). | [lib/compat/magma/arith/magma\_crv\_hyp\_mod.sml](../../../../../lib/compat/magma/arith/magma_crv_hyp_mod.sml) |

Magma V2.30 Congruence Subgroups of `PSL_2(R)` compatibility facade (`H142`).

**Equivalents** Magma V2.30 `H142` (`PSL2`, [`CongruenceSubgroup`](#val-congruencesubgroup), [`Gamma0`](#val-gamma0),
[`Gamma1`](#val-gamma1), [`Gamma`](#val-gamma), [`Index`](#val-index), [`Level`](#val-level), [`Genus`](#val-genus), [`Cusps`](#val-cusps), [`CuspWidth`](#val-cuspwidth),
[`EllipticPoints`](#val-ellipticpoints), [`FareySymbol`](#val-fareysymbol), [`Generators`](#val-generators), [`FundamentalDomain`](#val-fundamentaldomain),
[`FindWord`](#val-findword)).

## Interface

<pre>
signature MAGMA_GRP_PSL2 =
sig
  type <a href="#type-grp">grp</a>
  type <a href="#type-mat">mat</a> = CongSubgrp.mat
  type <a href="#type-edge_label">edge_label</a> = CongSubgrp.edge_label
  type <a href="#type-farey_symbol">farey_symbol</a> = CongSubgrp.farey_symbol
  type <a href="#type-domain_vertex">domain_vertex</a> = CongSubgrp.domain_vertex
  type <a href="#type-cusp_info">cusp_info</a> = CongSubgrp.cusp_info
  type <a href="#type-word">word</a> = CongSubgrp.word
  val <a href="#val-psl2z">PSL2Z</a> : unit -&gt; grp
  val <a href="#val-gamma0">Gamma0</a> : int -&gt; grp
  val <a href="#val-gamma1">Gamma1</a> : int -&gt; grp
  val <a href="#val-gamma">Gamma</a> : int -&gt; grp
  val <a href="#val-congruencesubgroup">CongruenceSubgroup</a> : {<a href="#fld-congruencesubgroup.name">name</a> : string, <a href="#fld-congruencesubgroup.level">level</a> : int, <a href="#fld-congruencesubgroup.member">member</a> : mat -&gt; bool} -&gt; grp
  val <a href="#val-fromfareysymbol">FromFareySymbol</a> : {<a href="#fld-fromfareysymbol.cusps">cusps</a> : Rational.t option vector, <a href="#fld-fromfareysymbol.labels">labels</a> : edge_label vector} -&gt; grp
  val <a href="#val-meet">Meet</a> : grp * grp -&gt; grp
  val <a href="#val-name">Name</a> : grp -&gt; string
  val <a href="#val-level">Level</a> : grp -&gt; int
  val <a href="#val-index">Index</a> : grp -&gt; int
  val <a href="#val-cusps">Cusps</a> : grp -&gt; cusp_info list
  val <a href="#val-numberofcusps">NumberOfCusps</a> : grp -&gt; int
  val <a href="#val-cuspwidth">CuspWidth</a> : grp * Rational.t option -&gt; int
  val <a href="#val-equivalentcusps">EquivalentCusps</a> : grp * Rational.t option * Rational.t option -&gt; mat option
  val <a href="#val-ellipticpoints">EllipticPoints</a> : grp -&gt; {<a href="#fld-ellipticpoints.nu2">nu2</a> : int, <a href="#fld-ellipticpoints.nu3">nu3</a> : int}
  val <a href="#val-ellipticpointreps">EllipticPointReps</a> : grp -&gt; {<a href="#fld-ellipticpointreps.order2">order2</a> : domain_vertex list, <a href="#fld-ellipticpointreps.order3">order3</a> : domain_vertex list}
  val <a href="#val-genus">Genus</a> : grp -&gt; int
  val <a href="#val-fareysymbol">FareySymbol</a> : grp -&gt; farey_symbol
  val <a href="#val-generators">Generators</a> : grp -&gt; mat list
  val <a href="#val-fundamentaldomain">FundamentalDomain</a> : grp -&gt; domain_vertex list
  val <a href="#val-cosetrepresentatives">CosetRepresentatives</a> : grp -&gt; mat vector
  val <a href="#val-contains">Contains</a> : grp * mat -&gt; bool
  val <a href="#val-findword">FindWord</a> : grp * mat -&gt; word
  val <a href="#val-evaluateword">EvaluateWord</a> : grp * word -&gt; mat
  val <a href="#val-issubgroup">IsSubgroup</a> : grp * grp -&gt; bool
  val <a href="#val-isequal">IsEqual</a> : grp * grp -&gt; bool
end
</pre>

### <a name="type-grp"></a>`grp`

```sml
type grp
```

Finite-index subgroup of `PSL_2(Z)` ([`CongSubgrp.t`](../../../math/modform/sig/CONG_SUBGRP.md#type-t), refined via `where type`).

### <a name="type-mat"></a>`mat`

```sml
type mat = CongSubgrp.mat
```

Unimodular `2x2` integer matrix in `SL_2(Z)` ([`CongSubgrp.mat`](../../../math/modform/sig/CONG_SUBGRP.md#type-mat)).

### <a name="type-edge_label"></a>`edge_label`

```sml
type edge_label = CongSubgrp.edge_label
```

Side-pairing label in a Kulkarni Farey symbol ([`CongSubgrp.edge_label`](../../../math/modform/sig/CONG_SUBGRP.md#type-edge_label)).

### <a name="type-farey_symbol"></a>`farey_symbol`

```sml
type farey_symbol = CongSubgrp.farey_symbol
```

Generalized Kulkarni Farey symbol ([`CongSubgrp.farey_symbol`](../../../math/modform/sig/CONG_SUBGRP.md#type-farey_symbol)).

### <a name="type-domain_vertex"></a>`domain_vertex`

```sml
type domain_vertex = CongSubgrp.domain_vertex
```

Exact algebraic fundamental-domain vertex ([`CongSubgrp.domain_vertex`](../../../math/modform/sig/CONG_SUBGRP.md#type-domain_vertex)).

### <a name="type-cusp_info"></a>`cusp_info`

```sml
type cusp_info = CongSubgrp.cusp_info
```

Inequivalent cusp representative and width ([`CongSubgrp.cusp_info`](../../../math/modform/sig/CONG_SUBGRP.md#type-cusp_info)).

### <a name="type-word"></a>`word`

```sml
type word = CongSubgrp.word
```

Compressed generator word ([`CongSubgrp.word`](../../../math/modform/sig/CONG_SUBGRP.md#type-word)).

### <a name="val-psl2z"></a>`PSL2Z`

```sml
val PSL2Z : unit -> grp
```

`PSL2Z ()` constructs the full modular group `PSL_2(Z)`.

### <a name="val-gamma0"></a>`Gamma0`

```sml
val Gamma0 : int -> grp
```

`Gamma0 level` constructs the congruence subgroup `Gamma_0(level)`.

### <a name="val-gamma1"></a>`Gamma1`

```sml
val Gamma1 : int -> grp
```

`Gamma1 level` constructs the congruence subgroup `Gamma_1(level)`.

### <a name="val-gamma"></a>`Gamma`

```sml
val Gamma : int -> grp
```

`Gamma level` constructs the principal congruence subgroup `Gamma(level)`.

### <a name="val-congruencesubgroup"></a>`CongruenceSubgroup`

```sml
val CongruenceSubgroup : {name : string, level : int, member : mat -> bool} -> grp
```

`CongruenceSubgroup spec` builds a finite-index subgroup of `PSL_2(Z)` from a membership predicate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-congruencesubgroup.name"></a>`name` | `string` |  |
| <a name="fld-congruencesubgroup.level"></a>`level` | `int` |  |
| <a name="fld-congruencesubgroup.member"></a>`member` | `mat -> bool` |  |

### <a name="val-fromfareysymbol"></a>`FromFareySymbol`

```sml
val FromFareySymbol : {cusps : Rational.t option vector, labels : edge_label vector} -> grp
```

`FromFareySymbol spec` reconstructs the subgroup defined by a valid Farey symbol.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromfareysymbol.cusps"></a>`cusps` | `Rational.t option vector` |  |
| <a name="fld-fromfareysymbol.labels"></a>`labels` | `edge_label vector` |  |

### <a name="val-meet"></a>`Meet`

```sml
val Meet : grp * grp -> grp
```

`Meet (g1, g2)` computes the subgroup intersection `g1 cap g2`.

### <a name="val-name"></a>`Name`

```sml
val Name : grp -> string
```

`Name g` returns the descriptive name of `g`.

### <a name="val-level"></a>`Level`

```sml
val Level : grp -> int
```

`Level g` returns the Wohlfahrt level of `g`.

### <a name="val-index"></a>`Index`

```sml
val Index : grp -> int
```

`Index g` returns the index `[PSL_2(Z) : g]`.

### <a name="val-cusps"></a>`Cusps`

```sml
val Cusps : grp -> cusp_info list
```

`Cusps g` returns all inequivalent cusps and their widths.

### <a name="val-numberofcusps"></a>`NumberOfCusps`

```sml
val NumberOfCusps : grp -> int
```

`NumberOfCusps g` returns the number of inequivalent cusps of `g`.

### <a name="val-cuspwidth"></a>`CuspWidth`

```sml
val CuspWidth : grp * Rational.t option -> int
```

`CuspWidth (g, c)` returns the width of cusp `c` for `g`.

### <a name="val-equivalentcusps"></a>`EquivalentCusps`

```sml
val EquivalentCusps : grp * Rational.t option * Rational.t option -> mat option
```

`EquivalentCusps (g, c1, c2)` returns `SOME m` in `g` sending `c1` to `c2`, else `NONE`.

### <a name="val-ellipticpoints"></a>`EllipticPoints`

```sml
val EllipticPoints : grp -> {nu2 : int, nu3 : int}
```

`EllipticPoints g` returns `{nu2, nu3}` counting elliptic points of orders 2 and 3.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticpoints.nu2"></a>`nu2` | `int` |  |
| <a name="fld-ellipticpoints.nu3"></a>`nu3` | `int` |  |

### <a name="val-ellipticpointreps"></a>`EllipticPointReps`

```sml
val EllipticPointReps : grp -> {order2 : domain_vertex list, order3 : domain_vertex list}
```

`EllipticPointReps g` returns exact algebraic representatives of elliptic points in `H`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticpointreps.order2"></a>`order2` | `domain_vertex list` |  |
| <a name="fld-ellipticpointreps.order3"></a>`order3` | `domain_vertex list` |  |

### <a name="val-genus"></a>`Genus`

```sml
val Genus : grp -> int
```

`Genus g` returns the genus of the modular curve `X(g)`.

### <a name="val-fareysymbol"></a>`FareySymbol`

```sml
val FareySymbol : grp -> farey_symbol
```

`FareySymbol g` returns the Kulkarni Farey symbol of `g`.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : grp -> mat list
```

`Generators g` returns independent side-pairing generators of `g`.

### <a name="val-fundamentaldomain"></a>`FundamentalDomain`

```sml
val FundamentalDomain : grp -> domain_vertex list
```

`FundamentalDomain g` returns the boundary vertices of the Farey fundamental domain.

### <a name="val-cosetrepresentatives"></a>`CosetRepresentatives`

```sml
val CosetRepresentatives : grp -> mat vector
```

`CosetRepresentatives g` returns right coset representatives of `g` in `PSL_2(Z)`.

### <a name="val-contains"></a>`Contains`

```sml
val Contains : grp * mat -> bool
```

`Contains (g, m)` tests whether `m` belongs to `g` modulo `+/- I`.

### <a name="val-findword"></a>`FindWord`

```sml
val FindWord : grp * mat -> word
```

`FindWord (g, m)` expresses `m in g` as a compressed word in `Generators g`.

### <a name="val-evaluateword"></a>`EvaluateWord`

```sml
val EvaluateWord : grp * word -> mat
```

`EvaluateWord (g, w)` evaluates compressed word `w` in `Generators g`.

### <a name="val-issubgroup"></a>`IsSubgroup`

```sml
val IsSubgroup : grp * grp -> bool
```

`IsSubgroup (g1, g2)` tests whether `g1 <= g2` in `PSL_2(Z)`.

### <a name="val-isequal"></a>`IsEqual`

```sml
val IsEqual : grp * grp -> bool
```

`IsEqual (g1, g2)` tests whether `g1` and `g2` define the same subgroup.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_hyp\_mod\_sig.sml; do not edit.</sub>
