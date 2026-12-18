# In-Memory Audio Containers, Format Conversion, and Resampling

<!-- Area: Audio and MIDI -->

Pure Standard ML '97 audio counterpart to `lib/image`: immutable unboxed strided
`Word8Vector.vector` audio clips (`Audio.t`), scoped mutable sample buffers
(`Audio.Buffer`), orthogonal sample formats (`U8`, `S8`, `S16`, `S24`,
`S24In32`, `S32`, `F32`, `F64`), interleaved and planar packing, arbitrary
channel counts with Microsoft `WAVEFORMATEXTENSIBLE` speaker masks, exact
`Rational.t` durations, peak/RMS/dBFS/SNR/PSNR metrics, sample-format conversion
with deterministic RPDF/TPDF/noise-shaped dithering and ITU-R BS.775 channel
remixing (`AudioConvert`), and polyphase Kaiser-windowed sinc sample-rate
conversion (`AudioResample`).

## Modules

- `Audio` (`AUDIO`) — Immutable strided audio clips, `Audio.Buffer`, $O(1)$ frame slicing, channel/packing transforms, and audio metrics.
- `AudioConvert` (`AUDIO_CONVERT`) — 64 sample-format conversions, deterministic dithering, ITU-R BS.775 channel remixing, gain/normalization/fading/mixing.
- `AudioResample` (`AUDIO_RESAMPLE`) — Zero-order, linear, cubic Hermite, and anti-aliased Kaiser-windowed sinc sample-rate conversion.
