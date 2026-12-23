# Roadmap: Pure Standard ML Automatic Differentiation (`lib/autograd`), Deep Learning (`lib/nn`), ONNX (`lib/nn/onnx`), and Quantized GGUF & LLM Inference (`lib/nn/llm`)

**Status:** Proposed (`M0`–`M19`; all ten architectural decisions `D1`–`D10` resolved with the owner via `/grill-me`, fulfilling both `CAP-A052` (`lib/autograd`) and `CAP-A056` (`lib/nn`) of `docs/plans/lib/missing1.md` and extending Rune's mathematical & scientific library stack under `docs/plans/math/math.md`).

Building directly on Rune's existing pure-SML '97 foundations — unboxed strided tensors, `Float16`/`BFloat16`, `Blas` (with pluggable `BLAS_BACKEND` hooks), `Einsum`, `Lapack`, and `.npy` in **`lib/tensor`**; HuggingFace `.safetensors` and `.npz` in **`lib/tensor/io`**; special functions (`Special.erf`, `lgamma`, `digamma`), distributions, and `Optimize.lbfgs` in **`lib/math`**; LEB128 and IEEE-754 codecs in **`lib/binary`**; bounded random-access streaming I/O (`ByteSource`/`ByteSink`) in **`lib/io`**; deterministic splittable SplitMix64 PRNG in **`lib/random`**; Unicode normalization & category tables in **`lib/unicode`**; strict JSON in **`lib/json`**; and Wadler–Lindig layout in **`lib/pretty`** — while keeping `runtime/`, `src/isa/`, `lib/basis`, `lib/ffi/*`, `lib/math`, `lib/finance`, and `tests/runner/libhosts.sml` completely untouched — this roadmap specifies **four strictly acyclic, `RuneOnly`, 100% pure-SML '97 libraries** plus **one minimal Layer-1 enhancement in `lib/tensor`**:

1. **Minimal Layer-1 Enhancement in `lib/tensor` (`M1`):**
   - Add `F16`/`BF16` mixed-precision accumulation support to `Blas.gemm` / `Blas.bmm` / `Blas.matmul` (widening micro-panels cleanly to `F32`/`F64` and rounding back via RNE so all ML libraries share half-precision GEMM cleanly).
   - Add 1-D (`im2col1d`/`col2im1d`) and 3-D (`im2col3d`/`col2im3d`) sliding-window patch extraction/folding alongside existing 2-D `Tensor.im2col`/`col2im`, with exact adjoint tests.
2. **Standalone Automatic Differentiation Engine (`lib/autograd`, `CAP-A052`, `Area: Mathematics, time, and finance`):**
   - Zero dependency on neural network layers, ONNX, JSON, or `lib/tensor/io` (`requires collections random pretty math tensor end`), directly reusable by future `lib/finance` AAD Greeks, `lib/stats` HMC/NUTS samplers, scientific ODE sensitivities, and `lib/nn`.
   - **Forward-Mode Duals (`Dual`, `TensorDual`):** Scalar & vector dual / hyper-dual numbers, exact directional derivatives (`jvp`), and forward-mode Jacobians (`jacfwd`).
   - **Define-by-Run Dynamic Reverse-Mode Tape (`Tape`, `Var`, `Grad`):** Witness-typed float precision (`'a Var.t` mirroring `'a Tensor.t`, with native unboxed `F64` fast-path default, native `F32`, and `F16`/`BF16` mixed-precision casts), broadcasting & view/slice/permute/einsum/gather/scatter/conv/softmax adjoints, `noGrad` / `stopGradient`, `customVjp` / `customJvp`, **higher-order differentiation** (forward-over-reverse `hvp`/`hessian` + tape-recordable reverse-over-reverse `createGraph` for WGAN-GP gradient penalties and PINNs), **activation checkpointing** (`checkpoint` with deterministic PRNG replay), **differentiable LAPACK primitives** (`GradLapack`: `solve`, `inv`, `slogdet`, `cholesky`, `solveTriangular`, `eigh`, `svd`), built-in central-difference `gradCheck`/`gradgradCheck`, and `AutogradRepl`.
3. **Pure-Functional Deep Learning & Training Library (`lib/nn`, `CAP-A056` Core, `Area: Machine learning and AI`):**
   - Lightweight core (`requires binary collections unicode random pretty io math tensor autograd end`) with zero dependency on `json`, `zip`, `image`, `audio`, `relation`, or `realinf`.
   - **Equinox/JAX/Optax-Style Pure Functional `ParamTree` Architecture (`D5`):** Immutable layer values, explicit hierarchical `ParamTree.t` / `StateDict` (dot-separated keys matching PyTorch and `.safetensors` 1-to-1), explicit `TrainCtx.t` (`Train | Eval`, deterministic splittable `Random.gen` threading, mixed-precision/AMP policy with dynamic loss scaling), explicit functional mutable-state threading `(output, state')` for BatchNorm running statistics and KV-caches, functional `Autograd.valueAndGrad` over `ParamTree`, Optax-style composable gradient transforms, plus ergonomic `Sequential`/`Residual`/`Parallel`/`Model`/`Trainer` combinators.
   - **Comprehensive Modern DL Suite (`D6`):** `Linear`, `Bilinear`, `Embedding`, `Conv1d`/`Conv2d`/`Conv3d` + `ConvTranspose1d`/`2d` (groups, depthwise-separable, dilation, padding), `MaxPool`/`AvgPool`/`AdaptiveAvgPool`, `Upsample`, `BatchNorm1d`/`2d`, `LayerNorm`, `RMSNorm`, `GroupNorm`, `InstanceNorm`, `Dropout`/`Dropout2d`, full `Activations` (`ReLU`/`ReLU6`/`LeakyReLU`/`PReLU`/`ELU`/`SELU`/`GELU` exact & tanh/`SiLU`/`SwiGLU`/`GeGLU`/`Sigmoid`/`Hardsigmoid`/`Hardswish`/`Tanh`/`Softplus`/`Mish`/`Softmax`/`LogSoftmax`), `RNN`/`LSTM`/`GRU` (multi-layer & bidirectional), `ScaledDotProductAttention` (memory-efficient tiled/Flash-style online softmax + analytic backward), `MultiHeadAttention` (GQA/MQA + KV-cache), `RoPE` (standard, NeoX split-half, NTK, YaRN, Llama 3 scaling), `ALiBi`, sinusoidal & learned positional encodings, `TransformerEncoder`/`TransformerDecoder`, **LoRA/PEFT** (`LoRALinear` with merge/unmerge), full losses (`MSE`, `L1`, `SmoothL1`/`Huber`, `BCE`, `BCEWithLogits`, `NLLLoss`, `CrossEntropy` with label smoothing/`ignoreIndex`/class weights, `KLDiv`, `CosineEmbedding`, `TripletMargin`, `FocalLoss`, and log-space forward-backward **`CTC`**), Optax-composable optimizers (`SGD`, `Adam`, `AdamW`, `RMSprop`, `Adagrad`, `Adadelta`, `Lion`, **`Muon`** Newton–Schulz orthogonalized momentum, `LBFGS`, `chain`, `clipByGlobalNorm`, `clipByValue`, gradient accumulation, `ModelEma`), LR schedulers (`Constant`, `LinearWarmup`, `StepLR`, `MultiStepLR`, `ExponentialLR`, `CosineAnnealingLR`, `CosineWarmup`, `OneCycleLR`, `ReduceLROnPlateau`), `Dataset`/`DataLoader`, native `.npy` checkpointing, post-training quantization (`PTQ`) & straight-through estimator quantization-aware training (`QAT`), pluggable `NN_BACKEND` accelerator hooks (`D1`), and `NnRepl`.
4. **Pure-SML ONNX Codec, Optimizer, Executor & Exporter (`lib/nn/onnx`, `Area: Machine learning and AI`):**
   - Lean dependency cone (`requires binary collections unicode io math tensor nn end`) using an internal pure-SML protobuf wire codec (`NnProtoWire` over `Leb128` + `BinaryFloat`, mirroring `lib/gis/io`'s `GisProtoWire`).
   - Bomb-bounded `.onnx` reader, streaming metadata inspector, and writer (IR v3–v10, opsets 11–21, external tensor data files).
   - Static shape/type inference, constant folding, algebraic fusion, and CSE/DCE graph passes (`OnnxOpt`).
   - Pure-SML inference runtime (`OnnxRuntime`) implementing ~90–100 standard ONNX operators covering MLPs, CNNs, RNNs/LSTMs/GRUs, Transformers, quantized INT8 operators (`QuantizeLinear`/`DequantizeLinear`/`MatMulInteger`/`QLinearMatMul`), and `If`/`Loop` control-flow subgraphs.
   - Rune-to-ONNX symbolic graph tracer and explicit graph builder (`OnnxExport`) exporting `lib/nn` models directly to standard `.onnx` files.
5. **Quantized GGUF v2/v3, Tokenizers & Multi-Family LLM Inference Runtime (`lib/nn/llm`, `Area: Machine learning and AI`):**
   - Isolates `json` and `lib/tensor/io` (`.safetensors`) out of `lib/nn` and `lib/nn/onnx` (`requires binary collections unicode random pretty io json tensor tensor/io nn end`).
   - **GGUF v2/v3 Codec (`Gguf`):** Streaming `ByteSource` header/KV/tensor-table inspection in $O(\text{header})$ memory, bomb-bounded tensor decoding and writing, alignment handling, and typed metadata queries.
   - **Full GGML / K-Quant / IQ / TQ Quantization & Fused MatMul (`GgufQuant`):** Bit-exact quantizers, dequantizers, and **fused quantized `vec_dot` / `qgemv` / `qgemm`** kernels (activating via `Q8_0`/`Q8_K` integer dot products without materializing full float weight matrices) for `F64`, `F32`, `F16`, `BF16`, legacy GGML quants (`Q4_0`, `Q4_1`, `Q5_0`, `Q5_1`, `Q8_0`, `Q8_1`), K-quants (`Q2_K`, `Q3_K`, `Q4_K`, `Q5_K`, `Q6_K`, `Q8_K`), non-linear lookup quants (`IQ4_NL`, `IQ4_XS`), and ternary BitNet quants (`TQ1_0`, `TQ2_0`), with pluggable `NN_BACKEND` accelerator hooks.
   - **Self-Contained Tokenizer (`NnTokenizer`):** Byte-level BPE (GPT-2/Llama 3/Qwen2), SentencePiece BPE and Unigram Viterbi (Llama 1/2/Mistral/Gemma), and WordPiece (BERT), loaded from either **GGUF `tokenizer.ggml.*` metadata** or **HuggingFace `tokenizer.json`**, behind a clean `NN_TOKENIZER` signature ready to share with future `lib/nlp` (`CAP-A057`).
   - **Multi-Family Autoregressive LLM Runtime (`LlmRuntime`) & `.safetensors` Checkpointing (`NnCheckpoint`):** Unified inference across **Llama 1/2/3**, **Mistral** (sliding-window attention), **Qwen2/2.5** (QKV bias), **Gemma / Gemma 2** (GeGLU, pre+post norms, logit soft-capping), **Phi-3**, **GPT-2 / GPT-NeoX**, and **MoE** (Mixtral / Qwen-MoE top-$k$ router), loading both **`.gguf`** and **HuggingFace `.safetensors` + `config.json`**, with FP32/FP16/Q8\_0 KV-cache, prefill + autoregressive decode, streaming token callbacks, full sampling pipeline (greedy, temperature, top-$k$, top-$p$ nucleus, min-$p$, typical-$p$, Mirostat v2, repetition/frequency/presence penalties, logit bias, grammar/JSON-schema mask callback, deterministic `Random.gen`), and `.safetensors` + JSON training checkpoints.
- **Explicit Non-Goals (with Clean Future Handoffs):**
  - Native C/C++/GPU FFI bindings (`libtorch`, `libonnxruntime`, `libggml`/`libllama`, `cuBLAS`/`cuDNN`/`FlashAttention-CUDA`/`Vulkan`/`ROCm`) belong to a dedicated follow-up FFI accelerator roadmap plugging directly into `Blas.registerBackend` and `NnBackend.registerBackend` (`D1`) with zero public API churn.
  - VM/JIT SIMD primitives, native unboxed `Real32Array`, and multi-threaded parallel work-stealing belong to Rune's VM/JIT and concurrent-runtime roadmaps (`D1`).
  - General `.proto` IDL compilation (`lib/protobuf`, `CAP-A031`), broader NLP/ASR/TTS (`lib/nlp`, `CAP-A057`), classical ML (`lib/ml`, `CAP-A055`), statistical MCMC (`lib/stats`, `CAP-A051`), and finance AAD Greeks integration (`lib/finance`) remain separate libraries cleanly decoupled from this roadmap.
  - Compilation on non-Rune SML '97 host compilers (`MLton`, `Poly/ML`, `SML/NJ`, `MLKit`) is outside scope (all four libraries and `examples/nn/*` are `RuneOnly` per the 2026-12-20 policy in `AGENTS.md`).

---

## Critical Review of `missing1.md` (`CAP-A052` & `CAP-A056`) & Ecosystem Alignment

Evaluating `CAP-A052` (`lib/autograd`) and `CAP-A056` (`lib/nn`) in `docs/plans/lib/missing1.md` against the current Rune repository surfaced six concrete architectural tensions that this roadmap resolves cleanly:

1. **Pure SML '97 with Pluggable Accelerator Hooks over Hybrid C++ FFI (`D1`):** `missing1.md` proposed a hybrid model binding `libtorch`, `libonnx`, `libggml`, and `libllama` via `lib/ffi/runtime`. However, `libtorch` and `libllama` expose large C++ ABI surfaces, are not installed on the target Linux/Windows hosts, and every recent Rune scientific/data library (`lib/tensor`, `lib/gis`, `lib/bio`, `lib/chem`, `lib/astro`) has proven the value of a 100% pure-SML reference implementation with clean pluggable backend hook records. Delivering pure-SML kernels over `lib/tensor` (`Blas.registerBackend`) plus `NnBackend.registerBackend` (for fused Conv, Flash SDPA, quantized `qgemv`/`qgemm`, and ONNX ops) gives deterministic, portable, zero-FFI execution today while keeping the door wide open for native CPU/GPU/ORT/ggml accelerators later.
2. **Co-Delivering Standalone `lib/autograd` (`CAP-A052`) Underneath `lib/nn` (`D2`, `D3`):** `missing1.md` listed `lib/autograd` as a prerequisite of `lib/nn` as well as `lib/finance` (AAD Greeks) and `lib/stats` (HMC/NUTS), yet `lib/autograd` does not exist yet in `lib/`. Building `lib/autograd` as its own strictly acyclic lower library (`requires collections random pretty math tensor end`) satisfies both `CAP-A052` and `CAP-A056` cleanly with zero duplication and without forcing numerical/finance/stats users to pull in neural network layers, ONNX, or LLM runtimes.
3. **Resolving the Missing `lib/protobuf` (`CAP-A031`) Prerequisite (`D7`):** `missing1.md` listed `lib/protobuf` as a `requires` of `lib/nn` solely for `.onnx` decoding. Building a full `.proto` schema compiler (`CAP-A031`) is a separate roadmap; meanwhile `lib/gis/io` already demonstrated that a lean internal protobuf wire codec (`GisProtoWire` over `lib/binary`'s `Leb128` + `BinaryFloat`) handles real-world protobuf binary formats cleanly in ~350 lines of pure SML. `lib/nn/onnx` adopts the same internal `NnProtoWire` pattern, staying zero-cycle and trivially swap-compatible when `lib/protobuf` lands.
4. **Resolving the Missing `lib/nlp` (`CAP-A057`) Tokenizer Prerequisite (`D8`):** Real `.gguf` models embed their tokenizer (`tokenizer.ggml.tokens`/`merges`/`scores`) directly inside the GGUF metadata, and HuggingFace checkpoints ship `tokenizer.json`. Deferring all text tokenization until `lib/nlp` exists would leave `LlmRuntime` unable to accept prompt strings. Including a focused `NnTokenizer` (BPE, SentencePiece Unigram/BPE, WordPiece) inside `lib/nn/llm` behind a clean `NN_TOKENIZER` signature makes `LlmRuntime` immediately usable end-to-end while keeping the boundary clean for future `lib/nlp` consolidation.
5. **Isolating Heavy Dependencies (`lib/tensor/io`, `lib/json`, `lib/zip`) via a 4-Library Split (`D9`):** `lib/tensor/io` (which already provides `TensorSafetensors`!) also depends on `zip`, `json`, `image`, `audio`, `relation`, and `realinf`. Placing `lib/nn/onnx` and `lib/nn/llm` as separate demand-loaded companion libraries keeps `lib/autograd` and core `lib/nn` ultra-lean (`binary collections unicode random pretty io math tensor autograd`), prevents downstream `lib/ml`/`lib/cv` libraries from transitively pulling in `image`/`audio`/`relation`/`realinf` when they only need core layers, and gives `lib/nn/onnx` zero JSON/Safetensors overhead.
6. **Leveraging Existing `lib/tensor` & Targeted Layer-1 Additions (`D4`, `D9`):** `lib/tensor` already implements `F64` (unboxed `RealVector`), `F32`/`F16`/`BF16`/`I8`/`U8` (`Word8Vector`), `Tensor.Mut`, `im2col`/`col2im`, `unfold`, `logsumexp`/`softmax`/`logSoftmax`, `gather`/`scatterAdd`, `topk`, and Xavier/Kaiming initializers, and `lib/tensor/io` already implements strict bomb-bounded `TensorSafetensors`. Adding only `F16`/`BF16` accumulation in `Blas` and 1D/3D `im2col`/`col2im` in `Tensor` (`M1`) eliminates all low-level array duplication across `lib/tensor`, `lib/autograd`, and `lib/nn`.

---

## Owner-Confirmed Architectural Decisions (`D1`–`D10`)

All ten architectural design branches were walked through one-by-one and confirmed with the owner on 2026-12-22:

| ID | Topic | Confirmed Decision |
|---|---|---|
| **D1** | **Implementation Model & Accelerator Hooks** | **100% Pure SML '97** (zero C FFI, zero `_prim`, zero `runtime/`/`src/isa/` changes), `RuneOnly` (`libhosts.sml` untouched). Provide clean pluggable `NN_BACKEND` hook records (fused Conv, Flash SDPA, quantized `qgemv`/`qgemm`, ONNX operator overrides) alongside `lib/tensor`'s `Blas.registerBackend` for future CPU/CUDA/ROCm/Vulkan/ONNXRT/llama.cpp FFI roadmaps. |
| **D2** | **Autograd Relationship (`CAP-A052` + `CAP-A056`)** | Build standalone **`lib/autograd`** (`CAP-A052`) as the lower layer of this roadmap (reusable by `lib/finance`, `lib/stats`, `lib/math`) and build **`lib/nn`** cleanly atop it. |
| **D3** | **`lib/autograd` Capabilities** | **Full Forward + Reverse + Higher-Order + Checkpointing + Differentiable LAPACK:** scalar & tensor `Dual`/`HyperDual` (`jvp`, `jacfwd`), dynamic reverse-mode `Tape` (`grad`, `valueAndGrad`, `vjp`, `jacrev`, `noGrad`, `stopGradient`, `customVjp`, `customJvp`), higher-order differentiation (forward-over-reverse `hvp`/`hessian` + tape-recordable reverse-over-reverse `createGraph`), activation rematerialization `checkpoint`, differentiable `Lapack` primitives (`solve`, `inv`, `slogdet`, `cholesky`, `solveTriangular`, `eigh`, `svd`), and central-difference `gradCheck`/`gradgradCheck`. |
| **D4** | **Precision & Mixed-Precision Strategy** | **Witness-typed float precision (`'a Var.t` mirroring `'a Tensor.t`)** with `F64` native unboxed `RealVector` fast-path default, native `F32` support, and `F16`/`BF16` mixed-precision / AMP policy (`GradScaler` with FP32/FP64 master weights, dynamic loss scaling, and `Inf`/`NaN` step skipping). |
| **D5** | **SML '97 Module & Parameter Model** | **Pure functional `ParamTree` / Equinox-JAX-Optax core:** immutable layer specs/values, explicit named `ParamTree.t`/`StateDict` (dot-separated keys matching PyTorch and `.safetensors`), explicit `TrainCtx.t` (`Train | Eval`, deterministic splittable `Random.gen` threading), explicit functional state threading `(out, state')`, `Autograd.valueAndGrad` directly over `ParamTree`, pure functional Optax-composable optimizers, plus ergonomic `Sequential`/`Residual`/`Parallel`/`Model`/`Trainer` combinators. |
| **D6** | **Deep Learning Suite Scope** | **Comprehensive Modern DL Suite:** `Linear`, `Bilinear`, `Embedding`, `Conv1d`/`2d`/`3d` & `ConvTranspose1d`/`2d`, `MaxPool`/`AvgPool`/`AdaptiveAvgPool`, `Upsample`, `BatchNorm`/`LayerNorm`/`RMSNorm`/`GroupNorm`/`InstanceNorm`, `Dropout`/`Dropout2d`, full activations (`ReLU`..`GELU`..`SwiGLU`/`GeGLU`/`Mish`), `RNN`/`LSTM`/`GRU`, tiled/Flash-style `SDPA` + `MultiHeadAttention` (GQA/MQA + KV-cache) + `RoPE` (standard/NeoX/NTK/YaRN/Llama3) + `ALiBi` + `TransformerEncoder`/`Decoder`, **LoRA/PEFT**, full losses (incl. `FocalLoss`, **`CTC`**), Optax-composable optimizers (`SGD`, `Adam`, `AdamW`, `RMSprop`, `Adagrad`, `Adadelta`, `Lion`, **`Muon`**, `LBFGS`), LR schedulers, `ModelEma`, `Dataset`/`DataLoader`, checkpointing, and `PTQ`/`QAT` (INT8/INT4 + STE). |
| **D7** | **ONNX Format & Execution Scope** | **Full Pure-SML ONNX Codec + Graph Passes + ~90-Op Executor + Rune-to-ONNX Exporter** using an internal lean protobuf wire codec (`NnProtoWire` over `lib/binary`'s `Leb128` + `BinaryFloat`, mirroring `lib/gis/io`'s `GisProtoWire`). Supports IR v3–v10, opsets 11–21, external data, shape/type inference, constant folding/CSE/DCE, quantized INT8 ops, `If`/`Loop` control flow, and tracing/exporting `lib/nn` models to `.onnx`. |
| **D8** | **GGUF, Quantization, Tokenizer & LLM Runtime** | **Full GGUF v2/v3 + Legacy & K-Quants/IQ/TQ + Fused Quantized MatMul + Self-Contained `NnTokenizer` + Multi-Family `LlmRuntime`:** streaming GGUF v2/v3 reader/inspector/writer; quantize/dequantize + fused `vec_dot`/`qgemv`/`qgemm` for `F64`/`F32`/`F16`/`BF16`/`Q4_0`/`Q4_1`/`Q5_0`/`Q5_1`/`Q8_0`/`Q8_1`/`Q2_K`–`Q6_K`/`Q8_K`/`IQ4_NL`/`IQ4_XS`/`TQ1_0`/`TQ2_0`; `NnTokenizer` (GGUF `tokenizer.ggml.*` + HuggingFace `tokenizer.json` BPE/Unigram/WordPiece); `LlmRuntime` for Llama 1/2/3, Mistral, Qwen2/2.5, Gemma/Gemma 2, Phi-3, GPT-2/GPT-NeoX, and MoE (loading `.gguf` and HF `.safetensors` + `config.json`) with FP32/FP16/Q8\_0 KV-cache, streaming callbacks, and full sampler suite. |
| **D9** | **4-Library Split, `Area:` Placement & `lib/tensor` Enhancement** | **4 strictly acyclic libraries:** `lib/autograd` (`Area: Mathematics, time, and finance`), `lib/nn`, `lib/nn/onnx`, and `lib/nn/llm` (introducing canonical **`Area: Machine learning and AI`**). Add minimal Layer-1 enhancements in **`lib/tensor` only** (`F16`/`BF16` GEMM/matmul accumulation in `Blas`, 1D/3D `im2col`/`col2im` in `Tensor`); leave `lib/math` and `lib/finance` untouched. Wire `AutogradRepl` and `NnRepl` into `REPL_LIBS`. |
| **D10** | **3-Tier `nnconf`, 16 MiB Bomb Proof & Docs/Examples** | **3-Tier `bin/rune-external nnconf`:** Tier 1 offline (`--no-oracle`: central-diff `gradCheck`/`gradgradCheck`, KATs, Rune-vs-ONNX & fused-quant-vs-dequant parity), Tier 2 live required (`--require-oracles`: `NumPy 1.26` + `SciPy 1.11` always present locally), Tier 3 live DL oracles (`--with-dl-oracles` / `RUNE_NN_PYTHON` / `LLAMA_CLI` auto-detected: `PyTorch`, `ONNX`/`ONNX Runtime`, `gguf`/`llama.cpp`). Add 16 MiB capped-heap `lib/nn/@bomb-bound`, external-counterpart docs in every signature (`docs/plans/math/math.md`), and standalone `RuneOnly` examples under `examples/nn/`. |

---

## Dependency Graph (Strictly Acyclic)

```mermaid
flowchart TD
    basis["lib/basis (RealVector, Word8Vector, IntInf, Real32, Compiler)"]
    binary["lib/binary (Leb128, BinaryFloat, ByteReader, ByteBuf)"]
    collections["lib/collections"]
    unicode["lib/unicode (Utf8, Normalization, Categories)"]
    random["lib/random (SplitMix64)"]
    pretty["lib/pretty"]
    io["lib/io (ByteSource, ByteSink)"]
    json["lib/json"]

    tensor["lib/tensor (M1: +F16/BF16 Blas, +1D/3D im2col/col2im)"]
    math["lib/math (Special.erf/lgamma, Optimize, Dist)"]
    tensor_io["lib/tensor/io (TensorSafetensors, TensorNpz, TensorBridge)"]

    autograd["lib/autograd (CAP-A052, Mathematics, time, and finance)"]
    nn["lib/nn (CAP-A056 Core, Machine learning and AI)"]
    nn_onnx["lib/nn/onnx (ONNX Protobuf, Opt, Runtime, Export)"]
    nn_llm["lib/nn/llm (GGUF, GGML/K-Quants, Tokenizer, LlmRuntime, Checkpoints)"]

    future_ffi["Future: lib/nn/accel (CUDA/Vulkan/ORT/llama.cpp FFI via NN_BACKEND)"]
    future_downstream["Future: lib/ml, lib/nlp, lib/cv, lib/stats, lib/finance AAD"]

    basis --> binary & collections & unicode & random & pretty
    binary --> io
    collections & unicode --> json
    binary & collections & random & pretty & io --> tensor
    collections & tensor --> math
    tensor & json --> tensor_io

    collections & random & pretty & math & tensor --> autograd
    binary & collections & unicode & random & pretty & io & math & tensor & autograd --> nn
    binary & collections & unicode & io & math & tensor & nn --> nn_onnx
    binary & collections & unicode & random & pretty & io & json & tensor & tensor_io & nn --> nn_llm

    autograd -.-> future_downstream
    nn -.-> future_ffi
    nn -.-> future_downstream
```

---

## Status & Milestone DAG (`M0`–`M19`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote owner-approved roadmap to `docs/plans/lib/nn.md` | Owner approval | Planned |
| **M1** | **Targeted Layer-1 `lib/tensor` Enhancements:** `F16`/`BF16` GEMM/matmul/bmm accumulation in `Blas`, 1-D (`im2col1d`/`col2im1d`) and 3-D (`im2col3d`/`col2im3d`) patch ops in `Tensor`, unit + adjoint + `tensorconf` parity tests | M0 | Planned |
| **M2** | **`lib/autograd` Core (`AutogradError`, `Dual`, `TensorDual`, `Tape`, `Var`):** forward-mode scalar/vector dual & hyper-dual numbers (`jvp`, `jacfwd`), witness-typed `'a Var.t` (`F64`/`F32`/`F16`/`BF16`), dynamic reverse-mode Wengert tape, broadcast un-broadcasting, views/slices/permute/einsum/gather/scatter/reduction/ufunc/softmax VJPs, `noGrad`, `stopGradient`, `customVjp`/`customJvp` | M1 | Planned |
| **M3** | **`lib/autograd` Higher-Order, Checkpointing, Differentiable LAPACK & `GradCheck` (`Grad`, `Jacobian`, `GradLapack`, `GradCheck`, `AutogradRepl`):** tape-recordable reverse-over-reverse (`createGraph`), forward-over-reverse `hvp`/`hessian`, `checkpoint` rematerialization with deterministic PRNG replay, exact VJPs for `Lapack` (`solve`, `inv`, `slogdet`, `cholesky`, `solveTriangular`, `eigh`, `svd`), central-difference `gradCheck`/`gradgradCheck`, and `AutogradRepl` | M2 | Planned |
| **M4** | **`lib/nn` Foundation (`NnError`, `NnLimits`, `NnBackend`, `ParamTree`, `NnInit`, `NnContext`):** structured error codes, resource limits, pluggable `NN_BACKEND` accelerator registry, hierarchical `ParamTree.t` / `StateDict` (tree maps/zips/flattening/filtering/Safetensors-key naming), `Autograd.valueAndGrad` over `ParamTree`, weight initializers (`Xavier`, `Kaiming`, `Orthogonal` via `Lapack.qr`, `TruncNormal`, `Sparse`), `TrainCtx` (`Train`/`Eval`, deterministic `Random.gen`, AMP `GradScaler`) | M3 | Planned |
| **M5** | **Core Neural Layers, Convolutions & Normalizations (`NnActivation`, `NnLayer`, `NnConv`, `NnNorm`):** all activations (`ReLU`..`GELU`..`SwiGLU`/`GeGLU`/`Mish`), `Linear`, `Bilinear`, `Embedding`, `Dropout`/`Dropout2d`, `Conv1d`/`2d`/`3d` + `ConvTranspose1d`/`2d` (groups/depthwise/dilation/padding via `im2col`+`Blas.gemm` + exact analytic `col2im` VJP), `MaxPool`/`AvgPool`/`AdaptiveAvgPool`, `Upsample`, and fused analytic-backward `BatchNorm1d`/`2d`, `LayerNorm`, `RMSNorm`, `GroupNorm`, `InstanceNorm` | M4 | Planned |
| **M6** | **Recurrent, Attention, Transformer & LoRA Modules (`NnRnn`, `NnAttention`, `NnTransformer`, `NnLora`):** multi-layer & bidirectional `RNN`/`LSTM`/`GRU`, tiled/Flash-style online-softmax `ScaledDotProductAttention` with analytic tiled backward, `MultiHeadAttention` (GQA/MQA + KV-cache), `RoPE` (standard/NeoX/NTK/YaRN/Llama3) & `ALiBi`, `TransformerEncoder`/`Decoder`, `LoRALinear` (merge/unmerge), and `Sequential`/`Residual`/`Parallel` combinators | M5 | Planned |
| **M7** | **Losses, Optax Optimizers, Schedulers, Quantization & Training (`NnLoss`, `NnOptim`, `NnSched`, `NnQuant`, `NnData`, `NnTrain`, `NnRepl`):** all 12 losses incl. `FocalLoss` & log-space forward-backward `CTC`; Optax-composable `SGD`, `Adam`, `AdamW`, `RMSprop`, `Adagrad`, `Adadelta`, `Lion`, `Muon` (Newton–Schulz quintic), `LBFGS`, grad clipping/accumulation, `ModelEma`; 9 LR schedulers; `PTQ`/`QAT` (INT8/INT4 + STE); `Dataset`/`DataLoader`, `Trainer`, native `.npy` checkpoints, and `NnRepl` | M6 | Planned |
| **M8** | **`lib/nn/onnx` Protobuf Codec, Validator & Graph Optimizer (`NnProtoWire`, `Onnx`, `OnnxOpt`):** internal lean protobuf v2/v3 wire codec over `lib/binary`, bomb-bounded `.onnx` reader/streaming-inspector/writer (IR v3–v10, opsets 11–21, external data), static shape/type inference, constant folding, algebraic fusion, and CSE/DCE passes | M7 | Planned |
| **M9** | **`lib/nn/onnx` ~90-Op Inference Executor & Rune-to-ONNX Exporter (`OnnxRuntime`, `OnnxExport`):** pure-SML evaluation of ~90–100 standard, quantized INT8, and control-flow (`If`/`Loop`) ONNX operators with `NN_BACKEND` hooks; symbolic tracing & explicit graph-builder export of `lib/nn` models to `.onnx` with forward parity checks | M8 | Planned |
| **M10** | **`lib/nn/llm` GGUF v2/v3 Codec & Full GGML/K-Quant/IQ/TQ Kernels (`Gguf`, `GgufQuant`):** bomb-bounded streaming `ByteSource` GGUF v2/v3 reader/inspector/writer; bit-exact quantize/dequantize and fused `vec_dot`/`qgemv`/`qgemm` for `F64`/`F32`/`F16`/`BF16`, `Q4_0`/`Q4_1`/`Q5_0`/`Q5_1`/`Q8_0`/`Q8_1`, `Q2_K`–`Q6_K`/`Q8_K`, `IQ4_NL`/`IQ4_XS`, and `TQ1_0`/`TQ2_0` | M7 | Planned |
| **M11** | **`lib/nn/llm` Self-Contained Tokenizer (`NnTokenizer`):** pure-SML byte-level BPE (GPT-2/Llama 3/Qwen2), SentencePiece BPE & Unigram Viterbi (Llama 1/2/Mistral/Gemma), WordPiece (BERT), pre-tokenization & Unicode normalization (`lib/unicode`), special tokens, chat-template helpers, loaded from both GGUF `tokenizer.ggml.*` metadata and HuggingFace `tokenizer.json` | M10 | Planned |
| **M12** | **`lib/nn/llm` Multi-Family LLM Runtime & `.safetensors` Checkpoints (`LlmConfig`, `LlmKvCache`, `LlmSampler`, `LlmRuntime`, `NnCheckpoint`):** unified inference for Llama 1/2/3, Mistral, Qwen2/2.5, Gemma/Gemma 2, Phi-3, GPT-2/GPT-NeoX, and MoE (Mixtral/Qwen-MoE) from both `.gguf` and HuggingFace `.safetensors` + `config.json`; FP32/FP16/Q8\_0 KV-cache; streaming callbacks; full sampler suite (greedy/temp/top-k/top-p/min-p/typical-p/Mirostat v2/penalties/grammar mask); `.safetensors` + JSON training checkpoints | M10, M11 | Planned |
| **M13** | **Comprehensive Unit, QuickCheck Gradient Law & Numerical Parity Suites (`tests/lib/autograd/*`, `tests/lib/nn/*`, `tests/lib/nn-onnx/*`, `tests/lib/nn-llm/*`):** exhaustive central-diff `gradCheck` & `gradgradCheck` on every autograd op, LAPACK primitive, layer, loss (incl. CTC), and LoRA; QuickCheck algebraic/equivariance/convergence laws; fused quantized `vec_dot` vs. dequantized `Blas.dot` parity; Rune-vs-ONNX execution parity; multi-family synthetic LLM & tokenizer round-trips | M9, M12 | Planned |
| **M14** | **16 MiB Fixed-Heap Security & Bomb Proof (`tests/runner/nn-bomb-bound.sml`, `lib/nn/@bomb-bound`):** proves 12+ adversarial `.onnx` protobuf recursion/tensor/attribute bombs, `.gguf` KV/alignment/string/quant-block bombs, `.safetensors` bombs, and tokenizer bombs are rejected in $O(1)$ memory, and multi-megabyte `.gguf`/`.onnx` headers inspect cleanly inside `runevm --heap 16M` | M13 | Planned |
| **M15** | **3-Tier Conformance Runner (`bin/rune-external nnconf`):** `tests/runner/nnconf.sml` wired into `external-main.sml` — Tier 1 offline (`--no-oracle`), Tier 2 live `NumPy 1.26` + `SciPy 1.11` (`--require-oracles`), Tier 3 optional live `PyTorch` + `ONNX`/`ONNX Runtime` + `gguf`/`llama.cpp` (`--with-dl-oracles` / `RUNE_NN_PYTHON`) | M14 | Planned |
| **M16** | **6 Standalone `RuneOnly` Examples (`examples/nn/`) & Pure-SML Benchmarks (`tests/lib/nn/bench.sml`):** end-to-end autograd/PINN/Hessian, CNN image classifier + ONNX export/eval, CTC sequence model, LoRA Transformer + Muon/AdamW training, GGUF/Safetensors multi-family LLM text generation with `NnTokenizer`, and quantization (PTQ/QAT/Q4\_K) benchmark | M13 | Planned |
| **M17** | **REPL Integration & Transcript Tests (`tests/repl/library_autograd.*`, `tests/repl/library_nn.*`):** wire `autograd`, `nn`, `nn/onnx`, `nn/llm` into `REPL_LIBS` and verify `AutogradRepl` / `NnRepl` pretty-printing transcripts | M12 | Planned |
| **M18** | **Repository Wiring, `runedoc` Parity & `Area: Machine learning and AI`:** update `Makefile`, `AGENTS.md`, `tests/runner/{tools,components.tsv,exampleprojects,external-main}.sml`, regenerate `docs/lib/{autograd,nn,nn-onnx,nn-llm,tensor,README.md}` via `make docs && make check-docs` | M15, M16, M17 | Planned |
| **M19** | **Full Campaign Verification & Sign-Off:** `make docs && make check-docs`, `bin/rune-test run --level milestone --component autograd --component nn --component tensor --changed`, `lib/nn/@bomb-bound`, `test-repl`, `bin/rune-external tensorconf --require-oracles`, and `bin/rune-external nnconf --require-oracles` (all under WSL2 `systemd-run` memory scope) | M18 | Planned |

```mermaid
flowchart TD
  M0["M0: Roadmap & decisions D1-D10"]
  M1["M1: lib/tensor (+F16/BF16 Blas, +1D/3D im2col/col2im)"]
  M2["M2: lib/autograd Core (Dual, TensorDual, Tape, Var)"]
  M3["M3: lib/autograd Higher-Order, Checkpoint, GradLapack, GradCheck, Repl"]
  M4["M4: lib/nn Foundation (ParamTree, NnInit, TrainCtx, NnBackend)"]
  M5["M5: lib/nn Layers, Conv1d/2d/3d & Transpose, Pools, Norms"]
  M6["M6: lib/nn RNN/LSTM/GRU, Flash SDPA, MHA/GQA, RoPE, Transformer, LoRA"]
  M7["M7: lib/nn Losses (incl. CTC), Optax/Muon, Sched, PTQ/QAT, Data, Train, Repl"]
  M8["M8: lib/nn/onnx NnProtoWire, Onnx Codec, OnnxOpt Passes"]
  M9["M9: lib/nn/onnx ~90-Op OnnxRuntime & OnnxExport"]
  M10["M10: lib/nn/llm Gguf v2/v3 & Full GGML/K-Quant/IQ/TQ Kernels"]
  M11["M11: lib/nn/llm NnTokenizer (GGUF + HF tokenizer.json)"]
  M12["M12: lib/nn/llm Multi-Family LlmRuntime, KV-Cache, Samplers & NnCheckpoint"]
  M13["M13: Unit, QuickCheck, Central-Diff GradCheck & Parity Suites"]
  M14["M14: 16 MiB Fixed-Heap @bomb-bound Security Proof"]
  M15["M15: 3-Tier bin/rune-external nnconf"]
  M16["M16: 6 RuneOnly Examples (examples/nn/) & Benchmarks"]
  M17["M17: REPL Integration & Transcript Tests"]
  M18["M18: Repo Wiring, Area: Machine learning and AI & runedoc"]
  M19["M19: Full Verification & Sign-Off"]

  M0 --> M1 --> M2 --> M3 --> M4 --> M5 --> M6 --> M7
  M7 --> M8 --> M9
  M7 --> M10 --> M11 --> M12
  M9 --> M13
  M12 --> M13
  M13 --> M14 --> M15
  M13 --> M16
  M12 --> M17
  M15 --> M18
  M16 --> M18
  M17 --> M18
  M18 --> M19
```

---

## Mathematical, Numerical & Algorithmic Specifications

### 1. Forward-Mode Duals, Reverse-Mode Dynamic Tape & Higher-Order Differentiation (`lib/autograd`)

#### Forward-Mode Dual & Hyper-Dual Numbers (`Dual`, `TensorDual`)
- A first-order dual scalar $(x, \dot{x}) \in \mathbb{R}[\varepsilon]/(\varepsilon^2)$ propagates exact directional derivatives:
  $$f(x + \dot{x}\varepsilon) = f(x) + f'(x)\dot{x}\varepsilon$$
- A hyper-dual scalar $(x, \dot{x}_1, \dot{x}_2, \ddot{x}_{12}) \in \mathbb{R}[\varepsilon_1, \varepsilon_2]/(\varepsilon_1^2, \varepsilon_2^2)$ computes exact second-order mixed partials $\frac{\partial^2 f}{\partial u \partial v}$ without subtractive cancellation (Fike & Alonso 2011).
- Over tensors, `TensorDual.t` pairs a primal `'a Tensor.t` with a tangent `'a Tensor.t` of identical shape and dtype (`F64` or `F32`). `jvp f (x, v)` evaluates $(f(x), J_f(x) v)$ in a single forward pass; `jacfwd f x` evaluates $n$ tangent basis vectors to assemble the full $m \times n$ Jacobian (optimal when $n \le m$).

#### Dynamic Define-by-Run Reverse-Mode Tape (`Tape`, `Var`)
- Each traced `'a Var.t` carries either a constant/leaf value or an `(id, tapeRef, primal : 'a Tensor.t)` pointing into an active scoped `Tape.t`. Tapes are strictly lexically scoped (`Tape.withTape`) — no global leaked graph memory!
- Every differentiable operation appends a tape entry `(outId, parents, vjpFn)` recording its minimal saved activations (never retaining unnecessary intermediates) and its vector-Jacobian product closure.
- **Un-broadcasting Adjoint (`unbroadcast`):** Whenever an operand of shape $s_{\text{in}}$ broadcasts to output shape $s_{\text{out}}$ (rank $r_{\text{out}} \ge r_{\text{in}}$), the cotangent $\bar{y}$ of shape $s_{\text{out}}$ is reduced back to $s_{\text{in}}$ by summing along the leading $r_{\text{out}} - r_{\text{in}}$ prepended axes (dropping them) and along every axis $k$ where $s_{\text{in}}[k] = 1 < s_{\text{out}}[k]$ (keeping dimension).
- **Zero-Overhead First-Order vs. Tape-Recordable Higher-Order (`createGraph`):**
  - By default (`createGraph = false`), VJP closures run directly on raw `'a Tensor.t` via `Blas` and unboxed `RealVector` loops — zero secondary tape allocation.
  - Under `gradWithGraph` / `vjpWithGraph` (`createGraph = true`), every VJP closure executes over traced `'a Var.t` nodes attached to the outer tape, enabling arbitrary **reverse-over-reverse** differentiation (e.g., WGAN-GP $\lambda (\|\nabla_x D(x)\|_2 - 1)^2$, Sobolev/PINN PDE residuals $\nabla^2 u = f$, MAML meta-gradients).
  - **Forward-over-Reverse `hvp` & `hessian`:** Computes exact Hessian-vector products $H(x) v = \text{JVP}_{x \mapsto \nabla f(x)}(x, v)$ in one forward-dual pass over the reverse tape (cost $\approx 2$–$3\times$ a single forward pass, asymptotically optimal for Newton-CG and curvature diagnostics).
- **Activation Checkpointing (`checkpoint`):** Given `f : 'a Var.t list -> Random.gen -> 'a Var.t list`:
  1. Forward runs `f` under `noGrad` with captured PRNG seed `gen`, saving only `(inputs, gen)` on the outer tape (releasing all intermediate activations immediately!).
  2. Backward opens a fresh local tape, re-runs `f` with the exact saved `(inputs, gen)` (producing bit-identical `Dropout` masks!), runs local reverse-mode backprop from the incoming cotangents, and accumulates gradients into the outer tape. Reduces transformer activation memory from $O(L)$ layers to $O(\sqrt{L})$.

#### Exact Differentiable LAPACK Primitives (`GradLapack`)
All formulas follow Giles (2008), Murray (2016), Townsend (2016), and Seeger et al. (2019), verified against central finite differences to $< 10^{-7}$ in `F64`:

- **Linear Solve $X = A^{-1} B$ (`solve (A, B)`):**
  $$\bar{B} = A^{-T} \bar{X}, \qquad \bar{A} = -\bar{B} X^T$$
  (reusing the saved LU factorization of $A$!).
- **Matrix Inverse $Y = A^{-1}$ (`inv A`):**
  $$\bar{A} = -Y^T \bar{Y} Y^T$$
- **Log-Abs-Determinant $\ell = \ln |\det A|$ (`slogdet A`):**
  $$\bar{A} = \bar{\ell} \cdot A^{-T}$$
- **Triangular Solve $L X = B$ (`solveTriangular`):**
  $$\bar{B} = L^{-T} \bar{X}, \qquad \bar{L} = -\operatorname{tril}(\bar{B} X^T)$$
  (and analogously $\operatorname{triu}$ for upper triangular / transpose variants).
- **Cholesky Factorization $A = L L^T$ (`cholesky A`, Murray 2016):**
  Let $\Phi(M)$ keep the strict lower triangle, halve the diagonal, and zero the upper triangle. Given cotangent $\bar{L}$:
  $$P = \Phi(L^T \bar{L}), \qquad S = L^{-T} P L^{-1}, \qquad \bar{A} = \frac{1}{2}(S + S^T)$$
  computed in two `Lapack.solveTriangular` calls!
- **Symmetric Eigendecomposition $A = Q \Lambda Q^T$ (`eigh A`):**
  Define antisymmetric $F_{ij} = \frac{1}{\lambda_j - \lambda_i}$ for $i \ne j$ (with safe broadening $F_{ij} = \frac{\lambda_j - \lambda_i}{(\lambda_j - \lambda_i)^2 + \epsilon^2}$ when $|\lambda_j - \lambda_i| < \tau$ to prevent division by zero on repeated eigenvalues) and $F_{ii} = 0$:
  $$\bar{A} = Q \left(\operatorname{diag}(\bar{\lambda}) + \frac{1}{2}\big((F \odot (Q^T \bar{Q})) + (F \odot (Q^T \bar{Q}))^T\big)\right) Q^T$$
- **Singular Value Decomposition $A = U \Sigma V^T$ ($m \times n$, $k = \min(m, n)$, `svd A`):**
  Define $F_{ij} = \frac{1}{\sigma_j^2 - \sigma_i^2}$ for $i \ne j$ (with Lorentzian guard for nearly equal singular values) and $F_{ii} = 0$. Given $(\bar{U}, \bar{\sigma}, \bar{V})$:
  $$J_U = F \odot (U^T \bar{U} - \bar{U}^T U), \qquad J_V = F \odot (V^T \bar{V} - \bar{V}^T V)$$
  $$\bar{A}_{\text{core}} = U \big(\operatorname{diag}(\bar{\sigma}) + J_U \Sigma + \Sigma J_V\big) V^T$$
  plus the orthogonal-complement terms when $m > k$ or $n > k$:
  $$\bar{A} = \bar{A}_{\text{core}} + (I_m - U U^T) \bar{U} \Sigma^{-1} V^T + U \Sigma^{-1} \bar{V}^T (I_n - V V^T)$$

---

### 2. Pure Functional `ParamTree`, Convolutions, Tiled Attention & Losses (`lib/nn`)

#### Pure Functional `ParamTree` & `TrainCtx` (`D5`)
- **`ParamTree.t`** is an immutable ordered map (`string -> 'a Tensor.t`, backed by `OrdMap`) plus structural tree helpers (`subTree prefix`, `merge`, `map`, `map2`, `fold`, `flatten`/`unflatten`, `filter`, `freeze`/`unfreeze` masks for LoRA/fine-tuning).
- Every parameter key follows canonical dot-separated paths (e.g. `"layers.0.self_attn.q_proj.weight"`, `"layers.0.input_layernorm.weight"`), matching PyTorch `state_dict()` and HuggingFace `.safetensors` keys 1-to-1!
- **`TrainCtx.t`** carries `{mode : mode, rng : Random.gen, amp : amp_policy option}` where `mode = Train | Eval`. Every stochastic layer (`Dropout`) splits `rng` deterministically via `Random.split`, guaranteeing bit-reproducible training regardless of call order.
- **`Autograd.valueAndGradTree`:** Traces every trainable leaf in a `ParamTree.t` onto a fresh `Tape.t`, runs the loss closure, backpropagates, and returns `(lossReal, gradTree : 'a ParamTree.t)` with identical key structure — plugging directly into `NnOptim.step`!

#### N-Dimensional Convolutions & Exact Adjoint Backward (`NnConv`)
- **Forward:** `Conv1d`, `Conv2d`, and `Conv3d` (with arbitrary `stride`, `padding`, `dilation`, `groups`, including depthwise `groups = inChannels` and pointwise $1 \times 1$) lower input patches via `Tensor.im2col1d` / `im2col` / `im2col3d` into contiguous 2-D matrices and execute a single batched `Blas.gemm` per group (inheriting cache-blocked pure-SML micro-kernels and any `BLAS_BACKEND` / `NN_BACKEND` accelerator!).
- **Backward:** Instead of creating huge per-pixel autograd graphs, `NnConv` registers a **single fused `customVjp` node** per convolution:
  - Weight gradient: $\bar{W} = \bar{Y}_{\text{flat}} \cdot \operatorname{im2col}(X)^T$ via `Blas.gemm`.
  - Input gradient: $\bar{X} = \operatorname{col2im}(W^T \cdot \bar{Y}_{\text{flat}})$ via `Blas.gemm` + `Tensor.col2im*` (exact algebraic adjoint of `im2col`!).
  - `ConvTranspose1d`/`2d` uses the exact dual: `Blas.gemm` followed by `col2im` in forward, and `im2col` in backward!

#### Memory-Efficient Tiled (Flash-Style) Scaled Dot-Product Attention (`NnAttention`)
For $Q \in \mathbb{R}^{B \times H_q \times N_q \times d}$, $K, V \in \mathbb{R}^{B \times H_{kv} \times N_k \times d}$ (with GQA group repeat $H_q / H_{kv} \ge 1$) and scale $s = 1/\sqrt{d}$:
- **Online Softmax Tiled Forward:** Partition $Q$ into blocks of $B_r$ rows and $(K, V)$ into blocks of $B_c$ columns (default $B_r = B_c = 64$). For each query tile $i$, maintain running row maximum $m_i$ (init $-\infty$), running denominator $\ell_i$ (init $0$), and running unnormalized output $O_i$ (init $0$). For each KV tile $j$:
  1. $S_{ij} = s \cdot Q_i K_j^T + M_{ij}$ (causal / sliding-window / additive mask; skip fully masked tiles completely!).
  2. $\tilde{m}_{ij} = \max(m_i, \operatorname{rowmax}(S_{ij}))$.
  3. $P_{ij} = \exp(S_{ij} - \tilde{m}_{ij})$, $\alpha = \exp(m_i - \tilde{m}_{ij})$.
  4. $\ell_i \leftarrow \alpha \ell_i + \operatorname{rowsum}(P_{ij})$, $O_i \leftarrow \operatorname{diag}(\alpha) O_i + P_{ij} V_j$, $m_i \leftarrow \tilde{m}_{ij}$.
  5. Finalize $O_i \leftarrow \operatorname{diag}(\ell_i)^{-1} O_i$ and store log-sum-exp $L_i = m_i + \ln \ell_i$ (only $O(N_q)$ memory!).
- **Tiled Analytic Backward (Dao et al. 2022):** Registered via `customVjp`, saving only $(Q, K, V, O, L)$ — recomputes $P_{ij} = \exp(S_{ij} - L_i)$ per tile, computes $D_i = \operatorname{rowsum}(\bar{O}_i \odot O_i)$, $\bar{V}_j \mathrel{+}= P_{ij}^T \bar{O}_i$, $\bar{P}_{ij} = \bar{O}_i V_j^T$, $\bar{S}_{ij} = P_{ij} \odot (\bar{P}_{ij} - D_i)$, $\bar{Q}_i \mathrel{+}= s \bar{S}_{ij} K_j$, $\bar{K}_j \mathrel{+}= s \bar{S}_{ij}^T Q_i$ — peak memory $O(B_r B_c + N_q)$ instead of $O(N_q N_k)$!

#### Rotary Position Embeddings (`RoPE`) & Scaling
For head dimension $d$ (or partial rotary dim $d_r \le d$), base frequency $\theta$ (e.g. $10{,}000$ or $500{,}000$), and position $p$:
- Base inverse frequencies $\omega_k = \theta^{-2k / d_r}$ for $k = 0, \dots, d_r/2 - 1$.
- **Pairing conventions:** Both `Interleaved` (`(2k, 2k+1)`, Llama/GGUF default) and `SplitHalf` (`(k, k + d_r/2)`, HuggingFace Transformers / GPT-NeoX / Qwen2 / Gemma / Phi-3).
- **Context-extension scalings:** `Standard`, `LinearPI(factor)`, `NtkAware(alpha)`, `YaRN {factor, origMaxPos, betaFast, betaSlow, mscale}`, and `Llama3 {factor, lowFreqFactor, highFreqFactor, origMaxPos}`.

#### Exact Log-Space CTC Loss (`NnLoss.ctc`)
Given log-probabilities $\log Y \in \mathbb{R}^{T \times B \times C}$, target sequences of length $U_b$, blank index $\epsilon$, and expanded blank-interleaved sequence $l' = (\epsilon, l_1, \epsilon, l_2, \dots, l_U, \epsilon)$ of length $S = 2U + 1$:
- **Forward ($\alpha$) and Backward ($\beta$) DP in log space:**
  $$\alpha_t(s) = \log y_t^{l'_s} + \operatorname{logsumexp}\big(\alpha_{t-1}(s), \alpha_{t-1}(s-1), [\text{if } l'_s \ne \epsilon \land l'_s \ne l'_{s-2} : \alpha_{t-1}(s-2)]\big)$$
  $$\beta_t(s) = \operatorname{logsumexp}\big(\beta_{t+1}(s) + \log y_{t+1}^{l'_s}, \beta_{t+1}(s+1) + \log y_{t+1}^{l'_{s+1}}, [\text{if } l'_s \ne \epsilon \land l'_s \ne l'_{s+2} : \beta_{t+1}(s+2) + \log y_{t+1}^{l'_{s+2}}]\big)$$
- Total log-likelihood $\log Z = \operatorname{logsumexp}(\alpha_{T-1}(S-1), \alpha_{T-1}(S-2))$; exact analytic gradient w.r.t. $\log y_t^k$:
  $$\frac{\partial (-\log Z)}{\partial \log y_t^k} = \exp(\log y_t^k) - \exp\left(\operatorname{logsumexp}_{s : l'_s = k}\big(\alpha_t(s) + \beta_t(s)\big) - \log Z\right)$$
  Handles `zeroInfinity = true` (zeroing invalid $T < U + \text{repeats}$ sequences cleanly, matching PyTorch `CTCLoss`).

#### Optax-Composable Optimizers & Muon (`NnOptim`)
- Every optimizer is a pure functional `gradient_transform`:
  ```sml
  type 'a transform_state
  type 'a gradient_transform = {
    init : 'a ParamTree.t -> 'a transform_state,
    update : 'a ParamTree.t * 'a ParamTree.t * 'a transform_state
             -> 'a ParamTree.t * 'a transform_state
  }
  ```
- Composable via `NnOptim.chain [clipByGlobalNorm 1.0, adamW {lr, ...}]`, `scaleBySchedule`, `addDecayedWeights`, `zeroNans`, and per-parameter `multiTransform` (e.g., applying **Muon** to 2-D hidden weights and **AdamW** to embeddings/biases/norms!).
- **Muon (Jordan et al. 2024):** Maintains Nesterov momentum buffer $B_t = \mu B_{t-1} + g_t$ on each 2-D matrix $W \in \mathbb{R}^{m \times n}$ ($m \le n$, else transpose), normalizes $X_0 = B_t / (\|B_t\|_F + 10^{-7})$, and runs $K = 5$ Newton–Schulz quintic steps:
  $$X_{k+1} = a X_k + b (X_k X_k^T) X_k + c (X_k X_k^T)^2 X_k, \qquad (a, b, c) = (3.4445, -4.7750, 2.0315)$$
  scaling the update by $\sqrt{\max(1, m/n)}$ (or RMS-matched factor) — implemented purely over `Blas.gemm`!
- **Mixed-Precision `GradScaler` (AMP):** Maintains FP32/FP64 master `ParamTree`, casts forward weights to `F16`/`BF16`, scales loss by $S$ (init $2^{16}$), unscales gradients by $1/S$, checks `Tensor.isFinite` across all gradients, skips the optimizer step and halves $S \leftarrow S/2$ on overflow, and doubles $S \leftarrow 2S$ after `growthInterval` finite steps.

#### Post-Training Quantization (`PTQ`) & Straight-Through Estimator (`QAT`) (`NnQuant`)
- Supports symmetric (`q = clamp(round(x / s), -q_{\max}, q_{\max})`) and asymmetric affine (`q = clamp(round(x / s) + z, q_{\min}, q_{\max})`) quantization in INT8 / UINT8 / INT4, per-tensor, per-channel (output axis), and group-wise (e.g., group size 32/64/128).
- **Calibration observers:** `MinMax`, `Percentile` (e.g. 99.99%), and `Entropy` (KL-divergence histogram calibration).
- **QAT Fake-Quantization (`fakeQuantize`):** Forward applies quantize + dequantize; backward registers a `customVjp` implementing the **Straight-Through Estimator (STE)** ($\frac{\partial \hat{x}}{\partial x} = \mathbf{1}[x_{\min} \le x \le x_{\max}]$).

---

### 3. Pure-SML ONNX Codec, Graph Passes, Executor & Exporter (`lib/nn/onnx`)

- **Internal `NnProtoWire` (over `lib/binary`):** Strictly bounds-checked Protobuf v2/v3 wire reader/writer over `Leb128` and `BinaryFloat` enforcing `maxProtoDepth` (default 64), `maxNodes`, `maxTensorBytes`, and `maxStringBytes` before allocation — never panicking or looping on truncated or cyclic-tag payloads.
- **ONNX IR Coverage (`Onnx`):** Full AST for `ModelProto`, `GraphProto`, `NodeProto`, `TensorProto` (both `raw_data` little-endian and typed repeated `float_data`/`double_data`/`int32_data`/`int64_data`/`string_data`, plus `data_location = EXTERNAL` path-traversal-guarded external data files), `AttributeProto` (all 12 attribute kinds including nested `GRAPH`/`GRAPHS`), `ValueInfoProto`, `TypeProto`, `TensorShapeProto` (including symbolic `dim_param`), and `OperatorSetIdProto` (IR v3–v10, opsets 11–21).
- **Graph Optimization Passes (`OnnxOpt`):**
  1. Topological sort & cycle validation (rejecting malformed cyclic graphs).
  2. Static shape & dtype propagation (`inferShapes`).
  3. Constant folding (pre-evaluating constant subgraphs such as `Shape -> Gather -> Unsqueeze -> Concat -> Reshape`).
  4. Dead-node elimination (DCE) & common subexpression elimination (CSE).
  5. Operator fusion (`Conv + BatchNormalization` weight folding for inference, `MatMul + Add -> Gemm`, `Add + LayerNorm`).
- **Pure-SML Operator Coverage (`OnnxRuntime`, ~95 Operators across Opsets 11–21):**
  - *Linear / Tensor Contraction:* `MatMul`, `Gemm`, `Einsum`, `MatMulInteger`, `QLinearMatMul`.
  - *Convolution / Pooling / Spatial:* `Conv`, `ConvTranspose`, `MaxPool`, `AveragePool`, `GlobalAveragePool`, `GlobalMaxPool`, `LpPool`, `Resize` (nearest/linear/cubic), `SpaceToDepth`, `DepthToSpace`, `GridSample`.
  - *Normalization & Regularization:* `BatchNormalization`, `LayerNormalization`, `RMSNormalization`, `GroupNormalization`, `InstanceNormalization`, `LRN`, `Dropout`.
  - *Activations:* `Relu`, `LeakyRelu`, `PRelu`, `Elu`, `Selu`, `Celu`, `Gelu`, `QuickGelu`, `Sigmoid`, `HardSigmoid`, `HardSwish`, `Tanh`, `Softplus`, `Softsign`, `Mish`, `Softmax`, `LogSoftmax`, `ThresholdedRelu`.
  - *Elementwise Math & Logic:* `Add`, `Sub`, `Mul`, `Div`, `Pow`, `Mod`, `Neg`, `Abs`, `Sign`, `Reciprocal`, `Sqrt`, `Exp`, `Log`, `Erf`, `Sin`, `Cos`, `Tan`, `Asin`, `Acos`, `Atan`, `Sinh`, `Cosh`, `Floor`, `Ceil`, `Round`, `Clip`, `Min`, `Max`, `Sum`, `Mean`, `Where`, `Equal`, `Less`, `LessOrEqual`, `Greater`, `GreaterOrEqual`, `And`, `Or`, `Xor`, `Not`, `IsNaN`, `IsInf`, `BitwiseAnd`/`Or`/`Xor`/`Not`.
  - *Shape, Indexing & Manipulation:* `Reshape`, `Transpose`, `Squeeze`, `Unsqueeze`, `Flatten`, `Concat`, `Split`, `Slice`, `Gather`, `GatherElements`, `GatherND`, `Scatter`, `ScatterElements`, `ScatterND`, `Tile`, `Expand`, `Pad` (constant/reflect/edge/wrap), `Constant`, `ConstantOfShape`, `Identity`, `Shape`, `Size`, `Cast`, `CastLike`, `Range`, `OneHot`, `EyeLike`, `Trilu`, `TopK`, `ArgMax`, `ArgMin`, `NonZero`, `CumSum`, `ReverseSequence`.
  - *Reductions:* `ReduceSum`, `ReduceMean`, `ReduceMax`, `ReduceMin`, `ReduceProd`, `ReduceL1`, `ReduceL2`, `ReduceLogSum`, `ReduceLogSumExp`, `ReduceSumSquare`.
  - *Sequence & Attention:* `RNN`, `LSTM`, `GRU`, `Attention` (contrib/opset 23), `RotaryEmbedding`, `SimplifiedLayerNormalization`.
  - *Quantization & Control Flow:* `QuantizeLinear`, `DequantizeLinear`, `DynamicQuantizeLinear`, `QLinearConv`, `If`, `Loop`, `Scan`.
- **Rune-to-ONNX Exporter (`OnnxExport`):** Provides both an explicit typed graph builder (`OnnxBuilder`) and a symbolic tracer (`trace`) that runs a `lib/nn` model on symbolic proxy inputs, recording all parameter initializers and primitive ops cleanly into a validated `Onnx.model` (opset 17/21) ready for serialization and verification in `OnnxRuntime` or external ONNX Runtime!

---

### 4. GGUF v2/v3, Exact GGML/K-Quant/IQ/TQ Kernels, `NnTokenizer` & Multi-Family `LlmRuntime` (`lib/nn/llm`)

#### GGUF v2/v3 Binary Format (`Gguf`)
- Magic `"GGUF"` (`0x46554747`), little-endian (with explicit big-endian detection/swap per GGUF v3), version `2` or `3`, `tensor_count : uint64`, `metadata_kv_count : uint64`, all 13 GGUF value types (`UINT8`, `INT8`, `UINT16`, `INT16`, `UINT32`, `INT32`, `FLOAT32`, `BOOL`, `STRING`, `ARRAY`, `UINT64`, `INT64`, `FLOAT64`), general alignment (`general.alignment`, default 32 bytes), and tensor descriptor table (`name`, `n_dims`, `dims`, `ggml_type`, `offset`).
- **Streaming $O(\text{header})$ Inspection (`inspectSource`):** Reads only header, metadata KV pairs, and tensor descriptors from a `ByteSource.source` without loading multi-gigabyte weight payloads — enabling lazy layer-by-layer loading and 16 MiB bomb-bound inspection!

#### Bit-Exact GGML / K-Quant / IQ / TQ Block Formats & Fused `vec_dot` (`GgufQuant`)

| GGML Type | Block Size ($q_k$) | Bytes / Block | Exact Block Layout & Reconstruction Formula |
|---|---:|---:|---|
| `F64` / `F32` / `F16` / `BF16` | 1 | 8 / 4 / 2 / 2 | Native IEEE-754 / BFloat16 scalars (via `TensorDtype`) |
| `Q4_0` | 32 | 18 | `f16 d` + 16B nibbles (`lo` for $0..15$, `hi` for $16..31$): $w_i = d \cdot (q_i - 8)$ |
| `Q4_1` | 32 | 20 | `f16 d`, `f16 m` + 16B nibbles: $w_i = d \cdot q_i + m$ |
| `Q5_0` | 32 | 22 | `f16 d` + 4B `qh` (5th bits) + 16B `qs`: $w_i = d \cdot (q_i - 16)$ |
| `Q5_1` | 32 | 24 | `f16 d`, `f16 m` + 4B `qh` + 16B `qs`: $w_i = d \cdot q_i + m$ |
| `Q8_0` | 32 | 34 | `f16 d` + 32 signed `int8` $q_i$: $w_i = d \cdot q_i$ |
| `Q8_1` | 32 | 36 | `f16 d`, `f16 s` ($= d \sum q_i$) + 32 signed `int8` $q_i$ |
| `Q2_K` | 256 | 84 | 16B 4-bit scales/mins + 64B 2-bit `qs` + `f16 d`, `f16 dmin` (16 sub-blocks of 16) |
| `Q3_K` | 256 | 110 | 32B `hmask` + 64B 2-bit `qs` + 12B packed 6-bit scales + `f16 d` (16 sub-blocks of 16) |
| `Q4_K` | 256 | 144 | `f16 d`, `f16 dmin` + 12B packed 6-bit scales/mins + 128B 4-bit `qs` (8 sub-blocks of 32) |
| `Q5_K` | 256 | 176 | `f16 d`, `f16 dmin` + 12B scales/mins + 32B `qh` + 128B `qs` (8 sub-blocks of 32) |
| `Q6_K` | 256 | 210 | 128B `ql` + 64B `qh` + 16B signed `int8` scales + `f16 d` (16 sub-blocks of 16, $q_i \in [-32, 31]$) |
| `Q8_K` | 256 | 292 | `f32 d` + 256 signed `int8` `qs` + 16 `int16` `bsums` (activation dot-product partner for K-quants) |
| `IQ4_NL` | 32 | 18 | `f16 d` + 16B nibbles indexing GGML's 16-entry non-linear table `kvalues_iq4nl` |
| `IQ4_XS` | 256 | 136 | `f16 d` + 2B `scales_h` + 4B `scales_l` + 128B `qs` indexing `kvalues_iq4nl` (8 sub-blocks of 32) |
| `TQ1_0` | 256 | 54 | Base-3 packed 5 trits/byte (48B `qs` + 4B `qh`) + `f16 d` (ternary $\{-1, 0, +1\}$) |
| `TQ2_0` | 256 | 66 | 2-bit packed ternary (64B `qs`) + `f16 d` (ternary $\{-1, 0, +1\}$) |

- **Fused Quantized MatMul (`GgufQuant.matVec` / `matMul`):**
  - Quantizes each input vector once on the fly to `Q8_0` (for 32-weight legacy/IQ4\_NL blocks) or `Q8_K` (for 256-weight K-quant/IQ4\_XS/TQ super-blocks).
  - Accumulates inner products directly inside each block using integer multiply-accumulate scaled once per block/sub-block (`d_w * d_x * intSum - dmin_w * bsum_x`) — zero dequantized weight allocation and 4×–8× memory-traffic reduction!
  - Checks `NnBackend.currentBackend ()` so future native SIMD/GPU/ggml FFI accelerators can intercept `qgemv`/`qgemm` transparently.

#### Self-Contained Tokenizer (`NnTokenizer`)
- **Models Supported:**
  1. **Byte-Level BPE** (GPT-2, Llama 3, Qwen2, Phi-3): exact GPT-2 byte-to-unicode mapping, pre-tokenization patterns (GPT-2 / Llama-3 / Qwen2 splitting rules over `lib/unicode` Unicode categories — letters, numbers, punctuation, whitespace contractions), priority-queue greedy BPE merge pass ($O(n \log n)$ via merge-rank map).
  2. **SentencePiece BPE & Unigram** (Llama 1/2, Mistral, Gemma): metaspace `▁` (`U+2581`) replacement, Unicode NFC/NFKC normalization via `lib/unicode`, exact **Viterbi dynamic programming** maximizing $\sum \log P(t_i)$ for Unigram models, and `<0xXX>` byte-fallback tokens!
  3. **WordPiece** (BERT): greedy longest-prefix subword matching with configurable `continuingSubwordPrefix` (`"##"`) and `[UNK]` fallback.
- **Sources:** Loaded seamlessly from GGUF metadata (`tokenizer.ggml.model`, `tokens`, `merges`, `scores`, `token_type`, `bos_token_id`, `eos_token_id`, `add_bos_token`) OR HuggingFace `tokenizer.json` (via `lib/json`), plus special-token handling (`encode`, `encodeWithSpecial`, `decode`, incremental UTF-8-safe streaming `decodeStream`) and built-in common chat-template formatters (`ChatML`, `Llama3`, `Llama2`, `Gemma`, `Mistral`).

#### Multi-Family LLM Inference Runtime (`LlmRuntime`)
- **Unified Transformer Architecture Descriptor (`LlmConfig`):** Captures all structural variations declaratively (parsed automatically from GGUF `<arch>.*` keys or HuggingFace `config.json`):
  - **Llama 1 / 2 / 3:** RMSNorm (pre-norm), SwiGLU MLP, GQA/MQA, RoPE (`Standard` / `Llama3`), optional tied embeddings.
  - **Mistral:** Llama + sliding-window attention mask (`slidingWindow`).
  - **Qwen2 / Qwen2.5:** Llama + explicit `Q`/`K`/`V` attention biases + SplitHalf RoPE.
  - **Gemma / Gemma 2:** RMSNorm with `1 + weight` offset, embedding scaling by $\sqrt{d_{\text{model}}}$, GeGLU (`gelu_tanh`), optional pre+post feedforward/attention norms, attention logit soft-capping (`cap * tanh(score / cap)`), final logit soft-capping, alternating local sliding-window / global layers.
  - **Phi-3:** Fused `qkv_proj` and `gate_up_proj` splitting, RMSNorm, SwiGLU, long-RoPE scaling.
  - **GPT-2 / GPT-NeoX:** Learned absolute positional embeddings (GPT-2) or partial SplitHalf RoPE (GPT-NeoX), LayerNorm, GELU MLP, parallel or sequential residual block.
  - **Mixture-of-Experts (Mixtral / Qwen-MoE):** Top-$k$ router softmax gating (`numExperts`, `numExpertsPerTok`, optional shared expert), executing only the $k$ active experts per token!
- **KV-Cache (`LlmKvCache`):** Pre-allocated or dynamically growing per-layer `[H_kv, maxSeqLen, headDim]` cache supporting `F32`, `F16`, and **`Q8_0` quantized KV storage**, sliding-window ring-buffer eviction, prefix sharing / rollback (`truncateTo`), and both multi-token **prefill** and single-token **decode** paths.
- **Sampling Pipeline (`LlmSampler`):** Composable pure-functional logit processor chain over deterministic `Random.gen`:
  - `logitBias`, `repetitionPenalty`, `frequencyPenalty`, `presencePenalty`, custom `grammarMask` callback (for JSON-schema/regex constrained generation!), `temperature`, `topK`, `topP` (nucleus), `minP`, `typicalP`, `greedy`, `categorical`, and **Mirostat v2** stateful perplexity control.

---

## Library Specifications & Signatures

### 0. Minimal Layer-1 Additions to `lib/tensor` (`M1`)

- **`BLAS` (`lib/tensor/blas_sig.sml`):** Extend `gemm`, `gemmInto`, `matmul`, and `bmm` to accept `Tensor.f16` and `Tensor.bf16` (accumulating internally in `F32`/`F64` via the blocked GEMM micro-kernel and rounding back to `F16`/`BF16` via RNE; zero breaking change to existing `F64`/`F32`/`C128`/`C64` signatures).
- **`TENSOR` (`lib/tensor/tensor_sig.sml`):** Add alongside existing 2-D `im2col`/`col2im`:
  - `val im2col1d : {kernel : int, stride : int, padding : int, dilation : int} -> 'a t -> 'a t`
  - `val col2im1d : {outputLen : int, kernel : int, stride : int, padding : int, dilation : int} -> 'a t -> 'a t`
  - `val im2col3d : {kernel : int * int * int, stride : int * int * int, padding : int * int * int, dilation : int * int * int} -> 'a t -> 'a t`
  - `val col2im3d : {outputSize : int * int * int, kernel : int * int * int, stride : int * int * int, padding : int * int * int, dilation : int * int * int} -> 'a t -> 'a t`

---

### 1. `lib/autograd/library.build` (`7` Sealed `RuneOnly` Demand-Loaded Modules)

```sml
(* Automatic differentiation: forward-mode dual/hyper-dual numbers, dynamic
   reverse-mode Wengert tape over witness-typed tensors, higher-order
   derivatives, activation checkpointing, differentiable LAPACK primitives,
   numerical gradient checking, and REPL pretty-printing (docs/plans/lib/nn.md). *)
requires collections random pretty math tensor end
exports (signature AUTOGRAD_ERROR, structure AutogradError,
         signature DUAL, structure Dual,
         signature TENSOR_DUAL, structure TensorDual,
         signature AUTOGRAD, structure Autograd,
         signature GRAD_LAPACK, structure GradLapack,
         signature GRAD_CHECK, structure GradCheck,
         signature AUTOGRAD_REPL, structure AutogradRepl)
annotate "demand" in
  autograd_error_sig.sml
  autograd_error.sml
  dual_sig.sml
  dual.sml
  tensor_dual_sig.sml
  tensor_dual.sml
  autograd_sig.sml
  autograd.sml
  grad_lapack_sig.sml
  grad_lapack.sml
  grad_check_sig.sml
  grad_check.sml
  autograd_repl_sig.sml
  autograd_repl.sml
end
```

#### Key Signatures (`lib/autograd`)

- **`AUTOGRAD_ERROR` (`autograd_error_sig.sml`):**
  - `datatype error_code = NotScalarLoss | TapeClosed | DtypeMismatch | UnsupportedDtype | ShapeMismatch | NonFiniteGradient | DegenerateSpectrum | GradCheckFailed | InvalidArgument`
  - `exception AutogradError of {code : error_code, message : string}`
- **`DUAL` (`dual_sig.sml`):**
  - External equivalents: Julia `ForwardDiff.Dual`, C++ Trilinos `Sacado::Fad`, Python `jax.jvp` scalar duals.
  - `type t` (first-order `{primal : real, tangent : real}`), `type hyper` (second-order hyper-dual `{v, d1, d2, d12}`).
  - Constructors & accessors (`const`, `var`, `make`, `primal`, `tangent`, `hyperMake`, `hyperPrimal`, `hyperD1`, `hyperD2`, `hyperD12`), full elementary arithmetic & transcendentals (`add`, `sub`, `mul`, `divOp`, `neg`, `abs`, `pow`, `exp`, `expm1`, `ln`, `log1p`, `sqrt`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `sinh`, `cosh`, `tanh`, `erf`, `lgamma`, `sigmoid`, `softplus`, `gelu`), and scalar helpers (`deriv : (t -> t) -> real -> real`, `deriv2 : (hyper -> hyper) -> real -> real * real * real`, `gradScalar : (t vector -> t) -> real vector -> real * real vector`).
- **`TENSOR_DUAL` (`tensor_dual_sig.sml`):**
  - External equivalents: JAX `jax.jvp` / `jax.jacfwd`, PyTorch `torch.func.jvp` / `jacfwd`.
  - `type 'a t` (pairs primal `'a Tensor.t` + tangent `'a Tensor.t`).
  - Full forward-mode tensor ops (`add`, `sub`, `mul`, `divOp`, `neg`, `matmul`, `bmm`, `einsum`, `sum`, `mean`, `logsumexp`, `softmax`, `reshape`, `transpose`, `permute`, `slice`, `concat`, `exp`, `ln`, `sqrt`, `tanh`, `sin`, `cos`, `erf`, `pow`, `whereOp`) + `jvp`, `jacfwd`, `customJvp`.
- **`AUTOGRAD` (`autograd_sig.sml`):**
  - External equivalents: PyTorch `torch.autograd`, JAX `jax.grad`/`value_and_grad`/`vjp`/`checkpoint`, Rust `burn-autodiff`/`candle`, Julia `Zygote.jl`/`Enzyme.jl`.
  - `type 'a var`, `type f64 = real var`, `type f32 = Real32.real var`, `type f16 = TensorDtype.Float16.t var`, `type bf16 = TensorDtype.BFloat16.t var`, `type tape`.
  - Scoped execution & functional transforms:
    - `val const : 'a Tensor.t -> 'a var`
    - `val primal : 'a var -> 'a Tensor.t`
    - `val dtype : 'a var -> 'a TensorDtype.dtype` / `val shape : 'a var -> int list`
    - `val stopGradient : 'a var -> 'a var` / `val noGrad : (unit -> 'r) -> 'r`
    - `val valueAndGrad : ('a var -> 'a var) -> 'a Tensor.t -> 'a Tensor.t * 'a Tensor.t`
    - `val grad : ('a var -> 'a var) -> 'a Tensor.t -> 'a Tensor.t`
    - `val valueAndGradList : ('a var list -> 'a var) -> 'a Tensor.t list -> 'a Tensor.t * 'a Tensor.t list`
    - `val vjp : ('a var list -> 'a var list) -> 'a Tensor.t list -> 'a Tensor.t list * ('a Tensor.t list -> 'a Tensor.t list)`
    - `val gradWithGraph : ('a var -> 'a var) -> 'a var -> 'a var` (tape-recordable reverse-over-reverse!)
    - `val vjpWithGraph : ('a var list -> 'a var list) -> 'a var list -> 'a var list * ('a var list -> 'a var list)`
    - `val jacrev : ('a var -> 'a var) -> 'a Tensor.t -> 'a Tensor.t`
    - `val hvp : ('a var -> 'a var) -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` (forward-over-reverse exact HVP!)
    - `val hessian : ('a var -> 'a var) -> 'a Tensor.t -> 'a Tensor.t`
    - `val checkpoint : ('a var list -> Random.gen -> 'a var list) -> 'a var list -> Random.gen -> 'a var list`
    - `val customVjp : {forward : 'a Tensor.t list -> 'a Tensor.t * 'ctx, backward : 'ctx * 'a Tensor.t -> 'a Tensor.t list} -> 'a var list -> 'a var`
    - `val customVjpHigherOrder : {forward : 'a var list -> 'a var * 'ctx, backward : 'ctx * 'a var -> 'a var list} -> 'a var list -> 'a var`
  - Differentiable tensor operations mirroring `Tensor`, `Blas`, and `Einsum` (`add`, `sub`, `mul`, `divOp`, `neg`, `abs`, `pow`, `clip`, `maximum`, `minimum`, `whereOp`, `exp`, `expm1`, `ln`, `log1p`, `sqrt`, `sin`, `cos`, `tan`, `tanh`, `sinh`, `cosh`, `erf`, `sigmoid`, `softplus`, `relu`, `gelu`, `silu`, `logsumexp`, `softmax`, `logSoftmax`, `sum`, `mean`, `variance`, `std`, `norm`, `max`, `min`, `matmul`, `bmm`, `gemm`, `einsum`, `reshape`, `transpose`, `transpose2d`, `permute`, `squeeze`, `unsqueeze`, `broadcastTo`, `slice`, `flip`, `concat`, `stack`, `split`, `chunk`, `padConstant`, `gather`, `indexSelect`, `scatterAdd`, `triu`, `tril`, `cast`, `im2col1d`, `im2col`, `im2col3d`, `col2im1d`, `col2im`, `col2im3d`).
- **`GRAD_LAPACK` (`grad_lapack_sig.sml`):**
  - Differentiable linear algebra primitives: `solve`, `inv`, `slogdet`, `det`, `cholesky`, `solveTriangular`, `eigh`, `svd` (with optional `broadening : real` degeneracy guard for `eigh`/`svd`).
- **`GRAD_CHECK` (`grad_check_sig.sml`):**
  - `type opts = {eps : real, rtol : real, atol : real, nondetTol : real}`
  - `val check : opts -> ('a Autograd.var list -> 'a Autograd.var) -> 'a Tensor.t list -> {ok : bool, maxAbsErr : real, maxRelErr : real, analytic : 'a Tensor.t list, numeric : 'a Tensor.t list}`
  - `val checkSecondOrder : opts -> (Autograd.f64 -> Autograd.f64) -> Tensor.f64 -> {ok : bool, maxAbsErr : real, maxRelErr : real}`
- **`AUTOGRAD_REPL` (`autograd_repl_sig.sml`):**
  - Automatic `Compiler.addPrettyPrinter` hooks for `Dual.t`, `Dual.hyper`, `'a TensorDual.t`, and `'a Autograd.var` in `rune-repl`.

---

### 2. `lib/nn/library.build` (`21` Sealed `RuneOnly` Demand-Loaded Modules)

```sml
(* Pure-SML deep learning library: functional ParamTree architecture, layers,
   1D/2D/3D convolutions, normalizations, RNN/LSTM/GRU, tiled Flash-style
   attention, RoPE/ALiBi, Transformers, LoRA/PEFT, losses incl. CTC, Optax
   optimizers incl. Muon, schedulers, PTQ/QAT quantization, DataLoader,
   training loop, pluggable NN_BACKEND hooks, and REPL pretty-printing
   (docs/plans/lib/nn.md). *)
requires binary collections unicode random pretty io math tensor autograd end
exports (signature NN_ERROR, structure NnError,
         signature NN_LIMITS, structure NnLimits,
         signature NN_BACKEND, structure NnBackend,
         signature PARAM_TREE, structure ParamTree,
         signature NN_INIT, structure NnInit,
         signature NN_CONTEXT, structure NnContext,
         signature NN_ACTIVATION, structure NnActivation,
         signature NN_LAYER, structure NnLayer,
         signature NN_CONV, structure NnConv,
         signature NN_NORM, structure NnNorm,
         signature NN_RNN, structure NnRnn,
         signature NN_ATTENTION, structure NnAttention,
         signature NN_TRANSFORMER, structure NnTransformer,
         signature NN_LORA, structure NnLora,
         signature NN_LOSS, structure NnLoss,
         signature NN_OPTIM, structure NnOptim,
         signature NN_SCHED, structure NnSched,
         signature NN_QUANT, structure NnQuant,
         signature NN_DATA, structure NnData,
         signature NN_TRAIN, structure NnTrain,
         signature NN_REPL, structure NnRepl)
annotate "demand" in
  nn_error_sig.sml
  nn_error.sml
  nn_limits_sig.sml
  nn_limits.sml
  nn_backend_sig.sml
  nn_backend.sml
  param_tree_sig.sml
  param_tree.sml
  nn_init_sig.sml
  nn_init.sml
  nn_context_sig.sml
  nn_context.sml
  nn_activation_sig.sml
  nn_activation.sml
  nn_layer_sig.sml
  nn_layer.sml
  nn_conv_sig.sml
  nn_conv.sml
  nn_norm_sig.sml
  nn_norm.sml
  nn_rnn_sig.sml
  nn_rnn.sml
  nn_attention_sig.sml
  nn_attention.sml
  nn_transformer_sig.sml
  nn_transformer.sml
  nn_lora_sig.sml
  nn_lora.sml
  nn_loss_sig.sml
  nn_loss.sml
  nn_optim_sig.sml
  nn_optim.sml
  nn_sched_sig.sml
  nn_sched.sml
  nn_quant_sig.sml
  nn_quant.sml
  nn_data_sig.sml
  nn_data.sml
  nn_train_sig.sml
  nn_train.sml
  nn_repl_sig.sml
  nn_repl.sml
end
```

#### Core Module Highlights (`lib/nn`)

- **`NN_BACKEND` (`nn_backend_sig.sml`):** Pluggable accelerator hook record (`name`, `conv2dForward`, `sdpaForward`, `qgemv`, `qgemm`, `onnxEvalNode`) with `pureBackend`, `currentBackend`, `registerBackend`, and exception-safe `withBackend` (mirroring `Blas.withBackend`).
- **`PARAM_TREE` (`param_tree_sig.sml`):**
  - `type 'a t` (named immutable tree of `'a Tensor.t` leaves), `type 'a var_tree` (traced `'a Autograd.var` tree).
  - `empty`, `singleton`, `fromList`, `toList`, `keys`, `find`, `lookup`, `insert`, `remove`, `prefix`, `subTree`, `merge`, `map`, `mapi`, `map2`, `fold`, `filter`, `numParams`, `totalBytes`, `globalNorm`, `cast`, `toDynList`, `fromDynList`, `valueAndGradTree`, `saveNpyDir` / `loadNpyDir`.
- **`NN_CONTEXT` (`nn_context_sig.sml`):**
  - `datatype mode = Train | Eval`
  - `datatype amp_dtype = AmpF16 | AmpBF16`
  - `type grad_scaler = {scale : real, growthFactor : real, backoffFactor : real, growthInterval : int, growthTracker : int}`
  - `type t` (`make`, `eval`, `train`, `mode`, `isTrain`, `splitRng`, `ampDtype`, `scaleLoss`, `unscaleAndCheck`, `updateScaler`).
- **`NN_INIT` (`nn_init_sig.sml`):** `zeros`, `ones`, `constant`, `uniform`, `normal`, `truncNormal`, `xavierUniform`, `xavierNormal`, `kaimingUniform`, `kaimingNormal`, `orthogonal` (via `Lapack.qr`), `dirac`, `sparse` — parameterized by `'a TensorDtype.dtype` and deterministic `Random.gen`.
- **`NN_LAYER` (`nn_layer_sig.sml`):**
  - Unified composable `('a, 's) module` record:
    ```sml
    type ('a, 's) module = {
      init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * 's * Random.gen,
      apply : 'a ParamTree.var_tree * 's * NnContext.t * 'a Autograd.var
              -> 'a Autograd.var * 's * NnContext.t
    }
    ```
  - Primitives & combinators: `linear`, `bilinear`, `embedding`, `dropout`, `dropout2d`, `flatten`, `lambda`, `sequential`, `residual`, `parallelAdd`, `parallelConcat`, `checkpointed` (wraps any module in `Autograd.checkpoint`!), `summary : 'a ParamTree.t -> Pretty.doc`.
- **`NN_CONV` (`nn_conv_sig.sml`):** `conv1d`, `conv2d`, `conv3d`, `convTranspose1d`, `convTranspose2d`, `maxPool1d`, `maxPool2d`, `avgPool1d`, `avgPool2d`, `adaptiveAvgPool1d`, `adaptiveAvgPool2d`, `upsampleNearest2d`, `upsampleBilinear2d` (with functional + `module` forms).
- **`NN_NORM` (`nn_norm_sig.sml`):** `batchNorm1d`, `batchNorm2d` (explicit running mean/var state!), `layerNorm`, `rmsNorm`, `groupNorm`, `instanceNorm`.
- **`NN_RNN` (`nn_rnn_sig.sml`):** `rnnCell`, `lstmCell`, `gruCell`, multi-layer & bidirectional `rnn`, `lstm`, `gru` (returning `(outputs, finalHidden)`).
- **`NN_ATTENTION` & `NN_TRANSFORMER` (`nn_attention_sig.sml`, `nn_transformer_sig.sml`):**
  - `sdpa` (exact & tiled Flash-style online softmax, causal/sliding-window/additive mask, dropout, GQA), `multiHeadAttention` (with optional KV-cache state), `ropeCache`, `applyRope` (`Interleaved` / `SplitHalf`, `Standard`/`LinearPI`/`NtkAware`/`YaRN`/`Llama3`), `alibiBias`, `sinusoidalPosEnc`, `transformerEncoderLayer`, `transformerDecoderLayer`, `transformerEncoder`, `transformerDecoder`.
- **`NN_LORA` (`nn_lora_sig.sml`):** `loraLinear {inFeatures, outFeatures, rank, alpha, dropout}`, `freezeBase`, `trainableMask`, `mergeWeights` ($W' = W + \frac{\alpha}{r} B A$), `unmergeWeights`, `extractAdapter`.
- **`NN_LOSS` (`nn_loss_sig.sml`):** `datatype reduction = Mean | Sum | NoReduction`; `mse`, `l1`, `smoothL1`, `huber`, `bce`, `bceWithLogits`, `nll`, `crossEntropy` (`labelSmoothing`, `ignoreIndex`, `classWeights`), `klDiv`, `cosineEmbedding`, `tripletMargin`, `focal`, `ctc` (exact log-space forward-backward).
- **`NN_OPTIM` & `NN_SCHED` (`nn_optim_sig.sml`, `nn_sched_sig.sml`):**
  - Optax transforms: `chain`, `scale`, `scaleBySchedule`, `clipByGlobalNorm`, `clipByValue`, `addDecayedWeights`, `zeroNans`, `multiTransform`, `sgd`, `adam`, `adamW`, `rmsprop`, `adagrad`, `adadelta`, `lion`, `muon`, `lbfgs`, `applyUpdates`, `gradAccum`, `ModelEma`.
  - Schedulers: `constant`, `linearWarmup`, `stepLr`, `multiStepLr`, `exponentialLr`, `cosineAnnealing`, `cosineWarmup`, `oneCycle`, `reduceOnPlateau`.
- **`NN_QUANT` (`nn_quant_sig.sml`):** `quantizeSymmetric`, `quantizeAffine`, `dequantize`, `calibrateMinMax`, `calibratePercentile`, `calibrateEntropy`, `fakeQuantize` (STE), `quantizeLinearLayer`.
- **`NN_DATA` & `NN_TRAIN` (`nn_data_sig.sml`, `nn_train_sig.sml`):** `Dataset.t`, `DataLoader.t` (deterministic shuffle, batching, dropLast, collate), `trainStep`, `evalLoop`, `fit` (with callbacks, early stopping, AMP `GradScaler`, EMA, metric history), and native `.npy` checkpoint save/restore.

---

### 3. `lib/nn/onnx/library.build` (`4` Sealed `RuneOnly` Demand-Loaded Modules + Internal `NnProtoWire`)

```sml
(* Pure-SML ONNX protobuf codec, static shape/type inference and graph optimizer,
   ~95-operator inference executor, and Rune-to-ONNX symbolic tracer/exporter
   (docs/plans/lib/nn.md). *)
requires binary collections unicode io math tensor nn end
exports (signature ONNX, structure Onnx,
         signature ONNX_OPT, structure OnnxOpt,
         signature ONNX_RUNTIME, structure OnnxRuntime,
         signature ONNX_EXPORT, structure OnnxExport)
annotate "demand" in
  nn_proto_wire.sml
  onnx_sig.sml
  onnx.sml
  onnx_opt_sig.sml
  onnx_opt.sml
  onnx_runtime_sig.sml
  onnx_runtime.sml
  onnx_export_sig.sml
  onnx_export.sml
end
```

- **`ONNX`:** `model`, `graph`, `node`, `tensor_proto`, `attribute`, `value_info`, `opset_id`, `inspectSource : NnLimits.limits -> ByteSource.source -> model_summary`, `decode`, `encode`, `readFile`, `writeFile`, `resolveExternalData` (path-traversal guarded via canonical prefix check), `validate`, `toTensor` / `fromTensor`.
- **`ONNX_OPT`:** `toposort`, `inferShapes`, `constantFold`, `eliminateDeadNodes`, `eliminateCommonSubexpr`, `fuseInferenceOps`, `optimize : opt_level -> Onnx.model -> Onnx.model`.
- **`ONNX_RUNTIME`:** `session`, `createSession : NnLimits.limits -> Onnx.model -> session`, `inputs`, `outputs`, `run : session -> (string * DynTensor.t) list -> (string * DynTensor.t) list`, `supportedOps : unit -> string list`, `registerCustomOp`.
- **`ONNX_EXPORT`:** `OnnxBuilder` explicit graph DSL + `trace : {opset : int, modelName : string} -> (trace_tensor list -> trace_tensor list) -> (string * DynTensor.t) list -> Onnx.model` + `exportParamTree`.

---

### 4. `lib/nn/llm/library.build` (`8` Sealed `RuneOnly` Demand-Loaded Modules)

```sml
(* Pure-SML GGUF v2/v3 codec, bit-exact GGML/K-Quant/IQ/TQ quantization and
   fused quantized matmul kernels, self-contained GGUF & HuggingFace BPE/Unigram/
   WordPiece tokenizer, multi-family autoregressive LLM runtime (Llama/Mistral/
   Qwen2/Gemma/Phi-3/GPT-2/MoE over .gguf and .safetensors), and Safetensors
   training checkpoints (docs/plans/lib/nn.md). *)
requires binary collections unicode random pretty io json tensor tensor/io nn end
exports (signature GGUF, structure Gguf,
         signature GGUF_QUANT, structure GgufQuant,
         signature NN_TOKENIZER, structure NnTokenizer,
         signature LLM_CONFIG, structure LlmConfig,
         signature LLM_KV_CACHE, structure LlmKvCache,
         signature LLM_SAMPLER, structure LlmSampler,
         signature LLM_RUNTIME, structure LlmRuntime,
         signature NN_CHECKPOINT, structure NnCheckpoint)
annotate "demand" in
  gguf_sig.sml
  gguf.sml
  gguf_quant_sig.sml
  gguf_quant.sml
  nn_tokenizer_sig.sml
  nn_tokenizer.sml
  llm_config_sig.sml
  llm_config.sml
  llm_kv_cache_sig.sml
  llm_kv_cache.sml
  llm_sampler_sig.sml
  llm_sampler.sml
  llm_runtime_sig.sml
  llm_runtime.sml
  nn_checkpoint_sig.sml
  nn_checkpoint.sml
end
```

- **`GGUF`:** `ggml_type` (`F32`, `F16`, `BF16`, `F64`, `Q4_0`, `Q4_1`, `Q5_0`, `Q5_1`, `Q8_0`, `Q8_1`, `Q2_K`, `Q3_K`, `Q4_K`, `Q5_K`, `Q6_K`, `Q8_K`, `IQ4_NL`, `IQ4_XS`, `TQ1_0`, `TQ2_0`, `I8`, `I16`, `I32`, `I64`), `kv_value`, `tensor_info`, `header`, `inspectSource`, `readHeaderFile`, `readTensorBytes`, `decodeTensorF32`, `decodeTensorF64`, `writeFile` / `encode`.
- **`GGUF_QUANT`:** `qtensor` (packed quantized weight matrix with shape & `ggml_type`), `quantize : Gguf.ggml_type -> Tensor.f32 -> qtensor`, `dequantizeF32`, `dequantizeF64`, `vecDot`, `matVec` (fused `qgemv` via `Q8_0`/`Q8_K` activation quantization), `matMul` (fused `qgemm` for prefill batches), `blockSize`, `blockBytes`.
- **`NN_TOKENIZER`:** `t`, `fromGguf : Gguf.header -> t`, `fromHfJson : string -> t`, `fromHfFile : string -> t`, `vocabSize`, `bosId`, `eosId`, `padId`, `idToToken`, `tokenToId`, `encode : {addBos : bool, addEos : bool} -> t -> string -> int list`, `decode : {skipSpecial : bool} -> t -> int list -> string`, `streamDecoder`, `applyChatTemplate`.
- **`LLM_CONFIG`, `LLM_KV_CACHE`, `LLM_SAMPLER`, `LLM_RUNTIME`:**
  - `LlmConfig.arch = Llama | Mistral | Qwen2 | Gemma | Gemma2 | Phi3 | Gpt2 | GptNeoX | MixtralMoe | QwenMoe`
  - `LlmConfig.fromGguf`, `LlmConfig.fromHfJson`
  - `LlmKvCache.kv_dtype = KvF32 | KvF16 | KvQ8_0`
  - `LlmSampler.config` + `sample : config -> {logits : Tensor.f32, history : int vector, mirostatState : real ref option, grammarMask : (int -> bool) option} -> Random.gen -> int * Random.gen`
  - `LlmRuntime.loadGguf : NnLimits.limits -> string -> model`
  - `LlmRuntime.loadSafetensorsDir : NnLimits.limits -> string -> model`
  - `LlmRuntime.forward : model * LlmKvCache.t * int list -> Tensor.f32 * LlmKvCache.t`
  - `LlmRuntime.generate : {model : model, prompt : int list, maxTokens : int, stopTokens : int list, sampler : LlmSampler.config, rng : Random.gen, onToken : (int -> bool) option} -> {tokens : int list, stats : gen_stats, rng : Random.gen}`
  - `LlmRuntime.generateText : {model : model, tokenizer : NnTokenizer.t, prompt : string, ...} -> {text : string, tokens : int list, stats : gen_stats, rng : Random.gen}`
- **`NN_CHECKPOINT`:** `save {path, params, optState, epoch, step, metadata}` and `load lim path` storing parameter tensors losslessly in HuggingFace `.safetensors` (`TensorSafetensors`) alongside structured JSON training metadata.

---

## External-Library Counterparts & Parity Matrix (`docs/plans/math/math.md`)

| Rune API | PyTorch | JAX / Flax / Optax | Rust `burn` / `candle` / `ort` | Julia `Flux.jl` / `Zygote.jl` | ONNX / `llama.cpp` (`ggml`) |
|---|---|---|---|---|---|
| `Dual`, `TensorDual`, `jvp`, `jacfwd` | `torch.func.jvp`/`jacfwd` | `jax.jvp`, `jax.jacfwd` | — | `ForwardDiff.jl` | — |
| `Autograd.valueAndGrad`, `vjp`, `jacrev` | `torch.autograd.grad`/`backward` | `jax.value_and_grad`, `vjp`, `jacrev` | `burn_autodiff`, `candle::backprop` | `Zygote.jl`, `Enzyme.jl` | — |
| `Autograd.hvp`, `hessian`, `gradWithGraph` | `torch.autograd.functional.hvp`, `create_graph=True` | `jax.hessian`, `jvp(grad(f))` | — | `ForwardDiff` over `Zygote` | — |
| `Autograd.checkpoint`, `customVjp` | `torch.utils.checkpoint`, `autograd.Function` | `jax.checkpoint`, `jax.custom_vjp` | `burn::checkpoint` | `ChainRulesCore.rrule` | — |
| `GradLapack` (`solve`/`cholesky`/`svd`/`eigh`) | `torch.linalg.*` autograd | `jax.numpy.linalg.*` VJP | — | `ChainRules.jl` LinearAlgebra | — |
| `ParamTree`, `NnLayer.module`, `TrainCtx` | `nn.Module`, `state_dict()` | `equinox.Module`, `flax.nnx`, PyTree | `burn::module::Module`, `candle_nn::VarMap` | `Flux` / `Lux.jl` explicit params | Safetensors key map |
| `NnConv`, `NnNorm`, `NnRnn`, `NnLora` | `nn.Conv*d`, `Batch/Layer/RMSNorm`, `LSTM`/`GRU`, `peft.LoraLinear` | `flax.linen.*` | `burn::nn::*`, `candle_nn::*` | `Flux.Conv`, `LayerNorm`, `LSTM` | ONNX `Conv`/`Norm`/`LSTM` |
| `NnAttention.sdpa`, `RoPE`, `NnTransformer` | `F.scaled_dot_product_attention`, `nn.Transformer` | `jax.nn.dot_product_attention` | `candle_transformers` | `NNlib.dot_product_attention` | `llama.cpp` FlashAttn / RoPE |
| `NnLoss` (`crossEntropy`, `ctc`, `focal`) | `nn.CrossEntropyLoss`, `nn.CTCLoss` | `optax.softmax_cross_entropy`, `ctc_loss` | `burn::nn::loss::*` | `Flux.Losses.*` | — |
| `NnOptim` (`chain`, `adamW`, `muon`, `lbfgs`) | `torch.optim.{SGD,AdamW,LBFGS}` | `optax.{chain,adamw,lion,muon}` | `burn::optim::*` | `Optimisers.jl` | — |
| `NnQuant` (`PTQ`, `fakeQuantize` STE) | `torch.ao.quantization` | `aqt` | `burn::quantization` | — | `QuantizeLinear`/`DequantizeLinear` |
| `Onnx`, `OnnxOpt`, `OnnxRuntime`, `OnnxExport` | `torch.onnx.export` | `jax2onnx` | `ort` / `tract` | `ONNX.jl` | `libonnx` / `onnxruntime` |
| `Gguf`, `GgufQuant`, `NnTokenizer`, `LlmRuntime` | `transformers.AutoModelForCausalLM` | — | `candle-transformers` + `tokenizers` | `Transformers.jl` | `ggml` / `llama.cpp` / `gguf` |

---

## Security, Resource Hardening & 16 MiB Capped-Heap Invariants (`M14`)

`tests/runner/nn-bomb-bound.sml` (wired as `lib-nn-bomb-bound` / `lib/nn/@bomb-bound` in `tests/runner/tools.sml`, executing under `runevm --heap 16M`) proves:

1. **ONNX Protobuf & Graph Bombs Rejected Pre-Allocation:**
   - Deeply nested `GraphProto` inside `AttributeProto` exceeding `maxProtoDepth` (64) rejected without stack overflow (`LimitExceeded`).
   - `TensorProto` claiming `dims = [1000000000, 1000000000]` or `raw_data` length mismatch rejected before allocation.
   - `NodeProto` count exceeding `maxNodes` or cyclic graph rejected cleanly.
   - `data_location = EXTERNAL` attempting path traversal (`../../etc/passwd` or absolute path) rejected (`InvalidFormat`).
   - Truncated / overlong varint (>10 bytes) or malformed wire type rejected cleanly (`InvalidFormat`).
2. **GGUF v2/v3 & Quantization Bombs Rejected Pre-Allocation:**
   - GGUF header claiming `metadata_kv_count = 10^9`, `tensor_count = 10^9`, or `string_len = 2 GiB` rejected immediately in $O(1)$ memory (`LimitExceeded`).
   - GGUF `ARRAY` nesting depth exceeding `maxMetadataDepth` rejected without stack overflow.
   - GGUF tensor claiming `n_dims > maxRank`, unaligned/out-of-bounds offset, or non-multiple-of-block-size dimension for `Q4_K`/`Q8_0` rejected before allocation.
   - `NnTokenizer` pathological regex/merge-count or malformed `tokenizer.json` bomb rejected under `NnLimits`.
   - `NnCheckpoint` `.safetensors` overlapping-offset / giant-header bomb rejected via `TensorSafetensors` limits.
3. **Bounded Streaming Inspection Under 16 MiB Heap:**
   - `Gguf.inspectSource` and `Onnx.inspectSource` inspect multi-megabyte model streams over `ByteSource` inside `runevm --heap 16M` without loading tensor payloads.

---

## 3-Tier Verification Strategy & External Oracles (`bin/rune-external nnconf`, `M15`)

### Tier 1 — Offline Mathematical & Self-Consistency Suite (`--no-oracle`, CI-Safe)
- **Exhaustive Central-Difference `gradCheck` & `gradgradCheck`:** Every single autograd op, broadcasting shape, view/slice/einsum, `GradLapack` primitive (`solve`/`inv`/`slogdet`/`cholesky`/`eigh`/`svd`), activation, `Conv1d`/`2d`/`3d`, `ConvTranspose`, `BatchNorm`/`LayerNorm`/`RMSNorm`/`GroupNorm`, `RNN`/`LSTM`/`GRU`, tiled `SDPA` vs. naive `SDPA`, `RoPE`, `LoRALinear`, and all 12 losses (including `CTC`!) verified in `F64` against central finite differences $(f(x+h)-f(x-h))/(2h)$ to $< 10^{-7}$ relative error!
- **Higher-Order & Checkpointing Invariants:** Forward-over-reverse `hvp` == reverse-over-reverse `hvp` == central-difference Hessian-vector product; `checkpoint f` forward outputs and backward gradients match uncheckpointed `f` bit-for-bit (including `Dropout` masks!).
- **Quantization & Format Self-Consistency:** Every GGML/K-quant/IQ/TQ type round-trips `quantize -> dequantize` within theoretical quantization noise bounds; fused `GgufQuant.matVec` / `matMul` matches `Blas.mv`/`matmul` on dequantized weights to expected `Q8_0`/`Q8_K` dot-product precision; every exported `OnnxExport` model executes identically in `OnnxRuntime` vs. native `lib/nn` forward!
- **Training Convergence & Determinism Tests:** Deterministic XOR/spiral MLP, synthetic CNN, sequence-copy LSTM, tiny char-level causal Transformer, and LoRA fine-tuning monotonically decrease loss with `SGD`, `AdamW`, `Lion`, `Muon`, and `LBFGS` (and reproduce bit-identical weights under the same `Random.gen` seed).

### Tier 2 — Live Required Oracle (`--require-oracles`: `NumPy 1.26` + `SciPy 1.11`, Always Present Locally)
- Python reference harness using installed `numpy 1.26` and `scipy 1.11` (`scipy.special.erf`/`logsumexp`/`softmax`, `scipy.signal`/`linalg`) independently verifying:
  - 1D/2D/3D convolution & transposed convolution forward/backward numerics, pooling, normalizations, RoPE, tiled Flash-style SDPA, exact log-space CTC loss & gradients, Muon Newton–Schulz orthogonalization, AdamW/SGD/CosineLR trajectories, and exact `GradLapack` numerical Jacobians.
  - Bit-exact verification of GGML `Q4_0`, `Q4_1`, `Q5_0`, `Q5_1`, `Q8_0`, `Q4_K`, `Q6_K`, `Q8_K`, `IQ4_NL`, `TQ1_0`, `TQ2_0` binary block decoding against independent Python struct reference unpackers!
  - Full tiny Llama/Gemma2/Qwen2/GPT-2/MoE forward pass numerical agreement (`maxAbsErr < 1e-5` in `F32`, `< 1e-11` in `F64`).

### Tier 3 — Live Deep-Learning Ecosystem Oracles (`--with-dl-oracles` / `RUNE_NN_PYTHON` / `LLAMA_CLI`, Auto-Detected)
- When `PyTorch`, `onnx`+`onnxruntime`, or `gguf`/`llama-cli` are installed (via `RUNE_NN_PYTHON` venv or system PATH), `nnconf` additionally runs:
  1. **PyTorch Oracle:** Direct layer-by-layer forward + `.backward()` parity across `Conv2d`/`3d`, `BatchNorm`/`LayerNorm`/`RMSNorm`, `LSTM`/`GRU`, `F.scaled_dot_product_attention`, `CTCLoss`, `AdamW`, and `torch.autograd.grad(create_graph=True)`.
  2. **ONNX & ONNX Runtime Oracle:** Rune `OnnxExport` writes `.onnx` → `onnx.checker.check_model` validates & `onnxruntime.InferenceSession` executes; `PyTorch`/`onnx.helper` writes `.onnx` → Rune `OnnxRuntime` executes and matches outputs!
  3. **GGUF & `llama.cpp` Oracle:** `gguf` Python package writes real GGUF v3 files (with `Q4_0`/`Q8_0`/`Q4_K`/`Q6_K` tensors and embedded BPE/Unigram tokenizer) → Rune `Gguf` + `NnTokenizer` + `LlmRuntime` loads & matches logits and token IDs!

---

## Standalone `RuneOnly` Examples (`examples/nn/`, `M16`)

Six self-contained examples registered in `tests/runner/exampleprojects.sml` as `RuneOnly`:

1. **`examples/nn/autograd_pinn_hessian.build`:** Solves a 1-D boundary-value ODE/PDE with a pure-SML physics-informed neural network using `Autograd.gradWithGraph` (exact second spatial derivative $\frac{\partial^2 u}{\partial x^2}$ on the tape), `Autograd.hvp`, and `NnOptim.lbfgs`, plus `GradLapack` Gaussian-process log-marginal-likelihood optimization (`cholesky` + `slogdet` + `solve`).
2. **`examples/nn/cnn_onnx_roundtrip.build`:** Trains a `Conv2d` + `BatchNorm2d` + `MaxPool2d` + `Linear` classifier on synthetic 2-D geometric patterns (`lib/tensor/io` `TensorBridge` to `Image.t`), exports the trained model to `.onnx` via `OnnxExport`, optimizes with `OnnxOpt`, reloads via `OnnxRuntime`, and asserts forward logit parity $< 10^{-12}$.
3. **`examples/nn/ctc_sequence_rnn.build`:** Trains a bidirectional `LSTM`/`GRU` sequence transducer with exact log-space `NnLoss.ctc`, greedy + beam decoding, and `NnOptim.chain [clipByGlobalNorm 1.0, adamW ...]`.
4. **`examples/nn/transformer_lora_muon.build`:** Pre-trains a tiny causal RoPE + GQA + SwiGLU Transformer with **Muon** on 2-D hidden weights + **AdamW** on embeddings/norms + `CosineWarmup`, saves a `.safetensors` checkpoint (`NnCheckpoint`), then attaches `NnLora` adapters, fine-tunes only LoRA leaves (`freezeBase`), merges weights, and verifies bit-identical merged inference.
5. **`examples/nn/llm_gguf_safetensors.build`:** Constructs tiny Llama-3, Gemma-2, and Mixtral-MoE weights, serializes them both as quantized `.gguf` (`Q8_0` / `Q4_K` with embedded BPE tokenizer) and HuggingFace `.safetensors` + `config.json` + `tokenizer.json`, loads both via `LlmRuntime`, and runs deterministic KV-cached streaming text generation (`topP` / `minP` / `Mirostat v2`).
6. **`examples/nn/quantization_ptq_qat.build`:** Compares FP64, FP32, `PTQ` INT8/INT4 (MinMax vs. Entropy calibration), `QAT` STE fine-tuning, and GGUF `Q4_K`/`Q6_K`/`TQ2_0` fused `GgufQuant.matMul` accuracy and memory footprint on a trained MLP/Transformer block.

---

## Detailed Milestone Specifications (`M0`–`M19`)

### `M0` — Roadmap Approval & Promotion
- **Deliverable:** `docs/plans/lib/nn.md` committed after owner `/grill-me` sign-off (`D1`–`D10`).

### `M1` — Targeted Layer-1 Enhancements in `lib/tensor`
- **Files:** `lib/tensor/blas_sig.sml`, `lib/tensor/blas.sml`, `lib/tensor/tensor_sig.sml`, `lib/tensor/tensor.sml`, `tests/lib/tensor/`.
- **Deliverables:** `F16`/`BF16` mixed-precision accumulation in `Blas.{gemm,gemmInto,matmul,bmm}`; 1-D (`im2col1d`/`col2im1d`) and 3-D (`im2col3d`/`col2im3d`) patch ops in `Tensor`.
- **Gate:** Unit tests + exact `im2col*`/`col2im*` adjoint inner-product tests + `bin/rune-test run --level milestone --component tensor` + `bin/rune-external tensorconf --require-oracles`.

### `M2` — `lib/autograd` Core (`Dual`, `TensorDual`, `Tape`, `Var`)
- **Files:** `lib/autograd/{library.build,README.md}`, `autograd_error{_sig,}.sml`, `dual{_sig,}.sml`, `tensor_dual{_sig,}.sml`, `autograd{_sig,}.sml` (core).
- **Gate:** Exact first- and second-order scalar `Dual`/`HyperDual` identities; `TensorDual` `jvp`/`jacfwd` vs. central finite differences across `F64` and `F32`; dynamic reverse-mode `Tape` VJPs for all elementwise, broadcast, view/slice/permute, reduction, `matmul`/`bmm`/`einsum`, `gather`/`scatterAdd`, `im2col*`/`col2im*`, `logsumexp`/`softmax`, `noGrad`, `stopGradient`, and `customVjp`/`customJvp`.

### `M3` — `lib/autograd` Higher-Order, Checkpointing, `GradLapack`, `GradCheck` & `AutogradRepl`
- **Files:** Expand `autograd.sml` (`gradWithGraph`, `vjpWithGraph`, `jacrev`, `hvp`, `hessian`, `checkpoint`); `grad_lapack{_sig,}.sml`, `grad_check{_sig,}.sml`, `autograd_repl{_sig,}.sml`.
- **Gate:** Forward-over-reverse `hvp` == reverse-over-reverse `hvp` == central-diff Hessian; `checkpoint` bit-exact gradient & PRNG replay parity; `GradCheck.check` passing $< 10^{-7}$ on every `GradLapack` primitive (`solve`, `inv`, `slogdet`, `cholesky`, `solveTriangular`, `eigh`, `svd` including rectangular & near-degenerate cases).

### `M4` — `lib/nn` Foundation (`NnError`, `NnLimits`, `NnBackend`, `ParamTree`, `NnInit`, `NnContext`)
- **Files:** `lib/nn/{library.build,README.md}`, `nn_error{_sig,}.sml`, `nn_limits{_sig,}.sml`, `nn_backend{_sig,}.sml`, `param_tree{_sig,}.sml`, `nn_init{_sig,}.sml`, `nn_context{_sig,}.sml`.
- **Gate:** `ParamTree` structural laws, `valueAndGradTree` parity vs. flat `valueAndGrad`, orthogonal QR initialization unitarity (`Q^T Q = I`), `GradScaler` overflow/step-skip/growth dynamics, and `NnBackend.withBackend` exception safety.

### `M5` — Core Layers, Convolutions & Normalizations (`NnActivation`, `NnLayer`, `NnConv`, `NnNorm`)
- **Files:** `nn_activation{_sig,}.sml`, `nn_layer{_sig,}.sml`, `nn_conv{_sig,}.sml`, `nn_norm{_sig,}.sml`.
- **Gate:** `GradCheck.check` $< 10^{-7}$ in `F64` on every activation, `Linear`/`Bilinear`/`Embedding`/`Dropout`, `Conv1d`/`2d`/`3d` + `ConvTranspose1d`/`2d` (groups, depthwise, dilation, asymmetric padding), `MaxPool`/`AvgPool`/`AdaptiveAvgPool`/`Upsample`, and `BatchNorm1d`/`2d` (Train vs. Eval running stats), `LayerNorm`, `RMSNorm`, `GroupNorm`, `InstanceNorm`.

### `M6` — Recurrent, Attention, Transformer & LoRA (`NnRnn`, `NnAttention`, `NnTransformer`, `NnLora`)
- **Files:** `nn_rnn{_sig,}.sml`, `nn_attention{_sig,}.sml`, `nn_transformer{_sig,}.sml`, `nn_lora{_sig,}.sml`.
- **Gate:** `GradCheck.check` on `RNN`/`LSTM`/`GRU` (unidirectional & bidirectional, multi-layer); tiled Flash-style `SDPA` forward & backward matching naive attention to $< 10^{-12}$ in `F64`; `RoPE` (`Interleaved`/`SplitHalf` + `Standard`/`LinearPI`/`NtkAware`/`YaRN`/`Llama3`) norm preservation and relative-position invariance; `MultiHeadAttention` KV-cache incremental step == full-sequence prefill; `LoRALinear` merge/unmerge bit-exact equivalence.

### `M7` — Losses, Optimizers, Schedulers, Quantization, Data, Training & REPL (`NnLoss`..`NnRepl`)
- **Files:** `nn_loss{_sig,}.sml`, `nn_optim{_sig,}.sml`, `nn_sched{_sig,}.sml`, `nn_quant{_sig,}.sml`, `nn_data{_sig,}.sml`, `nn_train{_sig,}.sml`, `nn_repl{_sig,}.sml`.
- **Gate:** `GradCheck.check` on all 12 losses including exact log-space `CTC` (including repeated labels & `zeroInfinity`); `Muon` Newton–Schulz singular-value orthogonalization & `AdamW`/`SGD`/`Lion`/`LBFGS` convergence on deterministic benchmarks; `PTQ` calibration & `QAT` STE gradient flow; `DataLoader` deterministic epoch shuffling; `.npy` directory checkpoint round-trip.

### `M8` — `lib/nn/onnx` Protobuf Wire Codec, ONNX AST & Graph Optimizer
- **Files:** `lib/nn/onnx/{library.build,README.md}`, `nn_proto_wire.sml`, `onnx{_sig,}.sml`, `onnx_opt{_sig,}.sml`.
- **Gate:** Protobuf wire round-trip tests (varints, zigzag, fixed32/64, packed repeated, nested messages, depth/size limits); `.onnx` decode/encode round-trips across all 12 attribute kinds, `raw_data` & typed tensors, external data path-traversal guards; `OnnxOpt` toposort/cycle-rejection, shape inference, constant folding, DCE/CSE, and `Conv+BN` folding parity.

### `M9` — `lib/nn/onnx` ~95-Op Executor & Rune-to-ONNX Exporter
- **Files:** `onnx_runtime{_sig,}.sml`, `onnx_export{_sig,}.sml`.
- **Gate:** Per-operator unit suites across all ~95 operators (including quantized INT8 ops and `If`/`Loop` subgraphs); tracing & exporting MLP, CNN, LSTM, and Transformer models from `lib/nn` via `OnnxExport` and verifying `OnnxRuntime.run` matches native `lib/nn` forward outputs.

### `M10` — `lib/nn/llm` GGUF v2/v3 Codec & Full GGML/K-Quant/IQ/TQ Kernels
- **Files:** `lib/nn/llm/{library.build,README.md}`, `gguf{_sig,}.sml`, `gguf_quant{_sig,}.sml`.
- **Gate:** GGUF v2 & v3 header/KV/tensor round-trip tests (all 13 value types, alignment, endianness, streaming `inspectSource`); bit-exact decode & quantize/dequantize tests for all 18 GGML/K-quant/IQ/TQ block types; fused `GgufQuant.matVec`/`matMul` parity against dequantized `Blas.mv`/`matmul`.

### `M11` — `lib/nn/llm` Self-Contained Tokenizer (`NnTokenizer`)
- **Files:** `nn_tokenizer{_sig,}.sml`.
- **Gate:** Round-trip `encode -> decode` tests for Byte-Level BPE (GPT-2/Llama 3/Qwen2), SentencePiece BPE & Unigram Viterbi (Llama 1/2/Mistral/Gemma incl. `<0xXX>` byte fallback & UTF-8 multi-byte codepoints), WordPiece (BERT), special-token handling, incremental UTF-8 streaming decode, loading from both GGUF `tokenizer.ggml.*` and HuggingFace `tokenizer.json`.

### `M12` — `lib/nn/llm` Multi-Family LLM Runtime & `.safetensors` Checkpointing
- **Files:** `llm_config{_sig,}.sml`, `llm_kv_cache{_sig,}.sml`, `llm_sampler{_sig,}.sml`, `llm_runtime{_sig,}.sml`, `nn_checkpoint{_sig,}.sml`.
- **Gate:** Synthetic weight forward & KV-cached autoregressive decode parity (prefill == token-by-token KV-cache) for Llama 1/2/3, Mistral (sliding window), Qwen2 (QKV bias), Gemma 2 (soft-capping + GeGLU + pre/post norms), Phi-3, GPT-2, and Mixtral-MoE; loading identical synthetic models from both `.gguf` and HuggingFace `.safetensors` + `config.json`; `LlmKvCache` FP32/FP16/Q8\_0 accuracy; all samplers deterministic under `Random.gen`; `.safetensors` + JSON training checkpoint round-trip.

### `M13`–`M19` — Suites, 16 MiB Bomb Proof, `nnconf`, Examples, REPL, Wiring & Sign-Off
- Execute milestones `M13`–`M19` as specified in the Milestone DAG and Verification Checklist above.

---

## Repository Wiring & Verification Checklist (`M18`–`M19`)

- **`Makefile`:**
  - Add `autograd`, `nn`, `nn/onnx`, `nn/llm` to `REPL_LIBS`.
  - Add `DOCS_AUTOGRAD`, `DOCS_NN`, `DOCS_NN_ONNX`, `DOCS_NN_LLM` targets and `--library-docs`/`--library-page` entries in `DOCS_OVERVIEW` (introducing canonical `Area: Machine learning and AI` in `docs/lib/README.md`).
  - Add `tests/runner/nnconf.sml` to `EXTERNAL_SRCS` and `--library autograd --library nn --library nn/onnx --library nn/llm` to `bin/rune-external`.
- **`tests/runner/tools.sml`:** Register `"autograd"`, `"nn"`, `"nn/onnx"`, `"nn/llm"` in the library dependency map and `replLibs`; wire `lib-nn-bomb-bound` (`tests/runner/nn-bomb-bound.sml`); register all unit/property suites under `tests/lib/{autograd,nn,nn-onnx,nn-llm}/`.
- **`tests/runner/components.tsv`:** Map `lib/autograd/*`, `tests/lib/autograd/*`, `lib/nn/*`, `tests/lib/nn/*`, `lib/nn/onnx/*`, `tests/lib/nn-onnx/*`, `lib/nn/llm/*`, `tests/lib/nn-llm/*`, `examples/nn/*`, `tests/runner/nn*`.
- **`tests/runner/exampleprojects.sml`:** Register all 6 `examples/nn/*.build` projects as `RuneOnly`.
- **`AGENTS.md`:** Document `lib/autograd`, `lib/nn`, `lib/nn/onnx`, `lib/nn/llm`, `examples/nn/`, and `nnconf` under the Rune-only library policy (`libhosts.sml` untouched).
- **Final Verification Gates** (executed under WSL2 `systemd-run --user --scope -p MemoryHigh=18G -p MemoryMax=22G -p MemorySwapMax=4G` with `-j 6`):
  - `make docs && make check-docs`
  - `bin/rune-test run --level milestone --component tensor --component autograd --component nn --changed`
  - `bin/rune-test run 'lib/nn/@bomb-bound'`
  - `bin/rune-test run 'repl/library_autograd' 'repl/library_nn'`
  - `bin/rune-external tensorconf --require-oracles`
  - `bin/rune-external nnconf --no-oracle`
  - `bin/rune-external nnconf --require-oracles`

---

## References

- **Rune Codebase & Plans:** `docs/plans/lib/missing1.md` (`CAP-A052`, `CAP-A056`), `docs/plans/lib/tensor.md`, `docs/plans/math/math.md`, `docs/plans/lib/gis.md` (`GisProtoWire`), `lib/tensor/tensor_sig.sml`, `lib/tensor/blas_sig.sml`, `lib/tensor/lapack_sig.sml`, `lib/tensor/io/tensor_safetensors_sig.sml`, `lib/math/special_sig.sml`, `lib/math/optimize_sig.sml`.
- **Automatic Differentiation & Differentiable Linear Algebra:**
  - Griewank & Walther (2008), *Evaluating Derivatives: Principles and Techniques of Algorithmic Differentiation* (2nd ed., SIAM).
  - Baydin, Pearlmutter, Radul & Siskind (2018), *Automatic Differentiation in Machine Learning: a Survey* (JMLR).
  - Fike & Alonso (2011), *The Development of Hyper-Dual Numbers for Exact Second-Derivative Calculations* (AIAA).
  - Giles (2008), *Collected Matrix Derivative Results for Forward and Reverse Mode Algorithmic Differentiation*.
  - Murray (2016), *Differentiation of the Cholesky Decomposition* (arXiv:1602.07527); Townsend (2016), *Differentiating the Singular Value Decomposition*; Seeger, Hetzel, Dai, Meissner & Lawrence (2019), *Auto-Differentiating Linear Algebra*.
  - Chen, Xu, Zhang & Guestrin (2016), *Training Deep Nets with Sublinear Memory Cost* (gradient checkpointing).
- **Deep Learning, Attention, Optimizers & Losses:**
  - Vaswani et al. (2017), *Attention Is All You Need*; Ainslie et al. (2023), *GQA: Training Generalized Multi-Query Transformer Models*; Su et al. (2021), *RoFormer: Enhanced Transformer with Rotary Position Embedding*; Peng et al. (2023), *YaRN: Efficient Context Window Extension of Large Language Models*; Press et al. (2022), *Train Short, Test Long (ALiBi)*.
  - Milakov & Gimelshein (2018), *Online normalizer calculation for softmax*; Dao, Fu, Ermon, Rudra & Ré (2022), *FlashAttention: Fast and Memory-Efficient Exact Attention with IO-Awareness*.
  - Hu et al. (2021), *LoRA: Low-Rank Adaptation of Large Language Models*.
  - Graves, Fernández, Gomez & Schmidhuber (2006), *Connectionist Temporal Classification*.
  - Loshchilov & Hutter (2019), *Decoupled Weight Decay Regularization (AdamW)*; Chen et al. (2023), *Symbolic Discovery of Optimization Algorithms (Lion)*; Jordan et al. (2024), *Muon: An optimizer for hidden layers in neural networks*.
  - Basu et al. (2021), *Mirostat: A Neural Text Decoding Algorithm that Directly Controls Perplexity*; Nguyen et al. (2024), *Turning Up the Heat: Min-p Sampling*.
- **Model Formats, Quantization & Tokenization:**
  - ONNX Intermediate Representation Specification (IR v3–v10, Operators Opset 11–21, `onnx.proto3`) & Protocol Buffers Binary Wire Encoding.
  - GGML / `llama.cpp` GGUF v2/v3 Specification (`gguf.md`) and `ggml-common.h` Quantization Block Layouts (`Q4_0`–`Q8_1`, `Q2_K`–`Q8_K`, `IQ4_NL`/`IQ4_XS`, `TQ1_0`/`TQ2_0`).
  - HuggingFace `safetensors` Binary Format & `tokenizers` (`tokenizer.json`, Byte-Level BPE, SentencePiece Unigram Viterbi, WordPiece).
