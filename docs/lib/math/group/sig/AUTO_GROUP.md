# signature AUTO_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **AUTO_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/math/group/auto\_group\_sig.sml](../../../../../lib/math/group/auto_group_sig.sml) |

## Synopsis

```sml
signature AUTO_GROUP
structure AutoGroup :> AUTO_GROUP where type perm_group = PermGroup.t and type pc_group = PcGroup.t and type pc_elt = PcGroup.elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AutoGroup`](../str/AutoGroup.md) | Automorphism groups (`H74`) for finite permutation, soluble PC, and abelian groups via Hillar-Rhea abelian matrix generators, Eick-Leedham-Green-O'Brien p-group lifting, Cannon-Holt radical lifting, and centralizer-orbit-reduced invariant search. | [lib/math/group/auto\_group.sml](../../../../../lib/math/group/auto_group.sml) |

Automorphism groups (`H74`) for finite permutation, soluble PC, and abelian
groups via Cannon-Holt radical lifting.

Computes `Aut(G)`, inner and outer automorphism groups, faithful permutation
representations of `Aut(G)` and `Out(G)`, and the holomorph `G :| Aut(G)`.

**Equivalents** Magma V2.30 `H74` (`Automorphism Groups`), `AutomorphismGroup`,
`InnerGenerators`, `IsInner`, `OuterOrder`, `PermutationRepresentation`,
`Holomorph`; GAP 4.12.1 `AutomorphismGroup`, `AutPGrp`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Inspection and automorphism arithmetic](#inspection-and-automorphism-arithmetic) &middot;
[Permutation representations, outer group, and holomorph](#permutation-representations-outer-group-and-holomorph)

## Interface

<pre>
signature AUTO_GROUP =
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
  eqtype <a href="#type-pc_elt">pc_elt</a>
  type 'g <a href="#type-auto">auto</a>
  type 'g <a href="#type-t">t</a>
  val <a href="#val-autpermgroup">autPermGroup</a> : budget -&gt; perm_group -&gt; Perm.t t
  val <a href="#val-autpcgroup">autPcGroup</a> : budget -&gt; pc_group -&gt; pc_elt t
  val <a href="#val-autabeliangroup">autAbelianGroup</a> : budget -&gt; AbelianGroup.t -&gt; AbelianGroup.elt t
  val <a href="#val-order">order</a> : 'g t -&gt; IntInf.int
  val <a href="#val-outerorder">outerOrder</a> : 'g t -&gt; IntInf.int
  val <a href="#val-generators">generators</a> : 'g t -&gt; 'g auto list
  val <a href="#val-innergenerators">innerGenerators</a> : 'g t -&gt; 'g auto list
  val <a href="#val-identity">identity</a> : 'g t -&gt; 'g auto
  val <a href="#val-apply">apply</a> : 'g auto * 'g -&gt; 'g
  val <a href="#val-applyinv">applyInv</a> : 'g auto * 'g -&gt; 'g
  val <a href="#val-compose">compose</a> : 'g auto * 'g auto -&gt; 'g auto
  val <a href="#val-inv">inv</a> : 'g auto -&gt; 'g auto
  val <a href="#val-pow">pow</a> : 'g auto * IntInf.int -&gt; 'g auto
  val <a href="#val-equalauto">equalAuto</a> : 'g auto * 'g auto -&gt; bool
  val <a href="#val-isinner">isInner</a> : 'g t * 'g auto -&gt; 'g option
  val <a href="#val-innerautomorphism">innerAutomorphism</a> : 'g t * 'g -&gt; 'g auto
  val <a href="#val-tomathiso">toMathIso</a> : 'g auto -&gt; ('g, 'g) MathMap.iso
  val <a href="#val-groupctx">groupCtx</a> : 'g t -&gt; 'g auto RingCtx.group_ctx
  val <a href="#val-permrep">permRep</a> : budget -&gt; 'g t -&gt; {<a href="#fld-permrep.permgroup">permGroup</a> : perm_group, <a href="#fld-permrep.iso">iso</a> : ('g auto, Perm.t) MathMap.iso}
  val <a href="#val-outergroup">outerGroup</a> : budget -&gt; 'g t -&gt; {<a href="#fld-outergroup.permgroup">permGroup</a> : perm_group, <a href="#fld-outergroup.hom">hom</a> : ('g auto, Perm.t) MathMap.hom}
  val <a href="#val-holomorphperm">holomorphPerm</a> : budget -&gt; perm_group -&gt; {<a href="#fld-holomorphperm.holomorph">holomorph</a> : perm_group, <a href="#fld-holomorphperm.embedding">embedding</a> : (Perm.t, Perm.t) MathMap.hom}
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

### <a name="type-pc_elt"></a>`pc_elt`

```sml
eqtype pc_elt
```

Element type of a finite soluble PC group ([`PC_GROUP.elt`](../sig/PC_GROUP.md#type-elt), refined via `where type`).

### <a name="type-auto"></a>`auto`

```sml
type 'g auto
```

Single group automorphism on carrier type `'g` (right-action composition `(f * h)(x) = h(f(x))`).

### <a name="type-t"></a>`t`

```sml
type 'g t
```

Immutable automorphism group `Aut(G)` carrying generators, inner generators, and exact order.

## Construction

### <a name="val-autpermgroup"></a>`autPermGroup`

```sml
val autPermGroup : budget -> perm_group -> Perm.t t
```

`autPermGroup bdg g` computes `Aut(g)` for permutation group `g` via Cannon-Holt radical lifting.

**Equivalents** Magma V2.30 `AutomorphismGroup` on `GrpPerm`.

### <a name="val-autpcgroup"></a>`autPcGroup`

```sml
val autPcGroup : budget -> pc_group -> pc_elt t
```

`autPcGroup bdg g` computes `Aut(g)` for finite soluble PC group `g` (Eick-Leedham-Green-O'Brien).

**Equivalents** Magma V2.30 `AutomorphismGroup` on `GrpPC`.

### <a name="val-autabeliangroup"></a>`autAbelianGroup`

```sml
val autAbelianGroup : budget -> AbelianGroup.t -> AbelianGroup.elt t
```

`autAbelianGroup bdg a` computes `Aut(a)` for finite abelian group `a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a` is infinite.

**Equivalents** Magma V2.30 `AutomorphismGroup` on `GrpAb`.

## Inspection and automorphism arithmetic

### <a name="val-order"></a>`order`

```sml
val order : 'g t -> IntInf.int
```

`order aut` returns the exact order `|Aut(G)|`.

### <a name="val-outerorder"></a>`outerOrder`

```sml
val outerOrder : 'g t -> IntInf.int
```

`outerOrder aut` returns the exact index `[Aut(G) : Inn(G)] = |Out(G)|`.

**Equivalents** Magma V2.30 `OuterOrder`.

### <a name="val-generators"></a>`generators`

```sml
val generators : 'g t -> 'g auto list
```

`generators aut` returns the generating automorphisms of `aut`.

### <a name="val-innergenerators"></a>`innerGenerators`

```sml
val innerGenerators : 'g t -> 'g auto list
```

`innerGenerators aut` returns generators of the inner automorphism subgroup `Inn(G)`.

**Equivalents** Magma V2.30 `InnerGenerators`.

### <a name="val-identity"></a>`identity`

```sml
val identity : 'g t -> 'g auto
```

`identity aut` returns the identity automorphism in `aut`.

### <a name="val-apply"></a>`apply`

```sml
val apply : 'g auto * 'g -> 'g
```

`apply (f, x)` evaluates automorphism `f` at element `x`.

### <a name="val-applyinv"></a>`applyInv`

```sml
val applyInv : 'g auto * 'g -> 'g
```

`applyInv (f, y)` evaluates `f^-1` at element `y`.

### <a name="val-compose"></a>`compose`

```sml
val compose : 'g auto * 'g auto -> 'g auto
```

`compose (f, h)` returns the diagrammatic right-action composite `x |-> h (f x)`.

### <a name="val-inv"></a>`inv`

```sml
val inv : 'g auto -> 'g auto
```

`inv f` returns the inverse automorphism `f^-1`.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'g auto * IntInf.int -> 'g auto
```

`pow (f, k)` returns `f^k` for signed integer `k`.

### <a name="val-equalauto"></a>`equalAuto`

```sml
val equalAuto : 'g auto * 'g auto -> bool
```

`equalAuto (f, h)` tests exact equality of automorphisms `f` and `h` on group generators.

### <a name="val-isinner"></a>`isInner`

```sml
val isInner : 'g t * 'g auto -> 'g option
```

`isInner (aut, f)` tests whether `f` is an inner automorphism, returning `SOME g` with `f(x) = g^-1 * x * g` or `NONE`.

**Equivalents** Magma V2.30 `IsInner`.

### <a name="val-innerautomorphism"></a>`innerAutomorphism`

```sml
val innerAutomorphism : 'g t * 'g -> 'g auto
```

`innerAutomorphism (aut, g)` constructs the conjugation automorphism `x |-> g^-1 * x * g`.

### <a name="val-tomathiso"></a>`toMathIso`

```sml
val toMathIso : 'g auto -> ('g, 'g) MathMap.iso
```

`toMathIso f` exposes `f` as a first-class [`MathMap.iso`](../../algebra/sig/MATH_MAP.md#type-iso).

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : 'g t -> 'g auto RingCtx.group_ctx
```

`groupCtx aut` exposes `aut` as a first-class [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

## Permutation representations, outer group, and holomorph

### <a name="val-permrep"></a>`permRep`

```sml
val permRep : budget -> 'g t -> {permGroup : perm_group, iso : ('g auto, Perm.t) MathMap.iso}
```

`permRep bdg aut` constructs a faithful permutation representation of `Aut(G)`.

**Equivalents** Magma V2.30 `PermutationRepresentation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-permrep.permgroup"></a>`permGroup` | `perm_group` |  |
| <a name="fld-permrep.iso"></a>`iso` | `('g auto, Perm.t) MathMap.iso` |  |

### <a name="val-outergroup"></a>`outerGroup`

```sml
val outerGroup : budget -> 'g t -> {permGroup : perm_group, hom : ('g auto, Perm.t) MathMap.hom}
```

`outerGroup bdg aut` constructs a permutation representation of `Out(G) = Aut(G) / Inn(G)`.

**Equivalents** Magma V2.30 `OuterFPGroup`, `PermutationRepresentation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-outergroup.permgroup"></a>`permGroup` | `perm_group` |  |
| <a name="fld-outergroup.hom"></a>`hom` | `('g auto, Perm.t) MathMap.hom` |  |

### <a name="val-holomorphperm"></a>`holomorphPerm`

```sml
val holomorphPerm : budget -> perm_group -> {holomorph : perm_group, embedding : (Perm.t, Perm.t) MathMap.hom}
```

`holomorphPerm bdg g` constructs the holomorph `g :| Aut(g)` as a permutation group with embedding of `g`.

**Equivalents** Magma V2.30 `Holomorph`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-holomorphperm.holomorph"></a>`holomorph` | `perm_group` |  |
| <a name="fld-holomorphperm.embedding"></a>`embedding` | `(Perm.t, Perm.t) MathMap.hom` |  |

---

<sub>Generated by runedoc from lib/math/group/auto\_group\_sig.sml; do not edit.</sub>
