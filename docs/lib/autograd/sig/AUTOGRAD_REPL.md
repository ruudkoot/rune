# signature AUTOGRAD_REPL

[Automatic Differentiation](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **AUTOGRAD_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/autograd/autograd\_repl\_sig.sml](../../../../lib/autograd/autograd_repl_sig.sml) |

## Synopsis

```sml
signature AUTOGRAD_REPL
structure AutogradRepl :> AUTOGRAD_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AutogradRepl`](../str/AutogradRepl.md) | REPL display formatters and automatic `Compiler.addPrettyPrinter` hooks for [`Dual.t`](../sig/DUAL.md#type-t), [`Dual.hyper`](../sig/DUAL.md#type-hyper), `'a TensorDual.t`, and `'a Autograd.var`. | [lib/autograd/autograd\_repl.sml](../../../../lib/autograd/autograd_repl.sml) |

REPL display formatters and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for
[`Dual.t`](../sig/DUAL.md#type-t), [`Dual.hyper`](../sig/DUAL.md#type-hyper), `'a TensorDual.t`, and `'a Autograd.var`.

When `lib/autograd` is loaded in `rune-repl`, [`AutogradRepl`](../str/AutogradRepl.md) installs
custom pretty-printers automatically. In batch programs compiled by `rune`,
printer registration is a zero-cost no-op.

**Equivalents** PyTorch [`Tensor`](../../tensor/str/Tensor.md) repr with `grad_fn` metadata,
JAX [`Array`](../../basis/str/Array.md)/`Tracer` pretty-printing; [`TensorRepl`](../../tensor/str/TensorRepl.md).

## Interface

<pre>
signature AUTOGRAD_REPL =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.linewidth">lineWidth</a> : int,
    <a href="#fld-print_options.tensoroptions">tensorOptions</a> : TensorPretty.print_options option
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-prettydual">prettyDual</a> : int -&gt; unit -&gt; Dual.t -&gt; Compiler.pretty
  val <a href="#val-prettyhyper">prettyHyper</a> : int -&gt; unit -&gt; Dual.hyper -&gt; Compiler.pretty
  val <a href="#val-prettytensordual">prettyTensorDual</a> : int -&gt; ('a * int -&gt; Compiler.pretty) -&gt; 'a TensorDual.t -&gt; Compiler.pretty
  val <a href="#val-prettyvar">prettyVar</a> : int -&gt; ('a * int -&gt; Compiler.pretty) -&gt; 'a Autograd.var -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  precision : int,
  lineWidth : int,
  tensorOptions : TensorPretty.print_options option
}
```

Formatting options controlling REPL display of duals, tensor duals, and AD variables.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.precision"></a>`precision` | `int` | Significant digits for scalar [`Dual.t`](../sig/DUAL.md#type-t) and [`Dual.hyper`](../sig/DUAL.md#type-hyper) display (`default: 6`). |
| <a name="fld-print_options.linewidth"></a>`lineWidth` | `int` | Target layout width in columns (`default: 80`). |
| <a name="fld-print_options.tensoroptions"></a>`tensorOptions` | `TensorPretty.print_options option` | Optional override for embedded tensor formatting (`NONE` uses `!TensorRepl.replOptions`). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default autograd REPL print options (`precision = 6`, `lineWidth = 80`, `tensorOptions = NONE`).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL autograd print options.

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

### <a name="val-prettydual"></a>`prettyDual`

```sml
val prettyDual : int -> unit -> Dual.t -> Compiler.pretty
```

`prettyDual depth args d` formats [`Dual.t`](../sig/DUAL.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyhyper"></a>`prettyHyper`

```sml
val prettyHyper : int -> unit -> Dual.hyper -> Compiler.pretty
```

`prettyHyper depth args h` formats [`Dual.hyper`](../sig/DUAL.md#type-hyper) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettytensordual"></a>`prettyTensorDual`

```sml
val prettyTensorDual : int -> ('a * int -> Compiler.pretty) -> 'a TensorDual.t -> Compiler.pretty
```

`prettyTensorDual depth showElem td` formats `'a TensorDual.t` for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyvar"></a>`prettyVar`

```sml
val prettyVar : int -> ('a * int -> Compiler.pretty) -> 'a Autograd.var -> Compiler.pretty
```

`prettyVar depth showElem v` formats `'a Autograd.var` for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` registers all four [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks.

---

<sub>Generated by runedoc from lib/autograd/autograd\_repl\_sig.sml; do not edit.</sub>
