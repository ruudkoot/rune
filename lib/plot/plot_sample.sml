(* Jittered curvature-adaptive 1D/parametric/polar/3D curve samplers with
   automatic pole, asymptote, non-finite, and jump discontinuity splitting
   (docs/plans/lib/plot.md, M12, D8). *)

structure PlotSample =
struct
  structure G2 = Geom2d
  structure G3 = Geom3d

  val maxDepth1d : int = 12
  val maxPoints1d : int = 32768
  val maxIntervalPoints1d : int = 1536
  val maxDepth3d : int = 10
  val maxPoints3d : int = 16384
  val maxIntervalPoints3d : int = 1024
  val nan : real = 0.0 / 0.0

  fun hasAtLeastTwo (_ :: _ :: _) = true
    | hasAtLeastTwo _ = false

  fun hypot2 (dx : real, dy : real) : real =
    if not (Real.isFinite dx) orelse not (Real.isFinite dy) then nan
    else
      let
        val ax = Real.abs dx
        val ay = Real.abs dy
        val hi = Real.max (ax, ay)
        val lo = Real.min (ax, ay)
      in
        if Real.== (hi, 0.0) then 0.0
        else
          let val r = lo / hi
          in hi * Math.sqrt (1.0 + r * r) end
      end

  fun lerpSafe (a : real, b : real, t : real) : real =
    let val d = b - a
    in
      if Real.isFinite d then a + t * d
      else (1.0 - t) * a + t * b
    end

  fun midpointSafe (a : real, b : real) : real =
    let val s = a + b
    in if Real.isFinite s then 0.5 * s else 0.5 * a + 0.5 * b end

  fun safeRatio (num : real, den : real) : real =
    if Real.isFinite num andalso Real.isFinite den then num / den
    else (0.5 * num) / (0.5 * den)

  fun safeEval1 (f : real -> real) (x : real) : real =
    if not (Real.isFinite x) then nan
    else
      let val y = f x handle _ => nan
      in if Real.isFinite y then y else nan end

  fun safeEval2 (f : real -> real * real) (t : real) : real * real =
    if not (Real.isFinite t) then (nan, nan)
    else
      let val (x, y) = f t handle _ => (nan, nan)
      in
        if Real.isFinite x andalso Real.isFinite y then (x, y)
        else (nan, nan)
      end

  fun safeEval3 (f : real -> G3.point3) (t : real) : G3.point3 option =
    if not (Real.isFinite t) then NONE
    else
      let
        val p = f t handle _ => G3.pt3 (nan, nan, nan)
      in
        if Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p) then
          SOME p
        else NONE
      end

  val rangeProbs : real vector = Vector.fromList [0.0, 0.05, 0.25, 0.75, 0.95, 1.0]

  (* Robust auto Y-range estimation that resists pole explosions like tan(x), 1/x
     while respecting yScale domain (e.g., positive-only Log10 / non-negative Sqrt). *)
  fun estimateFunYRange (xScale : VizScale.continuous, yScale : VizScale.continuous,
                         xMin : real, xMax : real,
                         f : real -> real) : (real * real) option =
    let
      val uMin = VizScale.forward xScale xMin
      val uMax = VizScale.forward xScale xMax
    in
      if not (Real.isFinite uMin) orelse not (Real.isFinite uMax) then NONE
      else
        let
          val n = 256
          fun collect (i, st, uAcc, yLoR, yHiR) =
            if i > n then (uAcc, yLoR, yHiR)
            else
              let
                val (u, st') = Random.real st
                val frac =
                  if i = 0 then 0.0
                  else if i = n then 1.0
                  else (Real.fromInt i - 0.35 + 0.70 * u) / Real.fromInt n
                val ux = lerpSafe (uMin, uMax, frac)
                val x = VizScale.inverse xScale ux
                val y = safeEval1 f x
                val uy = VizScale.forward yScale y
              in
                if Real.isFinite y andalso Real.isFinite uy then
                  let
                    val lo' = if Real.isNan yLoR orelse y < yLoR then y else yLoR
                    val hi' = if Real.isNan yHiR orelse y > yHiR then y else yHiR
                  in
                    collect (i + 1, st', uy :: uAcc, lo', hi')
                  end
                else
                  collect (i + 1, st', uAcc, yLoR, yHiR)
              end
          val (us, rawLo, rawHi) = collect (0, Random.fromSeed 0wx517cc1b727220a95, [], nan, nan)
        in
          case us of
            [] => NONE
          | _ =>
              let
                val uv = Vector.fromList us
                val len = Vector.length uv
                val qs = Stats.quantiles Stats.R7 (uv, rangeProbs)
                val loAll = Vector.sub (qs, 0)
                val q05 = Vector.sub (qs, 1)
                val q25 = Vector.sub (qs, 2)
                val q75 = Vector.sub (qs, 3)
                val q95 = Vector.sub (qs, 4)
                val hiAll = Vector.sub (qs, 5)
                val iqr = Real.max (q75 - q25, q95 - q05)
                val fullSpan = hiAll - loAll
                val isPole =
                  len >= 16 andalso Real.isFinite iqr andalso iqr > 0.0
                  andalso (not (Real.isFinite fullSpan) orelse fullSpan > 12.0 * iqr)
                val (uLo, uHi) =
                  if isPole then
                    let
                      val pad = Real.max (0.1 * (q95 - q05), 0.5 * (q75 - q25))
                      val loR = Real.max (loAll, q05 - pad)
                      val hiR = Real.min (hiAll, q95 + pad)
                    in
                      if Real.isFinite loR andalso Real.isFinite hiR then (loR, hiR)
                      else (loAll, hiAll)
                    end
                  else
                    (loAll, hiAll)
                val yA = VizScale.inverse yScale uLo
                val yB = VizScale.inverse yScale uHi
              in
                if Real.isFinite yA andalso Real.isFinite yB then
                  SOME (Real.min (yA, yB), Real.max (yA, yB))
                else if Real.isFinite rawLo andalso Real.isFinite rawHi then
                  SOME (rawLo, rawHi)
                else NONE
              end
        end
    end

  (* Check whether midpoint deviates from segment chord enough to subdivide. *)
  fun needsSubdivide2d (u0 : real, v0 : real, um : real, vm : real, u1 : real, v1 : real,
                        heightPt : real) : bool =
    let
      val dx0 = um - u0
      val dy0 = vm - v0
      val dx1 = u1 - um
      val dy1 = v1 - vm
      val d0 = hypot2 (dx0, dy0)
      val d1 = hypot2 (dx1, dy1)
      val chordDx = u1 - u0
      val chordDy = v1 - v0
      val chordLen = hypot2 (chordDx, chordDy)
    in
      if not (Real.isFinite chordLen) orelse not (Real.isFinite d0) orelse not (Real.isFinite d1) then
        Real.abs (v1 - v0) > 0.25 * heightPt
      else if chordLen < 0.4 then false
      else if d0 < 1.0e~9 orelse d1 < 1.0e~9 then false
      else
        let
          (* Overflow-safe perpendicular distance from midpoint to chord *)
          val cux = chordDx / chordLen
          val cuy = chordDy / chordLen
          val perp = Real.abs (cux * (vm - v0) - cuy * (um - u0))
          (* Cosine of turning angle: cos(5 deg) = 0.9961947 *)
          val cosAng = (dx0 / d0) * (dx1 / d1) + (dy0 / d0) * (dy1 / d1)
        in
          perp > 0.35
          orelse cosAng < 0.996
          orelse Real.abs (v1 - v0) > 0.25 * heightPt
        end
    end

  type sample_pt = {x : real, y : real, u : real, v : real, ok : bool}

  (* Adaptive 1D sampler returning split polylines in data space `(x, y)`. *)
  fun sampleFun2d {
        xScale : VizScale.continuous,
        yScale : VizScale.continuous,
        xMin : real,
        xMax : real,
        yMin : real,
        yMax : real,
        widthPt : real,
        heightPt : real,
        f : real -> real
      } : (real * real) list list =
    let
      val sxA = VizScale.forward xScale xMin
      val sxB = VizScale.forward xScale xMax
      val syA = VizScale.forward yScale yMin
      val syB = VizScale.forward yScale yMax
    in
      if not (Real.isFinite sxA) orelse not (Real.isFinite sxB)
         orelse not (Real.isFinite syA) orelse not (Real.isFinite syB) then []
      else
        let
          val sx0 = Real.min (sxA, sxB)
          val sx1 = Real.max (sxA, sxB)
          val sy0 = Real.min (syA, syB)
          val sy1 = Real.max (syA, syB)
          val xDiff = sx1 - sx0
          val xHalf = 0.5 * sx1 - 0.5 * sx0
          val yDiff = sy1 - sy0
          val yHalf = 0.5 * sy1 - 0.5 * sy0
        in
          if not (Real.isFinite xHalf) orelse xHalf <= 0.0
             orelse not (Real.isFinite yHalf) orelse yHalf <= 0.0 then []
          else
            let
              val wPt = Real.max (16.0, if Real.isFinite widthPt then widthPt else 300.0)
              val hPt = Real.max (16.0, if Real.isFinite heightPt then heightPt else 200.0)

              fun normU (u : real, u0 : real, diff : real, half : real) : real =
                if Real.isFinite diff andalso diff > 0.0 then
                  let val d = u - u0
                  in if Real.isFinite d then d / diff else (0.5 * u - 0.5 * u0) / half end
                else
                  (0.5 * u - 0.5 * u0) / half

              fun evalAtU (ux : real) : sample_pt =
                let
                  val x = VizScale.inverse xScale ux
                  val y = safeEval1 f x
                  val uy = VizScale.forward yScale y
                  val su = normU (ux, sx0, xDiff, xHalf) * wPt
                in
                  if Real.isFinite x andalso Real.isFinite y andalso Real.isFinite uy then
                    let
                      val sv = (1.0 - normU (uy, sy0, yDiff, yHalf)) * hPt
                    in
                      if Real.isFinite su andalso Real.isFinite sv then
                        {x = x, y = y, u = su, v = sv, ok = true}
                      else
                        {x = x, y = nan, u = su, v = nan, ok = false}
                    end
                  else
                    {x = x, y = nan, u = su, v = nan, ok = false}
                end

              val budget = ref 0
              val nInit = 65

              (* Build jittered initial u-coordinates *)
              fun buildSeeds (i, st, acc) =
                if i > nInit then List.rev acc
                else
                  let
                    val (r, st') = Random.real st
                    val frac =
                      if i = 0 then 0.0
                      else if i = nInit then 1.0
                      else (Real.fromInt (i - 1) + 0.15 + 0.70 * r) / Real.fromInt (nInit - 1)
                    val ux = lerpSafe (sx0, sx1, frac)
                  in
                    buildSeeds (i + 1, st', ux :: acc)
                  end

              val seedUs = buildSeeds (0, Random.fromSeed 0wx243f6a8885a308d3, [])
              val seedPts = List.map (fn ux => (budget := !budget + 1; (ux, evalAtU ux))) seedUs

              (* Quick linear short-circuit check: if all seed points are finite and collinear,
                 no recursive subdivision is needed. *)
              val allLinear =
                case seedPts of
                  (_, p0) :: rest =>
                    if not (#ok p0) then false
                    else
                      let
                        val (_, pLast) = List.last seedPts
                      in
                        if not (#ok pLast) then false
                        else
                          let
                            val dx = #u pLast - #u p0
                            val dy = #v pLast - #v p0
                            val len = hypot2 (dx, dy)
                          in
                            Real.isFinite len andalso len > 1.0e~9 andalso
                            let
                              val ux = dx / len
                              val uy = dy / len
                            in
                              List.all (fn (_, p) =>
                                #ok p andalso
                                Real.abs (ux * (#v p - #v p0) - uy * (#u p - #u p0)) < 1.0e~6) rest
                            end
                          end
                      end
                | [] => true

              fun insideView (p : sample_pt) : bool =
                #ok p andalso #v p >= 0.0 andalso #v p <= hPt

              fun insideLoose (p : sample_pt) : bool =
                #ok p andalso #v p >= ~2.0 * hPt andalso #v p <= 3.0 * hPt

              (* Continuation-passing refinement prepending samples [ua, ub) onto tail in O(N) total *)
              fun refine (depth : int, ua : real, pa : sample_pt, ub : real, pb : sample_pt,
                          intBudget : int ref, tail : sample_pt list) : sample_pt list =
                if depth >= maxDepth1d orelse !budget >= maxPoints1d
                   orelse !intBudget >= maxIntervalPoints1d then
                  pa :: tail
                else
                  let
                    val um = midpointSafe (ua, ub)
                    val () = (budget := !budget + 1; intBudget := !intBudget + 1)
                    val pm = evalAtU um
                    val du = Real.abs (#u pb - #u pa)
                  in
                    if not (#ok pa) andalso not (#ok pb) then
                      if depth < 5 andalso du > 2.0 then
                        let val r = refine (depth + 1, um, pm, ub, pb, intBudget, tail)
                        in refine (depth + 1, ua, pa, um, pm, intBudget, r) end
                      else pa :: tail
                    else if (not (#ok pa)) orelse (not (#ok pb)) orelse (not (#ok pm)) then
                      if depth < 9 andalso du > 0.25 then
                        let val r = refine (depth + 1, um, pm, ub, pb, intBudget, tail)
                        in refine (depth + 1, ua, pa, um, pm, intBudget, r) end
                      else pa :: pm :: tail
                    else
                      let
                        val dv = Real.abs (#v pb - #v pa)
                        val sameSideOut =
                          (#v pa < ~0.5 * hPt andalso #v pb < ~0.5 * hPt andalso #v pm < ~0.5 * hPt)
                          orelse (#v pa > 1.5 * hPt andalso #v pb > 1.5 * hPt andalso #v pm > 1.5 * hPt)
                        val crossesEdge =
                          (insideView pa <> insideView pb) andalso du > 0.3
                        val signFlipHuge =
                          ((#v pa < 0.0 andalso #v pb > hPt) orelse (#v pa > hPt andalso #v pb < 0.0))
                          andalso du > 0.02
                        val jumpCheck = dv > 0.35 * hPt andalso du > 0.02
                        val outBoth = (not (insideLoose pa)) andalso (not (insideLoose pb))
                      in
                        if sameSideOut then
                          pa :: tail
                        else if signFlipHuge orelse crossesEdge orelse jumpCheck
                                orelse (not outBoth andalso needsSubdivide2d (#u pa, #v pa, #u pm, #v pm, #u pb, #v pb, hPt)) then
                          let val r = refine (depth + 1, um, pm, ub, pb, intBudget, tail)
                          in refine (depth + 1, ua, pa, um, pm, intBudget, r) end
                        else
                          pa :: tail
                      end
                  end

              (* Clip a single continuous polyline against vertical screen bounds [0, hPt]
                 so asymptote tails terminate cleanly at plot borders without off-screen walls. *)
              val vPad = 0.02 * hPt
              val vLo = ~vPad
              val vHi = hPt + vPad

              fun clipSegV (a : sample_pt, b : sample_pt) : ((real * real) * (real * real)) option =
                let
                  val va = #v a
                  val vb = #v b
                in
                  if (va < vLo andalso vb < vLo) orelse (va > vHi andalso vb > vHi) then NONE
                  else
                    let
                      val dv = vb - va
                      fun lerpData t =
                        let
                          val ux = lerpSafe (sx0, sx1, (#u a + t * (#u b - #u a)) / wPt)
                          val vAt = lerpSafe (va, vb, t)
                          val uy = lerpSafe (sy0, sy1, 1.0 - vAt / hPt)
                        in
                          (VizScale.inverse xScale ux, VizScale.inverse yScale uy)
                        end
                      val t0 =
                        if va < vLo then safeRatio (vLo - va, dv)
                        else if va > vHi then safeRatio (vHi - va, dv)
                        else 0.0
                      val t1 =
                        if vb < vLo then safeRatio (vLo - va, dv)
                        else if vb > vHi then safeRatio (vHi - va, dv)
                        else 1.0
                      val tA = Real.max (0.0, Real.min (1.0, t0))
                      val tB = Real.max (0.0, Real.min (1.0, t1))
                    in
                      if not (Real.isFinite tA) orelse not (Real.isFinite tB) orelse tA >= tB then NONE
                      else
                        let
                          val pA = if tA <= 1.0e~12 then (#x a, #y a) else lerpData tA
                          val pB = if tB >= 1.0 - 1.0e~12 then (#x b, #y b) else lerpData tB
                        in
                          if Real.isFinite (#1 pA) andalso Real.isFinite (#2 pA)
                             andalso Real.isFinite (#1 pB) andalso Real.isFinite (#2 pB) then
                            SOME (pA, pB)
                          else NONE
                        end
                    end
                end

              fun clipRun (pts : sample_pt list) : (real * real) list list =
                let
                  fun flush (cur, acc) =
                    if hasAtLeastTwo cur then List.rev cur :: acc else acc
                  fun walk ([], cur, acc) = List.rev (flush (cur, acc))
                    | walk ([_], cur, acc) = List.rev (flush (cur, acc))
                    | walk (a :: (rest as (b :: _)), cur, acc) =
                        case clipSegV (a, b) of
                          NONE => walk (rest, [], flush (cur, acc))
                        | SOME (pA, pB) =>
                            let
                              val cont =
                                case cur of
                                  [] => false
                                | (lx, ly) :: _ =>
                                    Real.abs (lx - #1 pA) <= 1.0e~9 * Real.max (1.0, Real.abs lx)
                                    andalso Real.abs (ly - #2 pA) <= 1.0e~9 * Real.max (1.0, Real.abs ly)
                            in
                              if cont then walk (rest, pB :: cur, acc)
                              else walk (rest, [pB, pA], flush (cur, acc))
                            end
                in
                  walk (pts, [], [])
                end
            in
              if allLinear then
                case seedPts of
                  ((_, p0) :: _) =>
                    let val (_, pLast) = List.last seedPts
                    in clipRun [p0, pLast] end
                | [] => []
              else
                let
                  fun buildAll [] = []
                    | buildAll [(_, pLast)] = [pLast]
                    | buildAll ((ua, pa) :: (rest as ((ub, pb) :: _))) =
                        let
                          val intBudget = ref 0
                          val tail = buildAll rest
                        in
                          refine (0, ua, pa, ub, pb, intBudget, tail)
                        end

                  val samples : sample_pt vector = Vector.fromList (buildAll seedPts)
                  val nSamp = Vector.length samples

                  fun slopeBetween (a : sample_pt, b : sample_pt) : real =
                    let val du = Real.abs (#u b - #u a)
                    in if du < 1.0e~9 then 1.0e18 else Real.abs (#v b - #v a) / du end

                  (* Pole and jump discontinuity predicate between sample[i] and sample[i+1] *)
                  fun isDiscontinuity (i : int) : bool =
                    let
                      val a = Vector.sub (samples, i)
                      val b = Vector.sub (samples, i + 1)
                    in
                      if (not (#ok a)) orelse (not (#ok b)) then true
                      else
                        let
                          val du = Real.abs (#u b - #u a)
                          val dv = Real.abs (#v b - #v a)
                          val sCur = slopeBetween (a, b)
                          val sameFarSide =
                            (#v a < ~0.5 * hPt andalso #v b < ~0.5 * hPt)
                            orelse (#v a > 1.5 * hPt andalso #v b > 1.5 * hPt)
                          val crossEntire =
                            (#v a <= 0.0 andalso #v b >= hPt) orelse (#v a >= hPt andalso #v b <= 0.0)
                          val oppSignPole =
                            crossEntire andalso du < 0.08 * wPt
                          val sLeft =
                            if i > 0 andalso #ok (Vector.sub (samples, i - 1)) then
                              slopeBetween (Vector.sub (samples, i - 1), a)
                            else 0.0
                          val sRight =
                            if i + 2 < nSamp andalso #ok (Vector.sub (samples, i + 2)) then
                              slopeBetween (b, Vector.sub (samples, i + 2))
                            else 0.0
                          val nbrSlope = Real.max (0.5, Real.max (sLeft, sRight))
                          val stepJump =
                            du < 0.6 andalso dv > 3.0 andalso sCur > 8.0 * nbrSlope
                          val extremeJump =
                            dv > 0.65 * hPt andalso du < 0.05 * wPt andalso sCur > 20.0 * nbrSlope
                        in
                          oppSignPole orelse stepJump orelse extremeJump orelse sameFarSide
                        end
                    end

                  (* Split samples into continuous polylines, skipping non-finite points and breaks *)
                  fun splitRuns (i : int, cur : sample_pt list, acc : (real * real) list list) =
                    if i >= nSamp then
                      let val extra = if hasAtLeastTwo cur then clipRun (List.rev cur) else []
                      in List.rev (List.revAppend (extra, acc)) end
                    else
                      let
                        val p = Vector.sub (samples, i)
                      in
                        if not (#ok p) then
                          let val extra = if hasAtLeastTwo cur then clipRun (List.rev cur) else []
                          in splitRuns (i + 1, [], List.revAppend (extra, acc)) end
                        else
                          let
                            val cur' = p :: cur
                          in
                            if i + 1 < nSamp andalso isDiscontinuity i then
                              let val extra = if hasAtLeastTwo cur' then clipRun (List.rev cur') else []
                              in splitRuns (i + 1, [], List.revAppend (extra, acc)) end
                            else
                              splitRuns (i + 1, cur', acc)
                          end
                      end
                in
                  splitRuns (0, [], [])
                end
            end
        end
    end

  (* Adaptive parametric 2D sampler for (t0, t1) -> (x, y). *)
  fun sampleParametric2d {
        tMin : real,
        tMax : real,
        toScreen : real * real -> G2.point option,
        heightPt : real,
        f : real -> real * real
      } : (real * real) list list =
    if not (Real.isFinite tMin) orelse not (Real.isFinite tMax)
       orelse Real.== (tMin, tMax) then []
    else
      let
        val hPt = Real.max (16.0, if Real.isFinite heightPt then heightPt else 200.0)
        val nInit = 65
        val budget = ref 0

        fun evalT (t : real) : sample_pt =
          let
            val (x, y) = safeEval2 f t
          in
            if Real.isFinite x andalso Real.isFinite y then
              case toScreen (x, y) of
                SOME pt =>
                  if Real.isFinite (#x pt) andalso Real.isFinite (#y pt) then
                    {x = x, y = y, u = #x pt, v = #y pt, ok = true}
                  else {x = nan, y = nan, u = nan, v = nan, ok = false}
              | NONE => {x = nan, y = nan, u = nan, v = nan, ok = false}
            else {x = nan, y = nan, u = nan, v = nan, ok = false}
          end

        fun buildSeeds (i, st, acc) =
          if i > nInit then List.rev acc
          else
            let
              val (r, st') = Random.real st
              val frac =
                if i = 0 then 0.0
                else if i = nInit then 1.0
                else (Real.fromInt (i - 1) + 0.15 + 0.70 * r) / Real.fromInt (nInit - 1)
              val t = lerpSafe (tMin, tMax, frac)
            in
              buildSeeds (i + 1, st', t :: acc)
            end

        val seeds = List.map (fn t => (budget := !budget + 1; (t, evalT t)))
                      (buildSeeds (0, Random.fromSeed 0wx13198a2e03707344, []))

        fun refine (depth : int, ta : real, pa : sample_pt, tb : real, pb : sample_pt,
                    intBudget : int ref, tail : sample_pt list) : sample_pt list =
          if depth >= maxDepth1d orelse !budget >= maxPoints1d
             orelse !intBudget >= maxIntervalPoints1d then
            pa :: tail
          else
            let
              val tm = midpointSafe (ta, tb)
              val () = (budget := !budget + 1; intBudget := !intBudget + 1)
              val pm = evalT tm
            in
              if not (#ok pa) andalso not (#ok pb) then
                if depth < 4 then
                  let val r = refine (depth + 1, tm, pm, tb, pb, intBudget, tail)
                  in refine (depth + 1, ta, pa, tm, pm, intBudget, r) end
                else pa :: tail
              else if (not (#ok pa)) orelse (not (#ok pb)) orelse (not (#ok pm)) then
                if depth < 8 then
                  let val r = refine (depth + 1, tm, pm, tb, pb, intBudget, tail)
                  in refine (depth + 1, ta, pa, tm, pm, intBudget, r) end
                else pa :: pm :: tail
              else if needsSubdivide2d (#u pa, #v pa, #u pm, #v pm, #u pb, #v pb, hPt) then
                let val r = refine (depth + 1, tm, pm, tb, pb, intBudget, tail)
                in refine (depth + 1, ta, pa, tm, pm, intBudget, r) end
              else pa :: tail
            end

        fun buildAll [] = []
          | buildAll [(_, pLast)] = [pLast]
          | buildAll ((ta, pa) :: (rest as ((tb, pb) :: _))) =
              let
                val intBudget = ref 0
                val tail = buildAll rest
              in
                refine (0, ta, pa, tb, pb, intBudget, tail)
              end

        val pts = Vector.fromList (buildAll seeds)
        val n = Vector.length pts

        fun splitRuns (i, cur, acc) =
          if i >= n then
            let val acc' = if hasAtLeastTwo cur then List.rev cur :: acc else acc
            in List.rev acc' end
          else
            let val p = Vector.sub (pts, i)
            in
              if not (#ok p) then
                let val acc' = if hasAtLeastTwo cur then List.rev cur :: acc else acc
                in splitRuns (i + 1, [], acc') end
              else
                let
                  val cur' = (#x p, #y p) :: cur
                  val breakHere =
                    if i + 1 < n andalso #ok (Vector.sub (pts, i + 1)) then
                      let
                        val q = Vector.sub (pts, i + 1)
                        val jump = hypot2 (#u q - #u p, #v q - #v p)
                      in
                        not (Real.isFinite jump) orelse jump > 2.5 * hPt
                      end
                    else false
                in
                  if breakHere then
                    let val acc' = if hasAtLeastTwo cur' then List.rev cur' :: acc else acc
                    in splitRuns (i + 1, [], acc') end
                  else splitRuns (i + 1, cur', acc)
                end
            end
      in
        splitRuns (0, [], [])
      end

  (* Polar curve sampler r(theta) -> (r cos theta, r sin theta). *)
  fun samplePolar2d {
        thetaMin : real,
        thetaMax : real,
        toScreen : real * real -> G2.point option,
        heightPt : real,
        f : real -> real
      } : (real * real) list list =
    sampleParametric2d {
      tMin = thetaMin,
      tMax = thetaMax,
      toScreen = toScreen,
      heightPt = heightPt,
      f = fn th =>
        let val r = safeEval1 f th
        in
          if Real.isFinite r then (r * Math.cos th, r * Math.sin th)
          else (nan, nan)
        end
    }

  (* Adaptive 3D curve sampler returning continuous 3D polylines. *)
  fun sampleCurve3d ((tMin : real, tMax : real), f : real -> G3.point3) : G3.point3 vector list =
    if not (Real.isFinite tMin) orelse not (Real.isFinite tMax)
       orelse Real.== (tMin, tMax) then []
    else
      let
        val nInit = 64
        val budget = ref 0
        val seeds =
          List.tabulate (nInit + 1, fn i =>
            let
              val t = lerpSafe (tMin, tMax, Real.fromInt i / Real.fromInt nInit)
              val () = budget := !budget + 1
            in
              (t, safeEval3 f t)
            end)

        fun refine (depth : int, ta : real, pa : G3.point3 option, tb : real, pb : G3.point3 option,
                    intBudget : int ref, tail : G3.point3 option list) : G3.point3 option list =
          if depth >= maxDepth3d orelse !budget >= maxPoints3d
             orelse !intBudget >= maxIntervalPoints3d then
            pa :: tail
          else
            let
              val tm = midpointSafe (ta, tb)
              val () = (budget := !budget + 1; intBudget := !intBudget + 1)
              val pm = safeEval3 f tm
            in
              case (pa, pm, pb) of
                (SOME a, SOME m, SOME b) =>
                  let
                    val v0 = G3.diff3 (m, a)
                    val v1 = G3.diff3 (b, m)
                    val d0 = G3.norm3 v0
                    val d1 = G3.norm3 v1
                    val need =
                      if not (Real.isFinite d0) orelse not (Real.isFinite d1)
                         orelse d0 <= 0.0 orelse d1 <= 0.0 then false
                      else
                        let val cosAng = G3.dot3 (G3.normalize3 v0, G3.normalize3 v1)
                        in cosAng < 0.9975 end
                  in
                    if need then
                      let val r = refine (depth + 1, tm, pm, tb, pb, intBudget, tail)
                      in refine (depth + 1, ta, pa, tm, pm, intBudget, r) end
                    else pa :: tail
                  end
              | (NONE, NONE, NONE) => pa :: tail
              | _ =>
                  if depth < 6 then
                    let val r = refine (depth + 1, tm, pm, tb, pb, intBudget, tail)
                    in refine (depth + 1, ta, pa, tm, pm, intBudget, r) end
                  else pa :: pm :: tail
            end

        fun buildAll [] = []
          | buildAll [(_, pLast)] = [pLast]
          | buildAll ((ta, pa) :: (rest as ((tb, pb) :: _))) =
              let
                val intBudget = ref 0
                val tail = buildAll rest
              in
                refine (0, ta, pa, tb, pb, intBudget, tail)
              end

        val all = buildAll seeds

        fun splitRuns ([], cur, acc) =
              let val acc' = if hasAtLeastTwo cur then Vector.fromList (List.rev cur) :: acc else acc
              in List.rev acc' end
          | splitRuns (NONE :: rest, cur, acc) =
              let val acc' = if hasAtLeastTwo cur then Vector.fromList (List.rev cur) :: acc else acc
              in splitRuns (rest, [], acc') end
          | splitRuns (SOME p :: rest, cur, acc) =
              splitRuns (rest, p :: cur, acc)
      in
        splitRuns (all, [], [])
      end
end
