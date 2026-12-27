(* Structured diagnostic error codes and exception for `lib/nlp/speech` and
   `lib/nn/whisper`.

   Implements: SPEECH_ERROR *)
structure SpeechError :> SPEECH_ERROR =
struct
  datatype error_code =
      AudioFormat
    | ModelFormat
    | Quantization
    | SsmlSyntax
    | Phoneme
    | Decode
    | LimitExceeded
    | BackendError

  type category = error_code

  type info = {code : error_code, message : string}

  exception Error of info

  fun codeToString (c : error_code) : string =
    case c of
      AudioFormat => "AudioFormat"
    | ModelFormat => "ModelFormat"
    | Quantization => "Quantization"
    | SsmlSyntax => "SsmlSyntax"
    | Phoneme => "Phoneme"
    | Decode => "Decode"
    | LimitExceeded => "LimitExceeded"
    | BackendError => "BackendError"

  val categoryToString = codeToString

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun exnToString (Error info) = format info
    | exnToString ex = General.exnMessage ex

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
