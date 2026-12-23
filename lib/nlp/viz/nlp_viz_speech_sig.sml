(* Synchronized multi-tier speech visualization combining time-domain waveform,
   adaptive VAD spans, dB log-Mel spectrogram heatmap, overlaid YIN F0 contour,
   and Praat-style word and phoneme time-alignment tiers.

   Area: Machine learning, NLP, and vision

   See also: `NLP_VIZ_THEME`, `NLP_VIZ_PARSE`, `SPEECH_FEATURE`, `SPEECH_VAD`, `SPEECH_TRANSCRIPT` *)
signature NLP_VIZ_SPEECH =
sig
  (* ---- Types ---- *)

  (* Time-aligned phoneme interval for Praat-style alignment tier rendering. *)
  type phoneme_span = {
    label : string,             (* IPA, ARPAbet, or X-SAMPA phoneme label. *)
    startSec : real,            (* Interval start time in seconds (`>= 0.0`). *)
    endSec : real               (* Interval end time in seconds (`>= startSec`). *)
  }

  (* Configuration for synchronized multi-tier speech figures. *)
  type speech_config = {
    book : FontBook.t,              (* Font book for axis, tier, and colorbar labels. *)
    theme : NlpVizTheme.theme,      (* Visual theme supplying spectrogram, F0, VAD, and tier colors. *)
    widthPt : real,                 (* Output canvas width in typographic points. *)
    title : string option,          (* Optional diagram heading rendered at the top. *)
    showWaveform : bool,            (* Whether to render the amplitude waveform tier. *)
    showSpectrogram : bool,         (* Whether to render the dB log-Mel spectrogram tier. *)
    showF0 : bool,                  (* Whether to overlay the YIN F0 contour on the spectrogram. *)
    showVad : bool,                 (* Whether to shade `SpeechVad.detect` intervals over the waveform. *)
    nFft : int,                     (* STFT FFT window size in samples (rounded up to power of 2 internally). *)
    hopLength : int,                (* STFT frame hop size in samples. *)
    nMels : int,                    (* Number of Mel filterbank bins along the frequency axis. *)
    fminHz : real,                  (* Lower Mel filterbank frequency cutoff in Hz. *)
    fmaxHz : real,                  (* Upper Mel filterbank frequency cutoff in Hz (`<= sampleRate / 2`). *)
    melScale : SpeechFeature.mel_scale, (* Mel frequency warping scale (`Slaney` or `Htk`). *)
    pitchRangeHz : real * real,     (* Display vertical range `(f0MinHz, f0MaxHz)` for the F0 contour. *)
    vadOptions : SpeechVad.options  (* Voice activity detection options used when `showVad = true`. *)
  }

  (* ---- Defaults and acoustic feature helper ---- *)

  (* `defaultSpeechConfig book` returns a `520 pt` wide multi-tier speech configuration using `NlpVizTheme.light`.

     Example: `#showSpectrogram (NlpVizSpeech.defaultSpeechConfig (FontBook.default ()))` *)
  val defaultSpeechConfig : FontBook.t -> speech_config

  (* `logMelSpectrogram cfg audio` computes `[nFrames][nMels]` dB log-Mel frames for `audio`.

     Raises: `SpeechError.Error` with `AudioFormat` if `nFft`, `hopLength`, `nMels`, or frequency bounds are invalid.

     Example: `let val a = Audio.silence {frames = 1600, sampleRate = 16000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved} val r = NlpVizSpeech.logMelSpectrogram {nFft = 256, hopLength = 128, nMels = 32, fminHz = 0.0, fmaxHz = 8000.0, scale = SpeechFeature.Slaney} a in Vector.length (#frames r) > 0 end` *)
  val logMelSpectrogram : {
    nFft : int,
    hopLength : int,
    nMels : int,
    fminHz : real,
    fmaxHz : real,
    scale : SpeechFeature.mel_scale
  } -> Audio.t -> {
    frames : real vector vector,
    durationSec : real,
    minDb : real,
    maxDb : real
  }

  (* ---- Multi-tier speech renderers ---- *)

  (* `speechToDraw cfg input` renders a synchronized multi-tier speech `Draw.scene` for `input`.

     Combines waveform with VAD intervals, dB log-Mel spectrogram with overlaid
     YIN F0 contour, and Praat-style word and phoneme alignment tiers over a
     shared time axis.

     Raises: `SpeechError.Error` with `AudioFormat` if `widthPt <= 0.0` or spectrogram parameters are invalid.

     Figure (speech-multitier): Synchronized 4-tier speech display with waveform, VAD shading, log-Mel spectrogram, YIN F0, and word/phoneme tiers.

         let
           val book = FontBook.default ()
           val sr = 16000
           val nFrames = 14400
           val twoPi = 2.0 * Math.pi
           fun mkSample (i, _) =
             let
               val t = Real.fromInt i / Real.fromInt sr
               val env =
                 if t < 0.04 then 0.0
                 else if t < 0.36 then
                   let val u = (t - 0.04) / 0.32
                   in Math.sin (Math.pi * u) end
                 else if t < 0.44 then 0.0
                 else if t < 0.84 then
                   let val u = (t - 0.44) / 0.40
                   in Math.sin (Math.pi * u) end
                 else 0.0
               val f0 =
                 if t < 0.40 then 145.0 + 35.0 * Math.sin (2.0 * Math.pi * t / 0.36)
                 else 175.0 - 45.0 * ((t - 0.44) / 0.40)
               val voiced =
                 0.45 * Math.sin (twoPi * f0 * t)
                 + 0.32 * Math.sin (twoPi * 3.0 * f0 * t)
                 + 0.22 * Math.sin (twoPi * 5.0 * f0 * t)
                 + 0.14 * Math.sin (twoPi * 8.0 * f0 * t)
                 + 0.08 * Math.sin (twoPi * 12.0 * f0 * t)
               val detNoise = 0.08 * Math.sin (Real.fromInt ((i * 73 + 19) mod 997))
             in
               env * (if t >= 0.44 andalso t <= 0.50 then 2.5 * detNoise + 0.3 * voiced else voiced)
             end
           val audio = Audio.tabulate {
             frames = nFrames, sampleRate = sr, format = Audio.F32,
             layout = Audio.Mono, packing = Audio.Interleaved
           } mkSample
           val tr = SpeechTranscript.fromSegments {
             language = SOME "en",
             segments = [
               {
                 id = 0, startSec = 0.04, endSec = 0.36, text = "see",
                 speaker = NONE, confidence = SOME 0.96,
                 words = [{word = "see", startSec = 0.04, endSec = 0.36, confidence = SOME 0.96}]
               },
               {
                 id = 1, startSec = 0.44, endSec = 0.84, text = "speech",
                 speaker = NONE, confidence = SOME 0.94,
                 words = [{word = "speech", startSec = 0.44, endSec = 0.84, confidence = SOME 0.94}]
               }
             ]
           }
           val phonemes : phoneme_span list = [
             {label = "s", startSec = 0.04, endSec = 0.14},
             {label = "i", startSec = 0.14, endSec = 0.36},
             {label = "s", startSec = 0.44, endSec = 0.51},
             {label = "p", startSec = 0.51, endSec = 0.58},
             {label = "i", startSec = 0.58, endSec = 0.72},
             {label = "t\202\131", startSec = 0.72, endSec = 0.84}
           ]
           val cfg0 = defaultSpeechConfig book
           val cfg : speech_config = {
             book = book,
             theme = #theme cfg0,
             widthPt = 480.0,
             title = SOME "Synchronized Speech Analysis: Waveform, VAD, Log-Mel + F0, Word & Phoneme Tiers",
             showWaveform = true,
             showSpectrogram = true,
             showF0 = true,
             showVad = true,
             nFft = 512,
             hopLength = 160,
             nMels = 48,
             fminHz = 50.0,
             fmaxHz = 8000.0,
             melScale = SpeechFeature.Slaney,
             pitchRangeHz = (60.0, 320.0),
             vadOptions = #vadOptions cfg0
           }
         in
           speechToDraw cfg {audio = audio, transcript = SOME tr, phonemes = phonemes}
         end

     Example: `let val book = FontBook.default () val a = Audio.silence {frames = 3200, sampleRate = 16000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved} val sc = NlpVizSpeech.speechToDraw (NlpVizSpeech.defaultSpeechConfig book) {audio = a, transcript = NONE, phonemes = []} in #widthPt sc > 0.0 andalso Option.isSome (#background sc) end` *)
  val speechToDraw : speech_config -> {
    audio : Audio.t,
    transcript : SpeechTranscript.t option,
    phonemes : phoneme_span list
  } -> Draw.scene

  (* `speechToPanel cfg input` lifts the synchronized multi-tier speech figure into a composable `VizFigure.panel`.

     Example: `let val book = FontBook.default () val a = Audio.silence {frames = 1600, sampleRate = 16000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved} val p = NlpVizSpeech.speechToPanel (NlpVizSpeech.defaultSpeechConfig book) {audio = a, transcript = NONE, phonemes = []} val comp = VizFigure.compile book (VizFigure.single p) in Vector.length (#panels comp) = 1 end` *)
  val speechToPanel : speech_config -> {
    audio : Audio.t,
    transcript : SpeechTranscript.t option,
    phonemes : phoneme_span list
  } -> VizFigure.panel

  (* `speechToSvg cfg input` renders the synchronized multi-tier speech figure directly into an `Svg.document`.

     Example: `let val book = FontBook.default () val a = Audio.silence {frames = 1600, sampleRate = 16000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved} val doc = NlpVizSpeech.speechToSvg (NlpVizSpeech.defaultSpeechConfig book) {audio = a, transcript = NONE, phonemes = []} in Option.isSome (#viewBox (#root doc)) end` *)
  val speechToSvg : speech_config -> {
    audio : Audio.t,
    transcript : SpeechTranscript.t option,
    phonemes : phoneme_span list
  } -> Svg.document
end
