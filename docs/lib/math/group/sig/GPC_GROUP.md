# signature GPC_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **GPC_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 48 of 48 entries documented |
| Tests | not listed |
| Source | [lib/math/group/gpc\_group\_sig.sml](../../../../../lib/math/group/gpc_group_sig.sml) |

## Synopsis

```sml
signature GPC_GROUP
structure GpcGroup :> GPC_GROUP where type pc_group = PcGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GpcGroup`](../str/GpcGroup.md) | Infinite and finite polycyclic groups (Magma V2.30 Chapter `H81`) given by consistent polycyclic presentations with arbitrary finite or infinite cyclic relative orders (`IntInf.int option`). | [lib/math/group/gpc\_group.sml](../../../../../lib/math/group/gpc_group.sml) |

Infinite and finite polycyclic groups (`H81`) given by consistent polycyclic
presentations with arbitrary finite or infinite cyclic relative orders.

Implements from-the-left / Deep Thought collection over [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int)
exponents, subgroup membership, index, normalizer, centralizer, Hirsch
number, Fitting and torsion subgroups, and nilpotent quotients.

**Equivalents** Magma V2.30 `H81` (`Polycyclic Groups`), `PolycyclicGroup`,
`HirschNumber`, `IsConsistent`, `FittingSubgroup`, `TorsionSubgroup`,
`NilpotentQuotient`; GAP 4.12.1 `polycyclic` (`PcpGroup`).

## Contents

[Types](#types) &middot;
[Construction, consistency, and conversions](#construction-consistency-and-conversions) &middot;
[Inspection and element arithmetic](#inspection-and-element-arithmetic) &middot;
[Subgroups, quotients, series, Fitting, torsion, and homomorphisms](#subgroups-quotients-series-fitting-torsion-and-homomorphisms)

## Interface

<pre>
signature GPC_GROUP =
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
  type <a href="#type-pc_group">pc_group</a>
  type <a href="#type-gen_power">gen_power</a> = int * IntInf.int
  type <a href="#type-word">word</a> = gen_power list
  type <a href="#type-presentation">presentation</a> = {
    <a href="#fld-presentation.relorders">relOrders</a> : IntInf.int option vector,
    <a href="#fld-presentation.powers">powers</a> : (int * word) list,
    <a href="#fld-presentation.conjugates">conjugates</a> : (int * int * word) list,
    <a href="#fld-presentation.invconjugates">invConjugates</a> : (int * int * word) list
  }
  type <a href="#type-t">t</a>
  eqtype <a href="#type-elt">elt</a>
  val <a href="#val-frompresentation">fromPresentation</a> : budget -&gt; presentation -&gt; t
  val <a href="#val-isconsistent">isConsistent</a> : budget -&gt; t -&gt; bool
  val <a href="#val-frompcgroup">fromPcGroup</a> : pc_group -&gt; t
  val <a href="#val-topcgroupopt">toPcGroupOpt</a> : t -&gt; pc_group option
  val <a href="#val-fromabeliangroup">fromAbelianGroup</a> : AbelianGroup.t -&gt; t
  val <a href="#val-numgenerators">numGenerators</a> : t -&gt; int
  val <a href="#val-relorders">relOrders</a> : t -&gt; IntInf.int option vector
  val <a href="#val-hirschnumber">hirschNumber</a> : t -&gt; int
  val <a href="#val-isfinite">isFinite</a> : t -&gt; bool
  val <a href="#val-orderopt">orderOpt</a> : t -&gt; IntInf.int option
  val <a href="#val-identity">identity</a> : t -&gt; elt
  val <a href="#val-generators">generators</a> : t -&gt; elt list
  val <a href="#val-exponents">exponents</a> : elt -&gt; IntInf.int vector
  val <a href="#val-fromexponents">fromExponents</a> : t * IntInf.int vector -&gt; elt
  val <a href="#val-mul">mul</a> : budget -&gt; t * elt * elt -&gt; elt
  val <a href="#val-inv">inv</a> : budget -&gt; t * elt -&gt; elt
  val <a href="#val-pow">pow</a> : budget -&gt; t * elt * IntInf.int -&gt; elt
  val <a href="#val-conjugate">conjugate</a> : budget -&gt; t * elt * elt -&gt; elt
  val <a href="#val-commutator">commutator</a> : budget -&gt; t * elt * elt -&gt; elt
  val <a href="#val-elemorderopt">elemOrderOpt</a> : budget -&gt; t * elt -&gt; IntInf.int option
  val <a href="#val-groupctx">groupCtx</a> : budget -&gt; t -&gt; elt RingCtx.group_ctx
  val <a href="#val-subgroup">subgroup</a> : budget -&gt; t * elt list -&gt; t
  val <a href="#val-member">member</a> : budget -&gt; t * elt -&gt; bool
  val <a href="#val-indexopt">indexOpt</a> : budget -&gt; t * t -&gt; IntInf.int option
  val <a href="#val-isnormal">isNormal</a> : budget -&gt; t * t -&gt; bool
  val <a href="#val-quotient">quotient</a> : budget -&gt; t * t -&gt; {<a href="#fld-quotient.quot">quot</a> : t, <a href="#fld-quotient.hom">hom</a> : (elt, elt) MathMap.hom}
  val <a href="#val-derivedsubgroup">derivedSubgroup</a> : budget -&gt; t -&gt; t
  val <a href="#val-derivedseries">derivedSeries</a> : budget -&gt; t -&gt; t list
  val <a href="#val-lowercentralseries">lowerCentralSeries</a> : budget -&gt; t -&gt; t list
  val <a href="#val-isabelian">isAbelian</a> : t -&gt; bool
  val <a href="#val-isnilpotent">isNilpotent</a> : budget -&gt; t -&gt; bool
  val <a href="#val-istorsionfree">isTorsionFree</a> : budget -&gt; t -&gt; bool
  val <a href="#val-torsionsubgroup">torsionSubgroup</a> : budget -&gt; t -&gt; t option
  val <a href="#val-fittingsubgroup">fittingSubgroup</a> : budget -&gt; t -&gt; t
  val <a href="#val-center">center</a> : budget -&gt; t -&gt; t
  val <a href="#val-centralizerelem">centralizerElem</a> : budget -&gt; t * elt -&gt; t
  val <a href="#val-normalizer">normalizer</a> : budget -&gt; t * t -&gt; t
  val <a href="#val-intersection">intersection</a> : budget -&gt; t * t -&gt; t
  val <a href="#val-abelianquotient">abelianQuotient</a> : budget -&gt; t -&gt; {<a href="#fld-abelianquotient.quot">quot</a> : AbelianGroup.t, <a href="#fld-abelianquotient.hom">hom</a> : (elt, AbelianGroup.elt) MathMap.hom}
  val <a href="#val-nilpotentquotient">nilpotentQuotient</a> : budget -&gt; t * int -&gt; {<a href="#fld-nilpotentquotient.quot">quot</a> : t, <a href="#fld-nilpotentquotient.hom">hom</a> : (elt, elt) MathMap.hom}
  val <a href="#val-homfromimages">homFromImages</a> : budget -&gt; t * 'g RingCtx.group_ctx * 'g list -&gt; (elt, 'g) MathMap.hom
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

### <a name="type-pc_group"></a>`pc_group`

```sml
type pc_group
```

Finite soluble PC group handle ([`PC_GROUP.t`](../sig/PC_GROUP.md#type-t), refined via `where type`).

### <a name="type-gen_power"></a>`gen_power`

```sml
type gen_power = int * IntInf.int
```

Generator power `(genIndex, exponent)` with arbitrary signed [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) exponent.

### <a name="type-word"></a>`word`

```sml
type word = gen_power list
```

Uncollected polycyclic syllable word.

### <a name="type-presentation"></a>`presentation`

```sml
type presentation = {
  relOrders : IntInf.int option vector,
  powers : (int * word) list,
  conjugates : (int * int * word) list,
  invConjugates : (int * int * word) list
}
```

Polycyclic presentation with optional finite relative orders (`NONE` denotes infinite cyclic).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-presentation.relorders"></a>`relOrders` | `IntInf.int option vector` |  |
| <a name="fld-presentation.powers"></a>`powers` | `(int * word) list` |  |
| <a name="fld-presentation.conjugates"></a>`conjugates` | `(int * int * word) list` |  |
| <a name="fld-presentation.invconjugates"></a>`invConjugates` | `(int * int * word) list` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable polycyclic group handle with validated collector and polycyclic generating sequence.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Canonical collected element stored as an `IntInf.int vector` of generator exponents.

## Construction, consistency, and conversions

### <a name="val-frompresentation"></a>`fromPresentation`

```sml
val fromPresentation : budget -> presentation -> t
```

`fromPresentation bdg pres` builds and validates a polycyclic group from `pres`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pres` is invalid or inconsistent.

**Equivalents** Magma V2.30 `PolycyclicGroup` (`GrpGPC`).

### <a name="val-isconsistent"></a>`isConsistent`

```sml
val isConsistent : budget -> t -> bool
```

`isConsistent bdg g` runs full polycyclic consistency checks on `g`.

**Equivalents** Magma V2.30 `IsConsistent`.

### <a name="val-frompcgroup"></a>`fromPcGroup`

```sml
val fromPcGroup : pc_group -> t
```

`fromPcGroup p` embeds a finite [`PC_GROUP.t`](../sig/PC_GROUP.md#type-t) into a polycyclic group.

### <a name="val-topcgroupopt"></a>`toPcGroupOpt`

```sml
val toPcGroupOpt : t -> pc_group option
```

`toPcGroupOpt g` converts finite `g` to `SOME pcGroup`, or returns `NONE` if `g` is infinite.

### <a name="val-fromabeliangroup"></a>`fromAbelianGroup`

```sml
val fromAbelianGroup : AbelianGroup.t -> t
```

`fromAbelianGroup a` builds a polycyclic presentation of finitely generated [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

## Inspection and element arithmetic

### <a name="val-numgenerators"></a>`numGenerators`

```sml
val numGenerators : t -> int
```

`numGenerators g` returns the number of polycyclic generators.

### <a name="val-relorders"></a>`relOrders`

```sml
val relOrders : t -> IntInf.int option vector
```

`relOrders g` returns `[m_0, ..., m_{n-1}]` (`SOME m` for finite cyclic, `NONE` for infinite).

### <a name="val-hirschnumber"></a>`hirschNumber`

```sml
val hirschNumber : t -> int
```

`hirschNumber g` returns the number of infinite cyclic factors in a polycyclic series of `g`.

**Equivalents** Magma V2.30 `HirschNumber`.

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite g` returns `true` iff `hirschNumber g = 0`.

### <a name="val-orderopt"></a>`orderOpt`

```sml
val orderOpt : t -> IntInf.int option
```

`orderOpt g` returns `SOME |g|` if finite, or `NONE` if infinite.

### <a name="val-identity"></a>`identity`

```sml
val identity : t -> elt
```

`identity g` returns the identity element of `g`.

### <a name="val-generators"></a>`generators`

```sml
val generators : t -> elt list
```

`generators g` returns the polycyclic generators of `g`.

### <a name="val-exponents"></a>`exponents`

```sml
val exponents : elt -> IntInf.int vector
```

`exponents x` returns the canonical `IntInf.int vector` of exponents of `x`.

### <a name="val-fromexponents"></a>`fromExponents`

```sml
val fromExponents : t * IntInf.int vector -> elt
```

`fromExponents (g, v)` constructs the canonical element from exponent vector `v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid exponents.

### <a name="val-mul"></a>`mul`

```sml
val mul : budget -> t * elt * elt -> elt
```

`mul bdg (g, a, b)` collects `a * b` in `g`.

### <a name="val-inv"></a>`inv`

```sml
val inv : budget -> t * elt -> elt
```

`inv bdg (g, a)` computes `a^-1` in `g`.

### <a name="val-pow"></a>`pow`

```sml
val pow : budget -> t * elt * IntInf.int -> elt
```

`pow bdg (g, a, k)` computes `a^k` in `g`.

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : budget -> t * elt * elt -> elt
```

`conjugate bdg (g, x, y)` computes `y^-1 * x * y` in `g`.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : budget -> t * elt * elt -> elt
```

`commutator bdg (g, x, y)` computes `x^-1 * y^-1 * x * y` in `g`.

### <a name="val-elemorderopt"></a>`elemOrderOpt`

```sml
val elemOrderOpt : budget -> t * elt -> IntInf.int option
```

`elemOrderOpt bdg (g, x)` returns `SOME ord` if `x` has finite order, or `NONE` if infinite.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : budget -> t -> elt RingCtx.group_ctx
```

`groupCtx bdg g` exposes `g` as a [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx) bounded by `bdg`.

## Subgroups, quotients, series, Fitting, torsion, and homomorphisms

### <a name="val-subgroup"></a>`subgroup`

```sml
val subgroup : budget -> t * elt list -> t
```

`subgroup bdg (g, gens)` computes an induced polycyclic generating sequence for `<gens> <= g`.

### <a name="val-member"></a>`member`

```sml
val member : budget -> t * elt -> bool
```

`member bdg (g, x)` tests membership of `x` in `g` by polycyclic sifting.

### <a name="val-indexopt"></a>`indexOpt`

```sml
val indexOpt : budget -> t * t -> IntInf.int option
```

`indexOpt bdg (g, h)` returns `SOME [g : h]` if finite index, or `NONE` if infinite index.

### <a name="val-isnormal"></a>`isNormal`

```sml
val isNormal : budget -> t * t -> bool
```

`isNormal bdg (n, g)` tests whether subgroup `n` is normal in `g`.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : budget -> t * t -> {quot : t, hom : (elt, elt) MathMap.hom}
```

`quotient bdg (g, n)` builds the polycyclic quotient `g / n` and canonical projection.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n` is not normal in `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `t` |  |
| <a name="fld-quotient.hom"></a>`hom` | `(elt, elt) MathMap.hom` |  |

### <a name="val-derivedsubgroup"></a>`derivedSubgroup`

```sml
val derivedSubgroup : budget -> t -> t
```

`derivedSubgroup bdg g` computes `[g, g]`.

### <a name="val-derivedseries"></a>`derivedSeries`

```sml
val derivedSeries : budget -> t -> t list
```

`derivedSeries bdg g` computes the descending derived series of `g`.

### <a name="val-lowercentralseries"></a>`lowerCentralSeries`

```sml
val lowerCentralSeries : budget -> t -> t list
```

`lowerCentralSeries bdg g` computes the lower central series of `g` (bounded by `bdg` if non-nilpotent).

### <a name="val-isabelian"></a>`isAbelian`

```sml
val isAbelian : t -> bool
```

`isAbelian g` returns `true` iff `g` is abelian.

### <a name="val-isnilpotent"></a>`isNilpotent`

```sml
val isNilpotent : budget -> t -> bool
```

`isNilpotent bdg g` returns `true` iff `g` is nilpotent.

### <a name="val-istorsionfree"></a>`isTorsionFree`

```sml
val isTorsionFree : budget -> t -> bool
```

`isTorsionFree bdg g` returns `true` iff `g` contains no nontrivial elements of finite order.

### <a name="val-torsionsubgroup"></a>`torsionSubgroup`

```sml
val torsionSubgroup : budget -> t -> t option
```

`torsionSubgroup bdg g` returns `SOME T` when the torsion elements form a finite subgroup (e.g. nilpotent `g`), else `NONE`.

**Equivalents** Magma V2.30 `TorsionSubgroup`.

### <a name="val-fittingsubgroup"></a>`fittingSubgroup`

```sml
val fittingSubgroup : budget -> t -> t
```

`fittingSubgroup bdg g` computes the Fitting subgroup `F(g)` of polycyclic `g`.

**Equivalents** Magma V2.30 `FittingSubgroup`.

### <a name="val-center"></a>`center`

```sml
val center : budget -> t -> t
```

`center bdg g` computes the center `Z(g)`.

### <a name="val-centralizerelem"></a>`centralizerElem`

```sml
val centralizerElem : budget -> t * elt -> t
```

`centralizerElem bdg (g, x)` computes `C_g(x)`.

### <a name="val-normalizer"></a>`normalizer`

```sml
val normalizer : budget -> t * t -> t
```

`normalizer bdg (g, h)` computes `N_g(h)` for subgroup `h <= g`.

### <a name="val-intersection"></a>`intersection`

```sml
val intersection : budget -> t * t -> t
```

`intersection bdg (g, h)` computes `g cap h`.

### <a name="val-abelianquotient"></a>`abelianQuotient`

```sml
val abelianQuotient : budget -> t -> {quot : AbelianGroup.t, hom : (elt, AbelianGroup.elt) MathMap.hom}
```

`abelianQuotient bdg g` computes `g / g'` as an [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t) with quotient homomorphism.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abelianquotient.quot"></a>`quot` | `AbelianGroup.t` |  |
| <a name="fld-abelianquotient.hom"></a>`hom` | `(elt, AbelianGroup.elt) MathMap.hom` |  |

### <a name="val-nilpotentquotient"></a>`nilpotentQuotient`

```sml
val nilpotentQuotient : budget -> t * int -> {quot : t, hom : (elt, elt) MathMap.hom}
```

`nilpotentQuotient bdg (g, c)` computes the largest class-`c` nilpotent quotient of `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nilpotentquotient.quot"></a>`quot` | `t` |  |
| <a name="fld-nilpotentquotient.hom"></a>`hom` | `(elt, elt) MathMap.hom` |  |

### <a name="val-homfromimages"></a>`homFromImages`

```sml
val homFromImages : budget -> t * 'g RingCtx.group_ctx * 'g list -> (elt, 'g) MathMap.hom
```

`homFromImages bdg (g, dst, images)` validates polycyclic relations and builds a homomorphism `g -> dst`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if generator images violate relations or length.

---

<sub>Generated by runedoc from lib/math/group/gpc\_group\_sig.sml; do not edit.</sub>
