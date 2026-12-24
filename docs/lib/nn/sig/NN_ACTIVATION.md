# signature NN_ACTIVATION

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_ACTIVATION**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_activation\_sig.sml](../../../../lib/nn/nn_activation_sig.sml) |

## Synopsis

```sml
signature NN_ACTIVATION
structure NnActivation :> NN_ACTIVATION
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnActivation`](../str/NnActivation.md) | Differentiable neural-network activation functions and gated linear units (`SwiGLU`, `GeGLU`) over `'a Autograd.var`. | [lib/nn/nn\_activation.sml](../../../../lib/nn/nn_activation.sml) |

Differentiable neural-network activation functions and gated linear units
(`SwiGLU`, `GeGLU`) over `'a Autograd.var`.

External equivalents: PyTorch torch.nn.functional activations, JAX jax.nn,
Flax linen activation functions.

## Contents

[Standard &amp; Smooth Activations](#standard--smooth-activations) &middot;
[Module Helpers](#module-helpers)

## Interface

<pre>
signature NN_ACTIVATION =
sig
  val <a href="#val-relu">relu</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-relu6">relu6</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-leakyrelu">leakyRelu</a> : {<a href="#fld-leakyrelu.negativeslope">negativeSlope</a> : real} -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-prelu">prelu</a> : {<a href="#fld-prelu.weight">weight</a> : 'a Autograd.var, <a href="#fld-prelu.input">input</a> : 'a Autograd.var} -&gt; 'a Autograd.var
  val <a href="#val-elu">elu</a> : {<a href="#fld-elu.alpha">alpha</a> : real} -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-selu">selu</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-geluexact">geluExact</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-gelutanh">geluTanh</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-gelu">gelu</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-silu">silu</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-swiglu">swiglu</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-geglu">geglu</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-sigmoid">sigmoid</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-hardsigmoid">hardsigmoid</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-hardswish">hardswish</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-tanh">tanh</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-softplus">softplus</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-softpluswith">softplusWith</a> : {<a href="#fld-softpluswith.beta">beta</a> : real, <a href="#fld-softpluswith.threshold">threshold</a> : real} -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-mish">mish</a> : 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-softmax">softmax</a> : {<a href="#fld-softmax.axis">axis</a> : int} -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-logsoftmax">logSoftmax</a> : {<a href="#fld-logsoftmax.axis">axis</a> : int} -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-stateless">stateless</a> :
    ('a Autograd.var -&gt; 'a Autograd.var)
    -&gt; {<a href="#fld-stateless.init">init</a> : 'a TensorDtype.dtype -&gt; Random.gen -&gt; 'a ParamTree.t * unit * Random.gen,
        <a href="#fld-stateless.apply">apply</a> : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var
                -&gt; 'a Autograd.var * unit * NnContext.t}
  val <a href="#val-prelumodule">preluModule</a> :
    {<a href="#fld-prelumodule.numparameters">numParameters</a> : int, <a href="#fld-prelumodule.init">init</a> : real}
    -&gt; {init : 'a TensorDtype.dtype -&gt; Random.gen -&gt; 'a ParamTree.t * unit * Random.gen,
        apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var
                -&gt; 'a Autograd.var * unit * NnContext.t}
end
</pre>

## Standard &amp; Smooth Activations

### <a name="val-relu"></a>`relu`

```sml
val relu : 'a Autograd.var -> 'a Autograd.var
```

`relu x` applies the rectified linear unit `max(0, x)`.

### <a name="val-relu6"></a>`relu6`

```sml
val relu6 : 'a Autograd.var -> 'a Autograd.var
```

`relu6 x` clamps activations to `[0, 6]`.

### <a name="val-leakyrelu"></a>`leakyRelu`

```sml
val leakyRelu : {negativeSlope : real} -> 'a Autograd.var -> 'a Autograd.var
```

`leakyRelu {negativeSlope} x` returns `x` if `x > 0` else `negativeSlope * x`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `negativeSlope` is non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-leakyrelu.negativeslope"></a>`negativeSlope` | `real` |  |

### <a name="val-prelu"></a>`prelu`

```sml
val prelu : {weight : 'a Autograd.var, input : 'a Autograd.var} -> 'a Autograd.var
```

`prelu {weight, input}` computes `max(0, x) + weight * min(0, x)` with broadcasting.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` if `weight` cannot broadcast to `input`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prelu.weight"></a>`weight` | `'a Autograd.var` |  |
| <a name="fld-prelu.input"></a>`input` | `'a Autograd.var` |  |

### <a name="val-elu"></a>`elu`

```sml
val elu : {alpha : real} -> 'a Autograd.var -> 'a Autograd.var
```

`elu {alpha} x` returns `x` if `x > 0` else `alpha * (exp x - 1)`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `alpha` is non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-elu.alpha"></a>`alpha` | `real` |  |

### <a name="val-selu"></a>`selu`

```sml
val selu : 'a Autograd.var -> 'a Autograd.var
```

`selu x` applies the self-normalizing exponential linear unit.

### <a name="val-geluexact"></a>`geluExact`

```sml
val geluExact : 'a Autograd.var -> 'a Autograd.var
```

`geluExact x` evaluates exact GELU `x * 0.5 * (1 + erf(x / sqrt 2))`.

### <a name="val-gelutanh"></a>`geluTanh`

```sml
val geluTanh : 'a Autograd.var -> 'a Autograd.var
```

`geluTanh x` evaluates Hendrycks &amp; Gimpel tanh-approximated GELU.

### <a name="val-gelu"></a>`gelu`

```sml
val gelu : 'a Autograd.var -> 'a Autograd.var
```

`gelu x` evaluates the default exact Gaussian Error Linear Unit ([`geluExact`](#val-geluexact)).

### <a name="val-silu"></a>`silu`

```sml
val silu : 'a Autograd.var -> 'a Autograd.var
```

`silu x` evaluates Swish / Sigmoid Linear Unit `x * sigmoid(x)`.

### <a name="val-swiglu"></a>`swiglu`

```sml
val swiglu : 'a Autograd.var -> 'a Autograd.var
```

`swiglu x` splits the last axis of `x` in two and returns `silu(x1) * x2`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` if rank \< 1 or last axis is not even.

### <a name="val-geglu"></a>`geglu`

```sml
val geglu : 'a Autograd.var -> 'a Autograd.var
```

`geglu x` splits the last axis of `x` in two and returns `gelu(x1) * x2`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` if rank \< 1 or last axis is not even.

### <a name="val-sigmoid"></a>`sigmoid`

```sml
val sigmoid : 'a Autograd.var -> 'a Autograd.var
```

`sigmoid x` evaluates the logistic sigmoid `1 / (1 + exp(-x))`.

### <a name="val-hardsigmoid"></a>`hardsigmoid`

```sml
val hardsigmoid : 'a Autograd.var -> 'a Autograd.var
```

`hardsigmoid x` evaluates piecewise-linear `clamp(x / 6 + 0.5, 0, 1)`.

### <a name="val-hardswish"></a>`hardswish`

```sml
val hardswish : 'a Autograd.var -> 'a Autograd.var
```

`hardswish x` evaluates `x * hardsigmoid(x)`.

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : 'a Autograd.var -> 'a Autograd.var
```

`tanh x` evaluates the hyperbolic tangent of `x`.

### <a name="val-softplus"></a>`softplus`

```sml
val softplus : 'a Autograd.var -> 'a Autograd.var
```

`softplus x` evaluates `ln(1 + exp(x))` without overflow or cancellation.

### <a name="val-softpluswith"></a>`softplusWith`

```sml
val softplusWith : {beta : real, threshold : real} -> 'a Autograd.var -> 'a Autograd.var
```

`softplusWith {beta, threshold} x` evaluates `(1 / beta) * ln(1 + exp(beta * x))` safely.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `beta <= 0` or parameters are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-softpluswith.beta"></a>`beta` | `real` |  |
| <a name="fld-softpluswith.threshold"></a>`threshold` | `real` |  |

### <a name="val-mish"></a>`mish`

```sml
val mish : 'a Autograd.var -> 'a Autograd.var
```

`mish x` evaluates `x * tanh(softplus(x))`.

### <a name="val-softmax"></a>`softmax`

```sml
val softmax : {axis : int} -> 'a Autograd.var -> 'a Autograd.var
```

`softmax {axis} x` computes normalized probabilities along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-softmax.axis"></a>`axis` | `int` |  |

### <a name="val-logsoftmax"></a>`logSoftmax`

```sml
val logSoftmax : {axis : int} -> 'a Autograd.var -> 'a Autograd.var
```

`logSoftmax {axis} x` computes `x - logsumexp(x)` along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logsoftmax.axis"></a>`axis` | `int` |  |

## Module Helpers

### <a name="val-stateless"></a>`stateless`

```sml
val stateless :
  ('a Autograd.var -> 'a Autograd.var)
  -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen,
      apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var
              -> 'a Autograd.var * unit * NnContext.t}
```

`stateless f` wraps functional activation `f` as a stateless module record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stateless.init"></a>`init` | `'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen` |  |
| <a name="fld-stateless.apply"></a>`apply` | `'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var -> 'a Autograd.var * unit * NnContext.t` |  |

### <a name="val-prelumodule"></a>`preluModule`

```sml
val preluModule :
  {numParameters : int, init : real}
  -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen,
      apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var
              -> 'a Autograd.var * unit * NnContext.t}
```

`preluModule {numParameters, init}` builds a learnable PReLU module record.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `numParameters <= 0` or `init` is non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prelumodule.numparameters"></a>`numParameters` | `int` |  |
| <a name="fld-prelumodule.init"></a>`init` | `real` |  |

---

<sub>Generated by runedoc from lib/nn/nn\_activation\_sig.sml; do not edit.</sub>
