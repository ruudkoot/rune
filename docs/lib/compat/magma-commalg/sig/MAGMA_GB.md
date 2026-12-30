# signature MAGMA_GB

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_gb\_sig.sml](../../../../../lib/compat/magma/commalg/magma_gb_sig.sml) |

## Synopsis

```sml
signature MAGMA_GB
structure MagmaGB :> MAGMA_GB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGB`](../str/MagmaGB.md) | Typed Magma V2.30 Groebner basis facade (`H115`: `GB`), dispatching directly to `GroebnerCtx`, `F4`, `Fglm`, `GbWalk`, `HilbertGb`, and `PolyIdeal`. | [lib/compat/magma/commalg/magma\_gb.sml](../../../../../lib/compat/magma/commalg/magma_gb.sml) |

Typed Magma V2.30 Groebner basis facade (`H115`: `GB`), wrapping
[`GroebnerCtx`](../../../math/poly/str/GroebnerCtx.md), [`F4`](../../../math/commalg/sig/F4.md), [`Fglm`](../../../math/commalg/str/Fglm.md), [`GbWalk`](../../../math/commalg/str/GbWalk.md), and [`HilbertGb`](../../../math/commalg/str/HilbertGb.md).

**Equivalents** Magma V2.30 Handbook Chapter H115 ([`GroebnerBasis`](#val-groebnerbasis), `Faugere`,
[`FGLM`](../../../math/commalg/sig/FGLM.md), `Walk`, `HilbertDriven`).

## Interface

<pre>
signature MAGMA_GB =
sig
  datatype <a href="#type-gb_engine">gb_engine</a> =
      <a href="#con-autoengine">AutoEngine</a>
    | <a href="#con-buchbergerengine">BuchbergerEngine</a>
    | <a href="#con-f4engine">F4Engine</a>
    | <a href="#con-fglmengine">FglmEngine</a>
    | <a href="#con-walkengine">WalkEngine</a>
    | <a href="#con-hilbertengine">HilbertEngine</a>
  type <a href="#type-gb_options">gb_options</a> = {
    <a href="#fld-gb_options.engine">engine</a> : gb_engine,
    <a href="#fld-gb_options.budget">budget</a> : MathBudget.t
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : gb_options
  val <a href="#val-groebnerbasis">GroebnerBasis</a> :
      gb_options * 'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly list
      -&gt; ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
  val <a href="#val-groebnerbasisz">GroebnerBasisZ</a> :
      gb_options * GroebnerCtx.ring * IntInf.int MPoly.mpoly list
      -&gt; (IntInf.int MPoly.mpoly list, IntInf.int MPoly.mpoly list) MathError.decision
  val <a href="#val-normalform">NormalForm</a> :
      'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly * 'a MPoly.mpoly list
      -&gt; 'a MPoly.mpoly
  val <a href="#val-changeorder">ChangeOrder</a> :
      gb_options * 'a RingCtx.field_ctx
      * {<a href="#fld-changeorder.sourcering">sourceRing</a> : GroebnerCtx.ring, <a href="#fld-changeorder.sourcegb">sourceGb</a> : 'a MPoly.mpoly list, <a href="#fld-changeorder.targetorder">targetOrder</a> : GroebnerCtx.mono_order}
      -&gt; ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
  val <a href="#val-eliminationideal">EliminationIdeal</a> :
      gb_options * 'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly list * int
      -&gt; ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
end
</pre>

### <a name="type-gb_engine"></a>`gb_engine`

```sml
datatype gb_engine =
    AutoEngine
  | BuchbergerEngine
  | F4Engine
  | FglmEngine
  | WalkEngine
  | HilbertEngine
```

Engine selection option mirroring Magma `:` parameters (`Faugere`, [`FGLM`](../../../math/commalg/sig/FGLM.md), `Walk`, `Hilbert`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-autoengine"></a>`AutoEngine` |  |  |
| <a name="con-buchbergerengine"></a>`BuchbergerEngine` |  |  |
| <a name="con-f4engine"></a>`F4Engine` |  |  |
| <a name="con-fglmengine"></a>`FglmEngine` |  |  |
| <a name="con-walkengine"></a>`WalkEngine` |  |  |
| <a name="con-hilbertengine"></a>`HilbertEngine` |  |  |

### <a name="type-gb_options"></a>`gb_options`

```sml
type gb_options = {
  engine : gb_engine,
  budget : MathBudget.t
}
```

Optional parameters for [`GroebnerBasis`](#val-groebnerbasis).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gb_options.engine"></a>`engine` | `gb_engine` |  |
| <a name="fld-gb_options.budget"></a>`budget` | `MathBudget.t` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : gb_options
```

Default [`GroebnerBasis`](#val-groebnerbasis) options ([`AutoEngine`](#con-autoengine), [`MathBudget.default`](../../../math/algebra/sig/MATH_BUDGET.md#val-default)).

### <a name="val-groebnerbasis"></a>`GroebnerBasis`

```sml
val GroebnerBasis :
    gb_options * 'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly list
    -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
```

`GroebnerBasis (opts, fctx, r, gens)` computes the reduced Groebner basis of `<gens>` in `r`.

**Equivalents** Magma V2.30 [`GroebnerBasis`](#val-groebnerbasis).

### <a name="val-groebnerbasisz"></a>`GroebnerBasisZ`

```sml
val GroebnerBasisZ :
    gb_options * GroebnerCtx.ring * IntInf.int MPoly.mpoly list
    -> (IntInf.int MPoly.mpoly list, IntInf.int MPoly.mpoly list) MathError.decision
```

`GroebnerBasisZ (opts, r, gens)` computes a strong Groebner basis of `<gens>` over `Z`.

**Equivalents** Magma V2.30 [`GroebnerBasis`](#val-groebnerbasis) over `IntegerRing()`.

### <a name="val-normalform"></a>`NormalForm`

```sml
val NormalForm :
    'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly * 'a MPoly.mpoly list
    -> 'a MPoly.mpoly
```

`NormalForm (fctx, r, f, gb)` reduces `f` modulo `gb` in `r`.

**Equivalents** Magma V2.30 [`NormalForm`](#val-normalform).

### <a name="val-changeorder"></a>`ChangeOrder`

```sml
val ChangeOrder :
    gb_options * 'a RingCtx.field_ctx
    * {sourceRing : GroebnerCtx.ring, sourceGb : 'a MPoly.mpoly list, targetOrder : GroebnerCtx.mono_order}
    -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
```

`ChangeOrder (opts, fctx, {sourceRing, sourceGb, targetOrder})` converts `sourceGb` to `targetOrder` via FGLM, Walk, or Hilbert-driven GB.

**Equivalents** Magma V2.30 [`ChangeOrder`](#val-changeorder).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-changeorder.sourcering"></a>`sourceRing` | `GroebnerCtx.ring` |  |
| <a name="fld-changeorder.sourcegb"></a>`sourceGb` | `'a MPoly.mpoly list` |  |
| <a name="fld-changeorder.targetorder"></a>`targetOrder` | `GroebnerCtx.mono_order` |  |

### <a name="val-eliminationideal"></a>`EliminationIdeal`

```sml
val EliminationIdeal :
    gb_options * 'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly list * int
    -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
```

`EliminationIdeal (opts, fctx, r, gens, keepFromIdx)` computes the elimination ideal `<gens> cap K[x_{keepFromIdx}, ...]`.

**Equivalents** Magma V2.30 [`EliminationIdeal`](#val-eliminationideal).

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_gb\_sig.sml; do not edit.</sub>
