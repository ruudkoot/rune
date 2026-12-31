# signature COMBOPT_PRETTY

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **COMBOPT_PRETTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/math/combopt/combopt\_pretty\_sig.sml](../../../../../lib/math/combopt/combopt_pretty_sig.sml) |

## Synopsis

```sml
signature COMBOPT_PRETTY
structure CombOptPretty :> COMBOPT_PRETTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CombOptPretty`](../str/CombOptPretty.md) | Pretty-printing and structured summary tables for combinatorial OR models and solutions. | [lib/math/combopt/combopt\_pretty.sml](../../../../../lib/math/combopt/combopt_pretty.sml) |

Pretty-printing and structured summary tables for combinatorial OR models and solutions.

Formats knapsack, set cover, bin packing, scheduling, and QAP results as
[`Pretty.doc`](../../../pretty/sig/PRETTY.md#type-doc) layouts and ASCII strings via `lib/pretty`.

**Equivalents** [`OptPretty`](../../opt/str/OptPretty.md); `RoutingPretty`; [`CpSatPretty`](../../cpsat/str/CpSatPretty.md).

## Interface

<pre>
signature COMBOPT_PRETTY =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.maxitems">maxItems</a> : int,
    <a href="#fld-print_options.maxrows">maxRows</a> : int,
    <a href="#fld-print_options.linewidth">lineWidth</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-knapsacksolutiondoc">knapsackSolutionDoc</a> : print_options -&gt; Knapsack.solution -&gt; unit Pretty.doc
  val <a href="#val-setcovermodeldoc">setCoverModelDoc</a> : print_options -&gt; SetCover.model -&gt; unit Pretty.doc
  val <a href="#val-setcoversolutiondoc">setCoverSolutionDoc</a> : print_options -&gt; SetCover.solution -&gt; unit Pretty.doc
  val <a href="#val-vbpsolutiondoc">vbpSolutionDoc</a> : print_options -&gt; BinPack.vbp_solution -&gt; unit Pretty.doc
  val <a href="#val-pack2dsolutiondoc">pack2dSolutionDoc</a> : print_options -&gt; BinPack.pack2d_solution -&gt; unit Pretty.doc
  val <a href="#val-jsspsolutiondoc">jsspSolutionDoc</a> : print_options -&gt; Schedule.jssp_solution -&gt; unit Pretty.doc
  val <a href="#val-rcpspsolutiondoc">rcpspSolutionDoc</a> : print_options -&gt; Schedule.rcpsp_solution -&gt; unit Pretty.doc
  val <a href="#val-coursesolutiondoc">courseSolutionDoc</a> : print_options -&gt; Schedule.course_solution -&gt; unit Pretty.doc
  val <a href="#val-qapsolutiondoc">qapSolutionDoc</a> : print_options -&gt; Qap.solution -&gt; unit Pretty.doc
  val <a href="#val-setcovermodeltostring">setCoverModelToString</a> : SetCover.model -&gt; string
  val <a href="#val-setcovermodeltostringwith">setCoverModelToStringWith</a> : print_options -&gt; SetCover.model -&gt; string
  val <a href="#val-knapsacksolutiontostring">knapsackSolutionToString</a> : Knapsack.solution -&gt; string
  val <a href="#val-setcoversolutiontostring">setCoverSolutionToString</a> : SetCover.solution -&gt; string
  val <a href="#val-vbpsolutiontostring">vbpSolutionToString</a> : BinPack.vbp_solution -&gt; string
  val <a href="#val-jsspsolutiontostring">jsspSolutionToString</a> : Schedule.jssp_solution -&gt; string
  val <a href="#val-rcpspsolutiontostring">rcpspSolutionToString</a> : Schedule.rcpsp_solution -&gt; string
  val <a href="#val-qapsolutiontostring">qapSolutionToString</a> : Qap.solution -&gt; string
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  maxItems : int,
  maxRows : int,
  lineWidth : int
}
```

Formatting options controlling item/row truncation and target layout width.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.maxitems"></a>`maxItems` | `int` | Maximum selected items, subsets, or bins shown before summarizing. |
| <a name="fld-print_options.maxrows"></a>`maxRows` | `int` | Maximum tasks, jobs, or rows displayed before summarizing. |
| <a name="fld-print_options.linewidth"></a>`lineWidth` | `int` | Target document layout width in columns. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default formatting options (`maxItems = 16`, `maxRows = 16`, `lineWidth = 80`).

### <a name="val-knapsacksolutiondoc"></a>`knapsackSolutionDoc`

```sml
val knapsackSolutionDoc : print_options -> Knapsack.solution -> unit Pretty.doc
```

`knapsackSolutionDoc opts sol` renders a [`Knapsack.solution`](../sig/KNAPSACK.md#type-solution) summary document.

### <a name="val-setcovermodeldoc"></a>`setCoverModelDoc`

```sml
val setCoverModelDoc : print_options -> SetCover.model -> unit Pretty.doc
```

`setCoverModelDoc opts m` renders a structural summary of [`SetCover.model`](../sig/SET_COVER.md#type-model) `m`.

### <a name="val-setcoversolutiondoc"></a>`setCoverSolutionDoc`

```sml
val setCoverSolutionDoc : print_options -> SetCover.solution -> unit Pretty.doc
```

`setCoverSolutionDoc opts sol` renders a [`SetCover.solution`](../sig/SET_COVER.md#type-solution) summary document.

### <a name="val-vbpsolutiondoc"></a>`vbpSolutionDoc`

```sml
val vbpSolutionDoc : print_options -> BinPack.vbp_solution -> unit Pretty.doc
```

`vbpSolutionDoc opts sol` renders a [`BinPack.vbp_solution`](../sig/BIN_PACK.md#type-vbp_solution) summary document.

### <a name="val-pack2dsolutiondoc"></a>`pack2dSolutionDoc`

```sml
val pack2dSolutionDoc : print_options -> BinPack.pack2d_solution -> unit Pretty.doc
```

`pack2dSolutionDoc opts sol` renders a [`BinPack.pack2d_solution`](../sig/BIN_PACK.md#type-pack2d_solution) summary document.

### <a name="val-jsspsolutiondoc"></a>`jsspSolutionDoc`

```sml
val jsspSolutionDoc : print_options -> Schedule.jssp_solution -> unit Pretty.doc
```

`jsspSolutionDoc opts sol` renders a [`Schedule.jssp_solution`](../sig/SCHEDULE.md#type-jssp_solution) summary document.

### <a name="val-rcpspsolutiondoc"></a>`rcpspSolutionDoc`

```sml
val rcpspSolutionDoc : print_options -> Schedule.rcpsp_solution -> unit Pretty.doc
```

`rcpspSolutionDoc opts sol` renders a [`Schedule.rcpsp_solution`](../sig/SCHEDULE.md#type-rcpsp_solution) summary document.

### <a name="val-coursesolutiondoc"></a>`courseSolutionDoc`

```sml
val courseSolutionDoc : print_options -> Schedule.course_solution -> unit Pretty.doc
```

`courseSolutionDoc opts sol` renders a [`Schedule.course_solution`](../sig/SCHEDULE.md#type-course_solution) summary document.

### <a name="val-qapsolutiondoc"></a>`qapSolutionDoc`

```sml
val qapSolutionDoc : print_options -> Qap.solution -> unit Pretty.doc
```

`qapSolutionDoc opts sol` renders a [`Qap.solution`](../sig/QAP.md#type-solution) summary document.

### <a name="val-setcovermodeltostring"></a>`setCoverModelToString`

```sml
val setCoverModelToString : SetCover.model -> string
```

`setCoverModelToString m` renders `m` to an ASCII string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-setcovermodeltostringwith"></a>`setCoverModelToStringWith`

```sml
val setCoverModelToStringWith : print_options -> SetCover.model -> string
```

`setCoverModelToStringWith opts m` renders `m` to an ASCII string using `opts`.

### <a name="val-knapsacksolutiontostring"></a>`knapsackSolutionToString`

```sml
val knapsackSolutionToString : Knapsack.solution -> string
```

`knapsackSolutionToString sol` renders `sol` to an ASCII string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-setcoversolutiontostring"></a>`setCoverSolutionToString`

```sml
val setCoverSolutionToString : SetCover.solution -> string
```

`setCoverSolutionToString sol` renders `sol` to an ASCII string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-vbpsolutiontostring"></a>`vbpSolutionToString`

```sml
val vbpSolutionToString : BinPack.vbp_solution -> string
```

`vbpSolutionToString sol` renders `sol` to an ASCII string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-jsspsolutiontostring"></a>`jsspSolutionToString`

```sml
val jsspSolutionToString : Schedule.jssp_solution -> string
```

`jsspSolutionToString sol` renders `sol` to an ASCII string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-rcpspsolutiontostring"></a>`rcpspSolutionToString`

```sml
val rcpspSolutionToString : Schedule.rcpsp_solution -> string
```

`rcpspSolutionToString sol` renders `sol` to an ASCII string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-qapsolutiontostring"></a>`qapSolutionToString`

```sml
val qapSolutionToString : Qap.solution -> string
```

`qapSolutionToString sol` renders `sol` to an ASCII string using [`defaultOptions`](#val-defaultoptions).

## See also

[`KNAPSACK`](../sig/KNAPSACK.md), [`SET_COVER`](../sig/SET_COVER.md), [`BIN_PACK`](../sig/BIN_PACK.md), [`SCHEDULE`](../sig/SCHEDULE.md), [`QAP`](../sig/QAP.md), [`COMBOPT_REPL`](../sig/COMBOPT_REPL.md)

---

<sub>Generated by runedoc from lib/math/combopt/combopt\_pretty\_sig.sml; do not edit.</sub>
