(* Immutable unboxed strided audio buffers, scoped mutable sample buffers,
   orthogonal sample-format, packing, and speaker-layout descriptors, lossless
   discrete frame/channel operations, and signal quality metrics.

   Counterpart to `IMAGE`: each `Audio.t` stores samples in a contiguous unboxed
   `Word8Vector.vector` with explicit byte `offset` and `planeStride`, enabling
   O(1) zero-copy `sliceFrames` for `Interleaved` buffers and O(1) zero-copy
   `extractChannel` for `Planar` buffers. Multi-byte PCM and IEEE-754 formats
   are stored in little-endian byte order.

   Area: Audio and MIDI

   See also: `AUDIO_CONVERT`, `AUDIO_RESAMPLE`, `RATIONAL` *)
signature AUDIO =
sig
  (* ---- Types ---- *)

  (* An immutable, validated audio clip backed by an unboxed byte vector. *)
  type t

  (* Unboxed per-sample byte storage format (little-endian for multi-byte types). *)
  datatype sample_format =
      U8       (* 1-byte unsigned 8-bit PCM (`0..255`, silence `128`). *)
    | S8       (* 1-byte signed two's-complement 8-bit PCM (`~128..127`). *)
    | S16      (* 2-byte LE signed 16-bit PCM (`~32768..32767`). *)
    | S24      (* 3-byte LE packed signed 24-bit PCM (`~8388608..8388607`). *)
    | S24In32  (* 4-byte LE container with 24-bit MSB-aligned signed PCM (low byte `0`). *)
    | S32      (* 4-byte LE signed 32-bit PCM (`~2147483648..2147483647`). *)
    | F32      (* 4-byte LE IEEE-754 binary32 float (nominal `[-1.0, +1.0]`). *)
    | F64      (* 8-byte LE IEEE-754 binary64 double (nominal `[-1.0, +1.0]`). *)

  (* Channel sample arrangement in memory. *)
  datatype packing =
      Interleaved  (* Frame-major: `[f0c0, f0c1, ..., f1c0, f1c1, ...]`. *)
    | Planar       (* Channel-major: `[ch0: f0..f(N-1), ch1: f0..f(N-1), ...]`. *)

  (* Standard Microsoft `WAVEFORMATEXTENSIBLE` / ITU-R BS.2051 speaker positions. *)
  datatype speaker =
      FrontLeft | FrontRight | FrontCenter | LowFrequency
    | BackLeft | BackRight | FrontLeftOfCenter | FrontRightOfCenter
    | BackCenter | SideLeft | SideRight | TopCenter
    | TopFrontLeft | TopFrontCenter | TopFrontRight
    | TopBackLeft | TopBackCenter | TopBackRight
    | UnknownSpeaker

  (* Semantic channel configuration, supporting both speaker layouts and arbitrary discrete channel counts (`1..65535`). *)
  datatype channel_layout =
      Mono                           (* 1 channel (`FrontCenter`). *)
    | Stereo                         (* 2 channels (`FrontLeft`, `FrontRight`). *)
    | Quad                           (* 4 channels (`FL`, `FR`, `BL`, `BR`). *)
    | Surround51                     (* 6 channels (`FL`, `FR`, `FC`, `LFE`, `BL`, `BR`). *)
    | Surround51Side                 (* 6 channels (`FL`, `FR`, `FC`, `LFE`, `SL`, `SR`). *)
    | Surround71                     (* 8 channels (`FL`, `FR`, `FC`, `LFE`, `BL`, `BR`, `SL`, `SR`). *)
    | CustomSpeakers of speaker list (* Explicit speaker assignment list (`1..65535` channels). *)
    | Discrete of int                (* Unassigned discrete channels (`1..65535`). *)

  (* Contiguous half-open frame range `[start, start + length)`. *)
  type frame_range = {
    start : int,  (* First frame index (`>= 0`). *)
    length : int  (* Number of frames (`>= 0`). *)
  }

  (* Structured diagnostic categories carried by `AudioError`. *)
  datatype error_code =
      InvalidSampleRate     (* Sample rate is non-positive (`<= 0`). *)
    | InvalidChannelLayout  (* Channel count is `< 1` or `> 65535`. *)
    | InvalidFrameCount     (* Frame count or range length is negative or overflows. *)
    | InvalidStride         (* Plane stride is smaller than `frameCount * bytesPerSample`. *)
    | InvalidBufferSize     (* Backing buffer cannot cover the requested audio region. *)
    | IncompatibleSpec      (* Operation requires matching sample rate, format, or channel count. *)
    | OutOfBounds           (* Frame index, channel index, or range lies outside the clip. *)

  (* Raised on invalid audio descriptors, buffer lengths, strides, or coordinates. *)
  exception AudioError of {code : error_code, message : string}

  (* ---- Format, Layout, and Timing Queries ---- *)

  (* `frameCount a` returns the number of sample frames per channel in `a`.

     Example: `frameCount (silence {frames = 100, sampleRate = 48000, format = S16, layout = Stereo, packing = Interleaved}) = 100` *)
  val frameCount : t -> int

  (* `sampleRate a` returns the sampling frequency of `a` in Hertz (`> 0`). *)
  val sampleRate : t -> int

  (* `sampleFormat a` returns the unboxed `sample_format` of `a`. *)
  val sampleFormat : t -> sample_format

  (* `channelLayout a` returns the semantic `channel_layout` of `a`. *)
  val channelLayout : t -> channel_layout

  (* `channelCount a` returns the number of channels in `a` (`>= 1`). *)
  val channelCount : t -> int

  (* `packing a` returns `Interleaved` or `Planar`. *)
  val packing : t -> packing

  (* `bytesPerSample fmt` returns the byte width of one sample in `fmt` (`1`, `2`, `3`, `4`, or `8`).

     Example: `bytesPerSample U8 = 1 andalso bytesPerSample S24 = 3 andalso bytesPerSample F64 = 8` *)
  val bytesPerSample : sample_format -> int

  (* `bitsPerSample fmt` returns the valid bit depth of `fmt` (`8`, `16`, `24`, `32`, or `64`). *)
  val bitsPerSample : sample_format -> int

  (* `isFloatFormat fmt` is `true` for `F32` and `F64`, `false` for integer PCM formats. *)
  val isFloatFormat : sample_format -> bool

  (* `bytesPerFrame a` returns `channelCount a * bytesPerSample (sampleFormat a)`. *)
  val bytesPerFrame : t -> int

  (* `layoutChannelCount lay` returns the channel count described by `lay`. *)
  val layoutChannelCount : channel_layout -> int

  (* `speakersOf lay` returns the ordered speaker list of `lay`. *)
  val speakersOf : channel_layout -> speaker list

  (* `speakerMask lay` returns the 32-bit Microsoft `WAVEFORMATEXTENSIBLE` `dwChannelMask` for `lay` (`0w0` for `Discrete`).

     Example: `speakerMask Stereo = 0wx3 andalso speakerMask Surround51 = 0wx3F` *)
  val speakerMask : channel_layout -> Word32.word

  (* `layoutFromMask (channels, mask)` decodes a `WAVEFORMATEXTENSIBLE` `(channels, dwChannelMask)` pair into a `channel_layout`.

     Example: `layoutFromMask (6, 0wx3F) = Surround51 andalso layoutFromMask (2, 0wx3) = Stereo` *)
  val layoutFromMask : int * Word32.word -> channel_layout

  (* `defaultLayout channels` returns the standard speaker `channel_layout` for `channels` (`1..8`), or `Discrete channels` (`9..65535`).

     Raises: `AudioError` (`InvalidChannelLayout`) if `channels < 1` or `channels > 65535`.

     Example: `defaultLayout 1 = Mono andalso defaultLayout 2 = Stereo andalso defaultLayout 6 = Surround51` *)
  val defaultLayout : int -> channel_layout

  (* `isCompact a` is whether `a` starts at offset `0`, uses minimal stride, and fills its backing vector exactly. *)
  val isCompact : t -> bool

  (* `durationRational a` returns the exact clip duration in seconds as `frameCount / sampleRate`.

     Example: `durationRational (silence {frames = 44100, sampleRate = 44100, format = S16, layout = Mono, packing = Interleaved}) = Rational.one` *)
  val durationRational : t -> Rational.t

  (* `durationSeconds a` returns the clip duration in seconds as IEEE-754 `real`. *)
  val durationSeconds : t -> real

  (* `timeToFrame (sampleRate, sec)` converts seconds to the nearest non-negative frame index. *)
  val timeToFrame : int * real -> int

  (* `frameToTime (sampleRate, frame)` converts a frame index to seconds. *)
  val frameToTime : int * int -> real

  (* ---- Construction and Raw Byte Access ---- *)

  (* `silence {frames, sampleRate, format, layout, packing}` allocates a compact silent audio clip.

     Writes `0x80` bytes for `U8` and `0x00` bytes for all signed/float formats. *)
  val silence : {
    frames : int, sampleRate : int, format : sample_format,
    layout : channel_layout, packing : packing
  } -> t

  (* `fromBytes {frames, sampleRate, format, layout, packing, bytes}` builds a compact audio clip from raw bytes.

     Raises: `AudioError` if the descriptor or byte length is invalid. *)
  val fromBytes : {
    frames : int, sampleRate : int, format : sample_format,
    layout : channel_layout, packing : packing,
    bytes : Word8Vector.vector
  } -> t

  (* `fromStridedBytes {frames, offset, planeStride, sampleRate, format, layout, packing, bytes}` creates a zero-copy view over a strided buffer. *)
  val fromStridedBytes : {
    frames : int, offset : int, planeStride : int,
    sampleRate : int, format : sample_format,
    layout : channel_layout, packing : packing,
    bytes : Word8Vector.vector
  } -> t

  (* `rawBytes a` returns the backing byte vector, starting byte `offset`, and `planeStride` in O(1) without copying. *)
  val rawBytes : t -> {bytes : Word8Vector.vector, offset : int, planeStride : int}

  (* `toCompactBytes a` returns a tightly packed byte vector of `a` (O(1) when `isCompact a` holds). *)
  val toCompactBytes : t -> Word8Vector.vector

  (* `frameSlice (a, range)` returns a zero-copy byte slice of `range` for an `Interleaved` clip.

     Raises: `AudioError` if `a` is `Planar` or `range` is out of bounds. *)
  val frameSlice : t * frame_range -> Word8VectorSlice.slice

  (* `channelPlaneSlice (a, ch)` returns a zero-copy byte slice of channel `ch` for a `Planar` clip.

     Raises: `AudioError` if `a` is `Interleaved` or `ch` is out of bounds. *)
  val channelPlaneSlice : t * int -> Word8VectorSlice.slice

  (* ---- Sample Access and Pure Functional Traversal ---- *)

  (* `getSampleF64 (a, frame, ch)` reads sample `(frame, ch)` normalized to `real` (`[-1.0, +1.0]` nominal).

     Raises: `AudioError` (`OutOfBounds`) if `frame` or `ch` is out of bounds. *)
  val getSampleF64 : t * int * int -> real

  (* `getFrameF64 (a, frame)` reads all channel samples of `frame` as a `real vector`. *)
  val getFrameF64 : t * int -> real vector

  (* `getSampleS16 (a, frame, ch)` reads sample `(frame, ch)` quantized to signed 16-bit `int` (`~32768..32767`). *)
  val getSampleS16 : t * int * int -> int

  (* `tabulate {frames, sampleRate, format, layout, packing} f` builds a clip by evaluating `f (frame, ch)` for every sample. *)
  val tabulate : {
    frames : int, sampleRate : int, format : sample_format,
    layout : channel_layout, packing : packing
  } -> (int * int -> real) -> t

  (* `mapSamples f a` applies `f (frame, ch, sample)` to every sample, preserving all audio descriptors. *)
  val mapSamples : (int * int * real -> real) -> t -> t

  (* `foldFrames f init a` folds `f (frame, samplesVec, acc)` from frame `0` to `frameCount a - 1`. *)
  val foldFrames : (int * real vector * 'a -> 'a) -> 'a -> t -> 'a

  (* ---- Lossless Discrete Structural Operations ---- *)

  (* `sliceFrames (a, range)` returns a sub-clip covering `range` (O(1) zero-copy when `a` is `Interleaved`).

     Raises: `AudioError` (`OutOfBounds` or `InvalidFrameCount`) if `range` lies outside `a`. *)
  val sliceFrames : t * frame_range -> t

  (* `cropFrames (a, range)` copies `range` into a fresh compact audio clip. *)
  val cropFrames : t * frame_range -> t

  (* `concat clips` concatenates a non-empty list of clips sharing sample rate, format, and channel layout.

     Raises: `AudioError` if `clips` is empty or specs differ. *)
  val concat : t list -> t

  (* `reverse a` reverses frame order losslessly on raw sample bytes. *)
  val reverse : t -> t

  (* `extractChannel (a, ch)` extracts channel `ch` as a `Mono` clip (O(1) zero-copy when `a` is `Planar`). *)
  val extractChannel : t * int -> t

  (* `splitChannels a` splits an N-channel clip into a vector of N `Mono` clips. *)
  val splitChannels : t -> t vector

  (* `mergeChannels {layout, channels}` merges matching single-channel clips into one multi-channel clip. *)
  val mergeChannels : {layout : channel_layout, channels : t list} -> t

  (* `repack p a` losslessly converts `a` between `Interleaved` and `Planar` packing. *)
  val repack : packing -> t -> t

  (* `retagSampleRate rate a` returns a zero-copy view of `a` retagged with sample rate `rate`. *)
  val retagSampleRate : int -> t -> t

  (* `retagChannelLayout lay a` returns a zero-copy view of `a` retagged with same-count layout `lay`. *)
  val retagChannelLayout : channel_layout -> t -> t

  (* ---- Signal Metrics ---- *)

  (* `peakAmplitude a` returns the maximum absolute sample amplitude across all frames and channels (`0.0` if empty). *)
  val peakAmplitude : t -> real

  (* `peakDbfs a` returns `20 * log10(peakAmplitude a)` (`Real.negInf` for digital silence). *)
  val peakDbfs : t -> real

  (* `rms a` returns the root-mean-square amplitude across all samples (`0.0` if empty). *)
  val rms : t -> real

  (* `rmsDbfs a` returns `20 * log10(rms a)` (`Real.negInf` for digital silence). *)
  val rmsDbfs : t -> real

  (* `dcOffset (a, ch)` returns the arithmetic mean of samples in channel `ch`. *)
  val dcOffset : t * int -> real

  (* `isSilent {threshold} a` returns `true` iff `peakAmplitude a <= threshold`. *)
  val isSilent : {threshold : real} -> t -> bool

  (* `clippedCount a` counts samples whose absolute magnitude reaches or exceeds `1.0` (or integer min/max full scale). *)
  val clippedCount : t -> int

  (* `snrDb (reference, test)` computes Signal-to-Noise Ratio in dB between two same-length, same-channel clips (`Real.posInf` if identical). *)
  val snrDb : t * t -> real

  (* `psnrDb (reference, test)` computes Peak Signal-to-Noise Ratio in dB relative to full scale `1.0` (`Real.posInf` if identical). *)
  val psnrDb : t * t -> real

  (* `maxSampleDiffF64 (a, b)` returns the maximum absolute normalized sample difference between two same-length, same-channel clips. *)
  val maxSampleDiffF64 : t * t -> real

  (* ---- Scoped Mutable Sample Buffer ---- *)

  (* Scoped mutable audio buffer backed by `Word8Array.array` for synthesis, mixing, and codec decoding. *)
  structure Buffer :
  sig
    (* A mutable, compactly packed audio sample buffer. *)
    type buffer

    (* `create {frames, sampleRate, format, layout, packing}` allocates a silent mutable audio buffer. *)
    val create : {
      frames : int, sampleRate : int, format : sample_format,
      layout : channel_layout, packing : packing
    } -> buffer

    (* `fromAudio a` copies the active samples of `a` into a fresh compact mutable buffer. *)
    val fromAudio : t -> buffer

    (* `withBuffer spec f` allocates a fresh mutable silent buffer for `spec`, invokes `f`, and returns the resulting compact immutable `Audio.t`.

       Example: `let val a = withBuffer {frames = 4, sampleRate = 48000, format = S16, layout = Mono, packing = Interleaved} (fn b => setSampleF64 (b, 0, 0, 0.5)) in Audio.frameCount a = 4 end` *)
    val withBuffer : {
      frames : int, sampleRate : int, format : sample_format,
      layout : channel_layout, packing : packing
    } -> (buffer -> unit) -> t

    (* `snapshot buf` copies `buf` into an immutable `Audio.t` while leaving `buf` writable. *)
    val snapshot : buffer -> t

    (* `frameCount buf` returns the number of frames in `buf`. *)
    val frameCount : buffer -> int

    (* `sampleRate buf` returns the sample rate of `buf` in Hertz. *)
    val sampleRate : buffer -> int

    (* `sampleFormat buf` returns the `sample_format` of `buf`. *)
    val sampleFormat : buffer -> sample_format

    (* `channelLayout buf` returns the `channel_layout` of `buf`. *)
    val channelLayout : buffer -> channel_layout

    (* `channelCount buf` returns the channel count of `buf`. *)
    val channelCount : buffer -> int

    (* `packing buf` returns the `packing` of `buf`. *)
    val packing : buffer -> packing

    (* `rawArray buf` returns the backing `Word8Array.array`, byte `offset`, and `planeStride` in O(1). *)
    val rawArray : buffer -> {bytes : Word8Array.array, offset : int, planeStride : int}

    (* `getSampleF64 (buf, frame, ch)` reads sample `(frame, ch)` from `buf` as `real`. *)
    val getSampleF64 : buffer * int * int -> real

    (* `setSampleF64 (buf, frame, ch, x)` writes normalized sample `x` to `(frame, ch)` of `buf`. *)
    val setSampleF64 : buffer * int * int * real -> unit

    (* `getSampleS16 (buf, frame, ch)` reads sample `(frame, ch)` as signed 16-bit `int`. *)
    val getSampleS16 : buffer * int * int -> int

    (* `setSampleS16 (buf, frame, ch, s)` writes signed 16-bit sample `s` (`~32768..32767`) to `(frame, ch)`. *)
    val setSampleS16 : buffer * int * int * int -> unit

    (* `fillSilence buf` resets every sample in `buf` to digital silence. *)
    val fillSilence : buffer -> unit

    (* `copyFrameRangeFrom (buf, dstStart, slice)` copies raw interleaved frame bytes into `buf` starting at frame `dstStart`. *)
    val copyFrameRangeFrom : buffer * int * Word8VectorSlice.slice -> unit

    (* `mixInto {dst, dstFrame, gain, src}` additively mixes `src * gain` into `dst` starting at `dstFrame`.

       Raises: `AudioError` (`IncompatibleSpec`) if `src` and `dst` have differing sample rates or channel counts. *)
    val mixInto : {dst : buffer, dstFrame : int, gain : real, src : t} -> unit
  end
end
