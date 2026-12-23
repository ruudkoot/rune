(* Certified arbitrary-precision numerical calculus: adaptive Gauss-Legendre
   with Cauchy Bernstein-ellipse error bounds, tanh-sinh quadrature,
   Euler-Maclaurin summation, 1D real interval Newton & complex Krawczyk
   root certification, and exact-polynomial real root isolation
   (docs/plans/lib/realinf.md, Section 9). *)

structure BallCalc :> BALL_CALC =
struct
  type quad_opts = {
    prec : int,
    relTolBits : int,
    absTolBits : int,
    maxEvals : int,
    maxDepth : int
  }

  type root_opts = {
    prec : int,
    tolBits : int,
    maxIters : int
  }

  datatype 'a root_result =
      UniqueRoot of 'a
    | Uncertified of 'a
    | NoRoot

  val defaultQuadOpts : quad_opts = {
    prec = 128,
    relTolBits = 100,
    absTolBits = 100,
    maxEvals = 16384,
    maxDepth = 16
  }

  val defaultRootOpts : root_opts = {
    prec = 128,
    tolBits = 100,
    maxIters = 128
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  val maxAllowedEvals : int = 1000000
  val maxAllowedDepth : int = 40
  val maxAllowedIters : int = 10000

  fun checkPrec (prec : int) : unit =
    ignore (BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero))

  fun realMagUpper (x : RealBall.t) : Mag.t =
    Mag.add (BigFloat.magUpper (RealBall.mid x), RealBall.rad x)

  fun complexMagUpper (z : ComplexBall.t) : Mag.t =
    Mag.sqrt (Mag.add (Mag.sqr (realMagUpper (ComplexBall.re z)),
                       Mag.sqr (realMagUpper (ComplexBall.im z))))

  fun midComplex (z : ComplexBall.t) : ComplexBall.t =
    ComplexBall.rect (RealBall.fromBigFloat (RealBall.mid (ComplexBall.re z)),
                      RealBall.fromBigFloat (RealBall.mid (ComplexBall.im z)))

  fun magMaxList (ms : Mag.t list) : Mag.t =
    List.foldl Mag.max Mag.zero ms

  (* ---- Gauss-Legendre Nodes & Weights (Newton + Interval Newton Certification) ---- *)

  fun legendrePAndDeriv (wp : int, n : int, x : RealBall.t) : RealBall.t * RealBall.t =
    if n = 0 then (RealBall.one, RealBall.zero)
    else if n = 1 then (x, RealBall.one)
    else
      let
        (* Compute (P_n(x), P_{n-1}(x)) via recurrence and P'_n(x) = n*(P_{n-1} - x*P_n)/(1 - x^2) *)
        fun loop (k, pPrev, pCur) =
          if Int.>= (k, n) then (pCur, pPrev)
          else
            let
              val k1 = Int.+ (k, 1)
              val twoK1 = RealBall.fromInt (Int.+ (Int.* (2, k), 1))
              val kB = RealBall.fromInt k
              val num = RealBall.sub wp (RealBall.mul wp (RealBall.mul wp (twoK1, x), pCur),
                                      RealBall.mul wp (kB, pPrev))
              val pNext = RealBall.divide wp (num, RealBall.fromInt k1)
            in
              loop (k1, pCur, pNext)
            end
        val (pn, pn1) = loop (1, RealBall.one, x)
        val oneMinusX2 = RealBall.sub wp (RealBall.one, RealBall.sqr wp x)
      in
        if RealBall.containsZero oneMinusX2 then
          (* Direct derivative recurrence fallback near +-1 *)
          let
            fun dLoop (k, pPrev, pCur, dpPrev, dpCur) =
              if Int.>= (k, n) then (pCur, dpCur)
              else
                let
                  val k1 = Int.+ (k, 1)
                  val twoK1 = RealBall.fromInt (Int.+ (Int.* (2, k), 1))
                  val kB = RealBall.fromInt k
                  val k1B = RealBall.fromInt k1
                  val pNext = RealBall.divide wp (RealBall.sub wp (RealBall.mul wp (RealBall.mul wp (twoK1, x), pCur),
                                                                RealBall.mul wp (kB, pPrev)), k1B)
                  val dpNext = RealBall.divide wp (RealBall.sub wp (RealBall.mul wp (twoK1, RealBall.add wp (pCur, RealBall.mul wp (x, dpCur))),
                                                                  RealBall.mul wp (kB, dpPrev)), k1B)
                in
                  dLoop (k1, pCur, pNext, dpCur, dpNext)
                end
          in
            dLoop (1, RealBall.one, x, RealBall.zero, RealBall.one)
          end
        else
          let
            val dp = RealBall.divide wp (RealBall.mul wp (RealBall.fromInt n,
                                         RealBall.sub wp (pn1, RealBall.mul wp (x, pn))), oneMinusX2)
          in
            (pn, dp)
          end
      end

  fun computeGaussLegendre (wp : int, n : int) : (RealBall.t * RealBall.t) vector =
    let
      val glWp = Int.min (BigFloat.maxPrecBits, Int.+ (wp, Int.+ (Int.* (3, n), 48)))
      val halfN = Int.quot (n, 2)
      val arr = Array.array (n, (RealBall.zero, RealBall.zero))
      val piR = 3.14159265358979323846
      val rn = Real.fromInt n
      fun solveRoot j =
        let
          val theta = piR * (4.0 * Real.fromInt (Int.+ (j, 1)) - 1.0) / (4.0 * rn + 2.0)
          val s = Math.sin theta
          val x0R = (1.0 - (rn - 1.0) / (8.0 * rn * rn * rn) - (39.0 - 28.0 / (s * s)) / (384.0 * rn * rn * rn * rn)) * Math.cos theta
          val x0 = RealBall.fromBigFloat (BigFloat.fromRealExact x0R)
          val halfThresh = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (Int.quot (glWp, 2), 16))))
          fun newton (iter, xCur) =
            let
              val xMid = RealBall.fromBigFloat (RealBall.mid xCur)
              val (pv, dpv) = legendrePAndDeriv (glWp, n, xMid)
            in
              if Int.>= (iter, 14) then xMid
              else
                let
                  val step = RealBall.divide glWp (pv, dpv)
                  val xNext = RealBall.fromBigFloat (RealBall.mid (RealBall.sub glWp (xMid, step)))
                in
                  if Mag.compare (realMagUpper step, halfThresh) = LESS andalso iter >= 2 then
                    let
                      val (pv1, dpv1) = legendrePAndDeriv (glWp, n, xNext)
                      val step1 = RealBall.divide glWp (pv1, dpv1)
                    in
                      RealBall.fromBigFloat (RealBall.mid (RealBall.sub glWp (xNext, step1)))
                    end
                  else
                    newton (Int.+ (iter, 1), xNext)
                end
            end
          val xApprox = newton (0, x0)
          (* Interval Newton certification of root *)
          val radCand = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 16))))
          val xCand = RealBall.addError (xApprox, radCand)
          val (pMid, _) = legendrePAndDeriv (glWp, n, xApprox)
          val (_, dpCand) = legendrePAndDeriv (glWp, n, xCand)
          val radCert = realMagUpper (RealBall.divide glWp (pMid, dpCand))
          val xCert = RealBall.add wp (RealBall.addError (xApprox, radCert), RealBall.zero)
          val (_, dpCert) = legendrePAndDeriv (glWp, n, RealBall.addError (xApprox, radCert))
          val xGl = RealBall.addError (xApprox, radCert)
          val oneMinusX2 = RealBall.sub glWp (RealBall.one, RealBall.sqr glWp xGl)
          val wCertGl = RealBall.divide glWp (RealBall.fromInt 2, RealBall.mul glWp (oneMinusX2, RealBall.sqr glWp dpCert))
          val wCert = RealBall.add wp (wCertGl, RealBall.zero)
        in
          Array.update (arr, Int.- (n, Int.+ (j, 1)), (xCert, wCert));
          Array.update (arr, j, (RealBall.neg xCert, wCert))
        end
      fun fillRoots j =
        if Int.>= (j, halfN) then ()
        else (solveRoot j; fillRoots (Int.+ (j, 1)))
      val () = fillRoots 0
      val () =
        if Int.rem (n, 2) = 1 then
          let
            val (_, dp0) = legendrePAndDeriv (glWp, n, RealBall.zero)
            val w0 = RealBall.add wp (RealBall.divide glWp (RealBall.fromInt 2, RealBall.sqr glWp dp0), RealBall.zero)
          in
            Array.update (arr, halfN, (RealBall.zero, w0))
          end
        else ()
    in
      Array.vector arr
    end

  val glCache : (int * int * (RealBall.t * RealBall.t) vector) list ref = ref []

  fun getGaussLegendre (wp : int, n : int) : (RealBall.t * RealBall.t) vector =
    let
      fun find [] = NONE
        | find ((n0, wp0, vec) :: rest) =
            if n0 = n andalso Int.>= (wp0, wp) then SOME vec else find rest
    in
      case find (!glCache) of
        SOME v => v
      | NONE =>
          let
            val v = computeGaussLegendre (wp, n)
            val pruned = List.filter (fn (n0, _, _) => n0 <> n) (!glCache)
            val kept = if Int.> (List.length pruned, 8) then List.take (pruned, 8) else pruned
          in
            glCache := ((n, wp, v) :: kept);
            v
          end
    end

  (* ---- Adaptive Complex & Real Gauss-Legendre Integration ---- *)

  fun integrateSegment (opts : quad_opts, f : int -> ComplexBall.t -> ComplexBall.t,
                        aIn : ComplexBall.t, bIn : ComplexBall.t) : ComplexBall.t =
    let
      val prec = #prec opts
      val () = checkPrec prec
      val relTolBits = Int.max (4, Int.min (prec, #relTolBits opts))
      val absTolBits = Int.max (4, Int.min (prec, #absTolBits opts))
      val maxEvals = Int.max (32, Int.min (maxAllowedEvals, #maxEvals opts))
      val maxDepth = Int.max (0, Int.min (maxAllowedDepth, #maxDepth opts))
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
      val absTol = Mag.from2Exp (IntInf.fromInt (Int.~ absTolBits))
      val relTol = Mag.from2Exp (IntInf.fromInt (Int.~ relTolBits))
      val evalCount = ref 0
      fun evalAt (p, z) = (evalCount := Int.+ (!evalCount, 1); f p z)

      val aMid = midComplex aIn
      val bMid = midComplex bIn
      val endErr =
        let
          val radA = Mag.max (RealBall.rad (ComplexBall.re aIn), RealBall.rad (ComplexBall.im aIn))
          val radB = Mag.max (RealBall.rad (ComplexBall.re bIn), RealBall.rad (ComplexBall.im bIn))
          val eA = if Mag.isZero radA then Mag.zero
                   else Mag.mul (Mag.mul (radA, Mag.fromReal 1.42), complexMagUpper (evalAt (Int.min (64, wp), aIn)))
          val eB = if Mag.isZero radB then Mag.zero
                   else Mag.mul (Mag.mul (radB, Mag.fromReal 1.42), complexMagUpper (evalAt (Int.min (64, wp), bIn)))
        in
          Mag.add (eA, eB)
        end

      (* Solid Bernstein-ellipse cover: 4x2 grid covering central rectangle [-0.7a, 0.7a] x [-0.7b, 0.7b]
         plus K = 12 radial-angular sectors covering 0.68 <= r <= 1.0 *)
      val kArcs = 12
      val ellipsePrec = Int.min (64, wp)
      val rAnnulus = RealBall.fromInterval ellipsePrec (BigFloat.fromRealExact 0.68, BigFloat.one)
      val coreX = Vector.fromList [
        RealBall.fromInterval ellipsePrec (BigFloat.fromRealExact ~0.7, BigFloat.fromRealExact ~0.35),
        RealBall.fromInterval ellipsePrec (BigFloat.fromRealExact ~0.35, BigFloat.zero),
        RealBall.fromInterval ellipsePrec (BigFloat.zero, BigFloat.fromRealExact 0.35),
        RealBall.fromInterval ellipsePrec (BigFloat.fromRealExact 0.35, BigFloat.fromRealExact 0.7)
      ]
      val coreY = Vector.fromList [
        RealBall.fromInterval ellipsePrec (BigFloat.fromRealExact ~0.7, BigFloat.zero),
        RealBall.fromInterval ellipsePrec (BigFloat.zero, BigFloat.fromRealExact 0.7)
      ]
      val arcBalls =
        let
          val twoPi = RealConst.tau ellipsePrec
          val step = RealBall.divide ellipsePrec (twoPi, RealBall.fromInt kArcs)
          val halfStep = RealBall.mul2Exp (step, IntInf.fromInt ~1)
          val halfRad = realMagUpper halfStep
        in
          Vector.tabulate (kArcs, fn j =>
            let
              val center = RealBall.add ellipsePrec (RealBall.mul ellipsePrec (RealBall.fromInt j, step), halfStep)
              val arc = RealBall.addError (center, halfRad)
              val (sn, cs) = RealElem.sinCos ellipsePrec arc
            in
              (RealBall.mul ellipsePrec (rAnnulus, sn), RealBall.mul ellipsePrec (rAnnulus, cs))
            end)
        end

      fun bernsteinBound (c : ComplexBall.t, h : ComplexBall.t, rho : real) : Mag.t option =
        let
          val rBall = RealBall.fromBigFloat (BigFloat.fromRealExact rho)
          val invR = RealBall.inv ellipsePrec rBall
          val aAxis = RealBall.mul2Exp (RealBall.add ellipsePrec (rBall, invR), IntInf.fromInt ~1)
          val bAxis = RealBall.mul2Exp (RealBall.sub ellipsePrec (rBall, invR), IntInf.fromInt ~1)
          fun loopCore (ix, iy, maxM) =
            if Int.>= (iy, 2) then SOME maxM
            else if Int.>= (ix, 4) then loopCore (0, Int.+ (iy, 1), maxM)
            else if Int.>= (!evalCount, maxEvals) then NONE
            else
              let
                val ux = RealBall.mul ellipsePrec (aAxis, Vector.sub (coreX, ix))
                val uy = RealBall.mul ellipsePrec (bAxis, Vector.sub (coreY, iy))
                val z = ComplexBall.add ellipsePrec (c, ComplexBall.mul ellipsePrec (h, ComplexBall.rect (ux, uy)))
                val fv = evalAt (ellipsePrec, z)
              in
                if not (ComplexBall.isFinite fv) then NONE
                else loopCore (Int.+ (ix, 1), iy, Mag.max (maxM, complexMagUpper fv))
              end
          fun loopAnn (j, maxM) =
            if Int.>= (j, kArcs) then SOME maxM
            else if Int.>= (!evalCount, maxEvals) then NONE
            else
              let
                val (rSn, rCs) = Vector.sub (arcBalls, j)
                val u = ComplexBall.rect (RealBall.mul ellipsePrec (aAxis, rCs),
                                          RealBall.mul ellipsePrec (bAxis, rSn))
                val z = ComplexBall.add ellipsePrec (c, ComplexBall.mul ellipsePrec (h, u))
                val fv = evalAt (ellipsePrec, z)
              in
                if not (ComplexBall.isFinite fv) then NONE
                else loopAnn (Int.+ (j, 1), Mag.max (maxM, complexMagUpper fv))
              end
        in
          case loopCore (0, 0, Mag.zero) of
            NONE => NONE
          | SOME m0 => loopAnn (0, m0)
        end

      fun glRule (c : ComplexBall.t, h : ComplexBall.t, n : int) : ComplexBall.t =
        let
          val vec = getGaussLegendre (wp, n)
          fun sumLoop (j, acc) =
            if Int.>= (j, n) then acc
            else
              let
                val (xj, wj) = Vector.sub (vec, j)
                val z = ComplexBall.add wp (c, ComplexBall.mul wp (h, ComplexBall.fromRealBall xj))
                val fv = evalAt (wp, z)
                val term = ComplexBall.mul wp (ComplexBall.fromRealBall wj, fv)
              in
                sumLoop (Int.+ (j, 1), ComplexBall.add wp (acc, term))
              end
        in
          ComplexBall.mul wp (h, sumLoop (0, ComplexBall.zero))
        end

      fun realMagLower (x : RealBall.t) : Mag.t =
        Mag.subLower (BigFloat.magLower (RealBall.mid x), RealBall.rad x)

      fun complexMagLower (z : ComplexBall.t) : Mag.t =
        Mag.max (realMagLower (ComplexBall.re z), realMagLower (ComplexBall.im z))

      val rhos = [8.0, 4.0, 2.0, 1.35, 1.15]

      fun magPowLower (base : Mag.t, e : int) : Mag.t =
        let
          fun loop (b, k, acc) =
            if k <= 0 then acc
            else
              let
                val acc' = if Int.rem (k, 2) = 1 then Mag.mulLower (acc, b) else acc
                val k' = Int.quot (k, 2)
              in
                if k' = 0 then acc' else loop (Mag.mulLower (b, b), k', acc')
              end
        in
          loop (base, e, Mag.one)
        end

      fun glErrBound (hMag : Mag.t, mMag : Mag.t, rho : real, n : int) : Mag.t =
        let
          val rhoInt = Real.round (rho * 100.0)
          val rhoLow = Mag.divideLower (Mag.fromIntInfLower (IntInf.fromInt rhoInt), Mag.fromInt 100)
          val rhoUp = Mag.fromReal rho
          val rho2Low = Mag.mulLower (rhoLow, rhoLow)
          val num = Mag.mul (Mag.mul (Mag.fromReal 5.333333333333334, hMag), Mag.mul (mMag, Mag.sqr rhoUp))
          val den = Mag.mulLower (Mag.subLower (rho2Low, Mag.one), magPowLower (rhoLow, Int.* (2, n)))
        in
          Mag.divide (num, den)
        end

      fun pickBestEllipse (c, h, hMag, localAbs) =
        let
          fun loop ([], best) = best
            | loop (r :: rs, best) =
                case bernsteinBound (c, h, r) of
                  NONE => loop (rs, best)
                | SOME m =>
                    let
                      val e32 = glErrBound (hMag, m, r, 32)
                    in
                      if Mag.compare (e32, localAbs) <> GREATER then
                        SOME (r, m, glErrBound (hMag, m, r, 64))
                      else
                        let
                          val e64 = glErrBound (hMag, m, r, 64)
                          val nextBest =
                            case best of
                              NONE => SOME (r, m, e64)
                            | SOME (_, _, bestE) =>
                                if Mag.compare (e64, bestE) = LESS then SOME (r, m, e64) else best
                        in
                          loop (rs, nextBest)
                        end
                    end
        in
          loop (rhos, NONE)
        end

      fun directEnclosure (aSeg, bSeg) : ComplexBall.t =
        let
          val len = ComplexBall.sub wp (bSeg, aSeg)
          val hullRe = RealBall.union wp (ComplexBall.re aSeg, ComplexBall.re bSeg)
          val hullIm = RealBall.union wp (ComplexBall.im aSeg, ComplexBall.im bSeg)
          val hull = ComplexBall.rect (hullRe, hullIm)
          val fv = evalAt (wp, hull)
        in
          ComplexBall.mul wp (len, fv)
        end

      fun subdivide (depth, aSeg, bSeg, scaleFrac) =
        let
          val c = ComplexBall.mul2Exp (ComplexBall.add wp (aSeg, bSeg), IntInf.fromInt ~1)
          val halfFrac = Mag.mul2Exp (scaleFrac, IntInf.fromInt ~1)
          val l = recSub (Int.+ (depth, 1), aSeg, c, halfFrac)
          val r = recSub (Int.+ (depth, 1), c, bSeg, halfFrac)
        in
          ComplexBall.add wp (l, r)
        end

      and recSub (depth : int, aSeg : ComplexBall.t, bSeg : ComplexBall.t, scaleFrac : Mag.t) : ComplexBall.t =
        let
          val c = ComplexBall.mul2Exp (ComplexBall.add wp (aSeg, bSeg), IntInf.fromInt ~1)
          val h = ComplexBall.mul2Exp (ComplexBall.sub wp (bSeg, aSeg), IntInf.fromInt ~1)
          val hMag = complexMagUpper h
          val localAbs = Mag.mul (absTol, scaleFrac)
          fun canSubdivide () = Int.< (depth, maxDepth) andalso Int.< (!evalCount, maxEvals)
        in
          if Mag.isZero hMag then ComplexBall.zero
          else if Int.>= (!evalCount, maxEvals) then directEnclosure (aSeg, bSeg)
          else
            case pickBestEllipse (c, h, hMag, localAbs) of
              NONE =>
                if canSubdivide () then subdivide (depth, aSeg, bSeg, scaleFrac)
                else directEnclosure (aSeg, bSeg)
            | SOME (rho, mMag, err64) =>
                let
                  val err16 = glErrBound (hMag, mMag, rho, 16)
                  val err32 = glErrBound (hMag, mMag, rho, 32)
                  fun passesTol (q, errB) =
                    let
                      val qLow = Mag.subLower (complexMagLower q, errB)
                      val strictTol = Mag.max (localAbs, Mag.mul (relTol, qLow))
                    in
                      Mag.compare (errB, strictTol) <> GREATER
                    end
                in
                  if Mag.compare (err16, localAbs) <> GREATER then
                    ComplexBall.addError (glRule (c, h, 16), err16)
                  else if Mag.compare (err32, localAbs) <> GREATER then
                    ComplexBall.addError (glRule (c, h, 32), err32)
                  else if Mag.compare (err64, localAbs) <> GREATER then
                    ComplexBall.addError (glRule (c, h, 64), err64)
                  else if canSubdivide () andalso
                          Mag.compare (err64, Mag.max (localAbs, Mag.mul (relTol, Mag.mul2Exp (hMag, 2)))) = GREATER then
                    (* Check whether |I| could actually be huge enough for relTol to pass at n=64 *)
                    let
                      val q16 = glRule (c, h, 16)
                      val q16Up = Mag.add (complexMagUpper q16, err16)
                    in
                      if passesTol (q16, err16) then
                        ComplexBall.addError (q16, err16)
                      else if Mag.compare (err64, Mag.max (localAbs, Mag.mul (relTol, q16Up))) <> GREATER then
                        let
                          val q64 = glRule (c, h, 64)
                        in
                          if passesTol (q64, err64) then ComplexBall.addError (q64, err64)
                          else subdivide (depth, aSeg, bSeg, scaleFrac)
                        end
                      else
                        subdivide (depth, aSeg, bSeg, scaleFrac)
                    end
                  else
                    let
                      val q64 = glRule (c, h, 64)
                    in
                      if passesTol (q64, err64) orelse not (canSubdivide ()) then
                        ComplexBall.addError (q64, err64)
                      else
                        subdivide (depth, aSeg, bSeg, scaleFrac)
                    end
                end
        end
    in
      if not (ComplexBall.isFinite aIn) orelse not (ComplexBall.isFinite bIn) then
        ComplexBall.indeterminate
      else if ComplexBall.eq (aIn, bIn) = RealBall.SurelyTrue then
        ComplexBall.zero
      else
        let
          val raw = recSub (0, aMid, bMid, Mag.one)
        in
          ComplexBall.add prec (ComplexBall.addError (raw, endErr), ComplexBall.zero)
        end
    end

  fun integrateComplex (opts : quad_opts) (f : int -> ComplexBall.t -> ComplexBall.t,
                                           a : ComplexBall.t, b : ComplexBall.t) : ComplexBall.t =
    integrateSegment (opts, f, a, b)

  fun integrateReal (opts : quad_opts) (f : int -> ComplexBall.t -> ComplexBall.t,
                                        a : RealBall.t, b : RealBall.t) : RealBall.t =
    let
      val prec = #prec opts
      val () = checkPrec prec
      val resC = integrateSegment (opts, f, ComplexBall.fromRealBall a, ComplexBall.fromRealBall b)
    in
      RealBall.add prec (ComplexBall.re resC, RealBall.zero)
    end

  (* ---- Tanh-Sinh Double-Exponential Quadrature ---- *)

  fun integrateRealTanhSinh (opts : quad_opts) (f : int -> RealBall.t -> RealBall.t,
                                                aIn : RealBall.t, bIn : RealBall.t) : RealBall.t =
    let
      val prec = #prec opts
      val () = checkPrec prec
    in
      if not (RealBall.isFinite aIn) orelse not (RealBall.isFinite bIn) then RealBall.indeterminate
      else if RealBall.eq (aIn, bIn) = RealBall.SurelyTrue then RealBall.zero
      else
        let
          val relTolBits = Int.max (4, Int.min (prec, #relTolBits opts))
          val absTolBits = Int.max (4, Int.min (prec, #absTolBits opts))
          val maxEvals = Int.max (32, Int.min (maxAllowedEvals, #maxEvals opts))
          val maxDepth = Int.max (1, Int.min (12, #maxDepth opts))
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.max (96, Int.+ (prec, 32))))
          val absTol = Mag.from2Exp (IntInf.fromInt (Int.~ absTolBits))
          val relTol = Mag.from2Exp (IntInf.fromInt (Int.~ relTolBits))
          val aMid = RealBall.fromBigFloat (RealBall.mid aIn)
          val bMid = RealBall.fromBigFloat (RealBall.mid bIn)
          val swapped = RealBall.gt (aMid, bMid) = RealBall.SurelyTrue
          val (aUse, bUse) = if swapped then (bMid, aMid) else (aMid, bMid)
          val mid = RealBall.mul2Exp (RealBall.add wp (aUse, bUse), IntInf.fromInt ~1)
          val half = RealBall.mul2Exp (RealBall.sub wp (bUse, aUse), IntInf.fromInt ~1)
          val piR = RealConst.pi wp
          val halfPi = RealConst.halfPi wp
          val evalCount = ref 0
          fun evalF x = (evalCount := Int.+ (!evalCount, 1); f wp x)
          val endErr =
            let
              val radA = RealBall.rad aIn
              val radB = RealBall.rad bIn
              val eA = if Mag.isZero radA then Mag.zero else Mag.mul (radA, realMagUpper (evalF aIn))
              val eB = if Mag.isZero radB then Mag.zero else Mag.mul (radB, realMagUpper (evalF bIn))
            in
              Mag.add (eA, eB)
            end
          (* Compute node distance delta(t) = 2 / (exp(pi * sinh(t)) + 1) and weight w(t) *)
          fun nodeWeight t =
            let
              val (snT, csT) = RealElem.sinhCosh wp t
              val y = RealBall.mul wp (halfPi, snT)
              val twoY = RealBall.mul2Exp (y, z1)
              val e2y = RealElem.exp wp twoY
              val denom = RealBall.add wp (e2y, RealBall.one)
              val delta = RealBall.divide wp (RealBall.fromInt 2, denom)
              val w = RealBall.divide wp (RealBall.mul2Exp (RealBall.mul wp (RealBall.mul wp (piR, csT), e2y), z1),
                                        RealBall.sqr wp denom)
            in
              (delta, w)
            end
          val tMaxApprox =
            let
              val targetBits = Int.min (Int.- (wp, 8), Int.+ (Int.* (2, Int.max (relTolBits, absTolBits)), 32))
              val targetR = Real.fromInt targetBits * 0.693147 / 3.14159265
              val v = Math.ln (targetR + Math.sqrt (targetR * targetR + 1.0))
            in
              Real.min (6.5, Real.max (3.5, v))
            end
          fun evalPair t =
            let
              val (delta, w) = nodeWeight t
              val step = RealBall.mul wp (half, delta)
              val xRight = RealBall.sub wp (bUse, step)
              val xLeft = RealBall.add wp (aUse, step)
            in
              if RealBall.eq (xRight, bUse) = RealBall.SurelyTrue orelse
                 RealBall.eq (xLeft, aUse) = RealBall.SurelyTrue orelse
                 not (RealBall.isFinite w) then
                NONE
              else
                let
                  val fR = evalF xRight
                  val fL = evalF xLeft
                in
                  if not (RealBall.isFinite fR) orelse not (RealBall.isFinite fL) then NONE
                  else SOME (RealBall.mul wp (w, RealBall.add wp (fR, fL)))
                end
            end
          val w0 = halfPi
          val s0 = RealBall.mul wp (w0, evalF mid)
          fun sumOdd (hReal : real, prevSum : RealBall.t) : RealBall.t * Mag.t * bool =
            let
              fun loop (k, acc, lastTermMag) =
                let
                  val tR = Real.fromInt k * hReal
                in
                  if tR > tMaxApprox orelse Int.>= (!evalCount, maxEvals) then
                    (acc, lastTermMag, true)
                  else
                    case evalPair (RealBall.fromBigFloat (BigFloat.fromRealExact tR)) of
                      NONE => (acc, lastTermMag, k >= 5)
                    | SOME pTerm =>
                        let
                          val pMag = realMagUpper pTerm
                          val nextAcc = RealBall.add wp (acc, pTerm)
                          val termErr = Mag.mul (Mag.fromReal hReal, pMag)
                          val tol = Mag.max (absTol, Mag.mul (relTol, Mag.max (Mag.one, realMagUpper nextAcc)))
                        in
                          if k >= 5 andalso Mag.compare (termErr, Mag.mul (tol, Mag.fromReal 1e~3)) <> GREATER then
                            (nextAcc, termErr, true)
                          else
                            loop (Int.+ (k, 2), nextAcc, termErr)
                        end
                end
            in
              loop (1, prevSum, Mag.posInf)
            end
          fun levelLoop (level, hReal, rawSum, prevEst, prevDiff) =
            let
              val (nextRaw, tailEst, ok) = sumOdd (hReal, rawSum)
              val hBall = RealBall.fromBigFloat (BigFloat.fromRealExact hReal)
              val curEst = RealBall.mul wp (RealBall.mul wp (half, hBall), nextRaw)
              val curDiff =
                if level = 0 then Mag.posInf
                else realMagUpper (RealBall.sub wp (curEst, prevEst))
              val curMag = Mag.max (Mag.one, realMagUpper curEst)
              val tol = Mag.max (absTol, Mag.mul (relTol, curMag))
              val totalErr = Mag.mul (Mag.fromInt 4, Mag.add (curDiff, Mag.add (tailEst, Mag.mul (tol, Mag.fromReal 0.01))))
            in
              if level >= 2 andalso Mag.compare (curDiff, tol) <> GREATER andalso
                 Mag.compare (tailEst, tol) <> GREATER then
                RealBall.addError (curEst, totalErr)
              else if Int.>= (level, maxDepth) orelse Int.>= (!evalCount, maxEvals) orelse not ok then
                RealBall.addError (curEst, Mag.mul (Mag.fromInt 8, Mag.max (curDiff, tailEst)))
              else
                levelLoop (Int.+ (level, 1), 0.5 * hReal, nextRaw, curEst, curDiff)
            end
          val initH = 0.5
          (* Compute k=0 plus initial k=2,4,... at h=0.5 by running sumOdd from k=2? Better: level 0 adds even k=2,4.. at h=0.5, level 1 adds odd k*0.25 *)
          fun initEven (k, acc, lastTermMag) =
            let
              val tR = Real.fromInt k * initH
            in
              if tR > tMaxApprox orelse Int.>= (!evalCount, maxEvals) then (acc, lastTermMag)
              else
                case evalPair (RealBall.fromBigFloat (BigFloat.fromRealExact tR)) of
                  NONE => (acc, lastTermMag)
                | SOME pTerm =>
                    let
                      val pMag = realMagUpper pTerm
                      val nextAcc = RealBall.add wp (acc, pTerm)
                      val termErr = Mag.mul (Mag.fromReal initH, pMag)
                    in
                      if k >= 4 andalso Mag.compare (termErr, Mag.mul (absTol, Mag.fromReal 1e~3)) <> GREATER then
                        (nextAcc, termErr)
                      else
                        initEven (Int.+ (k, 1), nextAcc, termErr)
                    end
            end
          val (raw0, tail0) = initEven (1, s0, Mag.posInf)
          val est0 = RealBall.mul wp (RealBall.mul wp (half, RealBall.fromBigFloat (BigFloat.fromRealExact initH)), raw0)
          val _ = tail0
          val resPos = levelLoop (1, 0.25, raw0, est0, Mag.posInf)
          val signed = if swapped then RealBall.neg resPos else resPos
        in
          RealBall.add prec (RealBall.addError (signed, endErr), RealBall.zero)
        end
    end

  (* ---- Certified Euler-Maclaurin Summation ---- *)

  fun paddedVar (wp : int, len : int, x0 : RealBall.t) : BallSeries.real_series =
    if Int.<= (len, 2) then BallSeries.realVar x0
    else BallSeries.realFromList (x0 :: RealBall.one :: List.tabulate (Int.- (len, 2), fn _ => RealBall.zero))

  fun sumEulerMaclaurin {prec : int, maxTerms : int}
                        {term : int -> BallSeries.real_series -> BallSeries.real_series,
                         tailBound : int -> int -> RealBall.t,
                         start : int,
                         order : int} : RealBall.t =
    let
      val () = checkPrec prec
    in
      if Int.< (maxTerms, 0) orelse Int.< (order, 0) then RealBall.indeterminate
      else
        let
          val ord = Int.min (200, order)
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
          val maxN = Int.+ (start, Int.min (maxAllowedEvals, maxTerms))
          val target = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, 6))))
          fun pickN (curN) =
            if Int.>= (curN, maxN) then maxN
            else
              let
                val tb = tailBound wp curN
              in
                if RealBall.isFinite tb andalso Mag.compare (realMagUpper tb, target) <> GREATER then curN
                else pickN (Int.min (maxN, Int.max (Int.+ (curN, 8), Int.+ (start, Int.* (2, Int.- (curN, start))))))
              end
          val nCut =
            if Int.<= (maxTerms, 16) then maxN
            else pickN (Int.+ (start, 16))
          val jetLen = Int.+ (Int.* (2, ord), 2)
          fun sumDirect (k, acc) =
            if Int.>= (k, nCut) then acc
            else
              let
                val s = term wp (BallSeries.realConst (RealBall.fromInt k))
                val fk = BallSeries.realCoeff (s, 0)
              in
                sumDirect (Int.+ (k, 1), RealBall.add wp (acc, fk))
              end
          val direct = sumDirect (start, RealBall.zero)
          val remBnd = realMagUpper (tailBound wp nCut)
          val fAtN = BallSeries.realCoeff (term wp (BallSeries.realConst (RealBall.fromInt nCut)), 0)
        in
          if not (Mag.isFinite remBnd) then RealBall.indeterminate
          else if Int.<= (ord, 0) orelse
                  (Mag.compare (remBnd, target) <> GREATER andalso
                   Mag.compare (realMagUpper fAtN, target) <> GREATER) then
            RealBall.add prec (RealBall.addError (direct, remBnd), RealBall.zero)
          else
            let
              (* Euler-Maclaurin correction at nCut using BallSeries jet:
                 sum_{k >= nCut} f(k) = (1/2) f(nCut) + int_{nCut}^inf f(x) dx
                   - sum_{m=1}^{ord} (B_{2m}/(2m)!) f^{(2m-1)}(nCut) + R *)
              val jetN = term wp (paddedVar (wp, jetLen, RealBall.fromInt nCut))
              val halfFN = RealBall.mul2Exp (BallSeries.realCoeff (jetN, 0), IntInf.fromInt ~1)
              (* f^{(2m-1)}(N) / (2m)! = coeff_{2m-1} / (2m) *)
              fun emDerivLoop (m, acc) =
                if Int.> (m, ord) then acc
                else
                  let
                    val twoM = Int.* (2, m)
                    val b2m = SpecialBall.bernoulli wp twoM
                    val c2m1 = BallSeries.realCoeff (jetN, Int.- (twoM, 1))
                    val t = RealBall.divide wp (RealBall.mul wp (b2m, c2m1), RealBall.fromInt twoM)
                  in
                    emDerivLoop (Int.+ (m, 1), RealBall.add wp (acc, t))
                  end
              val derivCorr = emDerivLoop (1, RealBall.zero)
              (* Compute int_{nCut}^inf f(x) dx via Peano Gauss-Legendre over dyadic slabs [a, 2a] *)
              val glVec8 = getGaussLegendre (wp, 8)
              fun integrateSlab (aB : RealBall.t, bB : RealBall.t, depth : int) : RealBall.t =
                let
                  val len = RealBall.sub wp (bB, aB)
                  val c = RealBall.mul2Exp (RealBall.add wp (aB, bB), IntInf.fromInt ~1)
                  val h = RealBall.mul2Exp (len, IntInf.fromInt ~1)
                  val iv = RealBall.fromInterval wp (RealBall.lower wp aB, RealBall.upper wp bB)
                  val jetIv = term wp (paddedVar (wp, 18, iv))
                  val jLen = BallSeries.realLength jetIv
                  val m = Int.min (8, Int.quot (Int.- (jLen, 1), 2))
                in
                  if Int.< (m, 1) orelse Int.>= (depth, 8) then
                    RealBall.mul wp (len, BallSeries.realCoeff (jetIv, 0))
                  else
                    let
                      val vec = if m = 8 then glVec8 else getGaussLegendre (wp, m)
                      fun qLoop (j, acc) =
                        if Int.>= (j, m) then acc
                        else
                          let
                            val (xj, wj) = Vector.sub (vec, j)
                            val pt = RealBall.add wp (c, RealBall.mul wp (h, xj))
                            val fv = BallSeries.realCoeff (term wp (BallSeries.realConst pt), 0)
                          in
                            qLoop (Int.+ (j, 1), RealBall.add wp (acc, RealBall.mul wp (wj, fv)))
                          end
                      val qVal = RealBall.mul wp (h, qLoop (0, RealBall.zero))
                      (* Peano bound: ((b-a)^(2m+1) * (m!)^4) / ((2m+1) * ((2m)!)^2) * |coeff_{2m}| *)
                      fun factM k = if k <= 1 then z1 else IntInf.* (IntInf.fromInt k, factM (Int.- (k, 1)))
                      val mf = factM m
                      val twoMf = factM (Int.* (2, m))
                      val peanoRat = Rational.make (IntInf.pow (mf, 4), IntInf.* (IntInf.fromInt (Int.+ (Int.* (2, m), 1)), IntInf.* (twoMf, twoMf)))
                      val peanoConst = realMagUpper (RealBall.fromRational 64 peanoRat)
                      val c2m = BallSeries.realCoeff (jetIv, Int.* (2, m))
                      val errB = Mag.mul (peanoConst, Mag.mul (Mag.pow (realMagUpper len, Int.+ (Int.* (2, m), 1)), realMagUpper c2m))
                      val subTol = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, 12))))
                    in
                      if Mag.compare (errB, subTol) <> GREATER orelse Int.>= (depth, 8) then
                        RealBall.addError (qVal, errB)
                      else
                        RealBall.add wp (integrateSlab (aB, c, Int.+ (depth, 1)), integrateSlab (c, bB, Int.+ (depth, 1)))
                    end
                end
              fun dyadicSlabs (k, aB, acc) =
                if Int.> (k, 256) then acc
                else
                  let
                    val bB = RealBall.mul2Exp (aB, z1)
                    val fa = realMagUpper (BallSeries.realCoeff (term wp (BallSeries.realConst aB), 0))
                    val fb = realMagUpper (BallSeries.realCoeff (term wp (BallSeries.realConst bB), 0))
                    val aM = realMagUpper aB
                    val prodA = Mag.mul (aM, fa)
                  in
                    if k >= 2 andalso Mag.compare (prodA, target) <> GREATER andalso
                       Mag.compare (fb, fa) = LESS andalso
                       Mag.compare (Mag.divideLower (fa, fb), Mag.fromReal 2.2) = GREATER then
                      let
                        val ratioLow = Mag.divideLower (fa, fb)
                        val ratioUp = Mag.divide (fa, fb)
                        val tailFactor = Mag.divide (ratioUp, Mag.subLower (ratioLow, Mag.fromInt 2))
                      in
                        RealBall.addError (acc, Mag.mul (tailFactor, prodA))
                      end
                    else
                      dyadicSlabs (Int.+ (k, 1), bB, RealBall.add wp (acc, integrateSlab (aB, bB, 0)))
                  end
              val intPart = dyadicSlabs (0, RealBall.fromInt nCut, RealBall.zero)
              val emTotal = RealBall.sub wp (RealBall.add wp (halfFN, intPart), derivCorr)
              val total = RealBall.add wp (direct, emTotal)
            in
              RealBall.add prec (RealBall.addError (total, remBnd), RealBall.zero)
            end
        end
    end

  (* ---- Certified 1D Real Interval Newton & Complex Krawczyk Root Finding ---- *)

  fun intervalBounds (wp : int, x : RealBall.t) : BigFloat.t * BigFloat.t =
    (RealBall.lower wp x, RealBall.upper wp x)

  fun realStrictInside (wp : int, inner : RealBall.t, outer : RealBall.t) : bool =
    let
      val (iLo, iHi) = intervalBounds (wp, inner)
      val (oLo, oHi) = intervalBounds (wp, outer)
    in
      BigFloat.gt (iLo, oLo) andalso BigFloat.lt (iHi, oHi)
    end

  fun findRootReal (opts : root_opts) (fJet : int -> RealBall.t -> RealBall.t * RealBall.t,
                                        bracket : RealBall.t) : RealBall.t root_result =
    let
      val prec = #prec opts
      val () = checkPrec prec
      val tolBits = Int.max (2, Int.min (prec, #tolBits opts))
      val maxIters = Int.max (1, Int.min (maxAllowedIters, #maxIters opts))
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (Int.max (prec, tolBits), 48))
      val tolMag = Mag.from2Exp (IntInf.fromInt (Int.~ tolBits))
      val bisectBudget = ref (Int.max (64, Int.* (maxIters, 8)))
      fun effPrec x =
        Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (BigFloat.bitLength (RealBall.mid x), 48)))
      fun finishReal x =
        let
          val r = RealBall.add prec (x, RealBall.zero)
        in
          if Mag.compare (RealBall.rad r, tolMag) <> GREATER then r else x
        end
      fun polishUnique (iter, x) =
        if Int.>= (iter, maxIters) orelse Mag.compare (RealBall.rad x, tolMag) <> GREATER then
          UniqueRoot (finishReal x)
        else
          let
            val wpEff = effPrec x
            val m = RealBall.fromBigFloat (RealBall.mid x)
            val (fm, _) = fJet wpEff m
            val (_, dfx) = fJet wpEff x
          in
            if RealBall.containsZero dfx orelse not (RealBall.isFinite fm) orelse not (RealBall.isFinite dfx) then
              UniqueRoot (finishReal x)
            else
              let
                val nx = RealBall.sub wpEff (m, RealBall.divide wpEff (fm, dfx))
              in
                case RealBall.intersect wpEff (x, nx) of
                  NONE => UniqueRoot (finishReal x)
                | SOME x1 =>
                    if Mag.compare (RealBall.rad x1, RealBall.rad x) <> LESS andalso iter >= 2 then
                      UniqueRoot (finishReal x1)
                    else
                      polishUnique (Int.+ (iter, 1), x1)
              end
          end
      fun asymMid (wpEff : int, lo : BigFloat.t, hi : BigFloat.t) : BigFloat.t =
        let
          val s = BigFloat.add (wpEff, BigFloat.ToNearestEven,
                    BigFloat.mul (wpEff, BigFloat.ToNearestEven, BigFloat.fromInt 17, lo),
                    BigFloat.mul (wpEff, BigFloat.ToNearestEven, BigFloat.fromInt 15, hi))
        in
          BigFloat.mul2Exp (s, IntInf.fromInt ~5)
        end
      fun bisect (iter, depth, x) =
        if Int.<= (!bisectBudget, 0) then Uncertified (RealBall.add prec (x, RealBall.zero))
        else
          let
            val () = bisectBudget := Int.- (!bisectBudget, 1)
            val wpEff = effPrec x
            val (lo, hi) = intervalBounds (wpEff, x)
            val mid = asymMid (wpEff, lo, hi)
            val left = RealBall.fromInterval wpEff (lo, mid)
            val right = RealBall.fromInterval wpEff (mid, hi)
            val rLeft = search (Int.+ (iter, 1), Int.+ (depth, 1), left)
            val rRight = search (Int.+ (iter, 1), Int.+ (depth, 1), right)
          in
            case (rLeft, rRight) of
              (NoRoot, r) => r
            | (r, NoRoot) => r
            | (UniqueRoot a, UniqueRoot b) =>
                if RealBall.overlaps (a, b) then
                  let
                    val wpU = Int.max (effPrec a, effPrec b)
                    val u = RealBall.union wpU (a, b)
                    val pad = Mag.max (RealBall.rad u, Mag.from2Exp (IntInf.fromInt (Int.~ (Int.min (wpU - 8, 40)))))
                    val box = RealBall.addError (RealBall.fromBigFloat (RealBall.mid u), pad)
                    val (_, dfBox) = fJet wpU box
                  in
                    if not (RealBall.containsZero dfBox) andalso RealBall.isFinite dfBox then
                      let
                        val m = RealBall.fromBigFloat (RealBall.mid box)
                        val (fm, _) = fJet wpU m
                        val nx = RealBall.sub wpU (m, RealBall.divide wpU (fm, dfBox))
                      in
                        case RealBall.intersect wpU (box, nx) of
                          SOME x1 =>
                            if realStrictInside (wpU, nx, box) then polishUnique (Int.+ (iter, 2), x1)
                            else Uncertified (RealBall.add prec (x, RealBall.zero))
                        | NONE => Uncertified (RealBall.add prec (x, RealBall.zero))
                      end
                    else Uncertified (RealBall.add prec (x, RealBall.zero))
                  end
                else Uncertified (RealBall.add prec (x, RealBall.zero))
            | _ => Uncertified (RealBall.add prec (x, RealBall.zero))
          end
      and search (iter, depth, x) =
        if not (RealBall.isFinite x) then Uncertified x
        else
          let
            val wpEff = effPrec x
            val (fx, dfx) = fJet wpEff x
            val atTol = Mag.compare (RealBall.rad x, tolMag) <> GREATER
          in
            if not (RealBall.isFinite fx) then Uncertified x
            else if not (RealBall.containsZero fx) then NoRoot
            else if Int.>= (iter, maxIters) then Uncertified (RealBall.add prec (x, RealBall.zero))
            else if not (RealBall.containsZero dfx) andalso RealBall.isFinite dfx then
              let
                val m = RealBall.fromBigFloat (RealBall.mid x)
                val (fm, _) = fJet wpEff m
                val nx = RealBall.sub wpEff (m, RealBall.divide wpEff (fm, dfx))
              in
                case RealBall.intersect wpEff (x, nx) of
                  NONE => NoRoot
                | SOME x1 =>
                    if realStrictInside (wpEff, nx, x) then
                      polishUnique (Int.+ (iter, 1), x1)
                    else if atTol then
                      let
                        val (lo, hi) = intervalBounds (wpEff, x)
                        val (fLo, _) = fJet wpEff (RealBall.fromBigFloat lo)
                        val (fHi, _) = fJet wpEff (RealBall.fromBigFloat hi)
                        val oppSign =
                          (RealBall.isPositive fLo andalso RealBall.isNegative fHi) orelse
                          (RealBall.isNegative fLo andalso RealBall.isPositive fHi)
                      in
                        if oppSign then UniqueRoot (finishReal x1)
                        else if Mag.compare (RealBall.rad x1, Mag.mul (RealBall.rad x, Mag.fromReal 0.75)) = LESS then
                          search (Int.+ (iter, 1), depth, x1)
                        else
                          Uncertified (RealBall.add prec (x1, RealBall.zero))
                      end
                    else if Mag.compare (RealBall.rad x1, Mag.mul (RealBall.rad x, Mag.fromReal 0.75)) = LESS then
                      search (Int.+ (iter, 1), depth, x1)
                    else if Int.< (depth, 24) andalso Int.> (!bisectBudget, 0) then
                      bisect (iter, depth, x1)
                    else
                      Uncertified (RealBall.add prec (x1, RealBall.zero))
              end
            else if atTol orelse Int.>= (depth, 24) orelse Int.<= (!bisectBudget, 0) then
              Uncertified (RealBall.add prec (x, RealBall.zero))
            else
              bisect (iter, depth, x)
          end
    in
      search (0, 0, bracket)
    end

  fun complexIntersect (wp : int, a : ComplexBall.t, b : ComplexBall.t) : ComplexBall.t option =
    case (RealBall.intersect wp (ComplexBall.re a, ComplexBall.re b),
          RealBall.intersect wp (ComplexBall.im a, ComplexBall.im b)) of
      (SOME r, SOME i) => SOME (ComplexBall.rect (r, i))
    | _ => NONE

  fun complexStrictInside (wp : int, inner : ComplexBall.t, outer : ComplexBall.t) : bool =
    realStrictInside (wp, ComplexBall.re inner, ComplexBall.re outer) andalso
    realStrictInside (wp, ComplexBall.im inner, ComplexBall.im outer)

  fun findRootComplex (opts : root_opts) (fJet : int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t,
                                           box : ComplexBall.t) : ComplexBall.t root_result =
    let
      val prec = #prec opts
      val () = checkPrec prec
      val tolBits = Int.max (2, Int.min (prec, #tolBits opts))
      val maxIters = Int.max (1, Int.min (maxAllowedIters, #maxIters opts))
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (Int.max (prec, tolBits), 48))
      val tolMag = Mag.from2Exp (IntInf.fromInt (Int.~ tolBits))
      val splitBudget = ref (Int.max (64, Int.* (maxIters, 8)))
      fun boxRad z = Mag.max (RealBall.rad (ComplexBall.re z), RealBall.rad (ComplexBall.im z))
      fun effPrecC z =
        let
          val bl = Int.max (BigFloat.bitLength (RealBall.mid (ComplexBall.re z)),
                            BigFloat.bitLength (RealBall.mid (ComplexBall.im z)))
        in
          Int.min (BigFloat.maxPrecBits, Int.max (wp, Int.+ (bl, 48)))
        end
      fun finishComplex z =
        let
          val r = ComplexBall.add prec (z, ComplexBall.zero)
        in
          if Mag.compare (boxRad r, tolMag) <> GREATER then r else z
        end
      fun polishKrawczyk (iter, z) =
        if Int.>= (iter, maxIters) orelse Mag.compare (boxRad z, tolMag) <> GREATER then
          UniqueRoot (finishComplex z)
        else
          let
            val wpEff = effPrecC z
            val m = midComplex z
            val (fm, dfm) = fJet wpEff m
            val (_, dfz) = fJet wpEff z
          in
            if ComplexBall.containsZero dfm orelse not (ComplexBall.isFinite fm) orelse not (ComplexBall.isFinite dfz) then
              UniqueRoot (finishComplex z)
            else
              let
                val y = ComplexBall.inv wpEff dfm
                val c = ComplexBall.sub wpEff (ComplexBall.one, ComplexBall.mul wpEff (y, dfz))
                val kz = ComplexBall.add wpEff (ComplexBall.sub wpEff (m, ComplexBall.mul wpEff (y, fm)),
                           ComplexBall.mul wpEff (c, ComplexBall.sub wpEff (z, m)))
              in
                case complexIntersect (wpEff, z, kz) of
                  NONE => UniqueRoot (finishComplex z)
                | SOME z1 =>
                    if Mag.compare (boxRad z1, boxRad z) <> LESS andalso iter >= 2 then
                      UniqueRoot (finishComplex z1)
                    else
                      polishKrawczyk (Int.+ (iter, 1), z1)
              end
          end
      fun search (iter, depth, z) =
        if not (ComplexBall.isFinite z) then Uncertified z
        else
          let
            val wpEff = effPrecC z
            val (fz, dfz) = fJet wpEff z
            val atTol = Mag.compare (boxRad z, tolMag) <> GREATER
          in
            if not (ComplexBall.isFinite fz) then Uncertified z
            else if not (ComplexBall.containsZero fz) then NoRoot
            else if Int.>= (iter, maxIters) then Uncertified (ComplexBall.add prec (z, ComplexBall.zero))
            else
              let
                val m = midComplex z
                val (fm, dfm) = fJet wpEff m
                val krawczykRes =
                  if ComplexBall.containsZero dfm orelse not (ComplexBall.isFinite fm) then NONE
                  else
                    let
                      val y = ComplexBall.inv wpEff dfm
                      val c = ComplexBall.sub wpEff (ComplexBall.one, ComplexBall.mul wpEff (y, dfz))
                      val kz = ComplexBall.add wpEff (ComplexBall.sub wpEff (m, ComplexBall.mul wpEff (y, fm)),
                                 ComplexBall.mul wpEff (c, ComplexBall.sub wpEff (z, m)))
                    in
                      SOME kz
                    end
              in
                case krawczykRes of
                  SOME kz =>
                    (case complexIntersect (wpEff, z, kz) of
                       NONE => NoRoot
                     | SOME z1 =>
                         if complexStrictInside (wpEff, kz, z) then
                           polishKrawczyk (Int.+ (iter, 1), z1)
                         else if Mag.compare (boxRad z1, Mag.mul (boxRad z, Mag.fromReal 0.75)) = LESS then
                           search (Int.+ (iter, 1), depth, z1)
                         else if atTol orelse Int.>= (depth, 10) orelse Int.<= (!splitBudget, 0) then
                           Uncertified (ComplexBall.add prec (z1, ComplexBall.zero))
                         else
                           split4 (iter, depth, z1))
                | NONE =>
                    if atTol orelse Int.>= (depth, 10) orelse Int.<= (!splitBudget, 0) then
                      Uncertified (ComplexBall.add prec (z, ComplexBall.zero))
                    else
                      split4 (iter, depth, z)
              end
          end
      and split4 (iter, depth, z) =
        if Int.<= (!splitBudget, 0) then Uncertified (ComplexBall.add prec (z, ComplexBall.zero))
        else
          let
            val () = splitBudget := Int.- (!splitBudget, 1)
            val wpEff = effPrecC z
            val (rLo, rHi) = intervalBounds (wpEff, ComplexBall.re z)
            val (iLo, iHi) = intervalBounds (wpEff, ComplexBall.im z)
            fun asymMid2 (a, b) =
              BigFloat.mul2Exp (BigFloat.add (wpEff, BigFloat.ToNearestEven,
                BigFloat.mul (wpEff, BigFloat.ToNearestEven, BigFloat.fromInt 17, a),
                BigFloat.mul (wpEff, BigFloat.ToNearestEven, BigFloat.fromInt 15, b)), IntInf.fromInt ~5)
            val rMid = asymMid2 (rLo, rHi)
            val iMid = asymMid2 (iLo, iHi)
            val rL = RealBall.fromInterval wpEff (rLo, rMid)
            val rR = RealBall.fromInterval wpEff (rMid, rHi)
            val iB = RealBall.fromInterval wpEff (iLo, iMid)
            val iT = RealBall.fromInterval wpEff (iMid, iHi)
            val quads = [ComplexBall.rect (rL, iB), ComplexBall.rect (rR, iB),
                         ComplexBall.rect (rL, iT), ComplexBall.rect (rR, iT)]
            val resList = List.map (fn q => search (Int.+ (iter, 1), Int.+ (depth, 1), q)) quads
            val nonNoRoot = List.filter (fn NoRoot => false | _ => true) resList
            fun allOverlapUnique [] = NONE
              | allOverlapUnique (UniqueRoot u0 :: rest) =
                  let
                    fun combine ([], acc) = SOME acc
                      | combine (UniqueRoot u :: rs, acc) =
                          if ComplexBall.overlaps (acc, u) then
                            let
                              val wpU = Int.max (effPrecC acc, effPrecC u)
                            in
                              combine (rs, ComplexBall.rect (RealBall.union wpU (ComplexBall.re acc, ComplexBall.re u),
                                                             RealBall.union wpU (ComplexBall.im acc, ComplexBall.im u)))
                            end
                          else NONE
                      | combine _ = NONE
                  in
                    combine (rest, u0)
                  end
              | allOverlapUnique _ = NONE
          in
            case nonNoRoot of
              [] => NoRoot
            | [single] => single
            | many =>
                (case allOverlapUnique many of
                   NONE => Uncertified (ComplexBall.add prec (z, ComplexBall.zero))
                 | SOME u =>
                     let
                       val wpU = effPrecC u
                       val pad = Mag.max (boxRad u, Mag.from2Exp (IntInf.fromInt (Int.~ (Int.min (wpU - 8, 40)))))
                       val mu = midComplex u
                       val box = ComplexBall.rect (RealBall.addError (ComplexBall.re mu, pad),
                                                   RealBall.addError (ComplexBall.im mu, pad))
                       val (fm, dfm) = fJet wpU mu
                       val (_, dfb) = fJet wpU box
                     in
                       if not (ComplexBall.containsZero dfm) andalso ComplexBall.isFinite fm andalso ComplexBall.isFinite dfb then
                         let
                           val y = ComplexBall.inv wpU dfm
                           val c = ComplexBall.sub wpU (ComplexBall.one, ComplexBall.mul wpU (y, dfb))
                           val kz = ComplexBall.add wpU (ComplexBall.sub wpU (mu, ComplexBall.mul wpU (y, fm)),
                                      ComplexBall.mul wpU (c, ComplexBall.sub wpU (box, mu)))
                         in
                           case complexIntersect (wpU, box, kz) of
                             SOME z1 =>
                               if complexStrictInside (wpU, kz, box) then polishKrawczyk (Int.+ (iter, 2), z1)
                               else Uncertified (ComplexBall.add prec (z, ComplexBall.zero))
                           | NONE => Uncertified (ComplexBall.add prec (z, ComplexBall.zero))
                         end
                       else Uncertified (ComplexBall.add prec (z, ComplexBall.zero))
                     end)
          end
    in
      search (0, 0, box)
    end

  fun refinePolyRootReal (opts : root_opts) (coeffs : Rational.t list, bracket : RealBall.t) : RealBall.t root_result =
    let
      val prec = #prec opts
      val () = checkPrec prec
    in
      if List.null coeffs then Uncertified bracket
      else
        let
          fun fJet wp x =
            let
              val s = BallSeries.realFromList (List.map (RealBall.fromRational wp) coeffs)
            in
              BallSeries.realEvalDeriv wp (s, x)
            end
        in
          findRootReal opts (fJet, bracket)
        end
    end

  fun refinePolyRootComplex (opts : root_opts) (coeffs : Rational.t list, box : ComplexBall.t) : ComplexBall.t root_result =
    let
      val prec = #prec opts
      val () = checkPrec prec
    in
      if List.null coeffs then Uncertified box
      else
        let
          fun fJet wp z =
            let
              val s = BallSeries.complexFromList (List.map (ComplexBall.fromRational wp) coeffs)
            in
              BallSeries.complexEvalDeriv wp (s, z)
            end
        in
          findRootComplex opts (fJet, box)
        end
    end

  (* ---- Exact Rational Polynomial Squarefree Sturm Real Root Isolation ---- *)

  type zpoly = IntInf.int list

  fun gcdZ (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun loop (x, y) = if y = z0 then x else loop (y, IntInf.rem (x, y))
    in
      loop (IntInf.abs a, IntInf.abs b)
    end

  fun lcmZ (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = z0 orelse b = z0 then z0
    else IntInf.* (IntInf.quot (IntInf.abs a, gcdZ (a, b)), IntInf.abs b)

  fun trimZ (p : zpoly) : zpoly =
    let
      fun revTrim [] = []
        | revTrim (c :: cs) = if c = z0 then revTrim cs else List.rev (c :: cs)
    in
      revTrim (List.rev p)
    end

  fun degZ (p : zpoly) : int = Int.- (List.length p, 1)

  fun leadZ (p : zpoly) : IntInf.int =
    case List.rev p of
      [] => z0
    | c :: _ => c

  fun contentZ (p : zpoly) : IntInf.int =
    List.foldl gcdZ z0 p

  fun primitiveZ (p : zpoly) : zpoly =
    let
      val q = trimZ p
    in
      case q of
        [] => []
      | _ =>
          let
            val g = contentZ q
          in
            if g = z0 orelse g = z1 then q
            else List.map (fn c => IntInf.quot (c, g)) q
          end
    end

  fun negZ (p : zpoly) : zpoly = List.map IntInf.~ p

  fun subZ (a : zpoly, b : zpoly) : zpoly =
    let
      fun loop ([], []) = []
        | loop (x :: xs, []) = x :: xs
        | loop ([], y :: ys) = IntInf.~ y :: loop ([], ys)
        | loop (x :: xs, y :: ys) = IntInf.- (x, y) :: loop (xs, ys)
    in
      trimZ (loop (a, b))
    end

  fun scaleShiftZ (c : IntInf.int, shift : int, p : zpoly) : zpoly =
    if c = z0 orelse List.null p then []
    else List.tabulate (shift, fn _ => z0) @ List.map (fn a => IntInf.* (c, a)) p

  (* Exact pseudo-remainder scaling by |lead(b)|^(deg(a)-deg(b)+1) > 0 so Sturm sign AND subresultant divisibility hold *)
  fun posPseudoRemZ (aIn : zpoly, bIn : zpoly) : zpoly =
    let
      val a0 = trimZ aIn
      val b = trimZ bIn
      val db = degZ b
      val lb = leadZ b
      val absLb = IntInf.abs lb
      val sgnLb = if IntInf.< (lb, z0) then IntInf.~ z1 else z1
      fun loop (k, a) =
        let
          val a' = trimZ a
        in
          if List.null a' orelse Int.< (k, db) then a'
          else
            let
              val da = degZ a'
              val aScaled = List.map (fn c => IntInf.* (absLb, c)) a'
              val aNext =
                if da = k then
                  let
                    val la = leadZ a'
                    val shift = Int.- (k, db)
                    val bSub = scaleShiftZ (IntInf.* (sgnLb, la), shift, b)
                  in
                    subZ (aScaled, bSub)
                  end
                else
                  aScaled
            in
              loop (Int.- (k, 1), aNext)
            end
        end
    in
      if List.null a0 orelse Int.< (degZ a0, db) then a0
      else loop (degZ a0, a0)
    end

  (* Sign-preserving Collins subresultant PRS step: divides r by positive g * h^d *)
  fun subresNextZ (u : zpoly, v : zpoly, g : IntInf.int, h : IntInf.int, negate : bool) : zpoly * IntInf.int * IntInf.int =
    let
      val d = Int.- (degZ u, degZ v)
      val r0 = posPseudoRemZ (u, v)
      val rSigned = if negate then negZ r0 else r0
    in
      case rSigned of
        [] => ([], g, h)
      | _ =>
          let
            val beta = IntInf.* (g, IntInf.pow (h, d))
            val rNext =
              trimZ (if beta = z1 then rSigned
                     else List.map (fn c => IntInf.quot (c, beta)) rSigned)
            val absLv = IntInf.abs (leadZ v)
            val hNext =
              if d = 0 then h
              else if d = 1 then absLv
              else IntInf.quot (IntInf.pow (absLv, d), IntInf.pow (h, Int.- (d, 1)))
          in
            (rNext, absLv, hNext)
          end
    end

  fun polyGcdZ (aIn : zpoly, bIn : zpoly) : zpoly =
    let
      val a0 = primitiveZ aIn
      val b0 = primitiveZ bIn
      val (u0, v0) = if Int.< (degZ a0, degZ b0) then (b0, a0) else (a0, b0)
      fun loop (u, v, g, h) =
        if List.null v then primitiveZ u
        else
          let
            val (rNext, gNext, hNext) = subresNextZ (u, v, g, h, false)
          in
            loop (v, rNext, gNext, hNext)
          end
      val p = loop (u0, v0, z1, z1)
    in
      if IntInf.< (leadZ p, z0) then negZ p else p
    end

  fun derivZ (p : zpoly) : zpoly =
    case p of
      [] => []
    | _ :: cs =>
        let
          fun loop (_, []) = []
            | loop (k, c :: rest) = IntInf.* (IntInf.fromInt k, c) :: loop (Int.+ (k, 1), rest)
        in
          trimZ (loop (1, cs))
        end

  fun buildSubresSturm (p : zpoly) : zpoly list =
    if Int.<= (degZ p, 0) then []
    else if degZ p = 1 then [p, primitiveZ (derivZ p)]
    else
      let
        val dp = primitiveZ (derivZ p)
        fun loop (u, v, g, h, acc) =
          let
            val (rNext, gNext, hNext) = subresNextZ (u, v, g, h, true)
          in
            case rNext of
              [] => List.rev (v :: acc)
            | _ => loop (v, rNext, gNext, hNext, v :: acc)
          end
      in
        loop (p, dp, z1, z1, [p])
      end

  (* Exact polynomial quotient a / b in Z[x] when b | a in Q[x] (scale a by positive content if needed) *)
  fun exactDivQasZ (aIn : zpoly, bIn : zpoly) : zpoly =
    let
      val b = primitiveZ bIn
      val db = degZ b
      val lb = leadZ b
      val absLb = IntInf.abs lb
      fun loop (a, qAcc) =
        let
          val a' = trimZ a
          val da = degZ a'
        in
          if List.null a' then primitiveZ qAcc
          else if Int.< (da, db) then primitiveZ qAcc
          else
            let
              val la = leadZ a'
              val shift = Int.- (da, db)
              val factor = if IntInf.rem (la, lb) = z0 then z1 else absLb
              val qCoeff = IntInf.quot (IntInf.* (factor, la), lb)
              val aScaled = if factor = z1 then a' else List.map (fn c => IntInf.* (factor, c)) a'
              val qScaled = if factor = z1 then qAcc else List.map (fn c => IntInf.* (factor, c)) qAcc
              val aNext = subZ (aScaled, scaleShiftZ (qCoeff, shift, b))
              val qNext =
                let
                  val term = scaleShiftZ (qCoeff, shift, [z1])
                in
                  subZ (qScaled, negZ term)
                end
            in
              loop (aNext, qNext)
            end
        end
    in
      loop (primitiveZ aIn, [])
    end

  fun ratListToZPoly (cs : Rational.t list) : zpoly =
    let
      val lcmDen = List.foldl (fn (q, acc) => lcmZ (Rational.den q, acc)) z1 cs
      val scaled = List.map (fn q => IntInf.* (Rational.num q, IntInf.quot (lcmDen, Rational.den q))) cs
      val p = primitiveZ scaled
    in
      if IntInf.< (leadZ p, z0) then negZ p else p
    end

  (* Evaluate sign of Z[x] poly at dyadic num / 2^shift using exact integer Horner *)
  fun evalDyadicZ (p : zpoly, num : IntInf.int, shift : int) : IntInf.int =
    let
      val d = degZ p
      val pow2 = IntInf.pow (z2, shift)
      val revP = List.rev p
      fun loop (acc, p2, []) = acc
        | loop (acc, p2, c :: cs) =
            let
              val nextAcc = IntInf.+ (IntInf.* (acc, num), IntInf.* (c, p2))
              val nextP2 = if List.null cs then p2 else IntInf.* (p2, pow2)
            in
              loop (nextAcc, nextP2, cs)
            end
      val _ = d
    in
      case revP of
        [] => z0
      | c :: cs => loop (c, pow2, cs)
    end

  fun signInf (n : IntInf.int) : int =
    case IntInf.compare (n, z0) of
      GREATER => 1
    | LESS => ~1
    | EQUAL => 0

  fun countVariations (signs : int list) : int =
    let
      fun loop (_, [], cnt) = cnt
        | loop (prev, s :: rest, cnt) =
            if s = 0 then loop (prev, rest, cnt)
            else if prev = 0 then loop (s, rest, cnt)
            else if prev <> s then loop (s, rest, Int.+ (cnt, 1))
            else loop (s, rest, cnt)
    in
      loop (0, signs, 0)
    end

  fun isolateRealPolyRoots (prec : int) (coeffs : Rational.t list) : RealBall.t list =
    let
      val () = checkPrec prec
      val p0 = ratListToZPoly coeffs
    in
      if Int.<= (degZ p0, 0) then []
      else
        let
          (* Extract x = 0 root if constant term is 0 *)
          fun stripZero (k, p) =
            case p of
              c :: cs => if c = z0 then stripZero (true, cs) else (k, p)
            | [] => (k, [])
          val (hasZero, pNz) = stripZero (false, p0)
          val pSf0 =
            if Int.<= (degZ pNz, 1) then primitiveZ pNz
            else exactDivQasZ (pNz, polyGcdZ (pNz, derivZ pNz))
          val pSf = if IntInf.< (leadZ pSf0, z0) then negZ pSf0 else pSf0
          val sturm = buildSubresSturm pSf
          (* Cauchy power-of-2 bound B such that all roots lie strictly in (-2^B, 2^B) *)
          val boundExp =
            let
              val lc = IntInf.abs (leadZ pSf)
              val maxC = List.foldl (fn (c, m) => IntInf.max (m, IntInf.abs c)) z0 pSf
              val ratio = IntInf.+ (IntInf.quot (maxC, lc), z2)
            in
              Int.+ (IntInf.log2 ratio, 1)
            end
          val bInt = IntInf.pow (z2, boundExp)
          fun sturmVarsAt (num : IntInf.int, shift : int) : int =
            countVariations (List.map (fn sp => signInf (evalDyadicZ (sp, num, shift))) sturm)
          (* Exact dyadic representation: num * 2^(-shift) *)
          fun isolate (poly : zpoly, st : zpoly list, lNum : IntInf.int, rNum : IntInf.int, sh : int)
              : RealBall.t list =
            let
              fun sv (n, s) = countVariations (List.map (fn sp => signInf (evalDyadicZ (sp, n, s))) st)
              val vL = sv (lNum, sh)
              val vR = sv (rNum, sh)
              val nRoots = Int.- (vL, vR)
            in
              if Int.<= (nRoots, 0) then []
              else if nRoots = 1 then
                let
                  val loB = BigFloat.fromManExp (lNum, IntInf.fromInt (Int.~ sh))
                  val hiB = BigFloat.fromManExp (rNum, IntInf.fromInt (Int.~ sh))
                  val bracket = RealBall.fromInterval (Int.max (prec, 64)) (loB, hiB)
                  val fJet =
                    fn wp => fn x =>
                      let
                        val s = BallSeries.realFromList (List.map (RealBall.fromIntInf) poly)
                      in
                        BallSeries.realEvalDeriv wp (s, x)
                      end
                  val opts = {prec = prec, tolBits = Int.max (prec, 64), maxIters = 128}
                in
                  case findRootReal opts (fJet, bracket) of
                    UniqueRoot b => [b]
                  | Uncertified b => [b]
                  | NoRoot => [RealBall.add prec (bracket, RealBall.zero)]
                end
              else
                let
                  val sh1 = Int.+ (sh, 1)
                  val l2 = IntInf.* (lNum, z2)
                  val r2 = IntInf.* (rNum, z2)
                  val m2 = IntInf.+ (lNum, rNum)
                  val valM = evalDyadicZ (poly, m2, sh1)
                in
                  if valM = z0 then
                    (* Exact dyadic root at m2 * 2^(-sh1): divide out linear factor (2^sh1 * x - m2) *)
                    let
                      val powSh = IntInf.pow (z2, sh1)
                      val lin = [IntInf.~ m2, powSh]
                      val qPoly = exactDivQasZ (poly, lin)
                      val qPolyPos = if IntInf.< (leadZ qPoly, z0) then negZ qPoly else qPoly
                      val qSt = buildSubresSturm qPolyPos
                      val rootMid = RealBall.fromBigFloat (BigFloat.fromManExp (m2, IntInf.fromInt (Int.~ sh1)))
                    in
                      if Int.<= (degZ qPolyPos, 0) then [rootMid]
                      else
                        isolate (qPolyPos, qSt, l2, m2, sh1) @
                        [RealBall.add prec (rootMid, RealBall.zero)] @
                        isolate (qPolyPos, qSt, m2, r2, sh1)
                    end
                  else
                    isolate (poly, st, l2, m2, sh1) @ isolate (poly, st, m2, r2, sh1)
                end
            end
          val nzRoots =
            if Int.<= (degZ pSf, 0) then []
            else if degZ pSf = 1 then
              case pSf of
                [a0, a1] => [RealBall.fromRational prec (Rational.make (IntInf.~ a0, a1))]
              | _ => []
            else
              isolate (pSf, sturm, IntInf.~ bInt, bInt, 0)
          val _ = sturmVarsAt
          fun insertZero [] = if hasZero then [RealBall.zero] else []
            | insertZero (r :: rs) =
                if hasZero andalso RealBall.isPositive r then RealBall.zero :: r :: rs
                else r :: insertZero rs
          val allRoots =
            if not hasZero then nzRoots
            else insertZero nzRoots
        in
          allRoots
        end
    end
end
