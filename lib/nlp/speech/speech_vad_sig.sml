(* Multi-feature adaptive voice activity detection (VAD) over `Audio.t`.

   Combines short-time energy, zero-crossing rate, Wiener spectral flatness,
   and an adaptive noise floor with onset/hangover hysteresis.

   Area: Machine learning, NLP, and vision

   See also: `SPEECH_ERROR`, `SPEECH_FEATURE`, `AUDIO` *)
signature SPEECH_VAD =
sig
  (* Configuration for multi-feature adaptive voice activity detection. *)
  type options = {
    frameMs : int,            (* Analysis frame length in milliseconds (`> 0`). *)
    hopMs : int,              (* Frame hop size in milliseconds (`> 0`). *)
    energyThresholdDb : real, (* Minimum dB margin above adaptive noise floor. *)
    flatnessMax : real,       (* Maximum Wiener spectral flatness (`0..1`) for speech frames. *)
    zcrMin : real,            (* Minimum zero-crossing rate (`0..1`) for active frames. *)
    zcrMax : real,            (* Maximum zero-crossing rate (`0..1`) before rejecting broadband hiss. *)
    onsetFrames : int,        (* Consecutive raw-active frames needed to enter speech state. *)
    hangoverFrames : int,     (* Trailing inactive frames held active before leaving speech state. *)
    minSpeechMs : int,        (* Minimum retained speech segment duration in milliseconds. *)
    minSilenceMs : int        (* Minimum silence gap in milliseconds before splitting segments. *)
  }

  (* Timestamped detected speech interval in seconds and sample frames. *)
  type segment = {
    startSec : real,     (* Segment start time in seconds. *)
    endSec : real,       (* Segment end time in seconds. *)
    startFrame : int,    (* Segment start sample index (`>= 0`). *)
    endFrame : int,      (* Segment exclusive end sample index. *)
    meanEnergyDb : real  (* Arithmetic mean frame energy in dBFS over the segment. *)
  }

  (* Default VAD parameters tuned for conversational speech (`30 ms` frame, `10 ms` hop).

     Example: `#frameMs SpeechVad.defaultOptions = 30 andalso #hopMs SpeechVad.defaultOptions = 10` *)
  val defaultOptions : options

  (* `frameMask opts audio` returns per-frame speech activity, hop duration in seconds, and frame dBFS energy.

     Raises: `SpeechError.Error` on invalid options or if `audio` exceeds resource limits. *)
  val frameMask : options -> Audio.t -> {
    active : bool vector,
    hopSec : real,
    frameEnergyDb : real vector
  }

  (* `detect opts audio` returns hysteresis-smoothed, merged timestamped speech segments.

     Raises: `SpeechError.Error` on invalid options or if `audio` exceeds resource limits.

     Example: `null (SpeechVad.detect SpeechVad.defaultOptions (Audio.silence {frames = 3200, sampleRate = 16000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved}))` *)
  val detect : options -> Audio.t -> segment list
end
