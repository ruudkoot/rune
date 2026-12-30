# signature NLP_REPL

[Natural Language Processing](../README.md) &rsaquo; Machine learning and NLP &rsaquo; **NLP_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_repl\_sig.sml](../../../../lib/nlp/nlp_repl_sig.sml) |

## Synopsis

```sml
signature NLP_REPL
structure NlpRepl :> NLP_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpRepl`](../str/NlpRepl.md) | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for [`NlpDoc.t`](../sig/NLP_DOC.md#type-t) and [`NlpParse.tree`](../sig/NLP_PARSE.md#type-tree), plus Wadler-Lindig formatters for [`NlpEval.classification_report`](../sig/NLP_EVAL.md#type-classification_report). | [lib/nlp/nlp\_repl.sml](../../../../lib/nlp/nlp_repl.sml) |

Display-only REPL configuration and pretty-printing hooks for NLP values.

Installs [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for [`NlpDoc.t`](../sig/NLP_DOC.md#type-t) and [`NlpParse.tree`](../sig/NLP_PARSE.md#type-tree),
plus Wadler-Lindig formatters for [`NlpEval.classification_report`](../sig/NLP_EVAL.md#type-classification_report), activated
upon `rune-repl --library nlp`.

**Equivalents** spaCy `Doc` / NLTK `Tree` pretty-printing; Poly/ML
`PolyML.addPrettyPrinter`; [`PrettyRepl`](../../pretty-repl/str/PrettyRepl.md).

## Interface

<pre>
signature NLP_REPL =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.maxtokens">maxTokens</a> : int,
    <a href="#fld-print_options.ascii">ascii</a> : bool,
    <a href="#fld-print_options.showspans">showSpans</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-maxtokens">maxTokens</a> : int ref
  val <a href="#val-ascii">ascii</a> : bool ref
  val <a href="#val-showspans">showSpans</a> : bool ref
  val <a href="#val-prettydoc">prettyDoc</a> : NlpDoc.t -&gt; unit Pretty.doc
  val <a href="#val-prettyparsetree">prettyParseTree</a> : NlpParse.tree -&gt; unit Pretty.doc
  val <a href="#val-prettyeval">prettyEval</a> : NlpEval.classification_report -&gt; unit Pretty.doc
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  maxTokens : int,
  ascii : bool,
  showSpans : bool
}
```

Display options controlling token truncation, ASCII vs UTF-8 glyphs, and byte spans.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.maxtokens"></a>`maxTokens` | `int` | Maximum tokens or entries displayed in REPL pretty output (`default: 24`). |
| <a name="fld-print_options.ascii"></a>`ascii` | `bool` | When `true`, render 7-bit ASCII formatting instead of UTF-8 symbols (`default: false`). |
| <a name="fld-print_options.showspans"></a>`showSpans` | `bool` | When `true`, show byte spans on formatted tokens and entities (`default: true`). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default NLP REPL print options (`maxTokens = 24`, `ascii = false`, `showSpans = true`).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL NLP print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) and legacy toggle refs to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the current synchronized REPL print options.

### <a name="val-maxtokens"></a>`maxTokens`

```sml
val maxTokens : int ref
```

Maximum tokens or entries displayed in REPL pretty output (default `24`).

### <a name="val-ascii"></a>`ascii`

```sml
val ascii : bool ref
```

When `true`, render 7-bit ASCII formatting instead of UTF-8 symbols (default `false`).

### <a name="val-showspans"></a>`showSpans`

```sml
val showSpans : bool ref
```

When `true`, show byte spans on formatted tokens and entities (default `true`).

### <a name="val-prettydoc"></a>`prettyDoc`

```sml
val prettyDoc : NlpDoc.t -> unit Pretty.doc
```

`prettyDoc doc` formats `doc` as a `unit Pretty.doc` using the current REPL display refs.

**Example** `String.isSubstring "Doc:" (Pretty.render 80 (NlpRepl.prettyDoc (NlpSegment.segmentDoc NONE "Hello.")))`

### <a name="val-prettyparsetree"></a>`prettyParseTree`

```sml
val prettyParseTree : NlpParse.tree -> unit Pretty.doc
```

`prettyParseTree tree` formats constituency `tree` as a `unit Pretty.doc` using `!ascii`.

**Example** `String.isSubstring "NP" (Pretty.render 80 (NlpRepl.prettyParseTree (NlpParse.Node ("NP", [NlpParse.Leaf ("NN", "dog")]))))`

### <a name="val-prettyeval"></a>`prettyEval`

```sml
val prettyEval : NlpEval.classification_report -> unit Pretty.doc
```

`prettyEval rep` formats classification report `rep` as a `unit Pretty.doc` using `!ascii`.

**Example** `String.isSubstring "Eval:" (Pretty.render 80 (NlpRepl.prettyEval (NlpEval.classificationMetrics {gold = ["A", "B"], pred = ["A", "B"]})))`

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` registers [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for [`NlpDoc.t`](../sig/NLP_DOC.md#type-t) and [`NlpParse.tree`](../sig/NLP_PARSE.md#type-tree).

In batch programs compiled by `rune` without a REPL, this is a zero-cost no-op.

**Example** `(NlpRepl.installPrinters (); true)`

## See also

[`NLP_DOC`](../sig/NLP_DOC.md), [`NLP_PARSE`](../sig/NLP_PARSE.md), [`NLP_EVAL`](../sig/NLP_EVAL.md), `PrettyRepl`, `Pretty`, `Compiler`

---

<sub>Generated by runedoc from lib/nlp/nlp\_repl\_sig.sml; do not edit.</sub>
