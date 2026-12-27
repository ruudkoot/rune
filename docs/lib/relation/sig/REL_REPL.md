# signature REL_REPL

[Relation](../README.md) &rsaquo; Databases &rsaquo; **REL_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/relation/rel\_repl\_sig.sml](../../../../lib/relation/rel_repl_sig.sml) |

## Synopsis

```sml
signature REL_REPL
structure RelRepl :> REL_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RelRepl`](../str/RelRepl.md) | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for [`Rel.t`](../sig/REL.md#type-t), [`Rel.ordered`](../sig/REL.md#type-ordered), and [`RelOltp.t`](../sig/REL_OLTP.md#type-t) activated upon `rune-repl --library relation` or `:load relation`. | [lib/relation/rel\_repl.sml](../../../../lib/relation/rel_repl.sml) |

Display-only REPL configuration and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter)
hooks for [`Rel.t`](../sig/REL.md#type-t), [`Rel.ordered`](../sig/REL.md#type-ordered), and [`RelOltp.t`](../sig/REL_OLTP.md#type-t) activated upon
`rune-repl --library relation` or `:load relation`.

**Equivalents** `pandas` `DataFrame.__repr__`; `Polars` / `DuckDB` REPL table printers.

## Interface

<pre>
signature REL_REPL =
sig
  type <a href="#type-print_options">print_options</a> = RelFmt.options
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-maxrows">maxRows</a> : int ref
  val <a href="#val-maxcols">maxCols</a> : int ref
  val <a href="#val-maxcellwidth">maxCellWidth</a> : int ref
  val <a href="#val-ascii">ascii</a> : bool ref
  val <a href="#val-showtypes">showTypes</a> : bool ref
  val <a href="#val-showfds">showFds</a> : bool ref
  val <a href="#val-prettyrel">prettyRel</a> : int -&gt; Rel.t -&gt; Compiler.pretty
  val <a href="#val-prettyordered">prettyOrdered</a> : int -&gt; Rel.ordered -&gt; Compiler.pretty
  val <a href="#val-textnode">textNode</a> : string -&gt; Compiler.pretty
  val <a href="#val-doctoprettywith">docToPrettyWith</a> : ('role -&gt; string) -&gt; 'role Pretty.doc -&gt; Compiler.pretty
  val <a href="#val-unitdoctopretty">unitDocToPretty</a> : unit Pretty.doc -&gt; Compiler.pretty
  val <a href="#val-prettyoltp">prettyOltp</a> : int -&gt; RelOltp.t -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = RelFmt.options
```

Display options controlling row/column limits, cell truncation, ASCII borders, types, and FDs.

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default print options ([`RelFmt.defaultOptions`](../sig/REL_FMT.md#val-defaultoptions)).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL relation print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) and legacy refs to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the synchronized active print options.

### <a name="val-maxrows"></a>`maxRows`

```sml
val maxRows : int ref
```

Maximum rows printed by REPL table printers (default `20`). Display only.

### <a name="val-maxcols"></a>`maxCols`

```sml
val maxCols : int ref
```

Maximum columns printed by REPL table printers (default `12`). Display only.

### <a name="val-maxcellwidth"></a>`maxCellWidth`

```sml
val maxCellWidth : int ref
```

Maximum cell width in terminal columns (default `32`). Display only.

### <a name="val-ascii"></a>`ascii`

```sml
val ascii : bool ref
```

When `true`, render 7-bit ASCII borders instead of UTF-8 box drawing (default `false`).

### <a name="val-showtypes"></a>`showTypes`

```sml
val showTypes : bool ref
```

When `true`, display column storage types under headers (default `true`).

### <a name="val-showfds"></a>`showFds`

```sml
val showFds : bool ref
```

When `true`, display synthesized candidate keys and FDs in the table banner (default `true`).

### <a name="val-prettyrel"></a>`prettyRel`

```sml
val prettyRel : int -> Rel.t -> Compiler.pretty
```

`prettyRel depth r` formats `r` as a styled [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) document reading the display refs above.

### <a name="val-prettyordered"></a>`prettyOrdered`

```sml
val prettyOrdered : int -> Rel.ordered -> Compiler.pretty
```

`prettyOrdered depth ord` formats `ord` as a styled [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) document.

### <a name="val-textnode"></a>`textNode`

```sml
val textNode : string -> Compiler.pretty
```

`textNode s` builds a [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) text leaf annotated with `DisplayWidth.columns s` when UTF-8 display width differs from byte length.

### <a name="val-doctoprettywith"></a>`docToPrettyWith`

```sml
val docToPrettyWith : ('role -> string) -> 'role Pretty.doc -> Compiler.pretty
```

`docToPrettyWith roleName doc` renders a `role Pretty.doc` into a styled [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) tree using `roleName`.

### <a name="val-unitdoctopretty"></a>`unitDocToPretty`

```sml
val unitDocToPretty : unit Pretty.doc -> Compiler.pretty
```

`unitDocToPretty doc` renders an unstyled `unit Pretty.doc` into a [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) tree.

### <a name="val-prettyoltp"></a>`prettyOltp`

```sml
val prettyOltp : int -> RelOltp.t -> Compiler.pretty
```

`prettyOltp depth tbl` formats `tbl` as a styled [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) document.

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` re-installs [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for [`Rel.t`](../sig/REL.md#type-t), [`Rel.ordered`](../sig/REL.md#type-ordered), and [`RelOltp.t`](../sig/REL_OLTP.md#type-t).

---

<sub>Generated by runedoc from lib/relation/rel\_repl\_sig.sml; do not edit.</sub>
