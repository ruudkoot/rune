# signature AUTO_HYP_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **AUTO_HYP_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/math/group/auto\_hyp\_group\_sig.sml](../../../../../lib/math/group/auto_hyp_group_sig.sml) |

## Synopsis

```sml
signature AUTO_HYP_GROUP
structure AutoHypGroup :> AUTO_HYP_GROUP where type fp_group = FpGroup.t and type rws_group = RwsGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AutoHypGroup`](../str/AutoHypGroup.md) | Automatic and hyperbolic groups (Magma V2.30 Chapter `H84`): Holt-Epstein shortlex automatic structures with word-difference DFAs, minimized word acceptors, generator multipliers, axiom verification, exact rational growth series via transfer-matrix characteristic polynomials, and Lyndon-Schupp small-cancellation `C'(1/6)` / Dehn hyperbolicity certification. | [lib/math/group/auto\_hyp\_group.sml](../../../../../lib/math/group/auto_hyp_group.sml) |

Automatic and hyperbolic groups (`H84`): word-difference automata, growth
series, and small-cancellation `C'(1/6)` hyperbolicity.

Builds Holt-Epstein word-difference automata and verified shortlex automatic
structures, computes exact rational growth functions, and certifies Gromov
hyperbolicity via `C'(1/6)` Dehn shortening rules.

**Equivalents** Magma V2.30 `H84` (`Automatic Groups`), `AutomaticGroup`,
`WordAcceptor`, `GrowthFunction`, `Order`, `Reduce`, `IsHyperbolic`;
GAP 4.12.1 `kbmag` (`AutomaticStructure`, `GrowthFunction`).

## Contents

[Types](#types) &middot;
[Automatic structure construction and word problem](#automatic-structure-construction-and-word-problem) &middot;
[Rational growth series and enumeration](#rational-growth-series-and-enumeration) &middot;
[Small cancellation and Gromov hyperbolicity](#small-cancellation-and-gromov-hyperbolicity)

## Interface

<pre>
signature AUTO_HYP_GROUP =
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
  type <a href="#type-rws_group">rws_group</a>
  type <a href="#type-word">word</a> = int vector
  type <a href="#type-dfa">dfa</a>
  type <a href="#type-growth_series">growth_series</a> = {
    <a href="#fld-growth_series.num">num</a> : IntInf.int vector,
    <a href="#fld-growth_series.den">den</a> : IntInf.int vector
  }
  type <a href="#type-t">t</a>
  type <a href="#type-small_cancel_cert">small_cancel_cert</a> = {
    <a href="#fld-small_cancel_cert.piecebound">pieceBound</a> : Rational.t,
    <a href="#fld-small_cancel_cert.iscprimeonesixth">isCPrimeOneSixth</a> : bool,
    <a href="#fld-small_cancel_cert.dehnrules">dehnRules</a> : (word * word) list
  }
  val <a href="#val-automaticstructure">automaticStructure</a> : budget -&gt; fp_group -&gt; (t, int) MathError.decision
  val <a href="#val-fromrwsgroup">fromRwsGroup</a> : budget -&gt; rws_group -&gt; (t, int) MathError.decision
  val <a href="#val-wordacceptor">wordAcceptor</a> : t -&gt; dfa
  val <a href="#val-dfanumstates">dfaNumStates</a> : dfa -&gt; int
  val <a href="#val-dfaaccepts">dfaAccepts</a> : dfa * word -&gt; bool
  val <a href="#val-dfalanguagesize">dfaLanguageSize</a> : dfa -&gt; IntInf.int option
  val <a href="#val-reduce">reduce</a> : t * word -&gt; word
  val <a href="#val-equalword">equalWord</a> : t * word * word -&gt; bool
  val <a href="#val-orderopt">orderOpt</a> : t -&gt; IntInf.int option
  val <a href="#val-growthseries">growthSeries</a> : t -&gt; growth_series
  val <a href="#val-growthratfunc">growthRatFunc</a> : t -&gt; Rational.t RatFunc.rfrac
  val <a href="#val-growthcoeffs">growthCoeffs</a> : t * int -&gt; IntInf.int vector
  val <a href="#val-enumeratewords">enumerateWords</a> : budget -&gt; t * int -&gt; word list
  val <a href="#val-testsmallcancellation">testSmallCancellation</a> : fp_group -&gt; small_cancel_cert
  val <a href="#val-ishyperbolic">isHyperbolic</a> : budget -&gt; fp_group -&gt; (bool, small_cancel_cert) MathError.decision
  val <a href="#val-dehnreduce">dehnReduce</a> : small_cancel_cert * word -&gt; word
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

### <a name="type-rws_group"></a>`rws_group`

```sml
type rws_group
```

Group rewrite system handle ([`RWS_GROUP.t`](../sig/RWS_GROUP.md#type-t), refined via `where type`).

### <a name="type-word"></a>`word`

```sml
type word = int vector
```

Signed free-group word (`+i` \= `g_i`, `~i` \= `g_i^-1`, `1 <= i <= n`).

### <a name="type-dfa"></a>`dfa`

```sml
type dfa
```

Immutable deterministic finite automaton over the signed generator alphabet.

### <a name="type-growth_series"></a>`growth_series`

```sml
type growth_series = {
  num : IntInf.int vector,
  den : IntInf.int vector
}
```

Exact rational growth function `num(x) / den(x)` as ascending integer coefficient vectors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-growth_series.num"></a>`num` | `IntInf.int vector` |  |
| <a name="fld-growth_series.den"></a>`den` | `IntInf.int vector` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Verified shortlex automatic structure carrying word acceptor, word-difference DFA, and multipliers.

### <a name="type-small_cancel_cert"></a>`small_cancel_cert`

```sml
type small_cancel_cert = {
  pieceBound : Rational.t,
  isCPrimeOneSixth : bool,
  dehnRules : (word * word) list
}
```

Small-cancellation `C'(1/6)` analysis and Dehn shortening rules for a presentation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-small_cancel_cert.piecebound"></a>`pieceBound` | `Rational.t` | Maximum ratio `\|piece\| / \|relator\|` across all symmetrized relators. |
| <a name="fld-small_cancel_cert.iscprimeonesixth"></a>`isCPrimeOneSixth` | `bool` | `true` iff `pieceBound < 1/6`, certifying Gromov hyperbolicity. |
| <a name="fld-small_cancel_cert.dehnrules"></a>`dehnRules` | `(word * word) list` | Length-reducing Dehn rewrite rules `u -> v` (`\|v\| < \|u\|`). |

## Automatic structure construction and word problem

### <a name="val-automaticstructure"></a>`automaticStructure`

```sml
val automaticStructure : budget -> fp_group -> (t, int) MathError.decision
```

`automaticStructure bdg g` constructs and axiom-verifies a shortlex automatic structure for `g`.

Returns `Decided autoStruct` when Holt-Epstein axioms verify, or `Undetermined` on FSA/rule budget cap.

**Equivalents** Magma V2.30 `AutomaticGroup`; GAP `AutomaticStructure`.

### <a name="val-fromrwsgroup"></a>`fromRwsGroup`

```sml
val fromRwsGroup : budget -> rws_group -> (t, int) MathError.decision
```

`fromRwsGroup bdg rws` derives a verified shortlex automatic structure from a confluent/partial `rws`.

### <a name="val-wordacceptor"></a>`wordAcceptor`

```sml
val wordAcceptor : t -> dfa
```

`wordAcceptor ag` returns the minimized word-acceptor DFA accepting unique shortlex normal forms.

**Equivalents** Magma V2.30 `WordAcceptor`.

### <a name="val-dfanumstates"></a>`dfaNumStates`

```sml
val dfaNumStates : dfa -> int
```

`dfaNumStates d` returns the number of states in `d`.

### <a name="val-dfaaccepts"></a>`dfaAccepts`

```sml
val dfaAccepts : dfa * word -> bool
```

`dfaAccepts (d, w)` tests whether DFA `d` accepts word `w`.

### <a name="val-dfalanguagesize"></a>`dfaLanguageSize`

```sml
val dfaLanguageSize : dfa -> IntInf.int option
```

`dfaLanguageSize d` returns `SOME k` if `L(d)` is finite, or `NONE` if infinite.

### <a name="val-reduce"></a>`reduce`

```sml
val reduce : t * word -> word
```

`reduce (ag, w)` computes the unique shortlex normal form of `w` using `ag`.

**Equivalents** Magma V2.30 `Reduce`.

### <a name="val-equalword"></a>`equalWord`

```sml
val equalWord : t * word * word -> bool
```

`equalWord (ag, u, v)` solves the exact word problem `u = v` in `ag`.

### <a name="val-orderopt"></a>`orderOpt`

```sml
val orderOpt : t -> IntInf.int option
```

`orderOpt ag` returns `SOME |ag|` if finite, or `NONE` if infinite.

**Equivalents** Magma V2.30 `Order` on `GrpAtc`.

## Rational growth series and enumeration

### <a name="val-growthseries"></a>`growthSeries`

```sml
val growthSeries : t -> growth_series
```

`growthSeries ag` computes the exact rational growth function `sum |S_k| x^k = num(x)/den(x)`.

**Equivalents** Magma V2.30 `GrowthFunction`.

### <a name="val-growthratfunc"></a>`growthRatFunc`

```sml
val growthRatFunc : t -> Rational.t RatFunc.rfrac
```

`growthRatFunc ag` returns the rational growth function as a canonical `Rational.t RatFunc.rfrac`.

### <a name="val-growthcoeffs"></a>`growthCoeffs`

```sml
val growthCoeffs : t * int -> IntInf.int vector
```

`growthCoeffs (ag, maxLen)` returns `[c_0, c_1, ..., c_maxLen]` counting elements of geodesic length `k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `maxLen < 0`.

### <a name="val-enumeratewords"></a>`enumerateWords`

```sml
val enumerateWords : budget -> t * int -> word list
```

`enumerateWords bdg (ag, maxLen)` enumerates all accepted normal-form words of length `<= maxLen`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `maxLen < 0` or `Budget` if count exceeds `#maxCosets bdg`.

## Small cancellation and Gromov hyperbolicity

### <a name="val-testsmallcancellation"></a>`testSmallCancellation`

```sml
val testSmallCancellation : fp_group -> small_cancel_cert
```

`testSmallCancellation g` computes the symmetrized piece ratio `C'(lambda)` and Dehn rules for `g`.

### <a name="val-ishyperbolic"></a>`isHyperbolic`

```sml
val isHyperbolic : budget -> fp_group -> (bool, small_cancel_cert) MathError.decision
```

`isHyperbolic bdg g` certifies Gromov hyperbolicity when `C'(1/6)` or thin-triangle verification succeeds.

Returns `Decided true` when certified hyperbolic, `Decided false` when a `Z^2` obstruction is proved,
or `Undetermined` with the partial [`small_cancel_cert`](#type-small_cancel_cert).

### <a name="val-dehnreduce"></a>`dehnReduce`

```sml
val dehnReduce : small_cancel_cert * word -> word
```

`dehnReduce (cert, w)` greedily shortens `w` using Dehn rules in `cert` (exact word problem when `isCPrimeOneSixth`).

---

<sub>Generated by runedoc from lib/math/group/auto\_hyp\_group\_sig.sml; do not edit.</sub>
