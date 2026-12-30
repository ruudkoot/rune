# signature GROUP_COHOM

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **GROUP_COHOM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/math/group/group\_cohom\_sig.sml](../../../../../lib/math/group/group_cohom_sig.sml) |

## Synopsis

```sml
signature GROUP_COHOM
structure GroupCohom :> GROUP_COHOM where type perm_group = PermGroup.t and type pc_group = PcGroup.t and type fp_group = FpGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GroupCohom`](../str/GroupCohom.md) | Group cohomology and extensions (`H75`) over finite fields, `Z`, and `Z/mZ` via Derek Holt's cohomology module: right-action Fox calculus for `H^0`/`H^1`, Newman-Vaughan-Lee PC consistency for soluble/Sylow `H^2`, Cartan-Eilenberg Sylow stability + explicit transfer corestriction for general finite groups, `Aut(G) x Aut_G(M)` orbits for [`distinctExtensions`](#val-distinctextensions), and exact functorial inflation, restriction, and corestriction matrices. | [lib/math/group/group\_cohom.sml](../../../../../lib/math/group/group_cohom.sml) |

Group cohomology and extensions (`H75`) over finite fields, `Z`, and `Z/mZ`
via Holt's cohomology module.

Computes `H^0`, `H^1`, and `H^2` over [`MatCtx`](../../linalg/str/MatCtx.md) and [`SparseExactCore`](../../../sparse-exact/str/SparseExactCore.md),
verifies 1- and 2-cocycles, constructs split, general, and distinct
extensions up to `Aut(G) x Aut(M)`, and computes inflation, restriction,
and corestriction maps.

**Equivalents** Magma V2.30 `H75` (`Cohomology and Extensions`),
`CohomologyModule`, `CohomologyGroup`, `CohomologyDimension`, `Extension`,
`SplitExtension`, `Extensions`, `DistinctExtensions`, `Inflation`,
`Restriction`, `Corestriction`; GAP 4.12.1 `cohomolo`, `HAP`.

## Contents

[Types](#types) &middot;
[Cohomology module constructors](#cohomology-module-constructors) &middot;
[Cohomology groups H^0, H^1, H^2 and cocycle verification](#cohomology-groups-h0-h1-h2-and-cocycle-verification) &middot;
[Group extensions and functorial maps](#group-extensions-and-functorial-maps)

## Interface

<pre>
signature GROUP_COHOM =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxcosets">maxCosets</a> : int,
    <a href="#fld-budget.maxbacktracknodes">maxBacktrackNodes</a> : int,
    <a href="#fld-budget.maxrewriterules">maxRewriteRules</a> : int,
    <a href="#fld-budget.maxfsastates">maxFsaStates</a> : int,
    <a href="#fld-budget.maxsubgroups">maxSubgroups</a> : int,
    <a href="#fld-budget.maxcomptreedepth">maxCompTreeDepth</a> : int
  }
  type <a href="#type-perm_group">perm_group</a>
  type <a href="#type-pc_group">pc_group</a>
  type <a href="#type-fp_group">fp_group</a>
  type 'r <a href="#type-cohom_mod">cohom_mod</a>
  type 'r <a href="#type-cocycle">cocycle</a> = 'r vector
  type <a href="#type-int_cohom_group">int_cohom_group</a> = {
    <a href="#fld-int_cohom_group.group">group</a> : AbelianGroup.t,
    <a href="#fld-int_cohom_group.basis">basis</a> : IntInf.int vector list
  }
  type 'a <a href="#type-ff_cohom_group">ff_cohom_group</a> = {
    <a href="#fld-ff_cohom_group.dim">dim</a> : int,
    <a href="#fld-ff_cohom_group.basis">basis</a> : 'a vector list
  }
  val <a href="#val-frompermff">fromPermFF</a> : 'a RingCtx.finite_field_ctx -&gt; perm_group * int * 'a MatCtx.mat list -&gt; 'a cohom_mod
  val <a href="#val-frompermint">fromPermInt</a> : perm_group * int * IntMat.t list -&gt; IntInf.int cohom_mod
  val <a href="#val-frompermmod">fromPermMod</a> : perm_group * int * IntInf.int * IntMat.t list -&gt; IntInf.int cohom_mod
  val <a href="#val-frompcff">fromPcFF</a> : 'a RingCtx.finite_field_ctx -&gt; pc_group * int * 'a MatCtx.mat list -&gt; 'a cohom_mod
  val <a href="#val-frompcint">fromPcInt</a> : pc_group * int * IntMat.t list -&gt; IntInf.int cohom_mod
  val <a href="#val-moduledim">moduleDim</a> : 'r cohom_mod -&gt; int
  val <a href="#val-h0ff">h0FF</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod -&gt; 'a ff_cohom_group
  val <a href="#val-h1ff">h1FF</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod -&gt; 'a ff_cohom_group
  val <a href="#val-h2ff">h2FF</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod -&gt; 'a ff_cohom_group
  val <a href="#val-h0int">h0Int</a> : budget -&gt; IntInf.int cohom_mod -&gt; int_cohom_group
  val <a href="#val-h1int">h1Int</a> : budget -&gt; IntInf.int cohom_mod -&gt; int_cohom_group
  val <a href="#val-h2int">h2Int</a> : budget -&gt; IntInf.int cohom_mod -&gt; int_cohom_group
  val <a href="#val-verifyonecocycle">verifyOneCocycle</a> : 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod * 'a cocycle -&gt; bool
  val <a href="#val-verifytwococycle">verifyTwoCocycle</a> : 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod * 'a cocycle -&gt; bool
  val <a href="#val-splitextension">splitExtension</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod -&gt; fp_group
  val <a href="#val-extension">extension</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod * 'a cocycle -&gt; fp_group
  val <a href="#val-extensions">extensions</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod -&gt; fp_group list
  val <a href="#val-distinctextensions">distinctExtensions</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod -&gt; fp_group list
  val <a href="#val-inflation">inflation</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; {<a href="#fld-inflation.quotmod">quotMod</a> : 'a cohom_mod, <a href="#fld-inflation.fullmod">fullMod</a> : 'a cohom_mod, <a href="#fld-inflation.degree">degree</a> : int}
      -&gt; 'a MatCtx.mat
  val <a href="#val-restriction">restriction</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; {<a href="#fld-restriction.fullmod">fullMod</a> : 'a cohom_mod, <a href="#fld-restriction.submod">subMod</a> : 'a cohom_mod, <a href="#fld-restriction.degree">degree</a> : int}
      -&gt; 'a MatCtx.mat
  val <a href="#val-corestriction">corestriction</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; {<a href="#fld-corestriction.submod">subMod</a> : 'a cohom_mod, <a href="#fld-corestriction.fullmod">fullMod</a> : 'a cohom_mod, <a href="#fld-corestriction.degree">degree</a> : int}
      -&gt; 'a MatCtx.mat
  val <a href="#val-sparserelationmatrix">sparseRelationMatrix</a> : 'a RingCtx.finite_field_ctx -&gt; 'a cohom_mod * int -&gt; 'a SparseExactCore.csr
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxCosets : int,
  maxBacktrackNodes : int,
  maxRewriteRules : int,
  maxFsaStates : int,
  maxSubgroups : int,
  maxCompTreeDepth : int
}
```

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-perm_group"></a>`perm_group`

```sml
type perm_group
```

Permutation group handle ([`PERM_GROUP.t`](../sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-pc_group"></a>`pc_group`

```sml
type pc_group
```

Finite soluble PC group handle ([`PC_GROUP.t`](../sig/PC_GROUP.md#type-t), refined via `where type`).

### <a name="type-fp_group"></a>`fp_group`

```sml
type fp_group
```

Finitely presented group handle ([`FP_GROUP.t`](../sig/FP_GROUP.md#type-t), refined via `where type`).

### <a name="type-cohom_mod"></a>`cohom_mod`

```sml
type 'r cohom_mod
```

Immutable Holt cohomology module pairing a finite group `G` with a right `G`\-module `M`.

### <a name="type-cocycle"></a>`cocycle`

```sml
type 'r cocycle = 'r vector
```

Explicit 1-cocycle or 2-cocycle coordinate vector over coefficient ring `'r`.

### <a name="type-int_cohom_group"></a>`int_cohom_group`

```sml
type int_cohom_group = {
  group : AbelianGroup.t,
  basis : IntInf.int vector list
}
```

Cohomology group `H^n(G, M)` over `Z` or `Z/mZ` as an [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t) with cocycle basis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-int_cohom_group.group"></a>`group` | `AbelianGroup.t` |  |
| <a name="fld-int_cohom_group.basis"></a>`basis` | `IntInf.int vector list` |  |

### <a name="type-ff_cohom_group"></a>`ff_cohom_group`

```sml
type 'a ff_cohom_group = {
  dim : int,
  basis : 'a vector list
}
```

Cohomology vector space `H^n(G, M)` over a finite field `F_q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ff_cohom_group.dim"></a>`dim` | `int` |  |
| <a name="fld-ff_cohom_group.basis"></a>`basis` | `'a vector list` |  |

## Cohomology module constructors

### <a name="val-frompermff"></a>`fromPermFF`

```sml
val fromPermFF : 'a RingCtx.finite_field_ctx -> perm_group * int * 'a MatCtx.mat list -> 'a cohom_mod
```

`fromPermFF ctx (g, dim, actionMats)` builds a cohomology module for `g` acting on `(F_q)^dim` by row mats.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `actionMats` fails group relations or size.

**Equivalents** Magma V2.30 `CohomologyModule(G, M)`.

### <a name="val-frompermint"></a>`fromPermInt`

```sml
val fromPermInt : perm_group * int * IntMat.t list -> IntInf.int cohom_mod
```

`fromPermInt (g, dim, actionMats)` builds an integral `Z`\-module cohomology object for `g` on `Z^dim`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid unimodular action matrices.

### <a name="val-frompermmod"></a>`fromPermMod`

```sml
val fromPermMod : perm_group * int * IntInf.int * IntMat.t list -> IntInf.int cohom_mod
```

`fromPermMod (g, dim, modulus, actionMats)` builds a `(Z/modulus Z)^dim` cohomology module for `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `modulus <= 1` or action matrices violate group relations.

### <a name="val-frompcff"></a>`fromPcFF`

```sml
val fromPcFF : 'a RingCtx.finite_field_ctx -> pc_group * int * 'a MatCtx.mat list -> 'a cohom_mod
```

`fromPcFF ctx (g, dim, actionMats)` builds an `F_q`\-module cohomology object for soluble PC group `g`.

### <a name="val-frompcint"></a>`fromPcInt`

```sml
val fromPcInt : pc_group * int * IntMat.t list -> IntInf.int cohom_mod
```

`fromPcInt (g, dim, actionMats)` builds a `Z`\-module cohomology object for soluble PC group `g`.

### <a name="val-moduledim"></a>`moduleDim`

```sml
val moduleDim : 'r cohom_mod -> int
```

`moduleDim cm` returns the rank/dimension of the coefficient module `M`.

## Cohomology groups H^0, H^1, H^2 and cocycle verification

### <a name="val-h0ff"></a>`h0FF`

```sml
val h0FF : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> 'a ff_cohom_group
```

`h0FF bdg ctx cm` computes `H^0(G, M) = M^G` over finite field `ctx`.

**Equivalents** Magma V2.30 `CohomologyGroup(CM, 0)`.

### <a name="val-h1ff"></a>`h1FF`

```sml
val h1FF : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> 'a ff_cohom_group
```

`h1FF bdg ctx cm` computes `H^1(G, M) = Der(G, M) / InnDer(G, M)` over finite field `ctx`.

**Equivalents** Magma V2.30 `CohomologyGroup(CM, 1)`.

### <a name="val-h2ff"></a>`h2FF`

```sml
val h2FF : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> 'a ff_cohom_group
```

`h2FF bdg ctx cm` computes `H^2(G, M)` over finite field `ctx` via presentation relations.

**Equivalents** Magma V2.30 `CohomologyGroup(CM, 2)`.

### <a name="val-h0int"></a>`h0Int`

```sml
val h0Int : budget -> IntInf.int cohom_mod -> int_cohom_group
```

`h0Int bdg cm` computes `H^0(G, M)` over `Z` or `Z/mZ`.

### <a name="val-h1int"></a>`h1Int`

```sml
val h1Int : budget -> IntInf.int cohom_mod -> int_cohom_group
```

`h1Int bdg cm` computes `H^1(G, M)` over `Z` or `Z/mZ`.

### <a name="val-h2int"></a>`h2Int`

```sml
val h2Int : budget -> IntInf.int cohom_mod -> int_cohom_group
```

`h2Int bdg cm` computes `H^2(G, M)` over `Z` or `Z/mZ`.

### <a name="val-verifyonecocycle"></a>`verifyOneCocycle`

```sml
val verifyOneCocycle : 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cocycle -> bool
```

`verifyOneCocycle ctx (cm, z)` checks the 1-cocycle identity `z(x * y) = z(x)^y + z(y)` directly.

### <a name="val-verifytwococycle"></a>`verifyTwoCocycle`

```sml
val verifyTwoCocycle : 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cocycle -> bool
```

`verifyTwoCocycle ctx (cm, z)` checks the 2-cocycle identity and group-extension associativity directly.

## Group extensions and functorial maps

### <a name="val-splitextension"></a>`splitExtension`

```sml
val splitExtension : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_group
```

`splitExtension bdg ctx cm` constructs the split extension `M :| G` as a finitely presented group.

**Equivalents** Magma V2.30 `SplitExtension`.

### <a name="val-extension"></a>`extension`

```sml
val extension : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cocycle -> fp_group
```

`extension bdg ctx (cm, c)` constructs the extension of `M` by `G` defined by 2-cocycle `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not a valid 2-cocycle.

**Equivalents** Magma V2.30 `Extension`.

### <a name="val-extensions"></a>`extensions`

```sml
val extensions : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_group list
```

`extensions bdg ctx cm` constructs one extension per element of `H^2(G, M)` within `bdg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `|H^2|` exceeds `#maxSubgroups bdg`.

**Equivalents** Magma V2.30 `Extensions`.

### <a name="val-distinctextensions"></a>`distinctExtensions`

```sml
val distinctExtensions : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_group list
```

`distinctExtensions bdg ctx cm` returns isomorphism-distinct extensions via `Aut(G) x Aut(M)` orbits on `H^2`.

**Equivalents** Magma V2.30 `DistinctExtensions`.

### <a name="val-inflation"></a>`inflation`

```sml
val inflation :
    budget -> 'a RingCtx.finite_field_ctx
    -> {quotMod : 'a cohom_mod, fullMod : 'a cohom_mod, degree : int}
    -> 'a MatCtx.mat
```

`inflation bdg ctx args` computes the matrix of the inflation map `H^degree(G/N, M^N) -> H^degree(G, M)`.

**Equivalents** Magma V2.30 `Inflation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inflation.quotmod"></a>`quotMod` | `'a cohom_mod` |  |
| <a name="fld-inflation.fullmod"></a>`fullMod` | `'a cohom_mod` |  |
| <a name="fld-inflation.degree"></a>`degree` | `int` |  |

### <a name="val-restriction"></a>`restriction`

```sml
val restriction :
    budget -> 'a RingCtx.finite_field_ctx
    -> {fullMod : 'a cohom_mod, subMod : 'a cohom_mod, degree : int}
    -> 'a MatCtx.mat
```

`restriction bdg ctx args` computes the matrix of the restriction map `H^degree(G, M) -> H^degree(H, M)`.

**Equivalents** Magma V2.30 `Restriction`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-restriction.fullmod"></a>`fullMod` | `'a cohom_mod` |  |
| <a name="fld-restriction.submod"></a>`subMod` | `'a cohom_mod` |  |
| <a name="fld-restriction.degree"></a>`degree` | `int` |  |

### <a name="val-corestriction"></a>`corestriction`

```sml
val corestriction :
    budget -> 'a RingCtx.finite_field_ctx
    -> {subMod : 'a cohom_mod, fullMod : 'a cohom_mod, degree : int}
    -> 'a MatCtx.mat
```

`corestriction bdg ctx args` computes the matrix of the corestriction map `H^degree(H, M) -> H^degree(G, M)`.

**Equivalents** Magma V2.30 `Corestriction`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-corestriction.submod"></a>`subMod` | `'a cohom_mod` |  |
| <a name="fld-corestriction.fullmod"></a>`fullMod` | `'a cohom_mod` |  |
| <a name="fld-corestriction.degree"></a>`degree` | `int` |  |

### <a name="val-sparserelationmatrix"></a>`sparseRelationMatrix`

```sml
val sparseRelationMatrix : 'a RingCtx.finite_field_ctx -> 'a cohom_mod * int -> 'a SparseExactCore.csr
```

`sparseRelationMatrix ctx (cm, deg)` exposes the sparse coboundary/cocycle linear system for degree `deg`.

---

<sub>Generated by runedoc from lib/math/group/group\_cohom\_sig.sml; do not edit.</sub>
