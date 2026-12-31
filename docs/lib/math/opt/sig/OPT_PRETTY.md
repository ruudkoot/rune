# signature OPT_PRETTY

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_PRETTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_pretty\_sig.sml](../../../../../lib/math/opt/opt_pretty_sig.sml) |

## Synopsis

```sml
signature OPT_PRETTY
structure OptPretty :> OPT_PRETTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptPretty`](../str/OptPretty.md) | Pretty-printing and structured summary tables for optimization models and solutions via `lib/pretty`. | [lib/math/opt/opt\_pretty.sml](../../../../../lib/math/opt/opt_pretty.sml) |

Pretty-printing and structured summary tables for optimization models
([`OptModel.t`](../sig/OPT_MODEL.md#type-t)), unified solutions, LP/NLP/MILP diagnostics, and KKT
residuals via `lib/pretty`.

**Equivalents** [`SparsePretty`](../../../sparse/str/SparsePretty.md); [`TensorPretty`](../../../tensor/str/TensorPretty.md); JuMP `solution_summary`.

## Interface

<pre>
signature OPT_PRETTY =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.maxvars">maxVars</a> : int,
    <a href="#fld-print_options.linewidth">lineWidth</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-modeldoc">modelDoc</a> : print_options -&gt; OptModel.t -&gt; unit Pretty.doc
  val <a href="#val-solutiondoc">solutionDoc</a> : print_options -&gt; OptModel.solution -&gt; unit Pretty.doc
  val <a href="#val-lpsolutiondoc">lpSolutionDoc</a> : print_options -&gt; OptLp.solution -&gt; unit Pretty.doc
  val <a href="#val-nlpsolutiondoc">nlpSolutionDoc</a> : print_options -&gt; OptNlp.solution -&gt; unit Pretty.doc
  val <a href="#val-milpsolutiondoc">milpSolutionDoc</a> : print_options -&gt; OptMilp.solution -&gt; unit Pretty.doc
  val <a href="#val-modeltostring">modelToString</a> : OptModel.t -&gt; string
  val <a href="#val-modeltostringwith">modelToStringWith</a> : print_options -&gt; OptModel.t -&gt; string
  val <a href="#val-solutiontostring">solutionToString</a> : OptModel.solution -&gt; string
  val <a href="#val-solutiontostringwith">solutionToStringWith</a> : print_options -&gt; OptModel.solution -&gt; string
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  precision : int,
  maxVars : int,
  lineWidth : int
}
```

Formatting options controlling numeric precision, variable truncation, and layout width.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.precision"></a>`precision` | `int` | Fractional or significant digits for numeric values (`>= 0`). |
| <a name="fld-print_options.maxvars"></a>`maxVars` | `int` | Maximum decision vector entries shown before summarizing with `...`. |
| <a name="fld-print_options.linewidth"></a>`lineWidth` | `int` | Target document layout width in columns. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default optimization pretty-printing options (`precision = 6`, `maxVars = 16`, `lineWidth = 80`).

### <a name="val-modeldoc"></a>`modelDoc`

```sml
val modelDoc : print_options -> OptModel.t -> unit Pretty.doc
```

`modelDoc opts m` renders a structured summary of immutable model `m` as a [`Pretty`](../../../pretty/str/Pretty.md) document.

### <a name="val-solutiondoc"></a>`solutionDoc`

```sml
val solutionDoc : print_options -> OptModel.solution -> unit Pretty.doc
```

`solutionDoc opts sol` renders a unified [`OptModel.solution`](../sig/OPT_MODEL.md#type-solution) summary table as a [`Pretty`](../../../pretty/str/Pretty.md) document.

### <a name="val-lpsolutiondoc"></a>`lpSolutionDoc`

```sml
val lpSolutionDoc : print_options -> OptLp.solution -> unit Pretty.doc
```

`lpSolutionDoc opts sol` renders an [`OptLp.solution`](../sig/OPT_LP.md#type-solution) summary table as a [`Pretty`](../../../pretty/str/Pretty.md) document.

### <a name="val-nlpsolutiondoc"></a>`nlpSolutionDoc`

```sml
val nlpSolutionDoc : print_options -> OptNlp.solution -> unit Pretty.doc
```

`nlpSolutionDoc opts sol` renders an [`OptNlp.solution`](../sig/OPT_NLP.md#type-solution) KKT diagnostic table as a [`Pretty`](../../../pretty/str/Pretty.md) document.

### <a name="val-milpsolutiondoc"></a>`milpSolutionDoc`

```sml
val milpSolutionDoc : print_options -> OptMilp.solution -> unit Pretty.doc
```

`milpSolutionDoc opts sol` renders an [`OptMilp.solution`](../sig/OPT_MILP.md#type-solution) bound/gap table as a [`Pretty`](../../../pretty/str/Pretty.md) document.

### <a name="val-modeltostring"></a>`modelToString`

```sml
val modelToString : OptModel.t -> string
```

`modelToString m` renders `m` to a plain ASCII string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-modeltostringwith"></a>`modelToStringWith`

```sml
val modelToStringWith : print_options -> OptModel.t -> string
```

`modelToStringWith opts m` renders `m` to a plain ASCII string using `opts`.

### <a name="val-solutiontostring"></a>`solutionToString`

```sml
val solutionToString : OptModel.solution -> string
```

`solutionToString sol` renders `sol` to a plain ASCII string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-solutiontostringwith"></a>`solutionToStringWith`

```sml
val solutionToStringWith : print_options -> OptModel.solution -> string
```

`solutionToStringWith opts sol` renders `sol` to a plain ASCII string using `opts`.

## See also

[`OPT_MODEL`](../sig/OPT_MODEL.md), [`OPT_REPL`](../sig/OPT_REPL.md), `PRETTY`

---

<sub>Generated by runedoc from lib/math/opt/opt\_pretty\_sig.sml; do not edit.</sub>
