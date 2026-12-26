# signature NN_RNN

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_RNN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_rnn\_sig.sml](../../../../lib/nn/nn_rnn_sig.sml) |

## Synopsis

```sml
signature NN_RNN
structure NnRnn :> NN_RNN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnRnn`](../str/NnRnn.md) | Differentiable recurrent neural-network cells ([`rnnCell`](#val-rnncell), [`lstmCell`](#val-lstmcell), [`gruCell`](#val-grucell)) and multi-layer bidirectional sequence layers ([`rnn`](#val-rnn), [`lstm`](#val-lstm), [`gru`](#val-gru)). | [lib/nn/nn\_rnn.sml](../../../../lib/nn/nn_rnn.sml) |

Differentiable recurrent neural-network cells ([`rnnCell`](#val-rnncell), [`lstmCell`](#val-lstmcell),
[`gruCell`](#val-grucell)) and multi-layer bidirectional sequence layers ([`rnn`](#val-rnn), [`lstm`](#val-lstm), [`gru`](#val-gru)).

**Equivalents** PyTorch `torch.nn.RNN` / `LSTM` / `GRU`,
JAX `flax.linen.RNN` / `LSTMCell` / `GRUCell`.

## Contents

[Single-Step Recurrent Cells](#single-step-recurrent-cells) &middot;
[Multi-Layer &amp; Bidirectional Sequence Layers](#multi-layer--bidirectional-sequence-layers)

## Interface

<pre>
signature NN_RNN =
sig
  datatype <a href="#type-rnn_nonlinearity">rnn_nonlinearity</a> =
      <a href="#con-rnntanh">RnnTanh</a>
    | <a href="#con-rnnrelu">RnnRelu</a>
  val <a href="#val-rnncell">rnnCell</a> :
    {<a href="#fld-rnncell.nonlinearity">nonlinearity</a> : rnn_nonlinearity}
    -&gt; {input : 'a Autograd.var,
        hx : 'a Autograd.var,
        weightIh : 'a Autograd.var,
        weightHh : 'a Autograd.var,
        biasIh : 'a Autograd.var option,
        biasHh : 'a Autograd.var option}
    -&gt; 'a Autograd.var
  val <a href="#val-lstmcell">lstmCell</a> :
    {<a href="#fld-lstmcell.input">input</a> : 'a Autograd.var,
     <a href="#fld-lstmcell.hx">hx</a> : 'a Autograd.var,
     <a href="#fld-lstmcell.cx">cx</a> : 'a Autograd.var,
     <a href="#fld-lstmcell.weightih">weightIh</a> : 'a Autograd.var,
     <a href="#fld-lstmcell.weighthh">weightHh</a> : 'a Autograd.var,
     <a href="#fld-lstmcell.biasih">biasIh</a> : 'a Autograd.var option,
     <a href="#fld-lstmcell.biashh">biasHh</a> : 'a Autograd.var option}
    -&gt; 'a Autograd.var * 'a Autograd.var
  val <a href="#val-grucell">gruCell</a> :
    {<a href="#fld-grucell.input">input</a> : 'a Autograd.var,
     <a href="#fld-grucell.hx">hx</a> : 'a Autograd.var,
     <a href="#fld-grucell.weightih">weightIh</a> : 'a Autograd.var,
     <a href="#fld-grucell.weighthh">weightHh</a> : 'a Autograd.var,
     <a href="#fld-grucell.biasih">biasIh</a> : 'a Autograd.var option,
     <a href="#fld-grucell.biashh">biasHh</a> : 'a Autograd.var option}
    -&gt; 'a Autograd.var
  val <a href="#val-rnnforward">rnnForward</a> :
    {<a href="#fld-rnnforward.inputsize">inputSize</a> : int, <a href="#fld-rnnforward.hiddensize">hiddenSize</a> : int, <a href="#fld-rnnforward.numlayers">numLayers</a> : int,
     <a href="#fld-rnnforward.nonlinearity">nonlinearity</a> : rnn_nonlinearity, <a href="#fld-rnnforward.bias">bias</a> : bool, <a href="#fld-rnnforward.bidirectional">bidirectional</a> : bool,
     <a href="#fld-rnnforward.dropout">dropout</a> : real, <a href="#fld-rnnforward.batchfirst">batchFirst</a> : bool}
    -&gt; {params : 'a ParamTree.var_tree,
        hx : 'a Autograd.var option,
        ctx : NnContext.t,
        input : 'a Autograd.var}
    -&gt; 'a Autograd.var * 'a Autograd.var * NnContext.t
  val <a href="#val-rnn">rnn</a> :
    {<a href="#fld-rnn.inputsize">inputSize</a> : int, <a href="#fld-rnn.hiddensize">hiddenSize</a> : int, <a href="#fld-rnn.numlayers">numLayers</a> : int,
     <a href="#fld-rnn.nonlinearity">nonlinearity</a> : rnn_nonlinearity, <a href="#fld-rnn.bias">bias</a> : bool, <a href="#fld-rnn.bidirectional">bidirectional</a> : bool,
     <a href="#fld-rnn.dropout">dropout</a> : real, <a href="#fld-rnn.batchfirst">batchFirst</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-lstmforward">lstmForward</a> :
    {<a href="#fld-lstmforward.inputsize">inputSize</a> : int, <a href="#fld-lstmforward.hiddensize">hiddenSize</a> : int, <a href="#fld-lstmforward.numlayers">numLayers</a> : int,
     <a href="#fld-lstmforward.bias">bias</a> : bool, <a href="#fld-lstmforward.bidirectional">bidirectional</a> : bool, <a href="#fld-lstmforward.dropout">dropout</a> : real, <a href="#fld-lstmforward.batchfirst">batchFirst</a> : bool}
    -&gt; {params : 'a ParamTree.var_tree,
        hx : ('a Autograd.var * 'a Autograd.var) option,
        ctx : NnContext.t,
        input : 'a Autograd.var}
    -&gt; 'a Autograd.var * ('a Autograd.var * 'a Autograd.var) * NnContext.t
  val <a href="#val-lstm">lstm</a> :
    {<a href="#fld-lstm.inputsize">inputSize</a> : int, <a href="#fld-lstm.hiddensize">hiddenSize</a> : int, <a href="#fld-lstm.numlayers">numLayers</a> : int,
     <a href="#fld-lstm.bias">bias</a> : bool, <a href="#fld-lstm.bidirectional">bidirectional</a> : bool, <a href="#fld-lstm.dropout">dropout</a> : real, <a href="#fld-lstm.batchfirst">batchFirst</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-gruforward">gruForward</a> :
    {<a href="#fld-gruforward.inputsize">inputSize</a> : int, <a href="#fld-gruforward.hiddensize">hiddenSize</a> : int, <a href="#fld-gruforward.numlayers">numLayers</a> : int,
     <a href="#fld-gruforward.bias">bias</a> : bool, <a href="#fld-gruforward.bidirectional">bidirectional</a> : bool, <a href="#fld-gruforward.dropout">dropout</a> : real, <a href="#fld-gruforward.batchfirst">batchFirst</a> : bool}
    -&gt; {params : 'a ParamTree.var_tree,
        hx : 'a Autograd.var option,
        ctx : NnContext.t,
        input : 'a Autograd.var}
    -&gt; 'a Autograd.var * 'a Autograd.var * NnContext.t
  val <a href="#val-gru">gru</a> :
    {<a href="#fld-gru.inputsize">inputSize</a> : int, <a href="#fld-gru.hiddensize">hiddenSize</a> : int, <a href="#fld-gru.numlayers">numLayers</a> : int,
     <a href="#fld-gru.bias">bias</a> : bool, <a href="#fld-gru.bidirectional">bidirectional</a> : bool, <a href="#fld-gru.dropout">dropout</a> : real, <a href="#fld-gru.batchfirst">batchFirst</a> : bool}
    -&gt; ('a, unit) NnLayer.module
end
</pre>

### <a name="type-rnn_nonlinearity"></a>`rnn_nonlinearity`

```sml
datatype rnn_nonlinearity =
    RnnTanh
  | RnnRelu
```

Nonlinearity applied in vanilla Elman RNN cells.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rnntanh"></a>`RnnTanh` |  | Hyperbolic tangent nonlinearity. |
| <a name="con-rnnrelu"></a>`RnnRelu` |  | Rectified linear unit nonlinearity. |

## Single-Step Recurrent Cells

### <a name="val-rnncell"></a>`rnnCell`

```sml
val rnnCell :
  {nonlinearity : rnn_nonlinearity}
  -> {input : 'a Autograd.var,
      hx : 'a Autograd.var,
      weightIh : 'a Autograd.var,
      weightHh : 'a Autograd.var,
      biasIh : 'a Autograd.var option,
      biasHh : 'a Autograd.var option}
  -> 'a Autograd.var
```

`rnnCell {nonlinearity} args` applies one vanilla RNN step to `[N, in]` or `[in]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rnncell.nonlinearity"></a>`nonlinearity` | `rnn_nonlinearity` |  |

### <a name="val-lstmcell"></a>`lstmCell`

```sml
val lstmCell :
  {input : 'a Autograd.var,
   hx : 'a Autograd.var,
   cx : 'a Autograd.var,
   weightIh : 'a Autograd.var,
   weightHh : 'a Autograd.var,
   biasIh : 'a Autograd.var option,
   biasHh : 'a Autograd.var option}
  -> 'a Autograd.var * 'a Autograd.var
```

`lstmCell args` applies one LSTM step returning `(hy, cy)`.

Gate weights follow `(input, forget, cell, output)` order of size `4 * H`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lstmcell.input"></a>`input` | `'a Autograd.var` |  |
| <a name="fld-lstmcell.hx"></a>`hx` | `'a Autograd.var` |  |
| <a name="fld-lstmcell.cx"></a>`cx` | `'a Autograd.var` |  |
| <a name="fld-lstmcell.weightih"></a>`weightIh` | `'a Autograd.var` |  |
| <a name="fld-lstmcell.weighthh"></a>`weightHh` | `'a Autograd.var` |  |
| <a name="fld-lstmcell.biasih"></a>`biasIh` | `'a Autograd.var option` |  |
| <a name="fld-lstmcell.biashh"></a>`biasHh` | `'a Autograd.var option` |  |

### <a name="val-grucell"></a>`gruCell`

```sml
val gruCell :
  {input : 'a Autograd.var,
   hx : 'a Autograd.var,
   weightIh : 'a Autograd.var,
   weightHh : 'a Autograd.var,
   biasIh : 'a Autograd.var option,
   biasHh : 'a Autograd.var option}
  -> 'a Autograd.var
```

`gruCell args` applies one GRU step returning `hy`.

Gate weights follow `(reset, update, new)` order of size `3 * H`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grucell.input"></a>`input` | `'a Autograd.var` |  |
| <a name="fld-grucell.hx"></a>`hx` | `'a Autograd.var` |  |
| <a name="fld-grucell.weightih"></a>`weightIh` | `'a Autograd.var` |  |
| <a name="fld-grucell.weighthh"></a>`weightHh` | `'a Autograd.var` |  |
| <a name="fld-grucell.biasih"></a>`biasIh` | `'a Autograd.var option` |  |
| <a name="fld-grucell.biashh"></a>`biasHh` | `'a Autograd.var option` |  |

## Multi-Layer &amp; Bidirectional Sequence Layers

### <a name="val-rnnforward"></a>`rnnForward`

```sml
val rnnForward :
  {inputSize : int, hiddenSize : int, numLayers : int,
   nonlinearity : rnn_nonlinearity, bias : bool, bidirectional : bool,
   dropout : real, batchFirst : bool}
  -> {params : 'a ParamTree.var_tree,
      hx : 'a Autograd.var option,
      ctx : NnContext.t,
      input : 'a Autograd.var}
  -> 'a Autograd.var * 'a Autograd.var * NnContext.t
```

`rnnForward cfg args` evaluates a multi-layer (bi-)RNN returning `(out, hn, ctx')`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `MissingParameter`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rnnforward.inputsize"></a>`inputSize` | `int` |  |
| <a name="fld-rnnforward.hiddensize"></a>`hiddenSize` | `int` |  |
| <a name="fld-rnnforward.numlayers"></a>`numLayers` | `int` |  |
| <a name="fld-rnnforward.nonlinearity"></a>`nonlinearity` | `rnn_nonlinearity` |  |
| <a name="fld-rnnforward.bias"></a>`bias` | `bool` |  |
| <a name="fld-rnnforward.bidirectional"></a>`bidirectional` | `bool` |  |
| <a name="fld-rnnforward.dropout"></a>`dropout` | `real` |  |
| <a name="fld-rnnforward.batchfirst"></a>`batchFirst` | `bool` |  |

### <a name="val-rnn"></a>`rnn`

```sml
val rnn :
  {inputSize : int, hiddenSize : int, numLayers : int,
   nonlinearity : rnn_nonlinearity, bias : bool, bidirectional : bool,
   dropout : real, batchFirst : bool}
  -> ('a, unit) NnLayer.module
```

`rnn cfg` builds a multi-layer (bi-)RNN `('a, unit) NnLayer.module`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid dimensions or dropout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rnn.inputsize"></a>`inputSize` | `int` |  |
| <a name="fld-rnn.hiddensize"></a>`hiddenSize` | `int` |  |
| <a name="fld-rnn.numlayers"></a>`numLayers` | `int` |  |
| <a name="fld-rnn.nonlinearity"></a>`nonlinearity` | `rnn_nonlinearity` |  |
| <a name="fld-rnn.bias"></a>`bias` | `bool` |  |
| <a name="fld-rnn.bidirectional"></a>`bidirectional` | `bool` |  |
| <a name="fld-rnn.dropout"></a>`dropout` | `real` |  |
| <a name="fld-rnn.batchfirst"></a>`batchFirst` | `bool` |  |

### <a name="val-lstmforward"></a>`lstmForward`

```sml
val lstmForward :
  {inputSize : int, hiddenSize : int, numLayers : int,
   bias : bool, bidirectional : bool, dropout : real, batchFirst : bool}
  -> {params : 'a ParamTree.var_tree,
      hx : ('a Autograd.var * 'a Autograd.var) option,
      ctx : NnContext.t,
      input : 'a Autograd.var}
  -> 'a Autograd.var * ('a Autograd.var * 'a Autograd.var) * NnContext.t
```

`lstmForward cfg args` evaluates a multi-layer (bi-)LSTM returning `(out, (hn, cn), ctx')`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `MissingParameter`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lstmforward.inputsize"></a>`inputSize` | `int` |  |
| <a name="fld-lstmforward.hiddensize"></a>`hiddenSize` | `int` |  |
| <a name="fld-lstmforward.numlayers"></a>`numLayers` | `int` |  |
| <a name="fld-lstmforward.bias"></a>`bias` | `bool` |  |
| <a name="fld-lstmforward.bidirectional"></a>`bidirectional` | `bool` |  |
| <a name="fld-lstmforward.dropout"></a>`dropout` | `real` |  |
| <a name="fld-lstmforward.batchfirst"></a>`batchFirst` | `bool` |  |

### <a name="val-lstm"></a>`lstm`

```sml
val lstm :
  {inputSize : int, hiddenSize : int, numLayers : int,
   bias : bool, bidirectional : bool, dropout : real, batchFirst : bool}
  -> ('a, unit) NnLayer.module
```

`lstm cfg` builds a multi-layer (bi-)LSTM `('a, unit) NnLayer.module`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid dimensions or dropout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lstm.inputsize"></a>`inputSize` | `int` |  |
| <a name="fld-lstm.hiddensize"></a>`hiddenSize` | `int` |  |
| <a name="fld-lstm.numlayers"></a>`numLayers` | `int` |  |
| <a name="fld-lstm.bias"></a>`bias` | `bool` |  |
| <a name="fld-lstm.bidirectional"></a>`bidirectional` | `bool` |  |
| <a name="fld-lstm.dropout"></a>`dropout` | `real` |  |
| <a name="fld-lstm.batchfirst"></a>`batchFirst` | `bool` |  |

### <a name="val-gruforward"></a>`gruForward`

```sml
val gruForward :
  {inputSize : int, hiddenSize : int, numLayers : int,
   bias : bool, bidirectional : bool, dropout : real, batchFirst : bool}
  -> {params : 'a ParamTree.var_tree,
      hx : 'a Autograd.var option,
      ctx : NnContext.t,
      input : 'a Autograd.var}
  -> 'a Autograd.var * 'a Autograd.var * NnContext.t
```

`gruForward cfg args` evaluates a multi-layer (bi-)GRU returning `(out, hn, ctx')`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `MissingParameter`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gruforward.inputsize"></a>`inputSize` | `int` |  |
| <a name="fld-gruforward.hiddensize"></a>`hiddenSize` | `int` |  |
| <a name="fld-gruforward.numlayers"></a>`numLayers` | `int` |  |
| <a name="fld-gruforward.bias"></a>`bias` | `bool` |  |
| <a name="fld-gruforward.bidirectional"></a>`bidirectional` | `bool` |  |
| <a name="fld-gruforward.dropout"></a>`dropout` | `real` |  |
| <a name="fld-gruforward.batchfirst"></a>`batchFirst` | `bool` |  |

### <a name="val-gru"></a>`gru`

```sml
val gru :
  {inputSize : int, hiddenSize : int, numLayers : int,
   bias : bool, bidirectional : bool, dropout : real, batchFirst : bool}
  -> ('a, unit) NnLayer.module
```

`gru cfg` builds a multi-layer (bi-)GRU `('a, unit) NnLayer.module`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid dimensions or dropout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gru.inputsize"></a>`inputSize` | `int` |  |
| <a name="fld-gru.hiddensize"></a>`hiddenSize` | `int` |  |
| <a name="fld-gru.numlayers"></a>`numLayers` | `int` |  |
| <a name="fld-gru.bias"></a>`bias` | `bool` |  |
| <a name="fld-gru.bidirectional"></a>`bidirectional` | `bool` |  |
| <a name="fld-gru.dropout"></a>`dropout` | `real` |  |
| <a name="fld-gru.batchfirst"></a>`batchFirst` | `bool` |  |

---

<sub>Generated by runedoc from lib/nn/nn\_rnn\_sig.sml; do not edit.</sub>
