(* libraries: test/unit test/property collections binary audio math/float tensor xml nlp nlp/speech *)
(* QuickCheck property tests for lib/nlp/speech invariants (M18b). *)
structure SpeechPropsTests =
struct
  val check = Expect.that

  structure SE = SpeechError
  structure SF = SpeechFeature
  structure SP = SpeechPhoneme
  structure ST = SpeechTranscript

  val cfg : Check.config = {
    tests = 30,
    maxSize = 12,
    maxDiscards = 100,
    maxShrinks = 20,
    seed = SOME (0w20261223 : Word64.word),
    exhaustiveBelow = 0,
    smallScope = 8
  }

  val twoPi = 2.0 * Math.pi

  fun approxEq (eps : real) (a : real, b : real) : bool =
    Real.abs (a - b) <= eps

  fun genRealScaled (lo : int, hi : int, scale : real) : real Gen.gen =
    Gen.map (fn k => Real.fromInt k * scale) (Gen.intRange (lo, hi))

  (* ---- 1. SpeechFeature window (including Povey) invariants ---- *)

  fun propWindowBounds () =
    let
      val kinds = Vector.fromList [SF.Hann, SF.Hamming, SF.Blackman, SF.Povey, SF.Rect]
      val genWin = Gen.pair (Gen.elements kinds, Gen.intRange (2, 128))
      val arbWin = {
        gen = genWin,
        co = Co.int o #2,
        show = fn (_, n) => "win-n=" ^ Int.toString n,
        eq = NONE
      }
      fun checkWin (k, n) =
        let
          val w = SF.window (k, n)
          val inBounds = Vector.all (fn x => Real.isFinite x andalso x >= ~1.0e~12 andalso x <= 1.0 + 1.0e~12) w
          val poveyMatch =
            case k of
              SF.Povey =>
                let val h = SF.window (SF.Hann, n)
                in
                  Vector.foldli (fn (i, v, acc) =>
                    let val hv = Vector.sub (h, i)
                    in acc andalso approxEq 1.0e~12 (v, if hv <= 0.0 then 0.0 else Math.pow (hv, 0.85)) end)
                    true w
                end
            | _ => true
        in
          Vector.length w = n andalso inBounds andalso poveyMatch
        end
    in
      check ("SpeechFeature.window finite bounds [0, 1] & Povey = Hann^0.85",
        Check.passed (Check.check cfg "window-bounds-povey"
          (Prop.forAll arbWin (Prop.holds o checkWin))))
    end

  (* ---- 2. SpeechFeature STFT / ISTFT COLA overlap-add reconstruction ---- *)

  fun propStftIstftCola () =
    let
      (* COLA-compliant (nFft, hopLength, window) configurations *)
      val colaCfgs = Vector.fromList [
        (64, 16, SF.Hann),
        (64, 32, SF.Hann),
        (128, 32, SF.Hann),
        (128, 32, SF.Hamming),
        (128, 32, SF.Blackman),
        (256, 64, SF.Hann)
      ]
      val genStftCase =
        Gen.triple (
          Gen.elements colaCfgs,
          Gen.pair (Gen.intRange (100, 1800), Gen.intRange (200, 3200)),
          Gen.pair (genRealScaled (10, 60, 0.01), genRealScaled (10, 30, 0.01))
        )
      val arbStft = {
        gen = genStftCase,
        co = Co.int o (fn ((n, h, _), _, _) => n + h),
        show = fn ((n, h, _), (f1, f2), _) =>
          "nFft=" ^ Int.toString n ^ " hop=" ^ Int.toString h ^
          " f1=" ^ Int.toString f1 ^ " f2=" ^ Int.toString f2,
        eq = NONE
      }
      fun checkCola ((nFft, hop, win), (f1, f2), (a1, a2)) =
        let
          val sr = 16000
          val nSamples = 8 * nFft
          val freq1 = Real.fromInt f1
          val freq2 = Real.fromInt f2
          val audioSig =
            Audio.tabulate {
              frames = nSamples,
              sampleRate = sr,
              format = Audio.F64,
              layout = Audio.Mono,
              packing = Audio.Interleaved
            } (fn (i, _) =>
              let val t = Real.fromInt i / Real.fromInt sr
              in a1 * Math.sin (twoPi * freq1 * t) + a2 * Math.cos (twoPi * freq2 * t) end)
          val spec = SF.stft {
            nFft = nFft,
            hopLength = hop,
            winLength = nFft,
            window = win,
            center = true
          } audioSig
          val recon = SF.istft {
            hopLength = hop,
            winLength = nFft,
            window = win,
            sampleRate = sr,
            center = true
          } spec
          fun maxInteriorErr (i, mx) =
            if i >= nSamples - nFft then mx
            else
              let
                val d = Real.abs (Audio.getSampleF64 (audioSig, i, 0) - Audio.getSampleF64 (recon, i, 0))
              in
                maxInteriorErr (i + 1, Real.max (mx, d))
              end
          val err = maxInteriorErr (nFft, 0.0)
        in
          Tensor.dim (spec, 0) = nFft div 2 + 1
          andalso Audio.frameCount recon >= nSamples - nFft
          andalso err < 1.0e~6
        end
    in
      check ("SpeechFeature.stft/istft COLA reconstruction error < 1e-6",
        Check.passed (Check.check cfg "stft-istft-cola"
          (Prop.forAll arbStft (Prop.holds o checkCola))))
    end

  (* ---- 3. SpeechPhoneme IPA <-> ARPAbet <-> X-SAMPA & feature symmetry ---- *)

  fun propPhonemeRoundtripsAndSymmetry () =
    let
      val allInv = SP.ipaInventory ()
      val allVec = Vector.fromList allInv
      val arpaTokens = Vector.fromList [
        "IY0", "IY1", "IH0", "IH1", "EY1", "EH1", "AE1", "AA1", "AO1",
        "OW1", "UH1", "UW1", "AH0", "AH1", "ER0", "ER1", "AY1", "AW1", "OY1",
        "P", "B", "T", "D", "K", "G", "CH", "JH", "F", "V", "TH", "DH",
        "S", "Z", "SH", "ZH", "HH", "M", "N", "NG", "W", "R", "Y", "L", "SIL"
      ]

      fun isNonFusingSeq (ps : SP.phoneme list) : bool =
        let
          val ipaStr = SP.toIpaString ps
          val xsStr = SP.toXsampaString ps
          val arpaL = SP.toArpaList ps
        in
          List.length (SP.parseIpa ipaStr) = List.length ps
          andalso List.length (SP.parseXsampa xsStr) = List.length ps
          andalso SP.toArpaList (SP.parseIpa ipaStr) = arpaL
          andalso SP.toArpaList (SP.parseXsampa xsStr) = arpaL
        end

      val genPhonemeSeq =
        Gen.filter isNonFusingSeq
          (Gen.map SP.parseArpa (Gen.listOf (Gen.intRange (1, 5)) (Gen.elements arpaTokens)))

      val arbPhonemeSeq = {
        gen = genPhonemeSeq,
        co = Co.int o List.length,
        show = fn ps => String.concatWith " " (SP.toArpaList ps),
        eq = NONE
      }

      fun checkRoundtrips ps =
        let
          val ipa = SP.toIpaString ps
          val arpa = SP.toArpaList ps
          val xs = SP.toXsampaString ps
        in
          SP.ipaToArpa ipa = arpa
          andalso SP.arpaToIpa arpa = ipa
          andalso SP.ipaToXsampa ipa = xs
          andalso SP.xsampaToIpa xs = ipa
          andalso SP.arpaToXsampa arpa = xs
          andalso SP.xsampaToArpa xs = arpa
        end

      val genTriplePhonemes =
        Gen.triple (Gen.elements allVec, Gen.elements allVec, Gen.elements allVec)
      val arbTriplePhonemes = {
        gen = genTriplePhonemes,
        co = Co.int o (fn (p, _, _) => String.size (#ipa p)),
        show = fn (p, q, r) => #ipa p ^ "," ^ #ipa q ^ "," ^ #ipa r,
        eq = NONE
      }

      fun checkFeatureMetric (p, q, r) =
        let
          val dpp = SP.phonemeDistance (p, p)
          val dpq = SP.phonemeDistance (p, q)
          val dqp = SP.phonemeDistance (q, p)
          val dqr = SP.phonemeDistance (q, r)
          val dpr = SP.phonemeDistance (p, r)
          val fp = SP.featureVector p
        in
          Vector.length fp = 18
          andalso Vector.all (fn x => x >= 0.0 andalso x <= 1.0) fp
          andalso approxEq 1.0e~12 (dpp, 0.0)
          andalso dpq >= 0.0 andalso dpq <= 1.0 + 1.0e~12
          andalso approxEq 1.0e~12 (dpq, dqp)
          andalso dpr <= dpq + dqr + 1.0e~12
        end
    in
      check ("SpeechPhoneme IPA <-> ARPAbet <-> X-SAMPA round-trips",
        Check.passed (Check.check cfg "phoneme-6way-roundtrip"
          (Prop.forAll arbPhonemeSeq (Prop.holds o checkRoundtrips))));
      check ("SpeechPhoneme distinctive feature vector bounds, symmetry & triangle inequality",
        Check.passed (Check.check cfg "phoneme-feature-symmetry"
          (Prop.forAll arbTriplePhonemes (Prop.holds o checkFeatureMetric))))
    end

  (* ---- 4. SpeechTranscript .srt and .vtt serialize -> parse round-trips ---- *)

  fun propTranscriptSrtAndVttRoundtrip () =
    let
      val wordsVec = Vector.fromList [
        "hello", "world", "speech", "rune", "caf\195\169", "test", "quick", "fox"
      ]
      val spksVec = Vector.fromList ["Alice", "Bob", "Host"]
      val langsVec = Vector.fromList [NONE, SOME "en-US", SOME "nl"]

      val genLine =
        Gen.map (String.concatWith " ")
          (Gen.listOf (Gen.intRange (1, 5)) (Gen.elements wordsVec))
      val genCueText =
        Gen.map (String.concatWith "\n")
          (Gen.listOf (Gen.intRange (1, 2)) genLine)
      val genSpk =
        Gen.oneOf [Gen.return NONE, Gen.map SOME (Gen.elements spksVec)]
      val genSegSpec =
        Gen.triple (
          Gen.pair (Gen.intRange (0, 2000), Gen.intRange (50, 5000)),
          genCueText,
          genSpk
        )
      val genTranscriptCase =
        Gen.pair (Gen.elements langsVec, Gen.listOf (Gen.intRange (1, 6)) genSegSpec)

      val arbTranscript = {
        gen = genTranscriptCase,
        co = Co.int o (fn (_, xs) => List.length xs),
        show = fn (lang, xs) =>
          "lang=" ^ (case lang of SOME l => l | NONE => "NONE") ^
          " n=" ^ Int.toString (List.length xs),
        eq = NONE
      }

      fun buildMonotoneSegments (specs : ((int * int) * string * string option) list)
          : ST.segment list =
        let
          fun loop (_, _, [], acc) = List.rev acc
            | loop (idx, curMs, ((gapMs, durMs), txt, spk) :: rest, acc) =
                let
                  val startMs = curMs + gapMs
                  val endMs = startMs + durMs
                  val seg : ST.segment = {
                    id = idx,
                    startSec = Real.fromInt startMs / 1000.0,
                    endSec = Real.fromInt endMs / 1000.0,
                    text = txt,
                    speaker = spk,
                    confidence = NONE,
                    words = []
                  }
                in
                  loop (idx + 1, endMs, rest, seg :: acc)
                end
        in
          loop (0, 0, specs, [])
        end

      fun monotoneNonOverlapping ([] : ST.segment list) : bool = true
        | monotoneNonOverlapping (s :: rest) =
            let
              fun ok (prev : ST.segment, []) = #endSec prev >= #startSec prev
                | ok (prev, cur :: xs) =
                    #endSec prev >= #startSec prev
                    andalso #startSec cur >= #endSec prev - 1.0e~9
                    andalso ok (cur, xs)
            in
              ok (s, rest)
            end

      fun checkTranscript (langOpt, specs) =
        let
          val segs = buildMonotoneSegments specs
          val tr = ST.fromSegments {language = langOpt, segments = segs}

          (* SRT round-trip *)
          val srtStr = ST.toSrtString tr
          val srtRt = ST.fromSrtString srtStr
          val srtSegs = ST.segments srtRt
          val srtOk =
            List.length srtSegs = List.length segs
            andalso monotoneNonOverlapping srtSegs
            andalso ListPair.all (fn (orig, rt) =>
              approxEq 1.0e~6 (#startSec orig, #startSec rt)
              andalso approxEq 1.0e~6 (#endSec orig, #endSec rt)
              andalso #text orig = #text rt) (segs, srtSegs)

          (* VTT round-trip *)
          val vttStr = ST.toVttString tr
          val vttRt = ST.fromVttString vttStr
          val vttSegs = ST.segments vttRt
          val vttOk =
            ST.language vttRt = langOpt
            andalso List.length vttSegs = List.length segs
            andalso monotoneNonOverlapping vttSegs
            andalso ListPair.all (fn (orig, rt) =>
              approxEq 1.0e~6 (#startSec orig, #startSec rt)
              andalso approxEq 1.0e~6 (#endSec orig, #endSec rt)
              andalso #text orig = #text rt
              andalso #speaker orig = #speaker rt) (segs, vttSegs)
        in
          srtOk andalso vttOk
        end
    in
      check ("SpeechTranscript .srt & .vtt serialize -> parse round-trips",
        Check.passed (Check.check cfg "transcript-srt-vtt-roundtrip"
          (Prop.forAll arbTranscript (Prop.holds o checkTranscript))))
    end

  val tests =
    Test.describe "nlp/speech/props"
      [Test.it "window-bounds-and-povey" propWindowBounds,
       Test.it "stft-istft-cola" propStftIstftCola,
       Test.it "phoneme-roundtrips-and-symmetry" propPhonemeRoundtripsAndSymmetry,
       Test.it "transcript-srt-vtt-roundtrip" propTranscriptSrtAndVttRoundtrip]
end

structure SpeechPropsMain = Main (struct val name = "nlp/speech/props" val tests = SpeechPropsTests.tests end)
val () = SpeechPropsMain.main ()
