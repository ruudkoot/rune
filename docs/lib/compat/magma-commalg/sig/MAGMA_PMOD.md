# signature MAGMA_PMOD

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_PMOD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_pmod\_sig.sml](../../../../../lib/compat/magma/commalg/magma_pmod_sig.sml) |

## Synopsis

```sml
signature MAGMA_PMOD
structure MagmaPMod :> MAGMA_PMOD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaPMod`](../str/MagmaPMod.md) | Typed Magma V2.30 multivariate polynomial module facade (`H119`: `ModMPol`), dispatching directly to `PModule`. | [lib/compat/magma/commalg/magma\_pmod.sml](../../../../../lib/compat/magma/commalg/magma_pmod.sml) |

Typed Magma V2.30 multivariate polynomial module facade (`H119`: `ModMPol`),
wrapping [`P_MODULE`](../../../math/commalg/sig/P_MODULE.md) free/sub/quotient graded modules, syzygies, minimal
free resolutions, Betti tables, regularity, depth, [`Hom`](#val-hom), [`Ext`](#val-ext), [`Tor`](#val-tor),
annihilators, and Fitting ideals.

**Equivalents** Magma V2.30 Handbook Chapter H119 (`ModMPol`).

## Interface

<pre>
signature MAGMA_PMOD =
sig
  type 'a <a href="#type-mod_mpol">mod_mpol</a>
  type <a href="#type-betti_table">betti_table</a> = {
    <a href="#fld-betti_table.minshift">minShift</a> : int,
    <a href="#fld-betti_table.maxshift">maxShift</a> : int,
    <a href="#fld-betti_table.maxhomdeg">maxHomDeg</a> : int,
    <a href="#fld-betti_table.entries">entries</a> : int vector vector
  }
  type 'a <a href="#type-free_res">free_res</a> = {
    <a href="#fld-free_res.ranks">ranks</a> : int vector,
    <a href="#fld-free_res.shifts">shifts</a> : int vector vector,
    <a href="#fld-free_res.differentials">differentials</a> : 'a MPoly.mpoly vector vector vector,
    <a href="#fld-free_res.betti">betti</a> : betti_table,
    <a href="#fld-free_res.isminimal">isMinimal</a> : bool
  }
  val <a href="#val-freemodule">FreeModule</a> : 'a RingCtx.field_ctx * string vector * int vector -&gt; 'a mod_mpol
  val <a href="#val-submodule">Submodule</a> : 'a mod_mpol * 'a MPoly.mpoly vector list -&gt; 'a mod_mpol
  val <a href="#val-quotientmodule">QuotientModule</a> : 'a mod_mpol * 'a MPoly.mpoly vector list -&gt; 'a mod_mpol
  val <a href="#val-syzygymodule">SyzygyModule</a> : MathBudget.t * 'a mod_mpol -&gt; ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-minimalfreeresolution">MinimalFreeResolution</a> :
      MathBudget.t * 'a mod_mpol -&gt; ('a free_res, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-bettitable">BettiTable</a> : MathBudget.t * 'a mod_mpol -&gt; (betti_table, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-regularity">Regularity</a> : MathBudget.t * 'a mod_mpol -&gt; (int, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-homologicaldimension">HomologicalDimension</a> : MathBudget.t * 'a mod_mpol -&gt; (int, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-depth">Depth</a> : MathBudget.t * 'a mod_mpol -&gt; (int, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-hom">Hom</a> : MathBudget.t * 'a mod_mpol * 'a mod_mpol -&gt; ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-ext">Ext</a> : MathBudget.t * int * 'a mod_mpol * 'a mod_mpol -&gt; ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-tor">Tor</a> : MathBudget.t * int * 'a mod_mpol * 'a mod_mpol -&gt; ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-annihilator">Annihilator</a> : MathBudget.t * 'a mod_mpol -&gt; ('a MPoly.mpoly list, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-fittingideal">FittingIdeal</a> : MathBudget.t * 'a mod_mpol * int -&gt; ('a MPoly.mpoly list, 'a MPoly.mpoly vector list) MathError.decision
end
</pre>

### <a name="type-mod_mpol"></a>`mod_mpol`

```sml
type 'a mod_mpol
```

Graded multivariate polynomial module handle over `K[x_1, ..., x_n]`.

### <a name="type-betti_table"></a>`betti_table`

```sml
type betti_table = {
  minShift : int,
  maxShift : int,
  maxHomDeg : int,
  entries : int vector vector
}
```

Graded Betti table matching [`P_MODULE.betti_table`](../../../math/commalg/sig/P_MODULE.md#type-betti_table).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-betti_table.minshift"></a>`minShift` | `int` |  |
| <a name="fld-betti_table.maxshift"></a>`maxShift` | `int` |  |
| <a name="fld-betti_table.maxhomdeg"></a>`maxHomDeg` | `int` |  |
| <a name="fld-betti_table.entries"></a>`entries` | `int vector vector` |  |

### <a name="type-free_res"></a>`free_res`

```sml
type 'a free_res = {
  ranks : int vector,
  shifts : int vector vector,
  differentials : 'a MPoly.mpoly vector vector vector,
  betti : betti_table,
  isMinimal : bool
}
```

Free resolution record matching [`P_MODULE.free_resolution`](../../../math/commalg/sig/P_MODULE.md#type-free_resolution).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-free_res.ranks"></a>`ranks` | `int vector` |  |
| <a name="fld-free_res.shifts"></a>`shifts` | `int vector vector` |  |
| <a name="fld-free_res.differentials"></a>`differentials` | `'a MPoly.mpoly vector vector vector` |  |
| <a name="fld-free_res.betti"></a>`betti` | `betti_table` |  |
| <a name="fld-free_res.isminimal"></a>`isMinimal` | `bool` |  |

### <a name="val-freemodule"></a>`FreeModule`

```sml
val FreeModule : 'a RingCtx.field_ctx * string vector * int vector -> 'a mod_mpol
```

`FreeModule (fctx, vars, shifts)` constructs the graded free module over `K[vars]` with shifts `shifts`.

**Equivalents** Magma V2.30 [`FreeModule`](#val-freemodule).

### <a name="val-submodule"></a>`Submodule`

```sml
val Submodule : 'a mod_mpol * 'a MPoly.mpoly vector list -> 'a mod_mpol
```

`Submodule (M, gens)` constructs the submodule generated by polynomial vectors `gens` in `M`.

**Equivalents** Magma V2.30 `sub<M | gens>`.

### <a name="val-quotientmodule"></a>`QuotientModule`

```sml
val QuotientModule : 'a mod_mpol * 'a MPoly.mpoly vector list -> 'a mod_mpol
```

`QuotientModule (M, rels)` constructs the quotient module `M / <rels>`.

**Equivalents** Magma V2.30 `quo<M | rels>`.

### <a name="val-syzygymodule"></a>`SyzygyModule`

```sml
val SyzygyModule : MathBudget.t * 'a mod_mpol -> ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision
```

`SyzygyModule (bdg, M)` computes the first syzygy module of `M`.

**Equivalents** Magma V2.30 [`SyzygyModule`](#val-syzygymodule).

### <a name="val-minimalfreeresolution"></a>`MinimalFreeResolution`

```sml
val MinimalFreeResolution :
    MathBudget.t * 'a mod_mpol -> ('a free_res, 'a MPoly.mpoly vector list) MathError.decision
```

`MinimalFreeResolution (bdg, M)` computes the minimal graded free resolution of `M`.

**Equivalents** Magma V2.30 [`MinimalFreeResolution`](#val-minimalfreeresolution).

### <a name="val-bettitable"></a>`BettiTable`

```sml
val BettiTable : MathBudget.t * 'a mod_mpol -> (betti_table, 'a MPoly.mpoly vector list) MathError.decision
```

`BettiTable (bdg, M)` returns the graded Betti table of `M`.

**Equivalents** Magma V2.30 [`BettiTable`](#val-bettitable).

### <a name="val-regularity"></a>`Regularity`

```sml
val Regularity : MathBudget.t * 'a mod_mpol -> (int, 'a MPoly.mpoly vector list) MathError.decision
```

`Regularity (bdg, M)` returns the Castelnuovo-Mumford regularity of `M`.

**Equivalents** Magma V2.30 [`Regularity`](#val-regularity).

### <a name="val-homologicaldimension"></a>`HomologicalDimension`

```sml
val HomologicalDimension : MathBudget.t * 'a mod_mpol -> (int, 'a MPoly.mpoly vector list) MathError.decision
```

`HomologicalDimension (bdg, M)` returns the projective dimension of `M`.

**Equivalents** Magma V2.30 [`HomologicalDimension`](#val-homologicaldimension).

### <a name="val-depth"></a>`Depth`

```sml
val Depth : MathBudget.t * 'a mod_mpol -> (int, 'a MPoly.mpoly vector list) MathError.decision
```

`Depth (bdg, M)` returns the Auslander-Buchsbaum depth of `M`.

**Equivalents** Magma V2.30 [`Depth`](#val-depth).

### <a name="val-hom"></a>`Hom`

```sml
val Hom : MathBudget.t * 'a mod_mpol * 'a mod_mpol -> ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision
```

`Hom (bdg, M, N)` computes `Hom_P(M, N)`.

**Equivalents** Magma V2.30 [`Hom`](#val-hom).

### <a name="val-ext"></a>`Ext`

```sml
val Ext : MathBudget.t * int * 'a mod_mpol * 'a mod_mpol -> ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision
```

`Ext (bdg, k, M, N)` computes `Ext^k_P(M, N)`.

**Equivalents** Magma V2.30 [`Ext`](#val-ext).

### <a name="val-tor"></a>`Tor`

```sml
val Tor : MathBudget.t * int * 'a mod_mpol * 'a mod_mpol -> ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision
```

`Tor (bdg, k, M, N)` computes `Tor_k^P(M, N)`.

**Equivalents** Magma V2.30 [`Tor`](#val-tor).

### <a name="val-annihilator"></a>`Annihilator`

```sml
val Annihilator : MathBudget.t * 'a mod_mpol -> ('a MPoly.mpoly list, 'a MPoly.mpoly vector list) MathError.decision
```

`Annihilator (bdg, M)` returns generators of `Ann_P(M)`.

**Equivalents** Magma V2.30 [`Annihilator`](#val-annihilator).

### <a name="val-fittingideal"></a>`FittingIdeal`

```sml
val FittingIdeal : MathBudget.t * 'a mod_mpol * int -> ('a MPoly.mpoly list, 'a MPoly.mpoly vector list) MathError.decision
```

`FittingIdeal (bdg, M, k)` returns generators of the `k`\-th Fitting ideal of `M`.

**Equivalents** Magma V2.30 [`FittingIdeal`](#val-fittingideal).

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_pmod\_sig.sml; do not edit.</sub>
