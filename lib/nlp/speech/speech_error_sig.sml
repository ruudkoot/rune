(* Structured error categories and resource limits for `lib/nlp/speech`.

   Area: Machine learning, NLP, and vision

   See also: `SPEECH_FEATURE`, `SPEECH_VAD`, `NLP_ERROR` *)
signature SPEECH_ERROR =
sig
  (* Machine-readable classification of errors raised across `lib/nlp/speech`. *)
  datatype category =
      AudioFormat   (* Invalid sample rate, frame count, channel count, or FFT dimension. *)
    | ModelFormat   (* Corrupted or unsupported model file, header, or metadata. *)
    | Quantization  (* Unsupported or malformed tensor quantization block format. *)
    | SsmlSyntax    (* Malformed W3C SSML 1.1 markup or disallowed nesting. *)
    | Phoneme       (* Unknown phoneme symbol or invalid phonetic transcription. *)
    | Decode        (* Decoding failure, invalid token ID, or subtitle syntax error. *)
    | LimitExceeded (* Audio, FFT, tensor, or model size exceeded `limits`. *)
    | BackendError  (* External or pluggable synthesis/recognition backend failure. *)

  (* Adversarial resource caps enforced before large audio or model allocations. *)
  type limits = {
    maxAudioFrames : int,  (* Maximum audio sample frames per channel. *)
    maxSampleRate : int,   (* Maximum allowed sample rate in Hz. *)
    maxFftSize : int,      (* Maximum FFT/STFT window size in samples. *)
    maxModelBytes : int,   (* Maximum neural/acoustic model payload in bytes. *)
    maxTensors : int,      (* Maximum number of tensors in a loaded model. *)
    maxSsmlDepth : int,    (* Maximum XML element nesting depth in SSML. *)
    maxBeamWidth : int,    (* Maximum beam width for CTC or Whisper decoding. *)
    maxDecodeTokens : int  (* Maximum output tokens per utterance. *)
  }

  (* Raised on format, limit, synthesis, or decoding errors in `lib/nlp/speech`. *)
  exception Error of {category : category, message : string}

  (* Production defaults handling 30s-10min audio and Whisper models safely.

     Example: `#maxFftSize SpeechError.defaults >= 16384` *)
  val defaults : limits

  (* Tighter limits intended for untrusted inputs and adversarial bomb tests.

     Example: `#maxFftSize SpeechError.strict < #maxFftSize SpeechError.defaults` *)
  val strict : limits

  (* `categoryToString c` returns the canonical constructor name of `c`.

     Example: `SpeechError.categoryToString SpeechError.LimitExceeded = "LimitExceeded"` *)
  val categoryToString : category -> string

  (* `format err` renders `{category, message}` as a single-line human diagnostic.

     Example: `SpeechError.format {category = SpeechError.AudioFormat, message = "bad rate"} = "AudioFormat: bad rate"` *)
  val format : {category : category, message : string} -> string

  (* `exnToString ex` formats `Error` payloads via `format` and other exceptions via `General.exnMessage`.

     Example: `SpeechError.exnToString (SpeechError.Error {category = SpeechError.Decode, message = "eof"}) = "Decode: eof"` *)
  val exnToString : exn -> string

  (* `fail (cat, msg)` raises `Error {category = cat, message = msg}`.

     Raises: `SpeechError.Error` always. *)
  val fail : category * string -> 'a

  (* `validateLimits lim` checks that every cap in `lim` is strictly positive.

     Raises: `SpeechError.Error` when any cap is zero or negative.

     Example: `SpeechError.validateLimits SpeechError.defaults = ()` *)
  val validateLimits : limits -> unit

  (* `checkCap (name, cap, actual)` verifies that `0 <= actual andalso actual <= cap`.

     Raises: `SpeechError.Error` when `actual` is negative or exceeds `cap`.

     Example: `SpeechError.checkCap ("fft", 4096, 400) = ()` *)
  val checkCap : string * int * int -> unit
end
