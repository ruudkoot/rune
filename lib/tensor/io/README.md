# Tensor I/O & Containers

<!-- Area: Mathematics, time, and finance -->

NumPy `.npy` single-array codecs (`TensorNpy`), multi-array `.npz` archives
(`TensorNpz`), HuggingFace `.safetensors` serialization (`TensorSafetensors`),
and bomb-bounded single-file JSON + `.safetensors` containers (`TensorBundle`).

All codecs enforce `TensorError.limits` pre-allocation bounds against
shape-overflow, ZIP-bomb, and header-bomb payloads.
