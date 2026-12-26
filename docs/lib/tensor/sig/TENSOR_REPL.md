# signature TENSOR_REPL

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **TENSOR_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/tensor/tensor\_repl\_sig.sml](../../../../lib/tensor/tensor_repl_sig.sml) |

## Synopsis

```sml
signature TENSOR_REPL
structure TensorRepl :> TENSOR_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TensorRepl`](../str/TensorRepl.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for `'a Tensor.t`, `'a Tensor.Mut.t`, [`DynTensor.t`](../sig/DYN_TENSOR.md#type-t), [`TensorDtype.Float16.t`](../sig/TENSOR_DTYPE.md#type-float16.t), and [`TensorDtype.BFloat16.t`](../sig/TENSOR_DTYPE.md#type-bfloat16.t). | [lib/tensor/tensor\_repl.sml](../../../../lib/tensor/tensor_repl.sml) |

REPL display options and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for
`'a Tensor.t`, `'a Tensor.Mut.t`, [`DynTensor.t`](../sig/DYN_TENSOR.md#type-t), [`TensorDtype.Float16.t`](../sig/TENSOR_DTYPE.md#type-float16.t),
and [`TensorDtype.BFloat16.t`](../sig/TENSOR_DTYPE.md#type-bfloat16.t).

When `lib/tensor` is loaded in `rune-repl`, [`TensorRepl`](../str/TensorRepl.md) automatically
installs custom pretty-printers. In batch programs compiled by `rune`,
printer registration is a zero-cost no-op.

**Equivalents** NumPy `numpy.set_printoptions`; PyTorch `torch.set_printoptions`;
Poly/ML `PolyML.addPrettyPrinter`.

## Interface

<pre>
signature TENSOR_REPL =
sig
  val <a href="#val-reploptions">replOptions</a> : TensorPretty.print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : TensorPretty.print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; TensorPretty.print_options
  val <a href="#val-prettytensor">prettyTensor</a> : int -&gt; ('a * int -&gt; Compiler.pretty) -&gt; 'a Tensor.t -&gt; Compiler.pretty
  val <a href="#val-prettymut">prettyMut</a> : int -&gt; ('a * int -&gt; Compiler.pretty) -&gt; 'a Tensor.Mut.t -&gt; Compiler.pretty
  val <a href="#val-prettydyn">prettyDyn</a> : int -&gt; unit -&gt; DynTensor.t -&gt; Compiler.pretty
  val <a href="#val-prettyfloat16">prettyFloat16</a> : int -&gt; unit -&gt; TensorDtype.Float16.t -&gt; Compiler.pretty
  val <a href="#val-prettybfloat16">prettyBFloat16</a> : int -&gt; unit -&gt; TensorDtype.BFloat16.t -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : TensorPretty.print_options ref
```

Global mutable reference holding the active REPL tensor print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : TensorPretty.print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> TensorPretty.print_options
```

`getPrintOptions ()` returns the current `!replOptions`.

### <a name="val-prettytensor"></a>`prettyTensor`

```sml
val prettyTensor : int -> ('a * int -> Compiler.pretty) -> 'a Tensor.t -> Compiler.pretty
```

`prettyTensor depth showElem t` formats `'a Tensor.t` for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettymut"></a>`prettyMut`

```sml
val prettyMut : int -> ('a * int -> Compiler.pretty) -> 'a Tensor.Mut.t -> Compiler.pretty
```

`prettyMut depth showElem m` formats `'a Tensor.Mut.t` for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettydyn"></a>`prettyDyn`

```sml
val prettyDyn : int -> unit -> DynTensor.t -> Compiler.pretty
```

`prettyDyn depth args dyn` formats [`DynTensor.t`](../sig/DYN_TENSOR.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyfloat16"></a>`prettyFloat16`

```sml
val prettyFloat16 : int -> unit -> TensorDtype.Float16.t -> Compiler.pretty
```

`prettyFloat16 depth args x` formats [`TensorDtype.Float16.t`](../sig/TENSOR_DTYPE.md#type-float16.t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettybfloat16"></a>`prettyBFloat16`

```sml
val prettyBFloat16 : int -> unit -> TensorDtype.BFloat16.t -> Compiler.pretty
```

`prettyBFloat16 depth args x` formats [`TensorDtype.BFloat16.t`](../sig/TENSOR_DTYPE.md#type-bfloat16.t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` re-installs all five [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks.

---

<sub>Generated by runedoc from lib/tensor/tensor\_repl\_sig.sml; do not edit.</sub>
