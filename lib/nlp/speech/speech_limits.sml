(* Pre-allocation and decoding resource bounds shared across `lib/nlp/speech`
   and `lib/nn/whisper`.

   Implements: SPEECH_LIMITS *)
structure SpeechLimits :> SPEECH_LIMITS =
struct
  type t = {
    maxAudioFrames : int,
    maxSampleRate : int,
    maxFftSize : int,
    maxModelBytes : IntInf.int,
    maxTensors : int,
    maxSsmlDepth : int,
    maxBeamWidth : int,
    maxDecodeTokens : int
  }

  type limits = t

  val default : t = {
    maxAudioFrames = 28800000,
    maxSampleRate = 384000,
    maxFftSize = 65536,
    maxModelBytes = IntInf.fromInt 536870912,
    maxTensors = 4096,
    maxSsmlDepth = 64,
    maxBeamWidth = 64,
    maxDecodeTokens = 4096
  }

  val strict : t = {
    maxAudioFrames = 960000,
    maxSampleRate = 96000,
    maxFftSize = 8192,
    maxModelBytes = IntInf.fromInt 4194304,
    maxTensors = 512,
    maxSsmlDepth = 16,
    maxBeamWidth = 16,
    maxDecodeTokens = 512
  }

  val maxInt31 : int =
    case Int.maxInt of
      SOME m => Int.min (m, 1073741823)
    | NONE => 1073741823

  val unlimited : t = {
    maxAudioFrames = maxInt31,
    maxSampleRate = maxInt31,
    maxFftSize = maxInt31,
    maxModelBytes = IntInf.* (IntInf.fromInt 4096, IntInf.fromInt 1048576),
    maxTensors = maxInt31,
    maxSsmlDepth = maxInt31,
    maxBeamWidth = maxInt31,
    maxDecodeTokens = maxInt31
  }

  fun validate (lim : t) : unit =
    if #maxAudioFrames lim <= 0
       orelse #maxSampleRate lim <= 0
       orelse #maxFftSize lim <= 0
       orelse IntInf.<= (#maxModelBytes lim, IntInf.fromInt 0)
       orelse #maxTensors lim <= 0
       orelse #maxSsmlDepth lim <= 0
       orelse #maxBeamWidth lim <= 0
       orelse #maxDecodeTokens lim <= 0
    then SpeechError.fail (SpeechError.LimitExceeded, "all speech resource limits must be positive")
    else ()

  fun checkCap (name : string, cap : int, actual : int) : unit =
    if actual < 0 orelse actual > cap then
      SpeechError.fail (
        SpeechError.LimitExceeded,
        name ^ " limit exceeded: " ^ Int.toString actual ^ " (cap " ^ Int.toString cap ^ ")"
      )
    else ()

  fun checkCapInf (name : string, cap : IntInf.int, actual : IntInf.int) : unit =
    if IntInf.< (actual, IntInf.fromInt 0) orelse IntInf.> (actual, cap) then
      SpeechError.fail (
        SpeechError.LimitExceeded,
        name ^ " limit exceeded: " ^ IntInf.toString actual ^ " (cap " ^ IntInf.toString cap ^ ")"
      )
    else ()
end
