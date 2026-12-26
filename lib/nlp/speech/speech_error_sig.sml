(* Structured diagnostic error codes and exception shared across `lib/nlp/speech`
   and `lib/nn/whisper`.

   Area: Machine learning, NLP, and vision

   Equivalents: `NlpError`, `StatsError`, and `NnError`; Kaldi / Whisper /
   ONNX Runtime error status codes.

   See also: `SPEECH_LIMITS`, `SPEECH_FEATURE`, `SPEECH_VAD`, `NLP_ERROR` *)
signature SPEECH_ERROR =
sig
  (* Machine-readable classification of errors raised across `lib/nlp/speech` and `lib/nn/whisper`. *)
  datatype error_code =
      AudioFormat   (* Invalid sample rate, frame count, channel count, or FFT dimension. *)
    | ModelFormat   (* Corrupted or unsupported model file, header, or metadata. *)
    | Quantization  (* Unsupported or malformed tensor quantization block format. *)
    | SsmlSyntax    (* Malformed W3C SSML 1.1 markup or disallowed nesting. *)
    | Phoneme       (* Unknown phoneme symbol or invalid phonetic transcription. *)
    | Decode        (* Decoding failure, invalid token ID, or subtitle syntax error. *)
    | LimitExceeded (* Audio, FFT, tensor, or model size exceeded `SpeechLimits.t`. *)
    | BackendError  (* External or pluggable synthesis/recognition backend failure. *)

  (* Backwards-compatible alias for `error_code`. *)
  type category = error_code

  (* Structured diagnostic payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on format, limit, synthesis, or decoding errors in `lib/nlp/speech`. *)
  exception Error of info

  (* `codeToString c` returns the canonical constructor name of `c`.

     Example: `SpeechError.codeToString SpeechError.LimitExceeded = "LimitExceeded"` *)
  val codeToString : error_code -> string

  (* `categoryToString c` is a backwards-compatible alias for `codeToString c`. *)
  val categoryToString : category -> string

  (* `format err` renders `{code, message}` as `"[<codeToString>] <message>"`.

     Example: `SpeechError.format {code = SpeechError.AudioFormat, message = "bad rate"} = "[AudioFormat] bad rate"` *)
  val format : info -> string

  (* `exnToString ex` formats `Error` payloads via `format` and other exceptions via `General.exnMessage`.

     Example: `SpeechError.exnToString (SpeechError.Error {code = SpeechError.Decode, message = "eof"}) = "[Decode] eof"` *)
  val exnToString : exn -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `SpeechError.Error` always. *)
  val fail : error_code * string -> 'a
end
