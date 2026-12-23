(* Acoustic DSP transforms, Whisper-exact log-Mel spectrograms, MFCCs, YIN F0
   pitch tracking, and Levinson-Durbin LPC/formant estimation over `Audio.t`
   and `Tensor.t`.

   Area: Machine learning, NLP, and vision

   See also: `SPEECH_ERROR`, `SPEECH_VAD`, `AUDIO`, `TENSOR` *)
signature SPEECH_FEATURE =
sig
  (* Analysis and synthesis window function shapes. *)
  datatype window_kind =
      Hann     (* Periodic raised-cosine Hann window. *)
    | Hamming  (* Periodic Hamming window (`0.54 - 0.46 cos`). *)
    | Blackman (* Periodic 3-term Blackman window. *)
    | Povey    (* Kaldi Povey window (`Hann(n)^0.85`). *)
    | Rect     (* Rectangular unit boxcar window. *)

  (* Frequency warping scale for Mel filterbanks. *)
  datatype mel_scale =
      Slaney (* Auditory Toolbox / librosa / Whisper linear-log Mel scale with area normalization. *)
    | Htk    (* HTK logarithmic Mel scale (`2595 * log10(1 + f / 700)`) with unit peak filters. *)

  (* `window (kind, n)` computes a length-`n` periodic DSP window vector.

     Raises: `SpeechError.Error` if `n <= 0` or `n > #maxFftSize SpeechError.defaults`.

     Example: `Vector.length (SpeechFeature.window (SpeechFeature.Hann, 8)) = 8` *)
  val window : window_kind * int -> real vector

  (* `melFilterbank cfg` constructs an `[nMels, nFft div 2 + 1]` Mel filterbank matrix.

     Raises: `SpeechError.Error` on invalid dimensions, sample rate, or frequency bounds.

     Example: `Tensor.shape (SpeechFeature.melFilterbank {nFft = 400, nMels = 80, sampleRate = 16000, fmin = 0.0, fmax = 8000.0, scale = SpeechFeature.Slaney}) = [80, 201]` *)
  val melFilterbank : {
    nFft : int,
    nMels : int,
    sampleRate : int,
    fmin : real,
    fmax : real,
    scale : mel_scale
  } -> real Tensor.t

  (* `fft x` computes the 1-D discrete Fourier transform along the last axis of `x`.

     Supports arbitrary positive lengths via radix-2 Cooley-Tukey and Bluestein's algorithm.

     Raises: `SpeechError.Error` if `x` is 0-D, empty on the last axis, or exceeds `maxFftSize`.

     Example: `Tensor.shape (SpeechFeature.fft (Tensor.zeros TensorDtype.c128 [16])) = [16]` *)
  val fft : TensorDtype.complex128 Tensor.t -> TensorDtype.complex128 Tensor.t

  (* `ifft x` computes the normalized inverse discrete Fourier transform along the last axis of `x`.

     Raises: `SpeechError.Error` if `x` is 0-D, empty on the last axis, or exceeds `maxFftSize`. *)
  val ifft : TensorDtype.complex128 Tensor.t -> TensorDtype.complex128 Tensor.t

  (* `rfft x` computes the real-input DFT along the last axis, returning `[..., N div 2 + 1]`.

     Raises: `SpeechError.Error` if `x` is 0-D, empty on the last axis, or exceeds `maxFftSize`.

     Example: `Tensor.shape (SpeechFeature.rfft (Tensor.zeros TensorDtype.f64 [10])) = [6]` *)
  val rfft : real Tensor.t -> TensorDtype.complex128 Tensor.t

  (* `irfft n x` inverts a Hermitian half-spectrum `x` along the last axis to real length `n`.

     Raises: `SpeechError.Error` if `n <= 0`, `n > maxFftSize`, or `dim (x, ~1) <> n div 2 + 1`.

     Example: `Tensor.shape (SpeechFeature.irfft 10 (Tensor.zeros TensorDtype.c128 [6])) = [10]` *)
  val irfft : int -> TensorDtype.complex128 Tensor.t -> real Tensor.t

  (* `stft cfg audio` computes the `[nFft div 2 + 1, nFrames]` STFT of `audio`.

     Multi-channel clips are mixed down to mono before framing.

     Raises: `SpeechError.Error` on invalid STFT parameters or exceeded resource limits. *)
  val stft : {
    nFft : int,
    hopLength : int,
    winLength : int,
    window : window_kind,
    center : bool
  } -> Audio.t -> TensorDtype.complex128 Tensor.t

  (* `stftWithLimits lim cfg audio` runs `stft cfg audio` under explicit resource bounds `lim`.

     Raises: `SpeechError.Error` on invalid STFT parameters or exceeded `lim` caps. *)
  val stftWithLimits : SpeechError.limits -> {
    nFft : int,
    hopLength : int,
    winLength : int,
    window : window_kind,
    center : bool
  } -> Audio.t -> TensorDtype.complex128 Tensor.t

  (* `istft cfg spec` reconstructs mono `Audio.t` via COLA overlap-add inverse STFT.

     Raises: `SpeechError.Error` if `spec` is not `[nFreqs, nFrames]` or parameters are invalid. *)
  val istft : {
    hopLength : int,
    winLength : int,
    window : window_kind,
    sampleRate : int,
    center : bool
  } -> TensorDtype.complex128 Tensor.t -> Audio.t

  (* `griffinLim cfg mag` reconstructs mono `Audio.t` from magnitude spectrogram `mag`.

     Uses deterministic Fast Griffin-Lim phase reconstruction seeded by `seed`.

     Raises: `SpeechError.Error` if `mag` shape or reconstruction parameters are invalid. *)
  val griffinLim : {
    nIter : int,
    hopLength : int,
    winLength : int,
    window : window_kind,
    sampleRate : int,
    seed : Word64.word
  } -> real Tensor.t -> Audio.t

  (* `whisperLogMel {nMels} audio` computes Whisper-exact `[nMels, 3000]` float32 log-Mel features.

     Resamples to 16 kHz mono, pads/trims to 30 s, and applies 400-pt Hann STFT at hop 160.

     Raises: `SpeechError.Error` if `nMels <= 0` or `audio` exceeds resource limits. *)
  val whisperLogMel : {nMels : int} -> Audio.t -> Real32.real Tensor.t

  (* `whisperLogMelWithLimits lim {nMels} audio` runs `whisperLogMel` enforcing `lim`.

     Raises: `SpeechError.Error` if `nMels <= 0` or `audio` exceeds `lim`. *)
  val whisperLogMelWithLimits : SpeechError.limits -> {nMels : int} -> Audio.t -> Real32.real Tensor.t

  (* `mfcc cfg audio` computes `[nMfcc, nFrames]` (or `[3 * nMfcc, nFrames]`) MFCC features.

     Supports HTK/Slaney Mel scales, sinusoidal liftering, CMVN, and delta/delta-delta features.

     Raises: `SpeechError.Error` on invalid MFCC parameters or exceeded resource limits. *)
  val mfcc : {
    nMels : int,
    nMfcc : int,
    nFft : int,
    hopLength : int,
    scale : mel_scale,
    lifter : real,
    deltas : bool,
    cmvn : bool
  } -> Audio.t -> real Tensor.t

  (* `pitchYin cfg audio` estimates per-frame fundamental frequency `f0Hz` and `voiced` flags via YIN.

     Raises: `SpeechError.Error` if `frameLength`, `hopLength`, `fmin`, `fmax`, or `threshold` is invalid. *)
  val pitchYin : {
    frameLength : int,
    hopLength : int,
    fmin : real,
    fmax : real,
    threshold : real
  } -> Audio.t -> {f0Hz : real vector, voiced : bool vector}

  (* `lpc {order} frame` solves Levinson-Durbin autocorrelation LPC of order `order`.

     Returns `[a1, ..., ap]` for `A(z) = 1 + sum a_k z^-k` and residual `gain = sqrt(E_p)`.

     Raises: `SpeechError.Error` if `order < 1` or `Vector.length frame <= order`.

     Example: `Vector.length (#coeffs (SpeechFeature.lpc {order = 4} (Vector.fromList [1.0, 0.5, 0.2, ~0.1, 0.0, 0.1]))) = 4` *)
  val lpc : {order : int} -> real vector -> {coeffs : real vector, gain : real}

  (* `formants {sampleRate, order} frame` extracts sorted `{freqHz, bandwidthHz}` formant poles from LPC roots.

     Raises: `SpeechError.Error` if `sampleRate <= 0`, `order < 2`, or `Vector.length frame <= order`. *)
  val formants : {sampleRate : int, order : int} -> real vector -> {freqHz : real, bandwidthHz : real} list
end
