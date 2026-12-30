# signature MAGMA_GRP_ATC

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_ATC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_rws\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_rws_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_ATC
structure MagmaGrpAtc :> MAGMA_GRP_ATC where type fp_grp = FpGroup.t and type grp = AutoHypGroup.t and type dfa = AutoHypGroup.dfa
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpAtc`](../str/MagmaGrpAtc.md) | Magma V2.30 automatic and hyperbolic group compatibility facade (`H84`). | [lib/compat/magma/group/magma\_grp\_rws.sml](../../../../../lib/compat/magma/group/magma_grp_rws.sml) |

Magma V2.30 automatic and hyperbolic group compatibility facade (`H84`).

**Equivalents** Magma V2.30 `H84` (`Automatic Groups`), [`AutomaticGroup`](#val-automaticgroup),
[`WordAcceptor`](#val-wordacceptor), [`GrowthFunction`](#val-growthfunction), `Order`, [`Reduce`](#val-reduce), [`IsHyperbolic`](#val-ishyperbolic).

## Interface

<pre>
signature MAGMA_GRP_ATC =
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
  type <a href="#type-fp_grp">fp_grp</a>
  type <a href="#type-grp">grp</a>
  type <a href="#type-dfa">dfa</a>
  type <a href="#type-word">word</a> = int vector
  type <a href="#type-growth_series">growth_series</a> = {
    <a href="#fld-growth_series.num">num</a> : IntInf.int vector,
    <a href="#fld-growth_series.den">den</a> : IntInf.int vector
  }
  type <a href="#type-small_cancel_cert">small_cancel_cert</a> = {
    <a href="#fld-small_cancel_cert.piecebound">pieceBound</a> : Rational.t,
    <a href="#fld-small_cancel_cert.iscprimeonesixth">isCPrimeOneSixth</a> : bool,
    <a href="#fld-small_cancel_cert.dehnrules">dehnRules</a> : (word * word) list
  }
  val <a href="#val-automaticgroup">AutomaticGroup</a> : budget -&gt; fp_grp -&gt; (grp, int) MathError.decision
  val <a href="#val-wordacceptor">WordAcceptor</a> : grp -&gt; dfa
  val <a href="#val-reduce">Reduce</a> : grp * word -&gt; word
  val <a href="#val-equalword">EqualWord</a> : grp * word * word -&gt; bool
  val <a href="#val-orderopt">OrderOpt</a> : grp -&gt; IntInf.int option
  val <a href="#val-growthfunction">GrowthFunction</a> : grp -&gt; growth_series
  val <a href="#val-growthcoeffs">GrowthCoeffs</a> : grp * int -&gt; IntInf.int vector
  val <a href="#val-ishyperbolic">IsHyperbolic</a> : budget -&gt; fp_grp -&gt; (bool, small_cancel_cert) MathError.decision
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

### <a name="type-fp_grp"></a>`fp_grp`

```sml
type fp_grp
```

Finitely presented group handle ([`FP_GROUP.t`](../../../math/group/sig/FP_GROUP.md#type-t), refined via `where type`).

### <a name="type-grp"></a>`grp`

```sml
type grp
```

Verified automatic group handle ([`AUTO_HYP_GROUP.t`](../../../math/group/sig/AUTO_HYP_GROUP.md#type-t), refined via `where type`).

### <a name="type-dfa"></a>`dfa`

```sml
type dfa
```

Word-acceptor DFA handle ([`AUTO_HYP_GROUP.dfa`](../../../math/group/sig/AUTO_HYP_GROUP.md#type-dfa), refined via `where type`).

### <a name="type-word"></a>`word`

```sml
type word = int vector
```

Signed free-group word.

### <a name="type-growth_series"></a>`growth_series`

```sml
type growth_series = {
  num : IntInf.int vector,
  den : IntInf.int vector
}
```

Exact rational growth function `num(x) / den(x)` with ascending integer coefficients.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-growth_series.num"></a>`num` | `IntInf.int vector` |  |
| <a name="fld-growth_series.den"></a>`den` | `IntInf.int vector` |  |

### <a name="type-small_cancel_cert"></a>`small_cancel_cert`

```sml
type small_cancel_cert = {
  pieceBound : Rational.t,
  isCPrimeOneSixth : bool,
  dehnRules : (word * word) list
}
```

Small-cancellation certificate matching [`AUTO_HYP_GROUP.small_cancel_cert`](../../../math/group/sig/AUTO_HYP_GROUP.md#type-small_cancel_cert).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-small_cancel_cert.piecebound"></a>`pieceBound` | `Rational.t` |  |
| <a name="fld-small_cancel_cert.iscprimeonesixth"></a>`isCPrimeOneSixth` | `bool` |  |
| <a name="fld-small_cancel_cert.dehnrules"></a>`dehnRules` | `(word * word) list` |  |

### <a name="val-automaticgroup"></a>`AutomaticGroup`

```sml
val AutomaticGroup : budget -> fp_grp -> (grp, int) MathError.decision
```

`AutomaticGroup bdg g` constructs and axiom-verifies a shortlex automatic structure for `g`.

### <a name="val-wordacceptor"></a>`WordAcceptor`

```sml
val WordAcceptor : grp -> dfa
```

`WordAcceptor ag` returns the minimized word-acceptor DFA of `ag`.

### <a name="val-reduce"></a>`Reduce`

```sml
val Reduce : grp * word -> word
```

`Reduce (ag, w)` computes the unique shortlex normal form of `w`.

### <a name="val-equalword"></a>`EqualWord`

```sml
val EqualWord : grp * word * word -> bool
```

`EqualWord (ag, u, v)` solves the exact word problem `u = v` in `ag`.

### <a name="val-orderopt"></a>`OrderOpt`

```sml
val OrderOpt : grp -> IntInf.int option
```

`OrderOpt ag` returns `SOME |ag|` if finite, else `NONE`.

### <a name="val-growthfunction"></a>`GrowthFunction`

```sml
val GrowthFunction : grp -> growth_series
```

`GrowthFunction ag` returns the exact rational growth series `{num, den}` of `ag`.

### <a name="val-growthcoeffs"></a>`GrowthCoeffs`

```sml
val GrowthCoeffs : grp * int -> IntInf.int vector
```

`GrowthCoeffs (ag, maxLen)` returns `[c_0, ..., c_maxLen]` of geodesic sphere sizes.

### <a name="val-ishyperbolic"></a>`IsHyperbolic`

```sml
val IsHyperbolic : budget -> fp_grp -> (bool, small_cancel_cert) MathError.decision
```

`IsHyperbolic bdg g` tests Gromov hyperbolicity via `C'(1/6)` and Dehn certification.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_rws\_sig.sml; do not edit.</sub>
