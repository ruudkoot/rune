# signature MAGMA_GRP_FP

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_FP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_fp\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_fp_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_FP
structure MagmaGrpFP :> MAGMA_GRP_FP where type free_grp = FreeGroup.t and type word = FreeGroup.word and type grp = FpGroup.t and type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type pc_elt = PcGroup.elt and type gpc_grp = GpcGroup.t and type gpc_elt = GpcGroup.elt and type tc_strategy = ToddCoxeter.strategy
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpFP`](../str/MagmaGrpFP.md) | Magma V2.30 finitely presented group compatibility facade (`H79`\-`H80`). | [lib/compat/magma/group/magma\_grp\_fp.sml](../../../../../lib/compat/magma/group/magma_grp_fp.sml) |

Magma V2.30 finitely presented group compatibility facade (`H79`\-`H80`).

**Equivalents** Magma V2.30 `H79` (`Introduction to FP-Groups`), `H80`
(`Finitely Presented Groups`), `quo`, [`Simplify`](#val-simplify), [`Rewrite`](#val-rewrite), [`ToddCoxeter`](#val-toddcoxeter),
`CosetTable`, [`CosetAction`](#val-cosetaction), [`Index`](#val-index), [`Order`](#val-order), [`LowIndexSubgroups`](#val-lowindexsubgroups),
[`AbelianQuotient`](#val-abelianquotient), [`pQuotient`](#val-pquotient), [`NilpotentQuotient`](#val-nilpotentquotient), [`SolubleQuotient`](#val-solublequotient),
[`SimpleQuotients`](#val-simplequotients).

## Interface

<pre>
signature MAGMA_GRP_FP =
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
  type <a href="#type-free_grp">free_grp</a>
  eqtype <a href="#type-word">word</a>
  type <a href="#type-grp">grp</a>
  type <a href="#type-perm_grp">perm_grp</a>
  type <a href="#type-pc_grp">pc_grp</a>
  eqtype <a href="#type-pc_elt">pc_elt</a>
  type <a href="#type-gpc_grp">gpc_grp</a>
  eqtype <a href="#type-gpc_elt">gpc_elt</a>
  type <a href="#type-tc_strategy">tc_strategy</a>
  type <a href="#type-coset_table">coset_table</a> = {
    <a href="#fld-coset_table.numcosets">numCosets</a> : int,
    <a href="#fld-coset_table.numgens">numGens</a> : int,
    <a href="#fld-coset_table.image">image</a> : int vector vector,
    <a href="#fld-coset_table.invimage">invImage</a> : int vector vector
  }
  type <a href="#type-tc_partial">tc_partial</a> = {
    <a href="#fld-tc_partial.definedcosets">definedCosets</a> : int,
    <a href="#fld-tc_partial.activecosets">activeCosets</a> : int,
    <a href="#fld-tc_partial.maxcosetsreached">maxCosetsReached</a> : int
  }
  val <a href="#val-fpgroup">FPGroup</a> : free_grp * word list -&gt; grp
  val <a href="#val-fromrelators">FromRelators</a> : int * int vector list -&gt; grp
  val <a href="#val-ngens">Ngens</a> : grp -&gt; int
  val <a href="#val-relations">Relations</a> : grp -&gt; word list
  val <a href="#val-abelianquotientinvariants">AbelianQuotientInvariants</a> : grp -&gt; AbelianGroup.t
  val <a href="#val-simplify">Simplify</a> : budget -&gt; grp -&gt; {<a href="#fld-simplify.group">group</a> : grp, <a href="#fld-simplify.forward">forward</a> : word -&gt; word, <a href="#fld-simplify.backward">backward</a> : word -&gt; word}
  val <a href="#val-rewrite">Rewrite</a> : budget -&gt; grp * word list -&gt; ({<a href="#fld-rewrite.group">group</a> : grp, <a href="#fld-rewrite.forward">forward</a> : word -&gt; word, <a href="#fld-rewrite.backward">backward</a> : word -&gt; word}, int) MathError.decision
  val <a href="#val-toddcoxeter">ToddCoxeter</a> : budget -&gt; {<a href="#fld-toddcoxeter.strategy">Strategy</a> : tc_strategy, <a href="#fld-toddcoxeter.standardize">Standardize</a> : bool} -&gt; grp * word list -&gt; (coset_table, tc_partial) MathError.decision
  val <a href="#val-index">Index</a> : budget -&gt; grp * word list -&gt; (int, tc_partial) MathError.decision
  val <a href="#val-order">Order</a> : budget -&gt; grp -&gt; (IntInf.int, int) MathError.decision
  val <a href="#val-cosetaction">CosetAction</a> : coset_table -&gt; perm_grp * Perm.t vector
  val <a href="#val-lowindexsubgroups">LowIndexSubgroups</a> :
      budget -&gt; {<a href="#fld-lowindexsubgroups.minindex">MinIndex</a> : int, <a href="#fld-lowindexsubgroups.maxindex">MaxIndex</a> : int, <a href="#fld-lowindexsubgroups.normalonly">NormalOnly</a> : bool} -&gt; grp
      -&gt; ({index : int, subgroupGens : word list, cosetTable : coset_table, isNormal : bool} list, int) MathError.decision
  val <a href="#val-abelianquotient">AbelianQuotient</a> : grp -&gt; AbelianGroup.t * (word, AbelianGroup.elt) MathMap.hom
  val <a href="#val-pquotient">pQuotient</a> :
      budget -&gt; {<a href="#fld-pquotient.prime">Prime</a> : IntInf.int, <a href="#fld-pquotient.class">Class</a> : int, <a href="#fld-pquotient.exponent">Exponent</a> : IntInf.int option} -&gt; grp
      -&gt; pc_grp * (word, pc_elt) MathMap.hom
  val <a href="#val-nilpotentquotient">NilpotentQuotient</a> : budget -&gt; grp * int -&gt; gpc_grp * (word, gpc_elt) MathMap.hom
  val <a href="#val-solublequotient">SolubleQuotient</a> :
      budget -&gt; {<a href="#fld-solublequotient.orderbound">OrderBound</a> : IntInf.int option, <a href="#fld-solublequotient.primes">Primes</a> : IntInf.int list option} -&gt; grp
      -&gt; (pc_grp * (word, pc_elt) MathMap.hom, string) MathError.decision
  val <a href="#val-simplequotients">SimpleQuotients</a> :
      budget -&gt; IntInf.int * IntInf.int -&gt; grp
      -&gt; {<a href="#fld-simplequotients.name">name</a> : string, <a href="#fld-simplequotients.quot">quot</a> : perm_grp, <a href="#fld-simplequotients.hom">hom</a> : (word, Perm.t) MathMap.hom} list
  val <a href="#val-gquotients">GQuotients</a> : budget -&gt; grp * perm_grp -&gt; (word, Perm.t) MathMap.hom list
end
</pre>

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

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../../../math/group/sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-free_grp"></a>`free_grp`

```sml
type free_grp
```

Free group handle ([`FREE_GROUP.t`](../../../math/group/sig/FREE_GROUP.md#type-t), refined via `where type`).

### <a name="type-word"></a>`word`

```sml
eqtype word
```

Freely reduced word ([`FREE_GROUP.word`](../../../math/group/sig/FREE_GROUP.md#type-word), refined via `where type`).

### <a name="type-grp"></a>`grp`

```sml
type grp
```

Finitely presented group handle ([`FP_GROUP.t`](../../../math/group/sig/FP_GROUP.md#type-t), refined via `where type`).

### <a name="type-perm_grp"></a>`perm_grp`

```sml
type perm_grp
```

Permutation group handle ([`PERM_GROUP.t`](../../../math/group/sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-pc_grp"></a>`pc_grp`

```sml
type pc_grp
```

Finite soluble PC group handle ([`PC_GROUP.t`](../../../math/group/sig/PC_GROUP.md#type-t), refined via `where type`).

### <a name="type-pc_elt"></a>`pc_elt`

```sml
eqtype pc_elt
```

PC group element ([`PC_GROUP.elt`](../../../math/group/sig/PC_GROUP.md#type-elt), refined via `where type`).

### <a name="type-gpc_grp"></a>`gpc_grp`

```sml
type gpc_grp
```

Polycyclic group handle ([`GPC_GROUP.t`](../../../math/group/sig/GPC_GROUP.md#type-t), refined via `where type`).

### <a name="type-gpc_elt"></a>`gpc_elt`

```sml
eqtype gpc_elt
```

Polycyclic group element ([`GPC_GROUP.elt`](../../../math/group/sig/GPC_GROUP.md#type-elt), refined via `where type`).

### <a name="type-tc_strategy"></a>`tc_strategy`

```sml
type tc_strategy
```

Todd-Coxeter strategy tag ([`TODD_COXETER.strategy`](../../../math/group/sig/TODD_COXETER.md#type-strategy), refined via `where type`).

### <a name="type-coset_table"></a>`coset_table`

```sml
type coset_table = {
  numCosets : int,
  numGens : int,
  image : int vector vector,
  invImage : int vector vector
}
```

Coset table record matching [`TODD_COXETER.coset_table`](../../../math/group/sig/TODD_COXETER.md#type-coset_table).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coset_table.numcosets"></a>`numCosets` | `int` |  |
| <a name="fld-coset_table.numgens"></a>`numGens` | `int` |  |
| <a name="fld-coset_table.image"></a>`image` | `int vector vector` |  |
| <a name="fld-coset_table.invimage"></a>`invImage` | `int vector vector` |  |

### <a name="type-tc_partial"></a>`tc_partial`

```sml
type tc_partial = {
  definedCosets : int,
  activeCosets : int,
  maxCosetsReached : int
}
```

Partial Todd-Coxeter progress matching [`TODD_COXETER.partial_state`](../../../math/group/sig/TODD_COXETER.md#type-partial_state).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tc_partial.definedcosets"></a>`definedCosets` | `int` |  |
| <a name="fld-tc_partial.activecosets"></a>`activeCosets` | `int` |  |
| <a name="fld-tc_partial.maxcosetsreached"></a>`maxCosetsReached` | `int` |  |

### <a name="val-fpgroup"></a>`FPGroup`

```sml
val FPGroup : free_grp * word list -> grp
```

`FPGroup (fg, rels)` builds `fg / <<rels>>`.

### <a name="val-fromrelators"></a>`FromRelators`

```sml
val FromRelators : int * int vector list -> grp
```

`FromRelators (n, rels)` builds `<x_1, ..., x_n | rels>`.

### <a name="val-ngens"></a>`Ngens`

```sml
val Ngens : grp -> int
```

`Ngens g` returns the number of generators of `g`.

### <a name="val-relations"></a>`Relations`

```sml
val Relations : grp -> word list
```

`Relations g` returns the defining relator words of `g`.

### <a name="val-abelianquotientinvariants"></a>`AbelianQuotientInvariants`

```sml
val AbelianQuotientInvariants : grp -> AbelianGroup.t
```

`AbelianQuotientInvariants g` returns `g / [g, g]` as [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

### <a name="val-simplify"></a>`Simplify`

```sml
val Simplify : budget -> grp -> {group : grp, forward : word -> word, backward : word -> word}
```

`Simplify bdg g` applies Tietze simplification returning `{group, forward, backward}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simplify.group"></a>`group` | `grp` |  |
| <a name="fld-simplify.forward"></a>`forward` | `word -> word` |  |
| <a name="fld-simplify.backward"></a>`backward` | `word -> word` |  |

### <a name="val-rewrite"></a>`Rewrite`

```sml
val Rewrite : budget -> grp * word list -> ({group : grp, forward : word -> word, backward : word -> word}, int) MathError.decision
```

`Rewrite bdg (g, subGens)` applies Reidemeister-Schreier rewriting for finite-index `<subGens> <= g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rewrite.group"></a>`group` | `grp` |  |
| <a name="fld-rewrite.forward"></a>`forward` | `word -> word` |  |
| <a name="fld-rewrite.backward"></a>`backward` | `word -> word` |  |

### <a name="val-toddcoxeter"></a>`ToddCoxeter`

```sml
val ToddCoxeter : budget -> {Strategy : tc_strategy, Standardize : bool} -> grp * word list -> (coset_table, tc_partial) MathError.decision
```

`ToddCoxeter bdg opts (g, subGens)` enumerates cosets of `<subGens>` in `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toddcoxeter.strategy"></a>`Strategy` | `tc_strategy` |  |
| <a name="fld-toddcoxeter.standardize"></a>`Standardize` | `bool` |  |

### <a name="val-index"></a>`Index`

```sml
val Index : budget -> grp * word list -> (int, tc_partial) MathError.decision
```

`Index bdg (g, subGens)` computes `[g : <subGens>]` via Todd-Coxeter.

### <a name="val-order"></a>`Order`

```sml
val Order : budget -> grp -> (IntInf.int, int) MathError.decision
```

`Order bdg g` attempts to compute `|g|` via bounded Todd-Coxeter.

### <a name="val-cosetaction"></a>`CosetAction`

```sml
val CosetAction : coset_table -> perm_grp * Perm.t vector
```

`CosetAction table` returns `(permGroup, genImages)` from complete `table`.

### <a name="val-lowindexsubgroups"></a>`LowIndexSubgroups`

```sml
val LowIndexSubgroups :
    budget -> {MinIndex : int, MaxIndex : int, NormalOnly : bool} -> grp
    -> ({index : int, subgroupGens : word list, cosetTable : coset_table, isNormal : bool} list, int) MathError.decision
```

`LowIndexSubgroups bdg opts g` enumerates conjugacy classes of subgroups with bounded index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lowindexsubgroups.minindex"></a>`MinIndex` | `int` |  |
| <a name="fld-lowindexsubgroups.maxindex"></a>`MaxIndex` | `int` |  |
| <a name="fld-lowindexsubgroups.normalonly"></a>`NormalOnly` | `bool` |  |

### <a name="val-abelianquotient"></a>`AbelianQuotient`

```sml
val AbelianQuotient : grp -> AbelianGroup.t * (word, AbelianGroup.elt) MathMap.hom
```

`AbelianQuotient g` returns `(abGroup, hom)` for `g / [g, g]`.

### <a name="val-pquotient"></a>`pQuotient`

```sml
val pQuotient :
    budget -> {Prime : IntInf.int, Class : int, Exponent : IntInf.int option} -> grp
    -> pc_grp * (word, pc_elt) MathMap.hom
```

`pQuotient bdg opts g` computes the maximal `p`\-quotient of bounded class.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pquotient.prime"></a>`Prime` | `IntInf.int` |  |
| <a name="fld-pquotient.class"></a>`Class` | `int` |  |
| <a name="fld-pquotient.exponent"></a>`Exponent` | `IntInf.int option` |  |

### <a name="val-nilpotentquotient"></a>`NilpotentQuotient`

```sml
val NilpotentQuotient : budget -> grp * int -> gpc_grp * (word, gpc_elt) MathMap.hom
```

`NilpotentQuotient bdg (g, c)` computes the largest class-`c` nilpotent quotient.

### <a name="val-solublequotient"></a>`SolubleQuotient`

```sml
val SolubleQuotient :
    budget -> {OrderBound : IntInf.int option, Primes : IntInf.int list option} -> grp
    -> (pc_grp * (word, pc_elt) MathMap.hom, string) MathError.decision
```

`SolubleQuotient bdg opts g` computes a bounded finite soluble quotient of `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solublequotient.orderbound"></a>`OrderBound` | `IntInf.int option` |  |
| <a name="fld-solublequotient.primes"></a>`Primes` | `IntInf.int list option` |  |

### <a name="val-simplequotients"></a>`SimpleQuotients`

```sml
val SimpleQuotients :
    budget -> IntInf.int * IntInf.int -> grp
    -> {name : string, quot : perm_grp, hom : (word, Perm.t) MathMap.hom} list
```

`SimpleQuotients bdg (minOrd, maxOrd) g` finds epimorphisms of `g` onto simple groups in order range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simplequotients.name"></a>`name` | `string` |  |
| <a name="fld-simplequotients.quot"></a>`quot` | `perm_grp` |  |
| <a name="fld-simplequotients.hom"></a>`hom` | `(word, Perm.t) MathMap.hom` |  |

### <a name="val-gquotients"></a>`GQuotients`

```sml
val GQuotients : budget -> grp * perm_grp -> (word, Perm.t) MathMap.hom list
```

`GQuotients bdg (g, target)` finds all epimorphisms `g ->> target` up to `Aut(target)`.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_fp\_sig.sml; do not edit.</sub>
