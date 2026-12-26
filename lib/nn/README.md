# Neural Networks

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML deep learning foundations: structured diagnostics, resource
bounds, accelerator hooks, hierarchical parameter trees, initializers, and contexts.

Provides `NnError` for structured neural-network error codes; `NnLimits` for
pre-allocation resource bounds across ONNX, GGUF, and tokenizers; `NnBackend`
for pluggable accelerator hooks (`conv2dForward`, `sdpaForward`, `qgemv`,
`qgemm`, `onnxEvalNode`); `NnOps` for pure tensor forward kernels (`relu`,
`gelu`, `silu`, `sigmoid`, `softmax`, `linear`, `embedding`, `conv1d`, `conv2d`,
`layerNorm`, `rmsNorm`, `groupNorm`, `rotaryEmbedding`, `sinusoidalPosEmb`,
`scaledDotProductAttention`); `ParamTree` for Equinox/PyTorch-style dot-separated
parameter maps, `Autograd` differentiation, and `.npy` directory checkpoints;
`NnInit` for deterministic Xavier, Kaiming, orthogonal QR, Dirac, and sparse
initializers; and `NnContext` for `Train`/`Eval` modes, splittable PRNG state,
and AMP `GradScaler` dynamics.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
