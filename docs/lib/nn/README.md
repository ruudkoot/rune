# Neural Networks

Pure Standard ML deep learning foundations: structured diagnostics, resource
bounds, accelerator hooks, hierarchical parameter trees, initializers, and contexts.

Provides [`NnError`](str/NnError.md) for structured neural-network error codes; [`NnLimits`](str/NnLimits.md) for
pre-allocation resource bounds across ONNX, GGUF, and tokenizers; [`NnBackend`](str/NnBackend.md)
for pluggable accelerator hooks (`conv2dForward`, `sdpaForward`, `qgemv`,
`qgemm`, `onnxEvalNode`); [`NnOps`](str/NnOps.md) for pure tensor forward kernels (`relu`,
`gelu`, `silu`, `sigmoid`, `softmax`, `linear`, `embedding`, `conv1d`, `conv2d`,
`layerNorm`, `rmsNorm`, `groupNorm`, `rotaryEmbedding`, `sinusoidalPosEmb`,
`scaledDotProductAttention`); [`ParamTree`](str/ParamTree.md) for Equinox/PyTorch-style dot-separated
parameter maps, `Autograd` differentiation, and `.npy` directory checkpoints;
[`NnInit`](str/NnInit.md) for deterministic Xavier, Kaiming, orthogonal QR, Dirac, and sparse
initializers; and [`NnContext`](str/NnContext.md) for `Train`/`Eval` modes, splittable PRNG state,
and AMP `GradScaler` dynamics.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Machine learning, NLP, and vision

| Signature |  |
| --- | --- |
| [`NN_ACTIVATION`](sig/NN_ACTIVATION.md) | Differentiable neural-network activation functions and gated linear units (`SwiGLU`, `GeGLU`) over `'a Autograd.var`. |
| [`NN_ATTENTION`](sig/NN_ATTENTION.md) | Scaled dot-product attention (Flash-style tiled online softmax + analytic tiled backward), multi-head / grouped-query attention with KV-cache, RoPE (standard/PI/NTK/YaRN/Llama3), ALiBi, and positional encodings. |
| [`NN_BACKEND`](sig/NN_BACKEND.md) | Pluggable accelerator hook registry for convolutions, Flash attention, quantized GEMV/GEMM, and ONNX operator dispatch. |
| [`NN_CONTEXT`](sig/NN_CONTEXT.md) | Pure functional training/evaluation execution context carrying mode, splittable PRNG state, AMP dtype policy, and dynamic `GradScaler`. |
| [`NN_CONV`](sig/NN_CONV.md) | 1-D/2-D/3-D convolutions, transposed convolutions, pooling layers, and 2-D spatial upsampling with fused `im2col`/`Blas.gemm` forward and `col2im` adjoints. |
| [`NN_DATA`](sig/NN_DATA.md) | Immutable dataset abstractions (`Dataset`) and deterministic batched iteration (`DataLoader`) using `Random.gen`. |
| [`NN_ERROR`](sig/NN_ERROR.md) | Structured error codes, exception payload, and diagnostic helpers for `lib/nn`. |
| [`NN_INIT`](sig/NN_INIT.md) | Deterministic neural-network parameter initializers parameterized by `'a TensorDtype.dtype` and splittable `Random.gen`. |
| [`NN_LAYER`](sig/NN_LAYER.md) | Core composable neural-network module abstraction (`('a, 's) module`), dense/embedding/dropout/flatten layers, structural combinators, activation checkpointing, and parameter summaries. |
| [`NN_LIMITS`](sig/NN_LIMITS.md) | Pre-allocation resource limits and tensor size validation for `lib/nn` and downstream ONNX, GGUF, tokenizer, and LLM runtimes. |
| [`NN_LORA`](sig/NN_LORA.md) | Parameter-efficient fine-tuning via Low-Rank Adaptation (`LoRA`): `loraLinear`, adapter freezing/extraction, and lossless weight merge/unmerge. |
| [`NN_LOSS`](sig/NN_LOSS.md) | Numerically stable neural-network loss functions (`MSE`, `L1`, `SmoothL1`, `Huber`, `BCE`, `BCEWithLogits`, `NLL`, `CrossEntropy`, `KLDiv`, `CosineEmbedding`, `TripletMargin`, `Focal`, and log-space `CTC`). |
| [`NN_NORM`](sig/NN_NORM.md) | Differentiable normalization layers (`BatchNorm1d`/`2d`, `LayerNorm`, `RMSNorm`, `GroupNorm`, `InstanceNorm`) with fused analytic VJPs. |
| [`NN_OPS`](sig/NN_OPS.md) | Pure tensor-level neural network forward kernels dispatched through [`NnBackend`](str/NnBackend.md), shared by [`NnLayer`](str/NnLayer.md), `OnnxRuntime`, `LlmRuntime`, and `SpeechWhisper`. |
| [`NN_OPTIM`](sig/NN_OPTIM.md) | Pure-functional Optax-composable gradient transforms, optimizers (`SGD`, `Adam`, `AdamW`, `RMSprop`, `Adagrad`, `Adadelta`, `Lion`, `Muon`, `L-BFGS`), gradient accumulation, and `ModelEma`. |
| [`NN_QUANT`](sig/NN_QUANT.md) | Post-training quantization (`PTQ` with MinMax, Percentile, and Entropy/KL calibration) and Quantization-Aware Training (`QAT` Straight-Through Estimator). |
| [`NN_REPL`](sig/NN_REPL.md) | REPL display formatters and automatic `Compiler.addPrettyPrinter` hooks for [`NnError.info`](sig/NN_ERROR.md#type-info), `'a ParamTree.t`, [`NnContext.t`](sig/NN_CONTEXT.md#type-t), and [`NnQuant.qparams`](sig/NN_QUANT.md#type-qparams). |
| [`NN_RNN`](sig/NN_RNN.md) | Differentiable recurrent neural-network cells (`rnnCell`, `lstmCell`, `gruCell`) and multi-layer bidirectional sequence layers (`rnn`, `lstm`, `gru`). |
| [`NN_SCHED`](sig/NN_SCHED.md) | Pure-functional learning-rate schedules (`int -> real`) and stateful `ReduceLROnPlateau` adaptive scheduler. |
| [`NN_TRAIN`](sig/NN_TRAIN.md) | High-level pure-functional training steps, AMP mixed-precision step driver, evaluation loops, and epoch trainer with early stopping, EMA, and checkpoints. |
| [`NN_TRANSFORMER`](sig/NN_TRANSFORMER.md) | Transformer encoder/decoder layers and multi-layer stacks with Pre/Post-Norm, LayerNorm/RMSNorm, GQA/MQA, RoPE/ALiBi, SwiGLU/GeGLU FFN, and KV-cache. |
| [`PARAM_TREE`](sig/PARAM_TREE.md) | Immutable hierarchical parameter trees (`'a t`) and traced variable trees (`'a var_tree`) with dot-separated PyTorch/Safetensors keys, `Autograd` differentiation, and `.npy` directory checkpointing. |

---

<sub>Generated by runedoc; do not edit.</sub>
