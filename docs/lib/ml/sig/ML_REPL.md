# signature ML_REPL

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_repl\_sig.sml](../../../../lib/ml/ml_repl_sig.sml) |

## Synopsis

```sml
signature ML_REPL
structure MlRepl :> ML_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlRepl`](../str/MlRepl.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for opaque machine learning model types in `lib/ml`. | [lib/ml/ml\_repl.sml](../../../../lib/ml/ml_repl.sml) |

REPL display options and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for
opaque machine learning model types in `lib/ml`.

When `lib/ml` is loaded in `rune-repl`, [`MlRepl`](../str/MlRepl.md) automatically installs
custom pretty-printers for [`MlTree.dt_classifier`](../sig/ML_TREE.md#type-dt_classifier), [`MlTree.dt_regressor`](../sig/ML_TREE.md#type-dt_regressor),
[`MlTree.rf_classifier`](../sig/ML_TREE.md#type-rf_classifier), [`MlTree.rf_regressor`](../sig/ML_TREE.md#type-rf_regressor), [`MlGbdt.classifier_model`](../sig/ML_GBDT.md#type-classifier_model),
[`MlGbdt.regressor_model`](../sig/ML_GBDT.md#type-regressor_model), [`MlSvm.svc_model`](../sig/ML_SVM.md#type-svc_model), [`MlLinear.logistic_model`](../sig/ML_LINEAR.md#type-logistic_model),
[`MlCluster.kmeans_model`](../sig/ML_CLUSTER.md#type-kmeans_model), and [`MlDimReduce.pca_model`](../sig/ML_DIM_REDUCE.md#type-pca_model). In batch programs
compiled by `rune`, printer registration is a zero-cost no-op.

**Equivalents** scikit-learn `__repr__` / HTML estimator diagrams;
Poly/ML `PolyML.addPrettyPrinter`; [`PrettyRepl`](../../pretty-repl/str/PrettyRepl.md).

## Interface

<pre>
signature ML_REPL =
sig
  val <a href="#val-reploptions">replOptions</a> : MlPretty.print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : MlPretty.print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; MlPretty.print_options
  val <a href="#val-prettydtclassifier">prettyDtClassifier</a> : int -&gt; unit -&gt; MlTree.dt_classifier -&gt; Compiler.pretty
  val <a href="#val-prettydtregressor">prettyDtRegressor</a> : int -&gt; unit -&gt; MlTree.dt_regressor -&gt; Compiler.pretty
  val <a href="#val-prettyrfclassifier">prettyRfClassifier</a> : int -&gt; unit -&gt; MlTree.rf_classifier -&gt; Compiler.pretty
  val <a href="#val-prettyrfregressor">prettyRfRegressor</a> : int -&gt; unit -&gt; MlTree.rf_regressor -&gt; Compiler.pretty
  val <a href="#val-prettygbdtclassifier">prettyGbdtClassifier</a> : int -&gt; unit -&gt; MlGbdt.classifier_model -&gt; Compiler.pretty
  val <a href="#val-prettygbdtregressor">prettyGbdtRegressor</a> : int -&gt; unit -&gt; MlGbdt.regressor_model -&gt; Compiler.pretty
  val <a href="#val-prettysvc">prettySvc</a> : int -&gt; unit -&gt; MlSvm.svc_model -&gt; Compiler.pretty
  val <a href="#val-prettylogistic">prettyLogistic</a> : int -&gt; unit -&gt; MlLinear.logistic_model -&gt; Compiler.pretty
  val <a href="#val-prettykmeans">prettyKMeans</a> : int -&gt; unit -&gt; MlCluster.kmeans_model -&gt; Compiler.pretty
  val <a href="#val-prettypca">prettyPca</a> : int -&gt; unit -&gt; MlDimReduce.pca_model -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : MlPretty.print_options ref
```

Global mutable reference holding the active REPL ML print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : MlPretty.print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> MlPretty.print_options
```

`getPrintOptions ()` returns the current `!replOptions`.

### <a name="val-prettydtclassifier"></a>`prettyDtClassifier`

```sml
val prettyDtClassifier : int -> unit -> MlTree.dt_classifier -> Compiler.pretty
```

`prettyDtClassifier depth args model` formats [`MlTree.dt_classifier`](../sig/ML_TREE.md#type-dt_classifier) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettydtregressor"></a>`prettyDtRegressor`

```sml
val prettyDtRegressor : int -> unit -> MlTree.dt_regressor -> Compiler.pretty
```

`prettyDtRegressor depth args model` formats [`MlTree.dt_regressor`](../sig/ML_TREE.md#type-dt_regressor) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyrfclassifier"></a>`prettyRfClassifier`

```sml
val prettyRfClassifier : int -> unit -> MlTree.rf_classifier -> Compiler.pretty
```

`prettyRfClassifier depth args model` formats [`MlTree.rf_classifier`](../sig/ML_TREE.md#type-rf_classifier) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyrfregressor"></a>`prettyRfRegressor`

```sml
val prettyRfRegressor : int -> unit -> MlTree.rf_regressor -> Compiler.pretty
```

`prettyRfRegressor depth args model` formats [`MlTree.rf_regressor`](../sig/ML_TREE.md#type-rf_regressor) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettygbdtclassifier"></a>`prettyGbdtClassifier`

```sml
val prettyGbdtClassifier : int -> unit -> MlGbdt.classifier_model -> Compiler.pretty
```

`prettyGbdtClassifier depth args model` formats [`MlGbdt.classifier_model`](../sig/ML_GBDT.md#type-classifier_model) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettygbdtregressor"></a>`prettyGbdtRegressor`

```sml
val prettyGbdtRegressor : int -> unit -> MlGbdt.regressor_model -> Compiler.pretty
```

`prettyGbdtRegressor depth args model` formats [`MlGbdt.regressor_model`](../sig/ML_GBDT.md#type-regressor_model) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettysvc"></a>`prettySvc`

```sml
val prettySvc : int -> unit -> MlSvm.svc_model -> Compiler.pretty
```

`prettySvc depth args model` formats [`MlSvm.svc_model`](../sig/ML_SVM.md#type-svc_model) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettylogistic"></a>`prettyLogistic`

```sml
val prettyLogistic : int -> unit -> MlLinear.logistic_model -> Compiler.pretty
```

`prettyLogistic depth args model` formats [`MlLinear.logistic_model`](../sig/ML_LINEAR.md#type-logistic_model) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettykmeans"></a>`prettyKMeans`

```sml
val prettyKMeans : int -> unit -> MlCluster.kmeans_model -> Compiler.pretty
```

`prettyKMeans depth args model` formats [`MlCluster.kmeans_model`](../sig/ML_CLUSTER.md#type-kmeans_model) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettypca"></a>`prettyPca`

```sml
val prettyPca : int -> unit -> MlDimReduce.pca_model -> Compiler.pretty
```

`prettyPca depth args model` formats [`MlDimReduce.pca_model`](../sig/ML_DIM_REDUCE.md#type-pca_model) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` re-installs all ten [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks.

---

<sub>Generated by runedoc from lib/ml/ml\_repl\_sig.sml; do not edit.</sub>
