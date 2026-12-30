(* Continuous, logarithmic, symlog, square-root, reverse, perceptual color,
   and size scales with Talbot-Lin-Hanrahan (2010) Extended Wilkinson tick
   placement (docs/plans/lib/graphviz.md, M10). *)

(* Implements: VIZ_SCALE *)
structure VizScale :> VIZ_SCALE =
struct
  datatype continuous =
      Linear
    | Log10
    | LogBase of real
    | Symlog of {linThresh : real}
    | Sqrt
    | Reverse of continuous

  datatype color_scale =
      Sequential of (real * Color.t) list
    | Diverging of {cmap : (real * Color.t) list, pivot : real}
    | Categorical of Color.t vector
    | Binned of {breaks : real vector, colors : Color.t vector}

  datatype size_scale =
      AreaLinear
    | RadiusLinear
    | LogSize

  type tick = {
    value : real,
    label : string,
    major : bool
  }

  val nan : real = 0.0 / 0.0

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun validThresh (t : real) : real =
    if Real.isFinite t andalso t > 0.0 then t else 1.0

  fun validBase (b : real) : bool =
    Real.isFinite b andalso b > 0.0 andalso Real.abs (b - 1.0) > 1.0e~12

  fun mulPow10 (x : real, e : int) : real =
    if e = 0 orelse Real.== (x, 0.0) then x
    else if Int.abs e <= 300 then x * Math.pow (10.0, Real.fromInt e)
    else
      let val h = e div 2
      in (x * Math.pow (10.0, Real.fromInt h)) * Math.pow (10.0, Real.fromInt (e - h)) end

  fun safeLog10Floor (av : real) : int =
    if av < 1.0e~300 then
      Real.floor (Math.log10 (av * 1.0e100) + 1.0e~12) - 100
    else
      Real.floor (Math.log10 av + 1.0e~12)

  fun forward (scale : continuous) (x : real) : real =
    if not (Real.isFinite x) then nan
    else
      case scale of
        Linear => x
      | Log10 =>
          if x > 0.0 then Math.log10 x else nan
      | LogBase b =>
          if validBase b andalso x > 0.0 then Math.ln x / Math.ln b else nan
      | Symlog {linThresh} =>
          let
            val c = validThresh linThresh
            val ax = Real.abs x
          in
            if ax <= c then x / c
            else
              let
                val ratio = ax / c
                val lnRatio =
                  if Real.isFinite ratio andalso ratio > 0.0 then Math.ln ratio
                  else Math.ln ax - Math.ln c
                val mag = 1.0 + lnRatio
              in
                if x < 0.0 then ~mag else mag
              end
          end
      | Sqrt =>
          if x >= 0.0 then Math.sqrt x else nan
      | Reverse inner =>
          ~(forward inner x)

  fun inverse (scale : continuous) (u : real) : real =
    if not (Real.isFinite u) then nan
    else
      case scale of
        Linear => u
      | Log10 => Math.pow (10.0, u)
      | LogBase b =>
          if validBase b then Math.pow (b, u) else nan
      | Symlog {linThresh} =>
          let
            val c = validThresh linThresh
            val au = Real.abs u
          in
            if au <= 1.0 then u * c
            else
              let
                val ex = Math.exp (au - 1.0)
                val mag0 = c * ex
                val mag =
                  if Real.isFinite ex andalso Real.isFinite mag0 then mag0
                  else Math.exp (Math.ln c + (au - 1.0))
              in
                if u < 0.0 then ~mag else mag
              end
          end
      | Sqrt =>
          if u >= 0.0 then u * u else nan
      | Reverse inner =>
          inverse inner (~u)

  (* ---- Number formatting with ASCII '-' and clean scientific LaTeX ---- *)

  fun asciiMinus (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun stripTrailingZeros (s : string) : string =
    let
      val n = String.size s
      fun hasDot i =
        if i >= n then false
        else if String.sub (s, i) = #"." then true
        else hasDot (i + 1)
    in
      if not (hasDot 0) then s
      else
        let
          fun trim i =
            if i <= 0 then 0
            else
              let val c = String.sub (s, i - 1)
              in
                if c = #"0" then trim (i - 1)
                else if c = #"." then i - 1
                else i
              end
          val k = trim n
        in
          if k = 0 then "0" else String.substring (s, 0, k)
        end
    end

  fun fmtFixed (prec : int, v : real) : string =
    let
      val p = Int.max (0, Int.min (10, prec))
      val s = asciiMinus (Real.fmt (StringCvt.FIX (SOME p)) v)
      val s1 = stripTrailingZeros s
    in
      if s1 = "-0" orelse s1 = "" then "0" else s1
    end

  fun fmtSciLatex (step : real, v : real) : string =
    if not (Real.isFinite v) then "NaN"
    else if Real.== (v, 0.0) then "0"
    else
      let
        val neg = v < 0.0
        val av = Real.abs v
        val exp = safeLog10Floor av
        val mant =
          if exp < ~300 then
            (av * 1.0e100) / Math.pow (10.0, Real.fromInt (exp + 100))
          else
            av / Math.pow (10.0, Real.fromInt exp)
        val prec =
          if Real.isFinite step andalso step > 0.0 then
            let val ratio = step / av
            in
              if Real.isFinite ratio andalso ratio > 0.0 andalso ratio < 0.01 then
                Int.min (6, Int.max (2, ~(safeLog10Floor ratio)))
              else 2
            end
          else 2
        val (mant1, exp1) =
          if mant < 1.0 then (mant * 10.0, exp - 1)
          else (mant, exp)
        val roundThresh = 10.0 - 0.5 * Math.pow (10.0, Real.fromInt (~prec))
        val (mant', exp') =
          if mant1 >= roundThresh then (mant1 / 10.0, exp1 + 1)
          else (mant1, exp1)
        val signStr = if neg then "-" else ""
        val expStr = asciiMinus (Int.toString exp')
      in
        if Real.abs (mant' - 1.0) < 1.0e~6 then
          "$" ^ signStr ^ "10^{" ^ expStr ^ "}$"
        else
          "$" ^ signStr ^ fmtFixed (prec, mant') ^ " \\times 10^{" ^ expStr ^ "}$"
      end

  fun fmtTickValue (step : real, v : real) : string =
    if not (Real.isFinite v) then "NaN"
    else
      let
        val zeroTol =
          if Real.isFinite step andalso step > 0.0 then Real.abs step * 1.0e~9
          else 0.0
        val v0 = if Real.abs v <= zeroTol then 0.0 else v
        val av = Real.abs v0
      in
        if Real.== (v0, 0.0) then "0"
        else if av >= 1.0e5 orelse av < 1.0e~4 then fmtSciLatex (step, v0)
        else
          let
            val prec =
              if not (Real.isFinite step) orelse step <= 0.0 then 4
              else
                let val e = safeLog10Floor (Real.abs step)
                in if e >= 0 then 0 else Int.min (8, ~e + 1) end
          in
            fmtFixed (prec, v0)
          end
      end

  fun fmtPowerLatex (baseStr : string, exp : int) : string =
    "$" ^ baseStr ^ "^{" ^ asciiMinus (Int.toString exp) ^ "}$"

  (* ---- Talbot, Lin & Hanrahan (2010) Extended Wilkinson Tick Algorithm ---- *)

  val niceQ : real vector = Vector.fromList [1.0, 5.0, 2.0, 2.5, 4.0, 3.0]
  val niceQLen : int = Vector.length niceQ

  (* Fractional part in [0, m) with floating-point snapping near integers, using realFloor (no int Overflow). *)
  fun fracMod (x : real, m : real) : real =
    if not (Real.isFinite x) orelse not (Real.isFinite m) orelse m <= 0.0 then 0.0
    else
      let
        val q = x / m
      in
        if not (Real.isFinite q) then 0.0
        else
          let val r = x - m * Real.realFloor q
          in
            if r < 1.0e~9 * m orelse Real.abs (r - m) < 1.0e~9 * m then 0.0
            else r
          end
      end

  fun simplicity (qi : int, j : int, lmin : real, lmax : real, lstep : real) : real =
    let
      val tol = 1.0e~10 * Real.max (Real.minNormalPos, lstep)
      val v =
        if fracMod (lmin, lstep) < tol andalso lmin <= tol andalso lmax >= ~tol then 1.0
        else 0.0
      val n = Real.fromInt niceQLen
    in
      1.0 - (Real.fromInt qi) / (n - 1.0) - Real.fromInt j + v
    end

  fun simplicityMax (qi : int, j : int) : real =
    let val n = Real.fromInt niceQLen
    in 1.0 - (Real.fromInt qi) / (n - 1.0) - Real.fromInt j + 1.0 end

  fun coverage (dmin : real, dmax : real, lmin : real, lmax : real) : real =
    let
      val range = Real.max (Real.minNormalPos, dmax - dmin)
      val a = dmax - lmax
      val b = dmin - lmin
      val c = 0.1 * range
    in
      1.0 - 0.5 * (a * a + b * b) / (c * c)
    end

  fun coverageMax (dmin : real, dmax : real, span : real) : real =
    let
      val range = Real.max (Real.minNormalPos, dmax - dmin)
    in
      if span > range then
        let
          val half = (span - range) * 0.5
          val c = 0.1 * range
        in
          1.0 - half * half / (c * c)
        end
      else 1.0
    end

  fun density (k : int, m : int, dmin : real, dmax : real, lmin : real, lmax : real) : real =
    let
      val span = Real.max (Real.minNormalPos, lmax - lmin)
      val fullSpan = Real.max (Real.minNormalPos, Real.max (lmax, dmax) - Real.min (lmin, dmin))
      val r = Real.fromInt (Int.max (1, k - 1)) / span
      val rt = Real.fromInt (Int.max (1, m - 1)) / fullSpan
    in
      2.0 - Real.max (r / rt, rt / r)
    end

  fun densityMax (k : int, m : int) : real =
    if k >= m then
      2.0 - Real.fromInt (k - 1) / Real.fromInt (Int.max (1, m - 1))
    else 1.0

  fun estLabelWidthPt (labelSizePt : real, s : string) : real =
    let
      val n = String.size s
      val effChars =
        if n >= 2 andalso String.sub (s, 0) = #"$" then Real.fromInt (Int.max (3, n - 4)) * 0.52
        else Real.fromInt n * 0.58
    in
      Real.max (labelSizePt * 0.7, effChars * labelSizePt)
    end

  fun legibility (lmin : real, lstep : real, k : int,
                  dmin : real, dmax : real,
                  availablePt : real, labelSizePt : real,
                  scaleExp : int) : real =
    if k <= 1 then 1.0
    else
      let
        val lo = Real.min (dmin, lmin)
        val hi = Real.max (dmax, lmin + Real.fromInt (k - 1) * lstep)
        val span = Real.max (Real.minNormalPos, hi - lo)
        val stepPt = (lstep / span) * availablePt
        val realStep = mulPow10 (lstep, scaleExp)
        fun maxW (i, acc) =
          if i >= k then acc
          else
            let
              val v = mulPow10 (lmin + Real.fromInt i * lstep, scaleExp)
              val w = estLabelWidthPt (labelSizePt, fmtTickValue (realStep, v))
            in
              maxW (i + 1, Real.max (acc, w))
            end
        val mw = maxW (0, labelSizePt)
        val needed = mw + labelSizePt * 0.65
      in
        if stepPt >= needed then 1.0
        else if stepPt <= 0.0 then ~2.0
        else (stepPt / needed) - 1.5
      end

  fun combinedScore (s : real, c : real, d : real, l : real) : real =
    0.20 * s + 0.25 * c + 0.50 * d + 0.05 * l

  (* Returns (lminScaled, lmaxScaled, stepScaled, k, scaleExp) so callers can reconstruct
     ticks via mulPow10 without overflowing lmin + i * step on extreme IEEE 754 ranges. *)
  fun extendedWilkinson (dmin0 : real, dmax0 : real, targetCount0 : int,
                         availablePt0 : real, labelSizePt0 : real,
                         nonNegOnly : bool) : real * real * real * int * int =
    let
      val dmin = if nonNegOnly then Real.max (0.0, dmin0) else dmin0
      val dmax = if dmax0 < dmin then dmin else dmax0
      val m = Int.max (2, Int.min (20, targetCount0))
      val avail = if Real.isFinite availablePt0 then Real.max (24.0, availablePt0) else 300.0
      val lsize = if Real.isFinite labelSizePt0 then Real.max (4.0, labelSizePt0) else 8.5
    in
      if not (Real.isFinite dmin) orelse not (Real.isFinite dmax) then
        (0.0, 1.0, 1.0, 2, 0)
      else
        let
          val halfRange = 0.5 * dmax - 0.5 * dmin
          val maxAbs = Real.max (Real.abs dmin, Real.abs dmax)
        in
          if halfRange <= 0.5e~15 * maxAbs orelse Real.== (halfRange, 0.0) then
            if Real.== (dmin, 0.0) then
              if nonNegOnly then (0.0, 0.1, 0.1, 2, 0)
              else (~0.1, 0.1, 0.1, 3, 0)
            else
              let
                val av = Real.abs dmin
                val e0 = safeLog10Floor (av * 0.2)
                val dminS = mulPow10 (dmin, ~e0)
                val stepS = 1.0
                val loS0 = dminS - stepS
                val loS =
                  if nonNegOnly then Real.max (0.0, loS0)
                  else if Real.isFinite (mulPow10 (loS0, e0)) then loS0
                  else dminS
                val hiS0 = dminS + stepS
                val hiS =
                  if Real.isFinite (mulPow10 (hiS0, e0)) then hiS0
                  else dminS
                val k = Int.max (2, Real.round ((hiS - loS) / stepS) + 1)
              in
                (loS, hiS, stepS, k, e0)
              end
          else
            let
              val rawRange = dmax - dmin
              val scaleExp =
                if not (Real.isFinite rawRange)
                   orelse rawRange < 1.0e~12
                   orelse rawRange > 1.0e100
                   orelse maxAbs > 1.0e100 then
                  safeLog10Floor halfRange
                else 0
              val smin = mulPow10 (dmin, ~scaleExp)
              val smax = mulPow10 (dmax, ~scaleExp)
              val range = smax - smin

              val bestScore = ref ~1.0e30
              val bestLmin = ref smin
              val bestLmax = ref smax
              val bestStep = ref (range / Real.fromInt (m - 1))
              val bestK = ref m

              val maxJ = 6
              val maxK = Int.max (m * 2 + 2, 12)

              fun loopJ j =
                if j > maxJ then ()
                else
                  let
                    val jR = Real.fromInt j
                    fun loopQ qi =
                      if qi >= niceQLen then ()
                      else
                        let
                          val q = Vector.sub (niceQ, qi)
                          val sm = simplicityMax (qi, j)
                        in
                          if combinedScore (sm, 1.0, 1.0, 1.0) < !bestScore then
                            loopQ (qi + 1)
                          else
                            let
                              fun loopK k =
                                if k > maxK then ()
                                else
                                  let
                                    val dm = densityMax (k, m)
                                  in
                                    if combinedScore (sm, 1.0, dm, 1.0) < !bestScore then
                                      loopK (k + 1)
                                    else
                                      let
                                        val delta = range / Real.fromInt (k + 1) / (jR * q)
                                        val zStart = Real.ceil (Math.log10 (Real.max (1.0e~300, delta)))
                                        val zMax = zStart + 4
                                        fun loopZ z =
                                          if z > zMax then ()
                                          else
                                            let
                                              val step = jR * q * Math.pow (10.0, Real.fromInt z)
                                              val span = step * Real.fromInt (k - 1)
                                              val cm = coverageMax (smin, smax, span)
                                            in
                                              if not (Real.isFinite step) orelse step <= 0.0
                                                 orelse combinedScore (sm, cm, dm, 1.0) < !bestScore then
                                                loopZ (z + 1)
                                              else
                                                let
                                                  val minStart0R = Real.realFloor (smax / step) * jR - Real.fromInt (k - 1) * jR
                                                  val maxStart0R = Real.realCeil (smin / step) * jR
                                                  val minStartR =
                                                    if nonNegOnly then Real.max (0.0, minStart0R) else minStart0R
                                                  val startLoR = Real.min (minStartR, maxStart0R)
                                                  val startHiR = Real.max (minStartR, maxStart0R)
                                                  val maxOff =
                                                    if not (Real.isFinite startLoR andalso Real.isFinite startHiR) then ~1
                                                    else
                                                      let val diff = startHiR - startLoR
                                                      in
                                                        if not (Real.isFinite diff) orelse diff < 0.0 then ~1
                                                        else if diff >= 40.0 then 40
                                                        else Real.floor diff
                                                      end
                                                  fun loopStart off =
                                                    if off > maxOff then ()
                                                    else
                                                      let
                                                        val stR = startLoR + Real.fromInt off
                                                        val lmin = stR * (step / jR)
                                                        val lmax = lmin + step * Real.fromInt (k - 1)
                                                      in
                                                        if not (Real.isFinite lmin andalso Real.isFinite lmax)
                                                           orelse (nonNegOnly andalso lmin < ~1.0e~12 * step) then
                                                          loopStart (off + 1)
                                                        else
                                                          let
                                                            val s = simplicity (qi, j, lmin, lmax, step)
                                                            val c = coverage (smin, smax, lmin, lmax)
                                                            val d = density (k, m, smin, smax, lmin, lmax)
                                                            val scPre = combinedScore (s, c, d, 1.0)
                                                          in
                                                            if scPre > !bestScore then
                                                              let
                                                                val lg = legibility (lmin, step, k, smin, smax, avail, lsize, scaleExp)
                                                                val sc = combinedScore (s, c, d, lg)
                                                              in
                                                                if sc > !bestScore then (
                                                                  bestScore := sc;
                                                                  bestLmin := lmin;
                                                                  bestLmax := lmax;
                                                                  bestStep := step;
                                                                  bestK := k
                                                                ) else ()
                                                              end
                                                            else ();
                                                            loopStart (off + 1)
                                                          end
                                                      end
                                                in
                                                  loopStart 0;
                                                  loopZ (z + 1)
                                                end
                                            end
                                      in
                                        loopZ zStart;
                                        loopK (k + 1)
                                      end
                                  end
                            in
                              loopK 2;
                              loopQ (qi + 1)
                            end
                        end
                  in
                    loopQ 0;
                    loopJ (j + 1)
                  end
            in
              loopJ 1;
              (!bestLmin, !bestLmax, !bestStep, !bestK, scaleExp)
            end
        end
    end

  fun buildLinearTicks (dmin : real, dmax : real, targetCount : int,
                        availablePt : real, labelSizePt : real,
                        nonNegOnly : bool) : tick list =
    let
      val (lminS, lmaxS, stepS, k, scaleExp) =
        extendedWilkinson (dmin, dmax, targetCount, availablePt, labelSizePt, nonNegOnly)
      val dminS = mulPow10 (dmin, ~scaleExp)
      val dmaxS = mulPow10 (dmax, ~scaleExp)
      val avail = if Real.isFinite availablePt then Real.max (24.0, availablePt) else 300.0
      val halfSpanS = 0.5 * Real.max (dmaxS, lmaxS) - 0.5 * Real.min (dminS, lminS)
      val stepPt =
        if halfSpanS > 0.0 then (0.5 * stepS / halfSpanS) * avail
        else avail
      val minorSub =
        if stepPt < 24.0 then 1
        else
          let
            val p10 = Math.pow (10.0, Real.fromInt (safeLog10Floor (Real.max (Real.minNormalPos, stepS))))
            val m = stepS / p10
          in
            if Real.abs (m - 3.0) < 0.15 orelse Real.abs (m - 6.0) < 0.15 then 3
            else if Real.abs (m - 2.0) < 0.15 orelse Real.abs (m - 4.0) < 0.15 then 4
            else 5
          end
      val realStep = mulPow10 (stepS, scaleExp)
      fun build i =
        if i >= k then []
        else
          let
            val v0S = lminS + Real.fromInt i * stepS
            val vS = if Real.abs v0S <= stepS * 1.0e~11 then 0.0 else v0S
            val v = mulPow10 (vS, scaleExp)
            val maj : tick = {value = v, label = fmtTickValue (realStep, v), major = true}
            val minors =
              if i + 1 >= k orelse minorSub <= 1 then []
              else
                List.tabulate (minorSub - 1, fn mi =>
                  let val mv = mulPow10 (vS + stepS * Real.fromInt (mi + 1) / Real.fromInt minorSub, scaleExp)
                  in {value = mv, label = "", major = false} end)
          in
            maj :: (minors @ build (i + 1))
          end
      val all = build 0
      val epsS = stepS * 1.0e~7
      val loClip = mulPow10 (Real.min (dminS, lminS) - epsS, scaleExp)
      val hiClip = mulPow10 (Real.max (dmaxS, lmaxS) + epsS, scaleExp)
      val negTol = if Real.isFinite realStep then ~(realStep * 1.0e~11) else ~1.0e~12
    in
      List.filter (fn t =>
        Real.isFinite (#value t)
        andalso (not (Real.isFinite loClip) orelse #value t >= loClip)
        andalso (not (Real.isFinite hiClip) orelse #value t <= hiClip)
        andalso (not nonNegOnly orelse #value t >= negTol)) all
    end

  fun buildLogTicks (base : real, baseStr : string,
                     dmin0 : real, dmax0 : real,
                     targetCount : int, availablePt : real) : tick list =
    if not (validBase base) then []
    else
      let
        val avail = if Real.isFinite availablePt then Real.max (24.0, availablePt) else 300.0
        val hi = if dmax0 > 0.0 then dmax0 else 1.0
        val bGt1 = if base > 1.0 then base else 1.0 / base
        val lo =
          if dmin0 > 0.0 andalso dmin0 <= hi then dmin0
          else
            let
              val safeBase = Real.min (1000.0, bGt1)
              val loRaw = hi * Math.pow (safeBase, ~6.0)
            in
              if Real.isFinite loRaw andalso loRaw > Real.minNormalPos andalso loRaw < hi then loRaw
              else Real.max (Real.minNormalPos, hi * 1.0e~6)
            end
        val lnB = Math.ln base
        val e1 = Math.ln lo / lnB
        val e2 = Math.ln hi / lnB
        val eLoR = Real.min (e1, e2)
        val eHiR = Real.max (e1, e2)
        val m = Int.max (2, Int.min (16, targetCount))
      in
        if not (Real.isFinite eLoR andalso Real.isFinite eHiR) then []
        else if Real.abs eLoR > 1.0e8 orelse Real.abs eHiR > 1.0e8 then
          (* Base extremely close to 1.0: sample up to m integer exponents in real space *)
          let
            val loE = Real.realFloor (eLoR + 1.0e~11)
            val hiE0 = Real.realCeil (eHiR - 1.0e~11)
            val hiE = if hiE0 < loE then loE + 1.0 else hiE0
            val nSteps = Int.max (1, m - 1)
            fun mk i =
              let
                val t = Real.fromInt i / Real.fromInt nSteps
                val eR = Real.realRound ((1.0 - t) * loE + t * hiE)
                val v = Math.pow (base, eR)
              in
                if Real.isFinite v andalso v > 0.0 then
                  SOME {value = v, label = fmtTickValue (0.0, v), major = true}
                else NONE
              end
          in
            List.mapPartial mk (List.tabulate (nSteps + 1, fn i => i))
          end
        else
          let
            val eMin = Real.floor (eLoR + 1.0e~11)
            val eMax = Real.ceil (eHiR - 1.0e~11)
            val eMax' = if eMax < eMin then eMin + 1 else eMax
            val spanExp = eMax' - eMin
            val stride = Int.max (1, (spanExp + m - 1) div m)
            val showMinors =
              stride = 1 andalso spanExp <= 8 andalso avail / Real.fromInt (Int.max (1, spanExp)) >= 28.0
              andalso Real.abs (base - 10.0) < 1.0e~9
            fun buildExp e =
              if e > eMax' then []
              else
                let
                  val v = Math.pow (base, Real.fromInt e)
                  val maj : tick = {
                    value = v,
                    label = fmtPowerLatex (baseStr, e),
                    major = true
                  }
                  val minors =
                    if not showMinors orelse e >= eMax' then []
                    else
                      List.mapPartial (fn mult =>
                        let val mv = Real.fromInt mult * v
                        in
                          if Real.isFinite mv andalso mv > 0.0
                             andalso mv >= lo * 0.999999 andalso mv <= hi * 1.000001 then
                            SOME {value = mv, label = "", major = false}
                          else NONE
                        end) [2, 3, 4, 5, 6, 7, 8, 9]
                in
                  if Real.isFinite v andalso v > 0.0 then maj :: (minors @ buildExp (e + stride))
                  else buildExp (e + stride)
                end
          in
            buildExp eMin
          end
      end

  fun buildSymlogTicks (linThresh0 : real, dmin : real, dmax : real,
                        targetCount : int, availablePt : real,
                        labelSizePt : real) : tick list =
    let
      val c = validThresh linThresh0
      val maxAbs = Real.max (Real.abs dmin, Real.abs dmax)
    in
      if maxAbs / c <= 1.01 then
        buildLinearTicks (dmin, dmax, targetCount, availablePt, labelSizePt, false)
      else
        let
          val m = Int.max (2, Int.min (16, targetCount))
          val eThresh =
            if c < 1.0e~300 then Real.ceil (Math.log10 (c * 1.0e100) - 1.0e~11) - 100
            else Real.ceil (Math.log10 c - 1.0e~11)
          val maxC = Real.max (c, maxAbs)
          val eMax =
            if maxC < 1.0e~300 then Real.ceil (Math.log10 (maxC * 1.0e100) - 1.0e~11) - 100
            else Real.ceil (Math.log10 maxC - 1.0e~11)
          val nPos = Int.max (0, eMax - eThresh + 1)
          val stride = Int.max (1, (nPos * 2 + m - 1) div m)
          fun collectExps (e, acc) =
            if e > eMax then List.rev acc
            else collectExps (e + stride, e :: acc)
          val exps = collectExps (eThresh, [])
          val negBound =
            let val b = dmin - Real.abs dmin * 0.05
            in if Real.isFinite b then b else Real.negInf end
          val posBound =
            let val b = dmax + Real.abs dmax * 0.05
            in if Real.isFinite b then b else Real.posInf end
          val negTicks =
            List.mapPartial (fn e =>
              let val v = ~(mulPow10 (1.0, e))
              in
                if Real.isFinite v andalso v < 0.0 andalso v >= negBound andalso v <= dmax then
                  SOME {value = v, label = "$-10^{" ^ asciiMinus (Int.toString e) ^ "}$", major = true}
                else NONE
              end) (List.rev exps)
          val zeroTick =
            if dmin <= 0.0 andalso dmax >= 0.0 then
              [{value = 0.0, label = "0", major = true}]
            else []
          val posTicks =
            List.mapPartial (fn e =>
              let val v = mulPow10 (1.0, e)
              in
                if Real.isFinite v andalso v > 0.0 andalso v >= dmin andalso v <= posBound then
                  SOME {value = v, label = fmtPowerLatex ("10", e), major = true}
                else NONE
              end) exps
          val combined = negTicks @ zeroTick @ posTicks
        in
          if List.length combined >= 2 then combined
          else buildLinearTicks (dmin, dmax, targetCount, availablePt, labelSizePt, false)
        end
    end

  fun sortTicks (ts : tick list) : tick list =
    let
      val sorted = ListSort.sort (fn (a : tick, b : tick) => Real.compare (#value a, #value b)) ts
      fun dedup ([], acc) = List.rev acc
        | dedup (t :: rest, []) = dedup (rest, [t])
        | dedup (t :: rest, x :: xs) =
            let val scale = Real.max (Real.abs (#value t), Real.abs (#value x))
            in
              if Real.abs (#value t - #value x) <= 1.0e~12 * scale then
                if #major t andalso not (#major x) then dedup (rest, t :: xs)
                else dedup (rest, x :: xs)
              else dedup (rest, t :: x :: xs)
            end
    in
      dedup (sorted, [])
    end

  fun ticks {scale, minVal, maxVal, targetCount, availablePt, labelSizePt} : tick list =
    if not (Real.isFinite minVal) orelse not (Real.isFinite maxVal) then []
    else
      let
        val (lo, hi) = if minVal <= maxVal then (minVal, maxVal) else (maxVal, minVal)
        fun unwrap (Reverse inner) = unwrap inner
          | unwrap s = s
      in
        case unwrap scale of
          Linear =>
            sortTicks (buildLinearTicks (lo, hi, targetCount, availablePt, labelSizePt, false))
        | Log10 =>
            sortTicks (buildLogTicks (10.0, "10", lo, hi, targetCount, availablePt))
        | LogBase b =>
            if not (validBase b) then []
            else
              let
                val bStr =
                  if b < 1.0e9 andalso Real.abs (b - Real.fromInt (Real.round b)) < 1.0e~9 then
                    Int.toString (Real.round b)
                  else if b >= 1.0e5 orelse b < 1.0e~4 then fmtSciLatex (0.0, b)
                  else fmtFixed (2, b)
              in
                sortTicks (buildLogTicks (b, bStr, lo, hi, targetCount, availablePt))
              end
        | Symlog {linThresh} =>
            sortTicks (buildSymlogTicks (linThresh, lo, hi, targetCount, availablePt, labelSizePt))
        | Sqrt =>
            let
              val lo' = Real.max (0.0, lo)
              val hi' = Real.max (lo', hi)
              val raw = buildLinearTicks (lo', hi', targetCount, availablePt, labelSizePt, true)
            in
              sortTicks raw
            end
        | Reverse _ => []
      end

  fun sampleColor (cs : color_scale, (lo : real, hi : real)) (v : real) : Color.t =
    case cs of
      Sequential stops =>
        let
          val t =
            if not (Real.isFinite v) orelse not (Real.isFinite lo) orelse not (Real.isFinite hi) then 0.5
            else if hi <= lo then 0.5
            else
              let val span = hi - lo
              in
                if Real.isFinite span andalso span > 0.0 andalso Real.isFinite (v - lo) then
                  clamp01 ((v - lo) / span)
                else
                  let val halfSpan = 0.5 * hi - 0.5 * lo
                  in
                    if Real.isFinite halfSpan andalso halfSpan > 0.0 then
                      clamp01 ((0.5 * v - 0.5 * lo) / halfSpan)
                    else 0.5
                  end
              end
        in
          ColorPalette.ramp ColorPalette.InterpOklab stops t
        end
    | Diverging {cmap, pivot} =>
        let
          val t =
            if not (Real.isFinite v) orelse not (Real.isFinite lo) orelse not (Real.isFinite hi)
               orelse not (Real.isFinite pivot) then 0.5
            else
              let
                val halfSpan = Real.max (Real.abs (0.5 * hi - 0.5 * pivot),
                                         Real.abs (0.5 * pivot - 0.5 * lo))
              in
                if not (Real.isFinite halfSpan) orelse halfSpan <= 0.0 then 0.5
                else
                  let
                    val rawSpan = Real.max (Real.abs (hi - pivot), Real.abs (pivot - lo))
                    val ratio =
                      if Real.isFinite rawSpan andalso rawSpan > 0.0 andalso Real.isFinite (v - pivot) then
                        (v - pivot) / rawSpan
                      else
                        (0.5 * v - 0.5 * pivot) / halfSpan
                  in
                    clamp01 (0.5 + 0.5 * ratio)
                  end
              end
        in
          ColorPalette.ramp ColorPalette.InterpOklab cmap t
        end
    | Categorical pal =>
        let
          val n = Vector.length pal
        in
          if n = 0 then Color.black
          else if not (Real.isFinite v) then Vector.sub (pal, 0)
          else
            let
              val nf = Real.fromInt n
              val fl = Real.realFloor (v + 0.5)
              val rem0 = Real.rem (fl, nf)
              val rem1 = if rem0 < 0.0 then rem0 + nf else rem0
              val idx0 = if Real.isFinite rem1 then Real.floor (rem1 + 0.5) else 0
              val idx = if idx0 < 0 orelse idx0 >= n then 0 else idx0
            in
              Vector.sub (pal, idx)
            end
        end
    | Binned {breaks, colors} =>
        let
          val k = Vector.length colors
          val nb = Vector.length breaks
          fun validBreaks i =
            if i >= nb then true
            else
              let val b = Vector.sub (breaks, i)
              in
                Real.isFinite b
                andalso (i = 0 orelse Vector.sub (breaks, i - 1) <= b)
                andalso validBreaks (i + 1)
              end
        in
          if k = 0 orelse nb <> k + 1 orelse not (Real.isFinite v) orelse not (validBreaks 0) then
            Color.black
          else if v < Vector.sub (breaks, 0) then
            Vector.sub (colors, 0)
          else if v >= Vector.sub (breaks, k - 1) then
            Vector.sub (colors, k - 1)
          else
            let
              fun bsearch (bLo, bHi) =
                if bLo + 1 >= bHi then bLo
                else
                  let
                    val mid = bLo + (bHi - bLo) div 2
                  in
                    if Vector.sub (breaks, mid) <= v then bsearch (mid, bHi)
                    else bsearch (bLo, mid)
                  end
            in
              Vector.sub (colors, bsearch (0, k - 1))
            end
        end

  fun sampleSize (ss : size_scale, (dLo0 : real, dHi0 : real), (rLo0 : real, rHi0 : real)) (v : real) : real =
    let
      val rLo = if Real.isFinite rLo0 then Real.max (0.0, rLo0) else 1.0
      val rHi = if Real.isFinite rHi0 then Real.max (rLo, rHi0) else rLo
      val rMid = 0.5 * rLo + 0.5 * rHi
    in
      if not (Real.isFinite dLo0) orelse not (Real.isFinite dHi0) orelse not (Real.isFinite v) then
        rMid
      else
        let
          val (dLo, dHi) = if dLo0 <= dHi0 then (dLo0, dHi0) else (dHi0, dLo0)
          val halfSpan = 0.5 * dHi - 0.5 * dLo
        in
          if not (Real.isFinite halfSpan) orelse halfSpan <= 0.0 then rMid
          else
            let
              val t =
                case ss of
                  LogSize =>
                    if dLo > 0.0 andalso v > 0.0 then
                      let val denom = Math.ln dHi - Math.ln dLo
                      in
                        if Real.isFinite denom andalso denom > 0.0 then
                          clamp01 ((Math.ln v - Math.ln dLo) / denom)
                        else 0.5
                      end
                    else if dHi > 0.0 andalso v > 0.0 then
                      let
                        val epsLo = Real.max (Real.minNormalPos, dHi * 1.0e~6)
                        val denom = Math.ln dHi - Math.ln epsLo
                      in
                        if Real.isFinite denom andalso denom > 0.0 then
                          clamp01 ((Math.ln (Real.max (epsLo, v)) - Math.ln epsLo) / denom)
                        else 0.5
                      end
                    else 0.0
                | _ =>
                    let val span = dHi - dLo
                    in
                      if Real.isFinite span andalso span > 0.0 andalso Real.isFinite (v - dLo) then
                        clamp01 ((v - dLo) / span)
                      else
                        clamp01 ((0.5 * v - 0.5 * dLo) / halfSpan)
                    end
            in
              case ss of
                AreaLinear =>
                  if rHi <= 0.0 then 0.0
                  else
                    let val q = rLo / rHi
                    in rHi * Math.sqrt (Real.max (0.0, q * q * (1.0 - t) + t)) end
              | RadiusLinear => (1.0 - t) * rLo + t * rHi
              | LogSize => (1.0 - t) * rLo + t * rHi
            end
        end
    end

  (* ---- Classification break-point helpers ---- *)

  val maxClassifyK : int = 65536
  val maxJenksK : int = 4096
  val maxJenksTableCells : IntInf.int = IntInf.fromInt 16000000

  fun filterFinite (xs : real vector) : real list =
    let
      val n = Vector.length xs
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let val x = Vector.sub (xs, i)
          in if Real.isFinite x then go (i + 1, x :: acc) else go (i + 1, acc) end
    in
      go (0, [])
    end

  fun emptyBreaks () : real vector = Vector.fromList [0.0, 0.0]

  fun classifyEqual (xs : real vector, kArg : int) : real vector =
    case filterFinite xs of
      [] => emptyBreaks ()
    | x0 :: rest =>
        let
          val k = Int.max (1, Int.min (maxClassifyK, kArg))
          val (minV, maxV) =
            List.foldl (fn (x, (lo, hi)) => (Real.min (lo, x), Real.max (hi, x))) (x0, x0) rest
        in
          Vector.tabulate (k + 1, fn i =>
            if i = 0 then minV
            else if i = k then maxV
            else
              let val t = Real.fromInt i / Real.fromInt k
              in (1.0 - t) * minV + t * maxV end)
        end

  fun classifyQuantile (xs : real vector, kArg : int) : real vector =
    case filterFinite xs of
      [] => emptyBreaks ()
    | finite =>
        let
          val k = Int.max (1, Int.min (maxClassifyK, kArg))
          val sorted = Vector.fromList (ListSort.sort Real.compare finite)
          val n = Vector.length sorted
        in
          Vector.tabulate (k + 1, fn i =>
            if i = 0 then Vector.sub (sorted, 0)
            else if i = k then Vector.sub (sorted, n - 1)
            else
              let
                val pos = (Real.fromInt i / Real.fromInt k) * Real.fromInt (n - 1)
                val j = Real.floor pos
                val frac = pos - Real.fromInt j
              in
                if j >= n - 1 then Vector.sub (sorted, n - 1)
                else
                  let
                    val a = Vector.sub (sorted, j)
                    val b = Vector.sub (sorted, j + 1)
                  in
                    (1.0 - frac) * a + frac * b
                  end
              end)
        end

  fun classifyJenks (xs : real vector, kArg : int) : real vector =
    case filterFinite xs of
      [] => emptyBreaks ()
    | finite =>
        let
          val k = Int.max (1, Int.min (maxJenksK, kArg))
          val sorted = ListSort.sort Real.compare finite
          fun group ([], acc) = List.rev acc
            | group (x :: rest, []) = group (rest, [(x, 1)])
            | group (x :: rest, (v, c) :: xsAcc) =
                if Real.== (x, v) then group (rest, (v, c + 1) :: xsAcc)
                else group (rest, (x, 1) :: (v, c) :: xsAcc)
          val grouped = group (sorted, [])
          val u = List.length grouped
          val vals = Vector.fromList (List.map #1 grouped)
          val wts = Vector.fromList (List.map #2 grouped)
        in
          if u = 1 orelse k = 1 then
            let
              val v0 = Vector.sub (vals, 0)
              val vLast = Vector.sub (vals, u - 1)
            in
              Vector.tabulate (k + 1, fn i => if i = 0 then v0 else vLast)
            end
          else if u <= k then
            let
              val vLast = Vector.sub (vals, u - 1)
            in
              Vector.tabulate (k + 1, fn i =>
                if i < u then Vector.sub (vals, i) else vLast)
            end
          else if IntInf.> (IntInf.* (IntInf.fromInt k, IntInf.fromInt u), maxJenksTableCells) then
            classifyQuantile (xs, k)
          else
            let
              val v0 = Vector.sub (vals, 0)
              val vLast = Vector.sub (vals, u - 1)
              val halfSpan = 0.5 * vLast - 0.5 * v0
              val prefW = Array.array (u + 1, 0)
              val prefS1 = Array.array (u + 1, 0.0)
              val prefS2 = Array.array (u + 1, 0.0)
              fun buildPref i =
                if i >= u then ()
                else
                  let
                    val w = Vector.sub (wts, i)
                    val rw = Real.fromInt w
                    val d =
                      if halfSpan > 0.0 then
                        (0.5 * Vector.sub (vals, i) - 0.5 * v0) / halfSpan
                      else 0.0
                  in
                    Array.update (prefW, i + 1, Array.sub (prefW, i) + w);
                    Array.update (prefS1, i + 1, Array.sub (prefS1, i) + rw * d);
                    Array.update (prefS2, i + 1, Array.sub (prefS2, i) + rw * d * d);
                    buildPref (i + 1)
                  end
              val () = buildPref 0
              fun ssd (a : int, b : int) : real =
                let
                  val wt = Real.fromInt (Array.sub (prefW, b + 1) - Array.sub (prefW, a))
                  val s1 = Array.sub (prefS1, b + 1) - Array.sub (prefS1, a)
                  val s2 = Array.sub (prefS2, b + 1) - Array.sub (prefS2, a)
                in
                  Real.max (0.0, s2 - (s1 * s1) / wt)
                end

              val infCost = Real.posInf
              val dpPrev = Array.array (u, infCost)
              val dpCur = Array.array (u, infCost)
              val back = Array.array (k * u, 0)
              fun initLayer1 i =
                if i >= u then ()
                else (Array.update (dpPrev, i, ssd (0, i));
                      Array.update (back, i, 0);
                      initLayer1 (i + 1))
              val () = initLayer1 0

              fun runLayer (c : int) =
                if c > k then ()
                else
                  let
                    val rowOff = (c - 1) * u
                    fun solve (iLo : int, iHi : int, aLo : int, aHi : int) : unit =
                      if iLo > iHi then ()
                      else
                        let
                          val iMid = iLo + (iHi - iLo) div 2
                          val aStart = Int.max (c - 1, aLo)
                          val aEnd = Int.min (iMid, aHi)
                          fun findBest (a, bestCost, bestA) =
                            if a > aEnd then (bestCost, bestA)
                            else
                              let
                                val cost = Array.sub (dpPrev, a - 1) + ssd (a, iMid)
                              in
                                if cost < bestCost then findBest (a + 1, cost, a)
                                else findBest (a + 1, bestCost, bestA)
                              end
                          val (bestCost, bestA) = findBest (aStart, infCost, aStart)
                        in
                          Array.update (dpCur, iMid, bestCost);
                          Array.update (back, rowOff + iMid, bestA);
                          solve (iLo, iMid - 1, aLo, bestA);
                          solve (iMid + 1, iHi, bestA, aHi)
                        end
                    fun copyCur i =
                      if i >= u then ()
                      else (Array.update (dpPrev, i, Array.sub (dpCur, i)); copyCur (i + 1))
                  in
                    solve (c - 1, u - 1, c - 1, u - 1);
                    copyCur (c - 1);
                    runLayer (c + 1)
                  end
              val () = runLayer 2

              val splits = Array.array (k + 1, 0)
              val () = Array.update (splits, k, u)
              fun backtrack c =
                if c < 2 then ()
                else
                  let
                    val prevEnd = Array.sub (splits, c) - 1
                    val startIdx = Array.sub (back, (c - 1) * u + prevEnd)
                  in
                    Array.update (splits, c - 1, startIdx);
                    backtrack (c - 1)
                  end
              val () = backtrack k
            in
              Vector.tabulate (k + 1, fn i =>
                if i = 0 then v0
                else if i = k then vLast
                else Vector.sub (vals, Array.sub (splits, i)))
            end
        end

  fun classifyStdDev (xs : real vector, kArg : int) : real vector =
    case filterFinite xs of
      [] => emptyBreaks ()
    | x0 :: rest =>
        let
          val k = Int.max (1, Int.min (maxClassifyK, kArg))
          val finite = x0 :: rest
          val n = Real.fromInt (List.length finite)
          val (minV, maxV) =
            List.foldl (fn (x, (lo, hi)) => (Real.min (lo, x), Real.max (hi, x)))
              (x0, x0) rest
          val mid = 0.5 * minV + 0.5 * maxV
          val halfSpan = 0.5 * maxV - 0.5 * minV
        in
          if k = 1 orelse not (Real.isFinite halfSpan) orelse halfSpan <= 0.0 orelse minV >= maxV then
            classifyEqual (xs, k)
          else
            let
              fun normX x =
                let val d = x - mid
                in
                  if Real.isFinite d then d / halfSpan
                  else (0.5 * x - 0.5 * mid) / (0.5 * halfSpan)
                end
              val sumN = List.foldl (fn (x, s) => s + normX x) 0.0 finite
              val muN = sumN / n
              val varSumN =
                List.foldl (fn (x, acc) =>
                  let val d = normX x - muN in acc + d * d end) 0.0 finite
              val sigmaN = Math.sqrt (Real.max (0.0, varSumN / n))
            in
              if not (Real.isFinite sigmaN) orelse sigmaN <= 1.0e~15 then
                classifyEqual (xs, k)
              else
                Vector.tabulate (k + 1, fn i =>
                  if i = 0 then minV
                  else if i = k then maxV
                  else
                    let
                      val z = muN + (Real.fromInt i - 0.5 * Real.fromInt k) * sigmaN
                      val b =
                        if z <= ~1.0 then minV
                        else if z >= 1.0 then maxV
                        else mid + z * halfSpan
                    in
                      Real.max (minV, Real.min (maxV, b))
                    end)
            end
        end

  fun classifyHeadTail (xs : real vector, kArg : int) : real vector =
    case filterFinite xs of
      [] => emptyBreaks ()
    | x0 :: rest =>
        let
          val maxK = Int.max (1, Int.min (maxClassifyK, kArg))
          val finite = x0 :: rest
          val (minV, maxV) =
            List.foldl (fn (x, (lo, hi)) => (Real.min (lo, x), Real.max (hi, x))) (x0, x0) rest
        in
          if maxK = 1 orelse minV >= maxV then
            Vector.fromList [minV, maxV]
          else
            let
              fun welfordMean (ys : real list) : real =
                let
                  fun go ([], _, mu) = mu
                    | go (y :: more, cnt, mu) =
                        let
                          val c' = cnt + 1
                          val d = y - mu
                          val step =
                            if Real.isFinite d then d / Real.fromInt c'
                            else (0.5 * y - 0.5 * mu) * (2.0 / Real.fromInt c')
                        in
                          go (more, c', mu + step)
                        end
                in
                  go (ys, 0, 0.0)
                end
              fun step (cur : real list, meansRev : real list) : real list =
                let
                  val n = List.length cur
                  val mean = welfordMean cur
                  val head = List.filter (fn x => x > mean) cur
                  val hn = List.length head
                in
                  if not (Real.isFinite mean) orelse hn = 0 orelse hn = n then
                    List.rev meansRev
                  else
                    let
                      val means' = mean :: meansRev
                    in
                      if 1 + List.length means' >= maxK
                         orelse Real.fromInt hn > 0.40 * Real.fromInt n
                         orelse hn <= 1 then
                        List.rev means'
                      else
                        step (head, means')
                    end
                end
              val interior = step (finite, [])
            in
              Vector.fromList (minV :: (interior @ [maxV]))
            end
        end
end
