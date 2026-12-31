(* Fast Gauss Transform (`FGT`) and Improved Fast Gauss Transform (`IFGT`)
   implementing Greengard-Strain 1-D/2-D/3-D Hermite/Taylor box expansions and
   Yang-Duraiswami-Gumerov `k`-center clustering + multivariate Taylor
   truncation for arbitrary dimension `d >= 1`.

   Implements: FGT *)
structure Fgt :> FGT =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure E = FftError

  datatype method =
      Auto
    | Direct
    | BoxHermite
    | ImprovedFgt

  type options = {
    h : real,
    eps : real,
    method : method,
    maxClusters : int option,
    maxOrder : int option,
    limits : E.limits
  }

  fun defaultOptions {h : real, eps : real} : options = {
    h = h,
    eps = eps,
    method = Auto,
    maxClusters = NONE,
    maxOrder = NONE,
    limits = E.defaultLimits
  }

  (* ---- Input Validation & Limits ---- *)

  fun checkFiniteRv (ctx : string, what : string, rv : RealVector.vector) : unit =
    let
      val n = RealVector.length rv
      fun lp i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (rv, i)) then lp (i + 1)
        else E.fail (E.NonFiniteInput, ctx, what ^ " contains non-finite value")
    in lp 0 end

  fun checkLimits (ctx : string, lim : E.limits, n : int, m : int, d : int) : unit =
    let
      val () = FftLimits.validate lim
      val nInf = IntInf.fromInt n
      val mInf = IntInf.fromInt m
      val dInf = IntInf.fromInt d
      val totalIn = IntInf.+ (IntInf.* (nInf, dInf), IntInf.* (mInf, dInf))
    in
      if IntInf.> (mInf, #maxElements lim) orelse IntInf.> (totalIn, #maxElements lim) then
        E.fail (E.LimitExceeded, ctx, "input/output point count exceeds maxElements")
      else ()
    end

  fun parsePoints (ctx : string, src : T.f64, wts : T.f64, tgt : T.f64)
      : int * int * int * RealVector.vector * RealVector.vector * RealVector.vector =
    let
      val (n, dS) =
        case T.shape src of
          [n] => (n, 1)
        | [n, d] => (n, d)
        | _ => E.fail (E.InvalidShape, ctx, "sources must have shape [N] or [N, d]")
      val (m, dT) =
        case T.shape tgt of
          [m] => (m, 1)
        | [m, d] => (m, d)
        | _ => E.fail (E.InvalidShape, ctx, "targets must have shape [M] or [M, d]")
      val () =
        if dS < 1 then E.fail (E.InvalidShape, ctx, "dimension d must be >= 1")
        else if dS <> dT then
          E.fail (E.ShapeMismatch, ctx,
            "sources dimension " ^ Int.toString dS ^ " does not match targets dimension " ^ Int.toString dT)
        else ()
      val () =
        case T.shape wts of
          [nw] =>
            if nw <> n then
              E.fail (E.ShapeMismatch, ctx,
                "weights length " ^ Int.toString nw ^ " does not match sources count " ^ Int.toString n)
            else ()
        | _ => E.fail (E.InvalidShape, ctx, "weights must be a 1-D tensor [N]")
      val srcV = T.toRealVector (T.contiguous src)
      val wtsV = T.toRealVector (T.contiguous wts)
      val tgtV = T.toRealVector (T.contiguous tgt)
      val () = checkFiniteRv (ctx, "sources", srcV)
      val () = checkFiniteRv (ctx, "weights", wtsV)
      val () = checkFiniteRv (ctx, "targets", tgtV)
    in
      (n, m, dS, srcV, wtsV, tgtV)
    end

  fun validateParams (ctx : string, opts : options) : unit =
    let
      val () = FftLimits.validate (#limits opts)
    in
      if not (Real.isFinite (#h opts)) orelse #h opts <= 0.0 then
        E.fail (E.InvalidArgument, ctx, "bandwidth h must be finite and > 0")
      else if not (Real.isFinite (#eps opts)) orelse #eps opts <= 0.0 then
        E.fail (E.InvalidArgument, ctx, "tolerance eps must be finite and > 0")
      else (
        case #maxClusters opts of
          SOME k => if k < 1 then E.fail (E.InvalidArgument, ctx, "maxClusters must be >= 1") else ()
        | NONE => ();
        case #maxOrder opts of
          SOME p => if p < 1 then E.fail (E.InvalidArgument, ctx, "maxOrder must be >= 1") else ()
        | NONE => ()
      )
    end

  (* ---- Direct Compensated Reference Evaluator (`DotAcc.sum2`) ---- *)

  fun evalDirectCore (n : int, m : int, d : int, h : real,
                      srcV : RealVector.vector, wtsV : RealVector.vector,
                      tgtV : RealVector.vector) : T.f64 =
    if m = 0 then T.zeros D.f64 [0]
    else if n = 0 then T.zeros D.f64 [m]
    else
      let
        val invH2 = 1.0 / (h * h)
        val out = RealArray.array (m, 0.0)
        val terms = RealArray.array (n, 0.0)
        fun evalTarget j =
          if j >= m then ()
          else
            let
              val yOff = j * d
              fun evalSource i =
                if i >= n then ()
                else
                  let
                    val xOff = i * d
                    fun sqDist (k, acc) =
                      if k >= d then acc
                      else
                        let val diff = RealVector.sub (tgtV, yOff + k) - RealVector.sub (srcV, xOff + k)
                        in sqDist (k + 1, acc + diff * diff) end
                    val r2 = sqDist (0, 0.0) * invH2
                    val term = if r2 > 745.0 then 0.0 else RealVector.sub (wtsV, i) * Math.exp (~r2)
                  in
                    RealArray.update (terms, i, term);
                    evalSource (i + 1)
                  end
              val () = evalSource 0
              val sumJ = DotAcc.sum2 (RealArray.vector terms)
            in
              RealArray.update (out, j, sumJ);
              evalTarget (j + 1)
            end
        val () = evalTarget 0
      in
        T.fromRealVector ([m], RealArray.vector out)
      end

  fun evaluateDirect {h : real, limits : E.limits}
                     {sources : T.f64, weights : T.f64, targets : T.f64} : T.f64 =
    let
      val ctx = "Fgt.evaluateDirect"
      val () = FftLimits.validate limits
      val () =
        if not (Real.isFinite h) orelse h <= 0.0 then
          E.fail (E.InvalidArgument, ctx, "bandwidth h must be finite and > 0")
        else ()
      val (n, m, d, srcV, wtsV, tgtV) = parsePoints (ctx, sources, weights, targets)
      val () = checkLimits (ctx, limits, n, m, d)
    in
      evalDirectCore (n, m, d, h, srcV, wtsV, tgtV)
    end

  (* ---- Factorial & Hermite Function Utilities ---- *)

  fun factorialTable (maxN : int) : RealVector.vector =
    let
      val arr = RealArray.array (maxN + 1, 1.0)
      fun lp i =
        if i > maxN then ()
        else (RealArray.update (arr, i, RealArray.sub (arr, i - 1) * Real.fromInt i); lp (i + 1))
      val () = if maxN >= 1 then lp 1 else ()
    in RealArray.vector arr end

  (* Evaluate h_n(t) = exp(-t^2) * H_n(t) for n = 0 .. deg into dst[0..deg]. *)
  fun evalHermiteFuncs (t : real, deg : int, dst : RealArray.array) : unit =
    let
      val e0 = if t * t > 745.0 then 0.0 else Math.exp (~(t * t))
      val () = RealArray.update (dst, 0, e0)
    in
      if deg >= 1 then
        let
          val () = RealArray.update (dst, 1, 2.0 * t * e0)
          fun lp n =
            if n >= deg then ()
            else
              let
                val hCur = RealArray.sub (dst, n)
                val hPrev = RealArray.sub (dst, n - 1)
              in
                RealArray.update (dst, n + 1, 2.0 * t * hCur - 2.0 * Real.fromInt n * hPrev);
                lp (n + 1)
              end
        in lp 1 end
      else ()
    end

  (* Choose Hermite truncation order p >= 1 using Cramer's inequality bound:
     |s^n / n! * h_n(t)| <= 1.09 * (sqrt(2) * r)^n / sqrt(n!) *)
  fun chooseHermiteOrder (d : int, r : real, eps : real, maxOrdOpt : int option) : int =
    let
      val target = Real.max (1.0e~16, 0.25 * eps / Real.fromInt d)
      val sr = Math.sqrt 2.0 * r
      val cap = case maxOrdOpt of SOME mo => Int.min (mo, 64) | NONE => 40
      fun tailErr (p : int) : real =
        let
          fun lp (m, term, acc) =
            if m >= p + 25 then acc
            else
              let
                val nextTerm = term * sr / Math.sqrt (Real.fromInt (m + 1))
              in
                lp (m + 1, nextTerm, acc + term)
              end
          fun startTerm (m, t) =
            if m >= p then t
            else startTerm (m + 1, t * sr / Math.sqrt (Real.fromInt (m + 1)))
          val t0 = 1.09 * startTerm (0, 1.0)
        in
          lp (p, t0, 0.0)
        end
      fun search p =
        if p >= cap then cap
        else if tailErr p <= target then p
        else search (p + 1)
    in
      search 2
    end

  (* ---- Greengard-Strain Box Hermite/Taylor FGT for d = 1, 2, 3 ---- *)

  fun powInt (b : int, e : int) : int =
    let fun lp (k, acc) = if k <= 0 then acc else lp (k - 1, acc * b)
    in lp (e, 1) end

  fun hashBox3 (bx : int, by : int, bz : int, mask : int) : int =
    let
      val h = Word.fromInt bx * 0w73856093
      val h = Word.xorb (h, Word.fromInt by * 0w19349663)
      val h = Word.xorb (h, Word.fromInt bz * 0w83492791)
    in
      Word.toInt (Word.andb (h, Word.fromInt mask))
    end

  fun nextPow2AtLeast (k : int) : int =
    let fun lp p = if p >= k then p else lp (p * 2)
    in lp 8 end

  fun evalBoxHermite (ctx : string, opts : options, n : int, m : int, d : int,
                      srcV : RealVector.vector, wtsV : RealVector.vector,
                      tgtV : RealVector.vector) : T.f64 =
    let
      val h = #h opts
      val invH = 1.0 / h
      val eps = #eps opts
      val lim = #limits opts
      val r = if d <= 2 then 0.5 else 0.35
      val boxLen = 2.0 * r
      val invBox = 1.0 / boxLen
      val p = chooseHermiteOrder (d, r, eps, #maxOrder opts)
      val pD = powInt (p, d)
      val rCutSq = Real.max (4.0, Math.ln (4.0 / Real.min (0.5, eps)))
      val rCut = Math.sqrt rCutSq
      val kCut = Real.ceil ((rCut + boxLen) * invBox)

      (* Scale points by 1/h and find global minimum per coordinate *)
      val sx = RealVector.tabulate (n * d, fn i => RealVector.sub (srcV, i) * invH)
      val sy = RealVector.tabulate (m * d, fn i => RealVector.sub (tgtV, i) * invH)
      val mins = RealArray.array (d, RealVector.sub (sx, 0))
      fun updateMins (v : RealVector.vector, cnt : int) =
        let
          fun lp i =
            if i >= cnt then ()
            else
              let
                fun lpK k =
                  if k >= d then ()
                  else
                    let val x = RealVector.sub (v, i * d + k)
                    in if x < RealArray.sub (mins, k) then RealArray.update (mins, k, x) else ();
                       lpK (k + 1) end
              in lpK 0; lp (i + 1) end
        in lp 0 end
      val () = updateMins (sx, n)
      val () = updateMins (sy, m)
      val min0 = RealArray.sub (mins, 0)
      val min1 = if d >= 2 then RealArray.sub (mins, 1) else 0.0
      val min2 = if d >= 3 then RealArray.sub (mins, 2) else 0.0

      fun coordToBox (v : RealVector.vector, idx : int) : int * int * int =
        let
          val bx = Real.floor ((RealVector.sub (v, idx * d) - min0) * invBox)
          val by = if d >= 2 then Real.floor ((RealVector.sub (v, idx * d + 1) - min1) * invBox) else 0
          val bz = if d >= 3 then Real.floor ((RealVector.sub (v, idx * d + 2) - min2) * invBox) else 0
        in (bx, by, bz) end

      fun boxCenter (bx : int, by : int, bz : int) : real * real * real =
        (min0 + (Real.fromInt bx + 0.5) * boxLen,
         if d >= 2 then min1 + (Real.fromInt by + 0.5) * boxLen else 0.0,
         if d >= 3 then min2 + (Real.fromInt bz + 0.5) * boxLen else 0.0)

      (* Group points into boxes using an open-chained hash table *)
      fun groupBoxes (v : RealVector.vector, cnt : int)
          : ((int * int * int) * int vector) vector * ((int * int * int) * int) list array * int =
        let
          val cap = nextPow2AtLeast (Int.max (8, cnt))
          val mask = cap - 1
          val buckets = Array.array (cap, [] : ((int * int * int) * int list ref) list)
          val boxList = ref ([] : ((int * int * int) * int list ref) list)
          fun insert i =
            if i >= cnt then ()
            else
              let
                val key = coordToBox (v, i)
                val hIdx = hashBox3 (#1 key, #2 key, #3 key, mask)
                val chain = Array.sub (buckets, hIdx)
              in
                case List.find (fn (k, _) => k = key) chain of
                  SOME (_, rList) => rList := i :: !rList
                | NONE =>
                    let val rList = ref [i]
                    in
                      Array.update (buckets, hIdx, (key, rList) :: chain);
                      boxList := (key, rList) :: !boxList
                    end;
                insert (i + 1)
              end
          val () = insert 0
          val boxesVec = Vector.fromList (List.map (fn (k, rL) => (k, Vector.fromList (List.rev (!rL)))) (List.rev (!boxList)))
          val lookup = Array.array (cap, [] : ((int * int * int) * int) list)
          fun fillLookup idx =
            if idx >= Vector.length boxesVec then ()
            else
              let
                val (key, _) = Vector.sub (boxesVec, idx)
                val hIdx = hashBox3 (#1 key, #2 key, #3 key, mask)
              in
                Array.update (lookup, hIdx, (key, idx) :: Array.sub (lookup, hIdx));
                fillLookup (idx + 1)
              end
          val () = fillLookup 0
        in
          (boxesVec, lookup, mask)
        end

      val (srcBoxes, srcLookup, srcMask) = groupBoxes (sx, n)
      val (tgtBoxes, _, _) = groupBoxes (sy, m)
      val nSrcBoxes = Vector.length srcBoxes
      val nTgtBoxes = Vector.length tgtBoxes

      (* Check workspace bytes against limits BEFORE allocating Hermite tables *)
      val directThresh = if d = 1 then 6 else if d = 2 then 14 else 28
      val estWorkBytes =
        IntInf.* (IntInf.* (IntInf.fromInt (nSrcBoxes + nTgtBoxes), IntInf.fromInt pD), IntInf.fromInt 8)
      val () =
        if IntInf.> (estWorkBytes, IntInf.max (#maxPlanBytes lim, IntInf.* (#maxElements lim, IntInf.fromInt 8))) then
          E.fail (E.LimitExceeded, ctx, "FGT box Hermite workspace exceeds plan/element limits")
        else ()

      val fact = factorialTable (2 * p)
      val invFact = RealVector.tabulate (2 * p + 1, fn i => 1.0 / RealVector.sub (fact, i))
      val altInvFact = RealVector.tabulate (p + 1, fn i =>
        let val v = RealVector.sub (invFact, i) in if i mod 2 = 0 then v else ~v end)

      (* Build Hermite moments A_alpha(B) for source boxes with >= directThresh points *)
      val srcMoments = Vector.tabulate (nSrcBoxes, fn bIdx =>
        let
          val (bKey, pts) = Vector.sub (srcBoxes, bIdx)
          val nPts = Vector.length pts
        in
          if nPts < directThresh then NONE
          else
            let
              val (cx, cy, cz) = boxCenter bKey
              val mom = RealArray.array (pD, 0.0)
              val px = RealArray.array (p, 1.0)
              val py = RealArray.array (p, 1.0)
              val pz = RealArray.array (p, 1.0)
              fun fillPow (dx, arr) =
                let
                  val () = RealArray.update (arr, 0, 1.0)
                  fun lp k =
                    if k >= p then ()
                    else (RealArray.update (arr, k, RealArray.sub (arr, k - 1) * dx / Real.fromInt k); lp (k + 1))
                in lp 1 end
              fun addPt idx =
                if idx >= nPts then ()
                else
                  let
                    val pt = Vector.sub (pts, idx)
                    val q = RealVector.sub (wtsV, pt)
                    val dx = RealVector.sub (sx, pt * d) - cx
                    val () = fillPow (dx, px)
                  in
                    if d = 1 then
                      let fun lp a = if a >= p then ()
                                     else (RealArray.update (mom, a, RealArray.sub (mom, a) + q * RealArray.sub (px, a)); lp (a + 1))
                      in lp 0 end
                    else if d = 2 then
                      let
                        val dy = RealVector.sub (sx, pt * d + 1) - cy
                        val () = fillPow (dy, py)
                        fun lpA a =
                          if a >= p then ()
                          else
                            let val qa = q * RealArray.sub (px, a)
                                val base = a * p
                                fun lpB b = if b >= p then ()
                                            else (RealArray.update (mom, base + b, RealArray.sub (mom, base + b) + qa * RealArray.sub (py, b)); lpB (b + 1))
                            in lpB 0; lpA (a + 1) end
                      in lpA 0 end
                    else
                      let
                        val dy = RealVector.sub (sx, pt * d + 1) - cy
                        val dz = RealVector.sub (sx, pt * d + 2) - cz
                        val () = fillPow (dy, py)
                        val () = fillPow (dz, pz)
                        fun lpA a =
                          if a >= p then ()
                          else
                            let val qa = q * RealArray.sub (px, a)
                                fun lpB b =
                                  if b >= p then ()
                                  else
                                    let val qab = qa * RealArray.sub (py, b)
                                        val base = (a * p + b) * p
                                        fun lpC c =
                                          if c >= p then ()
                                          else (RealArray.update (mom, base + c, RealArray.sub (mom, base + c) + qab * RealArray.sub (pz, c)); lpC (c + 1))
                                    in lpC 0; lpB (b + 1) end
                            in lpB 0; lpA (a + 1) end
                      in lpA 0 end;
                    addPt (idx + 1)
                  end
              val () = addPt 0
            in
              SOME (RealArray.vector mom)
            end
        end)

      (* Evaluate for each target box C *)
      val out = RealArray.array (m, 0.0)
      val hxArr = RealArray.array (2 * p, 0.0)
      val hyArr = RealArray.array (2 * p, 0.0)
      val hzArr = RealArray.array (2 * p, 0.0)
      val tPowX = RealArray.array (p, 1.0)
      val tPowY = RealArray.array (p, 1.0)
      val tPowZ = RealArray.array (p, 1.0)
      val taylorThresh = if d = 1 then p else if d = 2 then 2 * p else 3 * p

      fun minBoxDistSq ((ax, ay, az), (bx, by, bz)) : real =
        let
          fun axisDist (u, v) =
            let val diff = Int.abs (u - v) - 1
            in if diff <= 0 then 0.0 else Real.fromInt diff * boxLen end
          val dx = axisDist (ax, bx)
          val dy = if d >= 2 then axisDist (ay, by) else 0.0
          val dz = if d >= 3 then axisDist (az, bz) else 0.0
        in dx * dx + dy * dy + dz * dz end

      val probeCount = powInt (2 * kCut + 1, d)
      val useProbe = probeCount < nSrcBoxes

      fun lookupSrcBox key : int option =
        let
          val hIdx = hashBox3 (#1 key, #2 key, #3 key, srcMask)
        in
          case List.find (fn (k, _) => k = key) (Array.sub (srcLookup, hIdx)) of
            SOME (_, idx) => SOME idx
          | NONE => NONE
        end

      fun forNearbySrcBoxes (cKey as (cxI, cyI, czI), f : int -> unit) : unit =
        if not useProbe then
          let
            fun lp bIdx =
              if bIdx >= nSrcBoxes then ()
              else
                let val (bKey, _) = Vector.sub (srcBoxes, bIdx)
                in
                  if minBoxDistSq (bKey, cKey) <= rCutSq then f bIdx else ();
                  lp (bIdx + 1)
                end
          in lp 0 end
        else if d = 1 then
          let
            fun lp dx =
              if dx > kCut then ()
              else (
                case lookupSrcBox (cxI + dx, 0, 0) of
                  SOME bIdx =>
                    if minBoxDistSq ((cxI + dx, 0, 0), cKey) <= rCutSq then f bIdx else ()
                | NONE => ();
                lp (dx + 1)
              )
          in lp (~kCut) end
        else if d = 2 then
          let
            fun lpX dx =
              if dx > kCut then ()
              else
                let
                  fun lpY dy =
                    if dy > kCut then ()
                    else (
                      case lookupSrcBox (cxI + dx, cyI + dy, 0) of
                        SOME bIdx =>
                          if minBoxDistSq ((cxI + dx, cyI + dy, 0), cKey) <= rCutSq then f bIdx else ()
                      | NONE => ();
                      lpY (dy + 1)
                    )
                in lpY (~kCut); lpX (dx + 1) end
          in lpX (~kCut) end
        else
          let
            fun lpX dx =
              if dx > kCut then ()
              else
                let
                  fun lpY dy =
                    if dy > kCut then ()
                    else
                      let
                        fun lpZ dz =
                          if dz > kCut then ()
                          else (
                            case lookupSrcBox (cxI + dx, cyI + dy, czI + dz) of
                              SOME bIdx =>
                                if minBoxDistSq ((cxI + dx, cyI + dy, czI + dz), cKey) <= rCutSq then f bIdx else ()
                            | NONE => ();
                            lpZ (dz + 1)
                          )
                      in lpZ (~kCut); lpY (dy + 1) end
                in lpY (~kCut); lpX (dx + 1) end
          in lpX (~kCut) end

      fun evalDirectBoxPair (srcPts : int vector, tgtPts : int vector) : unit =
        let
          val ns = Vector.length srcPts
          val nt = Vector.length tgtPts
          fun lpT ti =
            if ti >= nt then ()
            else
              let
                val j = Vector.sub (tgtPts, ti)
                val yOff = j * d
                fun lpS (si, acc) =
                  if si >= ns then acc
                  else
                    let
                      val i = Vector.sub (srcPts, si)
                      val xOff = i * d
                      val d0 = RealVector.sub (sy, yOff) - RealVector.sub (sx, xOff)
                      val r2 =
                        if d = 1 then d0 * d0
                        else if d = 2 then
                          let val d1 = RealVector.sub (sy, yOff + 1) - RealVector.sub (sx, xOff + 1)
                          in d0 * d0 + d1 * d1 end
                        else
                          let
                            val d1 = RealVector.sub (sy, yOff + 1) - RealVector.sub (sx, xOff + 1)
                            val d2 = RealVector.sub (sy, yOff + 2) - RealVector.sub (sx, xOff + 2)
                          in d0 * d0 + d1 * d1 + d2 * d2 end
                    in
                      lpS (si + 1, if r2 > 745.0 then acc else acc + RealVector.sub (wtsV, i) * Math.exp (~r2))
                    end
              in
                RealArray.update (out, j, RealArray.sub (out, j) + lpS (0, 0.0));
                lpT (ti + 1)
              end
        in lpT 0 end

      fun evalHermiteDirectly (bKey : int * int * int, mom : RealVector.vector, tgtPts : int vector) : unit =
        let
          val (sbx, sby, sbz) = boxCenter bKey
          val nt = Vector.length tgtPts
          fun lpT ti =
            if ti >= nt then ()
            else
              let
                val j = Vector.sub (tgtPts, ti)
                val yOff = j * d
                val () = evalHermiteFuncs (RealVector.sub (sy, yOff) - sbx, p - 1, hxArr)
                val v =
                  if d = 1 then
                    let fun lp (a, acc) = if a >= p then acc else lp (a + 1, acc + RealVector.sub (mom, a) * RealArray.sub (hxArr, a))
                    in lp (0, 0.0) end
                  else if d = 2 then
                    let
                      val () = evalHermiteFuncs (RealVector.sub (sy, yOff + 1) - sby, p - 1, hyArr)
                      fun lpA (a, acc) =
                        if a >= p then acc
                        else
                          let
                            val base = a * p
                            fun lpB (b, s) = if b >= p then s else lpB (b + 1, s + RealVector.sub (mom, base + b) * RealArray.sub (hyArr, b))
                          in lpA (a + 1, acc + RealArray.sub (hxArr, a) * lpB (0, 0.0)) end
                    in lpA (0, 0.0) end
                  else
                    let
                      val () = evalHermiteFuncs (RealVector.sub (sy, yOff + 1) - sby, p - 1, hyArr)
                      val () = evalHermiteFuncs (RealVector.sub (sy, yOff + 2) - sbz, p - 1, hzArr)
                      fun lpA (a, accA) =
                        if a >= p then accA
                        else
                          let
                            fun lpB (b, accB) =
                              if b >= p then accB
                              else
                                let
                                  val base = (a * p + b) * p
                                  fun lpC (c, s) = if c >= p then s else lpC (c + 1, s + RealVector.sub (mom, base + c) * RealArray.sub (hzArr, c))
                                in lpB (b + 1, accB + RealArray.sub (hyArr, b) * lpC (0, 0.0)) end
                          in lpA (a + 1, accA + RealArray.sub (hxArr, a) * lpB (0, 0.0)) end
                    in lpA (0, 0.0) end
              in
                RealArray.update (out, j, RealArray.sub (out, j) + v);
                lpT (ti + 1)
              end
        in lpT 0 end

      (* Factored 1-D Hermite-to-Taylor translation into localArr[0..p^d - 1] *)
      val localArr = RealArray.array (pD, 0.0)
      val tmp1 = RealArray.array (pD, 0.0)
      val tmp2 = RealArray.array (pD, 0.0)

      fun translateH2L (bKey : int * int * int, cKey : int * int * int, mom : RealVector.vector) : unit =
        let
          val (sbx, sby, sbz) = boxCenter bKey
          val (tcx, tcy, tcz) = boxCenter cKey
          val () = evalHermiteFuncs (tcx - sbx, 2 * p - 2, hxArr)
        in
          if d = 1 then
            let
              fun lpB beta =
                if beta >= p then ()
                else
                  let
                    val wB = RealVector.sub (altInvFact, beta)
                    fun lpA (alpha, acc) =
                      if alpha >= p then acc
                      else lpA (alpha + 1, acc + RealVector.sub (mom, alpha) * RealArray.sub (hxArr, alpha + beta))
                  in
                    RealArray.update (localArr, beta, RealArray.sub (localArr, beta) + wB * lpA (0, 0.0));
                    lpB (beta + 1)
                  end
            in lpB 0 end
          else if d = 2 then
            let
              val () = evalHermiteFuncs (tcy - sby, 2 * p - 2, hyArr)
              (* Contract axis 1 (y): tmp1[a, b2] = altInvFact[b2] * sum_{b1} mom[a, b1] * hy[b1 + b2] *)
              fun lpA a =
                if a >= p then ()
                else
                  let
                    val base = a * p
                    fun lpB2 b2 =
                      if b2 >= p then ()
                      else
                        let
                          val w2 = RealVector.sub (altInvFact, b2)
                          fun lpB1 (b1, acc) =
                            if b1 >= p then acc
                            else lpB1 (b1 + 1, acc + RealVector.sub (mom, base + b1) * RealArray.sub (hyArr, b1 + b2))
                        in
                          RealArray.update (tmp1, base + b2, w2 * lpB1 (0, 0.0));
                          lpB2 (b2 + 1)
                        end
                  in lpB2 0; lpA (a + 1) end
              val () = lpA 0
              (* Contract axis 0 (x): localArr[a2, b2] += altInvFact[a2] * sum_{a1} tmp1[a1, b2] * hx[a1 + a2] *)
              fun lpA2 a2 =
                if a2 >= p then ()
                else
                  let
                    val w1 = RealVector.sub (altInvFact, a2)
                    val base2 = a2 * p
                    fun lpB2 b2 =
                      if b2 >= p then ()
                      else
                        let
                          fun lpA1 (a1, acc) =
                            if a1 >= p then acc
                            else lpA1 (a1 + 1, acc + RealArray.sub (tmp1, a1 * p + b2) * RealArray.sub (hxArr, a1 + a2))
                        in
                          RealArray.update (localArr, base2 + b2,
                            RealArray.sub (localArr, base2 + b2) + w1 * lpA1 (0, 0.0));
                          lpB2 (b2 + 1)
                        end
                  in lpB2 0; lpA2 (a2 + 1) end
            in lpA2 0 end
          else
            let
              val () = evalHermiteFuncs (tcy - sby, 2 * p - 2, hyArr)
              val () = evalHermiteFuncs (tcz - sbz, 2 * p - 2, hzArr)
              (* Contract axis 2 (z): tmp1[a, b, c2] *)
              fun lpAB (a, b) =
                if a >= p then ()
                else if b >= p then lpAB (a + 1, 0)
                else
                  let
                    val base = (a * p + b) * p
                    fun lpC2 c2 =
                      if c2 >= p then ()
                      else
                        let
                          val wc = RealVector.sub (altInvFact, c2)
                          fun lpC1 (c1, acc) =
                            if c1 >= p then acc
                            else lpC1 (c1 + 1, acc + RealVector.sub (mom, base + c1) * RealArray.sub (hzArr, c1 + c2))
                        in
                          RealArray.update (tmp1, base + c2, wc * lpC1 (0, 0.0));
                          lpC2 (c2 + 1)
                        end
                  in lpC2 0; lpAB (a, b + 1) end
              val () = lpAB (0, 0)
              (* Contract axis 1 (y): tmp2[a, b2, c2] *)
              fun lpAC (a, c2) =
                if a >= p then ()
                else if c2 >= p then lpAC (a + 1, 0)
                else
                  let
                    fun lpB2 b2 =
                      if b2 >= p then ()
                      else
                        let
                          val wb = RealVector.sub (altInvFact, b2)
                          fun lpB1 (b1, acc) =
                            if b1 >= p then acc
                            else lpB1 (b1 + 1, acc + RealArray.sub (tmp1, (a * p + b1) * p + c2) * RealArray.sub (hyArr, b1 + b2))
                        in
                          RealArray.update (tmp2, (a * p + b2) * p + c2, wb * lpB1 (0, 0.0));
                          lpB2 (b2 + 1)
                        end
                  in lpB2 0; lpAC (a, c2 + 1) end
              val () = lpAC (0, 0)
              (* Contract axis 0 (x): localArr[a2, b2, c2] += ... *)
              fun lpBC (b2, c2) =
                if b2 >= p then ()
                else if c2 >= p then lpBC (b2 + 1, 0)
                else
                  let
                    fun lpA2 a2 =
                      if a2 >= p then ()
                      else
                        let
                          val wa = RealVector.sub (altInvFact, a2)
                          fun lpA1 (a1, acc) =
                            if a1 >= p then acc
                            else lpA1 (a1 + 1, acc + RealArray.sub (tmp2, (a1 * p + b2) * p + c2) * RealArray.sub (hxArr, a1 + a2))
                          val dstIdx = (a2 * p + b2) * p + c2
                        in
                          RealArray.update (localArr, dstIdx,
                            RealArray.sub (localArr, dstIdx) + wa * lpA1 (0, 0.0));
                          lpA2 (a2 + 1)
                        end
                  in lpA2 0; lpBC (b2, c2 + 1) end
            in lpBC (0, 0) end
        end

      fun evalLocalTaylor (cKey : int * int * int, tgtPts : int vector) : unit =
        let
          val (tcx, tcy, tcz) = boxCenter cKey
          val nt = Vector.length tgtPts
          fun fillP (delta, arr) =
            let
              val () = RealArray.update (arr, 0, 1.0)
              fun lp k = if k >= p then () else (RealArray.update (arr, k, RealArray.sub (arr, k - 1) * delta); lp (k + 1))
            in lp 1 end
          fun lpT ti =
            if ti >= nt then ()
            else
              let
                val j = Vector.sub (tgtPts, ti)
                val yOff = j * d
                val () = fillP (RealVector.sub (sy, yOff) - tcx, tPowX)
                val v =
                  if d = 1 then
                    let fun lp (a, acc) = if a >= p then acc else lp (a + 1, acc + RealArray.sub (localArr, a) * RealArray.sub (tPowX, a))
                    in lp (0, 0.0) end
                  else if d = 2 then
                    let
                      val () = fillP (RealVector.sub (sy, yOff + 1) - tcy, tPowY)
                      fun lpA (a, acc) =
                        if a >= p then acc
                        else
                          let
                            val base = a * p
                            fun lpB (b, s) = if b >= p then s else lpB (b + 1, s + RealArray.sub (localArr, base + b) * RealArray.sub (tPowY, b))
                          in lpA (a + 1, acc + RealArray.sub (tPowX, a) * lpB (0, 0.0)) end
                    in lpA (0, 0.0) end
                  else
                    let
                      val () = fillP (RealVector.sub (sy, yOff + 1) - tcy, tPowY)
                      val () = fillP (RealVector.sub (sy, yOff + 2) - tcz, tPowZ)
                      fun lpA (a, accA) =
                        if a >= p then accA
                        else
                          let
                            fun lpB (b, accB) =
                              if b >= p then accB
                              else
                                let
                                  val base = (a * p + b) * p
                                  fun lpC (c, s) = if c >= p then s else lpC (c + 1, s + RealArray.sub (localArr, base + c) * RealArray.sub (tPowZ, c))
                                in lpB (b + 1, accB + RealArray.sub (tPowY, b) * lpC (0, 0.0)) end
                          in lpA (a + 1, accA + RealArray.sub (tPowX, a) * lpB (0, 0.0)) end
                    in lpA (0, 0.0) end
              in
                RealArray.update (out, j, RealArray.sub (out, j) + v);
                lpT (ti + 1)
              end
        in lpT 0 end

      fun processTargetBox cIdx =
        if cIdx >= nTgtBoxes then ()
        else
          let
            val (cKey, tgtPts) = Vector.sub (tgtBoxes, cIdx)
            val useTaylor = Vector.length tgtPts >= taylorThresh
            val hadTaylor = ref false
            val () =
              if useTaylor then
                let fun clr i = if i >= pD then () else (RealArray.update (localArr, i, 0.0); clr (i + 1))
                in clr 0 end
              else ()
            val () = forNearbySrcBoxes (cKey, fn bIdx =>
              let val (bKey, srcPts) = Vector.sub (srcBoxes, bIdx)
              in
                case Vector.sub (srcMoments, bIdx) of
                  NONE => evalDirectBoxPair (srcPts, tgtPts)
                | SOME mom =>
                    if useTaylor then (hadTaylor := true; translateH2L (bKey, cKey, mom))
                    else evalHermiteDirectly (bKey, mom, tgtPts)
              end)
            val () = if !hadTaylor then evalLocalTaylor (cKey, tgtPts) else ()
          in
            processTargetBox (cIdx + 1)
          end
      val () = processTargetBox 0
    in
      T.fromRealVector ([m], RealArray.vector out)
    end

  (* ---- Yang-Duraiswami-Gumerov Improved FGT (arbitrary d >= 1) ---- *)

  (* Exact binomial C(p - 1 + d, d) clamped to a safe cap to prevent overflow. *)
  fun monomialCountCapped (d : int, p : int, cap : int) : int =
    if p <= 0 then 0
    else
      let
        val n = p - 1 + d
        val k = Int.min (d, p - 1)
        fun lp (i, acc) =
          if i > k then acc
          else
            let val next = (acc * (n - k + i)) div i
            in if next > cap then cap + 1 else lp (i + 1, next) end
      in lp (1, 1) end

  (* Exact Yang-Duraiswami-Gumerov truncation order p for cluster radius rx and cutoff rCut. *)
  fun chooseIfgtOrder (rx : real, rCut : real, eps : real, maxOrdOpt : int option) : int =
    if rx <= 1.0e~15 then 1
    else
      let
        val target = Real.max (1.0e~16, 0.25 * eps)
        val cap = case maxOrdOpt of SOME mo => Int.min (mo, 40) | NONE => 28
        fun boundAt p =
          let
            val pf = Real.fromInt p
            val bStar = Real.min (rx + rCut, 0.5 * (rx + Math.sqrt (rx * rx + 2.0 * pf)))
            val u = 2.0 * rx * bStar
            (* Compute u^p / p! * exp(-(bStar - rx)^2) in log space to avoid overflow *)
            fun logFact (k, acc) = if k > p then acc else logFact (k + 1, acc + Math.ln (Real.fromInt k))
            val logVal = pf * Math.ln u - logFact (2, 0.0) - (bStar - rx) * (bStar - rx)
          in
            if logVal < ~745.0 then 0.0
            else if logVal > 700.0 then 1.0e300
            else Math.exp logVal
          end
        fun search p =
          if p >= cap then cap
          else if boundAt p <= target then p
          else search (p + 1)
      in
        search 1
      end

  fun evalImprovedFgt (ctx : string, opts : options, n : int, m : int, d : int,
                       srcV : RealVector.vector, wtsV : RealVector.vector,
                       tgtV : RealVector.vector) : T.f64 =
    let
      val h = #h opts
      val invH = 1.0 / h
      val eps = #eps opts
      val lim = #limits opts
      val rCutSq = Real.max (4.0, Math.ln (4.0 / Real.min (0.5, eps)))
      val rCut = Math.sqrt rCutSq
      val sx = RealVector.tabulate (n * d, fn i => RealVector.sub (srcV, i) * invH)
      val sy = RealVector.tabulate (m * d, fn i => RealVector.sub (tgtV, i) * invH)

      (* Gonzalez farthest-point k-center clustering *)
      val rTarget = if d <= 3 then 0.35 else if d <= 6 then 0.25 else 0.20
      val kMax =
        case #maxClusters opts of
          SOME kc => Int.min (kc, n)
        | NONE => Int.min (n, Int.max (16, Int.min (256, Int.max (1, n div 4))))
      val centers = Array.array (kMax, 0)
      val clusterOf = Array.array (n, 0)
      val minDistSq = RealArray.array (n, Real.posInf)
      fun sqDistPts (uV : RealVector.vector, i : int, vV : RealVector.vector, j : int) : real =
        let
          val uOff = i * d
          val vOff = j * d
          fun lp (k, acc) =
            if k >= d then acc
            else
              let val df = RealVector.sub (uV, uOff + k) - RealVector.sub (vV, vOff + k)
              in lp (k + 1, acc + df * df) end
        in lp (0, 0.0) end
      fun updateCluster (cIdx : int, cPt : int) : int * real =
        let
          fun lp (i, farI, farD) =
            if i >= n then (farI, farD)
            else
              let
                val d2 = sqDistPts (sx, i, sx, cPt)
                val cur = RealArray.sub (minDistSq, i)
                val best =
                  if d2 < cur then (RealArray.update (minDistSq, i, d2); Array.update (clusterOf, i, cIdx); d2)
                  else cur
              in
                if best > farD then lp (i + 1, i, best)
                else lp (i + 1, farI, farD)
              end
        in lp (0, 0, ~1.0) end
      val () = Array.update (centers, 0, 0)
      val (far0, farD0) = updateCluster (0, 0)
      fun grow (k, farIdx, farD2) =
        if k >= kMax orelse farD2 <= rTarget * rTarget then k
        else
          let
            val () = Array.update (centers, k, farIdx)
            val (nextFar, nextD2) = updateCluster (k, farIdx)
          in
            grow (k + 1, nextFar, nextD2)
          end
      val numClusters = grow (1, far0, farD0)

      (* Collect members and exact cluster radii *)
      val memLists = Array.array (numClusters, [] : int list)
      val clRadiiSq = RealArray.array (numClusters, 0.0)
      fun collect i =
        if i >= n then ()
        else
          let
            val c = Array.sub (clusterOf, i)
            val d2 = RealArray.sub (minDistSq, i)
          in
            Array.update (memLists, c, i :: Array.sub (memLists, c));
            if d2 > RealArray.sub (clRadiiSq, c) then RealArray.update (clRadiiSq, c, d2) else ();
            collect (i + 1)
          end
      val () = collect 0

      (* Monomial cap per cluster keeps memory well within limits *)
      val monCap =
        let
          val byBytes = IntInf.toInt (IntInf.min (IntInf.fromInt 4096,
            IntInf.div (#maxPlanBytes lim, IntInf.fromInt (8 * Int.max (1, numClusters)))))
        in Int.max (1, Int.min (4096, byBytes)) end
      val out = RealArray.array (m, 0.0)
      val dxBuf = RealArray.array (d, 0.0)
      val dyBuf = RealArray.array (d, 0.0)

      (* Process each cluster independently *)
      fun procCluster c =
        if c >= numClusters then ()
        else
          let
            val members = Vector.fromList (List.rev (Array.sub (memLists, c)))
            val nMem = Vector.length members
            val cPt = Array.sub (centers, c)
            val rx = Math.sqrt (RealArray.sub (clRadiiSq, c))
            val p = chooseIfgtOrder (rx, rCut, eps, #maxOrder opts)
            val nMon = monomialCountCapped (d, p, monCap)
            val cutY = rx + rCut
            val cutYSq = cutY * cutY
            val useTaylor = nMon <= monCap andalso nMem > nMon
          in
            if not useTaylor then
              (* Spatial-pruned direct evaluation for small or high-degree clusters *)
              let
                fun lpT j =
                  if j >= m then ()
                  else
                    let val dc2 = sqDistPts (sy, j, sx, cPt)
                    in
                      if dc2 <= cutYSq then
                        let
                          fun lpS (si, acc) =
                            if si >= nMem then acc
                            else
                              let
                                val i = Vector.sub (members, si)
                                val r2 = sqDistPts (sy, j, sx, i)
                              in
                                lpS (si + 1, if r2 > 745.0 then acc else acc + RealVector.sub (wtsV, i) * Math.exp (~r2))
                              end
                        in
                          RealArray.update (out, j, RealArray.sub (out, j) + lpS (0, 0.0))
                        end
                      else ();
                      lpT (j + 1)
                    end
              in lpT 0 end
            else
              (* Multivariate Taylor expansion of degree < p around center cPt:
                 C_alpha = (2^|alpha| / alpha!) * sum_{i in S_c} q_i * exp(-||dx_i||^2) * dx_i^alpha *)
              let
                val coeffArr = RealArray.array (nMon, 0.0)
                val cOff = cPt * d
                (* Accumulate source moments recursively in canonical multi-index order *)
                fun accumSource (qScaled : real) : unit =
                  let
                    val cursor = ref 0
                    fun recDim (dim : int, remDeg : int, prod : real) : unit =
                      if dim = d - 1 then
                        let
                          val dx = RealArray.sub (dxBuf, dim)
                          fun lp (a, term) =
                            if a > remDeg then ()
                            else
                              let val idx = !cursor
                              in
                                cursor := idx + 1;
                                RealArray.update (coeffArr, idx, RealArray.sub (coeffArr, idx) + term);
                                lp (a + 1, term * (2.0 * dx) / Real.fromInt (a + 1))
                              end
                        in lp (0, prod) end
                      else
                        let
                          val dx = RealArray.sub (dxBuf, dim)
                          fun lp (a, term) =
                            if a > remDeg then ()
                            else (
                              recDim (dim + 1, remDeg - a, term);
                              lp (a + 1, term * (2.0 * dx) / Real.fromInt (a + 1))
                            )
                        in lp (0, prod) end
                  in
                    recDim (0, p - 1, qScaled)
                  end
                fun loadSources si =
                  if si >= nMem then ()
                  else
                    let
                      val i = Vector.sub (members, si)
                      val xOff = i * d
                      fun fillDx (k, r2) =
                        if k >= d then r2
                        else
                          let val df = RealVector.sub (sx, xOff + k) - RealVector.sub (sx, cOff + k)
                          in RealArray.update (dxBuf, k, df); fillDx (k + 1, r2 + df * df) end
                      val dx2 = fillDx (0, 0.0)
                      val qScaled = RealVector.sub (wtsV, i) * Math.exp (~dx2)
                    in
                      accumSource qScaled;
                      loadSources (si + 1)
                    end
                val () = loadSources 0
                val coeffVec = RealArray.vector coeffArr
                (* Evaluate multivariate polynomial sum_{alpha} C_alpha * dy^alpha *)
                fun evalPoly () : real =
                  let
                    val cursor = ref 0
                    val sumAcc = ref 0.0
                    fun recDim (dim : int, remDeg : int, prod : real) : unit =
                      if dim = d - 1 then
                        let
                          val dy = RealArray.sub (dyBuf, dim)
                          fun lp (a, term) =
                            if a > remDeg then ()
                            else
                              let val idx = !cursor
                              in
                                cursor := idx + 1;
                                sumAcc := !sumAcc + RealVector.sub (coeffVec, idx) * term;
                                lp (a + 1, term * dy)
                              end
                        in lp (0, prod) end
                      else
                        let
                          val dy = RealArray.sub (dyBuf, dim)
                          fun lp (a, term) =
                            if a > remDeg then ()
                            else (
                              recDim (dim + 1, remDeg - a, term);
                              lp (a + 1, term * dy)
                            )
                        in lp (0, prod) end
                  in
                    recDim (0, p - 1, 1.0);
                    !sumAcc
                  end
                fun evalTargets j =
                  if j >= m then ()
                  else
                    let
                      val yOff = j * d
                      fun fillDy (k, r2) =
                        if k >= d then r2
                        else
                          let val df = RealVector.sub (sy, yOff + k) - RealVector.sub (sx, cOff + k)
                          in RealArray.update (dyBuf, k, df); fillDy (k + 1, r2 + df * df) end
                      val dy2 = fillDy (0, 0.0)
                    in
                      if dy2 <= cutYSq andalso dy2 <= 745.0 then
                        let val contrib = Math.exp (~dy2) * evalPoly ()
                        in RealArray.update (out, j, RealArray.sub (out, j) + contrib) end
                      else ();
                      evalTargets (j + 1)
                    end
              in
                evalTargets 0
              end;
            procCluster (c + 1)
          end
      val () = procCluster 0
    in
      T.fromRealVector ([m], RealArray.vector out)
    end

  (* ---- Public Entry Points ---- *)

  fun evaluate (opts : options) {sources : T.f64, weights : T.f64, targets : T.f64} : T.f64 =
    let
      val ctx = "Fgt.evaluate"
      val () = validateParams (ctx, opts)
      val (n, m, d, srcV, wtsV, tgtV) = parsePoints (ctx, sources, weights, targets)
      val () = checkLimits (ctx, #limits opts, n, m, d)
    in
      if m = 0 then T.zeros D.f64 [0]
      else if n = 0 then T.zeros D.f64 [m]
      else
        case #method opts of
          Direct => evalDirectCore (n, m, d, #h opts, srcV, wtsV, tgtV)
        | BoxHermite =>
            if d > 3 then
              E.fail (E.InvalidArgument, ctx,
                "BoxHermite supports dimensions d in {1, 2, 3}; use ImprovedFgt or Auto for d = " ^ Int.toString d)
            else evalBoxHermite (ctx, opts, n, m, d, srcV, wtsV, tgtV)
        | ImprovedFgt =>
            evalImprovedFgt (ctx, opts, n, m, d, srcV, wtsV, tgtV)
        | Auto =>
            if IntInf.<= (IntInf.* (IntInf.fromInt n, IntInf.fromInt m), IntInf.fromInt 2000) then
              evalDirectCore (n, m, d, #h opts, srcV, wtsV, tgtV)
            else if d <= 3 then
              evalBoxHermite (ctx, opts, n, m, d, srcV, wtsV, tgtV)
            else
              evalImprovedFgt (ctx, opts, n, m, d, srcV, wtsV, tgtV)
    end

  fun evaluateSelf (opts : options) {points : T.f64, weights : T.f64} : T.f64 =
    evaluate opts {sources = points, weights = weights, targets = points}

  fun evaluate1d (opts : options) {sources : T.f64, weights : T.f64, targets : T.f64} : T.f64 =
    let
      val ctx = "Fgt.evaluate1d"
      val () =
        if T.rank sources <> 1 orelse T.rank targets <> 1 then
          E.fail (E.InvalidShape, ctx, "evaluate1d requires 1-D sources and targets tensors")
        else ()
    in
      evaluate opts {sources = sources, weights = weights, targets = targets}
    end
end
