# signature ROOT_DATUM

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **ROOT_DATUM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 56 of 56 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/root\_datum\_sig.sml](../../../../../lib/math/lie/root_datum_sig.sml) |

## Synopsis

```sml
signature ROOT_DATUM
structure RootDatum :> ROOT_DATUM where type cartan_t = Cartan.t and type cartan_name = Cartan.cartan_name and type root_sys = RootSys.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RootDatum`](../str/RootDatum.md) | Split, twisted, extended, and non-reduced crystallographic root data (`H107`) with explicit isogeny lattices, fundamental groups, duality, and `MathMap` morphisms. | [lib/math/lie/root\_datum.sml](../../../../../lib/math/lie/root_datum.sml) |

Split, twisted, extended, and non-reduced crystallographic root data
(`H107`) with explicit isogeny lattices, fundamental groups, duality, and
[`MathMap`](../../algebra/str/MathMap.md) morphisms.

Supports adjoint, simply connected, and custom intermediate sublattice
isogenies, twisted diagram automorphisms (`2A_n`, `2D_n`, `3D_4`, `2E_6`,
`2B_2`, `2G_2`, `2F_4`), toral extensions (`GL_n`), and non-reduced `BC_n`
root data.

**Equivalents** Magma V2.30 `H107` (`Root Data`), [`RootDatum`](../str/RootDatum.md),
`TwistedRootDatum`, `ToralRootDatum`, `ExtendedRootDatum`, `IsogenyType`,
`IsAdjoint`, `IsSimplyConnected`, `IsTwisted`, `IsReduced`, `Dual`,
`FundamentalGroup`, `IsogenyGroup`, `CoisogenyGroup`, `DirectSum`,
`IsIsomorphic`, `IsIsogenous`.

## Contents

[Types](#types) &middot;
[Construction and transforms](#construction-and-transforms) &middot;
[Inspection, lattices, fundamental group, and twisted invariants](#inspection-lattices-fundamental-group-and-twisted-invariants) &middot;
[Morphisms and isomorphisms (\`MathMap\`)](#morphisms-and-isomorphisms-mathmap)

## Interface

<pre>
signature ROOT_DATUM =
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
  type <a href="#type-cartan_t">cartan_t</a>
  type <a href="#type-cartan_name">cartan_name</a>
  type <a href="#type-root_sys">root_sys</a>
  datatype <a href="#type-isogeny_type">isogeny_type</a> =
      <a href="#con-adjoint">Adjoint</a>
    | <a href="#con-sc">SC</a>
    | <a href="#con-customisogeny">CustomIsogeny</a> of IntMat.t
  datatype <a href="#type-twist_spec">twist_spec</a> =
      <a href="#con-split">Split</a>
    | <a href="#con-twisted">Twisted</a> of {<a href="#fld-twisted.order">order</a> : int, <a href="#fld-twisted.perm">perm</a> : Perm.t}
  type <a href="#type-t">t</a>
  type <a href="#type-datum_hom">datum_hom</a> = {
    <a href="#fld-datum_hom.domain">domain</a> : t,
    <a href="#fld-datum_hom.codomain">codomain</a> : t,
    <a href="#fld-datum_hom.weightmap">weightMap</a> : (IntInf.int vector, IntInf.int vector) MathMap.hom,
    <a href="#fld-datum_hom.coweightmap">coweightMap</a> : (IntInf.int vector, IntInf.int vector) MathMap.hom,
    <a href="#fld-datum_hom.matrix">matrix</a> : IntMat.t,
    <a href="#fld-datum_hom.isisogeny">isIsogeny</a> : bool
  }
  val <a href="#val-fromname">fromName</a> : budget -&gt; string * isogeny_type -&gt; t
  val <a href="#val-fromcartan">fromCartan</a> : budget -&gt; cartan_t * isogeny_type -&gt; t
  val <a href="#val-fromcartanmatrix">fromCartanMatrix</a> : budget -&gt; IntMat.t * isogeny_type -&gt; t
  val <a href="#val-fromrootsandcoroots">fromRootsAndCoroots</a> : budget -&gt; {<a href="#fld-fromrootsandcoroots.simpleroots">simpleRoots</a> : IntMat.t, <a href="#fld-fromrootsandcoroots.simplecoroots">simpleCoroots</a> : IntMat.t} -&gt; t
  val <a href="#val-twisted">twisted</a> : budget -&gt; string * isogeny_type * twist_spec -&gt; t
  val <a href="#val-toral">toral</a> : int -&gt; t
  val <a href="#val-extended">extended</a> : budget -&gt; t * int -&gt; t
  val <a href="#val-nonreducedbc">nonReducedBC</a> : budget -&gt; int * isogeny_type -&gt; t
  val <a href="#val-directsum">directSum</a> : t * t -&gt; t
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-toadjoint">toAdjoint</a> : t -&gt; t
  val <a href="#val-tosimplyconnected">toSimplyConnected</a> : t -&gt; t
  val <a href="#val-subdatum">subDatum</a> : budget -&gt; t * int list -&gt; t
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-toralrank">toralRank</a> : t -&gt; int
  val <a href="#val-cartan">cartan</a> : t -&gt; cartan_t
  val <a href="#val-cartanname">cartanName</a> : t -&gt; cartan_name
  val <a href="#val-cartanmatrix">cartanMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-rootsystem">rootSystem</a> : t -&gt; root_sys
  val <a href="#val-isogenytype">isogenyType</a> : t -&gt; isogeny_type
  val <a href="#val-isadjoint">isAdjoint</a> : t -&gt; bool
  val <a href="#val-issimplyconnected">isSimplyConnected</a> : t -&gt; bool
  val <a href="#val-issemisimple">isSemisimple</a> : t -&gt; bool
  val <a href="#val-isirreducible">isIrreducible</a> : t -&gt; bool
  val <a href="#val-isreduced">isReduced</a> : t -&gt; bool
  val <a href="#val-issplit">isSplit</a> : t -&gt; bool
  val <a href="#val-istwisted">isTwisted</a> : t -&gt; bool
  val <a href="#val-twistspec">twistSpec</a> : t -&gt; twist_spec
  val <a href="#val-twistorder">twistOrder</a> : t -&gt; int
  val <a href="#val-twistedrank">twistedRank</a> : t -&gt; int
  val <a href="#val-twistedorbits">twistedOrbits</a> : t -&gt; int list list
  val <a href="#val-simpleroots">simpleRoots</a> : t -&gt; IntMat.t
  val <a href="#val-simplecoroots">simpleCoroots</a> : t -&gt; IntMat.t
  val <a href="#val-numposroots">numPosRoots</a> : t -&gt; int
  val <a href="#val-numroots">numRoots</a> : t -&gt; int
  val <a href="#val-roots">roots</a> : t -&gt; IntInf.int vector vector
  val <a href="#val-coroots">coroots</a> : t -&gt; IntInf.int vector vector
  val <a href="#val-fundamentalgroup">fundamentalGroup</a> : t -&gt; AbelianGroup.t
  val <a href="#val-isogenygroup">isogenyGroup</a> : t -&gt; AbelianGroup.t
  val <a href="#val-coisogenygroup">coisogenyGroup</a> : t -&gt; AbelianGroup.t
  val <a href="#val-lieconstantn">lieConstantN</a> : t * int * int -&gt; IntInf.int
  val <a href="#val-chevalleysign">chevalleySign</a> : t * int * int -&gt; int
  val <a href="#val-homfrommatrix">homFromMatrix</a> : t * t * IntMat.t -&gt; datum_hom
  val <a href="#val-identityhom">identityHom</a> : t -&gt; datum_hom
  val <a href="#val-composehom">composeHom</a> : datum_hom * datum_hom -&gt; datum_hom
  val <a href="#val-isisomorphic">isIsomorphic</a> : t * t -&gt; datum_hom option
  val <a href="#val-isisogenous">isIsogenous</a> : t * t -&gt; datum_hom option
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

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../sig/LIE_BUDGET.md#type-t).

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

### <a name="type-cartan_t"></a>`cartan_t`

```sml
type cartan_t
```

Coxeter/Cartan system handle ([`CARTAN.t`](../sig/CARTAN.md#type-t), refined via `where type`).

### <a name="type-cartan_name"></a>`cartan_name`

```sml
type cartan_name
```

Canonical Cartan name handle ([`CARTAN.cartan_name`](../sig/CARTAN.md#type-cartan_name), refined via `where type`).

### <a name="type-root_sys"></a>`root_sys`

```sml
type root_sys
```

Root system handle ([`ROOT_SYS.t`](../sig/ROOT_SYS.md#type-t), refined via `where type`).

### <a name="type-isogeny_type"></a>`isogeny_type`

```sml
datatype isogeny_type =
    Adjoint
  | SC
  | CustomIsogeny of IntMat.t
```

Isogeny specification selecting the character lattice `X` between root lattice `Q` and weight lattice `P`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-adjoint"></a>`Adjoint` |  | Adjoint root datum (`X = Q`, trivial center, maximal fundamental group). |
| <a name="con-sc"></a>`SC` |  | Simply connected root datum (`X = P`, trivial fundamental group). |
| <a name="con-customisogeny"></a>`CustomIsogeny` | `IntMat.t` | Intermediate sublattice `Q <= X <= P` given by row basis matrix in weight coordinates. |

### <a name="type-twist_spec"></a>`twist_spec`

```sml
datatype twist_spec =
    Split
  | Twisted of {order : int, perm : Perm.t}
```

Twist specification for split vs twisted root data (`2A_n`, `2D_n`, `3D_4`, `2E_6`, `2B_2`, `2G_2`, `2F_4`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-split"></a>`Split` |  | Untwisted split root datum (trivial diagram action). |
| <a name="con-twisted"></a>`Twisted` | `{order : int, perm : Perm.t}` | Twisted root datum with diagram automorphism `perm` of order `2` or `3`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-twisted.order"></a>`order` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-twisted.perm"></a>`perm` | `Perm.t` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable crystallographic root datum `(X, Phi, Y, Phi^v)`.

### <a name="type-datum_hom"></a>`datum_hom`

```sml
type datum_hom = {
  domain : t,
  codomain : t,
  weightMap : (IntInf.int vector, IntInf.int vector) MathMap.hom,
  coweightMap : (IntInf.int vector, IntInf.int vector) MathMap.hom,
  matrix : IntMat.t,
  isIsogeny : bool
}
```

Morphism of root data induced by a lattice homomorphism `phi : X_1 -> X_2` and dual `phi^* : Y_2 -> Y_1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-datum_hom.domain"></a>`domain` | `t` |  |
| <a name="fld-datum_hom.codomain"></a>`codomain` | `t` |  |
| <a name="fld-datum_hom.weightmap"></a>`weightMap` | `(IntInf.int vector, IntInf.int vector) MathMap.hom` |  |
| <a name="fld-datum_hom.coweightmap"></a>`coweightMap` | `(IntInf.int vector, IntInf.int vector) MathMap.hom` |  |
| <a name="fld-datum_hom.matrix"></a>`matrix` | `IntMat.t` |  |
| <a name="fld-datum_hom.isisogeny"></a>`isIsogeny` | `bool` |  |

## Construction and transforms

### <a name="val-fromname"></a>`fromName`

```sml
val fromName : budget -> string * isogeny_type -> t
```

`fromName bdg (text, isog)` builds a root datum from Cartan name `text` (including twisted prefixes like `"2A3"` or `"3D4"`) and `isog`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` on non-crystallographic, invalid, or oversized types.

**Equivalents** Magma V2.30 [`RootDatum`](../str/RootDatum.md).

### <a name="val-fromcartan"></a>`fromCartan`

```sml
val fromCartan : budget -> cartan_t * isogeny_type -> t
```

`fromCartan bdg (c, isog)` builds a split root datum from finite crystallographic `c` and isogeny `isog`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-fromcartanmatrix"></a>`fromCartanMatrix`

```sml
val fromCartanMatrix : budget -> IntMat.t * isogeny_type -> t
```

`fromCartanMatrix bdg (mat, isog)` builds a split root datum from finite Cartan matrix `mat` and isogeny `isog`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-fromrootsandcoroots"></a>`fromRootsAndCoroots`

```sml
val fromRootsAndCoroots : budget -> {simpleRoots : IntMat.t, simpleCoroots : IntMat.t} -> t
```

`fromRootsAndCoroots bdg {simpleRoots, simpleCoroots}` builds a root datum from integral matrices `A, B` with `A * B^T` a finite Cartan matrix.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrootsandcoroots.simpleroots"></a>`simpleRoots` | `IntMat.t` |  |
| <a name="fld-fromrootsandcoroots.simplecoroots"></a>`simpleCoroots` | `IntMat.t` |  |

### <a name="val-twisted"></a>`twisted`

```sml
val twisted : budget -> string * isogeny_type * twist_spec -> t
```

`twisted bdg (text, isog, twist)` constructs a twisted root datum (`2A_n`, `2D_n`, `3D_4`, `2E_6`, `2B_2`, `2G_2`, `2F_4`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `twist` does not preserve the Cartan matrix or isogeny lattice.

**Equivalents** Magma V2.30 `TwistedRootDatum`.

### <a name="val-toral"></a>`toral`

```sml
val toral : int -> t
```

`toral d` constructs the pure `d`\-dimensional toral root datum (rank `0`, dimension `d`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0`.

**Equivalents** Magma V2.30 `ToralRootDatum`.

### <a name="val-extended"></a>`extended`

```sml
val extended : budget -> t * int -> t
```

`extended bdg (rd, toralDim)` extends `rd` by a `toralDim`\-dimensional central torus (e.g., `GL_n` from `SL_n`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `toralDim < 0`.

**Equivalents** Magma V2.30 `ExtendedRootDatum`.

### <a name="val-nonreducedbc"></a>`nonReducedBC`

```sml
val nonReducedBC : budget -> int * isogeny_type -> t
```

`nonReducedBC bdg (n, isog)` builds the non-reduced root datum of type `BC_n` (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `n < 1`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : t * t -> t
```

`directSum (rd1, rd2)` builds the orthogonal direct sum `rd1 (+) rd2`.

**Equivalents** Magma V2.30 `DirectSum`.

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual rd` swaps `(X, Phi)` with `(Y, Phi^v)`, exchanging [`Adjoint`](#con-adjoint) with [`SC`](#con-sc) and `B_n` with `C_n`.

**Equivalents** Magma V2.30 `Dual`.

### <a name="val-toadjoint"></a>`toAdjoint`

```sml
val toAdjoint : t -> t
```

`toAdjoint rd` returns the adjoint root datum in the isogeny class of `rd`.

### <a name="val-tosimplyconnected"></a>`toSimplyConnected`

```sml
val toSimplyConnected : t -> t
```

`toSimplyConnected rd` returns the simply connected root datum in the isogeny class of `rd`.

### <a name="val-subdatum"></a>`subDatum`

```sml
val subDatum : budget -> t * int list -> t
```

`subDatum bdg (rd, rootIndices)` constructs the root subdatum generated by `rootIndices` in the same lattice `X`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

## Inspection, lattices, fundamental group, and twisted invariants

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank rd` returns the semisimple rank (number of simple roots).

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension rd` returns the lattice rank `dim X = dim Y >= rank rd`.

### <a name="val-toralrank"></a>`toralRank`

```sml
val toralRank : t -> int
```

`toralRank rd` returns the central torus rank `dimension rd - rank rd`.

### <a name="val-cartan"></a>`cartan`

```sml
val cartan : t -> cartan_t
```

`cartan rd` returns the underlying [`CARTAN.t`](../sig/CARTAN.md#type-t) descriptor of `rd`.

### <a name="val-cartanname"></a>`cartanName`

```sml
val cartanName : t -> cartan_name
```

`cartanName rd` returns the canonical [`CARTAN.cartan_name`](../sig/CARTAN.md#type-cartan_name) (including twist metadata).

### <a name="val-cartanmatrix"></a>`cartanMatrix`

```sml
val cartanMatrix : t -> IntMat.t
```

`cartanMatrix rd` returns the integral Cartan matrix `simpleRoots * simpleCoroots^T`.

### <a name="val-rootsystem"></a>`rootSystem`

```sml
val rootSystem : t -> root_sys
```

`rootSystem rd` extracts the underlying crystallographic [`ROOT_SYS.t`](../sig/ROOT_SYS.md#type-t).

### <a name="val-isogenytype"></a>`isogenyType`

```sml
val isogenyType : t -> isogeny_type
```

`isogenyType rd` returns the [`isogeny_type`](#type-isogeny_type) classification of `rd`.

**Equivalents** Magma V2.30 `IsogenyType`.

### <a name="val-isadjoint"></a>`isAdjoint`

```sml
val isAdjoint : t -> bool
```

`isAdjoint rd` returns `true` iff `X` equals the root lattice `Q(Phi)` (on the semisimple part).

**Equivalents** Magma V2.30 `IsAdjoint`.

### <a name="val-issimplyconnected"></a>`isSimplyConnected`

```sml
val isSimplyConnected : t -> bool
```

`isSimplyConnected rd` returns `true` iff `X` equals the full weight lattice `P(Phi)`.

**Equivalents** Magma V2.30 `IsSimplyConnected`.

### <a name="val-issemisimple"></a>`isSemisimple`

```sml
val isSemisimple : t -> bool
```

`isSemisimple rd` returns `true` iff `rank rd = dimension rd`.

### <a name="val-isirreducible"></a>`isIrreducible`

```sml
val isIrreducible : t -> bool
```

`isIrreducible rd` returns `true` iff `rd` has positive rank and a single irreducible component.

### <a name="val-isreduced"></a>`isReduced`

```sml
val isReduced : t -> bool
```

`isReduced rd` returns `true` iff `rd` is reduced (`false` for `BC_n`).

**Equivalents** Magma V2.30 `IsReduced`.

### <a name="val-issplit"></a>`isSplit`

```sml
val isSplit : t -> bool
```

`isSplit rd` returns `true` iff `twistSpec rd = Split`.

### <a name="val-istwisted"></a>`isTwisted`

```sml
val isTwisted : t -> bool
```

`isTwisted rd` returns `true` iff `twistSpec rd` is non-trivial.

**Equivalents** Magma V2.30 `IsTwisted`.

### <a name="val-twistspec"></a>`twistSpec`

```sml
val twistSpec : t -> twist_spec
```

`twistSpec rd` returns the twist descriptor ([`Split`](#con-split) or [`Twisted`](#con-twisted)).

### <a name="val-twistorder"></a>`twistOrder`

```sml
val twistOrder : t -> int
```

`twistOrder rd` returns `1` for split data, or `2`/`3` for twisted data.

### <a name="val-twistedrank"></a>`twistedRank`

```sml
val twistedRank : t -> int
```

`twistedRank rd` returns the number of twist orbits of simple roots (relative rank).

### <a name="val-twistedorbits"></a>`twistedOrbits`

```sml
val twistedOrbits : t -> int list list
```

`twistedOrbits rd` partitions simple root indices `1..rank rd` into orbits of the twist automorphism.

### <a name="val-simpleroots"></a>`simpleRoots`

```sml
val simpleRoots : t -> IntMat.t
```

`simpleRoots rd` returns the integral `rank x dimension` matrix of simple roots in `X`.

### <a name="val-simplecoroots"></a>`simpleCoroots`

```sml
val simpleCoroots : t -> IntMat.t
```

`simpleCoroots rd` returns the integral `rank x dimension` matrix of simple coroots in `Y`.

### <a name="val-numposroots"></a>`numPosRoots`

```sml
val numPosRoots : t -> int
```

`numPosRoots rd` returns the count `N` of positive roots.

### <a name="val-numroots"></a>`numRoots`

```sml
val numRoots : t -> int
```

`numRoots rd` returns `2 * numPosRoots rd`.

### <a name="val-roots"></a>`roots`

```sml
val roots : t -> IntInf.int vector vector
```

`roots rd` returns all integral root vectors in `X`.

### <a name="val-coroots"></a>`coroots`

```sml
val coroots : t -> IntInf.int vector vector
```

`coroots rd` returns all integral coroot vectors in `Y`.

### <a name="val-fundamentalgroup"></a>`fundamentalGroup`

```sml
val fundamentalGroup : t -> AbelianGroup.t
```

`fundamentalGroup rd` computes the algebraic fundamental group `P(Phi) / X` as a finite [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

**Equivalents** Magma V2.30 `FundamentalGroup`.

### <a name="val-isogenygroup"></a>`isogenyGroup`

```sml
val isogenyGroup : t -> AbelianGroup.t
```

`isogenyGroup rd` computes the isogeny quotient `X / Z*Phi` as an [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

**Equivalents** Magma V2.30 `IsogenyGroup`.

### <a name="val-coisogenygroup"></a>`coisogenyGroup`

```sml
val coisogenyGroup : t -> AbelianGroup.t
```

`coisogenyGroup rd` computes the coisogeny quotient `Y / Z*Phi^v` (isomorphic to the center) as an [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

**Equivalents** Magma V2.30 `CoisogenyGroup`.

### <a name="val-lieconstantn"></a>`lieConstantN`

```sml
val lieConstantN : t * int * int -> IntInf.int
```

`lieConstantN (rd, i, j)` returns the Chevalley structure constant `N_{alpha_i, alpha_j}` for root indices `i, j`.

### <a name="val-chevalleysign"></a>`chevalleySign`

```sml
val chevalleySign : t * int * int -> int
```

`chevalleySign (rd, i, j)` returns the canonical Chevalley commutator base sign in `{~1, 0, 1}`.

## Morphisms and isomorphisms (\`MathMap\`)

### <a name="val-homfrommatrix"></a>`homFromMatrix`

```sml
val homFromMatrix : t * t * IntMat.t -> datum_hom
```

`homFromMatrix (src, dst, mat)` validates lattice matrix `mat : X_src -> X_dst` and builds a root datum morphism.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `mat` does not preserve roots/coroots.

### <a name="val-identityhom"></a>`identityHom`

```sml
val identityHom : t -> datum_hom
```

`identityHom rd` returns the identity morphism on `rd`.

### <a name="val-composehom"></a>`composeHom`

```sml
val composeHom : datum_hom * datum_hom -> datum_hom
```

`composeHom (h1, h2)` composes root datum morphisms `h1 : A -> B` and `h2 : B -> C` in diagrammatic order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if codomain of `h1` differs from domain of `h2`.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic : t * t -> datum_hom option
```

`isIsomorphic (rd1, rd2)` decides isomorphism of root data, returning `SOME isoHom` if isomorphic else `NONE`.

**Equivalents** Magma V2.30 `IsIsomorphic`.

### <a name="val-isisogenous"></a>`isIsogenous`

```sml
val isIsogenous : t * t -> datum_hom option
```

`isIsogenous (rd1, rd2)` decides isogeny of root data, returning `SOME isogHom` if isogenous else `NONE`.

**Equivalents** Magma V2.30 `IsIsogenous`.

---

<sub>Generated by runedoc from lib/math/lie/root\_datum\_sig.sml; do not edit.</sub>
