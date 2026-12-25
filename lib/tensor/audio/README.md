# Tensor Audio Bridges

<!-- Area: Mathematics, time, and finance -->

Lossless bridge (`TensorAudio`) between `lib/tensor` (`Tensor.f64`,
`Tensor.f32`) and `lib/audio` (`Audio.t`), preserving `Audio.Interleaved`
(`[frames, ch]`) and `Audio.Planar` (`[ch, frames]`) sample layouts.
