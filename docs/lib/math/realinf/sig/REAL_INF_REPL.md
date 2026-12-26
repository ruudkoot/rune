# signature REAL_INF_REPL

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **REAL_INF_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/real\_inf\_repl\_sig.sml](../../../../../lib/math/realinf/real_inf_repl_sig.sml) |

## Synopsis

```sml
signature REAL_INF_REPL
structure RealInfRepl :> REAL_INF_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RealInfRepl`](../str/RealInfRepl.md) | REPL display precision controls, canonical [`print_options`](#type-print_options), and `Compiler.addPrettyPrinter` hooks for [`BigFloat.t`](../sig/BIG_FLOAT.md#type-t), [`RealBall.t`](../sig/REAL_BALL.md#type-t), [`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t), [`RealInf.t`](../sig/REAL_INF.md#type-t), and [`ComplexInf.t`](../sig/COMPLEX_INF.md#type-t) backed by `PrettyRepl`. | [lib/math/realinf/real\_inf\_repl.sml](../../../../../lib/math/realinf/real_inf_repl.sml) |

REPL display precision controls, canonical [`print_options`](#type-print_options), and
[`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for [`BigFloat.t`](../sig/BIG_FLOAT.md#type-t), [`RealBall.t`](../sig/REAL_BALL.md#type-t),
[`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t), [`RealInf.t`](../sig/REAL_INF.md#type-t), and [`ComplexInf.t`](../sig/COMPLEX_INF.md#type-t) backed by [`PrettyRepl`](../../../pretty-repl/str/PrettyRepl.md).

When `lib/math/realinf` is loaded in `rune-repl` via `--library math/realinf` or
`:load math/realinf`, [`RealInfRepl`](../str/RealInfRepl.md) automatically installs custom pretty-printers
for all five numeric types. In batch programs compiled by `rune`, printer
registration is a zero-cost no-op.

**Equivalents** Arb `arb_printn` / `acb_printn`; SymPy `mpmath.mp.dps` REPL
display; Python `decimal.getcontext().prec`.

## Interface

<pre>
signature REAL_INF_REPL =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.digits">digits</a> : int,
    <a href="#fld-print_options.maxbits">maxBits</a> : int,
    <a href="#fld-print_options.style">style</a> : RealInf.repl_style,
    <a href="#fld-print_options.ascii">ascii</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-setdigits">setDigits</a> : int -&gt; unit
  val <a href="#val-getdigits">getDigits</a> : unit -&gt; int
  val <a href="#val-setmaxbits">setMaxBits</a> : int -&gt; unit
  val <a href="#val-getmaxbits">getMaxBits</a> : unit -&gt; int
  val <a href="#val-setstyle">setStyle</a> : RealInf.repl_style -&gt; unit
  val <a href="#val-getstyle">getStyle</a> : unit -&gt; RealInf.repl_style
  val <a href="#val-setascii">setAscii</a> : bool -&gt; unit
  val <a href="#val-getascii">getAscii</a> : unit -&gt; bool
  val <a href="#val-prettybigfloat">prettyBigFloat</a> : int -&gt; unit -&gt; BigFloat.t -&gt; Compiler.pretty
  val <a href="#val-prettyrealball">prettyRealBall</a> : int -&gt; unit -&gt; RealBall.t -&gt; Compiler.pretty
  val <a href="#val-prettycomplexball">prettyComplexBall</a> : int -&gt; unit -&gt; ComplexBall.t -&gt; Compiler.pretty
  val <a href="#val-prettyrealinf">prettyRealInf</a> : int -&gt; unit -&gt; RealInf.t -&gt; Compiler.pretty
  val <a href="#val-prettycomplexinf">prettyComplexInf</a> : int -&gt; unit -&gt; ComplexInf.t -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  digits : int,
  maxBits : int,
  style : RealInf.repl_style,
  ascii : bool
}
```

Formatting options controlling REPL display precision, budget, style, and ASCII mode.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.digits"></a>`digits` | `int` | Decimal digits shown (`[1, 100000]`, default `20`). |
| <a name="fld-print_options.maxbits"></a>`maxBits` | `int` | Refinement bit budget (`[64, 1048576]`, default `1024`). |
| <a name="fld-print_options.style"></a>`style` | `RealInf.repl_style` | Active [`RealInf.repl_style`](../sig/REAL_INF.md#type-repl_style) (`StyleAuto` by default). |
| <a name="fld-print_options.ascii"></a>`ascii` | `bool` | When `true`, emit ASCII `+/-` instead of UTF-8 plus-minus (`false` by default). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default realinf REPL print options (`digits = 20`, `maxBits = 1024`, `style = StyleAuto`, `ascii = false`).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference synchronized with `RealInf.repl*` display controls.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` clamps and applies `opts` to [`replOptions`](#val-reploptions) and `RealInf.repl*`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the active print options synchronized from `RealInf.repl*`.

### <a name="val-setdigits"></a>`setDigits`

```sml
val setDigits : int -> unit
```

`setDigits d` sets [`RealInf.replDigits`](../sig/REAL_INF.md#val-repldigits) to `d` (clamped to `[1, 100000]`).

**Example** `(setDigits 25; getDigits () = 25)`

### <a name="val-getdigits"></a>`getDigits`

```sml
val getDigits : unit -> int
```

`getDigits ()` returns the current REPL decimal digit count `!RealInf.replDigits`.

### <a name="val-setmaxbits"></a>`setMaxBits`

```sml
val setMaxBits : int -> unit
```

`setMaxBits bits` sets [`RealInf.replMaxBits`](../sig/REAL_INF.md#val-replmaxbits) to `bits` (clamped to `[64, 1048576]`).

### <a name="val-getmaxbits"></a>`getMaxBits`

```sml
val getMaxBits : unit -> int
```

`getMaxBits ()` returns the current REPL refinement bit cap `!RealInf.replMaxBits`.

### <a name="val-setstyle"></a>`setStyle`

```sml
val setStyle : RealInf.repl_style -> unit
```

`setStyle style` sets [`RealInf.replStyle`](../sig/REAL_INF.md#val-replstyle) to `style`.

### <a name="val-getstyle"></a>`getStyle`

```sml
val getStyle : unit -> RealInf.repl_style
```

`getStyle ()` returns the current REPL display style `!RealInf.replStyle`.

### <a name="val-setascii"></a>`setAscii`

```sml
val setAscii : bool -> unit
```

`setAscii flag` sets [`RealInf.replAscii`](../sig/REAL_INF.md#val-replascii) (`true` for ASCII `+/-`, `false` for UTF-8 plus-minus).

### <a name="val-getascii"></a>`getAscii`

```sml
val getAscii : unit -> bool
```

`getAscii ()` returns `!RealInf.replAscii`.

### <a name="val-prettybigfloat"></a>`prettyBigFloat`

```sml
val prettyBigFloat : int -> unit -> BigFloat.t -> Compiler.pretty
```

`prettyBigFloat depth args x` formats [`BigFloat.t`](../sig/BIG_FLOAT.md#type-t) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyrealball"></a>`prettyRealBall`

```sml
val prettyRealBall : int -> unit -> RealBall.t -> Compiler.pretty
```

`prettyRealBall depth args x` formats [`RealBall.t`](../sig/REAL_BALL.md#type-t) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycomplexball"></a>`prettyComplexBall`

```sml
val prettyComplexBall : int -> unit -> ComplexBall.t -> Compiler.pretty
```

`prettyComplexBall depth args z` formats [`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyrealinf"></a>`prettyRealInf`

```sml
val prettyRealInf : int -> unit -> RealInf.t -> Compiler.pretty
```

`prettyRealInf depth args x` formats [`RealInf.t`](../sig/REAL_INF.md#type-t) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycomplexinf"></a>`prettyComplexInf`

```sml
val prettyComplexInf : int -> unit -> ComplexInf.t -> Compiler.pretty
```

`prettyComplexInf depth args z` formats [`ComplexInf.t`](../sig/COMPLEX_INF.md#type-t) for [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` re-installs all five [`Compiler.addPrettyPrinter`](../../../basis/sig/COMPILER.md#val-addprettyprinter) hooks in the active REPL session.

---

<sub>Generated by runedoc from lib/math/realinf/real\_inf\_repl\_sig.sml; do not edit.</sub>
