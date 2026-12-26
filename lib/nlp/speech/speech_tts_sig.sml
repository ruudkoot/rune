(* Pure-SML Klatt (1980) cascade/parallel formant TTS, TD-PSOLA diphone
   concatenative synthesis, SSML rendering, and pluggable TTS backend registry.

   Area: Machine learning, NLP, and vision

   See also: `SPEECH_PHONEME`, `SPEECH_G2P`, `SPEECH_SSML`, `AUDIO` *)
signature SPEECH_TTS =
sig
  (* Acoustic voice and prosody synthesis configuration. *)
  type voice_params = {
    sampleRate : int,    (* Output sample rate in Hz (`8000..48000`, default `16000`). *)
    basePitchHz : real,  (* Baseline fundamental frequency F0 in Hz (`40.0..500.0`). *)
    speakingRate : real, (* Speaking rate multiplier (`1.0` = normal, `> 1.0` faster). *)
    pitchRange : real,   (* F0 intonation excursion multiplier (`>= 0.0`, `1.0` = normal). *)
    breathiness : real,  (* Glottal aspiration mixing factor in `[0.0, 1.0]`. *)
    roughness : real     (* Glottal cycle jitter/shimmer factor in `[0.0, 1.0]`. *)
  }

  (* Pluggable external or neural TTS backend hook. *)
  type tts_backend = {
    name : string,
    synthesize : voice_params -> string -> Audio.t option
  }

  (* Recorded or synthesized diphone unit with pitch-epoch marks for TD-PSOLA. *)
  type diphone_unit = {
    leftIpa : string,
    rightIpa : string,
    audio : Audio.t,
    epochFrames : int vector,
    boundaryFrame : int
  }

  (* Indexed diphone inventory for TD-PSOLA concatenative synthesis. *)
  type diphone_bank

  (* Default 16 kHz voice (`125.0 Hz` F0, `1.0` speaking rate, `1.0` pitch range).

     Example: `#sampleRate SpeechTts.defaultVoice = 16000` *)
  val defaultVoice : voice_params

  (* `defaultDiphoneBank ()` returns a demand-populated TD-PSOLA diphone bank.

     Example: `Audio.sampleRate (SpeechTts.synthesizePsolaDiphones (SpeechTts.defaultDiphoneBank ()) SpeechTts.defaultVoice (SpeechPhoneme.parseIpa "ba")) = 16000` *)
  val defaultDiphoneBank : unit -> diphone_bank

  (* `makeDiphoneBank units` indexes custom `diphone_unit` recordings into a `diphone_bank`.

     Example: `Audio.frameCount (SpeechTts.synthesizePsolaDiphones (SpeechTts.makeDiphoneBank []) SpeechTts.defaultVoice (SpeechPhoneme.parseIpa "a")) > 0` *)
  val makeDiphoneBank : diphone_unit list -> diphone_bank

  (* `synthesizeKlattPhonemes voice ps` synthesizes mono `Audio.t` from `ps` via Klatt (1980) formant synthesis.

     Raises: `SpeechError.Error` with `AudioFormat` or `LimitExceeded` on invalid `voice` parameters.

     Example: `Audio.frameCount (SpeechTts.synthesizeKlattPhonemes SpeechTts.defaultVoice (SpeechPhoneme.parseIpa "a")) > 0` *)
  val synthesizeKlattPhonemes : voice_params -> SpeechPhoneme.phoneme list -> Audio.t

  (* `synthesizePsolaDiphones bank voice ps` synthesizes `ps` via TD-PSOLA pitch-epoch overlap-add.

     Raises: `SpeechError.Error` on invalid `voice` parameters.

     Example: `Audio.frameCount (SpeechTts.synthesizePsolaDiphones (SpeechTts.defaultDiphoneBank ()) SpeechTts.defaultVoice (SpeechPhoneme.parseIpa "i")) > 0` *)
  val synthesizePsolaDiphones : diphone_bank -> voice_params -> SpeechPhoneme.phoneme list -> Audio.t

  (* `synthesizeText voice text` normalizes `text`, converts to phonemes, and synthesizes speech.

     Consults registered `tts_backend` hooks before falling back to Klatt synthesis.

     Raises: `SpeechError.Error` on invalid `voice` parameters or backend failure.

     Example: `Audio.frameCount (SpeechTts.synthesizeText SpeechTts.defaultVoice "hello") > 0` *)
  val synthesizeText : voice_params -> string -> Audio.t

  (* `synthesizeSsml voice doc` renders parsed SSML `doc` with prosody, breaks, and phoneme overrides.

     Raises: `SpeechError.Error` on invalid `voice` parameters.

     Example: `Audio.frameCount (SpeechTts.synthesizeSsml SpeechTts.defaultVoice (SpeechSsml.parse "<speak>hello</speak>")) > 0` *)
  val synthesizeSsml : voice_params -> SpeechSsml.document -> Audio.t

  (* Built-in pure-SML Klatt/PSOLA backend whose `synthesize` hook declines (`NONE`). *)
  val pureBackend : tts_backend

  (* `currentBackend ()` returns the currently active TTS backend.

     Example: `#name (SpeechTts.currentBackend ()) = "pure-sml"` *)
  val currentBackend : unit -> tts_backend

  (* `registerBackend backend` sets the global active TTS backend to `backend`. *)
  val registerBackend : tts_backend -> unit

  (* `withBackend backend f` runs `f ()` with `backend` active, restoring the prior backend on return or raise.

     Example: `SpeechTts.withBackend {name = "test", synthesize = fn _ => fn _ => NONE} (fn () => Audio.frameCount (SpeechTts.synthesizeText SpeechTts.defaultVoice "hi") > 0)` *)
  val withBackend : tts_backend -> (unit -> 'a) -> 'a
end
