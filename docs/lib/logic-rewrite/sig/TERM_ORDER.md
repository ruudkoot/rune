# signature TERM_ORDER

[Term rewriting and completion core](../README.md) &rsaquo; Logic and solvers &rsaquo; **TERM_ORDER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/logic/rewrite/term\_order\_sig.sml](../../../../lib/logic/rewrite/term_order_sig.sml) |

## Synopsis

```sml
signature TERM_ORDER
structure TermOrder :> TERM_ORDER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TermOrder`](../str/TermOrder.md) |  | [lib/logic/rewrite/term\_order.sml](../../../../lib/logic/rewrite/term_order.sml) |

Reduction and simplification orders over first-order terms: Lexicographic
Path Order (LPO), Knuth-Bendix Order (KBO) with weight-admissibility
checking, and Multiset Path Order (MPO).

## Interface

<pre>
signature TERM_ORDER =
sig
  type <a href="#type-precedence">precedence</a> = Signature.symbol_id list
  type <a href="#type-kbo_weights">kbo_weights</a> = {
    <a href="#fld-kbo_weights.varweight">varWeight</a> : int,
    <a href="#fld-kbo_weights.symbolweights">symbolWeights</a> : (Signature.symbol_id * int) list,
    <a href="#fld-kbo_weights.defaultweight">defaultWeight</a> : int
  }
  datatype <a href="#type-order_spec">order_spec</a> =
      <a href="#con-lpo">Lpo</a> of precedence
    | <a href="#con-kbo">Kbo</a> of {<a href="#fld-kbo.precedence">precedence</a> : precedence, <a href="#fld-kbo.weights">weights</a> : kbo_weights}
    | <a href="#con-mpo">Mpo</a> of precedence
  datatype <a href="#type-order_rel">order_rel</a> =
      <a href="#con-greater">Greater</a>
    | <a href="#con-less">Less</a>
    | <a href="#con-equal">Equal</a>
    | <a href="#con-incomparable">Incomparable</a>
  datatype <a href="#type-orient_result">orient_result</a> =
      <a href="#con-orientlr">OrientLR</a>
    | <a href="#con-orientrl">OrientRL</a>
    | <a href="#con-unorientable">Unorientable</a>
  val <a href="#val-defaultkbo">defaultKbo</a> : Signature.t -&gt; order_spec
  val <a href="#val-defaultlpo">defaultLpo</a> : Signature.t -&gt; order_spec
  val <a href="#val-validateorder">validateOrder</a> : Signature.t * order_spec -&gt; unit
  val <a href="#val-compare">compare</a> : Signature.t * order_spec * Term.t * Term.t -&gt; order_rel
  val <a href="#val-greater">greater</a> : Signature.t * order_spec * Term.t * Term.t -&gt; bool
  val <a href="#val-orient">orient</a> : Signature.t * order_spec * Term.equation -&gt; orient_result
end
</pre>

### <a name="type-precedence"></a>`precedence`

```sml
type precedence = Signature.symbol_id list
```

Strict partial precedence ordering on function symbols (earlier symbol has higher precedence).

### <a name="type-kbo_weights"></a>`kbo_weights`

```sml
type kbo_weights = {
  varWeight : int,
  symbolWeights : (Signature.symbol_id * int) list,
  defaultWeight : int
}
```

Knuth-Bendix Order weights: positive variable weight `w0` and non-negative symbol weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kbo_weights.varweight"></a>`varWeight` | `int` |  |
| <a name="fld-kbo_weights.symbolweights"></a>`symbolWeights` | `(Signature.symbol_id * int) list` |  |
| <a name="fld-kbo_weights.defaultweight"></a>`defaultWeight` | `int` |  |

### <a name="type-order_spec"></a>`order_spec`

```sml
datatype order_spec =
    Lpo of precedence
  | Kbo of {precedence : precedence, weights : kbo_weights}
  | Mpo of precedence
```

Simplification order selection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lpo"></a>`Lpo` | `precedence` | Lexicographic Path Order over [`precedence`](#type-precedence). |
| <a name="con-kbo"></a>`Kbo` | `{precedence : precedence, weights : kbo_weights}` | Knuth-Bendix Order with admissible weights. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kbo.precedence"></a>`precedence` | `precedence` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kbo.weights"></a>`weights` | `kbo_weights` |  |
| <a name="con-mpo"></a>`Mpo` | `precedence` | Multiset Path Order over [`precedence`](#type-precedence). |

### <a name="type-order_rel"></a>`order_rel`

```sml
datatype order_rel =
    Greater
  | Less
  | Equal
  | Incomparable
```

Result of comparing two terms under a partial reduction order.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-greater"></a>`Greater` |  | `s > t` strictly in the reduction order. |
| <a name="con-less"></a>`Less` |  | `s < t` strictly in the reduction order. |
| <a name="con-equal"></a>`Equal` |  | `s` and `t` are structurally equal (`s = t`). |
| <a name="con-incomparable"></a>`Incomparable` |  | Neither `s >= t` nor `t >= s` holds for all ground instances. |

### <a name="type-orient_result"></a>`orient_result`

```sml
datatype orient_result =
    OrientLR
  | OrientRL
  | Unorientable
```

Orientation outcome for an equational pair `(lhs, rhs)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-orientlr"></a>`OrientLR` |  | Strictly orientable as `lhs -> rhs` (`lhs > rhs`). |
| <a name="con-orientrl"></a>`OrientRL` |  | Strictly orientable as `rhs -> lhs` (`rhs > lhs`). |
| <a name="con-unorientable"></a>`Unorientable` |  | Equal or incomparable under the chosen order. |

### <a name="val-defaultkbo"></a>`defaultKbo`

```sml
val defaultKbo : Signature.t -> order_spec
```

`defaultKbo sig0` builds an admissible unit-weight KBO using declaration order as precedence.

### <a name="val-defaultlpo"></a>`defaultLpo`

```sml
val defaultLpo : Signature.t -> order_spec
```

`defaultLpo sig0` builds an LPO using declaration order as precedence.

### <a name="val-validateorder"></a>`validateOrder`

```sml
val validateOrder : Signature.t * order_spec -> unit
```

`validateOrder (sig0, ord)` verifies well-formedness and KBO weight admissibility.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) if `w0 <= 0`, any weight is negative, or a unary weight-0 symbol is not maximal.

### <a name="val-compare"></a>`compare`

```sml
val compare : Signature.t * order_spec * Term.t * Term.t -> order_rel
```

`compare (sig0, ord, s, t)` compares `s` and `t` under `ord`.

**Example** `let val (s, i) = Signature.addSort (Signature.empty, "i") val (s, f) = Signature.addSymbol (s, {name = "f", argSorts = [i], resultSort = i, props = [], syntax = NONE}) val x = Term.Var (Term.mkVar ("x", i)) in compare (s, defaultKbo s, Term.App (f, [x]), x) = Greater end`

### <a name="val-greater"></a>`greater`

```sml
val greater : Signature.t * order_spec * Term.t * Term.t -> bool
```

`greater (sig0, ord, s, t)` returns `true` iff `s > t` strictly under `ord`.

### <a name="val-orient"></a>`orient`

```sml
val orient : Signature.t * order_spec * Term.equation -> orient_result
```

`orient (sig0, ord, (s, t))` checks whether `(s, t)` can be strictly oriented by `ord`.

---

<sub>Generated by runedoc from lib/logic/rewrite/term\_order\_sig.sml; do not edit.</sub>
