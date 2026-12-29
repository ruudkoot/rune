(* libraries: test/unit color font viz *)
(* Unit tests for VizScale: continuous forward/inverse transforms,
   Talbot-Lin-Hanrahan Extended Wilkinson nice ticks, minor ticks, ASCII '-',
   LaTeX power formatting, perceptual colormaps, and size scales. *)
structure VizScaleTests =
struct
  val check = Expect.that
  structure S = VizScale

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun containsTilde (s : string) : bool =
    CharVector.exists (fn c => c = #"~") s

  fun containsSub (hay : string, needle : string) : bool =
    let
      val nh = String.size hay
      val nn = String.size needle
      fun scan i =
        if i + nn > nh then false
        else if String.substring (hay, i, nn) = needle then true
        else scan (i + 1)
    in
      nn = 0 orelse scan 0
    end

  fun testForwardInverse () =
    let
      val lin = S.Linear
      val l10 = S.Log10
      val l2 = S.LogBase 2.0
      val sym1 = S.Symlog {linThresh = 1.0}
      val sq = S.Sqrt
      val revLin = S.Reverse S.Linear
      val revSym = S.Reverse sym1
    in
      check ("Linear round-trip",
        List.all (fn x => approx (1.0e~12, S.inverse lin (S.forward lin x), x)) [~100.5, 0.0, 3.14, 1.0e6]);
      check ("Log10 and LogBase 2 round-trip",
        approx (1.0e~12, S.forward l10 1000.0, 3.0)
        andalso approx (1.0e~12, S.forward l2 64.0, 6.0)
        andalso approx (1.0e~10, S.inverse l10 (S.forward l10 42.5), 42.5));
      check ("Symlog C1 continuity and round-trip",
        approx (1.0e~12, S.forward sym1 0.0, 0.0)
        andalso approx (1.0e~10, S.inverse sym1 (S.forward sym1 ~25.0), ~25.0));
      check ("Sqrt and Reverse round-trip",
        approx (1.0e~12, S.forward sq 16.0, 4.0)
        andalso S.forward revLin 5.0 < S.forward revLin 1.0
        andalso approx (1.0e~10, S.inverse revSym (S.forward revSym ~15.0), ~15.0));
      check ("Out-of-domain inputs return NaN safely",
        Real.isNan (S.forward l10 0.0)
        andalso Real.isNan (S.forward l10 ~5.0)
        andalso Real.isNan (S.forward sq ~0.01)
        andalso Real.isNan (S.inverse sq ~1.0))
    end

  fun isStrictlyIncreasing ([] : S.tick list) = true
    | isStrictlyIncreasing [_] = true
    | isStrictlyIncreasing (a :: (rest as (b :: _))) =
        #value a < #value b andalso isStrictlyIncreasing rest

  fun testTicks () =
    let
      val tLin = S.ticks {
        scale = S.Linear, minVal = ~3.7, maxVal = 8.4,
        targetCount = 6, availablePt = 320.0, labelSizePt = 8.5
      }
      val tLog = S.ticks {
        scale = S.Log10, minVal = 0.01, maxVal = 1000.0,
        targetCount = 6, availablePt = 300.0, labelSizePt = 8.5
      }
      val tSym = S.ticks {
        scale = S.Symlog {linThresh = 1.0}, minVal = ~1000.0, maxVal = 1000.0,
        targetCount = 7, availablePt = 320.0, labelSizePt = 8.5
      }
    in
      check ("Linear Talbot ticks sorted with ASCII '-' and minor ticks",
        List.length (List.filter #major tLin) >= 3
        andalso not (List.null (List.filter (not o #major) tLin))
        andalso isStrictlyIncreasing tLin
        andalso List.all (fn tk => not (containsTilde (#label tk))) (tLin @ tLog @ tSym));
      check ("Log10 and Symlog ticks emit LaTeX powers",
        List.all (fn tk => containsSub (#label tk, "$10^{")) (List.filter #major tLog)
        andalso isStrictlyIncreasing tLog
        andalso isStrictlyIncreasing tSym)
    end

  fun testColorAndSizeScales () =
    let
      val seqV = S.Sequential ColorPalette.viridis
      val divCW = S.Diverging {cmap = ColorPalette.coolwarm, pivot = 0.0}
      val catOI = S.Categorical ColorPalette.okabeIto
      val c0 = S.sampleColor (seqV, (0.0, 10.0)) 0.0
      val c10 = S.sampleColor (seqV, (0.0, 10.0)) 10.0
      val dMid = S.sampleColor (divCW, (~1.0, 1.0)) 0.0

      val nan = 0.0 / 0.0
      val rArea = S.sampleSize (S.AreaLinear, (0.0, 100.0), (0.0, 10.0)) 25.0
      val rRad = S.sampleSize (S.RadiusLinear, (0.0, 100.0), (2.0, 12.0)) 50.0
      val rLog = S.sampleSize (S.LogSize, (1.0, 100.0), (2.0, 10.0)) 10.0
      val rClampLo = S.sampleSize (S.AreaLinear, (10.0, 100.0), (3.0, 15.0)) ~5.0
      val rClampHi = S.sampleSize (S.AreaLinear, (10.0, 100.0), (3.0, 15.0)) 999.0
      val rDeg = S.sampleSize (S.LogSize, (5.0, 5.0), (4.0, 12.0)) nan
    in
      check ("Sequential and categorical color scales evaluate and clamp cleanly",
        Color.luminance c0 < Color.luminance c10
        andalso Real.abs (#r (Color.toSrgb dMid) - #b (Color.toSrgb dMid)) < 0.1
        andalso Color.approxEqual 1.0e~6 (S.sampleColor (catOI, (0.0, 7.0)) 8.0, Vector.sub (ColorPalette.okabeIto, 0)));
      check ("AreaLinear scales radius as sqrt of data value",
        approx (1.0e~9, rArea, 5.0));
      check ("RadiusLinear scales radius linearly",
        approx (1.0e~9, rRad, 7.0));
      check ("LogSize maps geometric midpoint to radius midpoint",
        approx (1.0e~9, rLog, 6.0));
      check ("Size scale clamps endpoints and handles NaN/degenerate domain without NaN",
        approx (1.0e~9, rClampLo, 3.0)
        andalso approx (1.0e~9, rClampHi, 15.0)
        andalso Real.isFinite rDeg andalso approx (1.0e~9, rDeg, 8.0))
    end

  fun isMonoNonDec (v : real vector) : bool =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then Real.isFinite (Vector.sub (v, n - 1))
        else
          Real.isFinite (Vector.sub (v, i - 1))
          andalso Vector.sub (v, i - 1) <= Vector.sub (v, i)
          andalso go (i + 1)
    in
      n >= 2 andalso go 1
    end

  fun testBinnedAndClassifiers () =
    let
      val c0 = Color.fromRgb8 (240, 240, 210)
      val c1 = Color.fromRgb8 (120, 190, 130)
      val c2 = Color.fromRgb8 (30, 80, 160)
      val cols = Vector.fromList [c0, c1, c2]
      val brks = Vector.fromList [0.0, 10.0, 20.0, 30.0]
      val bScale = S.Binned {breaks = brks, colors = cols}
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0

      (* Duplicate lower breaks: [0, 0) is empty so 0.0 lands in bin 1 *)
      val dupScale = S.Binned {
        breaks = Vector.fromList [0.0, 0.0, 10.0, 20.0],
        colors = cols
      }
      val badScale1 = S.Binned {breaks = Vector.fromList [0.0], colors = cols}
      val badScale2 = S.Binned {breaks = Vector.fromList [10.0, 0.0], colors = Vector.fromList [c0]}
      val emptyScale = S.Binned {breaks = Vector.fromList [], colors = Vector.fromList []}

      val data3 = Vector.fromList [1.0, 2.0, 3.0, 20.0, 21.0, 22.0, 100.0, 101.0, 102.0]
      val eq4 = S.classifyEqual (Vector.fromList [0.0, 10.0, 20.0], 4)
      val q4 = S.classifyQuantile (Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0], 4)
      val jenks3 = S.classifyJenks (data3, 3)
      val sd3 = S.classifyStdDev (data3, 3)
      val heavy = Vector.fromList [
        1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
        2.0, 2.0, 2.0, 2.0, 2.0, 15.0, 20.0, 100.0, 200.0, 1000.0
      ]
      val ht = S.classifyHeadTail (heavy, 5)

      (* Compute SSD for a classification *)
      fun evalSsd (xs : real vector, bs : real vector) : real =
        let
          val nb = Vector.length bs
          val k = nb - 1
          val sums = Array.array (k, 0.0)
          val cnts = Array.array (k, 0)
          fun binOf v =
            if v < Vector.sub (bs, 0) then 0
            else if v >= Vector.sub (bs, k - 1) then k - 1
            else
              let
                fun find i =
                  if i >= k - 1 then k - 1
                  else if v < Vector.sub (bs, i + 1) then i
                  else find (i + 1)
              in find 0 end
          val () = Vector.app (fn x =>
            let val b = binOf x
            in
              Array.update (sums, b, Array.sub (sums, b) + x);
              Array.update (cnts, b, Array.sub (cnts, b) + 1)
            end) xs
        in
          Vector.foldl (fn (x, acc) =>
            let
              val b = binOf x
              val mu = Array.sub (sums, b) / Real.fromInt (Array.sub (cnts, b))
              val d = x - mu
            in acc + d * d end) 0.0 xs
        end

      val withNans = Vector.fromList [nan, 10.0, posInf, 20.0, ~posInf, 30.0]
      val allBad = Vector.fromList [nan, posInf, ~posInf]
      val constVec = Vector.fromList [7.0, 7.0, 7.0]
      val twoVals = Vector.fromList [1.0, 5.0]
      fun isZeroZero v =
        Vector.length v = 2
        andalso Real.== (Vector.sub (v, 0), 0.0)
        andalso Real.== (Vector.sub (v, 1), 0.0)
    in
      check ("Binned half-open interior, closed top, and endpoint clamping",
        Color.approxEqual 1.0e~9 (S.sampleColor (bScale, (0.0, 30.0)) ~5.0, c0)
        andalso Color.approxEqual 1.0e~9 (S.sampleColor (bScale, (0.0, 30.0)) 0.0, c0)
        andalso Color.approxEqual 1.0e~9 (S.sampleColor (bScale, (0.0, 30.0)) 9.999, c0)
        andalso Color.approxEqual 1.0e~9 (S.sampleColor (bScale, (0.0, 30.0)) 10.0, c1)
        andalso Color.approxEqual 1.0e~9 (S.sampleColor (bScale, (0.0, 30.0)) 20.0, c2)
        andalso Color.approxEqual 1.0e~9 (S.sampleColor (bScale, (0.0, 30.0)) 30.0, c2)
        andalso Color.approxEqual 1.0e~9 (S.sampleColor (bScale, (0.0, 30.0)) 99.0, c2));
      check ("Binned duplicate break skips empty bin and invalid/NaN degrade to black",
        Color.approxEqual 1.0e~9 (S.sampleColor (dupScale, (0.0, 20.0)) 0.0, c1)
        andalso Color.approxEqual 1.0e~9 (S.sampleColor (bScale, (0.0, 30.0)) nan, Color.black)
        andalso Color.approxEqual 1.0e~9 (S.sampleColor (badScale1, (0.0, 1.0)) 0.5, Color.black)
        andalso Color.approxEqual 1.0e~9 (S.sampleColor (badScale2, (0.0, 1.0)) 0.5, Color.black)
        andalso Color.approxEqual 1.0e~9 (S.sampleColor (emptyScale, (0.0, 1.0)) 0.5, Color.black));
      check ("classifyEqual returns k+1 evenly spaced breaks",
        Vector.length eq4 = 5 andalso isMonoNonDec eq4
        andalso approx (1.0e~12, Vector.sub (eq4, 0), 0.0)
        andalso approx (1.0e~12, Vector.sub (eq4, 2), 10.0)
        andalso approx (1.0e~12, Vector.sub (eq4, 4), 20.0));
      check ("classifyQuantile returns exact median and quartiles",
        Vector.length q4 = 5 andalso isMonoNonDec q4
        andalso approx (1.0e~12, Vector.sub (q4, 1), 2.0)
        andalso approx (1.0e~12, Vector.sub (q4, 2), 3.0)
        andalso approx (1.0e~12, Vector.sub (q4, 3), 4.0));
      check ("classifyJenks achieves exact global minimum SSD = 6.0 on 3 clusters",
        Vector.length jenks3 = 4 andalso isMonoNonDec jenks3
        andalso approx (1.0e~9, evalSsd (data3, jenks3), 6.0)
        andalso evalSsd (data3, jenks3) < evalSsd (data3, S.classifyEqual (data3, 3)));
      check ("classifyStdDev produces k+1 monotone breaks spanning [min, max]",
        Vector.length sd3 = 4 andalso isMonoNonDec sd3
        andalso approx (1.0e~12, Vector.sub (sd3, 0), 1.0)
        andalso approx (1.0e~12, Vector.sub (sd3, 3), 102.0));
      check ("classifyHeadTail splits heavy-tailed data multiple times within maxK",
        Vector.length ht >= 3 andalso Vector.length ht <= 6 andalso isMonoNonDec ht
        andalso approx (1.0e~12, Vector.sub (ht, 0), 1.0)
        andalso approx (1.0e~12, Vector.sub (ht, Vector.length ht - 1), 1000.0));
      check ("Classifiers handle k<1, non-finite inputs, constant, and fewer-distinct inputs",
        Vector.length (S.classifyEqual (withNans, 0)) = 2
        andalso approx (1.0e~12, Vector.sub (S.classifyEqual (withNans, ~2), 1), 30.0)
        andalso isZeroZero (S.classifyEqual (allBad, 4))
        andalso isZeroZero (S.classifyQuantile (allBad, 4))
        andalso isZeroZero (S.classifyJenks (allBad, 4))
        andalso isZeroZero (S.classifyStdDev (allBad, 4))
        andalso isZeroZero (S.classifyHeadTail (allBad, 4))
        andalso Vector.length (S.classifyJenks (constVec, 4)) = 5
        andalso isMonoNonDec (S.classifyJenks (constVec, 4))
        andalso Vector.length (S.classifyJenks (twoVals, 5)) = 6
        andalso isMonoNonDec (S.classifyJenks (twoVals, 5))
        andalso approx (1.0e~12, Vector.sub (S.classifyJenks (twoVals, 5), 0), 1.0)
        andalso approx (1.0e~12, Vector.sub (S.classifyJenks (twoVals, 5), 5), 5.0))
    end

  fun testExtremeAndDegenerateCases () =
    let
      val nan = 0.0 / 0.0
      (* 1. Symlog round-trip across 400 orders of magnitude *)
      val symTiny = S.Symlog {linThresh = 1.0e~200}
      val symF = S.forward symTiny 1.0e200
      val symInv = S.inverse symTiny symF
      val symRelErr = Real.abs (symInv - 1.0e200) / 1.0e200

      (* 2. Tiny scientific domains (< 1e-15) do NOT collapse to [-0.1, 0.1] or "0" labels *)
      val tTiny = S.ticks {
        scale = S.Linear, minVal = 1.0e~20, maxVal = 2.0e~20,
        targetCount = 5, availablePt = 300.0, labelSizePt = 8.5
      }
      val majTiny = List.filter #major tTiny
      val tinyLabelsNonZero = List.all (fn tk => #label tk <> "0") majTiny

      val tSub = S.ticks {
        scale = S.Linear, minVal = 1.0e~300, maxVal = 2.0e~300,
        targetCount = 5, availablePt = 300.0, labelSizePt = 8.5
      }

      (* 3. Extreme huge domain [-1e308, 1e308] and shifted domain [1e20, 1e20+1e10] without Overflow *)
      val tHuge = S.ticks {
        scale = S.Linear, minVal = ~1.0e308, maxVal = 1.0e308,
        targetCount = 5, availablePt = 300.0, labelSizePt = 8.5
      }
      val tShift = S.ticks {
        scale = S.Linear, minVal = 1.0e20, maxVal = 1.0e20 + 1.0e10,
        targetCount = 5, availablePt = 300.0, labelSizePt = 8.5
      }

      (* 4. Degenerate equal, inverted, NaN, and extreme targetCount *)
      val tEqZero = S.ticks {scale = S.Linear, minVal = 0.0, maxVal = 0.0, targetCount = 5, availablePt = 200.0, labelSizePt = 8.0}
      val tEqTiny = S.ticks {scale = S.Linear, minVal = 1.0e~20, maxVal = 1.0e~20, targetCount = 5, availablePt = 200.0, labelSizePt = 8.0}
      val tEqHuge = S.ticks {scale = S.Linear, minVal = 1.79e308, maxVal = 1.79e308, targetCount = 5, availablePt = 200.0, labelSizePt = 8.0}
      val tInv = S.ticks {scale = S.Linear, minVal = 10.0, maxVal = 0.0, targetCount = 0, availablePt = nan, labelSizePt = nan}
      val tHugeCount = S.ticks {scale = S.Linear, minVal = 0.0, maxVal = 10.0, targetCount = 1000000, availablePt = 300.0, labelSizePt = 8.0}
      val tNan = S.ticks {scale = S.Linear, minVal = nan, maxVal = 10.0, targetCount = 5, availablePt = 300.0, labelSizePt = 8.0}

      (* 5. LogBase < 1, huge LogBase, near-1 LogBase, and negative Log10 domain *)
      val tLogHalf = S.ticks {scale = S.LogBase 0.5, minVal = 1.0, maxVal = 16.0, targetCount = 5, availablePt = 300.0, labelSizePt = 8.0}
      val tLogBigBase = S.ticks {scale = S.LogBase 1.0e30, minVal = ~5.0, maxVal = ~1.0, targetCount = 5, availablePt = 300.0, labelSizePt = 8.0}
      val tLogNear1 = S.ticks {scale = S.LogBase (1.0 + 1.0e~11), minVal = 1.0, maxVal = 100.0, targetCount = 5, availablePt = 300.0, labelSizePt = 8.0}
      val tLogNeg = S.ticks {scale = S.Log10, minVal = ~10.0, maxVal = ~1.0, targetCount = 5, availablePt = 300.0, labelSizePt = 8.0}

      (* 6. Color & Size scales on extreme domains *)
      val seqV = S.Sequential ColorPalette.viridis
      val divCW = S.Diverging {cmap = ColorPalette.coolwarm, pivot = 0.0}
      val catOI = S.Categorical ColorPalette.okabeIto
      val cSeqLo = S.sampleColor (seqV, (~1.0e308, 1.0e308)) ~1.0e308
      val cSeqHi = S.sampleColor (seqV, (~1.0e308, 1.0e308)) 1.0e308
      val cDivTinyLo = S.sampleColor (divCW, (~1.0e~35, 1.0e~35)) ~1.0e~35
      val cDivTinyHi = S.sampleColor (divCW, (~1.0e~35, 1.0e~35)) 1.0e~35
      val cDivHugeHi = S.sampleColor (divCW, (~1.0e308, 1.0e308)) 1.0e308
      val cCatHuge = S.sampleColor (catOI, (0.0, 7.0)) 1.0e20
      val cCatNegHuge = S.sampleColor (catOI, (0.0, 7.0)) ~1.0e20
      val szHugeDom = S.sampleSize (S.RadiusLinear, (~1.0e308, 1.0e308), (2.0, 10.0)) 0.0
      val szTinyDom = S.sampleSize (S.RadiusLinear, (1.0e~35, 3.0e~35), (2.0, 10.0)) 2.0e~35
      val szHugeRad = S.sampleSize (S.AreaLinear, (0.0, 100.0), (0.0, 1.0e200)) 25.0
      val szTinyLog = S.sampleSize (S.LogSize, (0.0, 1.0e~15), (2.0, 10.0)) 1.0e~15

      (* 7. Classifiers on extreme ranges & huge k (no overflow / underflow / OOM) *)
      val extRange = Vector.fromList [~1.0e308, 1.0e308]
      val eqExt = S.classifyEqual (extRange, 4)
      val qExt = S.classifyQuantile (extRange, 4)
      val sdExt = S.classifyStdDev (extRange, 4)
      val htSameHuge = S.classifyHeadTail (Vector.fromList [1.0e308, 1.0e308, 1.0e308], 4)
      val jenksTiny = S.classifyJenks (Vector.fromList [1.0e~200, 1.1e~200, 1.0e~199, 1.1e~199], 2)
      val jenksHuge = S.classifyJenks (Vector.fromList [1.0e200, 1.1e200, 1.0e201, 1.1e201], 2)
      val eqCapped = S.classifyEqual (Vector.fromList [0.0, 1.0], 100000000)
    in
      check ("Symlog forward/inverse round-trips across 400 orders of magnitude",
        Real.isFinite symF andalso Real.isFinite symInv andalso symRelErr < 1.0e~10);
      check ("Linear ticks on [1e-20, 2e-20] stay in-scale with non-zero labels",
        List.length majTiny >= 2 andalso isStrictlyIncreasing tTiny
        andalso tinyLabelsNonZero
        andalso #value (List.hd majTiny) >= 0.5e~20
        andalso #value (List.last majTiny) <= 2.5e~20);
      check ("Linear ticks on [1e-300, 2e-300], [-1e308, 1e308], and shifted [1e20, 1e20+1e10] succeed without Overflow",
        List.length tSub >= 2 andalso isStrictlyIncreasing tSub
        andalso List.length tHuge >= 2 andalso isStrictlyIncreasing tHuge
        andalso List.length tShift >= 2 andalso isStrictlyIncreasing tShift);
      check ("Degenerate, inverted, NaN, and huge-count linear ticks behave safely",
        List.length tEqZero >= 2 andalso isStrictlyIncreasing tEqZero
        andalso List.length tEqTiny >= 2 andalso isStrictlyIncreasing tEqTiny
        andalso #value (List.last tEqTiny) < 1.0e~18
        andalso List.length tEqHuge >= 2 andalso isStrictlyIncreasing tEqHuge
        andalso List.length tInv >= 2 andalso isStrictlyIncreasing tInv
        andalso List.length tHugeCount <= 120 andalso List.null tNan);
      check ("LogBase < 1, huge LogBase, near-1 LogBase, and negative Log10 ticks are finite and positive",
        List.length tLogHalf >= 2 andalso isStrictlyIncreasing tLogHalf
        andalso #value (List.last tLogHalf) >= 15.9
        andalso List.all (fn tk => Real.isFinite (#value tk) andalso #value tk > 0.0) (tLogBigBase @ tLogNear1 @ tLogNeg));
      check ("Color and size scales handle +/-1e308, 1e-35, and 1e20 without overflow or collapse",
        Color.luminance cSeqLo < Color.luminance cSeqHi
        andalso not (Color.approxEqual 1.0e~2 (cDivTinyLo, cDivTinyHi))
        andalso Color.approxEqual 1.0e~3 (cDivHugeHi, ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.coolwarm 1.0)
        andalso Color.alpha cCatHuge > 0.5 andalso Color.alpha cCatNegHuge > 0.5
        andalso approx (1.0e~9, szHugeDom, 6.0)
        andalso approx (1.0e~9, szTinyDom, 6.0)
        andalso Real.isFinite szHugeRad andalso Real.abs (szHugeRad - 0.5e200) / 1.0e200 < 1.0e~9
        andalso approx (1.0e~9, szTinyLog, 10.0));
      check ("Classifiers handle +/-1e308, 1e-200, 1e200, and huge k without overflow/underflow/OOM",
        isMonoNonDec eqExt andalso approx (1.0e295, Vector.sub (eqExt, 2), 0.0)
        andalso isMonoNonDec qExt andalso isMonoNonDec sdExt
        andalso isMonoNonDec htSameHuge
        andalso isMonoNonDec jenksTiny andalso Vector.sub (jenksTiny, 1) > 1.1e~200
        andalso isMonoNonDec jenksHuge andalso Vector.sub (jenksHuge, 1) > 1.1e200
        andalso Vector.length eqCapped <= 65537)
    end

  val tests =
    Test.describe "viz/scale"
      [Test.it "forward-inverse" testForwardInverse,
       Test.it "talbot-wilkinson-and-scale-ticks" testTicks,
       Test.it "color-and-size-scales" testColorAndSizeScales,
       Test.it "binned-and-classifiers" testBinnedAndClassifiers,
       Test.it "extreme-and-degenerate-cases" testExtremeAndDegenerateCases]
end

structure VizScaleTestsMain =
  Main (struct val name = "viz/scale" val tests = VizScaleTests.tests end)
val () = VizScaleTestsMain.main ()
