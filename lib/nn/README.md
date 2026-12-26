# Neural Networks

<!-- Area: Machine learning and NLP -->

Pure Standard ML deep learning foundations, differentiable neural-network
layers, attention and Transformer stacks, LoRA fine-tuning, losses, Optax-style
optimizers, quantization, data loaders, and training loops.

## Modules

- `NnError` (`NN_ERROR`), `NnLimits` (`NN_LIMITS`) -- structured neural-network
  error codes and pre-allocation resource bounds across ONNX, GGUF, tokenizers,
  and LLM runtimes.
- `NnBackend` (`NN_BACKEND`), `NnOps` (`NN_OPS`) -- pluggable accelerator hook
  registry (`conv2dForward`, `sdpaForward`, `qgemv`, `qgemm`, `onnxEvalNode`)
  and pure tensor forward kernels (`relu`, `gelu`, `silu`, `sigmoid`, `softmax`,
  `linear`, `embedding`, `conv1d`, `conv2d`, `layerNorm`, `rmsNorm`,
  `groupNorm`, `rotaryEmbedding`, `sinusoidalPosEmb`,
  `scaledDotProductAttention`).
- `ParamTree` (`PARAM_TREE`), `NnInit` (`NN_INIT`), `NnContext` (`NN_CONTEXT`)
  -- immutable hierarchical parameter trees with dot-separated
  PyTorch/Safetensors keys, `Autograd` differentiation, and `.npy` directory
  checkpoints; deterministic Xavier, Kaiming, orthogonal QR, Dirac, and sparse
  initializers; and functional `Train`/`Eval` execution contexts with splittable
  PRNG state, AMP dtype policy, and dynamic `GradScaler`.
- `NnActivation` (`NN_ACTIVATION`), `NnLayer` (`NN_LAYER`), `NnConv` (`NN_CONV`),
  `NnNorm` (`NN_NORM`), `NnRnn` (`NN_RNN`), `NnAttention` (`NN_ATTENTION`),
  `NnTransformer` (`NN_TRANSFORMER`), `NnLora` (`NN_LORA`) -- differentiable
  activations (`SwiGLU`, `GeGLU`), composable `('a, 's) module` layers and
  activation checkpointing, 1-D/2-D/3-D convolutions and pooling,
  normalization layers (`BatchNorm1d`/`2d`, `LayerNorm`, `RMSNorm`, `GroupNorm`,
  `InstanceNorm`), recurrent cells and bidirectional sequence layers (`RNN`,
  `LSTM`, `GRU`), Flash-style tiled SDPA with MQA/GQA/RoPE/ALiBi/KV-cache,
  encoder/decoder Transformer stacks, and Low-Rank Adaptation (`LoRA`) layers.
- `NnLoss` (`NN_LOSS`), `NnOptim` (`NN_OPTIM`), `NnSched` (`NN_SCHED`),
  `NnQuant` (`NN_QUANT`), `NnData` (`NN_DATA`), `NnTrain` (`NN_TRAIN`),
  `NnRepl` (`NN_REPL`) -- MSE, L1, SmoothL1, Huber, BCE, CrossEntropy, KLDiv,
  CosineEmbedding, TripletMargin, Focal, and log-space CTC losses; Optax-style
  gradient transforms and optimizers (`SGD`, `Adam`, `AdamW`, `RMSprop`,
  `Adagrad`, `Adadelta`, `Lion`, `Muon`, `L-BFGS`, `ModelEma`); functional LR
  schedules and `ReduceLROnPlateau`; PTQ calibration and QAT straight-through
  quantization; `Dataset` and deterministic `DataLoader`; epoch/AMP training
  loops with early stopping and EMA; and `Compiler.addPrettyPrinter` REPL hooks.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
