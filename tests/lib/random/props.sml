(* libraries: test/unit *)
(* What lib/random promises besides its known answers: uniform draws (a
   chi-squared test at p = 0.001, with fixed seeds, so the verdict is the
   same at every run), reals from 53 bits, the errors it raises, and tokens
   that make a generator again. One test for each. *)
structure RandomProps =
struct
  (* a test that holds when holds () is true, and fails when it is false or
     raises *)
  fun check (name, holds) = Test.it name (fn () => Expect.check (name, holds))

  (* chi-squared of k equally likely outcomes of draw, over n draws *)
  fun chi2 (k, n, draw, g) =
    let
      val counts = Array.array (k, 0)
      fun go (0, _) = ()
        | go (i, g) = let val (x, g) = draw g in Array.update (counts, x, Array.sub (counts, x) + 1); go (i - 1, g) end
      val () = go (n, g)
      val e = real n / real k
    in
      Array.foldl (fn (c, s) => s + (real c - e) * (real c - e) / e) 0.0 counts
    end

  val tests =
    Test.describe "random/props"
      [check ("below/chi2-6", fn () =>
         chi2 (6, 60000, fn g => let val (x, g) = Random.below 0w6 g in (Word64.toInt x, g) end, Random.fromSeed 0w1) < 20.52),
       check ("int/chi2-7", fn () =>
         chi2 (7, 70000, fn g => let val (x, g) = Random.int (~3, 3) g in (x + 3, g) end, Random.fromSeed 0w2) < 22.46),
       check ("bool/chi2", fn () =>
         chi2 (2, 100000, fn g => let val (b, g) = Random.bool g in (if b then 1 else 0, g) end, Random.fromSeed 0w3) < 10.83),
       check ("below/chi2-3-of-2^63+1", fn () =>
         chi2 (3, 30000, fn g => let val (x, g) = Random.below 0wx8000000000000001 g
                                 in (Word64.toInt (Word64.div (x, 0wx2AAAAAAAAAAAAAAB)), g) end,
               Random.fromSeed 0w4) < 13.82),

       check ("real/range-and-mean", fn () =>
         let
           fun go (0, _, sum, ok) = (sum, ok)
             | go (i, g, sum, ok) = let val (x, g) = Random.real g in go (i - 1, g, sum + x, ok andalso 0.0 <= x andalso x < 1.0) end
           val (sum, ok) = go (100000, Random.fromSeed 0w5, 0.0, true)
         in
           ok andalso Real.abs (sum / 100000.0 - 0.5) < 0.005
         end),
       check ("real/53-high-bits", fn () =>
         let
           val g = Random.fromSeed 0w6
           val (x, _) = Random.real g
           val (w, _) = Random.word64 g
         in
           Real.== (x, Real.fromLargeInt (Word64.toLargeInt (Word64.>> (w, 0w11))) / 9007199254740992.0)
         end),
       check ("real/exact-extremes", fn () =>
         let
           (* seed whose first word64 is 0w0 *)
           val gZero = Random.fromSeed 0wx61C8864680B583EB
           val (w0, _) = Random.word64 gZero
           val (r0, _) = Random.real gZero
           val (b0, _) = Random.bool gZero
           (* seed whose first word64 is 0wxFFFFFFFFFFFFFFFF *)
           val gMax = Random.fromSeed 0wx31628AF67B2131AB
           val (wMax, _) = Random.word64 gMax
           val (rMax, _) = Random.real gMax
           val (bMax, _) = Random.bool gMax
           val expectedMax = 9007199254740991.0 / 9007199254740992.0
         in
           w0 = 0w0 andalso Real.== (r0, 0.0) andalso not b0
           andalso wMax = 0wxFFFFFFFFFFFFFFFF
           andalso Real.== (rMax, expectedMax) andalso rMax < 1.0 andalso bMax
         end),

       check ("below/zero-raises-Domain", fn () => (ignore (Random.below 0w0 (Random.fromSeed 0w0)); false) handle Domain => true),
       check ("below/power-of-two", fn () =>
         let
           val g = Random.fromSeed 0w17
           val (w, gW) = Random.word64 g
           val (x1, g1) = Random.below 0w1 g
           val (x63, g63) = Random.below 0wx8000000000000000 g
         in
           x1 = 0w0
           andalso Random.toString g1 = Random.toString gW
           andalso x63 = Word64.>> (w, 0w1)
           andalso Random.toString g63 = Random.toString gW
         end),
       check ("below/lemire-rejection-triggers", fn () =>
         let
           (* first word64 is 0w0, so lo = 0 < t = 1 for n = 2^64 - 1 -> must reject and draw again *)
           val g0 = Random.fromSeed 0wx61C8864680B583EB
           val (w1, g1) = Random.word64 g0
           val (_, g2) = Random.word64 g1
           val (x, gAfter) = Random.below 0wxFFFFFFFFFFFFFFFF g0
         in
           w1 = 0w0
           andalso x < 0wxFFFFFFFFFFFFFFFF
           andalso Random.toString gAfter = Random.toString g2
         end),
       check ("int/empty-raises-Domain", fn () => (ignore (Random.int (1, 0) (Random.fromSeed 0w0)); false) handle Domain => true),
       check ("int/one", fn () => #1 (Random.int (5, 5) (Random.fromSeed 0w9)) = 5),
       check ("int/whole-range", fn () =>
         case (Int.minInt, Int.maxInt) of
           (SOME lo, SOME hi) =>
             let
               val (xLo, _) = Random.int (lo, lo) (Random.fromSeed 0w10)
               val (xHi, _) = Random.int (hi, hi) (Random.fromSeed 0w10)
               fun sample (0, _, seenNeg, seenPos, ok) = ok andalso seenNeg andalso seenPos
                 | sample (i, g, seenNeg, seenPos, ok) =
                     let val (x, g) = Random.int (lo, hi) g
                     in sample (i - 1, g, seenNeg orelse x < 0, seenPos orelse x > 0, ok andalso lo <= x andalso x <= hi) end
               val (xNeg, _) = Random.int (lo, 0) (Random.fromSeed 0w12)
               val (xPos, _) = Random.int (0, hi) (Random.fromSeed 0w13)
             in
               xLo = lo andalso xHi = hi
               andalso lo <= xNeg andalso xNeg <= 0
               andalso 0 <= xPos andalso xPos <= hi
               andalso sample (64, Random.fromSeed 0w10, false, false, true)
             end
         | _ =>
             let
               val pow16 = IntInf.fromInt 65536
               val pow32 = IntInf.* (pow16, pow16)
               val pow63 = IntInf.* (IntInf.fromInt 32768, IntInf.* (pow16, pow32))
               val pow64 = IntInf.* (pow32, pow32)
               val pow100 = IntInf.<< (IntInf.fromInt 1, 0w100)
               fun inBounds (lo, hi, g, n) =
                 let
                   fun go (0, _, ok) = ok
                     | go (i, g, ok) =
                         let val (x, g) = Random.int (lo, hi) g
                         in go (i - 1, g, ok andalso lo <= x andalso x <= hi) end
                 in go (n, g, true) end
               val loSmall = IntInf.toInt pow63
               val hiSmall = IntInf.toInt (IntInf.+ (pow63, IntInf.fromInt 10))
               val (xSpan64, gSpan64) = Random.int (0, IntInf.toInt pow64) (Random.fromSeed 0w21)
               val (xSpan64b, _) = Random.int (0, IntInf.toInt pow64) gSpan64
               val loHuge = IntInf.toInt (IntInf.~ pow100)
               val hiHuge = IntInf.toInt pow100
               fun hugeSample (0, _, seenNeg, seenPos, ok) = ok andalso seenNeg andalso seenPos
                 | hugeSample (i, g, seenNeg, seenPos, ok) =
                     let val (x, g) = Random.int (loHuge, hiHuge) g
                     in hugeSample (i - 1, g, seenNeg orelse x < 0, seenPos orelse x > 0, ok andalso loHuge <= x andalso x <= hiHuge) end
             in
               inBounds (loSmall, hiSmall, Random.fromSeed 0w19, 32)
               andalso inBounds (0, loSmall, Random.fromSeed 0w20, 32)
               andalso inBounds (0, IntInf.toInt pow64, Random.fromSeed 0w21, 32)
               andalso xSpan64 <> xSpan64b
               andalso hugeSample (64, Random.fromSeed 0w22, false, false, true)
             end),

       check ("toString/fromString-round-trip", fn () =>
         List.all (fn s => let val g = #2 (Random.split (Random.fromSeed s))
                           in Option.map Random.toString (Random.fromString (Random.toString g)) = SOME (Random.toString g) end)
                  [0w0, 0w1, 0w11, 0w42, 0wxFFFFFFFFFFFFFFFF]),
       check ("fromString/even-gamma", fn () => not (isSome (Random.fromString "12:34"))),
       check ("fromString/no-colon", fn () => not (isSome (Random.fromString "1234"))),
       check ("fromString/not-hex", fn () => not (isSome (Random.fromString "zz:1"))),
       check ("fromString/overflow-and-garbage", fn () =>
         let
           val bad =
             ["", ":", ":1", "1:", "1:3:5",
              "12xyz:35", "12:35xyz", " 12:35", "12: 35", "12:35 ",
              "0x12:35", "12:0wx35",
              "10000000000000000:1", "1:10000000000000000", "FFFFFFFFFFFFFFFFF:1"]
           val okMax =
             Option.map Random.toString (Random.fromString "ffffffffffffffff:ffffffffffffffff")
             = SOME "FFFFFFFFFFFFFFFF:FFFFFFFFFFFFFFFF"
           val okShort =
             Option.map Random.toString (Random.fromString "12:35")
             = SOME "0000000000000012:0000000000000035"
           val okLeadZeros =
             Option.map Random.toString (Random.fromString "00000000000000000001:00000000000000000003")
             = SOME "0000000000000001:0000000000000003"
         in
           List.all (fn s => not (isSome (Random.fromString s))) bad
           andalso okMax andalso okShort andalso okLeadZeros
         end),

       check ("split/streams-differ", fn () =>
         let
           val (a, b) = Random.split (Random.fromSeed 0w11)
           val gammaFlipOk =
             case String.fields (fn c => c = #":") (Random.toString b) of
               [_, gamma] => gamma = "AF54364A7B5ECAAD"
             | _ => false
           fun go (0, _, _) = true
             | go (i, a, b) = let val (x, a) = Random.word64 a val (y, b) = Random.word64 b in x <> y andalso go (i - 1, a, b) end
         in
           gammaFlipOk andalso go (1000, a, b)
         end),
       check ("hashString/distinct", fn () =>
         let val hs = List.map Random.hashString ["", "a", "b", "ab", "ba", "INTEGER.div/law-1@Int8"]
         in List.all (fn h => List.length (List.filter (fn h' => h' = h) hs) = 1) hs end),
       check ("fromEntropy/distinct-tokens", fn () =>
         let
           val t1 = Random.toString (Random.fromEntropy ())
           val t2 = Random.toString (Random.fromEntropy ())
         in
           String.size t1 = 33 andalso String.sub (t1, 16) = #":"
           andalso String.size t2 = 33 andalso String.sub (t2, 16) = #":"
           andalso t1 <> t2
         end)]
end

structure RandomPropsMain = Main (struct val name = "random/props" val tests = RandomProps.tests end)
val () = RandomPropsMain.main ()
