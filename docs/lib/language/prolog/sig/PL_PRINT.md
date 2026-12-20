# signature PL_PRINT

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_PRINT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/syntax/print\_sig.sml](../../../../../lib/language/prolog/syntax/print_sig.sml) |

## Synopsis

```sml
signature PL_PRINT
structure PlPrint :> PL_PRINT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlPrint`](../str/PlPrint.md) |  | [lib/language/prolog/syntax/print.sml](../../../../../lib/language/prolog/syntax/print.sml) |

Canonical, operator-aware, and AST dump printers for Prolog terms.

[`showCanonical`](#val-showcanonical) implements ISO `write_canonical/1` (all atoms quoted when
required, operators ignored, canonical `.`/`[]` lists). [`showTerm`](#val-showterm)
implements ISO `write_term/2,3` with minimal parenthesization respecting
operator priorities and associativity while preventing lexical token gluing.

## Interface

<pre>
signature PL_PRINT =
sig
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.quoted">quoted</a> : bool,
    <a href="#fld-options.ignoreops">ignoreOps</a> : bool,
    <a href="#fld-options.numbervars">numbervars</a> : bool,
    <a href="#fld-options.maxdepth">maxDepth</a> : int option,
    <a href="#fld-options.optable">opTable</a> : PlOp.table
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-quotedoptions">quotedOptions</a> : options
  val <a href="#val-canonicaloptions">canonicalOptions</a> : options
  val <a href="#val-needsquoting">needsQuoting</a> : string -&gt; bool
  val <a href="#val-quoteatom">quoteAtom</a> : string -&gt; string
  val <a href="#val-showcanonical">showCanonical</a> : PlAst.term -&gt; string
  val <a href="#val-showterm">showTerm</a> : options -&gt; PlAst.term -&gt; string
  val <a href="#val-showitem">showItem</a> : options -&gt; PlAst.program_item -&gt; string
  val <a href="#val-showast">showAst</a> : PlAst.term -&gt; string
  val <a href="#val-showitemast">showItemAst</a> : PlAst.program_item -&gt; string
end
</pre>

### <a name="type-options"></a>`options`

```sml
type options = {
  quoted : bool,
  ignoreOps : bool,
  numbervars : bool,
  maxDepth : int option,
  opTable : PlOp.table
}
```

Formatting options corresponding to ISO `write_term/3` options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.quoted"></a>`quoted` | `bool` |  |
| <a name="fld-options.ignoreops"></a>`ignoreOps` | `bool` |  |
| <a name="fld-options.numbervars"></a>`numbervars` | `bool` |  |
| <a name="fld-options.maxdepth"></a>`maxDepth` | `int option` |  |
| <a name="fld-options.optable"></a>`opTable` | `PlOp.table` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default ISO `write/1` options: unquoted, operators active, no `numbervars`,
unbounded depth, and [`PlOp.iso`](../sig/PL_OP.md#val-iso).

### <a name="val-quotedoptions"></a>`quotedOptions`

```sml
val quotedOptions : options
```

ISO `writeq/1` options: quoted atoms, operators active, and [`PlOp.iso`](../sig/PL_OP.md#val-iso).

### <a name="val-canonicaloptions"></a>`canonicalOptions`

```sml
val canonicalOptions : options
```

ISO `write_canonical/1` options: quoted atoms and `ignoreOps = true`.

### <a name="val-needsquoting"></a>`needsQuoting`

```sml
val needsQuoting : string -> bool
```

`needsQuoting name` is `true` when atom `name` must be single-quoted to
read back as an atom under ISO/IEC 13211-1 lexical rules.

### <a name="val-quoteatom"></a>`quoteAtom`

```sml
val quoteAtom : string -> string
```

`quoteAtom name` wraps `name` in single quotes with ISO and WD TS 13211-4
escape sequences for quotes, backslashes, and control characters.

### <a name="val-showcanonical"></a>`showCanonical`

```sml
val showCanonical : PlAst.term -> string
```

`showCanonical term` prints `term` in ISO canonical syntax (`write_canonical`).

### <a name="val-showterm"></a>`showTerm`

```sml
val showTerm : options -> PlAst.term -> string
```

`showTerm opts term` prints `term` according to `opts`, inserting minimal
parentheses and spacing so quoted output round-trips through [`PlParser`](../str/PlParser.md).

### <a name="val-showitem"></a>`showItem`

```sml
val showItem : options -> PlAst.program_item -> string
```

`showItem opts item` prints a top-level directive or clause terminated by
a full stop `.`, inserting a separating space before `.` when needed.

### <a name="val-showast"></a>`showAst`

```sml
val showAst : PlAst.term -> string
```

`showAst term` formats the structural AST representation of `term` for
`--dump-ast` diagnostics.

### <a name="val-showitemast"></a>`showItemAst`

```sml
val showItemAst : PlAst.program_item -> string
```

`showItemAst item` formats the structural AST representation of a
directive or clause for `--dump-ast` diagnostics.

---

<sub>Generated by runedoc from lib/language/prolog/syntax/print\_sig.sml; do not edit.</sub>
