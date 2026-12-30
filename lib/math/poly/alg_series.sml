(* Exact algebraic formal power series in `K[[x_1, ..., x_n]]_alg` using the
   Alonso-Castro-Jimenez / Duval representation: square-free implicit defining
   polynomial `F(x_1, ..., x_n, y) = 0` + root-separating Hensel-liftable
   truncation.

   Implements: ALG_SERIES_CTX *)

structure AlgSeries :> ALG_SERIES_CTX =
struct
  type 'a aser = {
    spec : MPoly.ring_spec,
    extSpec : MPoly.ring_spec,
    poly : 'a MPoly.mpoly,
    approx : 'a MPoly.mpoly,
    prec : int,
    derivOrd : int
  }

  fun monoDeg (m : MPoly.mono) : int =
    Vector.foldl (fn (e, s) => e + s) 0 m

  fun equalSpec (s1 : MPoly.ring_spec, s2 : MPoly.ring_spec) : bool =
    let
      val v1 = #vars s1
      val v2 = #vars s2
      val n = Vector.length v1
      fun go i = i >= n orelse (Vector.sub (v1, i) = Vector.sub (v2, i) andalso go (i + 1))
    in
      n = Vector.length v2 andalso go 0
    end

  fun requireSameSpec (oper : string, s1 : MPoly.ring_spec, s2 : MPoly.ring_spec) : unit =
    if equalSpec (s1, s2) then ()
    else MathError.raiseError (MathError.RingMismatch, "AlgSeries." ^ oper,
      "algebraic series have different variable specs")

  fun makeExtSpec (sp : MPoly.ring_spec) : MPoly.ring_spec =
    let
      val vs = #vars sp
      val n = Vector.length vs
      fun freshName cand =
        if Vector.exists (fn v => v = cand) vs then freshName (cand ^ "_") else cand
      val yName = freshName "_y"
    in
      {vars = Vector.tabulate (n + 1, fn i => if i < n then Vector.sub (vs, i) else yName)}
    end

  fun makeExt2Spec (sp : MPoly.ring_spec) : MPoly.ring_spec =
    let
      val vs = #vars sp
      val n = Vector.length vs
      fun freshName cand =
        if Vector.exists (fn v => v = cand) vs then freshName (cand ^ "_") else cand
      val yName = freshName "_y"
      val wName = freshName "_w"
    in
      {vars = Vector.tabulate (n + 2, fn i =>
        if i < n then Vector.sub (vs, i)
        else if i = n then yName
        else wName)}
    end

  fun truncMPoly (r : 'a RingCtx.ring_ctx) (p : 'a MPoly.mpoly, maxD : int) : 'a MPoly.mpoly =
    MPoly.fromTerms r (MPoly.spec p,
      List.filter (fn (_, m) => monoDeg m <= maxD) (MPoly.toTerms p))

  fun truncMulMPoly (r : 'a RingCtx.ring_ctx) (a : 'a MPoly.mpoly, b : 'a MPoly.mpoly, maxD : int)
        : 'a MPoly.mpoly =
    let
      val sp = MPoly.spec a
      val n = Vector.length (#vars sp)
      val ta = MPoly.toTerms a
      val tb = MPoly.toTerms b
      val raw =
        List.foldl (fn ((ca, ma), acc1) =>
          let val da = monoDeg ma in
            if da > maxD then acc1
            else
              List.foldl (fn ((cb, mb), acc2) =>
                if da + monoDeg mb > maxD then acc2
                else
                  let val c = #mul r (ca, cb) in
                    if #isZero r c then acc2
                    else
                      let val m = Vector.tabulate (n, fn i => Vector.sub (ma, i) + Vector.sub (mb, i)) in
                        (c, m) :: acc2
                      end
                  end) acc1 tb
          end) [] ta
    in
      MPoly.fromTerms r (sp, raw)
    end

  fun constTerm (r : 'a RingCtx.ring_ctx) (p : 'a MPoly.mpoly) : 'a =
    let
      fun find [] = #zero r
        | find ((c, m) :: rest) = if monoDeg m = 0 then c else find rest
    in
      find (MPoly.toTerms p)
    end

  fun orderOfMPoly (p : 'a MPoly.mpoly) : int option =
    case MPoly.toTerms p of
      [] => NONE
    | (_, m0) :: rest =>
        SOME (List.foldl (fn ((_, m), mn) => Int.min (mn, monoDeg m)) (monoDeg m0) rest)

  fun homPart (r : 'a RingCtx.ring_ctx) (p : 'a MPoly.mpoly, deg : int) : 'a MPoly.mpoly =
    MPoly.fromTerms r (MPoly.spec p,
      List.filter (fn (_, m) => monoDeg m = deg) (MPoly.toTerms p))

  (* Evaluate F(x_0, ..., x_{n-1}, y) at y = s(x) truncated to total degree <= maxD *)
  fun evalYTrunc (r : 'a RingCtx.ring_ctx)
        (sp : MPoly.ring_spec, fPoly : 'a MPoly.mpoly, sApprox : 'a MPoly.mpoly, maxD : int)
        : 'a MPoly.mpoly =
    let
      val n = Vector.length (#vars sp)
      val dy = MPoly.degreeIn (fPoly, n)
    in
      if dy < 0 then MPoly.zero sp
      else
        let
          (* Collect coefficient of y^k in sp *)
          val buckets = Array.array (dy + 1, [])
          val () =
            List.app (fn (c, m) =>
              let
                val k = Vector.sub (m, n)
                val mx = Vector.tabulate (n, fn i => Vector.sub (m, i))
              in
                if monoDeg mx <= maxD then
                  Array.update (buckets, k, (c, mx) :: Array.sub (buckets, k))
                else ()
              end) (MPoly.toTerms fPoly)
          val coeffsX =
            Vector.tabulate (dy + 1, fn k => MPoly.fromTerms r (sp, Array.sub (buckets, k)))
          val sT = truncMPoly r (sApprox, maxD)
          (* Horner evaluation in y truncated to maxD *)
          fun horner (k, acc) =
            if k < 0 then acc
            else
              let
                val prod = truncMulMPoly r (acc, sT, maxD)
                val sum = MPoly.add r (Vector.sub (coeffsX, k), prod)
              in
                horner (k - 1, sum)
              end
        in
          horner (dy - 1, Vector.sub (coeffsX, dy))
        end
    end

  (* Newton inverse of unit polynomial u(x) mod m^{maxD+1} *)
  fun invertUnitTrunc (fctx : 'a RingCtx.field_ctx) (u : 'a MPoly.mpoly, maxD : int) : 'a MPoly.mpoly =
    let
      val r = #ring fctx
      val sp = MPoly.spec u
      val c0 = constTerm r u
      val twoP = MPoly.const r (sp, #fromInt r (IntInf.fromInt 2))
      fun newton (g, curD) =
        if curD >= maxD then truncMPoly r (g, maxD)
        else
          let
            val nextD = Int.min (maxD, 2 * curD + 1)
            val uCur = truncMPoly r (u, nextD)
            val gu = truncMulMPoly r (g, uCur, nextD)
            val gNext = truncMulMPoly r (g, MPoly.sub r (twoP, gu), nextD)
          in
            newton (gNext, nextD)
          end
    in
      newton (MPoly.const r (sp, #inv fctx c0), 0)
    end

  (* Strip x-content and take square-free part in y of F(x, y) *)
  fun makeSquareFreeY (fctx : 'a RingCtx.field_ctx) (f0 : 'a MPoly.mpoly, yIdx : int) : 'a MPoly.mpoly =
    let
      val r = #ring fctx
      val spExt = MPoly.spec f0
      val dy = MPoly.degreeIn (f0, yIdx)
    in
      if dy <= 0 then
        MathError.raiseError (MathError.Domain, "AlgSeries",
          "defining polynomial must have positive degree in y")
      else
        let
          (* Extract x-content by splitting in y *)
          val n = Vector.length (#vars spExt)
          val buckets = Array.array (dy + 1, [])
          val () =
            List.app (fn (c, m) =>
              let
                val k = Vector.sub (m, yIdx)
                val m0 = Vector.tabulate (n, fn i => if i = yIdx then 0 else Vector.sub (m, i))
              in
                Array.update (buckets, k, (c, m0) :: Array.sub (buckets, k))
              end) (MPoly.toTerms f0)
          val xCont =
            let
              fun go (k, g) =
                if k > dy then g
                else
                  let val pk = MPoly.fromTerms r (spExt, Array.sub (buckets, k)) in
                    go (k + 1, MPoly.gcdField fctx (g, pk))
                  end
            in
              go (0, MPoly.zero spExt)
            end
          val primF = Option.valOf (MPoly.exactDivField fctx (f0, xCont))
          val df = MPoly.deriv r (primF, yIdx)
        in
          if MPoly.isZero df then primF
          else
            let
              val g = MPoly.gcdField fctx (primF, df)
              val sqf = Option.valOf (MPoly.exactDivField fctx (primF, g))
            in
              case MPoly.toTerms sqf of
                [] => sqf
              | (lc, _) :: _ => MPoly.scale r (#inv fctx lc, sqf)
            end
        end
    end

  (* Rewrite F(x_0, ..., x_{n-1}, y) into extSpec *)
  fun adoptExtSpec (r : 'a RingCtx.ring_ctx) (extSpec : MPoly.ring_spec, f : 'a MPoly.mpoly)
        : 'a MPoly.mpoly =
    let
      val nExt = Vector.length (#vars extSpec)
      val nF = Vector.length (#vars (MPoly.spec f))
    in
      if nF <> nExt then
        MathError.raiseError (MathError.DimensionMismatch, "AlgSeries",
          "defining polynomial must have numVars(spec) + 1 variables")
      else
        MPoly.fromTerms r (extSpec, MPoly.toTerms f)
    end

  (* ---- Hensel lifting core ---- *)

  fun liftApprox (fctx : 'a RingCtx.field_ctx) (s : 'a aser, targetDeg : int) : 'a aser =
    if targetDeg <= #prec s then s
    else
      let
        val r = #ring fctx
        val sp = #spec s
        val n = Vector.length (#vars sp)
        val fPoly = #poly s
        val dfPoly = MPoly.deriv r (fPoly, n)
        val e = #derivOrd s
      in
        if e = 0 then
          (* Quadratic Newton-Hensel lifting for regular branches *)
          let
            fun newton (cur, curP) =
              if curP >= targetDeg then
                {spec = sp, extSpec = #extSpec s, poly = fPoly,
                 approx = truncMPoly r (cur, targetDeg), prec = targetDeg, derivOrd = 0}
              else
                let
                  val nextP = Int.min (targetDeg, 2 * curP + 1)
                  val res = evalYTrunc r (sp, fPoly, cur, nextP)
                in
                  if MPoly.isZero res then
                    newton (cur, nextP)
                  else
                    let
                      val dVal = evalYTrunc r (sp, dfPoly, cur, nextP - curP - 1)
                      val dInv = invertUnitTrunc fctx (dVal, nextP - curP - 1)
                      val step = truncMulMPoly r (res, dInv, nextP)
                      val cur' = truncMPoly r (MPoly.sub r (cur, step), nextP)
                    in
                      newton (cur', nextP)
                    end
                end
          in
            newton (#approx s, #prec s)
          end
        else
          (* Generalized singular unramified Hensel lifting: D_e(x) * h_{k+1} = -homPart(F(x, s_k), k + 1 + e) *)
          let
            val dEval = evalYTrunc r (sp, dfPoly, #approx s, e)
            val dLead = homPart r (dEval, e)
            fun stepLift (cur, k) =
              if k >= targetDeg then
                {spec = sp, extSpec = #extSpec s, poly = fPoly,
                 approx = truncMPoly r (cur, targetDeg), prec = targetDeg, derivOrd = e}
              else
                let
                  val targetHomDeg = k + 1 + e
                  val res = evalYTrunc r (sp, fPoly, cur, targetHomDeg)
                  val rhs = MPoly.neg r (homPart r (res, targetHomDeg))
                in
                  if MPoly.isZero rhs then
                    stepLift (cur, k + 1)
                  else
                    case MPoly.exactDivField fctx (rhs, dLead) of
                      SOME hk => stepLift (MPoly.add r (cur, hk), k + 1)
                    | NONE =>
                        MathError.raiseError (MathError.Singular, "AlgSeries.expand",
                          "singular branch requires Puiseux ramification and does not lift in K[[x]]")
                end
          in
            stepLift (#approx s, #prec s)
          end
      end

  (* ---- Public constructors and inspection ---- *)

  fun fromPoly (fctx : 'a RingCtx.field_ctx) (p : 'a MPoly.mpoly) : 'a aser =
    let
      val r = #ring fctx
      val sp = MPoly.spec p
      val n = Vector.length (#vars sp)
      val extSp = makeExtSpec sp
      val yVar = MPoly.var r (extSp, n)
      val pLifted =
        MPoly.fromTerms r (extSp, List.map (fn (c, m) =>
          (c, Vector.tabulate (n + 1, fn i => if i < n then Vector.sub (m, i) else 0))) (MPoly.toTerms p))
      val fPoly = MPoly.sub r (yVar, pLifted)
      val d = Int.max (0, MPoly.totalDegree p)
    in
      {spec = sp, extSpec = extSp, poly = fPoly, approx = p, prec = d, derivOrd = 0}
    end

  fun zero (fctx : 'a RingCtx.field_ctx) (sp : MPoly.ring_spec) : 'a aser =
    fromPoly fctx (MPoly.zero sp)

  fun const (fctx : 'a RingCtx.field_ctx) (sp : MPoly.ring_spec, c : 'a) : 'a aser =
    fromPoly fctx (MPoly.const (#ring fctx) (sp, c))

  fun fromImplicitRegular (fctx : 'a RingCtx.field_ctx)
        {spec = sp : MPoly.ring_spec, poly : 'a MPoly.mpoly, constTerm = c0 : 'a} : 'a aser =
    let
      val r = #ring fctx
      val _ = MPoly.zero sp
      val n = Vector.length (#vars sp)
      val extSp = makeExtSpec sp
      val fRaw = adoptExtSpec r (extSp, poly)
      val fSqf = makeSquareFreeY fctx (fRaw, n)
      val s0 = MPoly.const r (sp, c0)
      val fAt0 = evalYTrunc r (sp, fSqf, s0, 0)
      val dfAt0 = evalYTrunc r (sp, MPoly.deriv r (fSqf, n), s0, 0)
    in
      if not (MPoly.isZero fAt0) then
        MathError.raiseError (MathError.Domain, "AlgSeries.fromImplicitRegular",
          "constTerm does not satisfy F(0, constTerm) = 0")
      else if MPoly.isZero dfAt0 then
        MathError.raiseError (MathError.Singular, "AlgSeries.fromImplicitRegular",
          "partial derivative dF/dy vanishes at (0, constTerm)")
      else
        {spec = sp, extSpec = extSp, poly = fSqf, approx = s0, prec = 0, derivOrd = 0}
    end

  fun fromImplicit (fctx : 'a RingCtx.field_ctx)
        {spec = sp : MPoly.ring_spec, poly : 'a MPoly.mpoly,
         initApprox : 'a MPoly.mpoly, initPrec : int} : 'a aser =
    let
      val r = #ring fctx
      val () = requireSameSpec ("fromImplicit", sp, MPoly.spec initApprox)
      val () =
        if initPrec < 0 then
          MathError.raiseError (MathError.Domain, "AlgSeries.fromImplicit", "initPrec must be >= 0")
        else ()
      val n = Vector.length (#vars sp)
      val extSp = makeExtSpec sp
      val fRaw = adoptExtSpec r (extSp, poly)
      val fSqf = makeSquareFreeY fctx (fRaw, n)
      val approxT = truncMPoly r (initApprox, initPrec)
      val fEval = evalYTrunc r (sp, fSqf, approxT, initPrec)
      val dfEval = evalYTrunc r (sp, MPoly.deriv r (fSqf, n), approxT, initPrec)
    in
      if not (MPoly.isZero fEval) then
        MathError.raiseError (MathError.Domain, "AlgSeries.fromImplicit",
          "initApprox does not satisfy F(x, approx) = 0 mod m^(initPrec+1)")
      else
        case orderOfMPoly dfEval of
          NONE =>
            MathError.raiseError (MathError.Precision, "AlgSeries.fromImplicit",
              "initPrec too small: dF/dy vanishes modulo m^(initPrec+1)")
        | SOME e =>
            if initPrec < 2 * e then
              MathError.raiseError (MathError.Precision, "AlgSeries.fromImplicit",
                "initPrec must be >= 2 * ord(dF/dy) to separate the branch")
            else
              (* Also verify F(x, approx) = 0 mod m^{2*e + 1} if e > 0 *)
              let
                val checkDeg = Int.max (initPrec, 2 * e)
                val fChk = evalYTrunc r (sp, fSqf, approxT, checkDeg)
              in
                if not (MPoly.isZero fChk) then
                  MathError.raiseError (MathError.Domain, "AlgSeries.fromImplicit",
                    "initApprox fails higher-order vanishing check for singular branch")
                else
                  {spec = sp, extSpec = extSp, poly = fSqf, approx = approxT, prec = initPrec, derivOrd = e}
              end
    end

  fun spec (s : 'a aser) : MPoly.ring_spec = #spec s
  fun definingPoly (s : 'a aser) : 'a MPoly.mpoly = #poly s
  fun currentApprox (s : 'a aser) : 'a MPoly.mpoly * int = (#approx s, #prec s)
  fun isRegular (s : 'a aser) : bool = #derivOrd s = 0

  (* ---- Expansion, LazySeries conversion, and exact equality ---- *)

  fun expandWithState (fctx : 'a RingCtx.field_ctx) (s : 'a aser, deg : int) : 'a aser * 'a MPoly.mpoly =
    if deg < 0 then
      MathError.raiseError (MathError.Domain, "AlgSeries.expand", "degree must be >= 0")
    else
      let
        val s' = liftApprox fctx (s, deg)
      in
        (s', truncMPoly (#ring fctx) (#approx s', deg))
      end

  fun expand (fctx : 'a RingCtx.field_ctx) (s : 'a aser, deg : int) : 'a MPoly.mpoly =
    #2 (expandWithState fctx (s, deg))

  fun toLazySeries (fctx : 'a RingCtx.field_ctx) (s : 'a aser) : 'a LazySeries.mser =
    let
      val r = #ring fctx
      val sp = #spec s
    in
      LazySeries.mFromFn r (sp, fn m =>
        let
          val d = monoDeg m
          val p = expand fctx (s, d)
          fun find [] = #zero r
            | find ((c, mn) :: rest) =
                if mn = m then c else find rest
        in
          find (MPoly.toTerms p)
        end)
    end

  (* ---- Exact arithmetic via multivariate resultants ---- *)

  fun neg (fctx : 'a RingCtx.field_ctx) (a : 'a aser) : 'a aser =
    let
      val r = #ring fctx
      val sp = #spec a
      val n = Vector.length (#vars sp)
      val extSp = #extSpec a
      val negY = MPoly.neg r (MPoly.var r (extSp, n))
      val fNeg = MPoly.substVec r (#poly a, Vector.fromList [n], Vector.fromList [negY])
      val fNorm = makeSquareFreeY fctx (fNeg, n)
    in
      {
        spec = sp,
        extSpec = extSp,
        poly = fNorm,
        approx = MPoly.neg r (#approx a),
        prec = #prec a,
        derivOrd = #derivOrd a
      }
    end

  (* Lift candidate truncation from two operand algebraic series until it separates the root of H(x, y) *)
  fun buildSeparated (fctx : 'a RingCtx.field_ctx)
        (sp : MPoly.ring_spec, extSp : MPoly.ring_spec, hSqf : 'a MPoly.mpoly,
         approxAt : int -> 'a MPoly.mpoly) : 'a aser =
    let
      val r = #ring fctx
      val n = Vector.length (#vars sp)
      val dh = MPoly.deriv r (hSqf, n)
      val maxSearchDeg = Int.min (#maxDegree MathBudget.default, 64)
      fun search (k : int) =
        if k > maxSearchDeg then
          MathError.raiseError (MathError.Budget, "AlgSeries",
            "exceeded separation precision bound for resultant branch")
        else
          let
            val cand = truncMPoly r (approxAt k, k)
            val dhVal = evalYTrunc r (sp, dh, cand, k)
          in
            case orderOfMPoly dhVal of
              NONE => search (Int.max (k + 1, 2 * k + 1))
            | SOME e =>
                let
                  val needK = Int.max (k, 2 * e)
                  val candFinal = if needK = k then cand else truncMPoly r (approxAt needK, needK)
                in
                  {
                    spec = sp,
                    extSpec = extSp,
                    poly = hSqf,
                    approx = candFinal,
                    prec = needK,
                    derivOrd = e
                  }
                end
          end
    in
      search 0
    end

  fun isExactZeroPoly (f : 'a MPoly.mpoly, yIdx : int) : bool =
    case MPoly.toTerms f of
      [(_, m)] => Vector.sub (m, yIdx) = 1 andalso monoDeg m = 1
    | _ => false

  fun isZero (fctx : 'a RingCtx.field_ctx) (s : 'a aser) : bool =
    let
      val r = #ring fctx
      val sp = #spec s
      val n = Vector.length (#vars sp)
      val fPoly = #poly s
    in
      if isExactZeroPoly (fPoly, n) then true
      else
        (* Evaluate F(x, 0) *)
        let
          val fAt0 =
            MPoly.fromTerms r (sp,
              List.mapPartial (fn (c, m) =>
                if Vector.sub (m, n) = 0 then
                  SOME (c, Vector.tabulate (n, fn i => Vector.sub (m, i)))
                else NONE) (MPoly.toTerms fPoly))
        in
          if not (MPoly.isZero fAt0) then false
          else
            (* F(x, y) = y * Ftilde(x, y); since F is square-free, Ftilde(x, 0) <> 0 *)
            let
              val fTildeAt0 =
                MPoly.fromTerms r (sp,
                  List.mapPartial (fn (c, m) =>
                    if Vector.sub (m, n) = 1 then
                      SOME (c, Vector.tabulate (n, fn i => Vector.sub (m, i)))
                    else NONE) (MPoly.toTerms fPoly))
              val e = case orderOfMPoly fTildeAt0 of SOME v => v | NONE => 0
              val tr = expand fctx (s, e)
            in
              MPoly.isZero tr
            end
        end
    end

  fun add (fctx : 'a RingCtx.field_ctx) (a : 'a aser, b : 'a aser) : 'a aser =
    let
      val r = #ring fctx
      val sp = #spec a
      val () = requireSameSpec ("add", sp, #spec b)
      val n = Vector.length (#vars sp)
    in
      if isExactZeroPoly (#poly a, n) then b
      else if isExactZeroPoly (#poly b, n) then a
      else
        let
          val extSp = #extSpec a
          val ext2 = makeExt2Spec sp
          (* Lift F(x, y) to [x, y, w] *)
          val f2 = MPoly.fromTerms r (ext2,
            List.map (fn (c, m) =>
              (c, Vector.tabulate (n + 2, fn i => if i <= n then Vector.sub (m, i) else 0)))
              (MPoly.toTerms (#poly a)))
          (* Lift G(x, z) to [x, y, w] at z = y, then substitute y -> w - y *)
          val g2Raw = MPoly.fromTerms r (ext2,
            List.map (fn (c, m) =>
              (c, Vector.tabulate (n + 2, fn i => if i <= n then Vector.sub (m, i) else 0)))
              (MPoly.toTerms (#poly b)))
          val wMinusY = MPoly.sub r (MPoly.var r (ext2, n + 1), MPoly.var r (ext2, n))
          val g2 = MPoly.substVec r (g2Raw, Vector.fromList [n], Vector.fromList [wMinusY])
          val res2 = MPoly.resultantField fctx (f2, g2, n)
          (* Project res2 (independent of y at index n) to extSp (w at n+1 -> y at n) *)
          val hRaw = MPoly.fromTerms r (extSp,
            List.map (fn (c, m) =>
              (c, Vector.tabulate (n + 1, fn i =>
                if i < n then Vector.sub (m, i) else Vector.sub (m, n + 1))))
              (MPoly.toTerms res2))
          val hSqf = makeSquareFreeY fctx (hRaw, n)
        in
          buildSeparated fctx (sp, extSp, hSqf, fn k =>
            MPoly.add r (expand fctx (a, k), expand fctx (b, k)))
        end
    end

  fun sub (fctx : 'a RingCtx.field_ctx) (a : 'a aser, b : 'a aser) : 'a aser =
    add fctx (a, neg fctx b)

  fun mul (fctx : 'a RingCtx.field_ctx) (a : 'a aser, b : 'a aser) : 'a aser =
    let
      val r = #ring fctx
      val sp = #spec a
      val () = requireSameSpec ("mul", sp, #spec b)
      val n = Vector.length (#vars sp)
    in
      if isZero fctx a orelse isZero fctx b then zero fctx sp
      else
        let
          val extSp = #extSpec a
          val ext2 = makeExt2Spec sp
          val f2 = MPoly.fromTerms r (ext2,
            List.map (fn (c, m) =>
              (c, Vector.tabulate (n + 2, fn i => if i <= n then Vector.sub (m, i) else 0)))
              (MPoly.toTerms (#poly a)))
          (* Homogenized G_hom(x, y, w) = y^{dG} * G(x, w / y) *)
          val dG = MPoly.degreeIn (#poly b, n)
          val gHom = MPoly.fromTerms r (ext2,
            List.map (fn (c, m) =>
              let val j = Vector.sub (m, n) in
                (c, Vector.tabulate (n + 2, fn i =>
                  if i < n then Vector.sub (m, i)
                  else if i = n then dG - j
                  else j))
              end) (MPoly.toTerms (#poly b)))
          val res2 = MPoly.resultantField fctx (f2, gHom, n)
          val hRaw = MPoly.fromTerms r (extSp,
            List.map (fn (c, m) =>
              (c, Vector.tabulate (n + 1, fn i =>
                if i < n then Vector.sub (m, i) else Vector.sub (m, n + 1))))
              (MPoly.toTerms res2))
          val hSqf = makeSquareFreeY fctx (hRaw, n)
        in
          buildSeparated fctx (sp, extSp, hSqf, fn k =>
            truncMulMPoly r (expand fctx (a, k), expand fctx (b, k), k))
        end
    end

  fun inv (fctx : 'a RingCtx.field_ctx) (a : 'a aser) : 'a aser =
    let
      val r = #ring fctx
      val sp = #spec a
      val n = Vector.length (#vars sp)
      val c0 = constTerm r (#approx a)
    in
      if #isZero r c0 then
        MathError.raiseError (MathError.DivByZero, "AlgSeries.inv",
          "cannot invert algebraic series with zero constant term")
      else
        let
          val extSp = #extSpec a
          val dF = MPoly.degreeIn (#poly a, n)
          val fRecip = MPoly.fromTerms r (extSp,
            List.map (fn (c, m) =>
              (c, Vector.tabulate (n + 1, fn i =>
                if i < n then Vector.sub (m, i) else dF - Vector.sub (m, n))))
              (MPoly.toTerms (#poly a)))
          val hSqf = makeSquareFreeY fctx (fRecip, n)
        in
          buildSeparated fctx (sp, extSp, hSqf, fn k =>
            invertUnitTrunc fctx (expand fctx (a, k), k))
        end
    end

  fun divF (fctx : 'a RingCtx.field_ctx) (a : 'a aser, b : 'a aser) : 'a aser =
    mul fctx (a, inv fctx b)

  fun equal (fctx : 'a RingCtx.field_ctx) (a : 'a aser, b : 'a aser) : bool =
    let
      val () = requireSameSpec ("equal", #spec a, #spec b)
      val r = #ring fctx
      val minP = Int.min (#prec a, #prec b)
    in
      if not (MPoly.equal r (truncMPoly r (#approx a, minP), truncMPoly r (#approx b, minP))) then
        false
      else
        isZero fctx (sub fctx (a, b))
    end

  fun nthRoot (fctx : 'a RingCtx.field_ctx) (a : 'a aser, degN : int, rootConst : 'a) : 'a aser =
    let
      val r = #ring fctx
      val sp = #spec a
      val nVars = Vector.length (#vars sp)
    in
      if degN < 1 then
        MathError.raiseError (MathError.Domain, "AlgSeries.nthRoot", "root degree must be >= 1")
      else if degN = 1 then a
      else
        let
          val c0 = constTerm r (#approx a)
          val rPow = RingCtx.pow r (rootConst, IntInf.fromInt degN)
          val deriv0 = #mul r (#fromInt r (IntInf.fromInt degN),
                               RingCtx.pow r (rootConst, IntInf.fromInt (degN - 1)))
        in
          if not (#equal r (rPow, c0)) then
            MathError.raiseError (MathError.Domain, "AlgSeries.nthRoot",
              "rootConst^n does not equal constant term of series")
          else if #isZero r deriv0 then
            MathError.raiseError (MathError.Domain, "AlgSeries.nthRoot",
              "n * rootConst^(n-1) vanishes: root is not regular")
          else
            let
              (* Substitute y -> w^degN into F(x, y) to get H(x, w) = F(x, w^degN) *)
              val extSp = #extSpec a
              val yPow = MPoly.pow r (MPoly.var r (extSp, nVars), degN)
              val hRaw = MPoly.substVec r (#poly a, Vector.fromList [nVars], Vector.fromList [yPow])
              val hSqf = makeSquareFreeY fctx (hRaw, nVars)
            in
              fromImplicitRegular fctx {spec = sp, poly = hSqf, constTerm = rootConst}
            end
        end
    end

  fun subst (fctx : 'a RingCtx.field_ctx) (s : 'a aser, replacements : 'a MPoly.mpoly vector) : 'a aser =
    let
      val r = #ring fctx
      val sp = #spec s
      val n = Vector.length (#vars sp)
    in
      if Vector.length replacements <> n then
        MathError.raiseError (MathError.DimensionMismatch, "AlgSeries.subst",
          "replacements length must match number of variables")
      else if n = 0 then s
      else
        let
          val spDst = MPoly.spec (Vector.sub (replacements, 0))
          val () = Vector.app (fn g =>
            (requireSameSpec ("subst", spDst, MPoly.spec g);
             if #isZero r (constTerm r g) then ()
             else MathError.raiseError (MathError.Domain, "AlgSeries.subst",
               "replacement polynomials must have zero constant term"))) replacements
          val nDst = Vector.length (#vars spDst)
          val extDst = makeExtSpec spDst
          val liftReps =
            Vector.map (fn g =>
              MPoly.fromTerms r (extDst, List.map (fn (c, m) =>
                (c, Vector.tabulate (nDst + 1, fn i => if i < nDst then Vector.sub (m, i) else 0)))
                (MPoly.toTerms g))) replacements
          val yDst = MPoly.var r (extDst, nDst)
          (* Substitute x_i -> liftReps[i], y -> yDst in F(x, y) *)
          fun evalF () =
            List.foldl (fn ((c, m), acc) =>
              let
                fun prodV (i, pAcc) =
                  if i >= n then
                    let val ey = Vector.sub (m, n) in
                      if ey = 0 then pAcc else MPoly.mul r (pAcc, MPoly.pow r (yDst, ey))
                    end
                  else
                    let val ei = Vector.sub (m, i) in
                      if ei = 0 then prodV (i + 1, pAcc)
                      else prodV (i + 1, MPoly.mul r (pAcc, MPoly.pow r (Vector.sub (liftReps, i), ei)))
                    end
              in
                MPoly.add r (acc, prodV (0, MPoly.const r (extDst, c)))
              end) (MPoly.zero extDst) (MPoly.toTerms (#poly s))
          val hSqf = makeSquareFreeY fctx (evalF (), nDst)
          val ls = toLazySeries fctx s
          val repSer = Vector.map (LazySeries.mFromMPoly r) replacements
          val compSer = LazySeries.mCompose r (ls, repSer)
        in
          buildSeparated fctx (spDst, extDst, hSqf, fn k => LazySeries.mTruncate (compSer, k))
        end
    end
end
