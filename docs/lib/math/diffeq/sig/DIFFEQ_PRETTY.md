# signature DIFFEQ_PRETTY

[Differential and Integral Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **DIFFEQ_PRETTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/math/diffeq/diffeq\_pretty\_sig.sml](../../../../../lib/math/diffeq/diffeq_pretty_sig.sml) |

## Synopsis

```sml
signature DIFFEQ_PRETTY
structure DiffEqPretty :> DIFFEQ_PRETTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DiffEqPretty`](../str/DiffEqPretty.md) | Pretty-printing layout documents and summaries for `lib/math/diffeq`. | [lib/math/diffeq/diffeq\_pretty.sml](../../../../../lib/math/diffeq/diffeq_pretty.sml) |

Pretty-printing layout documents and summaries for `lib/math/diffeq`
IVP, DAE, BVP, Sturm-Liouville, and integral-equation solutions using
`lib/pretty`.

**Equivalents** [`TensorPretty`](../../../tensor/str/TensorPretty.md); [`SparsePretty`](../../../sparse/str/SparsePretty.md).

## Interface

<pre>
signature DIFFEQ_PRETTY =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.maxitems">maxItems</a> : int,
    <a href="#fld-print_options.linewidth">lineWidth</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-docivp">docIvp</a> : print_options -&gt; Ivp.solution -&gt; unit Pretty.doc
  val <a href="#val-docdae">docDae</a> : print_options -&gt; Dae.solution -&gt; unit Pretty.doc
  val <a href="#val-docbvp">docBvp</a> : print_options -&gt; Bvp.solution -&gt; unit Pretty.doc
  val <a href="#val-docsleigenvalue">docSlEigenvalue</a> : print_options -&gt; SturmLiouville.eigenvalue_result -&gt; unit Pretty.doc
  val <a href="#val-docsleigenpair">docSlEigenpair</a> : print_options -&gt; SturmLiouville.eigenpair_result -&gt; unit Pretty.doc
  val <a href="#val-docinteq">docIntEq</a> : print_options -&gt; IntEq.solution -&gt; unit Pretty.doc
  val <a href="#val-tostringivp">toStringIvp</a> : Ivp.solution -&gt; string
  val <a href="#val-tostringdae">toStringDae</a> : Dae.solution -&gt; string
  val <a href="#val-tostringbvp">toStringBvp</a> : Bvp.solution -&gt; string
  val <a href="#val-tostringsleigenvalue">toStringSlEigenvalue</a> : SturmLiouville.eigenvalue_result -&gt; string
  val <a href="#val-tostringsleigenpair">toStringSlEigenpair</a> : SturmLiouville.eigenpair_result -&gt; string
  val <a href="#val-tostringinteq">toStringIntEq</a> : IntEq.solution -&gt; string
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  precision : int,
  maxItems : int,
  lineWidth : int
}
```

Formatting options controlling numeric precision, item truncation, and line width.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.precision"></a>`precision` | `int` |  |
| <a name="fld-print_options.maxitems"></a>`maxItems` | `int` |  |
| <a name="fld-print_options.linewidth"></a>`lineWidth` | `int` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default print options (`precision = 6`, `maxItems = 6`, `lineWidth = 80`).

### <a name="val-docivp"></a>`docIvp`

```sml
val docIvp : print_options -> Ivp.solution -> unit Pretty.doc
```

`docIvp opts sol` builds a `unit Pretty.doc` summarizing IVP solution `sol`.

### <a name="val-docdae"></a>`docDae`

```sml
val docDae : print_options -> Dae.solution -> unit Pretty.doc
```

`docDae opts sol` builds a `unit Pretty.doc` summarizing DAE solution `sol`.

### <a name="val-docbvp"></a>`docBvp`

```sml
val docBvp : print_options -> Bvp.solution -> unit Pretty.doc
```

`docBvp opts sol` builds a `unit Pretty.doc` summarizing BVP solution `sol`.

### <a name="val-docsleigenvalue"></a>`docSlEigenvalue`

```sml
val docSlEigenvalue : print_options -> SturmLiouville.eigenvalue_result -> unit Pretty.doc
```

`docSlEigenvalue opts r` builds a `unit Pretty.doc` summarizing Sturm-Liouville eigenvalue `r`.

### <a name="val-docsleigenpair"></a>`docSlEigenpair`

```sml
val docSlEigenpair : print_options -> SturmLiouville.eigenpair_result -> unit Pretty.doc
```

`docSlEigenpair opts r` builds a `unit Pretty.doc` summarizing Sturm-Liouville eigenpair `r`.

### <a name="val-docinteq"></a>`docIntEq`

```sml
val docIntEq : print_options -> IntEq.solution -> unit Pretty.doc
```

`docIntEq opts sol` builds a `unit Pretty.doc` summarizing integral-equation solution `sol`.

### <a name="val-tostringivp"></a>`toStringIvp`

```sml
val toStringIvp : Ivp.solution -> string
```

`toStringIvp sol` renders IVP solution `sol` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringdae"></a>`toStringDae`

```sml
val toStringDae : Dae.solution -> string
```

`toStringDae sol` renders DAE solution `sol` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringbvp"></a>`toStringBvp`

```sml
val toStringBvp : Bvp.solution -> string
```

`toStringBvp sol` renders BVP solution `sol` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringsleigenvalue"></a>`toStringSlEigenvalue`

```sml
val toStringSlEigenvalue : SturmLiouville.eigenvalue_result -> string
```

`toStringSlEigenvalue r` renders Sturm-Liouville eigenvalue `r` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringsleigenpair"></a>`toStringSlEigenpair`

```sml
val toStringSlEigenpair : SturmLiouville.eigenpair_result -> string
```

`toStringSlEigenpair r` renders Sturm-Liouville eigenpair `r` using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringinteq"></a>`toStringIntEq`

```sml
val toStringIntEq : IntEq.solution -> string
```

`toStringIntEq sol` renders integral-equation solution `sol` using [`defaultOptions`](#val-defaultoptions).

---

<sub>Generated by runedoc from lib/math/diffeq/diffeq\_pretty\_sig.sml; do not edit.</sub>
