(* libraries: test/unit *)
(* Comprehensive unit tests for RandomEngine:
   - Official KAT vectors for all 7 engines (SplitMix64, MT19937-64, MRG32k3a,
     Wichmann-Hill 1..273, NagBasic, PCG64-DXSM, Xoshiro256++),
   - skipAhead === repeated draws (small, boundary, GF(2) jump-ahead, and huge additivity),
   - leapfrog === interleaved draws (plus nested leapfrog and skipAhead interaction),
   - split independence and engineOf preservation,
   - toString / fromString lossless round-trip and malformed token rejection,
   - statistical uniformity moments, realOpen strict (0, 1), int chi-squared,
     fillReal / fillRealOpen unboxed RealVector, toRandomGen, and Domain errors. *)
structure RandomEngineTest =
struct
  structure RE = RandomEngine

  fun check (name, holds) = Test.it name (fn () => Expect.check (name, holds))

  fun raisesDomain f =
    (ignore (f ()); false) handle Domain => true | _ => false

  fun approx (a : real, b : real, tol : real) : bool =
    Real.abs (a - b) <= tol

  fun drawWords (0, s, acc) = (List.rev acc, s)
    | drawWords (n, s, acc) =
        let val (w, s') = RE.word64 s
        in drawWords (n - 1, s', w :: acc) end

  fun drawReals (0, s, acc) = (List.rev acc, s)
    | drawReals (n, s, acc) =
        let val (x, s') = RE.real s
        in drawReals (n - 1, s', x :: acc) end

  fun sameRealLists ([], []) = true
    | sameRealLists (a :: ra, b :: rb) = Real.== (a, b) andalso sameRealLists (ra, rb)
    | sameRealLists _ = false

  fun nthWord (n : int, s : RE.state) : Word64.word * RE.state =
    if n <= 1 then RE.word64 s
    else nthWord (n - 1, #2 (RE.word64 s))

  val allEngines : (string * RE.engine) list = [
    ("SplitMix64", RE.SplitMix64),
    ("Mt19937_64", RE.Mt19937_64),
    ("Mrg32k3a", RE.Mrg32k3a),
    ("WichmannHill-1", RE.WichmannHill 1),
    ("WichmannHill-137", RE.WichmannHill 137),
    ("WichmannHill-273", RE.WichmannHill 273),
    ("NagBasic", RE.NagBasic),
    ("Pcg64", RE.Pcg64),
    ("Xoshiro256pp", RE.Xoshiro256pp)
  ]

  (* ---- 1. Known-Answer Tests (KAT) ---- *)

  val katTests =
    Test.describe "kat" [
      check ("splitmix64/matches-Random", fn () =>
        let
          fun cmp (0, _, _) = true
            | cmp (k, g, s) =
                let
                  val (w1, g') = Random.word64 g
                  val (w2, s') = RE.word64 s
                in
                  w1 = w2 andalso cmp (k - 1, g', s')
                end
          val (ga, gb) = Random.split (Random.fromSeed 0w42)
          val (sa, sb) = RE.split (RE.init (RE.SplitMix64, 0w42))
        in
          cmp (20, Random.fromSeed 0w0, RE.init (RE.SplitMix64, 0w0))
          andalso cmp (20, Random.fromSeed 0wx0123456789ABCDEF, RE.init (RE.SplitMix64, 0wx0123456789ABCDEF))
          andalso cmp (10, ga, sa)
          andalso cmp (10, gb, sb)
        end),

      check ("mt19937_64/seed-5489-OEIS-A221558-and-ISO-10000th", fn () =>
        let
          val s0 = RE.init (RE.Mt19937_64, 0w5489)
          val (ws, _) = drawWords (5, s0, [])
          val expected5 = [
            0w14514284786278117030,
            0w4620546740167642908,
            0w13109570281517897720,
            0w17462938647148434322,
            0w355488278567739596
          ]
          (* C++11 ISO [rand.predef] 10,000th output of std::mt19937_64(5489) *)
          val (w10000, _) = nthWord (10000, s0)
          (* Also verify GF(2) skipAhead(9999) matches 10,000th output directly! *)
          val (wSkip10000, _) = RE.word64 (RE.skipAhead (IntInf.fromInt 9999, s0))
        in
          ws = expected5
          andalso w10000 = 0w9981545732273789042
          andalso wSkip10000 = 0w9981545732273789042
        end),

      check ("mt19937_64/initArray-official-reference", fn () =>
        let
          val keys = Vector.fromList [0wx12345, 0wx23456, 0wx34567, 0wx45678]
          val s0 = RE.initArray (RE.Mt19937_64, keys)
          val (ws, _) = drawWords (5, s0, [])
          val expected = [
            0w7266447313870364031,
            0w4946485549665804864,
            0w16945909448695747420,
            0w16394063075524226720,
            0w4873882236456199058
          ]
        in
          ws = expected
        end),

      check ("mrg32k3a/LEcuyer-RngStreams-and-2^127-jump", fn () =>
        let
          val seed6 = Vector.fromList [0w12345, 0w12345, 0w12345, 0w12345, 0w12345, 0w12345]
          val s0 = RE.initArray (RE.Mrg32k3a, seed6)
          val (rs, _) = drawReals (5, s0, [])
          val expRs = [0.127011122047, 0.318527565397, 0.309186015583, 0.825846862927, 0.221629915782]
          val realsOk = ListPair.all (fn (a, b) => approx (a, b, 1e~11)) (rs, expRs)
          (* Jump 2^127 steps: exact L'Ecuyer Stream 2 state *)
          val jump127 = IntInf.<< (IntInf.fromInt 1, 0w127)
          val s2 = RE.skipAhead (jump127, s0)
          val expStream2 = RE.initArray (RE.Mrg32k3a,
            Vector.fromList [0w3692455944, 0w1366884236, 0w2968912127,
                             0w335948734, 0w4161675175, 0w475798818])
          val (wA, _) = drawWords (5, s2, [])
          val (wB, _) = drawWords (5, expStream2, [])
        in
          realsOk andalso wA = wB
        end),

      check ("pcg64/matches-NumPy-PCG64DXSM-and-advance", fn () =>
        let
          val s0 = RE.init (RE.Pcg64, 0w42)
          val (ws, _) = drawWords (3, s0, [])
          val exp3 = [0wx62D64C2FCD663698, 0wx92C1E0E6927BE081, 0wx463ABCA04EE180D9]
          val (wAdv, _) = RE.word64 (RE.skipAhead (IntInf.fromInt 123456789, s0))
        in
          ws = exp3 andalso wAdv = 0wxAE876021E0FAB80B
        end),

      check ("xoshiro256pp/Blackman-Vigna-and-2^128-jump", fn () =>
        let
          val s0 = RE.initArray (RE.Xoshiro256pp, Vector.fromList [0w1, 0w2, 0w3, 0w4])
          val (ws, _) = drawWords (5, s0, [])
          val exp5 = [
            0wx0000000002800001,
            0wx0000000003800067,
            0wx000CC00003800067,
            0wx000CC201994400B2,
            0wx8012A2019AC433CD
          ]
          val jump128 = IntInf.<< (IntInf.fromInt 1, 0w128)
          val (wJump, _) = RE.word64 (RE.skipAhead (jump128, s0))
        in
          ws = exp5 andalso wJump = 0wxEC879073673DF437
        end),

      check ("nagBasic/exact-13^13-mod-2^59", fn () =>
        let
          (* seed = 0 -> x0 = 1, x1 = 13^13 = 302875106592253 *)
          val s0 = RE.init (RE.NagBasic, 0w0)
          val (u1, s1) = RE.real s0
          val (u2, _) = RE.real s1
          val x1 = 0w302875106592253 : Word64.word
          val mask59 = 0wx07FFFFFFFFFFFFFF : Word64.word
          val x2 = Word64.andb (Word64.* (x1, x1), mask59)
          fun toR53 x =
            Real.fromLargeInt (Word64.toLargeInt (Word64.>> (x, 0w6))) / 9007199254740992.0
        in
          Real.== (u1, toR53 x1) andalso Real.== (u2, toR53 x2)
        end),

      check ("wichmannHill/273-streams-distinct-and-valid", fn () =>
        let
          fun drawFirst k = #1 (RE.real (RE.init (RE.WichmannHill k, 0w12345)))
          fun checkAll (k, ok) =
            if k > 273 then ok
            else
              let val x = drawFirst k
              in checkAll (k + 1, ok andalso 0.0 <= x andalso x < 1.0) end
          val x1 = drawFirst 1
          val x2 = drawFirst 2
          val x137 = drawFirst 137
          val x273 = drawFirst 273
        in
          checkAll (1, true)
          andalso not (Real.== (x1, x2))
          andalso not (Real.== (x1, x137))
          andalso not (Real.== (x1, x273))
          andalso not (Real.== (x2, x273))
        end)
    ]

  (* ---- 2. skipAhead === repeated draws & additivity ---- *)

  val skipTests =
    Test.describe "skipAhead" (
      List.map (fn (name, eng) =>
        check (name ^ "/exact-and-additive", fn () =>
          let
            val s0 = RE.init (eng, 0w987654321)
            (* Check small & boundary skip distances *)
            val smallKs = [0, 1, 7, 311, 312, 313, 500]
            fun checkSmall k =
              let
                val sDirect = #2 (drawWords (k, s0, []))
                val sSkipped = RE.skipAhead (IntInf.fromInt k, s0)
                val (wD, _) = drawWords (6, sDirect, [])
                val (wS, _) = drawWords (6, sSkipped, [])
                val (rD, _) = drawReals (6, sDirect, [])
                val (rS, _) = drawReals (6, sSkipped, [])
              in
                wD = wS andalso sameRealLists (rD, rS)
              end
            (* Check large skip 5000 (triggers MT19937-64 & Xoshiro256++ GF(2) jump!) *)
            val sDir5000 = #2 (drawWords (5000, s0, []))
            val sSkp5000 = RE.skipAhead (IntInf.fromInt 5000, s0)
            val ok5000 = #1 (drawWords (6, sDir5000, [])) = #1 (drawWords (6, sSkp5000, []))
            (* Check skip from mid-stream state (tests MT19937-64 mti = 137!) *)
            val sMid = #2 (drawWords (137, s0, []))
            val sMidDir = #2 (drawWords (4500, sMid, []))
            val sMidSkp = RE.skipAhead (IntInf.fromInt 4500, sMid)
            val okMid = #1 (drawWords (6, sMidDir, [])) = #1 (drawWords (6, sMidSkp, []))
            (* Check huge additivity: skip(A, skip(B, s)) == skip(A + B, s) *)
            val bigA = IntInf.+ (IntInf.<< (IntInf.fromInt 1, 0w64), IntInf.fromInt 12345)
            val bigB = IntInf.+ (IntInf.<< (IntInf.fromInt 1, 0w80), IntInf.fromInt 67890)
            val sAB = RE.skipAhead (bigA, RE.skipAhead (bigB, s0))
            val sSum = RE.skipAhead (IntInf.+ (bigA, bigB), s0)
            val okAdd = #1 (drawWords (5, sAB, [])) = #1 (drawWords (5, sSum, []))
          in
            List.all checkSmall smallKs andalso ok5000 andalso okMid andalso okAdd
          end))
      allEngines
    )

  (* ---- 3. leapfrog === interleaved draws ---- *)

  val leapfrogTests =
    Test.describe "leapfrog" (
      List.map (fn (name, eng) =>
        check (name ^ "/interleaved-4-streams-and-nested", fn () =>
          let
            val s0 = RE.init (eng, 0w314159265)
            val (baseW, _) = drawWords (80, s0, [])
            val (baseR, _) = drawReals (80, s0, [])
            val baseWv = Vector.fromList baseW
            val baseRv = Vector.fromList baseR
            fun checkSub idx =
              let
                val sub = RE.leapfrog {streams = 4, index = idx} s0
                val (subW, _) = drawWords (20, sub, [])
                val (subR, _) = drawReals (20, sub, [])
                val expW = List.tabulate (20, fn k => Vector.sub (baseWv, 4 * k + idx))
                val expR = List.tabulate (20, fn k => Vector.sub (baseRv, 4 * k + idx))
                (* Also verify skipAhead on leapfrogged stream *)
                val subSkp = RE.skipAhead (IntInf.fromInt 7, sub)
                val (wSkp, _) = RE.word64 subSkp
              in
                subW = expW andalso sameRealLists (subR, expR)
                andalso wSkp = Vector.sub (baseWv, 4 * 7 + idx)
              end
            (* Nested leapfrog: stream 1 of 2 inside stream 1 of 2 => indices 3, 7, 11, ... *)
            val nested = RE.leapfrog {streams = 2, index = 1} (RE.leapfrog {streams = 2, index = 1} s0)
            val (nestW, _) = drawWords (10, nested, [])
            val expNestW = List.tabulate (10, fn k => Vector.sub (baseWv, 4 * k + 3))
          in
            checkSub 0 andalso checkSub 1 andalso checkSub 2 andalso checkSub 3
            andalso nestW = expNestW
          end))
      allEngines
    )

  (* ---- 4. Serialization round-trip & malformed rejection ---- *)

  val serialTests =
    Test.describe "serialization" [
      check ("round-trip-all-engines-normal-and-leapfrog", fn () =>
        List.all (fn (_, eng) =>
          let
            val s0 = RE.init (eng, 0w77777)
            val s1 = #2 (drawWords (13, s0, []))
            val s2 = RE.leapfrog {streams = 5, index = 2} s1
            val s3 = #2 (drawWords (4, s2, []))
            fun checkOne st =
              let val tok = RE.toString st
              in
                case RE.fromString tok of
                  NONE => false
                | SOME restored =>
                    RE.toString restored = tok
                    andalso RE.engineOf restored = eng
                    andalso #1 (drawWords (10, st, [])) = #1 (drawWords (10, restored, []))
                    andalso sameRealLists (#1 (drawReals (10, st, [])), #1 (drawReals (10, restored, [])))
              end
          in
            checkOne s0 andalso checkOne s1 andalso checkOne s2 andalso checkOne s3
          end)
        allEngines),

      check ("malformed-tokens-return-NONE", fn () =>
        let
          val zeros4992 = CharVector.tabulate (4992, fn _ => #"0")
          val bad = [
            "",
            "UNKNOWN:1:0",
            "SM64:0:0000000000000001:0000000000000001",
            "SM64:1:0000000000000001:0000000000000002",
            "MT64:1:313:" ^ zeros4992,
            "MT64:1:0:" ^ zeros4992,
            "MT64:1:0:ABCDEF",
            "MRG32K3A:1:0:0:0:1:2:3",
            "MRG32K3A:1:1:2:3:0:0:0",
            "MRG32K3A:1:FFFFFFFF:1:2:1:2:3",
            "WH:0:1:1:1:1:1",
            "WH:274:1:1:1:1:1",
            "WH:1:1:0:1:1:1",
            "NAGBASIC:1:0000000000000002",
            "NAGBASIC:1:0800000000000001",
            "PCG64:1:0:0:0:2",
            "XOSHIRO256PP:1:0:0:0:0"
          ]
        in
          List.all (fn t => not (Option.isSome (RE.fromString t))) bad
        end)
    ]

  (* ---- 5. Statistical uniformity, split, fillReal, int, toRandomGen, errors ---- *)

  val statsAndApiTests =
    Test.describe "stats-and-api" [
      check ("uniform-moments-and-realOpen-all-engines", fn () =>
        List.all (fn (_, eng) =>
          let
            val s0 = RE.init (eng, 0w20261230)
            val n = 10000
            val (v, s1) = RE.fillReal (n, s0)
            val lenOk = RealVector.length v = n
            val rangeOk = RealVector.all (fn x => 0.0 <= x andalso x < 1.0) v
            val sum = RealVector.foldl op+ 0.0 v
            val mean = sum / Real.fromInt n
            val sqDiff = RealVector.foldl (fn (x, acc) => acc + (x - mean) * (x - mean)) 0.0 v
            val var = sqDiff / Real.fromInt n
            val (vOpen, _) = RE.fillRealOpen (2000, s1)
            val openOk =
              RealVector.length vOpen = 2000
              andalso RealVector.all (fn x => 0.0 < x andalso x < 1.0 andalso Real.isFinite (Math.ln x)) vOpen
          in
            lenOk andalso rangeOk andalso openOk
            andalso approx (mean, 0.5, 0.025)
            andalso approx (var, 1.0 / 12.0, 0.01)
          end)
        allEngines),

      check ("int-chi2-and-bounds", fn () =>
        List.all (fn (_, eng) =>
          let
            val counts = Array.array (7, 0)
            fun go (0, _) = true
              | go (i, s) =
                  let val (x, s') = RE.int (~3, 3) s
                  in
                    if x < ~3 orelse x > 3 then false
                    else (Array.update (counts, x + 3, Array.sub (counts, x + 3) + 1); go (i - 1, s'))
                  end
            val okBounds = go (7000, RE.init (eng, 0w555))
            val chi2 = Array.foldl (fn (c, acc) =>
              let val d = Real.fromInt c - 1000.0 in acc + d * d / 1000.0 end) 0.0 counts
          in
            okBounds andalso chi2 < 26.0
          end)
        allEngines),

      check ("split-preserves-engine-and-diverges", fn () =>
        List.all (fn (_, eng) =>
          let
            val s0 = RE.init (eng, 0w11111)
            val (a, b) = RE.split s0
            val (a1, a2) = RE.split a
            val (b1, b2) = RE.split b
            val (wa, _) = drawWords (5, a1, [])
            val (wb, _) = drawWords (5, a2, [])
            val (wc, _) = drawWords (5, b1, [])
            val (wd, _) = drawWords (5, b2, [])
          in
            RE.engineOf a = eng andalso RE.engineOf b = eng
            andalso wa <> wb andalso wa <> wc andalso wa <> wd
            andalso wb <> wc andalso wb <> wd andalso wc <> wd
          end)
        allEngines),

      check ("toRandomGen-produces-independent-gens", fn () =>
        List.all (fn (_, eng) =>
          let
            val s0 = RE.init (eng, 0w4242)
            val (g1, s1) = RE.toRandomGen s0
            val (g2, _) = RE.toRandomGen s1
            val (w1, _) = Random.word64 g1
            val (w2, _) = Random.word64 g2
          in
            w1 <> w2
          end)
        allEngines),

      check ("domain-errors", fn () =>
        let
          val s = RE.init (RE.SplitMix64, 0w1)
        in
          raisesDomain (fn () => RE.init (RE.WichmannHill 0, 0w1))
          andalso raisesDomain (fn () => RE.init (RE.WichmannHill 274, 0w1))
          andalso raisesDomain (fn () => RE.initArray (RE.SplitMix64, Vector.fromList []))
          andalso raisesDomain (fn () => RE.initArray (RE.WichmannHill 0, Vector.fromList [0w1]))
          andalso raisesDomain (fn () => RE.skipAhead (IntInf.fromInt ~1, s))
          andalso raisesDomain (fn () => RE.leapfrog {streams = 0, index = 0} s)
          andalso raisesDomain (fn () => RE.leapfrog {streams = ~2, index = 0} s)
          andalso raisesDomain (fn () => RE.leapfrog {streams = 4, index = ~1} s)
          andalso raisesDomain (fn () => RE.leapfrog {streams = 4, index = 4} s)
          andalso raisesDomain (fn () => RE.int (5, 4) s)
          andalso raisesDomain (fn () => RE.fillReal (~1, s))
          andalso raisesDomain (fn () => RE.fillRealOpen (~1, s))
          andalso RealVector.length (#1 (RE.fillReal (0, s))) = 0
          andalso RealVector.length (#1 (RE.fillRealOpen (0, s))) = 0
        end)
    ]

  val tests =
    Test.describe "random/engine" [
      katTests,
      skipTests,
      leapfrogTests,
      serialTests,
      statsAndApiTests
    ]
end

structure RandomEngineTestMain = Main (struct val name = "random/engine" val tests = RandomEngineTest.tests end)
val () = RandomEngineTestMain.main ()
