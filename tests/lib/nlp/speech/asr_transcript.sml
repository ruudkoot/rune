(* libraries: test/unit collections audio tensor nlp nlp/speech *)
(* Unit tests for lib/nlp/speech Part 3: SpeechTranscript and SpeechAsr (M15). *)
structure SpeechAsrTranscriptTests =
struct
  val check = Expect.that
  val raises = Expect.raises

  structure SE = SpeechError
  structure SL = SpeechLimits
  structure SF = SpeechFeature
  structure ST = SpeechTranscript
  structure SA = SpeechAsr
  structure SP = SpeechPhoneme
  structure STts = SpeechTts

  fun isCat cat (SE.Error {code = c, ...}) = c = cat
    | isCat _ _ = false

  fun approx (a : real, b : real, tol : real) : bool =
    Real.abs (a - b) <= tol

  (* ---- SubRip (.srt), WebVTT (.vtt), JSON, Alignment & WER/CER ---- *)

  fun testSrtAndVttRoundTrips () =
    let
      val srtInput =
        "\239\187\1911\r\n"
        ^ "00:00:00,500 --> 00:00:02,250\r\n"
        ^ "Hello world\r\n"
        ^ "second line\r\n\r\n"
        ^ "2\r\n"
        ^ "00:01:05,000 --> 00:01:08,750\r\n"
        ^ "Goodbye now\r\n"
      val trSrt = ST.fromSrtString srtInput
      val srtOut = ST.toSrtString trSrt
      val trSrtRt = ST.fromSrtString srtOut
      val segsSrt = ST.segments trSrtRt

      val vttInput =
        "\239\187\191WEBVTT - Demo\n"
        ^ "Kind: captions\n"
        ^ "Language: en-US\n\n"
        ^ "NOTE This is a multi-line\n"
        ^ "comment block to ignore.\n\n"
        ^ "STYLE\n"
        ^ "::cue { color: white; }\n\n"
        ^ "cue-1\n"
        ^ "00:00.250 --> 00:01.750 align:start\n"
        ^ "<v Alice>Hello there,\n"
        ^ "general Kenobi.</v>\n\n"
        ^ "00:01:02.000 --> 00:01:04.500\n"
        ^ "<v.loud Bob>Hi Alice!\n"
      val trVtt = ST.fromVttString vttInput
      val vttOut = ST.toVttString trVtt
      val trVttRt = ST.fromVttString vttOut
      val segsVtt = ST.segments trVttRt
    in
      check ("srt parses 2 segments", List.length segsSrt = 2);
      check ("srt cue 1 timestamps & multiline text",
        case segsSrt of
          s1 :: s2 :: _ =>
            approx (#startSec s1, 0.5, 1e~6)
            andalso approx (#endSec s1, 2.25, 1e~6)
            andalso #text s1 = "Hello world\nsecond line"
            andalso approx (#startSec s2, 65.0, 1e~6)
            andalso approx (#endSec s2, 68.75, 1e~6)
            andalso #text s2 = "Goodbye now"
        | _ => false);
      check ("srt durationSec is 68.75", approx (ST.durationSec trSrtRt, 68.75, 1e~6));

      check ("vtt extracts Language header", ST.language trVtt = SOME "en-US");
      check ("vtt parses 2 cues skipping NOTE and STYLE", List.length segsVtt = 2);
      check ("vtt cue 1 voice tag & multiline round-trip",
        case segsVtt of
          s1 :: s2 :: _ =>
            #speaker s1 = SOME "Alice"
            andalso #text s1 = "Hello there,\ngeneral Kenobi."
            andalso approx (#startSec s1, 0.25, 1e~6)
            andalso approx (#endSec s1, 1.75, 1e~6)
            andalso #speaker s2 = SOME "Bob"
            andalso #text s2 = "Hi Alice!"
            andalso approx (#startSec s2, 62.0, 1e~6)
            andalso approx (#endSec s2, 64.5, 1e~6)
        | _ => false);
      check ("vtt round-trip preserves language", ST.language trVttRt = SOME "en-US");
      raises ("vtt without WEBVTT header fails", isCat SE.Decode, fn () =>
        ST.fromVttString "00:00.000 --> 00:01.000\nbad\n");
      raises ("srt inverted timestamps fail", isCat SE.Decode, fn () =>
        ST.fromSrtString "1\n00:00:05,000 --> 00:00:01,000\nbad\n")
    end

  fun testJsonAlignmentAndWerCer () =
    let
      val seg1 : ST.segment = {
        id = 0,
        startSec = 0.0,
        endSec = 2.0,
        text = "hello world",
        speaker = SOME "S1",
        confidence = SOME 0.92,
        words = [
          {word = "hello", startSec = 0.0, endSec = 0.9, confidence = SOME 0.95},
          {word = "world", startSec = 0.9, endSec = 2.0, confidence = SOME 0.89}
        ]
      }
      val seg2 : ST.segment = {
        id = 1,
        startSec = 2.2,
        endSec = 4.2,
        text = "a test",
        speaker = SOME "S1",
        confidence = NONE,
        words = []
      }
      val tr = ST.fromSegments {language = SOME "en", segments = [seg1, seg2]}
      val jsonStr = ST.toJsonString tr
      val trRt = ST.fromJsonString jsonStr
      val aligned = ST.alignWords trRt
      val allWords = ST.wordTimings aligned
      val merged = ST.mergeAdjacent {maxGapSec = 0.3, sameSpeakerOnly = true} tr
      val sliced = ST.sliceTime {startSec = 0.5, endSec = 2.5} tr
      val shifted = ST.shiftTime 1.0 tr

      (* Unicode escape + surrogate pair JSON decoding *)
      val jsonUnicode =
        "{\"language\":null,\"segments\":[{\"id\":0,\"start\":0.0,\"end\":1.0,\"text\":\"caf\\u00e9 \\uD83D\\uDE00\"}]}"
      val trUni = ST.fromJsonString jsonUnicode

      (* WER / CER delegation to NlpEval *)
      val refTr = ST.fromSegments {
        language = SOME "en",
        segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "the cat sat on the mat", speaker = NONE, confidence = NONE, words = []}]
      }
      val hypTr = ST.fromSegments {
        language = SOME "en",
        segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "the dog sat on mat", speaker = NONE, confidence = NONE, words = []}]
      }
      val werRes = ST.evaluateWer {reference = refTr, hypothesis = hypTr}
      val cerRes = ST.evaluateCerText {reference = "kitten", hypothesis =
        ST.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "sitting", speaker = NONE, confidence = NONE, words = []}]}}
    in
      check ("json round-trip language and segments",
        ST.language trRt = SOME "en"
        andalso List.length (ST.segments trRt) = 2
        andalso ST.fullText trRt = "hello world a test");
      check ("json round-trip preserves explicit words",
        List.length (ST.wordTimings trRt) = 2);
      check ("alignWords fills missing word timings",
        List.length allWords = 4
        andalso approx (#startSec (List.nth (allWords, 2)), 2.2, 1e~6)
        andalso approx (#endSec (List.nth (allWords, 3)), 4.2, 1e~6));
      check ("mergeAdjacent merges gap 0.2 <= 0.3",
        List.length (ST.segments merged) = 1
        andalso ST.fullText merged = "hello world a test");
      check ("sliceTime clips to [0.5, 2.5]",
        List.length (ST.segments sliced) = 2
        andalso approx (#startSec (hd (ST.segments sliced)), 0.5, 1e~6)
        andalso approx (#endSec (List.nth (ST.segments sliced, 1)), 2.5, 1e~6));
      check ("shiftTime offsets by +1.0",
        approx (#startSec (hd (ST.segments shifted)), 1.0, 1e~6)
        andalso approx (ST.durationSec shifted, 5.2, 1e~6));
      check ("json decodes UTF-16 surrogate pairs",
        ST.fullText trUni = "caf\195\169 \240\159\152\128"
        andalso ST.language trUni = NONE);
      check ("evaluateWer matches NlpEval.wer (2 / 6)",
        approx (#rate werRes, 2.0 / 6.0, 1e~9)
        andalso #substitutions (#counts werRes) = 1
        andalso #deletions (#counts werRes) = 1);
      check ("evaluateCer matches NlpEval.cer (3 / 6 = 0.5)",
        approx (#rate cerRes, 0.5, 1e~9))
    end

  (* ---- Sakoe-Chiba DTW Isolated-Word Recognition over Synthetic MFCCs ---- *)

  fun testDtwRecognitionOnMfcc () =
    let
      fun mkMfcc (ipa : string, rate : real) : real Tensor.t =
        let
          val voice = {
            sampleRate = 16000,
            basePitchHz = 125.0,
            speakingRate = rate,
            pitchRange = 0.4,
            breathiness = 0.02,
            roughness = 0.0
          }
          val audio = STts.synthesizeKlattPhonemes voice (SP.parseIpa ipa)
        in
          SF.mfcc {
            nMels = 26,
            nMfcc = 13,
            nFft = 512,
            hopLength = 160,
            scale = SF.Slaney,
            lifter = 22.0,
            deltas = false,
            cmvn = true
          } audio
        end

      val templates = [
        ("vowel_i", mkMfcc ("i", 1.0)),
        ("vowel_a", mkMfcc ("\201\145", 1.0)),
        ("vowel_u", mkMfcc ("u", 1.0)),
        ("word_ba", mkMfcc ("b\201\145", 1.0))
      ]
      (* Time-stretched queries at speakingRate = 0.72 and 1.35 *)
      val queries = [
        ("vowel_i", mkMfcc ("i", 0.72)),
        ("vowel_a", mkMfcc ("\201\145", 1.35)),
        ("vowel_u", mkMfcc ("u", 0.75)),
        ("word_ba", mkMfcc ("b\201\145", 1.30))
      ]
      val opts = {bandWidth = SOME 12}
      val correct =
        List.foldl (fn ((expected, q), acc) =>
          let val res = SA.recognizeDtw opts templates q
          in if #label res = expected then acc + 1 else acc end) 0 queries

      (* Verify exact warping path properties on a small hand-checkable pair *)
      val a = Tensor.fromList TensorDtype.f64 ([1, 3], [0.0, 1.0, 3.0])
      val b = Tensor.fromList TensorDtype.f64 ([1, 4], [0.0, 1.0, 1.0, 3.0])
      val al = SA.dtwAlign {bandWidth = SOME 1} (a, b)
    in
      check ("dtw exact path cost 0.0 on repeated frame", approx (#distance al, 0.0, 1e~9));
      check ("dtw path starts at (0,0) and ends at (2,3)",
        hd (#path al) = (0, 0) andalso List.last (#path al) = (2, 3));
      check ("dtw isolated-word 100% accuracy across speaking rates on synthetic MFCCs",
        correct = List.length queries)
    end

  (* ---- ARPA N-Gram Backoff LM ---- *)

  fun testArpaLmExactScoring () =
    let
      val arpaText =
        "\\data\\\n"
        ^ "ngram 1=5\n"
        ^ "ngram 2=3\n"
        ^ "ngram 3=1\n\n"
        ^ "\\1-grams:\n"
        ^ "-99.0\t<s>\t-0.30\n"
        ^ "-0.50\tthe\t-0.20\n"
        ^ "-1.10\tcat\t-0.15\n"
        ^ "-1.40\tsat\t-0.10\n"
        ^ "-2.00\t<unk>\t0.0\n\n"
        ^ "\\2-grams:\n"
        ^ "-0.40\t<s> the\t-0.25\n"
        ^ "-0.60\tthe cat\t-0.35\n"
        ^ "-0.80\tcat sat\n\n"
        ^ "\\3-grams:\n"
        ^ "-0.15\t<s> the cat\n\n"
        ^ "\\end\\\n"
      val lm = SA.loadArpaString arpaText
      (* 1. Direct trigram hit: log10 P(cat | <s> the) = -0.15 *)
      val s3Hit = SA.scoreArpaNgram lm ["<s>", "the", "cat"]
      (* 2. 3->2 bigram backoff: P(sat | the cat):
            (the, cat, sat) missing -> bow(the cat) [-0.35] + p(cat sat) [-0.80] = -1.15 *)
      val s3To2 = SA.scoreArpaNgram lm ["the", "cat", "sat"]
      (* 3. 3->2->1 full backoff: P(the | cat sat):
            (cat, sat, the) missing -> bow(cat sat) [0.0] + score(the | sat)
            (sat, the) missing -> bow(sat) [-0.10] + p(the) [-0.50] = -0.60 *)
      val s3To1 = SA.scoreArpaNgram lm ["cat", "sat", "the"]
      (* 4. OOV mapping to <unk>: P(dog | the) -> (the, <unk>) missing -> bow(the) [-0.20] + p(<unk>) [-2.00] = -2.20 *)
      val sOov = SA.scoreArpaNgram lm ["the", "dog"]
      (* 5. Sentence score with addBos=true, addEos=false on ["the", "cat", "sat"]:
            p(the | <s>) [-0.40] + p(cat | <s> the) [-0.15] + p(sat | the cat) [-1.15] = -1.70 *)
      val sentSc = SA.scoreArpaSentence lm {addBos = true, addEos = false} ["the", "cat", "sat"]
      val ppl = SA.arpaPerplexity lm {addBos = true, addEos = false} ["the", "cat", "sat"]
    in
      check ("arpa order = 3", SA.arpaOrder lm = 3);
      check ("arpa counts = [5, 3, 1]", SA.arpaCounts lm = [5, 3, 1]);
      check ("arpa direct trigram hit = -0.15", approx (s3Hit, ~0.15, 1e~9));
      check ("arpa 3->2 backoff = -1.15", approx (s3To2, ~1.15, 1e~9));
      check ("arpa 3->2->1 backoff = -0.60", approx (s3To1, ~0.60, 1e~9));
      check ("arpa OOV maps to <unk> backoff = -2.20", approx (sOov, ~2.20, 1e~9));
      check ("arpa sentence score = -1.70", approx (sentSc, ~1.70, 1e~9));
      check ("arpa perplexity = 10^(1.70/3)", approx (ppl, Math.pow (10.0, 1.70 / 3.0), 1e~6))
    end

  (* ---- HMM-GMM Viterbi Forced Alignment & Token-Passing Beam Decoder ---- *)

  fun testHmmGmmAndBeamDecoder () =
    let
      fun mk2StateUnit (lbl : string, m0 : real * real, m1 : real * real) : SA.word_hmm =
        let
          val g0 = SA.makeGmm {
            weights = Vector.fromList [1.0],
            means = Tensor.fromList TensorDtype.f64 ([1, 2], [#1 m0, #2 m0]),
            vars = Tensor.fromList TensorDtype.f64 ([1, 2], [0.25, 0.25])
          }
          val g1 = SA.makeGmm {
            weights = Vector.fromList [1.0],
            means = Tensor.fromList TensorDtype.f64 ([1, 2], [#1 m1, #2 m1]),
            vars = Tensor.fromList TensorDtype.f64 ([1, 2], [0.25, 0.25])
          }
          val neg = ~1.0e30
          val trans = Tensor.fromList TensorDtype.f64 ([2, 2], [
            Math.ln 0.7, Math.ln 0.3,
            neg,         Math.ln 0.7
          ])
        in
          {
            label = lbl,
            states = Vector.fromList [g0, g1],
            initLogProbs = Vector.fromList [0.0, neg],
            transLogProbs = trans,
            exitLogProbs = Vector.fromList [neg, Math.ln 0.3]
          }
        end

      val uOne = mk2StateUnit ("one", (0.0, 0.0), (1.0, 1.0))
      val uTwo = mk2StateUnit ("two", (5.0, 5.0), (6.0, 6.0))
      val uSix = mk2StateUnit ("six", (10.0, 0.0), (11.0, 1.0))
      val lexicon = [uOne, uTwo, uSix]

      (* Isolated 4-frame observation matching uTwo: frames ~ (5,5), (5,5), (6,6), (6,6) *)
      val isoFeats = Tensor.fromList TensorDtype.f64 ([2, 4], [
        5.0, 5.1, 6.0, 5.9,
        5.0, 4.9, 6.0, 6.1
      ])
      val isoRes = SA.hmmDecode lexicon isoFeats

      (* Continuous 9-frame observation sequence: "one" (frames 0..3) + "two" (frames 3..6) + "six" (frames 6..9) *)
      val contFeats = Tensor.fromList TensorDtype.f64 ([2, 9], [
        0.0, 0.1, 1.0,  5.0, 6.0, 6.1,  10.0, 11.0, 11.1,
        0.0, 0.0, 1.0,  5.0, 6.0, 5.9,   0.0,  1.0,  0.9
      ])
      val alignRes = SA.hmmForcedAlign [uOne, uTwo, uSix] contFeats
      val beamRes = SA.hmmBeamDecode {
        beamWidth = 8,
        beamThreshold = 60.0,
        lm = NONE,
        lmWeight = 0.0,
        wordInsertionPenalty = ~0.5
      } lexicon contFeats
      val trHmm = SA.hmmToTranscript {frameShiftSec = 0.01, language = SOME "en"} beamRes
    in
      check ("hmmDecode picks 'two'", #label isoRes = "two");
      check ("hmmDecode state path visits 0 then 1",
        Vector.sub (#statePath isoRes, 0) = 0 andalso Vector.sub (#statePath isoRes, 3) = 1);
      check ("hmmForcedAlign recovers 3 segments with exact boundaries",
        case #alignments alignRes of
          [a1, a2, a3] =>
            #word a1 = "one" andalso #startFrame a1 = 0 andalso #endFrame a1 = 3
            andalso #word a2 = "two" andalso #startFrame a2 = 3 andalso #endFrame a2 = 6
            andalso #word a3 = "six" andalso #startFrame a3 = 6 andalso #endFrame a3 = 9
        | _ => false);
      check ("hmmBeamDecode recovers ['one', 'two', 'six']",
        #words beamRes = ["one", "two", "six"]);
      check ("hmmToTranscript preserves words and duration 0.09s",
        ST.fullText trHmm = "one two six"
        andalso approx (ST.durationSec trHmm, 0.09, 1e~9))
    end

  (* ---- CTC Greedy vs Prefix Beam + ARPA LM Shallow Fusion ---- *)

  fun testCtcGreedyAndPrefixBeamWithLm () =
    let
      (* 1. Classic CTC marginalization test:
            vocab = ["-", "a", "b"], T = 2.
            Frame 0: P(-) = 0.45, P(a) = 0.40, P(b) = 0.15
            Frame 1: P(-) = 0.30, P(a) = 0.50, P(b) = 0.20
            Greedy best path: (-, a) -> "a" (prob 0.45 * 0.50 = 0.225).
            Wait: prefix "a" sums (-, a), (a, -), (a, a):
              0.45*0.50 + 0.40*0.30 + 0.40*0.50 = 0.225 + 0.12 + 0.20 = 0.545!
            Now make greedy pick "" (empty) while prefix beam picks "a":
            Frame 0: P(-) = 0.40, P(a) = 0.35, P(b) = 0.25
            Frame 1: P(-) = 0.40, P(a) = 0.35, P(b) = 0.25
            Greedy best path: (-, -) -> "" (prob 0.40 * 0.40 = 0.16).
            Total prob of "a": (-,a) + (a,-) + (a,a) = 0.14 + 0.14 + 0.1225 = 0.4025 > 0.16! *)
      val vocab1 = Vector.fromList ["-", "a", "b"]
      val logProbs1 = Tensor.fromList TensorDtype.f64 ([2, 3], [
        Math.ln 0.40, Math.ln 0.35, Math.ln 0.25,
        Math.ln 0.40, Math.ln 0.35, Math.ln 0.25
      ])
      val greedy1 = SA.ctcGreedy {blankId = 0, isLogits = false} vocab1 logProbs1
      val beam1 = SA.ctcPrefixBeam {
        blankId = 0,
        beamWidth = 4,
        isLogits = false,
        lm = NONE,
        lmWeight = 0.0,
        wordInsertionBonus = 0.0,
        wordDelimiter = NONE
      } vocab1 logProbs1

      (* 2. Character-level CTC + ARPA LM shallow fusion test:
            Acoustic frames are slightly biased toward "kot" over "cat":
            T=3, vocab = ["-", "c", "k", "a", "o", "t"]
            Frame 0: P(k) = 0.52, P(c) = 0.46, others tiny
            Frame 1: P(o) = 0.52, P(a) = 0.46, others tiny
            Frame 2: P(t) = 0.96, others tiny
            Without LM, greedy & beam give "k o t".
            With ARPA LM strongly favoring "cat" (-0.1) vs "kot" (-5.0),
            shallow fusion flips the decoded text to "cat"! *)
      val vocab2 = Vector.fromList ["-", "c", "k", "a", "o", "t", " "]
      val eps = Math.ln 0.004
      val logProbs2 = Tensor.fromList TensorDtype.f64 ([3, 7], [
        eps, Math.ln 0.46, Math.ln 0.52, eps,          eps,          eps,          eps,
        eps, eps,          eps,          Math.ln 0.46, Math.ln 0.52, eps,          eps,
        eps, eps,          eps,          eps,          eps,          Math.ln 0.96, eps
      ])
      val arpaStr =
        "\\data\\\nngram 1=3\n\n\\1-grams:\n"
        ^ "-0.10\tcat\n"
        ^ "-5.00\tkot\n"
        ^ "-4.00\t<unk>\n\n\\end\\\n"
      val lm = SA.loadArpaString arpaStr
      val greedy2 = SA.ctcGreedy {blankId = 0, isLogits = false} vocab2 logProbs2
      val beamWithLm = SA.ctcPrefixBeam {
        blankId = 0,
        beamWidth = 8,
        isLogits = false,
        lm = SOME lm,
        lmWeight = 1.0,
        wordInsertionBonus = 0.0,
        wordDelimiter = SOME " "
      } vocab2 logProbs2

      (* 3. Logits mode (isLogits = true) with repeated characters separated by blank *)
      val logits3 = Tensor.fromList TensorDtype.f64 ([4, 3], [
        0.0, 5.0, 0.0,
        5.0, 0.0, 0.0,
        0.0, 5.0, 0.0,
        0.0, 0.0, 5.0
      ])
      val greedy3 = SA.ctcGreedy {blankId = 0, isLogits = true} vocab1 logits3
      val trCtc = SA.ctcToTranscript {frameShiftSec = 0.02, language = SOME "en"} (#best beamWithLm)
    in
      check ("ctcGreedy picks empty on (-,-) peak", null (#tokens greedy1));
      check ("ctcPrefixBeam marginalizes paths to 'a'", #tokens (#best beam1) = ["a"]);
      check ("ctcGreedy without LM picks 'kot'", #text greedy2 = "kot");
      check ("ctcPrefixBeam with ARPA LM shallow fusion flips to 'cat'",
        #text (#best beamWithLm) = "cat");
      check ("ctcGreedy isLogits=true handles blank-separated repeat 'aab'",
        #tokens greedy3 = ["a", "a", "b"]);
      check ("ctcToTranscript converts CTC result",
        ST.fullText trCtc = "cat" andalso approx (ST.durationSec trCtc, 0.06, 1e~9))
    end

  (* ---- Bomb & Resource Limit Enforcement ---- *)

  fun testLimitsAndBombs () =
    let
      val arpaCountBomb =
        "\\data\\\nngram 1=100000000\n\n\\1-grams:\n-0.5\ta\n\n\\end\\\n"
      fun nestArr (0, inner) = inner
        | nestArr (k, inner) = "[" ^ nestArr (k - 1, inner) ^ "]"
      val jsonDepthBomb = "{\"segments\":" ^ nestArr (25, "0") ^ "}"

      val tinyVocab = Vector.fromList ["-", "a", "b"]
      val ctcTen = Tensor.fromList TensorDtype.f64 ([6, 3], [
        ~5.0, ~0.1, ~5.0,
        ~5.0, ~5.0, ~0.1,
        ~5.0, ~0.1, ~5.0,
        ~5.0, ~5.0, ~0.1,
        ~5.0, ~0.1, ~5.0,
        ~5.0, ~5.0, ~0.1
      ])
      val tightLim : SL.t = {
        maxAudioFrames = 4,
        maxSampleRate = 16000,
        maxFftSize = 512,
        maxModelBytes = IntInf.fromInt 4096,
        maxTensors = 16,
        maxSsmlDepth = 16,
        maxBeamWidth = 4,
        maxDecodeTokens = 3
      }
    in
      raises ("arpa \\data\\ count bomb rejected", isCat SE.LimitExceeded, fn () =>
        SA.loadArpaStringWithLimits SL.strict arpaCountBomb);
      raises ("json nesting depth bomb rejected", isCat SE.LimitExceeded, fn () =>
        ST.fromJsonStringWithLimits SL.strict jsonDepthBomb);
      raises ("srt byte cap bomb rejected", isCat SE.LimitExceeded, fn () =>
        ST.fromSrtStringWithLimits tightLim (String.implode (List.tabulate (5000, fn _ => #"a"))));
      raises ("ctcPrefixBeam rejects beamWidth > maxBeamWidth", isCat SE.LimitExceeded, fn () =>
        SA.ctcPrefixBeamWithLimits SL.strict {
          blankId = 0, beamWidth = 32, isLogits = false,
          lm = NONE, lmWeight = 0.0, wordInsertionBonus = 0.0, wordDelimiter = NONE
        } tinyVocab ctcTen);
      raises ("ctcGreedy rejects frame count > maxAudioFrames", isCat SE.LimitExceeded, fn () =>
        SA.ctcGreedyWithLimits tightLim {blankId = 0, isLogits = false} tinyVocab ctcTen);
      raises ("ctcGreedy rejects decoded token count > maxDecodeTokens", isCat SE.LimitExceeded, fn () =>
        SA.ctcGreedyWithLimits {
          maxAudioFrames = 100, maxSampleRate = 16000, maxFftSize = 512,
          maxModelBytes = IntInf.fromInt 4096, maxTensors = 16, maxSsmlDepth = 16,
          maxBeamWidth = 4, maxDecodeTokens = 3
        } {blankId = 0, isLogits = false} tinyVocab ctcTen)
    end

  fun testSecurityAndEdgeRegressions () =
    let
      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0

      (* 1. SpeechTranscript JSON strict RFC 8259 numbers, -0.0, SRT/VTT sanitization, mean confidence, WER/CER edge cases *)
      val negZeroTr = ST.fromSegments {
        language = NONE,
        segments = [{id = 0, startSec = ~0.0, endSec = 1.0, text = "ok", speaker = NONE, confidence = SOME ~0.0, words = []}]
      }
      val negZeroJson = ST.toJsonString negZeroTr
      val negZeroRt = ST.fromJsonString negZeroJson

      val dirtyTr = ST.fromSegments {
        language = SOME "en\nINJECT",
        segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "line1\n\nline2", speaker = SOME "Al>ice\nX", confidence = NONE, words = []}]
      }
      val srtDirtyRt = ST.fromSrtString (ST.toSrtString dirtyTr)
      val vttDirtyRt = ST.fromVttString (ST.toVttString dirtyTr)

      val threeSegTr = ST.fromSegments {
        language = NONE,
        segments = [
          {id = 0, startSec = 0.0, endSec = 1.0, text = "a", speaker = NONE, confidence = SOME 0.6, words = []},
          {id = 1, startSec = 1.1, endSec = 2.0, text = "b", speaker = NONE, confidence = SOME 0.9, words = []},
          {id = 2, startSec = 2.1, endSec = 3.0, text = "c", speaker = NONE, confidence = SOME 0.9, words = []}
        ]
      }
      val merged3 = ST.mergeAdjacent {maxGapSec = 0.2, sameSpeakerOnly = true} threeSegTr
      val meanConf3 =
        case ST.segments merged3 of
          [s] => Option.getOpt (#confidence s, 0.0)
        | _ => 0.0

      val emptyRefWer = ST.evaluateWerText {reference = "", hypothesis = ST.empty}
      val emptyRefNonEmptyHyp = ST.evaluateWerText {
        reference = "",
        hypothesis = ST.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "hi", speaker = NONE, confidence = NONE, words = []}]}
      }
      val utf8Cer = ST.evaluateCerText {
        reference = "caf\195\169",
        hypothesis = ST.fromSegments {language = NONE, segments = [{id = 0, startSec = 0.0, endSec = 1.0, text = "cafe", speaker = NONE, confidence = NONE, words = []}]}
      }

      (* 2. DTW rolling-row distance equals full alignment distance & rejects NaN *)
      val dtwA = Tensor.fromList TensorDtype.f64 ([2, 4], [0.0, 1.0, 2.0, 3.0,  1.0, 0.5, 0.0, ~0.5])
      val dtwB = Tensor.fromList TensorDtype.f64 ([2, 5], [0.0, 0.5, 1.0, 2.0, 3.0,  1.0, 0.8, 0.5, 0.0, ~0.5])
      val dtwDist = SA.dtwDistance {bandWidth = SOME 2} (dtwA, dtwB)
      val dtwAl = SA.dtwAlign {bandWidth = SOME 2} (dtwA, dtwB)
      val dtwNan = Tensor.fromList TensorDtype.f64 ([1, 2], [0.0, nanVal])

      (* 3. ARPA LM: UTF-8 BOM, out-of-order 2-grams before 1-grams, strict float & int parsing *)
      val arpaBomAndOrder =
        "\239\187\191\\data\\\n"
        ^ "ngram 1=2\nngram 2=1\n\n"
        ^ "\\2-grams:\n-0.30\talpha beta\n\n"
        ^ "\\1-grams:\n-0.40\talpha\t-0.10\n-0.60\tbeta\n\n"
        ^ "\\end\\\n"
      val lmOop = SA.loadArpaString arpaBomAndOrder
      val sAlpha = SA.scoreArpaNgram lmOop ["alpha"]
      val sBeta = SA.scoreArpaNgram lmOop ["beta"]
      val sBigram = SA.scoreArpaNgram lmOop ["alpha", "beta"]

      (* 4. GMM extreme finite obs & NaN rejection *)
      val gmm1 = SA.makeGmm {
        weights = Vector.fromList [1.0],
        means = Tensor.fromList TensorDtype.f64 ([1, 1], [0.0]),
        vars = Tensor.fromList TensorDtype.f64 ([1, 1], [1.0])
      }
      val extremeGmmScore = SA.scoreGmm gmm1 (Vector.fromList [1.0e160])

      (* 5. CTC exact oracle marginals (T=3, V=3) + empty T=0 + invalid options *)
      val vocab3 = Vector.fromList ["-", "a", "b"]
      val lpOracle = Tensor.fromList TensorDtype.f64 ([3, 3], [
        Math.ln 0.2, Math.ln 0.5, Math.ln 0.3,
        Math.ln 0.5, Math.ln 0.3, Math.ln 0.2,
        Math.ln 0.2, Math.ln 0.6, Math.ln 0.2
      ])
      val beamOracle = SA.ctcPrefixBeam {
        blankId = 0, beamWidth = 16, isLogits = false,
        lm = NONE, lmWeight = 0.0, wordInsertionBonus = 0.0, wordDelimiter = NONE
      } vocab3 lpOracle
      fun findScore (toks : string list) : real option =
        Option.map #score (List.find (fn r => #tokens r = toks) (#nbest beamOracle))

      val emptyScores = Tensor.zeros TensorDtype.f64 [0, 3]
      val emptyBeam = SA.ctcPrefixBeam SA.defaultCtcBeamOptions vocab3 emptyScores
    in
      raises ("vtt rejects comma millisecond separator", isCat SE.Decode, fn () =>
        ST.fromVttString "WEBVTT\n\n00:00,500 --> 00:01,500\nbad\n");
      raises ("json rejects RFC 8259 invalid number 1.e5", isCat SE.Decode, fn () =>
        ST.fromJsonString "{\"segments\":[{\"id\":0,\"start\":0.0,\"end\":1.e5,\"text\":\"x\"}]}");
      raises ("json rejects leading zero 01", isCat SE.Decode, fn () =>
        ST.fromJsonString "{\"segments\":[{\"id\":01,\"start\":0.0,\"end\":1.0,\"text\":\"x\"}]}");
      raises ("json rejects huge segment id overflow as Decode", isCat SE.Decode, fn () =>
        ST.fromJsonString "{\"segments\":[{\"id\":1e30,\"start\":0.0,\"end\":1.0,\"text\":\"x\"}]}");
      check ("toJsonString formats -0.0 without '~' and round-trips",
        not (String.isSubstring "~" negZeroJson) andalso ST.fullText negZeroRt = "ok");
      check ("toSrtString/toVttString sanitize blank lines and speaker tags for clean roundtrip",
        List.length (ST.segments srtDirtyRt) = 1 andalso List.length (ST.segments vttDirtyRt) = 1);
      raises ("alignSegmentWords rejects inverted segment", isCat SE.Decode, fn () =>
        ST.alignSegmentWords {id = 0, startSec = 2.0, endSec = 1.0, text = "bad", speaker = NONE, confidence = NONE, words = []});
      check ("mergeAdjacent computes exact arithmetic mean confidence across 3 segments",
        approx (meanConf3, 0.8, 1e~9));
      check ("WER/CER empty ref and UTF-8 scalar CER",
        approx (#rate emptyRefWer, 0.0, 1e~9)
        andalso approx (#rate emptyRefNonEmptyHyp, 1.0, 1e~9)
        andalso approx (#rate utf8Cer, 0.25, 1e~9));

      check ("dtwDistance rolling buffer matches dtwAlign exactly",
        approx (dtwDist, #distance dtwAl, 1e~12));
      raises ("dtw rejects NaN feature matrix", isCat SE.AudioFormat, fn () =>
        SA.dtwDistance SA.defaultDtwOptions (dtwNan, dtwNan));

      check ("arpa handles BOM and out-of-order 2-grams before 1-grams without unigram corruption",
        approx (sAlpha, ~0.40, 1e~9)
        andalso approx (sBeta, ~0.60, 1e~9)
        andalso approx (sBigram, ~0.30, 1e~9));
      raises ("arpa rejects trailing junk in float", isCat SE.ModelFormat, fn () =>
        SA.loadArpaString "\\data\\\nngram 1=1\n\n\\1-grams:\n-0.5abc\thello\n\n\\end\\\n");
      raises ("arpa rejects huge count overflow as LimitExceeded", isCat SE.LimitExceeded, fn () =>
        SA.loadArpaStringWithLimits SL.strict "\\data\\\nngram 1=9999999999999999999999999\n\n\\1-grams:\n\n\\end\\\n");

      check ("scoreGmm extreme finite obs returns finite clamped log-prob",
        Real.isFinite extremeGmmScore);
      raises ("scoreGmm rejects NaN observation", isCat SE.AudioFormat, fn () =>
        SA.scoreGmm gmm1 (Vector.fromList [nanVal]));

      check ("ctcPrefixBeam exact oracle marginal for ['a']",
        case findScore ["a"] of SOME s => approx (s, ~1.280134165292, 1e~9) | NONE => false);
      check ("ctcPrefixBeam exact oracle marginal for ['b','a']",
        case findScore ["b", "a"] of SOME s => approx (s, ~1.505077897110, 1e~9) | NONE => false);
      check ("ctcPrefixBeam exact oracle marginal for blank-separated ['a','a']",
        case findScore ["a", "a"] of SOME s => approx (s, ~1.897119984886, 1e~9) | NONE => false);
      check ("ctcPrefixBeam exact oracle marginal for []",
        case findScore [] of SOME s => approx (s, ~3.912023005428, 1e~9) | NONE => false);
      check ("ctcPrefixBeam T=0 returns empty tokens",
        null (#tokens (#best emptyBeam)));
      raises ("ctcPrefixBeam rejects beamWidth = 0", isCat SE.Decode, fn () =>
        SA.ctcPrefixBeam {
          blankId = 0, beamWidth = 0, isLogits = false,
          lm = NONE, lmWeight = 0.0, wordInsertionBonus = 0.0, wordDelimiter = NONE
        } vocab3 lpOracle);
      raises ("ctcPrefixBeam rejects NaN lmWeight", isCat SE.Decode, fn () =>
        SA.ctcPrefixBeam {
          blankId = 0, beamWidth = 4, isLogits = false,
          lm = NONE, lmWeight = nanVal, wordInsertionBonus = 0.0, wordDelimiter = NONE
        } vocab3 lpOracle);
      raises ("ctcPrefixBeam rejects +inf wordInsertionBonus", isCat SE.Decode, fn () =>
        SA.ctcPrefixBeam {
          blankId = 0, beamWidth = 4, isLogits = false,
          lm = NONE, lmWeight = 0.0, wordInsertionBonus = infVal, wordDelimiter = NONE
        } vocab3 lpOracle)
    end

  val tests =
    Test.describe "nlp/speech/asr_transcript"
      [Test.it "srt-and-vtt-roundtrips" testSrtAndVttRoundTrips,
       Test.it "json-alignment-and-wer-cer" testJsonAlignmentAndWerCer,
       Test.it "dtw-mfcc-recognition" testDtwRecognitionOnMfcc,
       Test.it "arpa-lm-backoff" testArpaLmExactScoring,
       Test.it "hmm-gmm-viterbi-beam" testHmmGmmAndBeamDecoder,
       Test.it "ctc-greedy-prefix-beam-lm" testCtcGreedyAndPrefixBeamWithLm,
       Test.it "limits-bombs" testLimitsAndBombs,
       Test.it "security-and-edge-regressions" testSecurityAndEdgeRegressions]
end

structure SpeechAsrTranscriptMain = Main (struct val name = "nlp/speech/asr_transcript" val tests = SpeechAsrTranscriptTests.tests end)
val () = SpeechAsrTranscriptMain.main ()
