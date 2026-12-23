(* libraries: test/unit test/property collections binary audio math/float tensor tensor/io xml json nlp nlp/speech *)
(* QuickCheck property tests for lib/nlp/speech invariants (M18b). *)
structure SpeechPropsTests =
struct
  val check = Expect.that

  structure SE = SpeechError
  structure SF = SpeechFeature
  structure SP = SpeechPhoneme
  structure ST = SpeechTranscript
  structure SW = SpeechWhisper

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

  fun cDist ({re = r1, im = i1} : TensorDtype.complex128,
             {re = r2, im = i2} : TensorDtype.complex128) : real =
    Math.sqrt ((r1 - r2) * (r1 - r2) + (i1 - i2) * (i1 - i2))

  fun genRealScaled (lo : int, hi : int, scale : real) : real Gen.gen =
    Gen.map (fn k => Real.fromInt k * scale) (Gen.intRange (lo, hi))

  (* ---- 1. SpeechFeature FFT / IFFT and RFFT / IRFFT round-trips ---- *)

  fun propFftAndRfftRoundtrip () =
    let
      (* Both radix-2 power-of-2 and Bluestein prime lengths *)
      val fftLengths = Vector.fromList [2, 3, 4, 5, 7, 8, 11, 13, 16, 17, 23, 32, 47, 64, 97]
      val genComplexCase =
        Gen.bind (Gen.elements fftLengths) (fn n =>
          Gen.map (fn vals => (n, vals))
            (Gen.listOf (Gen.return n)
              (Gen.pair (genRealScaled (~500, 500, 0.01),
                         genRealScaled (~500, 500, 0.01)))))
      val arbComplex = {
        gen = genComplexCase,
        co = Co.int o #1,
        show = fn (n, _) => "fft-n=" ^ Int.toString n,
        eq = NONE
      }
      fun checkComplex (n, pairs) =
        let
          val xVec = Vector.fromList (List.map (fn (r, i) => {re = r, im = i}) pairs)
          val x = Tensor.fromVector TensorDtype.c128 ([n], xVec)
          val spec = SF.fft x
          val recT = SF.ifft spec
          val recVec = Tensor.toVector recT
          val maxErr =
            Vector.foldli (fn (i, v, mx) =>
              Real.max (mx, cDist (v, Vector.sub (xVec, i)))) 0.0 recVec
        in
          Tensor.shape spec = [n]
          andalso Tensor.shape recT = [n]
          andalso maxErr < 1.0e~9
        end

      val genRealCase =
        Gen.bind (Gen.elements fftLengths) (fn n =>
          Gen.map (fn vals => (n, vals))
            (Gen.listOf (Gen.return n) (genRealScaled (~500, 500, 0.01))))
      val arbReal = {
        gen = genRealCase,
        co = Co.int o #1,
        show = fn (n, _) => "rfft-n=" ^ Int.toString n,
        eq = NONE
      }
      fun checkReal (n, xs) =
        let
          val rv = RealVector.fromList xs
          val rt = Tensor.fromRealVector ([n], rv)
          val spec = SF.rfft rt
          val recT = SF.irfft n spec
          val recV = Tensor.toRealVector recT
          val maxErr =
            RealVector.foldli (fn (i, v, mx) =>
              Real.max (mx, Real.abs (v - RealVector.sub (rv, i)))) 0.0 recV
        in
          Tensor.shape spec = [n div 2 + 1]
          andalso Tensor.shape recT = [n]
          andalso maxErr < 1.0e~9
        end
    in
      check ("SpeechFeature.fft/ifft round-trip < 1e-9 (radix-2 & Bluestein primes)",
        Check.passed (Check.check cfg "fft-ifft-roundtrip"
          (Prop.forAll arbComplex (Prop.holds o checkComplex))));
      check ("SpeechFeature.rfft/irfft round-trip < 1e-9 (radix-2 & Bluestein primes)",
        Check.passed (Check.check cfg "rfft-irfft-roundtrip"
          (Prop.forAll arbReal (Prop.holds o checkReal))))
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

  (* ---- 5. SpeechWhisper GGUF F32/F16/Q8_0/Q4_0/Q4_1 quant/dequant bounds ---- *)

  fun f16Bits (x : real) : int =
    Word16.toInt (TensorDtype.Float16.toBits (TensorDtype.Float16.fromReal x))

  fun f16Round (x : real) : real =
    TensorDtype.Float16.toReal (TensorDtype.Float16.fromReal x)

  fun pushGgufStr (b : ByteBuf.t, s : string) : unit =
    (ByteBuf.pushU64LE (b, IntInf.fromInt (String.size s));
     ByteBuf.pushString (b, s))

  fun pushGgufKvU32 (b : ByteBuf.t, k : string, v : int) : unit =
    (pushGgufStr (b, k);
     ByteBuf.pushU32LE (b, 0w4);
     ByteBuf.pushU32LE (b, Word32.fromInt v))

  fun pushGgufKvStrArr (b : ByteBuf.t, k : string, xs : string list) : unit =
    (pushGgufStr (b, k);
     ByteBuf.pushU32LE (b, 0w9);
     ByteBuf.pushU32LE (b, 0w8);
     ByteBuf.pushU64LE (b, IntInf.fromInt (List.length xs));
     List.app (fn s => pushGgufStr (b, s)) xs)

  fun pushGgufTensorInfo (b : ByteBuf.t, name : string, dims : int list, ggmlType : int, off : int) : unit =
    (pushGgufStr (b, name);
     ByteBuf.pushU32LE (b, Word32.fromInt (List.length dims));
     List.app (fn d => ByteBuf.pushU64LE (b, IntInf.fromInt d)) dims;
     ByteBuf.pushU32LE (b, Word32.fromInt ggmlType);
     ByteBuf.pushU64LE (b, IntInf.fromInt off))

  fun tensorToRealList (t : Real32.real Tensor.t) : real list =
    let
      val raw = Tensor.toCompactBytes (Tensor.contiguous t)
      val n = Tensor.size t
    in
      List.tabulate (n, fn i => BinaryFloat.getF32LE (raw, i * 4))
    end

  fun encodeF32Block (xs : real list) : Word8Vector.vector =
    let
      val b = ByteBuf.new (4 * List.length xs)
      val () = List.app (fn x => ByteBuf.pushF32LE (b, x)) xs
    in
      ByteBuf.toVector b
    end

  fun encodeF16Block (xs : real list) : Word8Vector.vector =
    let
      val b = ByteBuf.new (2 * List.length xs)
      val () = List.app (fn x => ByteBuf.pushU16LE (b, f16Bits x)) xs
    in
      ByteBuf.toVector b
    end

  fun encodeQ8_0Block (d : real, qs : int list) : Word8Vector.vector =
    let
      val b = ByteBuf.new 34
      val () = ByteBuf.pushU16LE (b, f16Bits d)
      val () = List.app (fn q =>
        let val u = if q < 0 then 256 + q else q
        in ByteBuf.pushIntByte (b, u) end) qs
    in
      ByteBuf.toVector b
    end

  fun encodeQ4_0Block (d : real, qs : int list) : Word8Vector.vector =
    let
      val b = ByteBuf.new 18
      val () = ByteBuf.pushU16LE (b, f16Bits d)
      val v = Vector.fromList qs
      fun loop j =
        if j >= 16 then ()
        else
          let
            val lo = Vector.sub (v, j) + 8
            val hi = Vector.sub (v, j + 16) + 8
          in
            ByteBuf.pushIntByte (b, lo + 16 * hi);
            loop (j + 1)
          end
    in
      loop 0;
      ByteBuf.toVector b
    end

  fun encodeQ4_1Block (d : real, m : real, qs : int list) : Word8Vector.vector =
    let
      val b = ByteBuf.new 20
      val () = ByteBuf.pushU16LE (b, f16Bits d)
      val () = ByteBuf.pushU16LE (b, f16Bits m)
      val v = Vector.fromList qs
      fun loop j =
        if j >= 16 then ()
        else
          let
            val lo = Vector.sub (v, j)
            val hi = Vector.sub (v, j + 16)
          in
            ByteBuf.pushIntByte (b, lo + 16 * hi);
            loop (j + 1)
          end
    in
      loop 0;
      ByteBuf.toVector b
    end

  fun propWhisperGgufQuantBounds () =
    let
      val genBlockVals = Gen.listOf (Gen.return 32) (genRealScaled (~500, 500, 0.01))
      val genScale = genRealScaled (~200, 200, 0.01)
      val genMin = genRealScaled (~200, 200, 0.01)
      val genQCase = Gen.triple (genBlockVals, genScale, genMin)
      val arbQCase = {
        gen = genQCase,
        co = Co.int o (fn (xs, _, _) => List.length xs),
        show = fn (_, d, m) => "d=" ^ Real.toString d ^ " m=" ^ Real.toString m,
        eq = NONE
      }

      fun roundIntClamp (x : real, lo : int, hi : int) : int =
        let val r = Real.round x
        in if r < lo then lo else if r > hi then hi else r end

      fun checkQuant (xs, dRaw, mRaw) =
        let
          (* Quantize xs[0..31] into Q8_0, Q4_0, Q4_1 and also test arbitrary scale/min *)
          val maxAbs = List.foldl (fn (x, mx) => Real.max (mx, Real.abs x)) 0.0 xs
          val minVal = List.foldl Real.min (hd xs) (tl xs)
          val maxVal = List.foldl Real.max (hd xs) (tl xs)

          val dQ8 = if maxAbs < 1.0e~6 then 0.0 else maxAbs / 127.0
          val dQ8F16 = f16Round dQ8
          val q8Ints =
            if Real.abs dQ8F16 < 1.0e~9 then List.tabulate (32, fn _ => 0)
            else List.map (fn x => roundIntClamp (x / dQ8F16, ~128, 127)) xs

          val dQ40 = if maxAbs < 1.0e~6 then 0.0 else maxAbs / 7.0
          val dQ40F16 = f16Round dQ40
          val q40Ints =
            if Real.abs dQ40F16 < 1.0e~9 then List.tabulate (32, fn _ => 0)
            else List.map (fn x => roundIntClamp (x / dQ40F16, ~8, 7)) xs

          val span = maxVal - minVal
          val dQ41 = if span < 1.0e~6 then 0.0 else span / 15.0
          val dQ41F16 = f16Round dQ41
          val mQ41F16 = f16Round minVal
          val q41Ints =
            if Real.abs dQ41F16 < 1.0e~9 then List.tabulate (32, fn _ => 0)
            else List.map (fn x => roundIntClamp ((x - mQ41F16) / dQ41F16, 0, 15)) xs

          (* Also include signed scale/min block with dRaw, mRaw *)
          val dRawF16 = f16Round dRaw
          val mRawF16 = f16Round mRaw
          val rawQ41Ints = List.tabulate (32, fn i => (i * 5 + 3) mod 16)

          val pF32 = encodeF32Block xs
          val pF16 = encodeF16Block xs
          val pQ8 = encodeQ8_0Block (dQ8, q8Ints)
          val pQ40 = encodeQ4_0Block (dQ40, q40Ints)
          val pQ41 = encodeQ4_1Block (dQ41, minVal, q41Ints)
          val pQ41Signed = encodeQ4_1Block (dRaw, mRaw, rawQ41Ints)

          fun align32 n = ((n + 31) div 32) * 32
          val off0 = 0
          val off1 = align32 (off0 + Word8Vector.length pF32)
          val off2 = align32 (off1 + Word8Vector.length pF16)
          val off3 = align32 (off2 + Word8Vector.length pQ8)
          val off4 = align32 (off3 + Word8Vector.length pQ40)
          val off5 = align32 (off4 + Word8Vector.length pQ41)

          val buf = ByteBuf.new 1024
          val () = ByteBuf.pushString (buf, "GGUF")
          val () = ByteBuf.pushU32LE (buf, 0w3)
          val () = ByteBuf.pushU64LE (buf, IntInf.fromInt 6)
          val () = ByteBuf.pushU64LE (buf, IntInf.fromInt 12)
          val () = pushGgufKvU32 (buf, "general.alignment", 32)
          val () = pushGgufKvU32 (buf, "whisper.encoder.mel_count", 80)
          val () = pushGgufKvU32 (buf, "whisper.encoder.context_length", 4)
          val () = pushGgufKvU32 (buf, "whisper.encoder.embedding_length", 8)
          val () = pushGgufKvU32 (buf, "whisper.encoder.attention.head_count", 2)
          val () = pushGgufKvU32 (buf, "whisper.encoder.block_count", 1)
          val () = pushGgufKvU32 (buf, "whisper.decoder.context_length", 8)
          val () = pushGgufKvU32 (buf, "whisper.decoder.embedding_length", 8)
          val () = pushGgufKvU32 (buf, "whisper.decoder.attention.head_count", 2)
          val () = pushGgufKvU32 (buf, "whisper.decoder.block_count", 1)
          val () = pushGgufKvU32 (buf, "whisper.vocab_size", 4)
          val () = pushGgufKvStrArr (buf, "tokenizer.ggml.tokens", [
            "<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "ok"
          ])
          val () = pushGgufTensorInfo (buf, "w_f32", [32], 0, off0)
          val () = pushGgufTensorInfo (buf, "w_f16", [32], 1, off1)
          val () = pushGgufTensorInfo (buf, "w_q8_0", [32], 8, off2)
          val () = pushGgufTensorInfo (buf, "w_q4_0", [32], 2, off3)
          val () = pushGgufTensorInfo (buf, "w_q4_1", [32], 3, off4)
          val () = pushGgufTensorInfo (buf, "w_q4_1s", [32], 3, off5)
          val () = ByteBuf.padAlign (buf, 32)
          val base = ByteBuf.length buf
          val () = ByteBuf.pushBytes (buf, pF32)
          val () = ByteBuf.pushZeros (buf, (base + off1) - ByteBuf.length buf)
          val () = ByteBuf.pushBytes (buf, pF16)
          val () = ByteBuf.pushZeros (buf, (base + off2) - ByteBuf.length buf)
          val () = ByteBuf.pushBytes (buf, pQ8)
          val () = ByteBuf.pushZeros (buf, (base + off3) - ByteBuf.length buf)
          val () = ByteBuf.pushBytes (buf, pQ40)
          val () = ByteBuf.pushZeros (buf, (base + off4) - ByteBuf.length buf)
          val () = ByteBuf.pushBytes (buf, pQ41)
          val () = ByteBuf.pushZeros (buf, (base + off5) - ByteBuf.length buf)
          val () = ByteBuf.pushBytes (buf, pQ41Signed)

          val model = SW.loadGgufWithLimits SE.strict (ByteBuf.toVector buf)
          val outF32 = tensorToRealList (valOf (SW.getTensor (model, "w_f32")))
          val outF16 = tensorToRealList (valOf (SW.getTensor (model, "w_f16")))
          val outQ8 = tensorToRealList (valOf (SW.getTensor (model, "w_q8_0")))
          val outQ40 = tensorToRealList (valOf (SW.getTensor (model, "w_q4_0")))
          val outQ41 = tensorToRealList (valOf (SW.getTensor (model, "w_q4_1")))
          val outQ41S = tensorToRealList (valOf (SW.getTensor (model, "w_q4_1s")))

          val allFinite =
            List.all (fn lst => List.all Real.isFinite lst)
              [outF32, outF16, outQ8, outQ40, outQ41, outQ41S]

          val f32Ok = ListPair.all (fn (a, b) => approxEq 1.0e~6 (a, b)) (xs, outF32)
          val f16Ok = ListPair.all (fn (a, b) =>
            approxEq (0.002 * Real.abs a + 1.0e~3) (a, b)) (xs, outF16)

          (* Q8_0 dequant matches dQ8F16 * q and stays within quantization step bound *)
          val q8StepTol = 0.55 * Real.abs dQ8F16 + 0.02
          val q8ExactOk = ListPair.all (fn (q, y) =>
            approxEq 1.0e~4 (dQ8F16 * Real.fromInt q, y)) (q8Ints, outQ8)
          val q8BoundOk = ListPair.all (fn (x, y) =>
            approxEq q8StepTol (x, y)
            andalso y >= ~128.0 * Real.abs dQ8F16 - 1.0e~4
            andalso y <= 127.0 * Real.abs dQ8F16 + 1.0e~4) (xs, outQ8)

          (* Q4_0 dequant matches dQ40F16 * q and stays within [-8*d, 7*d] & step bound *)
          val q40StepTol = 0.55 * Real.abs dQ40F16 + 0.02
          val q40ExactOk = ListPair.all (fn (q, y) =>
            approxEq 1.0e~4 (dQ40F16 * Real.fromInt q, y)) (q40Ints, outQ40)
          val q40BoundOk = ListPair.all (fn (x, y) =>
            approxEq q40StepTol (x, y)
            andalso y >= ~8.0 * Real.abs dQ40F16 - 1.0e~4
            andalso y <= 7.0 * Real.abs dQ40F16 + 1.0e~4) (xs, outQ40)

          (* Q4_1 dequant matches dQ41F16 * q + mQ41F16 and stays within step bound *)
          val q41StepTol = 0.55 * Real.abs dQ41F16 + 0.02
          val q41ExactOk = ListPair.all (fn (q, y) =>
            approxEq 1.0e~4 (dQ41F16 * Real.fromInt q + mQ41F16, y)) (q41Ints, outQ41)
          val q41BoundOk = ListPair.all (fn (x, y) =>
            approxEq q41StepTol (x, y)
            andalso y >= mQ41F16 - 1.0e~4
            andalso y <= mQ41F16 + 15.0 * Real.abs dQ41F16 + 1.0e~4) (xs, outQ41)

          (* Arbitrary signed scale & min Q4_1 block finite & exact bounds *)
          val sLo = Real.min (mRawF16, mRawF16 + 15.0 * dRawF16) - 1.0e~4
          val sHi = Real.max (mRawF16, mRawF16 + 15.0 * dRawF16) + 1.0e~4
          val q41SOk = ListPair.all (fn (q, y) =>
            approxEq 1.0e~4 (dRawF16 * Real.fromInt q + mRawF16, y)
            andalso y >= sLo andalso y <= sHi) (rawQ41Ints, outQ41S)
        in
          allFinite
          andalso f32Ok andalso f16Ok
          andalso q8ExactOk andalso q8BoundOk
          andalso q40ExactOk andalso q40BoundOk
          andalso q41ExactOk andalso q41BoundOk
          andalso q41SOk
        end
    in
      check ("SpeechWhisper GGUF F32/F16/Q8_0/Q4_0/Q4_1 quant/dequant bounds & finiteness",
        Check.passed (Check.check cfg "whisper-gguf-quant-bounds"
          (Prop.forAll arbQCase (Prop.holds o checkQuant))))
    end

  val tests =
    Test.describe "nlp/speech/props"
      [Test.it "fft-and-rfft-roundtrip" propFftAndRfftRoundtrip,
       Test.it "stft-istft-cola" propStftIstftCola,
       Test.it "phoneme-roundtrips-and-symmetry" propPhonemeRoundtripsAndSymmetry,
       Test.it "transcript-srt-vtt-roundtrip" propTranscriptSrtAndVttRoundtrip,
       Test.it "whisper-gguf-quant-bounds" propWhisperGgufQuantBounds]
end

structure SpeechPropsMain = Main (struct val name = "nlp/speech/props" val tests = SpeechPropsTests.tests end)
val () = SpeechPropsMain.main ()
