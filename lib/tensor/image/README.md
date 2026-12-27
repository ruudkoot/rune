# Tensor Image Bridges

<!-- Area: Numerical computing and statistics -->

Lossless bridge (`TensorImage`) between `lib/tensor` (`Tensor.u8`,
`Tensor.f32`, `Tensor.f64`) and `lib/image` (`Image.t`), supporting
`[H, W, C]` (`Hwc`) and `[C, H, W]` (`Chw`) axis orders, `Bgra8` channel
reordering, and `Indexed8` palette expansion.
