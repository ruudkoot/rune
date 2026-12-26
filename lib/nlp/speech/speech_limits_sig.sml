(* Pre-allocation and decoding resource bounds shared across `lib/nlp/speech`
   and `lib/nn/whisper` to guard against oversized audio, STFT, SSML, and
   model bombs.

   Area: Machine learning, NLP, and vision

   Equivalents: `NlpLimits`, `NnLimits`, and `FftLimits` resource guards;
   `whisper.cpp` / ONNX Runtime deserialization bounds.

   See also: `SPEECH_ERROR`, `NLP_LIMITS` *)
signature SPEECH_LIMITS =
sig
  (* Adversarial resource caps enforced before large audio, SSML, or model allocations. *)
  type t = {
    maxAudioFrames : int,     (* Maximum audio sample frames per channel. *)
    maxSampleRate : int,      (* Maximum allowed sample rate in Hz. *)
    maxFftSize : int,         (* Maximum FFT/STFT window size in samples. *)
    maxModelBytes : IntInf.int, (* Maximum neural/acoustic model, ARPA, or subtitle payload in bytes. *)
    maxTensors : int,         (* Maximum number of tensors in a loaded model. *)
    maxSsmlDepth : int,       (* Maximum XML element nesting depth in SSML. *)
    maxBeamWidth : int,       (* Maximum beam width for CTC or Whisper decoding. *)
    maxDecodeTokens : int     (* Maximum output tokens or subtitle segments per utterance. *)
  }

  (* Backwards-compatible alias for `t`. *)
  type limits = t

  (* Production defaults handling 30s-10min audio and Whisper models safely.

     Example: `#maxFftSize SpeechLimits.default >= 16384` *)
  val default : t

  (* Tighter limits intended for untrusted inputs and adversarial bomb tests in 16 MiB heaps.

     Example: `#maxFftSize SpeechLimits.strict < #maxFftSize SpeechLimits.default` *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale speech workloads. *)
  val unlimited : t

  (* `validate lim` checks that every cap in `lim` is strictly positive (`> 0`).

     Raises: `SpeechError.Error` with `LimitExceeded` if any cap is `<= 0`.

     Example: `SpeechLimits.validate SpeechLimits.default = ()` *)
  val validate : t -> unit

  (* `checkCap (name, cap, actual)` verifies that `0 <= actual andalso actual <= cap`.

     Raises: `SpeechError.Error` with `LimitExceeded` when `actual` is negative or exceeds `cap`.

     Example: `SpeechLimits.checkCap ("fft", 4096, 400) = ()` *)
  val checkCap : string * int * int -> unit

  (* `checkCapInf (name, cap, actual)` verifies that `0 <= actual andalso actual <= cap` at `IntInf.int` precision.

     Raises: `SpeechError.Error` with `LimitExceeded` when `actual` is negative or exceeds `cap`.

     Example: `SpeechLimits.checkCapInf ("modelBytes", IntInf.fromInt 4096, IntInf.fromInt 400) = ()` *)
  val checkCapInf : string * IntInf.int * IntInf.int -> unit
end
