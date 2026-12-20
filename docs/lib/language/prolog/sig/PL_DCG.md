# signature PL_DCG

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_DCG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/expand/dcg\_sig.sml](../../../../../lib/language/prolog/expand/dcg_sig.sml) |

## Synopsis

```sml
signature PL_DCG
structure PlDcg :> PL_DCG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlDcg`](../str/PlDcg.md) |  | [lib/language/prolog/expand/dcg.sml](../../../../../lib/language/prolog/expand/dcg.sml) |

ISO/IEC TS 13211-3:2025 Definite Clause Grammar (DCG) expander.

Expands grammar rules `Head --> Body` and semicontext rules
`Head, Pushback --> Body` into ordinary Prolog clauses with tail-call-
preserving difference-list threading and exact ISO cut semantics.

## Interface

<pre>
signature PL_DCG =
sig
  exception <a href="#exn-dcgerror">DcgError</a> of {<a href="#fld-dcgerror.span">span</a> : PlSource.span, <a href="#fld-dcgerror.kind">kind</a> : string, <a href="#fld-dcgerror.message">message</a> : string}
  type <a href="#type-head_indicator">head_indicator</a> = {
    <a href="#fld-head_indicator.module">module</a> : string option,
    <a href="#fld-head_indicator.name">name</a> : string,
    <a href="#fld-head_indicator.arity">arity</a> : int
  }
  val <a href="#val-isdcgrule">isDcgRule</a> : PlAst.term -&gt; bool
  val <a href="#val-headindicator">headIndicator</a> : PlAst.term -&gt; head_indicator option
  val <a href="#val-expandrule">expandRule</a> : PlAst.term -&gt; PlAst.term
  val <a href="#val-expandbody">expandBody</a> : PlAst.term * PlAst.term * PlAst.term -&gt; PlAst.term
  val <a href="#val-expanditem">expandItem</a> : PlAst.program_item -&gt; PlAst.program_item
  val <a href="#val-expanditems">expandItems</a> : PlAst.program_item list -&gt; PlAst.program_item list
  val <a href="#val-formaterror">formatError</a> : {<a href="#fld-formaterror.span">span</a> : PlSource.span, <a href="#fld-formaterror.kind">kind</a> : string, <a href="#fld-formaterror.message">message</a> : string} -&gt; string
end
</pre>

### <a name="exn-dcgerror"></a>`DcgError`

```sml
exception DcgError of {span : PlSource.span, kind : string, message : string}
```

Raised when a DCG rule violates ISO/IEC TS 13211-3:2025 constraints.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dcgerror.span"></a>`span` | `PlSource.span` |  |
| <a name="fld-dcgerror.kind"></a>`kind` | `string` |  |
| <a name="fld-dcgerror.message"></a>`message` | `string` |  |

### <a name="type-head_indicator"></a>`head_indicator`

```sml
type head_indicator = {
  module : string option,
  name : string,
  arity : int
}
```

Expanded predicate indicator `(Name / (NonTermArity + 2))` of a DCG head.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-head_indicator.module"></a>`module` | `string option` |  |
| <a name="fld-head_indicator.name"></a>`name` | `string` |  |
| <a name="fld-head_indicator.arity"></a>`arity` | `int` |  |

### <a name="val-isdcgrule"></a>`isDcgRule`

```sml
val isDcgRule : PlAst.term -> bool
```

`isDcgRule term` is `true` when `term` is a `-->/2` grammar rule.

### <a name="val-headindicator"></a>`headIndicator`

```sml
val headIndicator : PlAst.term -> head_indicator option
```

`headIndicator term` extracts the expanded predicate indicator of `term`.

Returns `NONE` when `term` is not a `-->/2` rule, or `SOME ind` with
`arity` equal to the nonterminal arity plus `2`.

**Raises** [`DcgError`](#exn-dcgerror) if `term` is a `-->/2` rule with a malformed head or
pushback list.

### <a name="val-expandrule"></a>`expandRule`

```sml
val expandRule : PlAst.term -> PlAst.term
```

`expandRule term` expands a single DCG rule into an ordinary Prolog clause.

Preserves tail calls when the final body goal is a nonterminal and threads
difference lists cleanly across cuts, disjunctions, conditionals,
negations, pushback lists, and module-qualified nonterminals.

**Raises** [`DcgError`](#exn-dcgerror) if `term` is not a well-formed DCG grammar rule.

### <a name="val-expandbody"></a>`expandBody`

```sml
val expandBody : PlAst.term * PlAst.term * PlAst.term -> PlAst.term
```

`expandBody (body, sIn, sOut)` expands DCG body `body` between `sIn` and
`sOut` into an ordinary Prolog goal.

**Raises** [`DcgError`](#exn-dcgerror) if `body` contains a non-callable term or an improper
terminal list.

### <a name="val-expanditem"></a>`expandItem`

```sml
val expandItem : PlAst.program_item -> PlAst.program_item
```

`expandItem item` expands `item` when it is a DCG rule clause.

Leaves directives and ordinary clauses unchanged.

**Raises** [`DcgError`](#exn-dcgerror) if `item` is a malformed DCG rule.

### <a name="val-expanditems"></a>`expandItems`

```sml
val expandItems : PlAst.program_item list -> PlAst.program_item list
```

`expandItems items` expands every DCG rule in `items` in file order.

Leaves directives and ordinary clauses unchanged.

**Raises** [`DcgError`](#exn-dcgerror) on the first malformed DCG rule encountered.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : {span : PlSource.span, kind : string, message : string} -> string
```

`formatError {span, kind, message}` formats a DCG error diagnostic line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formaterror.span"></a>`span` | `PlSource.span` |  |
| <a name="fld-formaterror.kind"></a>`kind` | `string` |  |
| <a name="fld-formaterror.message"></a>`message` | `string` |  |

---

<sub>Generated by runedoc from lib/language/prolog/expand/dcg\_sig.sml; do not edit.</sub>
