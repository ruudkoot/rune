(* Jittered curvature-adaptive 1D/parametric/polar/3D curve samplers with
   automatic pole, asymptote, non-finite, and jump discontinuity splitting
   (docs/plans/lib/plot.md, M12, D8). *)

structure PlotSample =
struct
  structure G2 = Geom2d
  structure G3 = Geom3d

  val maxDepth1d : int = 12
  val maxPoints1d : int = 65536
  val maxDepth3d : int = 10
  val maxPoints3d : int = 16384
  val nan : real = 0.0 / 0.0

  (* Deterministic SplitMix64 PRNG for non-aliasing jittered initial seeds. *)
  fun splitMix64 (state : Word64.word) : Word64.word * real =
    let
      val s = Word64.+ (state, 0wx9e3779b97f4a7c15)
      val z1 = Word64.* (Word64.xorb (s, Word64.>> (s, 0w30)), 0wxbf58476d1ce4e5b9)
      val z2 = Word64.* (Word64.xorb (z1, Word64.>> (z1, 0w27)), 0wx94d049bb133111eb)
      val z3 = Word64.xorb (z2, Word64.>> (z2, 0w31))
      (* Top 53 bits mapped to [0, 1) *)
      val hi53 = Word64.>> (z3, 0w11)
      val hi26 = Word64.toInt (Word64.>> (hi53, 0w27))
      val lo27 = Word64.toInt (Word64.andb (hi53, 0wx7ffffff))
      val u = (Real.fromInt hi26 * 134217728.0 + Real.fromInt lo27) / 9007199254740992.0
    in
      (s, u)
    end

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

  fun sortReals (xs : real list) : real vector =
    let
      val arr = Array.fromList xs
      val n = Array.length arr
      fun swap (i, j) =
        let val tmp = Array.sub (arr, i)
        in Array.update (arr, i, Array.sub (arr, j)); Array.update (arr, j, tmp) end
      fun qsort (lo, hi) =
        if hi - lo <= 16 then
          let
            fun ins i =
              if i > hi then ()
              else
                let
                  val v = Array.sub (arr, i)
                  fun shift j =
                    if j > lo andalso Array.sub (arr, j - 1) > v then (
                      Array.update (arr, j, Array.sub (arr, j - 1));
                      shift (j - 1)
                    ) else Array.update (arr, j, v)
                in shift i; ins (i + 1) end
          in ins (lo + 1) end
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = if Array.sub (arr, mid) < Array.sub (arr, lo) then swap (lo, mid) else ()
            val () = if Array.sub (arr, hi) < Array.sub (arr, lo) then swap (lo, hi) else ()
            val () = if Array.sub (arr, hi) < Array.sub (arr, mid) then swap (mid, hi) else ()
            val piv = Array.sub (arr, mid)
            val () = swap (mid, hi - 1)
            fun part (i, j) =
              let
                fun incI k = if Array.sub (arr, k) < piv then incI (k + 1) else k
                fun decJ k = if Array.sub (arr, k) > piv then decJ (k - 1) else k
                val i' = incI (i + 1)
                val j' = decJ (j - 1)
              in
                if i' < j' then (swap (i', j'); part (i', j'))
                else i'
              end
            val p = part (lo, hi - 1)
            val () = swap (p, hi - 1)
          in
            qsort (lo, p - 1);
            qsort (p + 1, hi)
          end
    in
      if n > 1 then qsort (0, n - 1) else ();
      Array.vector arr
    end

  fun quantileSorted (v : real vector, p : real) : real =
    let
      val n = Vector.length v
    in
      if n = 0 then 0.0
      else if n = 1 then Vector.sub (v, 0)
      else
        let
          val h = p * Real.fromInt (n - 1)
          val i = Int.max (0, Int.min (n - 2, Real.floor h))
          val f = h - Real.fromInt i
        in
          Vector.sub (v, i) * (1.0 - f) + Vector.sub (v, i + 1) * f
        end
    end

  (* Robust auto Y-range estimation that resists pole explosions like tan(x), 1/x. *)
  fun estimateFunYRange (xScale : PlotScale.continuous, xMin : real, xMax : real,
                         f : real -> real) : (real * real) option =
    let
      val uMin = PlotScale.forward xScale xMin
      val uMax = PlotScale.forward xScale xMax
    in
      if not (Real.isFinite uMin) orelse not (Real.isFinite uMax) then NONE
      else
        let
          val n = 256
          fun collect (i, st, acc) =
            if i > n then acc
            else
              let
                val (st', u) = splitMix64 st
                val frac =
                  if i = 0 then 0.0
                  else if i = n then 1.0
                  else (Real.fromInt i - 0.35 + 0.70 * u) / Real.fromInt n
                val ux = uMin + frac * (uMax - uMin)
                val x = PlotScale.inverse xScale ux
                val y = safeEval1 f x
              in
                if Real.isFinite y then collect (i + 1, st', y :: acc)
                else collect (i + 1, st', acc)
              end
          val ys = collect (0, 0wx517cc1b727220a95, [])
        in
          case ys of
            [] => NONE
          | _ =>
              let
                val sv = sortReals ys
                val len = Vector.length sv
                val loAll = Vector.sub (sv, 0)
                val hiAll = Vector.sub (sv, len - 1)
                val q05 = quantileSorted (sv, 0.05)
                val q25 = quantileSorted (sv, 0.25)
                val q75 = quantileSorted (sv, 0.75)
                val q95 = quantileSorted (sv, 0.95)
                val iqr = Real.max (q75 - q25, q95 - q05)
                val robustSpan = Real.max (1.0e~9, iqr)
                val fullSpan = hiAll - loAll
              in
                if fullSpan > 12.0 * robustSpan andalso len >= 16 then
                  let
                    val pad = Real.max (0.1 * (q95 - q05), 0.5 * (q75 - q25))
                    val loR = Real.max (loAll, q05 - pad)
                    val hiR = Real.min (hiAll, q95 + pad)
                  in
                    SOME (loR, hiR)
                  end
                else
                  SOME (loAll, hiAll)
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
      val d0 = Math.sqrt (dx0 * dx0 + dy0 * dy0)
      val d1 = Math.sqrt (dx1 * dx1 + dy1 * dy1)
      val chordDx = u1 - u0
      val chordDy = v1 - v0
      val chordLen = Math.sqrt (chordDx * chordDx + chordDy * chordDy)
    in
      if chordLen < 0.4 then false
      else if d0 < 1.0e~9 orelse d1 < 1.0e~9 then false
      else
        let
          (* Perpendicular distance from midpoint to chord *)
          val crossAbs = Real.abs (chordDx * (vm - v0) - chordDy * (um - u0))
          val perp = crossAbs / chordLen
          (* Cosine of turning angle: cos(5 deg) = 0.9961947 *)
          val cosAng = (dx0 * dx1 + dy0 * dy1) / (d0 * d1)
        in
          perp > 0.35
          orelse cosAng < 0.996
          orelse Real.abs (v1 - v0) > 0.25 * heightPt
        end
    end

  type sample_pt = {x : real, y : real, u : real, v : real, ok : bool}

  (* Adaptive 1D sampler returning split polylines in data space `(x, y)`. *)
  fun sampleFun2d {
        xScale : PlotScale.continuous,
        yScale : PlotScale.continuous,
        xMin : real,
        xMax : real,
        yMin : real,
        yMax : real,
        widthPt : real,
        heightPt : real,
        f : real -> real
      } : (real * real) list list =
    let
      val sx0 = PlotScale.forward xScale xMin
      val sx1 = PlotScale.forward xScale xMax
      val sy0 = PlotScale.forward yScale yMin
      val sy1 = PlotScale.forward yScale yMax
    in
      if not (Real.isFinite sx0) orelse not (Real.isFinite sx1)
         orelse not (Real.isFinite sy0) orelse not (Real.isFinite sy1)
         orelse Real.abs (sx1 - sx0) <= 1.0e~30
         orelse Real.abs (sy1 - sy0) <= 1.0e~30 then []
      else
        let
          val wPt = Real.max (16.0, widthPt)
          val hPt = Real.max (16.0, heightPt)
          val xSpanU = sx1 - sx0
          val ySpanU = sy1 - sy0

          fun evalAtU (ux : real) : sample_pt =
            let
              val x = PlotScale.inverse xScale ux
              val y = safeEval1 f x
              val uy = PlotScale.forward yScale y
            in
              if Real.isFinite x andalso Real.isFinite y andalso Real.isFinite uy then
                let
                  val su = ((ux - sx0) / xSpanU) * wPt
                  val sv = (1.0 - (uy - sy0) / ySpanU) * hPt
                in
                  if Real.isFinite su andalso Real.isFinite sv then
                    {x = x, y = y, u = su, v = sv, ok = true}
                  else
                    {x = x, y = nan, u = su, v = nan, ok = false}
                end
              else
                {x = x, y = nan, u = ((ux - sx0) / xSpanU) * wPt, v = nan, ok = false}
            end

          val budget = ref 0
          val nInit = 65

          (* Build jittered initial u-coordinates *)
          fun buildSeeds (i, st, acc) =
            if i > nInit then List.rev acc
            else
              let
                val (st', r) = splitMix64 st
                val frac =
                  if i = 0 then 0.0
                  else if i = nInit then 1.0
                  else (Real.fromInt (i - 1) + 0.15 + 0.70 * r) / Real.fromInt (nInit - 1)
                val ux = sx0 + frac * xSpanU
              in
                buildSeeds (i + 1, st', ux :: acc)
              end

          val seedUs = buildSeeds (0, 0wx243f6a8885a308d3, [])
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
                        val len = Math.sqrt (dx * dx + dy * dy)
                      in
                        len > 1.0e~9 andalso
                        List.all (fn (_, p) =>
                          #ok p andalso
                          Real.abs (dx * (#v p - #v p0) - dy * (#u p - #u p0)) / len < 1.0e~6) rest
                      end
                  end
            | [] => true

          fun insideView (p : sample_pt) : bool =
            #ok p andalso #v p >= 0.0 andalso #v p <= hPt

          fun insideLoose (p : sample_pt) : bool =
            #ok p andalso #v p >= ~2.0 * hPt andalso #v p <= 3.0 * hPt

          (* Recursive refinement returns list of (ux, sample_pt) EXCLUDING the right endpoint *)
          fun refine (depth : int, ua : real, pa : sample_pt, ub : real, pb : sample_pt)
                     : (real * sample_pt) list =
            if depth >= maxDepth1d orelse !budget >= maxPoints1d then
              [(ua, pa)]
            else
              let
                val um = 0.5 * (ua + ub)
                val () = budget := !budget + 1
                val pm = evalAtU um
                val du = Real.abs (#u pb - #u pa)
              in
                if not (#ok pa) andalso not (#ok pb) then
                  if depth < 5 andalso du > 2.0 then
                    refine (depth + 1, ua, pa, um, pm) @ refine (depth + 1, um, pm, ub, pb)
                  else [(ua, pa)]
                else if (not (#ok pa)) orelse (not (#ok pb)) orelse (not (#ok pm)) then
                  if depth < 9 andalso du > 0.25 then
                    refine (depth + 1, ua, pa, um, pm) @ refine (depth + 1, um, pm, ub, pb)
                  else [(ua, pa), (um, pm)]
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
                      [(ua, pa)]
                    else if signFlipHuge orelse crossesEdge orelse jumpCheck
                            orelse (not outBoth andalso needsSubdivide2d (#u pa, #v pa, #u pm, #v pm, #u pb, #v pb, hPt)) then
                      refine (depth + 1, ua, pa, um, pm) @ refine (depth + 1, um, pm, ub, pb)
                    else
                      [(ua, pa)]
                  end
              end

          val samples : sample_pt vector =
            if allLinear then
              case seedPts of
                ((_, p0) :: _) =>
                  let val (_, pLast) = List.last seedPts
                  in Vector.fromList [p0, pLast] end
              | [] => Vector.fromList []
            else
              let
                fun loop ([], acc) = List.rev acc
                  | loop ([(_, pLast)], acc) = List.rev (pLast :: acc)
                  | loop ((ua, pa) :: (rest as ((ub, pb) :: _)), acc) =
                      let
                        val seg = refine (0, ua, pa, ub, pb)
                        val acc' = List.foldl (fn ((_, p), a) => p :: a) acc seg
                      in
                        loop (rest, acc')
                      end
              in
                Vector.fromList (loop (seedPts, []))
              end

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
                  val farA = #v a < ~0.5 * hPt orelse #v a > 1.5 * hPt
                  val farB = #v b < ~0.5 * hPt orelse #v b > 1.5 * hPt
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
                  oppSignPole orelse stepJump orelse extremeJump
                  orelse (farA andalso farB)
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
                      val ux = sx0 + ((#u a + t * (#u b - #u a)) / wPt) * xSpanU
                      val uy = sy0 + (1.0 - (va + t * dv) / hPt) * ySpanU
                    in
                      (PlotScale.inverse xScale ux, PlotScale.inverse yScale uy)
                    end
                  val t0 =
                    if va < vLo then (vLo - va) / dv
                    else if va > vHi then (vHi - va) / dv
                    else 0.0
                  val t1 =
                    if vb < vLo then (vLo - va) / dv
                    else if vb > vHi then (vHi - va) / dv
                    else 1.0
                  val tA = Real.max (0.0, Real.min (1.0, t0))
                  val tB = Real.max (0.0, Real.min (1.0, t1))
                in
                  if tA >= tB then NONE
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
                if List.length cur >= 2 then List.rev cur :: acc else acc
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

          (* Split samples into continuous polylines, skipping non-finite points and breaks *)
          fun splitRuns (i : int, cur : sample_pt list, acc : (real * real) list list) =
            if i >= nSamp then
              let val extra = if List.length cur >= 2 then clipRun (List.rev cur) else []
              in List.rev (List.rev extra @ acc) end
            else
              let
                val p = Vector.sub (samples, i)
              in
                if not (#ok p) then
                  let val extra = if List.length cur >= 2 then clipRun (List.rev cur) else []
                  in splitRuns (i + 1, [], List.rev extra @ acc) end
                else
                  let
                    val cur' = p :: cur
                  in
                    if i + 1 < nSamp andalso isDiscontinuity i then
                      let val extra = if List.length cur' >= 2 then clipRun (List.rev cur') else []
                      in splitRuns (i + 1, [], List.rev extra @ acc) end
                    else
                      splitRuns (i + 1, cur', acc)
                  end
              end
        in
          splitRuns (0, [], [])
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
       orelse Real.abs (tMax - tMin) <= 1.0e~30 then []
    else
      let
        val hPt = Real.max (16.0, heightPt)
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
              val (st', r) = splitMix64 st
              val frac =
                if i = 0 then 0.0
                else if i = nInit then 1.0
                else (Real.fromInt (i - 1) + 0.15 + 0.70 * r) / Real.fromInt (nInit - 1)
              val t = tMin + frac * (tMax - tMin)
            in
              buildSeeds (i + 1, st', t :: acc)
            end

        val seeds = List.map (fn t => (budget := !budget + 1; (t, evalT t))) (buildSeeds (0, 0wx13198a2e03707344, []))

        fun refine (depth : int, ta : real, pa : sample_pt, tb : real, pb : sample_pt)
                   : (real * sample_pt) list =
          if depth >= maxDepth1d orelse !budget >= maxPoints1d then [(ta, pa)]
          else
            let
              val tm = 0.5 * (ta + tb)
              val () = budget := !budget + 1
              val pm = evalT tm
            in
              if not (#ok pa) andalso not (#ok pb) then
                if depth < 4 then
                  refine (depth + 1, ta, pa, tm, pm) @ refine (depth + 1, tm, pm, tb, pb)
                else [(ta, pa)]
              else if (not (#ok pa)) orelse (not (#ok pb)) orelse (not (#ok pm)) then
                if depth < 8 then
                  refine (depth + 1, ta, pa, tm, pm) @ refine (depth + 1, tm, pm, tb, pb)
                else [(ta, pa), (tm, pm)]
              else if needsSubdivide2d (#u pa, #v pa, #u pm, #v pm, #u pb, #v pb, hPt) then
                refine (depth + 1, ta, pa, tm, pm) @ refine (depth + 1, tm, pm, tb, pb)
              else [(ta, pa)]
            end

        fun collect ([], acc) = List.rev acc
          | collect ([(_, pLast)], acc) = List.rev (pLast :: acc)
          | collect ((ta, pa) :: (rest as ((tb, pb) :: _)), acc) =
              let
                val seg = refine (0, ta, pa, tb, pb)
                val acc' = List.foldl (fn ((_, p), a) => p :: a) acc seg
              in
                collect (rest, acc')
              end

        val pts = Vector.fromList (collect (seeds, []))
        val n = Vector.length pts

        fun splitRuns (i, cur, acc) =
          if i >= n then
            let val acc' = if List.length cur >= 2 then List.rev cur :: acc else acc
            in List.rev acc' end
          else
            let val p = Vector.sub (pts, i)
            in
              if not (#ok p) then
                let val acc' = if List.length cur >= 2 then List.rev cur :: acc else acc
                in splitRuns (i + 1, [], acc') end
              else
                let
                  val cur' = (#x p, #y p) :: cur
                  val breakHere =
                    if i + 1 < n andalso #ok (Vector.sub (pts, i + 1)) then
                      let
                        val q = Vector.sub (pts, i + 1)
                        val jump = Math.sqrt ((#u q - #u p) * (#u q - #u p) + (#v q - #v p) * (#v q - #v p))
                      in
                        jump > 2.5 * hPt
                      end
                    else false
                in
                  if breakHere then
                    let val acc' = if List.length cur' >= 2 then List.rev cur' :: acc else acc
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
       orelse Real.abs (tMax - tMin) <= 1.0e~30 then []
    else
      let
        val nInit = 64
        val budget = ref 0
        val seeds =
          List.tabulate (nInit + 1, fn i =>
            let
              val t = tMin + Real.fromInt i * (tMax - tMin) / Real.fromInt nInit
              val () = budget := !budget + 1
            in
              (t, safeEval3 f t)
            end)

        fun refine (depth : int, ta : real, pa : G3.point3 option, tb : real, pb : G3.point3 option)
                   : (real * G3.point3 option) list =
          if depth >= maxDepth3d orelse !budget >= maxPoints3d then [(ta, pa)]
          else
            let
              val tm = 0.5 * (ta + tb)
              val () = budget := !budget + 1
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
                      if d0 < 1.0e~9 orelse d1 < 1.0e~9 then false
                      else
                        let val cosAng = G3.dot3 (v0, v1) / (d0 * d1)
                        in cosAng < 0.9975 end
                  in
                    if need then
                      refine (depth + 1, ta, pa, tm, pm) @ refine (depth + 1, tm, pm, tb, pb)
                    else [(ta, pa)]
                  end
              | (NONE, NONE, NONE) => [(ta, pa)]
              | _ =>
                  if depth < 6 then
                    refine (depth + 1, ta, pa, tm, pm) @ refine (depth + 1, tm, pm, tb, pb)
                  else [(ta, pa), (tm, pm)]
            end

        fun collect ([], acc) = List.rev acc
          | collect ([(_, pLast)], acc) = List.rev (pLast :: acc)
          | collect ((ta, pa) :: (rest as ((tb, pb) :: _)), acc) =
              let
                val seg = refine (0, ta, pa, tb, pb)
                val acc' = List.foldl (fn ((_, p), a) => p :: a) acc seg
              in
                collect (rest, acc')
              end

        val all = collect (seeds, [])

        fun splitRuns ([], cur, acc) =
              let val acc' = if List.length cur >= 2 then Vector.fromList (List.rev cur) :: acc else acc
              in List.rev acc' end
          | splitRuns (NONE :: rest, cur, acc) =
              let val acc' = if List.length cur >= 2 then Vector.fromList (List.rev cur) :: acc else acc
              in splitRuns (rest, [], acc') end
          | splitRuns (SOME p :: rest, cur, acc) =
              splitRuns (rest, p :: cur, acc)
      in
        splitRuns (all, [], [])
      end
end
