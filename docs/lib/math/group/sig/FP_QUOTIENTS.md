# signature FP_QUOTIENTS

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **FP_QUOTIENTS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/math/group/fp\_quotients\_sig.sml](../../../../../lib/math/group/fp_quotients_sig.sml) |

## Synopsis

```sml
signature FP_QUOTIENTS
structure FpQuotients :> FP_QUOTIENTS where type fp_group = FpGroup.t and type word = FreeGroup.word and type pc_group = PcGroup.t and type pc_elt = PcGroup.elt and type gpc_group = GpcGroup.t and type gpc_elt = GpcGroup.elt and type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FpQuotients`](../str/FpQuotients.md) | Quotient engines for finitely presented groups (`H80`): exact abelianization, Havas-Newman `p`\-quotient ([`pQuotient`](#val-pquotient)), Nickel nilpotent quotient ([`nilpotentQuotient`](#val-nilpotentquotient)), Plesken-Bruckner / Niemeyer soluble quotient ([`solubleQuotient`](#val-solublequotient)), and exact epimorphism searches ([`gQuotients`](#val-gquotients), [`simpleQuotients`](#val-simplequotients)). | [lib/math/group/fp\_quotients.sml](../../../../../lib/math/group/fp_quotients.sml) |

Quotient engines for finitely presented groups (`H80`): abelian, `p`,
nilpotent, soluble, finite-target, and simple quotients.

Implements exact abelianization, Havas-Newman `p`\-quotient ([`pQuotient`](#val-pquotient)),
Nickel nilpotent quotient ([`nilpotentQuotient`](#val-nilpotentquotient)), soluble quotients, and
epimorphism searches ([`gQuotients`](#val-gquotients), [`simpleQuotients`](#val-simplequotients)).

**Equivalents** Magma V2.30 `AbelianQuotient`, [`pQuotient`](#val-pquotient),
`NilpotentQuotient`, `SolubleQuotient`, `SimpleQuotients`, `Homomorphisms`;
GAP 4.12.1 `AbelianInvariants`, `ANUPQ` (`Pq`), `nq` (`NilpotentQuotient`),
`GQuotients`.

## Contents

[Types](#types) &middot;
[Quotient algorithms](#quotient-algorithms)

## Interface

<pre>
signature FP_QUOTIENTS =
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
  type <a href="#type-fp_group">fp_group</a>
  eqtype <a href="#type-word">word</a>
  type <a href="#type-pc_group">pc_group</a>
  eqtype <a href="#type-pc_elt">pc_elt</a>
  type <a href="#type-gpc_group">gpc_group</a>
  eqtype <a href="#type-gpc_elt">gpc_elt</a>
  type <a href="#type-perm_group">perm_group</a>
  type <a href="#type-pq_opts">pq_opts</a> = {
    <a href="#fld-pq_opts.prime">prime</a> : IntInf.int,
    <a href="#fld-pq_opts.pclass">pClass</a> : int,
    <a href="#fld-pq_opts.exponentbound">exponentBound</a> : IntInf.int option
  }
  type <a href="#type-pq_result">pq_result</a> = {
    <a href="#fld-pq_result.quot">quot</a> : pc_group,
    <a href="#fld-pq_result.hom">hom</a> : (word, pc_elt) MathMap.hom,
    <a href="#fld-pq_result.pclass">pClass</a> : int,
    <a href="#fld-pq_result.classranks">classRanks</a> : int list
  }
  type <a href="#type-nq_result">nq_result</a> = {
    <a href="#fld-nq_result.quot">quot</a> : gpc_group,
    <a href="#fld-nq_result.hom">hom</a> : (word, gpc_elt) MathMap.hom,
    <a href="#fld-nq_result.nilpclass">nilpClass</a> : int
  }
  type <a href="#type-sq_opts">sq_opts</a> = {
    <a href="#fld-sq_opts.orderbound">orderBound</a> : IntInf.int option,
    <a href="#fld-sq_opts.primes">primes</a> : IntInf.int list option
  }
  type <a href="#type-gq_result">gq_result</a> = {
    <a href="#fld-gq_result.target">target</a> : perm_group,
    <a href="#fld-gq_result.hom">hom</a> : (word, Perm.t) MathMap.hom,
    <a href="#fld-gq_result.genimages">genImages</a> : Perm.t vector
  }
  type <a href="#type-simple_quot_result">simple_quot_result</a> = {
    <a href="#fld-simple_quot_result.name">name</a> : string,
    <a href="#fld-simple_quot_result.quot">quot</a> : perm_group,
    <a href="#fld-simple_quot_result.hom">hom</a> : (word, Perm.t) MathMap.hom
  }
  val <a href="#val-abelianquotient">abelianQuotient</a> : fp_group -&gt; {<a href="#fld-abelianquotient.quot">quot</a> : AbelianGroup.t, <a href="#fld-abelianquotient.hom">hom</a> : (word, AbelianGroup.elt) MathMap.hom}
  val <a href="#val-pquotient">pQuotient</a> : budget -&gt; pq_opts -&gt; fp_group -&gt; pq_result
  val <a href="#val-nilpotentquotient">nilpotentQuotient</a> : budget -&gt; {<a href="#fld-nilpotentquotient.nilpclass">nilpClass</a> : int} -&gt; fp_group -&gt; nq_result
  val <a href="#val-solublequotient">solubleQuotient</a> : budget -&gt; sq_opts -&gt; fp_group -&gt; ({<a href="#fld-solublequotient.quot">quot</a> : pc_group, <a href="#fld-solublequotient.hom">hom</a> : (word, pc_elt) MathMap.hom}, string) MathError.decision
  val <a href="#val-gquotients">gQuotients</a> : budget -&gt; fp_group * perm_group -&gt; gq_result list
  val <a href="#val-simplequotients">simpleQuotients</a> : budget -&gt; {<a href="#fld-simplequotients.minorder">minOrder</a> : IntInf.int, <a href="#fld-simplequotients.maxorder">maxOrder</a> : IntInf.int} -&gt; fp_group -&gt; simple_quot_result list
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

### <a name="type-fp_group"></a>`fp_group`

```sml
type fp_group
```

Finitely presented group handle ([`FP_GROUP.t`](../sig/FP_GROUP.md#type-t), refined via `where type`).

### <a name="type-word"></a>`word`

```sml
eqtype word
```

Freely reduced word ([`FREE_GROUP.word`](../sig/FREE_GROUP.md#type-word), refined via `where type`).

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

### <a name="type-gpc_group"></a>`gpc_group`

```sml
type gpc_group
```

Polycyclic group handle ([`GPC_GROUP.t`](../sig/GPC_GROUP.md#type-t), refined via `where type`).

### <a name="type-gpc_elt"></a>`gpc_elt`

```sml
eqtype gpc_elt
```

Element type of a polycyclic group ([`GPC_GROUP.elt`](../sig/GPC_GROUP.md#type-elt), refined via `where type`).

### <a name="type-perm_group"></a>`perm_group`

```sml
type perm_group
```

Permutation group handle ([`PERM_GROUP.t`](../sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-pq_opts"></a>`pq_opts`

```sml
type pq_opts = {
  prime : IntInf.int,
  pClass : int,
  exponentBound : IntInf.int option
}
```

Options for Havas-Newman `p`\-quotient construction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pq_opts.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-pq_opts.pclass"></a>`pClass` | `int` |  |
| <a name="fld-pq_opts.exponentbound"></a>`exponentBound` | `IntInf.int option` |  |

### <a name="type-pq_result"></a>`pq_result`

```sml
type pq_result = {
  quot : pc_group,
  hom : (word, pc_elt) MathMap.hom,
  pClass : int,
  classRanks : int list
}
```

Result of [`pQuotient`](#val-pquotient) giving the largest finite `p`\-quotient of bounded exponent-`p` class.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pq_result.quot"></a>`quot` | `pc_group` |  |
| <a name="fld-pq_result.hom"></a>`hom` | `(word, pc_elt) MathMap.hom` |  |
| <a name="fld-pq_result.pclass"></a>`pClass` | `int` |  |
| <a name="fld-pq_result.classranks"></a>`classRanks` | `int list` |  |

### <a name="type-nq_result"></a>`nq_result`

```sml
type nq_result = {
  quot : gpc_group,
  hom : (word, gpc_elt) MathMap.hom,
  nilpClass : int
}
```

Result of Nickel's [`nilpotentQuotient`](#val-nilpotentquotient) giving the largest class-`c` nilpotent quotient as a [`GPC_GROUP.t`](../sig/GPC_GROUP.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nq_result.quot"></a>`quot` | `gpc_group` |  |
| <a name="fld-nq_result.hom"></a>`hom` | `(word, gpc_elt) MathMap.hom` |  |
| <a name="fld-nq_result.nilpclass"></a>`nilpClass` | `int` |  |

### <a name="type-sq_opts"></a>`sq_opts`

```sml
type sq_opts = {
  orderBound : IntInf.int option,
  primes : IntInf.int list option
}
```

Options for bounded soluble quotient search.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sq_opts.orderbound"></a>`orderBound` | `IntInf.int option` |  |
| <a name="fld-sq_opts.primes"></a>`primes` | `IntInf.int list option` |  |

### <a name="type-gq_result"></a>`gq_result`

```sml
type gq_result = {
  target : perm_group,
  hom : (word, Perm.t) MathMap.hom,
  genImages : Perm.t vector
}
```

Result of searching for epimorphisms from an FP group onto a finite target permutation group.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gq_result.target"></a>`target` | `perm_group` |  |
| <a name="fld-gq_result.hom"></a>`hom` | `(word, Perm.t) MathMap.hom` |  |
| <a name="fld-gq_result.genimages"></a>`genImages` | `Perm.t vector` |  |

### <a name="type-simple_quot_result"></a>`simple_quot_result`

```sml
type simple_quot_result = {
  name : string,
  quot : perm_group,
  hom : (word, Perm.t) MathMap.hom
}
```

Simple quotient record naming the simple target and epimorphism.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simple_quot_result.name"></a>`name` | `string` |  |
| <a name="fld-simple_quot_result.quot"></a>`quot` | `perm_group` |  |
| <a name="fld-simple_quot_result.hom"></a>`hom` | `(word, Perm.t) MathMap.hom` |  |

## Quotient algorithms

### <a name="val-abelianquotient"></a>`abelianQuotient`

```sml
val abelianQuotient : fp_group -> {quot : AbelianGroup.t, hom : (word, AbelianGroup.elt) MathMap.hom}
```

`abelianQuotient g` computes `g / [g, g]` via [`AbelianGroup.fromRelations`](../../algebra/sig/ABELIAN_GROUP.md#val-fromrelations) with canonical projection.

**Equivalents** Magma V2.30 `AbelianQuotient`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abelianquotient.quot"></a>`quot` | `AbelianGroup.t` |  |
| <a name="fld-abelianquotient.hom"></a>`hom` | `(word, AbelianGroup.elt) MathMap.hom` |  |

### <a name="val-pquotient"></a>`pQuotient`

```sml
val pQuotient : budget -> pq_opts -> fp_group -> pq_result
```

`pQuotient bdg opts g` computes the maximal `p`\-quotient of `g` of exponent-`p` class `<= #pClass opts`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `#prime opts` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `#pClass opts < 1`.

**Equivalents** Magma V2.30 [`pQuotient`](#val-pquotient); GAP `ANUPQ`.

### <a name="val-nilpotentquotient"></a>`nilpotentQuotient`

```sml
val nilpotentQuotient : budget -> {nilpClass : int} -> fp_group -> nq_result
```

`nilpotentQuotient bdg {nilpClass} g` computes the largest nilpotent quotient of `g` of class `<= nilpClass`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `nilpClass < 0`.

**Equivalents** Magma V2.30 `NilpotentQuotient`; GAP `nq`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nilpotentquotient.nilpclass"></a>`nilpClass` | `int` |  |

### <a name="val-solublequotient"></a>`solubleQuotient`

```sml
val solubleQuotient : budget -> sq_opts -> fp_group -> ({quot : pc_group, hom : (word, pc_elt) MathMap.hom}, string) MathError.decision
```

`solubleQuotient bdg opts g` computes a finite soluble quotient of `g` within `opts` and `bdg`.

**Equivalents** Magma V2.30 `SolubleQuotient`, `SolvableQuotient`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solublequotient.quot"></a>`quot` | `pc_group` |  |
| <a name="fld-solublequotient.hom"></a>`hom` | `(word, pc_elt) MathMap.hom` |  |

### <a name="val-gquotients"></a>`gQuotients`

```sml
val gQuotients : budget -> fp_group * perm_group -> gq_result list
```

`gQuotients bdg (g, target)` finds all epimorphisms `g ->> target` up to `Aut(target)` equivalence.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if search tree exceeds `#maxBacktrackNodes bdg`.

**Equivalents** Magma V2.30 `Homomorphisms`; GAP `GQuotients`.

### <a name="val-simplequotients"></a>`simpleQuotients`

```sml
val simpleQuotients : budget -> {minOrder : IntInf.int, maxOrder : IntInf.int} -> fp_group -> simple_quot_result list
```

`simpleQuotients bdg {minOrder, maxOrder} g` finds all epimorphisms of `g` onto finite simple groups in order range.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `minOrder < 2` or `maxOrder < minOrder`.

**Equivalents** Magma V2.30 `SimpleQuotients`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simplequotients.minorder"></a>`minOrder` | `IntInf.int` |  |
| <a name="fld-simplequotients.maxorder"></a>`maxOrder` | `IntInf.int` |  |

---

<sub>Generated by runedoc from lib/math/group/fp\_quotients\_sig.sml; do not edit.</sub>
