# signature ROOT_SYS

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **ROOT_SYS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 74 of 74 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/root\_sys\_sig.sml](../../../../../lib/math/lie/root_sys_sig.sml) |

## Synopsis

```sml
signature ROOT_SYS
structure RootSys :> ROOT_SYS where type cartan_t = Cartan.t and type cartan_name = Cartan.cartan_name
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RootSys`](../str/RootSys.md) | Finite crystallographic and non-crystallographic root systems (`H106`) over `Q`, real cyclotomic subfields, and `AlgClosure`. | [lib/math/lie/root\_sys.sml](../../../../../lib/math/lie/root_sys.sml) |

Finite crystallographic and non-crystallographic root systems (`H106`) over
`Q`, real cyclotomic subfields, and [`AlgClosure`](../../algebra/str/AlgClosure.md).

Generates exact roots and coroots (including non-crystallographic `H_3`,
`H_4`, `I_2(m)` over exact cyclotomic numbers with zero `lib/math/nf`
dependency), positive/negative/simple roots, heights, extraspecial signs,
simple reflections, root/weight/coroot/coweight lattices, Weyl orbits, and
dominance reduction.

**Equivalents** Magma V2.30 `H106` (`Root Systems`), `RootSystem`,
`SimpleRoots`, `SimpleCoroots`, `PositiveRoots`, `NegativeRoots`, `Roots`,
`Coroots`, `RootHeight`, `RootPosition`, `HighestRoot`, `ExtraspecialPairs`,
`LieConstant_N`, `SimpleReflectionMatrices`, `SimpleReflectionPermutations`,
`CoxeterForm`, `DominantWeight`, `WeightOrbit`, `Dual`; GAP 4.12.1
`RootSystem`.

## Contents

[Types](#types) &middot;
[Construction and structural transforms](#construction-and-structural-transforms) &middot;
[Basic invariants and root/coroot access](#basic-invariants-and-rootcoroot-access) &middot;
[Heights, root strings, extraspecial signs, and Coxeter form](#heights-root-strings-extraspecial-signs-and-coxeter-form) &middot;
[Reflections, lattices, Weyl orbits, and dominance reduction](#reflections-lattices-weyl-orbits-and-dominance-reduction)

## Interface

<pre>
signature ROOT_SYS =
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
  type <a href="#type-cartan_t">cartan_t</a>
  type <a href="#type-cartan_name">cartan_name</a>
  datatype <a href="#type-scalar_domain">scalar_domain</a> =
      <a href="#con-rationaldomain">RationalDomain</a>
    | <a href="#con-cyclotomicdomain">CyclotomicDomain</a>
    | <a href="#con-algclosuredomain">AlgClosureDomain</a>
  type <a href="#type-root_info">root_info</a> = {
    <a href="#fld-root_info.index">index</a> : int,
    <a href="#fld-root_info.rootcoords">rootCoords</a> : Rational.t vector,
    <a href="#fld-root_info.corootcoords">corootCoords</a> : Rational.t vector,
    <a href="#fld-root_info.simplecoords">simpleCoords</a> : Rational.t vector,
    <a href="#fld-root_info.height">height</a> : IntInf.int,
    <a href="#fld-root_info.ispositive">isPositive</a> : bool,
    <a href="#fld-root_info.issimple">isSimple</a> : bool,
    <a href="#fld-root_info.isshort">isShort</a> : bool,
    <a href="#fld-root_info.islong">isLong</a> : bool
  }
  type <a href="#type-root_string">root_string</a> = {
    <a href="#fld-root_string.p">p</a> : int,
    <a href="#fld-root_string.q">q</a> : int,
    <a href="#fld-root_string.indices">indices</a> : int list
  }
  type <a href="#type-t">t</a>
  val <a href="#val-fromcartan">fromCartan</a> : budget -&gt; cartan_t -&gt; t
  val <a href="#val-fromname">fromName</a> : budget -&gt; string -&gt; t
  val <a href="#val-fromcartanmatrix">fromCartanMatrix</a> : budget -&gt; IntMat.t -&gt; t
  val <a href="#val-fromrootsandcoroots">fromRootsAndCoroots</a> : budget -&gt; {<a href="#fld-fromrootsandcoroots.simpleroots">simpleRoots</a> : RatMat.t, <a href="#fld-fromrootsandcoroots.simplecoroots">simpleCoroots</a> : RatMat.t} -&gt; t
  val <a href="#val-fromcyclotomicroots">fromCyclotomicRoots</a> :
      budget -&gt; {<a href="#fld-fromcyclotomicroots.simpleroots">simpleRoots</a> : cyc_val MatCtx.mat, <a href="#fld-fromcyclotomicroots.simplecoroots">simpleCoroots</a> : cyc_val MatCtx.mat} -&gt; t
  val <a href="#val-directsum">directSum</a> : t * t -&gt; t
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-subsystem">subSystem</a> : budget -&gt; t * int list -&gt; t
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-cartan">cartan</a> : t -&gt; cartan_t
  val <a href="#val-cartanname">cartanName</a> : t -&gt; cartan_name
  val <a href="#val-cartanmatrix">cartanMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-coxetermatrix">coxeterMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-scalardomain">scalarDomain</a> : t -&gt; scalar_domain
  val <a href="#val-iscrystallographic">isCrystallographic</a> : t -&gt; bool
  val <a href="#val-isirreducible">isIrreducible</a> : t -&gt; bool
  val <a href="#val-isreduced">isReduced</a> : t -&gt; bool
  val <a href="#val-numposroots">numPosRoots</a> : t -&gt; int
  val <a href="#val-numroots">numRoots</a> : t -&gt; int
  val <a href="#val-simpleroots">simpleRoots</a> : t -&gt; RatMat.t
  val <a href="#val-simplecoroots">simpleCoroots</a> : t -&gt; RatMat.t
  val <a href="#val-simplerootscyc">simpleRootsCyc</a> : t -&gt; cyc_val MatCtx.mat
  val <a href="#val-simplecorootscyc">simpleCorootsCyc</a> : t -&gt; cyc_val MatCtx.mat
  val <a href="#val-simplerootsalgclosure">simpleRootsAlgClosure</a> : t -&gt; Rational.t AlgClosure.closure * Rational.t AlgClosure.elt MatCtx.mat
  val <a href="#val-roots">roots</a> : t -&gt; Rational.t vector vector
  val <a href="#val-rootscyc">rootsCyc</a> : t -&gt; cyc_val vector vector
  val <a href="#val-coroots">coroots</a> : t -&gt; Rational.t vector vector
  val <a href="#val-corootscyc">corootsCyc</a> : t -&gt; cyc_val vector vector
  val <a href="#val-positiveroots">positiveRoots</a> : t -&gt; Rational.t vector vector
  val <a href="#val-negativeroots">negativeRoots</a> : t -&gt; Rational.t vector vector
  val <a href="#val-rootinfo">rootInfo</a> : t * int -&gt; root_info
  val <a href="#val-rootposition">rootPosition</a> : t * Rational.t vector -&gt; int option
  val <a href="#val-rootpositioncyc">rootPositionCyc</a> : t * cyc_val vector -&gt; int option
  val <a href="#val-rootheight">rootHeight</a> : t * int -&gt; IntInf.int
  val <a href="#val-highestrootindex">highestRootIndex</a> : t -&gt; int option
  val <a href="#val-highestshortrootindex">highestShortRootIndex</a> : t -&gt; int option
  val <a href="#val-ispositiveroot">isPositiveRoot</a> : t * int -&gt; bool
  val <a href="#val-negaterootindex">negateRootIndex</a> : t * int -&gt; int
  val <a href="#val-sumrootindex">sumRootIndex</a> : t * int * int -&gt; int option
  val <a href="#val-rootstring">rootString</a> : t * int * int -&gt; root_string
  val <a href="#val-extraspecialpairs">extraspecialPairs</a> : t -&gt; (int * int) vector
  val <a href="#val-extraspecialsign">extraspecialSign</a> : t * int * int -&gt; int
  val <a href="#val-lieconstantn">lieConstantN</a> : t * int * int -&gt; IntInf.int
  val <a href="#val-coxeterform">coxeterForm</a> : t -&gt; RatMat.t
  val <a href="#val-rootnorm">rootNorm</a> : t * int -&gt; Rational.t
  val <a href="#val-isshortroot">isShortRoot</a> : t * int -&gt; bool
  val <a href="#val-islongroot">isLongRoot</a> : t * int -&gt; bool
  val <a href="#val-simplereflectionmatrix">simpleReflectionMatrix</a> : t * int -&gt; RatMat.t
  val <a href="#val-simplereflectionmatrixcyc">simpleReflectionMatrixCyc</a> : t * int -&gt; cyc_val MatCtx.mat
  val <a href="#val-reflectionmatrix">reflectionMatrix</a> : t * int -&gt; RatMat.t
  val <a href="#val-reflectionperm">reflectionPerm</a> : t * int -&gt; Perm.t
  val <a href="#val-simplereflectionperms">simpleReflectionPerms</a> : t -&gt; Perm.t vector
  val <a href="#val-reflectroot">reflectRoot</a> : t * int * Rational.t vector -&gt; Rational.t vector
  val <a href="#val-reflectweight">reflectWeight</a> : t * int * Rational.t vector -&gt; Rational.t vector
  val <a href="#val-rootlatticebasis">rootLatticeBasis</a> : t -&gt; RatMat.t
  val <a href="#val-corootlatticebasis">corootLatticeBasis</a> : t -&gt; RatMat.t
  val <a href="#val-weightlatticebasis">weightLatticeBasis</a> : t -&gt; RatMat.t
  val <a href="#val-coweightlatticebasis">coweightLatticeBasis</a> : t -&gt; RatMat.t
  val <a href="#val-roottoweightcoords">rootToWeightCoords</a> : t * Rational.t vector -&gt; Rational.t vector
  val <a href="#val-weighttorootcoords">weightToRootCoords</a> : t * Rational.t vector -&gt; Rational.t vector
  val <a href="#val-isdominantweight">isDominantWeight</a> : t * Rational.t vector -&gt; bool
  val <a href="#val-dominantweight">dominantWeight</a> : t * Rational.t vector -&gt; {<a href="#fld-dominantweight.dominant">dominant</a> : Rational.t vector, <a href="#fld-dominantweight.word">word</a> : int vector}
  val <a href="#val-weylorbit">weylOrbit</a> : budget -&gt; t * Rational.t vector -&gt; (Rational.t vector list, Rational.t vector list) MathError.decision
  val <a href="#val-weylorbitsize">weylOrbitSize</a> : t * Rational.t vector -&gt; IntInf.int
  val <a href="#val-halfsumposroots">halfSumPosRoots</a> : t -&gt; Rational.t vector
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

### <a name="type-cyc_val"></a>`cyc_val`

```sml
type cyc_val = {
  conductor : int,
  coeffs : Rational.t vector
}
```

Exact cyclotomic number in `Q(zeta_conductor)` reduced modulo `Phi_conductor(x)`, matching [`CHAR_TABLE.cyc_val`](../../rep/sig/CHAR_TABLE.md#type-cyc_val).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cyc_val.conductor"></a>`conductor` | `int` |  |
| <a name="fld-cyc_val.coeffs"></a>`coeffs` | `Rational.t vector` |  |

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

### <a name="type-scalar_domain"></a>`scalar_domain`

```sml
datatype scalar_domain =
    RationalDomain
  | CyclotomicDomain
  | AlgClosureDomain
```

Scalar field domain used for root/coroot coordinates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rationaldomain"></a>`RationalDomain` |  | Exact `Q` coordinates (all crystallographic root systems). |
| <a name="con-cyclotomicdomain"></a>`CyclotomicDomain` |  | Real cyclotomic subfield `Q(zeta_m)` (`H_3`, `H_4`, `I_2(m)`). |
| <a name="con-algclosuredomain"></a>`AlgClosureDomain` |  | Constructive `AlgClosure` representation. |

### <a name="type-root_info"></a>`root_info`

```sml
type root_info = {
  index : int,
  rootCoords : Rational.t vector,
  corootCoords : Rational.t vector,
  simpleCoords : Rational.t vector,
  height : IntInf.int,
  isPositive : bool,
  isSimple : bool,
  isShort : bool,
  isLong : bool
}
```

Metadata for a single root indexed in `0 .. 2*numPosRoots - 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-root_info.index"></a>`index` | `int` | 0-based root index (`0..rank-1` simple, `0..N-1` positive, `N..2N-1` negative). |
| <a name="fld-root_info.rootcoords"></a>`rootCoords` | `Rational.t vector` | Ambient root coordinates (empty if non-crystallographic). |
| <a name="fld-root_info.corootcoords"></a>`corootCoords` | `Rational.t vector` | Ambient coroot coordinates (empty if non-crystallographic). |
| <a name="fld-root_info.simplecoords"></a>`simpleCoords` | `Rational.t vector` | Coordinates in the simple-root basis. |
| <a name="fld-root_info.height"></a>`height` | `IntInf.int` | Sum of simple-root coordinates (`> 0` for positive roots). |
| <a name="fld-root_info.ispositive"></a>`isPositive` | `bool` | `true` iff `index < numPosRoots`. |
| <a name="fld-root_info.issimple"></a>`isSimple` | `bool` | `true` iff `0 <= index < rank`. |
| <a name="fld-root_info.isshort"></a>`isShort` | `bool` | `true` iff root has minimal squared length in its component. |
| <a name="fld-root_info.islong"></a>`isLong` | `bool` | `true` iff root has maximal squared length in its component. |

### <a name="type-root_string"></a>`root_string`

```sml
type root_string = {
  p : int,
  q : int,
  indices : int list
}
```

Root string `beta - p*alpha, ..., beta + q*alpha` through `beta` in direction `alpha`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-root_string.p"></a>`p` | `int` | Maximal non-negative integer `p` with `beta - p*alpha` a root. |
| <a name="fld-root_string.q"></a>`q` | `int` | Maximal non-negative integer `q` with `beta + q*alpha` a root. |
| <a name="fld-root_string.indices"></a>`indices` | `int list` | Ordered root indices from `beta - p*alpha` to `beta + q*alpha`. |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable finite root system `(V, Phi, V^*, Phi^v)`.

## Construction and structural transforms

### <a name="val-fromcartan"></a>`fromCartan`

```sml
val fromCartan : budget -> cartan_t -> t
```

`fromCartan bdg c` constructs the canonical root system for finite Coxeter/Cartan system `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `c` is infinite or exceeds `#maxRoots bdg`.

**Equivalents** Magma V2.30 `RootSystem`.

### <a name="val-fromname"></a>`fromName`

```sml
val fromName : budget -> string -> t
```

`fromName bdg text` parses finite Cartan name `text` and builds its root system.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` on invalid, infinite, or oversized types.

**Equivalents** Magma V2.30 `RootSystem`.

### <a name="val-fromcartanmatrix"></a>`fromCartanMatrix`

```sml
val fromCartanMatrix : budget -> IntMat.t -> t
```

`fromCartanMatrix bdg mat` constructs the crystallographic root system with Cartan matrix `mat`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `mat` is not a finite Cartan matrix.

### <a name="val-fromrootsandcoroots"></a>`fromRootsAndCoroots`

```sml
val fromRootsAndCoroots : budget -> {simpleRoots : RatMat.t, simpleCoroots : RatMat.t} -> t
```

`fromRootsAndCoroots bdg {simpleRoots, simpleCoroots}` builds a rational root system from simple root/coroot row matrices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` if pairing is not a finite Cartan matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrootsandcoroots.simpleroots"></a>`simpleRoots` | `RatMat.t` |  |
| <a name="fld-fromrootsandcoroots.simplecoroots"></a>`simpleCoroots` | `RatMat.t` |  |

### <a name="val-fromcyclotomicroots"></a>`fromCyclotomicRoots`

```sml
val fromCyclotomicRoots :
    budget -> {simpleRoots : cyc_val MatCtx.mat, simpleCoroots : cyc_val MatCtx.mat} -> t
```

`fromCyclotomicRoots bdg {simpleRoots, simpleCoroots}` builds a root system over exact cyclotomic scalars (for `H_3`, `H_4`, `I_2(m)`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` if the generated system is not finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcyclotomicroots.simpleroots"></a>`simpleRoots` | `cyc_val MatCtx.mat` |  |
| <a name="fld-fromcyclotomicroots.simplecoroots"></a>`simpleCoroots` | `cyc_val MatCtx.mat` |  |

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : t * t -> t
```

`directSum (r1, r2)` builds the orthogonal direct sum root system `r1 (+) r2`.

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual r` returns the dual root system swapping roots and coroots.

**Equivalents** Magma V2.30 `Dual`.

### <a name="val-subsystem"></a>`subSystem`

```sml
val subSystem : budget -> t * int list -> t
```

`subSystem bdg (r, rootIndices)` constructs the closed root subsystem generated by `rootIndices`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` on out-of-range indices or oversized closure.

## Basic invariants and root/coroot access

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank r` returns the semisimple rank (number of simple roots).

**Equivalents** Magma V2.30 [`Rank`](../../../collections/str/Rank.md).

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension r` returns the ambient space dimension (`>= rank r`).

**Equivalents** Magma V2.30 `Dimension`.

### <a name="val-cartan"></a>`cartan`

```sml
val cartan : t -> cartan_t
```

`cartan r` returns the underlying [`CARTAN.t`](../sig/CARTAN.md#type-t) descriptor of `r`.

### <a name="val-cartanname"></a>`cartanName`

```sml
val cartanName : t -> cartan_name
```

`cartanName r` returns the canonical [`CARTAN.cartan_name`](../sig/CARTAN.md#type-cartan_name) of `r`.

### <a name="val-cartanmatrix"></a>`cartanMatrix`

```sml
val cartanMatrix : t -> IntMat.t
```

`cartanMatrix r` returns the integral Cartan matrix of crystallographic `r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r` is non-crystallographic.

### <a name="val-coxetermatrix"></a>`coxeterMatrix`

```sml
val coxeterMatrix : t -> IntMat.t
```

`coxeterMatrix r` returns the Coxeter matrix of `r`.

### <a name="val-scalardomain"></a>`scalarDomain`

```sml
val scalarDomain : t -> scalar_domain
```

`scalarDomain r` returns whether `r` lives over `Q`, real cyclotomics, or [`AlgClosure`](../../algebra/str/AlgClosure.md).

### <a name="val-iscrystallographic"></a>`isCrystallographic`

```sml
val isCrystallographic : t -> bool
```

`isCrystallographic r` returns `true` iff all root-coroot pairings are integers.

### <a name="val-isirreducible"></a>`isIrreducible`

```sml
val isIrreducible : t -> bool
```

`isIrreducible r` returns `true` iff `r` is connected and has positive rank.

### <a name="val-isreduced"></a>`isReduced`

```sml
val isReduced : t -> bool
```

`isReduced r` returns `true` iff `2 * alpha` is never a root for any root `alpha`.

### <a name="val-numposroots"></a>`numPosRoots`

```sml
val numPosRoots : t -> int
```

`numPosRoots r` returns the count `N` of positive roots of `r`.

**Equivalents** Magma V2.30 `NumPosRoots`.

### <a name="val-numroots"></a>`numRoots`

```sml
val numRoots : t -> int
```

`numRoots r` returns the total root count `2 * numPosRoots r`.

### <a name="val-simpleroots"></a>`simpleRoots`

```sml
val simpleRoots : t -> RatMat.t
```

`simpleRoots r` returns the `rank x dimension` rational matrix of simple roots.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r` is non-crystallographic; use [`simpleRootsCyc`](#val-simplerootscyc) instead.

**Equivalents** Magma V2.30 `SimpleRoots`.

### <a name="val-simplecoroots"></a>`simpleCoroots`

```sml
val simpleCoroots : t -> RatMat.t
```

`simpleCoroots r` returns the `rank x dimension` rational matrix of simple coroots.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r` is non-crystallographic; use [`simpleCorootsCyc`](#val-simplecorootscyc) instead.

**Equivalents** Magma V2.30 `SimpleCoroots`.

### <a name="val-simplerootscyc"></a>`simpleRootsCyc`

```sml
val simpleRootsCyc : t -> cyc_val MatCtx.mat
```

`simpleRootsCyc r` returns the `rank x dimension` cyclotomic matrix of simple roots (supports `H_3`, `H_4`, `I_2(m)`).

### <a name="val-simplecorootscyc"></a>`simpleCorootsCyc`

```sml
val simpleCorootsCyc : t -> cyc_val MatCtx.mat
```

`simpleCorootsCyc r` returns the `rank x dimension` cyclotomic matrix of simple coroots.

### <a name="val-simplerootsalgclosure"></a>`simpleRootsAlgClosure`

```sml
val simpleRootsAlgClosure : t -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt MatCtx.mat
```

`simpleRootsAlgClosure r` embeds the simple roots into an exact `Rational.t AlgClosure.closure`.

### <a name="val-roots"></a>`roots`

```sml
val roots : t -> Rational.t vector vector
```

`roots r` returns all `2 * N` rational roots (`0..rank-1` simple, `0..N-1` positive, `N..2N-1` negatives).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r` is non-crystallographic.

**Equivalents** Magma V2.30 `Roots`.

### <a name="val-rootscyc"></a>`rootsCyc`

```sml
val rootsCyc : t -> cyc_val vector vector
```

`rootsCyc r` returns all `2 * N` roots as exact cyclotomic vectors.

### <a name="val-coroots"></a>`coroots`

```sml
val coroots : t -> Rational.t vector vector
```

`coroots r` returns all `2 * N` rational coroots aligned with `roots r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r` is non-crystallographic.

**Equivalents** Magma V2.30 `Coroots`.

### <a name="val-corootscyc"></a>`corootsCyc`

```sml
val corootsCyc : t -> cyc_val vector vector
```

`corootsCyc r` returns all `2 * N` coroots as exact cyclotomic vectors.

### <a name="val-positiveroots"></a>`positiveRoots`

```sml
val positiveRoots : t -> Rational.t vector vector
```

`positiveRoots r` returns the `N` positive rational roots.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r` is non-crystallographic.

**Equivalents** Magma V2.30 `PositiveRoots`.

### <a name="val-negativeroots"></a>`negativeRoots`

```sml
val negativeRoots : t -> Rational.t vector vector
```

`negativeRoots r` returns the `N` negative rational roots.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r` is non-crystallographic.

**Equivalents** Magma V2.30 `NegativeRoots`.

## Heights, root strings, extraspecial signs, and Coxeter form

### <a name="val-rootinfo"></a>`rootInfo`

```sml
val rootInfo : t * int -> root_info
```

`rootInfo (r, idx)` returns full metadata for 0-based root index `idx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx < 0` or `idx >= numRoots r`.

### <a name="val-rootposition"></a>`rootPosition`

```sml
val rootPosition : t * Rational.t vector -> int option
```

`rootPosition (r, v)` returns `SOME idx` if rational vector `v` is a root of `r`, else `NONE`.

**Equivalents** Magma V2.30 `RootPosition`.

### <a name="val-rootpositioncyc"></a>`rootPositionCyc`

```sml
val rootPositionCyc : t * cyc_val vector -> int option
```

`rootPositionCyc (r, v)` returns `SOME idx` if cyclotomic vector `v` is a root of `r`, else `NONE`.

### <a name="val-rootheight"></a>`rootHeight`

```sml
val rootHeight : t * int -> IntInf.int
```

`rootHeight (r, idx)` returns the integer height of root `idx` (valid for crystallographic `r`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx` is out of range or `r` is non-crystallographic.

**Equivalents** Magma V2.30 `RootHeight`.

### <a name="val-highestrootindex"></a>`highestRootIndex`

```sml
val highestRootIndex : t -> int option
```

`highestRootIndex r` returns `SOME idx` of the highest root for irreducible crystallographic `r`, else `NONE`.

### <a name="val-highestshortrootindex"></a>`highestShortRootIndex`

```sml
val highestShortRootIndex : t -> int option
```

`highestShortRootIndex r` returns `SOME idx` of the highest short root for irreducible crystallographic `r`, else `NONE`.

### <a name="val-ispositiveroot"></a>`isPositiveRoot`

```sml
val isPositiveRoot : t * int -> bool
```

`isPositiveRoot (r, idx)` returns `true` iff `0 <= idx < numPosRoots r`.

### <a name="val-negaterootindex"></a>`negateRootIndex`

```sml
val negateRootIndex : t * int -> int
```

`negateRootIndex (r, idx)` returns the index of `-alpha_idx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx` is out of range.

### <a name="val-sumrootindex"></a>`sumRootIndex`

```sml
val sumRootIndex : t * int * int -> int option
```

`sumRootIndex (r, i, j)` returns `SOME k` iff `alpha_i + alpha_j = alpha_k` is a root.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` or `j` is out of range.

### <a name="val-rootstring"></a>`rootString`

```sml
val rootString : t * int * int -> root_string
```

`rootString (r, alphaIdx, betaIdx)` computes the `alpha`\-root string through `beta`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either index is out of range or `r` is non-crystallographic.

### <a name="val-extraspecialpairs"></a>`extraspecialPairs`

```sml
val extraspecialPairs : t -> (int * int) vector
```

`extraspecialPairs r` returns minimal-index extraspecial pairs `(i, j)` for every non-simple positive root.

**Equivalents** Magma V2.30 `ExtraspecialPairs`.

### <a name="val-extraspecialsign"></a>`extraspecialSign`

```sml
val extraspecialSign : t * int * int -> int
```

`extraspecialSign (r, i, j)` returns canonical Chevalley extraspecial sign in `{~1, 0, 1}` for `(alpha_i, alpha_j)`.

### <a name="val-lieconstantn"></a>`lieConstantN`

```sml
val lieConstantN : t * int * int -> IntInf.int
```

`lieConstantN (r, i, j)` returns the Chevalley structure constant `N_{alpha_i, alpha_j}` (`0` if sum not a root).

**Equivalents** Magma V2.30 `LieConstant_N`.

### <a name="val-coxeterform"></a>`coxeterForm`

```sml
val coxeterForm : t -> RatMat.t
```

`coxeterForm r` returns a Weyl-invariant positive-definite symmetric Gram matrix on root space.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r` is non-crystallographic.

**Equivalents** Magma V2.30 `CoxeterForm`.

### <a name="val-rootnorm"></a>`rootNorm`

```sml
val rootNorm : t * int -> Rational.t
```

`rootNorm (r, idx)` returns the squared length of root `idx` under `coxeterForm r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx` is out of range or `r` is non-crystallographic.

### <a name="val-isshortroot"></a>`isShortRoot`

```sml
val isShortRoot : t * int -> bool
```

`isShortRoot (r, idx)` returns `true` iff root `idx` has minimal squared length in its irreducible component.

### <a name="val-islongroot"></a>`isLongRoot`

```sml
val isLongRoot : t * int -> bool
```

`isLongRoot (r, idx)` returns `true` iff root `idx` has maximal squared length in its irreducible component.

## Reflections, lattices, Weyl orbits, and dominance reduction

### <a name="val-simplereflectionmatrix"></a>`simpleReflectionMatrix`

```sml
val simpleReflectionMatrix : t * int -> RatMat.t
```

`simpleReflectionMatrix (r, i)` returns the rational reflection matrix `s_i` (`1 <= i <= rank r`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range or `r` is non-crystallographic.

**Equivalents** Magma V2.30 `SimpleReflectionMatrices`.

### <a name="val-simplereflectionmatrixcyc"></a>`simpleReflectionMatrixCyc`

```sml
val simpleReflectionMatrixCyc : t * int -> cyc_val MatCtx.mat
```

`simpleReflectionMatrixCyc (r, i)` returns the cyclotomic reflection matrix `s_i` (`1 <= i <= rank r`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

### <a name="val-reflectionmatrix"></a>`reflectionMatrix`

```sml
val reflectionMatrix : t * int -> RatMat.t
```

`reflectionMatrix (r, idx)` returns the rational reflection matrix `s_{alpha_idx}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx` is out of range or `r` is non-crystallographic.

### <a name="val-reflectionperm"></a>`reflectionPerm`

```sml
val reflectionPerm : t * int -> Perm.t
```

`reflectionPerm (r, idx)` returns the right-action permutation of `s_{alpha_idx}` on `{1, ..., numRoots r}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx` is out of range.

### <a name="val-simplereflectionperms"></a>`simpleReflectionPerms`

```sml
val simpleReflectionPerms : t -> Perm.t vector
```

`simpleReflectionPerms r` returns the `rank r` simple reflection permutations on `{1, ..., numRoots r}`.

**Equivalents** Magma V2.30 `SimpleReflectionPermutations`.

### <a name="val-reflectroot"></a>`reflectRoot`

```sml
val reflectRoot : t * int * Rational.t vector -> Rational.t vector
```

`reflectRoot (r, i, v)` applies simple reflection `s_i` (`1 <= i <= rank r`) to root-space vector `v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch`.

### <a name="val-reflectweight"></a>`reflectWeight`

```sml
val reflectWeight : t * int * Rational.t vector -> Rational.t vector
```

`reflectWeight (r, i, w)` applies simple reflection `s_i` (`1 <= i <= rank r`) to fundamental-weight vector `w`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch`.

### <a name="val-rootlatticebasis"></a>`rootLatticeBasis`

```sml
val rootLatticeBasis : t -> RatMat.t
```

`rootLatticeBasis r` returns the basis matrix of the root lattice `Q(Phi)` in ambient coordinates.

### <a name="val-corootlatticebasis"></a>`corootLatticeBasis`

```sml
val corootLatticeBasis : t -> RatMat.t
```

`corootLatticeBasis r` returns the basis matrix of the coroot lattice `Q(Phi^v)`.

### <a name="val-weightlatticebasis"></a>`weightLatticeBasis`

```sml
val weightLatticeBasis : t -> RatMat.t
```

`weightLatticeBasis r` returns the basis matrix of the fundamental weight lattice `P(Phi)`.

### <a name="val-coweightlatticebasis"></a>`coweightLatticeBasis`

```sml
val coweightLatticeBasis : t -> RatMat.t
```

`coweightLatticeBasis r` returns the basis matrix of the fundamental coweight lattice `P(Phi^v)`.

### <a name="val-roottoweightcoords"></a>`rootToWeightCoords`

```sml
val rootToWeightCoords : t * Rational.t vector -> Rational.t vector
```

`rootToWeightCoords (r, v)` converts simple-root coordinates `v` into fundamental-weight coordinates.

### <a name="val-weighttorootcoords"></a>`weightToRootCoords`

```sml
val weightToRootCoords : t * Rational.t vector -> Rational.t vector
```

`weightToRootCoords (r, w)` converts fundamental-weight coordinates `w` into simple-root coordinates.

### <a name="val-isdominantweight"></a>`isDominantWeight`

```sml
val isDominantWeight : t * Rational.t vector -> bool
```

`isDominantWeight (r, w)` returns `true` iff every coordinate of fundamental-weight vector `w` is non-negative.

### <a name="val-dominantweight"></a>`dominantWeight`

```sml
val dominantWeight : t * Rational.t vector -> {dominant : Rational.t vector, word : int vector}
```

`dominantWeight (r, w)` reduces fundamental-weight vector `w` to its unique dominant Weyl-orbit representative with reduced 1-based word.

**Equivalents** Magma V2.30 `DominantWeight`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dominantweight.dominant"></a>`dominant` | `Rational.t vector` |  |
| <a name="fld-dominantweight.word"></a>`word` | `int vector` |  |

### <a name="val-weylorbit"></a>`weylOrbit`

```sml
val weylOrbit : budget -> t * Rational.t vector -> (Rational.t vector list, Rational.t vector list) MathError.decision
```

`weylOrbit bdg (r, w)` enumerates the Weyl-group orbit of fundamental-weight vector `w` within `#maxWeylOrder bdg`.

**Equivalents** Magma V2.30 `WeightOrbit`.

### <a name="val-weylorbitsize"></a>`weylOrbitSize`

```sml
val weylOrbitSize : t * Rational.t vector -> IntInf.int
```

`weylOrbitSize (r, w)` computes the exact cardinality `|W . w|` via stabilizer subgroup index.

### <a name="val-halfsumposroots"></a>`halfSumPosRoots`

```sml
val halfSumPosRoots : t -> Rational.t vector
```

`halfSumPosRoots r` returns the Weyl vector `rho` in fundamental-weight coordinates (`[1, ..., 1]`).

---

<sub>Generated by runedoc from lib/math/lie/root\_sys\_sig.sml; do not edit.</sub>
