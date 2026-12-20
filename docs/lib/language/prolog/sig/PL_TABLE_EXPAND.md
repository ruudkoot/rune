# signature PL_TABLE_EXPAND

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_TABLE_EXPAND**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/expand/table\_expand\_sig.sml](../../../../../lib/language/prolog/expand/table_expand_sig.sml) |

## Synopsis

```sml
signature PL_TABLE_EXPAND
structure PlTableExpand :> PL_TABLE_EXPAND
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlTableExpand`](../str/PlTableExpand.md) |  | [lib/language/prolog/expand/table\_expand.sml](../../../../../lib/language/prolog/expand/table_expand.sml) |

Compiler front end for SLG tabling (`:- table/1`) and incremental dynamic
predicates (`:- dynamic/1 as incremental`).

Parses variant, answer-subsumption, incremental, and monotonic tabling
directives, cleanly rejects unsupported `subsumptive` tabling (deferred per
D14), and lowers each tabled predicate into a worker predicate and a
`'$table_call'/3` wrapper invoking the SLG tabling runtime driver.

## Interface

<pre>
signature PL_TABLE_EXPAND =
sig
  exception <a href="#exn-tableerror">TableError</a> of {<a href="#fld-tableerror.span">span</a> : PlSource.span, <a href="#fld-tableerror.kind">kind</a> : string, <a href="#fld-tableerror.message">message</a> : string}
  type <a href="#type-pred_ref">pred_ref</a> = {
    <a href="#fld-pred_ref.module">module</a> : string option,
    <a href="#fld-pred_ref.name">name</a> : string,
    <a href="#fld-pred_ref.arity">arity</a> : int
  }
  datatype <a href="#type-arg_mode">arg_mode</a> =
      <a href="#con-modeindex">ModeIndex</a>
    | <a href="#con-modeout">ModeOut</a>
    | <a href="#con-modemin">ModeMin</a>
    | <a href="#con-modemax">ModeMax</a>
    | <a href="#con-modesum">ModeSum</a>
    | <a href="#con-modefirst">ModeFirst</a>
    | <a href="#con-modelast">ModeLast</a>
    | <a href="#con-modelattice">ModeLattice</a> of pred_ref
    | <a href="#con-modepo">ModePo</a> of pred_ref
  type <a href="#type-table_spec">table_spec</a> = {
    <a href="#fld-table_spec.module">module</a> : string option,
    <a href="#fld-table_spec.name">name</a> : string,
    <a href="#fld-table_spec.arity">arity</a> : int,
    <a href="#fld-table_spec.modes">modes</a> : arg_mode list option,
    <a href="#fld-table_spec.incremental">incremental</a> : bool,
    <a href="#fld-table_spec.monotonic">monotonic</a> : bool,
    <a href="#fld-table_spec.span">span</a> : PlSource.span
  }
  type <a href="#type-incr_dynamic_spec">incr_dynamic_spec</a> = {
    <a href="#fld-incr_dynamic_spec.module">module</a> : string option,
    <a href="#fld-incr_dynamic_spec.name">name</a> : string,
    <a href="#fld-incr_dynamic_spec.arity">arity</a> : int,
    <a href="#fld-incr_dynamic_spec.incremental">incremental</a> : bool,
    <a href="#fld-incr_dynamic_spec.monotonic">monotonic</a> : bool,
    <a href="#fld-incr_dynamic_spec.span">span</a> : PlSource.span
  }
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.items">items</a> : PlAst.program_item list,
    <a href="#fld-result.tabled">tabled</a> : table_spec list,
    <a href="#fld-result.incrementaldynamics">incrementalDynamics</a> : incr_dynamic_spec list
  }
  val <a href="#val-workername">workerName</a> : string -&gt; string
  val <a href="#val-parsetabledirective">parseTableDirective</a> : PlAst.term * PlSource.span -&gt; table_spec list
  val <a href="#val-parseincrdynamicdirective">parseIncrDynamicDirective</a> : PlAst.term * PlSource.span -&gt; incr_dynamic_spec list option
  val <a href="#val-spectoterm">specToTerm</a> : table_spec -&gt; PlAst.term
  val <a href="#val-expanditems">expandItems</a> : PlAst.program_item list -&gt; result
  val <a href="#val-formaterror">formatError</a> : {<a href="#fld-formaterror.span">span</a> : PlSource.span, <a href="#fld-formaterror.kind">kind</a> : string, <a href="#fld-formaterror.message">message</a> : string} -&gt; string
end
</pre>

### <a name="exn-tableerror"></a>`TableError`

```sml
exception TableError of {span : PlSource.span, kind : string, message : string}
```

Raised when a tabling or incremental dynamic directive is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tableerror.span"></a>`span` | `PlSource.span` |  |
| <a name="fld-tableerror.kind"></a>`kind` | `string` |  |
| <a name="fld-tableerror.message"></a>`message` | `string` |  |

### <a name="type-pred_ref"></a>`pred_ref`

```sml
type pred_ref = {
  module : string option,
  name : string,
  arity : int
}
```

Predicate reference `P/Arity` with optional module qualifier.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pred_ref.module"></a>`module` | `string option` |  |
| <a name="fld-pred_ref.name"></a>`name` | `string` |  |
| <a name="fld-pred_ref.arity"></a>`arity` | `int` |  |

### <a name="type-arg_mode"></a>`arg_mode`

```sml
datatype arg_mode =
    ModeIndex
  | ModeOut
  | ModeMin
  | ModeMax
  | ModeSum
  | ModeFirst
  | ModeLast
  | ModeLattice of pred_ref
  | ModePo of pred_ref
```

Mode specifier for a single argument of a mode-directed tabled predicate.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-modeindex"></a>`ModeIndex` |  | `+`, `_`, or `index` variant key argument |
| <a name="con-modeout"></a>`ModeOut` |  | `-` non-indexed output argument |
| <a name="con-modemin"></a>`ModeMin` |  | `min` minimum answer subsumption |
| <a name="con-modemax"></a>`ModeMax` |  | `max` maximum answer subsumption |
| <a name="con-modesum"></a>`ModeSum` |  | `sum` additive answer subsumption |
| <a name="con-modefirst"></a>`ModeFirst` |  | `first` retain first answer |
| <a name="con-modelast"></a>`ModeLast` |  | `last` retain last answer |
| <a name="con-modelattice"></a>`ModeLattice` | `pred_ref` | `lattice(P/3)` user-defined join lattice |
| <a name="con-modepo"></a>`ModePo` | `pred_ref` | `po(P/2)` user-defined partial order |

### <a name="type-table_spec"></a>`table_spec`

```sml
type table_spec = {
  module : string option,
  name : string,
  arity : int,
  modes : arg_mode list option,
  incremental : bool,
  monotonic : bool,
  span : PlSource.span
}
```

Parsed specification of a single tabled predicate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table_spec.module"></a>`module` | `string option` |  |
| <a name="fld-table_spec.name"></a>`name` | `string` |  |
| <a name="fld-table_spec.arity"></a>`arity` | `int` |  |
| <a name="fld-table_spec.modes"></a>`modes` | `arg_mode list option` |  |
| <a name="fld-table_spec.incremental"></a>`incremental` | `bool` |  |
| <a name="fld-table_spec.monotonic"></a>`monotonic` | `bool` |  |
| <a name="fld-table_spec.span"></a>`span` | `PlSource.span` |  |

### <a name="type-incr_dynamic_spec"></a>`incr_dynamic_spec`

```sml
type incr_dynamic_spec = {
  module : string option,
  name : string,
  arity : int,
  incremental : bool,
  monotonic : bool,
  span : PlSource.span
}
```

Parsed specification of an incremental or monotonic dynamic predicate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-incr_dynamic_spec.module"></a>`module` | `string option` |  |
| <a name="fld-incr_dynamic_spec.name"></a>`name` | `string` |  |
| <a name="fld-incr_dynamic_spec.arity"></a>`arity` | `int` |  |
| <a name="fld-incr_dynamic_spec.incremental"></a>`incremental` | `bool` |  |
| <a name="fld-incr_dynamic_spec.monotonic"></a>`monotonic` | `bool` |  |
| <a name="fld-incr_dynamic_spec.span"></a>`span` | `PlSource.span` |  |

### <a name="type-result"></a>`result`

```sml
type result = {
  items : PlAst.program_item list,
  tabled : table_spec list,
  incrementalDynamics : incr_dynamic_spec list
}
```

Result of expanding tabling and incremental dynamic declarations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.items"></a>`items` | `PlAst.program_item list` |  |
| <a name="fld-result.tabled"></a>`tabled` | `table_spec list` |  |
| <a name="fld-result.incrementaldynamics"></a>`incrementalDynamics` | `incr_dynamic_spec list` |  |

### <a name="val-workername"></a>`workerName`

```sml
val workerName : string -> string
```

`workerName name` is the internal worker functor name for `name`.

### <a name="val-parsetabledirective"></a>`parseTableDirective`

```sml
val parseTableDirective : PlAst.term * PlSource.span -> table_spec list
```

`parseTableDirective (arg, sp)` parses a `:- table/1` directive argument.

Supports comma-separated conjunctions, lists, `Name/Arity`, `Name//Arity`,
mode-directed heads `Name(M1, ..., Mn)`, and `as` options (`variant`,
`incremental`, `monotonic`).

**Raises** [`TableError`](#exn-tableerror) if the directive is malformed or requests
`subsumptive` tabling.

### <a name="val-parseincrdynamicdirective"></a>`parseIncrDynamicDirective`

```sml
val parseIncrDynamicDirective : PlAst.term * PlSource.span -> incr_dynamic_spec list option
```

`parseIncrDynamicDirective (arg, sp)` parses incremental dynamic specs.

Returns `NONE` when `arg` contains no `as` annotations, or `SOME specs`
listing the incremental or monotonic dynamic predicates found.

**Raises** [`TableError`](#exn-tableerror) on invalid `as` options or malformed indicators.

### <a name="val-spectoterm"></a>`specToTerm`

```sml
val specToTerm : table_spec -> PlAst.term
```

`specToTerm spec` encodes `spec` as a Prolog metadata term.

The resulting term is passed as the first argument to `'$table_call'/3`
and `'$table_register'/2`.

### <a name="val-expanditems"></a>`expandItems`

```sml
val expandItems : PlAst.program_item list -> result
```

`expandItems items` expands all tabling and incremental dynamic directives
in `items`.

Renames clauses of each tabled predicate `p/n` to `'$tabled_worker$p'/n`,
emits `p(A1..An) :- '$table_call'(Spec, p(A1..An), '$tabled_worker$p'(A1..An))`
wrappers, and emits IDG annotations for incremental dynamic predicates.

**Raises** [`TableError`](#exn-tableerror) on malformed, unsupported, or conflicting directives.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : {span : PlSource.span, kind : string, message : string} -> string
```

`formatError {span, kind, message}` formats a tabling error diagnostic.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formaterror.span"></a>`span` | `PlSource.span` |  |
| <a name="fld-formaterror.kind"></a>`kind` | `string` |  |
| <a name="fld-formaterror.message"></a>`message` | `string` |  |

---

<sub>Generated by runedoc from lib/language/prolog/expand/table\_expand\_sig.sml; do not edit.</sub>
