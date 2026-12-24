# signature NN_BACKEND

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_BACKEND**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_backend\_sig.sml](../../../../lib/nn/nn_backend_sig.sml) |

## Synopsis

```sml
signature NN_BACKEND
structure NnBackend :> NN_BACKEND
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnBackend`](../str/NnBackend.md) | Pluggable accelerator hook registry for `lib/nn`, `lib/nn/onnx`, and `lib/nn/llm`. | [lib/nn/nn\_backend.sml](../../../../lib/nn/nn_backend.sml) |

Pluggable accelerator hook registry for convolutions, Flash attention,
quantized GEMV/GEMM, and ONNX operator dispatch.

External equivalents: Blas.backend / Lapack.backend in `lib/tensor`,
PyTorch custom C++/CUDA dispatch backends.

## Interface

<pre>
signature NN_BACKEND =
sig
  type <a href="#type-backend">backend</a> = {
    <a href="#fld-backend.name">name</a> : string,
    <a href="#fld-backend.conv2dforward">conv2dForward</a> :
      ({input : DynTensor.t,
        weight : DynTensor.t,
        bias : DynTensor.t option,
        stride : int * int,
        padding : int * int,
        dilation : int * int,
        groups : int} -&gt; DynTensor.t option),
    <a href="#fld-backend.sdpaforward">sdpaForward</a> :
      ({q : DynTensor.t,
        k : DynTensor.t,
        v : DynTensor.t,
        mask : DynTensor.t option,
        scale : real,
        causal : bool} -&gt; (DynTensor.t * DynTensor.t) option),
    <a href="#fld-backend.qgemv">qgemv</a> :
      ({qtype : string,
        rows : int,
        cols : int,
        qweights : Word8Vector.vector,
        x : Tensor.f32} -&gt; Tensor.f32 option),
    <a href="#fld-backend.qgemm">qgemm</a> :
      ({qtype : string,
        rows : int,
        cols : int,
        qweights : Word8Vector.vector,
        x : Tensor.f32} -&gt; Tensor.f32 option),
    <a href="#fld-backend.onnxevalnode">onnxEvalNode</a> :
      ({opType : string,
        domain : string,
        attrs : (string * string) list,
        inputs : DynTensor.t list} -&gt; DynTensor.t list option)
  }
  val <a href="#val-purebackend">pureBackend</a> : backend
  val <a href="#val-currentbackend">currentBackend</a> : unit -&gt; backend
  val <a href="#val-registerbackend">registerBackend</a> : backend -&gt; unit
  val <a href="#val-withbackend">withBackend</a> : backend -&gt; (unit -&gt; 'a) -&gt; 'a
end
</pre>

### <a name="type-backend"></a>`backend`

```sml
type backend = {
  name : string,
  conv2dForward :
    ({input : DynTensor.t,
      weight : DynTensor.t,
      bias : DynTensor.t option,
      stride : int * int,
      padding : int * int,
      dilation : int * int,
      groups : int} -> DynTensor.t option),
  sdpaForward :
    ({q : DynTensor.t,
      k : DynTensor.t,
      v : DynTensor.t,
      mask : DynTensor.t option,
      scale : real,
      causal : bool} -> (DynTensor.t * DynTensor.t) option),
  qgemv :
    ({qtype : string,
      rows : int,
      cols : int,
      qweights : Word8Vector.vector,
      x : Tensor.f32} -> Tensor.f32 option),
  qgemm :
    ({qtype : string,
      rows : int,
      cols : int,
      qweights : Word8Vector.vector,
      x : Tensor.f32} -> Tensor.f32 option),
  onnxEvalNode :
    ({opType : string,
      domain : string,
      attrs : (string * string) list,
      inputs : DynTensor.t list} -> DynTensor.t list option)
}
```

Pluggable accelerator hook record; hooks returning `NONE` fall back to pure SML.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-backend.name"></a>`name` | `string` |  |
| <a name="fld-backend.conv2dforward"></a>`conv2dForward` | `{input : DynTensor.t, weight : DynTensor.t, bias : DynTensor.t option, stride : int * int, padding : int * int, dilation : int * int, groups : int} -> DynTensor.t option` |  |
| <a name="fld-backend.sdpaforward"></a>`sdpaForward` | `{q : DynTensor.t, k : DynTensor.t, v : DynTensor.t, mask : DynTensor.t option, scale : real, causal : bool} -> (DynTensor.t * DynTensor.t) option` |  |
| <a name="fld-backend.qgemv"></a>`qgemv` | `{qtype : string, rows : int, cols : int, qweights : Word8Vector.vector, x : Tensor.f32} -> Tensor.f32 option` |  |
| <a name="fld-backend.qgemm"></a>`qgemm` | `{qtype : string, rows : int, cols : int, qweights : Word8Vector.vector, x : Tensor.f32} -> Tensor.f32 option` |  |
| <a name="fld-backend.onnxevalnode"></a>`onnxEvalNode` | `{opType : string, domain : string, attrs : (string * string) list, inputs : DynTensor.t list} -> DynTensor.t list option` |  |

### <a name="val-purebackend"></a>`pureBackend`

```sml
val pureBackend : backend
```

Built-in pure-SML backend whose hooks decline (`NONE`) in favor of SML kernels.

### <a name="val-currentbackend"></a>`currentBackend`

```sml
val currentBackend : unit -> backend
```

`currentBackend ()` returns the currently active neural-network backend.

### <a name="val-registerbackend"></a>`registerBackend`

```sml
val registerBackend : backend -> unit
```

`registerBackend b` sets the global active neural-network backend to `b`.

### <a name="val-withbackend"></a>`withBackend`

```sml
val withBackend : backend -> (unit -> 'a) -> 'a
```

`withBackend b f` runs `f ()` with backend `b` and restores the prior backend on return or raise.

---

<sub>Generated by runedoc from lib/nn/nn\_backend\_sig.sml; do not edit.</sub>
