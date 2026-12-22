# Tensor I/O & Bridges

<!-- Area: Mathematics, time, and finance -->

Multi-array NumPy `.npz` archives (`TensorNpz`), HuggingFace `.safetensors`
serialization (`TensorSafetensors`), and lossless cross-library bridges
(`TensorBridge`) connecting `lib/tensor` to `lib/image`, `lib/audio`,
`lib/relation` (`RelCol`), and `lib/realinf` (`RealBall`, `ComplexBall`,
`BallLinAlg`).

All codecs enforce `TensorError.limits` pre-allocation bounds against
shape-overflow, ZIP-bomb, and header-bomb payloads.
