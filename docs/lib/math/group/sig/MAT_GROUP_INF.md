# signature MAT_GROUP_INF

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **MAT_GROUP_INF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/math/group/mat\_group\_inf\_sig.sml](../../../../../lib/math/group/mat_group_inf_sig.sml) |

## Synopsis

```sml
signature MAT_GROUP_INF
structure MatGroupInf :> MAT_GROUP_INF where type gpc_group = GpcGroup.t and type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MatGroupInf`](../str/MatGroupInf.md) | Matrix groups over infinite fields (`H68`): Minkowski congruence homomorphisms, decidable finiteness over `Q` and general exact fields, complete reducibility via Cartan trace criterion, Jordan-Chevalley nilpotency testing, and Assmann-Eick Polenta solubility and polycyclic presentation algorithms. | [lib/math/group/mat\_group\_inf.sml](../../../../../lib/math/group/mat_group_inf.sml) |

Matrix groups over infinite fields (`H68`): congruence homomorphisms,
finiteness decision, and Polenta solubility/nilpotency algorithms.

Constructs Minkowski congruence homomorphisms modulo good primes, decides
finiteness, solubility, nilpotency, and complete reducibility over `Q`, and
computes polycyclic presentations of soluble rational matrix groups.

**Equivalents** Magma V2.30 `H68` (`Matrix Groups over Infinite Fields`),
`CongruenceImage`, `IsFinite`, `IsSoluble`, `IsNilpotent`,
`IsCompletelyReducible`, `IsUnipotent`, `PolycyclicGroup`; GAP 4.12.1
`Polenta` (`IsSolvableMatrixGroup`, `PcpGroupByMatGroup`).

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Congruence homomorphisms, finiteness, and Polenta algorithms](#congruence-homomorphisms-finiteness-and-polenta-algorithms)

## Interface

<pre>
signature MAT_GROUP_INF =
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
  type <a href="#type-gpc_group">gpc_group</a>
  type <a href="#type-perm_group">perm_group</a>
  type 'a <a href="#type-t">t</a>
  type <a href="#type-congruence_hom">congruence_hom</a> = {
    <a href="#fld-congruence_hom.prime">prime</a> : IntInf.int,
    <a href="#fld-congruence_hom.imageorder">imageOrder</a> : IntInf.int,
    <a href="#fld-congruence_hom.isisomorphism">isIsomorphism</a> : bool
  }
  val <a href="#val-fromgens">fromGens</a> : 'a RingCtx.field_ctx * int * 'a MatCtx.mat list -&gt; 'a t
  val <a href="#val-fromratgens">fromRatGens</a> : int * RatMat.t list -&gt; Rational.t t
  val <a href="#val-fieldctx">fieldCtx</a> : 'a t -&gt; 'a RingCtx.field_ctx
  val <a href="#val-degree">degree</a> : 'a t -&gt; int
  val <a href="#val-generators">generators</a> : 'a t -&gt; 'a MatCtx.mat list
  val <a href="#val-isabelian">isAbelian</a> : 'a t -&gt; bool
  val <a href="#val-isunipotent">isUnipotent</a> : 'a t -&gt; bool
  val <a href="#val-congruencehomrat">congruenceHomRat</a> : budget -&gt; Rational.t t -&gt; congruence_hom * (RatMat.t -&gt; IntMat.t)
  val <a href="#val-isfiniterat">isFiniteRat</a> : budget -&gt; Rational.t t -&gt; (bool, int) MathError.decision
  val <a href="#val-finiteorderrat">finiteOrderRat</a> : budget -&gt; Rational.t t -&gt; (IntInf.int option, int) MathError.decision
  val <a href="#val-isfinite">isFinite</a> : budget -&gt; 'a t * ('a * IntInf.int -&gt; IntInf.int option) -&gt; (bool, int) MathError.decision
  val <a href="#val-issolublerat">isSolubleRat</a> : budget -&gt; Rational.t t -&gt; (bool, string) MathError.decision
  val <a href="#val-isnilpotentrat">isNilpotentRat</a> : budget -&gt; Rational.t t -&gt; (bool, string) MathError.decision
  val <a href="#val-iscompletelyreduciblerat">isCompletelyReducibleRat</a> : budget -&gt; Rational.t t -&gt; (bool, string) MathError.decision
  val <a href="#val-togpcgrouprat">toGpcGroupRat</a> :
      budget -&gt; Rational.t t
      -&gt; ({<a href="#fld-togpcgrouprat.group">group</a> : gpc_group, <a href="#fld-togpcgrouprat.hom">hom</a> : (RatMat.t, IntInf.int vector) MathMap.hom} option, string) MathError.decision
  val <a href="#val-topermgrouprat">toPermGroupRat</a> :
      budget -&gt; Rational.t t
      -&gt; ({<a href="#fld-topermgrouprat.group">group</a> : perm_group, <a href="#fld-topermgrouprat.iso">iso</a> : (RatMat.t, Perm.t) MathMap.iso} option, string) MathError.decision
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

### <a name="type-gpc_group"></a>`gpc_group`

```sml
type gpc_group
```

Infinite polycyclic group handle ([`GPC_GROUP.t`](../sig/GPC_GROUP.md#type-t), refined via `where type`).

### <a name="type-perm_group"></a>`perm_group`

```sml
type perm_group
```

Permutation group handle ([`PERM_GROUP.t`](../sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Finitely generated matrix group over an exact field `K` (`Q`, number field, `K(t)`).

### <a name="type-congruence_hom"></a>`congruence_hom`

```sml
type congruence_hom = {
  prime : IntInf.int,
  imageOrder : IntInf.int,
  isIsomorphism : bool
}
```

Congruence reduction summary modulo an odd prime `p` not dividing generator denominators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-congruence_hom.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-congruence_hom.imageorder"></a>`imageOrder` | `IntInf.int` |  |
| <a name="fld-congruence_hom.isisomorphism"></a>`isIsomorphism` | `bool` |  |

## Construction and inspection

### <a name="val-fromgens"></a>`fromGens`

```sml
val fromGens : 'a RingCtx.field_ctx * int * 'a MatCtx.mat list -> 'a t
```

`fromGens (ctx, deg, gens)` builds an infinite-field matrix group from invertible matrices `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Singular` if any matrix is non-square or singular.

### <a name="val-fromratgens"></a>`fromRatGens`

```sml
val fromRatGens : int * RatMat.t list -> Rational.t t
```

`fromRatGens (deg, gens)` builds a rational matrix group in `GL(deg, Q)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Singular` if any matrix is invalid or singular.

### <a name="val-fieldctx"></a>`fieldCtx`

```sml
val fieldCtx : 'a t -> 'a RingCtx.field_ctx
```

`fieldCtx g` returns the defining [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a t -> int
```

`degree g` returns the matrix degree `d`.

### <a name="val-generators"></a>`generators`

```sml
val generators : 'a t -> 'a MatCtx.mat list
```

`generators g` returns the generating matrices of `g`.

### <a name="val-isabelian"></a>`isAbelian`

```sml
val isAbelian : 'a t -> bool
```

`isAbelian g` returns `true` iff all generators of `g` commute pairwise.

### <a name="val-isunipotent"></a>`isUnipotent`

```sml
val isUnipotent : 'a t -> bool
```

`isUnipotent g` returns `true` iff `g` is conjugate to a unitriangular matrix group.

**Equivalents** Magma V2.30 `IsUnipotent`.

## Congruence homomorphisms, finiteness, and Polenta algorithms

### <a name="val-congruencehomrat"></a>`congruenceHomRat`

```sml
val congruenceHomRat : budget -> Rational.t t -> congruence_hom * (RatMat.t -> IntMat.t)
```

`congruenceHomRat bdg g` constructs a Minkowski congruence homomorphism modulo a good odd prime `p`.

Returns the reduction metadata paired with the modular reduction map `RatMat.t -> IntMat.t`.

**Equivalents** Magma V2.30 `CongruenceImage`.

### <a name="val-isfiniterat"></a>`isFiniteRat`

```sml
val isFiniteRat : budget -> Rational.t t -> (bool, int) MathError.decision
```

`isFiniteRat bdg g` decides whether rational matrix group `g <= GL(d, Q)` is finite within `bdg`.

**Equivalents** Magma V2.30 `IsFinite`.

### <a name="val-finiteorderrat"></a>`finiteOrderRat`

```sml
val finiteOrderRat : budget -> Rational.t t -> (IntInf.int option, int) MathError.decision
```

`finiteOrderRat bdg g` returns `Decided (SOME |g|)` if finite, `Decided NONE` if infinite, or `Undetermined`.

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : budget -> 'a t * ('a * IntInf.int -> IntInf.int option) -> (bool, int) MathError.decision
```

`isFinite bdg (g, reduceMod)` decides finiteness over a general exact field using specialization `reduceMod`.

### <a name="val-issolublerat"></a>`isSolubleRat`

```sml
val isSolubleRat : budget -> Rational.t t -> (bool, string) MathError.decision
```

`isSolubleRat bdg g` decides solubility of `g <= GL(d, Q)` via the Polenta congruence-kernel algorithm.

**Equivalents** Magma V2.30 `IsSoluble`; GAP `Polenta`.

### <a name="val-isnilpotentrat"></a>`isNilpotentRat`

```sml
val isNilpotentRat : budget -> Rational.t t -> (bool, string) MathError.decision
```

`isNilpotentRat bdg g` decides nilpotency of `g <= GL(d, Q)` via Polenta.

**Equivalents** Magma V2.30 `IsNilpotent`.

### <a name="val-iscompletelyreduciblerat"></a>`isCompletelyReducibleRat`

```sml
val isCompletelyReducibleRat : budget -> Rational.t t -> (bool, string) MathError.decision
```

`isCompletelyReducibleRat bdg g` tests complete reducibility of `g <= GL(d, Q)` over `Q`.

**Equivalents** Magma V2.30 `IsCompletelyReducible`.

### <a name="val-togpcgrouprat"></a>`toGpcGroupRat`

```sml
val toGpcGroupRat :
    budget -> Rational.t t
    -> ({group : gpc_group, hom : (RatMat.t, IntInf.int vector) MathMap.hom} option, string) MathError.decision
```

`toGpcGroupRat bdg g` computes a polycyclic presentation ([`GPC_GROUP.t`](../sig/GPC_GROUP.md#type-t)) of soluble `g <= GL(d, Q)`.

Returns `Decided NONE` if `g` is proved non-soluble.

**Equivalents** Magma V2.30 `PolycyclicGroup` on `GrpMat`; GAP `PcpGroupByMatGroup`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-togpcgrouprat.group"></a>`group` | `gpc_group` |  |
| <a name="fld-togpcgrouprat.hom"></a>`hom` | `(RatMat.t, IntInf.int vector) MathMap.hom` |  |

### <a name="val-topermgrouprat"></a>`toPermGroupRat`

```sml
val toPermGroupRat :
    budget -> Rational.t t
    -> ({group : perm_group, iso : (RatMat.t, Perm.t) MathMap.iso} option, string) MathError.decision
```

`toPermGroupRat bdg g` constructs a faithful permutation representation for finite `g <= GL(d, Q)`.

Returns `Decided NONE` if `g` is infinite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topermgrouprat.group"></a>`group` | `perm_group` |  |
| <a name="fld-topermgrouprat.iso"></a>`iso` | `(RatMat.t, Perm.t) MathMap.iso` |  |

---

<sub>Generated by runedoc from lib/math/group/mat\_group\_inf\_sig.sml; do not edit.</sub>
