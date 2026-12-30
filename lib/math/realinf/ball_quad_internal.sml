(* Internal shared Gauss-Legendre and ball-magnitude helpers for BallCalc and
   BallAnalysis (not exported). *)

structure BallQuadInternal =
struct
  fun checkPrec (oper : string, prec : int) : unit =
    if Int.<= (prec, 0) then
      MathError.raiseError (MathError.Precision, oper, "precision must be positive")
    else if Int.> (prec, BigFloat.maxPrecBits) then
      MathError.raiseError (MathError.Budget, oper, "precision exceeds BigFloat.maxPrecBits")
    else
      ()

  fun realMagUpper (x : RealBall.t) : Mag.t =
    Mag.add (BigFloat.magUpper (RealBall.mid x), RealBall.rad x)

  fun realMagLower (x : RealBall.t) : Mag.t =
    Mag.subLower (BigFloat.magLower (RealBall.mid x), RealBall.rad x)

  fun complexMagUpper (z : ComplexBall.t) : Mag.t =
    Mag.sqrt (Mag.add (Mag.sqr (realMagUpper (ComplexBall.re z)),
                       Mag.sqr (realMagUpper (ComplexBall.im z))))

  fun midComplex (z : ComplexBall.t) : ComplexBall.t =
    ComplexBall.rect (RealBall.fromBigFloat (RealBall.mid (ComplexBall.re z)),
                      RealBall.fromBigFloat (RealBall.mid (ComplexBall.im z)))

  (* ---- Gauss-Legendre Nodes & Weights (Newton + Interval Newton Certification) ---- *)

  fun legendrePAndDeriv (wp : int, n : int, x : RealBall.t) : RealBall.t * RealBall.t =
    if n = 0 then (RealBall.one, RealBall.zero)
    else if n = 1 then (x, RealBall.one)
    else
      let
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
    if Int.< (n, 1) then
      MathError.raiseError (MathError.Domain, "BallQuadInternal.computeGaussLegendre",
        "order n must be positive")
    else
    let
      val glWp = Int.min (BigFloat.maxPrecBits, Int.+ (wp, Int.+ (Int.* (3, n), 48)))
      val halfN = Int.quot (n, 2)
      val arr = Array.array (n, (RealBall.zero, RealBall.zero))
      val piR = 3.14159265358979323846
      val rn = Real.fromInt n
      val twoBall = RealBall.fromInt 2
      fun solveRoot j =
        let
          val theta = piR * (4.0 * Real.fromInt (Int.+ (j, 1)) - 1.0) / (4.0 * rn + 2.0)
          val s = Math.sin theta
          val x0R = (1.0 - (rn - 1.0) / (8.0 * rn * rn * rn)
                    - (39.0 - 28.0 / (s * s)) / (384.0 * rn * rn * rn * rn)) * Math.cos theta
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
                  if Mag.compare (realMagUpper step, halfThresh) = LESS andalso Int.>= (iter, 2) then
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
          val (pMid, _) = legendrePAndDeriv (glWp, n, xApprox)
          (* Rigorous interval Newton certification: require N(X) subseteq X (radCert <= radCand) *)
          fun certifyRoot (tries, radCand) =
            let
              val xCand = RealBall.addError (xApprox, radCand)
              val (_, dpCand) = legendrePAndDeriv (glWp, n, xCand)
              val radCert = realMagUpper (RealBall.divide glWp (pMid, dpCand))
            in
              if Mag.isFinite radCert andalso Mag.compare (radCert, radCand) <> GREATER then
                RealBall.addError (xApprox, radCert)
              else if Int.>= (tries, 6) then
                RealBall.indeterminate
              else
                let
                  val nextRad =
                    if Mag.isFinite radCert then Mag.mul2Exp (radCert, IntInf.fromInt 1)
                    else Mag.mul2Exp (radCand, IntInf.fromInt 8)
                in
                  certifyRoot (Int.+ (tries, 1), nextRad)
                end
            end
          val xGl = certifyRoot (0, Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 16)))))
          val xCert = RealBall.add wp (xGl, RealBall.zero)
          val (_, dpCert) = legendrePAndDeriv (glWp, n, xGl)
          val oneMinusX2 = RealBall.sub glWp (RealBall.one, RealBall.sqr glWp xGl)
          val wCertGl = RealBall.divide glWp (twoBall, RealBall.mul glWp (oneMinusX2, RealBall.sqr glWp dpCert))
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
            val w0 = RealBall.add wp (RealBall.divide glWp (twoBall, RealBall.sqr glWp dp0), RealBall.zero)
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

  fun evalGaussRule (wp : int, nw : (RealBall.t * RealBall.t) vector,
                     f : int -> ComplexBall.t -> ComplexBall.t,
                     a : ComplexBall.t, b : ComplexBall.t) : ComplexBall.t =
    let
      val c = ComplexBall.mul2Exp (ComplexBall.add wp (a, b), IntInf.fromInt ~1)
      val h = ComplexBall.mul2Exp (ComplexBall.sub wp (b, a), IntInf.fromInt ~1)
      val n = Vector.length nw
      fun loop (j, acc) =
        if Int.>= (j, n) then acc
        else
          let
            val (xj, wj) = Vector.sub (nw, j)
            val z = ComplexBall.add wp (c, ComplexBall.scale wp (xj, h))
            val term = ComplexBall.scale wp (wj, f wp z)
          in
            loop (Int.+ (j, 1), ComplexBall.add wp (acc, term))
          end
    in
      ComplexBall.mul wp (h, loop (0, ComplexBall.zero))
    end
end
