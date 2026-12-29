(* libraries: test/unit collections audio wav xml nlp nlp/speech *)
(* Unit tests for lib/nlp/speech Part 2: SpeechPhoneme, SpeechG2p, SpeechSsml, SpeechTts (M14). *)
structure SpeechG2pSsmlTtsTests =
struct
  val check = Expect.that
  val raises = Expect.raises

  structure SP = SpeechPhoneme
  structure SG = SpeechG2p
  structure SS = SpeechSsml
  structure ST = SpeechTts
  structure SF = SpeechFeature
  structure SE = SpeechError
  structure SL = SpeechLimits

  fun isCat cat (SE.Error {code = c, ...}) = c = cat
    | isCat _ _ = false

  fun testPhonemeInventoryAndRoundTrips () =
    let
      val inv = SP.ipaInventory ()
      val catArpa = ["K", "AE1", "T"]
      val catIpa = SP.arpaToIpa catArpa
      val catXs = SP.arpaToXsampa catArpa
      val speechIpa = "sp\203\136it\202\131"
      val speechArpa = SP.ipaToArpa speechIpa
      val butterIpa = "b\201\153t\201\154"
      val butterArpa = SP.ipaToArpa butterIpa

      val explorePs = SP.parseArpa ["EH0", "K", "S", "P", "L", "AO1", "R"]
      val exploreSyls = SP.syllabify explorePs
      val pPh = valOf (SP.lookupIpa "p")
      val bPh = valOf (SP.lookupIpa "b")
      val iPh = valOf (SP.lookupIpa "i")
    in
      check ("inventory >= 55 phonemes", List.length inv >= 55);
      check ("lookupIpa ae", Option.isSome (SP.lookupIpa "\195\166"));
      check ("lookupArpa AE1", Option.map #ipa (SP.lookupArpa "AE1") = SOME "\195\166");
      check ("lookupArpa AH0 -> schwa", Option.map #ipa (SP.lookupArpa "AH0") = SOME "\201\153");
      check ("lookupArpa AH1 -> wedge", Option.map #ipa (SP.lookupArpa "AH1") = SOME "\202\140");
      check ("lookupXsampa S -> sh", Option.map #ipa (SP.lookupXsampa "S") = SOME "\202\131");
      check ("arpaToIpa cat", catIpa = "k\203\136\195\166t");
      check ("ipaToArpa cat", SP.ipaToArpa catIpa = catArpa);
      check ("arpaToXsampa cat", catXs = "k\"{t");
      check ("xsampaToArpa cat", SP.xsampaToArpa catXs = catArpa);
      check ("xsampaToIpa cat", SP.xsampaToIpa catXs = catIpa);
      check ("ipaToXsampa cat", SP.ipaToXsampa catIpa = catXs);
      check ("speech ipa->arpa", speechArpa = ["S", "P", "IY1", "CH"]);
      check ("butter ipa->arpa", butterArpa = ["B", "AH0", "T", "ER0"]);
      check ("butter round-trip", SP.arpaToIpa butterArpa = butterIpa);
      check ("featureVector len 18", Vector.length (SP.featureVector pPh) = 18);
      check ("dist(p,b) < dist(p,i)",
        SP.phonemeDistance (pPh, bPh) < SP.phonemeDistance (pPh, iPh));
      check ("sonority vowel > stop", SP.sonority iPh > SP.sonority pPh);
      check ("maximal onset explore -> 2 syls", List.length exploreSyls = 2);
      check ("maximal onset explore syl2 onset = spl",
        case exploreSyls of
          [s1, s2] =>
            List.map #ipa (#coda s1) = ["k"]
            andalso List.map #ipa (#onset s2) = ["s", "p", "l"]
        | _ => false);
      check ("formatSyllables butter",
        SP.formatSyllables (SP.syllabify (SP.parseArpa butterArpa)) = "b\201\153.t\201\154");
      raises ("invalid IPA raises Phoneme", isCat SE.Phoneme, fn () => SP.parseIpa "Q@!#");
      raises ("invalid ARPA raises Phoneme", isCat SE.Phoneme, fn () => SP.parseArpa ["NOPE"]);
      raises ("invalid X-SAMPA raises Phoneme", isCat SE.Phoneme, fn () => SP.parseXsampa "!!!")
    end

  fun testG2pAndNormalization () =
    let
      val cmuText =
        ";;; CMUdict snippet\n"
        ^ "CAT  K AE1 T\n"
        ^ "READ  R IY1 D # primary\n"
        ^ "READ(2)  R EH1 D\n"
        ^ "RUNE  R UW1 N\n"
      val cmu = SG.loadCmudictString cmuText
      val merged = SG.mergeLexicons (SG.defaultLexicon (), cmu)
      val knight = SP.toArpaList (SG.wordToPhonemes merged "Knight")
      val through = SP.toArpaList (SG.wordToPhonemes merged "through")
      val colonel = SP.toArpaList (SG.wordToPhonemes merged "colonel")
      val unseen1 = SP.toArpaList (SG.wordToPhonemes merged "blinking")
      val unseen2 = SP.toArpaList (SG.wordToPhonemes merged "zapper")
      val cats = SP.toArpaList (SG.wordToPhonemes merged "cats")

      val norm1 = SG.normalizeSpoken "Dr. Lee paid $12.50 at 9:05 on the 21st in 1984."
      val norm2 = SG.normalizeSpoken "Pi is 3.14 or 50% of 1,200."
      val q2e15 = valOf (IntInf.fromString "2000000000000000")
      val s1e21 = valOf (IntInf.fromString "1000000000000000000000")
      val huge40 = valOf (IntInf.fromString "10000000000000000000000000000000000000000")
      val normHuge = SG.normalizeSpoken "Value 2000000000000000 and 1000000000000000000000 and 2000000000000001st and 10000000000000000000000000000000000000000."
      val normBadTime = SG.normalizeSpoken "At 99999999999999999999:05"
      val sentPs = SG.textToPhonemes merged "Hello, world! Dr. Lee won 1st prize."
      val hasSil = List.exists (fn p => #manner (#features p) = SP.Silence) sentPs
    in
      check ("cmudict lookup READ primary",
        Option.map SP.toArpaList (SG.lookupLexicon cmu "read") = SOME ["R", "IY1", "D"]);
      check ("knight pronunciation", knight = ["N", "AY1", "T"]);
      check ("through pronunciation", through = ["TH", "R", "UW1"]);
      check ("colonel pronunciation", colonel = ["K", "ER1", "N", "AH0", "L"]);
      check ("unseen NRL LTS blinking non-empty",
        List.length unseen1 >= 5 andalso List.hd unseen1 = "B");
      check ("unseen NRL LTS zapper starts Z",
        List.length unseen2 >= 4 andalso List.hd unseen2 = "Z");
      check ("inflectional cats -> K AE1 T S", cats = ["K", "AE1", "T", "S"]);
      check ("numberToWords 1984",
        SG.numberToWords 1984 = "one thousand nine hundred eighty four");
      check ("numberToWords 2e15 quadrillion",
        SG.numberToWords q2e15 = "two quadrillion");
      check ("numberToWords 1e21 sextillion",
        SG.numberToWords s1e21 = "one sextillion");
      check ("numberToWords >= 1e36 digit fallback",
        String.isPrefix "one zero zero zero" (SG.numberToWords huge40));
      check ("ordinalToWords 21",
        SG.ordinalToWords 21 = "twenty first");
      check ("ordinalToWords 2e15",
        SG.ordinalToWords q2e15 = "two quadrillionth");
      check ("ordinalToWords 2e15+21",
        SG.ordinalToWords (IntInf.+ (q2e15, 21)) = "two quadrillion twenty first");
      check ("ordinalToWords >= 1e36 digit fallback",
        String.isSuffix "zeroth" (SG.ordinalToWords huge40));
      check ("normalizeSpoken currency/time/ordinal/year/abbrev",
        norm1 = "doctor Lee paid twelve dollars and fifty cents at nine oh five on the twenty first in nineteen eighty four.");
      check ("normalizeSpoken decimal/percent/comma-number",
        norm2 = "Pi is three point one four or fifty percent of one thousand two hundred.");
      check ("normalizeSpoken large numbers >= 10^15 & >= 10^21",
        String.isSubstring "two quadrillion" normHuge
        andalso String.isSubstring "one sextillion" normHuge
        andalso String.isSubstring "two quadrillion first" normHuge
        andalso not (String.isSubstring "ten hundred trillion" normHuge));
      check ("normalizeSpoken oversized time string safe",
        String.size normBadTime > 0);
      check ("textToPhonemes emits sentence phones and silence",
        List.length sentPs > 15 andalso hasSil)
    end

  fun testSsmlParsingAndBombs () =
    let
      val xml =
        "<speak version=\"1.1\" xml:lang=\"en-US\">"
        ^ "<p><s>Hello <emphasis level=\"strong\">world</emphasis>.</s>"
        ^ "<break time=\"200ms\"/>"
        ^ "<prosody rate=\"120%\" pitch=\"+2st\" volume=\"+3dB\">"
        ^ "The <say-as interpret-as=\"ordinal\">21st</say-as> "
        ^ "<sub alias=\"World Wide Web\">WWW</sub> "
        ^ "<phoneme alphabet=\"ipa\" ph=\"t\201\153m\203\136e\201\170to\202\138\">tomato</phoneme> "
        ^ "<phoneme alphabet=\"x-sampa\" ph=\"k&quot;{t\">cat</phoneme>."
        ^ "</prosody></p></speak>"
      val doc = SS.parse xml
      val rt = SS.parse (SS.toXml doc)
      val plain = SS.toPlainText doc
      val segs = SS.flatten doc

      (* Depth bomb: 20 nested <prosody> exceeding SpeechLimits.strict.maxSsmlDepth = 16 *)
      fun nestProsody 0 inner = inner
        | nestProsody k inner = "<prosody rate=\"1.0\">" ^ nestProsody (k - 1) inner ^ "</prosody>"
      val deepXml = "<speak>" ^ nestProsody 20 "boom" ^ "</speak>"

      (* Billion laughs entity expansion bomb *)
      val lolXml =
        "<!DOCTYPE speak ["
        ^ "<!ENTITY a \"ha\">"
        ^ "<!ENTITY b \"&a;&a;&a;&a;&a;&a;&a;&a;&a;&a;\">"
        ^ "<!ENTITY c \"&b;&b;&b;&b;&b;&b;&b;&b;&b;&b;\">"
        ^ "<!ENTITY d \"&c;&c;&c;&c;&c;&c;&c;&c;&c;&c;\">"
        ^ "]><speak>&d;</speak>"

      fun isSsmlOrLimit (SE.Error {code = c, ...}) =
            c = SE.LimitExceeded orelse c = SE.SsmlSyntax
        | isSsmlOrLimit _ = false
    in
      check ("ssml lang", #lang doc = SOME "en-US");
      check ("ssml toXml round-trip seg count", List.length (SS.flatten rt) = List.length segs);
      check ("ssml plain text expands say-as & sub",
        String.isSubstring "twenty first" plain andalso String.isSubstring "World Wide Web" plain);
      check ("ssml flatten has pauses and phonemes",
        List.length segs >= 6);
      raises ("ssml depth bomb rejected", isCat SE.LimitExceeded, fn () =>
        SS.parseWithLimits SL.strict deepXml);
      raises ("ssml billion-laughs rejected", isSsmlOrLimit, fn () =>
        SS.parseWithLimits SL.strict lolXml);
      raises ("ssml non-speak root rejected", isCat SE.SsmlSyntax, fn () =>
        SS.parse "<p>nope</p>");
      raises ("ssml missing sub alias rejected", isCat SE.SsmlSyntax, fn () =>
        SS.parse "<speak><sub>WWW</sub></speak>");
      raises ("ssml unsupported element rejected", isCat SE.SsmlSyntax, fn () =>
        SS.parse "<speak><script>bad</script></speak>")
    end

  fun extractSteadyFramePreEmph (a : Audio.t, winLen : int) : real vector =
    let
      val n = Audio.frameCount a
      val start = Int.max (1, (n - winLen) div 2)
    in
      Vector.tabulate (winLen, fn i =>
        let
          val x1 = Audio.getSampleF64 (a, start + i, 0)
          val x0 = Audio.getSampleF64 (a, start + i - 1, 0)
        in
          x1 - 0.95 * x0
        end)
    end

  fun findMatchingFormant (fmts : {freqHz : real, bandwidthHz : real} list, lo : real, hi : real) : real option =
    case List.find (fn f => #freqHz f >= lo andalso #freqHz f <= hi) fmts of
      SOME f => SOME (#freqHz f)
    | NONE => NONE

  fun testKlattFormantPeaks () =
    let
      val voice = {
        sampleRate = 16000,
        basePitchHz = 125.0,
        speakingRate = 0.65, (* longer steady-state vowel for clean LPC analysis *)
        pitchRange = 0.3,
        breathiness = 0.01,
        roughness = 0.0
      }
      val aI = ST.synthesizeKlattPhonemes voice (SP.parseIpa "i")
      val aA = ST.synthesizeKlattPhonemes voice (SP.parseIpa "\201\145")
      val aU = ST.synthesizeKlattPhonemes voice (SP.parseIpa "u")

      val fmtsI = SF.formants {sampleRate = 16000, order = 12} (extractSteadyFramePreEmph (aI, 640))
      val fmtsA = SF.formants {sampleRate = 16000, order = 12} (extractSteadyFramePreEmph (aA, 640))
      val fmtsU = SF.formants {sampleRate = 16000, order = 12} (extractSteadyFramePreEmph (aU, 640))

      val f1I = findMatchingFormant (fmtsI, 180.0, 420.0)
      val f2I = findMatchingFormant (fmtsI, 1850.0, 2650.0)
      val f3I = findMatchingFormant (fmtsI, 2650.0, 3300.0)

      val f1A = findMatchingFormant (fmtsA, 580.0, 920.0)
      val f2A = findMatchingFormant (fmtsA, 920.0, 1380.0)

      val f1U = findMatchingFormant (fmtsU, 200.0, 450.0)
      val f2U = findMatchingFormant (fmtsU, 650.0, 1150.0)

      val {f0Hz, voiced} = SF.pitchYin {
        frameLength = 512, hopLength = 128, fmin = 70.0, fmax = 300.0, threshold = 0.15
      } aA
      val voicedF0s =
        Vector.foldli (fn (i, v, acc) => if v then Vector.sub (f0Hz, i) :: acc else acc) [] voiced
      val meanF0 =
        if null voicedF0s then 0.0
        else List.foldl op + 0.0 voicedF0s / Real.fromInt (List.length voicedF0s)
    in
      check ("klatt /i/ non-silent", Audio.peakAmplitude aI > 0.05);
      check ("klatt /i/ F1 near 280 Hz", Option.isSome f1I);
      check ("klatt /i/ F2 near 2250 Hz", Option.isSome f2I);
      check ("klatt /i/ F3 near 2900 Hz", Option.isSome f3I);
      check ("klatt /a/ F1 near 730 Hz", Option.isSome f1A);
      check ("klatt /a/ F2 near 1090 Hz", Option.isSome f2A);
      check ("klatt /u/ F1 near 300 Hz", Option.isSome f1U);
      check ("klatt /u/ F2 near 870 Hz", Option.isSome f2U);
      check ("klatt vowel ordering F2(i) > F2(a) > F2(u)",
        case (f2I, f2A, f2U) of
          (SOME xI, SOME xA, SOME xU) => xI > xA andalso xA > xU
        | _ => false);
      check ("klatt /a/ YIN F0 near 125 Hz",
        not (null voicedF0s) andalso Real.abs (meanF0 - 125.0) < 25.0)
    end

  fun meanVoicedF0 (a : Audio.t) : real =
    let
      val {f0Hz, voiced} = SF.pitchYin {
        frameLength = 512, hopLength = 128, fmin = 60.0, fmax = 350.0, threshold = 0.2
      } a
      val vs = Vector.foldli (fn (i, v, acc) => if v then Vector.sub (f0Hz, i) :: acc else acc) [] voiced
    in
      if null vs then 0.0
      else List.foldl op + 0.0 vs / Real.fromInt (List.length vs)
    end

  fun testPsolaAndBackends () =
    let
      val bank = ST.defaultDiphoneBank ()
      val ps = SP.parseIpa "\201\145i"
      val vLo = {
        sampleRate = 16000, basePitchHz = 110.0, speakingRate = 1.0,
        pitchRange = 0.2, breathiness = 0.02, roughness = 0.0
      }
      val vHi = {
        sampleRate = 16000, basePitchHz = 185.0, speakingRate = 1.0,
        pitchRange = 0.2, breathiness = 0.02, roughness = 0.0
      }
      val vSlow = {
        sampleRate = 16000, basePitchHz = 125.0, speakingRate = 0.6,
        pitchRange = 0.2, breathiness = 0.02, roughness = 0.0
      }
      val vFast = {
        sampleRate = 16000, basePitchHz = 125.0, speakingRate = 1.5,
        pitchRange = 0.2, breathiness = 0.02, roughness = 0.0
      }
      val aLo = ST.synthesizePsolaDiphones bank vLo ps
      val aHi = ST.synthesizePsolaDiphones bank vHi ps
      val aSlow = ST.synthesizePsolaDiphones bank vSlow ps
      val aFast = ST.synthesizePsolaDiphones bank vFast ps
      val f0Lo = meanVoicedF0 aLo
      val f0Hi = meanVoicedF0 aHi

      val textAudio = ST.synthesizeText ST.defaultVoice "Hello world! Testing 123."
      val ssmlAudio = ST.synthesizeSsml ST.defaultVoice
        (SS.parse "<speak>Hello <break time=\"120ms\"/><prosody rate=\"1.2\" pitch=\"+3st\">Rune</prosody>.</speak>")

      val mockMarker = Audio.silence {
        frames = 321, sampleRate = 22050, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      }
      val mockBackend : ST.tts_backend = {
        name = "mock-tts",
        synthesize = fn _ => fn txt =>
          if txt = "intercept me" then SOME mockMarker else NONE
      }
      val initialBackendName = #name (ST.currentBackend ())
      val () = ST.registerBackend mockBackend
      val regHit = ST.synthesizeText ST.defaultVoice "intercept me"
      val () = ST.registerBackend ST.pureBackend
      val afterReset = ST.synthesizeText ST.defaultVoice "intercept me"

      val (hooked, fellBack) =
        ST.withBackend mockBackend (fn () =>
          (ST.synthesizeText ST.defaultVoice "intercept me",
           ST.synthesizeText ST.defaultVoice "normal text"))
      val afterRestore = ST.synthesizeText ST.defaultVoice "intercept me"

      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0
      val negInfVal = ~1.0 / 0.0
      fun withPitch x = {
        sampleRate = 16000, basePitchHz = x, speakingRate = 1.0,
        pitchRange = 1.0, breathiness = 0.04, roughness = 0.02
      }
      fun withRate x = {
        sampleRate = 16000, basePitchHz = 125.0, speakingRate = x,
        pitchRange = 1.0, breathiness = 0.04, roughness = 0.02
      }
      fun withRange x = {
        sampleRate = 16000, basePitchHz = 125.0, speakingRate = 1.0,
        pitchRange = x, breathiness = 0.04, roughness = 0.02
      }
      fun withBreath x = {
        sampleRate = 16000, basePitchHz = 125.0, speakingRate = 1.0,
        pitchRange = 1.0, breathiness = x, roughness = 0.02
      }
      fun withRough x = {
        sampleRate = 16000, basePitchHz = 125.0, speakingRate = 1.0,
        pitchRange = 1.0, breathiness = 0.04, roughness = x
      }
      val badVoices = [
        ("basePitchHz NaN", withPitch nanVal),
        ("basePitchHz +inf", withPitch infVal),
        ("speakingRate NaN", withRate nanVal),
        ("speakingRate -inf", withRate negInfVal),
        ("pitchRange NaN", withRange nanVal),
        ("breathiness NaN", withBreath nanVal),
        ("roughness NaN", withRough nanVal),
        ("roughness +inf", withRough infVal)
      ]
      val aPhon = SP.parseIpa "a"
      val ssmlDoc = SS.parse "<speak>a</speak>"
    in
      check ("psola lo/hi non-silent", Audio.peakAmplitude aLo > 0.02 andalso Audio.peakAmplitude aHi > 0.02);
      check ("psola pitch scaling preserves duration",
        Int.abs (Audio.frameCount aLo - Audio.frameCount aHi) < 200);
      check ("psola pitch scaling shifts F0 upward",
        f0Lo > 85.0 andalso f0Lo < 135.0 andalso f0Hi > 155.0 andalso f0Hi < 220.0);
      check ("psola time scaling scales duration",
        Audio.frameCount aSlow > 2 * Audio.frameCount aFast);
      check ("synthesizeText non-silent and unclipped",
        Audio.peakAmplitude textAudio > 0.05 andalso Audio.clippedCount textAudio = 0);
      check ("synthesizeSsml non-silent and unclipped",
        Audio.peakAmplitude ssmlAudio > 0.05 andalso Audio.clippedCount ssmlAudio = 0);
      check ("currentBackend starts as pure-sml",
        initialBackendName = "pure-sml" andalso #name ST.pureBackend = "pure-sml");
      check ("registerBackend activates and pureBackend resets",
        Audio.frameCount regHit = 321 andalso Audio.sampleRate regHit = 22050
        andalso Audio.sampleRate afterReset = 16000 andalso Audio.peakAmplitude afterReset > 0.05);
      check ("withBackend intercepts matching text",
        Audio.frameCount hooked = 321 andalso Audio.sampleRate hooked = 22050);
      check ("withBackend falls back when NONE",
        Audio.sampleRate fellBack = 16000 andalso Audio.peakAmplitude fellBack > 0.05);
      check ("withBackend restores previous registry",
        Audio.sampleRate afterRestore = 16000 andalso Audio.peakAmplitude afterRestore > 0.05);
      List.app (fn (label, v) =>
        (raises ("klatt rejects " ^ label, isCat SE.AudioFormat, fn () => ST.synthesizeKlattPhonemes v aPhon);
         raises ("text rejects " ^ label, isCat SE.AudioFormat, fn () => ST.synthesizeText v "hi");
         raises ("ssml rejects " ^ label, isCat SE.AudioFormat, fn () => ST.synthesizeSsml v ssmlDoc);
         raises ("psola rejects " ^ label, isCat SE.AudioFormat, fn () => ST.synthesizePsolaDiphones bank v aPhon)))
        badVoices
    end

  fun testSecurityAndEdgeRegressions () =
    let
      (* CMUdict with UTF-8 BOM prefix *)
      val bomCmu = SG.loadCmudictString "\239\187\191CAT  K AE1 T\n"
      val bomHit = Option.map SP.toArpaList (SG.lookupLexicon bomCmu "cat")

      (* Pathological long vowel string against NRL #:^## rule must complete fast *)
      val longVowels = String.implode (List.tabulate (160, fn _ => #"A")) ^ "S"
      val longPs = SG.wordToPhonemes SG.emptyLexicon longVowels

      (* Malformed commas not mangled as valid numbers *)
      val badComma = SG.normalizeSpoken ",5 and 1,,000"

      (* SSML toXml negative pitch/volume must emit ASCII '-' (not '~') and round-trip cleanly *)
      val negDoc = SS.parse "<speak><prosody pitch=\"-3st\" volume=\"-6dB\">hello</prosody></speak>"
      val negXml = SS.toXml negDoc
      val negRt = SS.parse negXml

      (* SSML toPlainText must separate text before <p>/<s> with space *)
      val sepPlain = SS.toPlainText (SS.parse "<speak>Hello<p>World</p><s>Again</s></speak>")

      (* SSML <say-as interpret-as="characters"> preserves multi-byte UTF-8 scalars *)
      val utf8SayAs = SS.toPlainText (SS.parse "<speak><say-as interpret-as=\"characters\">caf\195\169</say-as></speak>")

      (* SSML <break time="1.e2ms"/> must parse as 100ms, not 1ms *)
      val expBreakSegs = SS.flatten (SS.parse "<speak><break time=\"1.e2ms\"/></speak>")
      val expBreakMs =
        case expBreakSegs of
          [SS.PauseSegment {durationMs}] => durationMs
        | _ => ~1

      (* PSOLA diphone bank with short custom units < fadeN must not raise Subscript *)
      val shortUnit1 : ST.diphone_unit = {
        leftIpa = "_", rightIpa = "a",
        audio = Audio.silence {frames = 40, sampleRate = 48000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved},
        epochFrames = Vector.fromList [],
        boundaryFrame = 20
      }
      val shortUnit2 : ST.diphone_unit = {
        leftIpa = "a", rightIpa = "_",
        audio = Audio.silence {frames = 90, sampleRate = 48000, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved},
        epochFrames = Vector.fromList [],
        boundaryFrame = 45
      }
      val shortBank = ST.makeDiphoneBank [shortUnit1, shortUnit2]
      val v48k : ST.voice_params = {
        sampleRate = 48000, basePitchHz = 125.0, speakingRate = 1.0,
        pitchRange = 0.0, breathiness = 0.0, roughness = 0.0
      }
      val shortOut = ST.synthesizePsolaDiphones shortBank v48k (SP.parseIpa "a")

      (* Empty custom diphone at different sample rate must not crash resampler *)
      val emptyUnit : ST.diphone_unit = {
        leftIpa = "_", rightIpa = "i",
        audio = Audio.silence {frames = 0, sampleRate = 22050, format = Audio.F32, layout = Audio.Mono, packing = Audio.Interleaved},
        epochFrames = Vector.fromList [],
        boundaryFrame = 0
      }
      val emptyOut = ST.synthesizePsolaDiphones (ST.makeDiphoneBank [emptyUnit]) ST.defaultVoice (SP.parseIpa "i")

      (* Programmatic SSML huge pause rejected with LimitExceeded *)
      val hugePauseDoc : SS.document = {
        version = "1.1", lang = NONE,
        nodes = [SS.Break {timeMs = SOME 2000000000, strength = NONE}]
      }
    in
      check ("cmudict strips UTF-8 BOM", bomHit = SOME ["K", "AE1", "T"]);
      check ("memoized NRL handles long repeated vowels without DoS", not (null longPs));
      check ("normalizeSpoken leaves malformed commas intact", badComma = ",5 and 1,,000");
      check ("ssml toXml uses ASCII '-' not '~' for negative pitch/volume",
        not (String.isSubstring "~" negXml)
        andalso String.isSubstring "-3.00st" negXml
        andalso String.isSubstring "-6.00dB" negXml
        andalso SS.toPlainText negRt = "hello");
      check ("ssml toPlainText inserts space before <p> and <s>", sepPlain = "Hello World Again");
      check ("ssml say-as characters preserves UTF-8 codepoints", utf8SayAs = "c a f \195\169");
      check ("ssml break 1.e2ms parses as 100ms", expBreakMs = 100);
      raises ("ssml rejects trailing junk in break time", isCat SE.SsmlSyntax, fn () =>
        SS.parse "<speak><break time=\"500abcms\"/></speak>");
      raises ("ssml rejects NaN pitch", isCat SE.SsmlSyntax, fn () =>
        SS.parse "<speak><prosody pitch=\"nanst\">hi</prosody></speak>");
      raises ("ssml rejects inf volume", isCat SE.SsmlSyntax, fn () =>
        SS.parse "<speak><prosody volume=\"infdB\">hi</prosody></speak>");
      raises ("ssml rejects voice age overflow as SsmlSyntax", isCat SE.SsmlSyntax, fn () =>
        SS.parse "<speak><voice age=\"999999999999999999999999999999\">hi</voice></speak>");
      raises ("ssml rejects voice age trailing junk", isCat SE.SsmlSyntax, fn () =>
        SS.parse "<speak><voice age=\"25abc\">hi</voice></speak>");
      check ("psola short custom units < fadeN succeed without Subscript", Audio.frameCount shortOut >= 90);
      check ("psola empty custom unit at different sr succeeds", Audio.frameCount emptyOut > 0);
      raises ("synthesizeSsml rejects huge pause bomb", isCat SE.LimitExceeded, fn () =>
        ST.synthesizeSsml ST.defaultVoice hugePauseDoc)
    end

  val tests =
    Test.describe "nlp/speech/g2p_ssml_tts"
      [Test.it "phoneme-inventory-roundtrips" testPhonemeInventoryAndRoundTrips,
       Test.it "g2p-and-normalization" testG2pAndNormalization,
       Test.it "ssml-parsing-and-bombs" testSsmlParsingAndBombs,
       Test.it "klatt-formant-peaks" testKlattFormantPeaks,
       Test.it "psola-and-backends" testPsolaAndBackends,
       Test.it "security-and-edge-regressions" testSecurityAndEdgeRegressions]
end

structure SpeechG2pSsmlTtsMain = Main (struct val name = "nlp/speech/g2p_ssml_tts" val tests = SpeechG2pSsmlTtsTests.tests end)
val () = SpeechG2pSsmlTtsMain.main ()
