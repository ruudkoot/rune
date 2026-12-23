(* Structured error categories and resource limits for lib/nlp/speech.

   Implements: SPEECH_ERROR *)
structure SpeechError :> SPEECH_ERROR =
struct
  datatype category =
      AudioFormat
    | ModelFormat
    | Quantization
    | SsmlSyntax
    | Phoneme
    | Decode
    | LimitExceeded
    | BackendError

  type limits = {
    maxAudioFrames : int,
    maxSampleRate : int,
    maxFftSize : int,
    maxModelBytes : int,
    maxTensors : int,
    maxSsmlDepth : int,
    maxBeamWidth : int,
    maxDecodeTokens : int
  }

  exception Error of {category : category, message : string}

  val defaults : limits = {
    maxAudioFrames = 28800000,
    maxSampleRate = 384000,
    maxFftSize = 65536,
    maxModelBytes = 536870912,
    maxTensors = 4096,
    maxSsmlDepth = 64,
    maxBeamWidth = 64,
    maxDecodeTokens = 4096
  }

  val strict : limits = {
    maxAudioFrames = 960000,
    maxSampleRate = 96000,
    maxFftSize = 8192,
    maxModelBytes = 4194304,
    maxTensors = 512,
    maxSsmlDepth = 16,
    maxBeamWidth = 16,
    maxDecodeTokens = 512
  }

  fun categoryToString (c : category) : string =
    case c of
      AudioFormat => "AudioFormat"
    | ModelFormat => "ModelFormat"
    | Quantization => "Quantization"
    | SsmlSyntax => "SsmlSyntax"
    | Phoneme => "Phoneme"
    | Decode => "Decode"
    | LimitExceeded => "LimitExceeded"
    | BackendError => "BackendError"

  fun format ({category, message} : {category : category, message : string}) : string =
    categoryToString category ^ ": " ^ message

  fun exnToString (Error info) = format info
    | exnToString ex = General.exnMessage ex

  fun fail (category : category, message : string) : 'a =
    raise Error {category = category, message = message}

  fun validateLimits (lim : limits) : unit =
    if #maxAudioFrames lim <= 0
       orelse #maxSampleRate lim <= 0
       orelse #maxFftSize lim <= 0
       orelse #maxModelBytes lim <= 0
       orelse #maxTensors lim <= 0
       orelse #maxSsmlDepth lim <= 0
       orelse #maxBeamWidth lim <= 0
       orelse #maxDecodeTokens lim <= 0
    then fail (LimitExceeded, "all speech resource limits must be positive")
    else ()

  fun checkCap (name : string, cap : int, actual : int) : unit =
    if actual < 0 orelse actual > cap then
      fail (
        LimitExceeded,
        name ^ " limit exceeded: " ^ Int.toString actual ^ " (cap " ^ Int.toString cap ^ ")"
      )
    else ()
end
