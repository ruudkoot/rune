# signature NN_REPL

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_repl\_sig.sml](../../../../lib/nn/nn_repl_sig.sml) |

## Synopsis

```sml
signature NN_REPL
structure NnRepl :> NN_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnRepl`](../str/NnRepl.md) | REPL display formatters and automatic `Compiler.addPrettyPrinter` hooks for [`NnError.info`](../sig/NN_ERROR.md#type-info), `'a ParamTree.t`, [`NnContext.t`](../sig/NN_CONTEXT.md#type-t), and [`NnQuant.qparams`](../sig/NN_QUANT.md#type-qparams). | [lib/nn/nn\_repl.sml](../../../../lib/nn/nn_repl.sml) |

REPL display formatters and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for
[`NnError.info`](../sig/NN_ERROR.md#type-info), `'a ParamTree.t`, [`NnContext.t`](../sig/NN_CONTEXT.md#type-t), and [`NnQuant.qparams`](../sig/NN_QUANT.md#type-qparams).

When `lib/nn` is loaded in `rune-repl`, [`NnRepl`](../str/NnRepl.md) installs custom
pretty-printers automatically. In batch programs compiled by `rune`,
printer registration is a zero-cost no-op.

**Equivalents** PyTorch Module/state\_dict repr, Flax NNX pretty printing;
[`PrettyRepl`](../../pretty-repl/str/PrettyRepl.md).

## Interface

<pre>
signature NN_REPL =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.linewidth">lineWidth</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-prettyerror">prettyError</a> : int -&gt; unit -&gt; NnError.info -&gt; Compiler.pretty
  val <a href="#val-prettyparamtree">prettyParamTree</a> : int -&gt; ('a * int -&gt; Compiler.pretty) -&gt; 'a ParamTree.t -&gt; Compiler.pretty
  val <a href="#val-prettycontext">prettyContext</a> : int -&gt; unit -&gt; NnContext.t -&gt; Compiler.pretty
  val <a href="#val-prettyqparams">prettyQParams</a> : int -&gt; unit -&gt; NnQuant.qparams -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  precision : int,
  lineWidth : int
}
```

Display options controlling scalar precision and layout width for REPL printers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.precision"></a>`precision` | `int` | Significant digits for numeric scalars in context summaries (`default: 5`). |
| <a name="fld-print_options.linewidth"></a>`lineWidth` | `int` | Target layout width in columns (`default: 80`). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default neural-network REPL print options (`precision = 5`, `lineWidth = 80`).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL neural-network print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the current `!replOptions`.

### <a name="val-prettyerror"></a>`prettyError`

```sml
val prettyError : int -> unit -> NnError.info -> Compiler.pretty
```

`prettyError depth args info` formats [`NnError.info`](../sig/NN_ERROR.md#type-info) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyparamtree"></a>`prettyParamTree`

```sml
val prettyParamTree : int -> ('a * int -> Compiler.pretty) -> 'a ParamTree.t -> Compiler.pretty
```

`prettyParamTree depth showElem tree` formats `'a ParamTree.t` for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycontext"></a>`prettyContext`

```sml
val prettyContext : int -> unit -> NnContext.t -> Compiler.pretty
```

`prettyContext depth args ctx` formats [`NnContext.t`](../sig/NN_CONTEXT.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyqparams"></a>`prettyQParams`

```sml
val prettyQParams : int -> unit -> NnQuant.qparams -> Compiler.pretty
```

`prettyQParams depth args qp` formats [`NnQuant.qparams`](../sig/NN_QUANT.md#type-qparams) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` registers all `lib/nn` [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks.

---

<sub>Generated by runedoc from lib/nn/nn\_repl\_sig.sml; do not edit.</sub>
