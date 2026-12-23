(* High-precision certified mathematical constants computed via binary splitting
   and Brent-McMillan algorithms with monotonic precision caching
   (docs/plans/lib/realinf.md, Section 4). *)

structure RealConst :> REAL_CONST =
struct
  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z4 : IntInf.int = IntInf.fromInt 4

  type cache_slot = (int * RealBall.t) option ref

  val cachePi : cache_slot = ref NONE
  val cacheTau : cache_slot = ref NONE
  val cacheHalfPi : cache_slot = ref NONE
  val cacheE : cache_slot = ref NONE
  val cacheLn2 : cache_slot = ref NONE
  val cacheLn10 : cache_slot = ref NONE
  val cacheEulerGamma : cache_slot = ref NONE
  val cacheCatalan : cache_slot = ref NONE
  val cacheApery : cache_slot = ref NONE
  val cacheGoldenRatio : cache_slot = ref NONE
  val cacheSqrt2 : cache_slot = ref NONE
  val cacheSqrtPi : cache_slot = ref NONE
  val cacheLnPi : cache_slot = ref NONE
  val cacheGlaisher : cache_slot = ref NONE
  val cacheKhinchin : cache_slot = ref NONE

  fun checkPrec (prec : int) : unit =
    ignore (BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero))

  fun makeCached (slot : cache_slot) (compute : int -> RealBall.t) (prec : int) : RealBall.t =
    let
      val () = checkPrec prec
    in
      case !slot of
        SOME (cPrec, cBall) =>
          if Int.>= (cPrec, prec) then RealBall.add prec (cBall, RealBall.zero)
          else
            let
              val target = Int.min (BigFloat.maxPrecBits, Int.max (prec, Int.* (2, cPrec)))
              val b = compute target
              val () = slot := SOME (target, b)
            in
              RealBall.add prec (b, RealBall.zero)
            end
      | NONE =>
          let
            val b = compute prec
            val () = slot := SOME (prec, b)
          in
            RealBall.add prec (b, RealBall.zero)
          end
    end

  fun cachedPrec (name : string) : int =
    let
      fun get slot = case !slot of SOME (p, _) => p | NONE => 0
    in
      case name of
        "pi" => get cachePi
      | "tau" => get cacheTau
      | "halfPi" => get cacheHalfPi
      | "e" => get cacheE
      | "ln2" => get cacheLn2
      | "ln10" => get cacheLn10
      | "eulerGamma" => get cacheEulerGamma
      | "catalan" => get cacheCatalan
      | "apery" => get cacheApery
      | "goldenRatio" => get cacheGoldenRatio
      | "sqrt2" => get cacheSqrt2
      | "sqrtPi" => get cacheSqrtPi
      | "lnPi" => get cacheLnPi
      | "glaisher" => get cacheGlaisher
      | "khinchin" => get cacheKhinchin
      | _ => 0
    end

  fun clearCache () : unit =
    (cachePi := NONE;
     cacheTau := NONE;
     cacheHalfPi := NONE;
     cacheE := NONE;
     cacheLn2 := NONE;
     cacheLn10 := NONE;
     cacheEulerGamma := NONE;
     cacheCatalan := NONE;
     cacheApery := NONE;
     cacheGoldenRatio := NONE;
     cacheSqrt2 := NONE;
     cacheSqrtPi := NONE;
     cacheLnPi := NONE;
     cacheGlaisher := NONE;
     cacheKhinchin := NONE)

  (* ---- Chudnovsky binary splitting for pi ---- *)

  val chudA : IntInf.int = IntInf.fromInt 13591409
  val chudB : IntInf.int = IntInf.fromInt 545140134
  val chudC3 : IntInf.int =
    case IntInf.fromString "10939058860032000" of
      SOME v => v
    | NONE => raise Fail "RealConst: bad constant"

  fun bsChudnovsky (a : int, b : int) : IntInf.int * IntInf.int * IntInf.int =
    if Int.- (b, a) = 1 then
      if a = 0 then (z1, z1, chudA)
      else
        let
          val k = IntInf.fromInt a
          val k6 = IntInf.* (IntInf.fromInt 6, k)
          val k2 = IntInf.* (z2, k)
          val f1 = IntInf.- (k6, IntInf.fromInt 5)
          val f2 = IntInf.- (k2, z1)
          val f3 = IntInf.- (k6, z1)
          val p = IntInf.~ (IntInf.* (IntInf.* (f1, f2), f3))
          val q = IntInf.* (IntInf.* (IntInf.* (k, k), k), chudC3)
          val t = IntInf.* (p, IntInf.+ (chudA, IntInf.* (chudB, k)))
        in
          (p, q, t)
        end
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
        val (pL, qL, tL) = bsChudnovsky (a, m)
        val (pR, qR, tR) = bsChudnovsky (m, b)
      in
        (IntInf.* (pL, pR), IntInf.* (qL, qR), IntInf.+ (IntInf.* (tL, qR), IntInf.* (pL, tR)))
      end

  fun computePi (prec : int) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
      val n = Int.+ (Int.quot (Int.+ (prec, 32), 47), 2)
      val (_, q, t) = bsChudnovsky (0, n)
      val tailExp = IntInf.fromInt (Int.- (25, Int.* (47, n)))
      val den0 = RealBall.divide pw (RealBall.fromIntInf t, RealBall.fromIntInf q)
      val den = RealBall.addError2Exp (den0, tailExp)
      val num = RealBall.mul pw (RealBall.fromInt 426880, RealBall.sqrt pw (RealBall.fromInt 10005))
    in
      RealBall.divide prec (num, den)
    end

  val pi : int -> RealBall.t = makeCached cachePi computePi

  fun computeTau (prec : int) : RealBall.t =
    RealBall.mul2Exp (pi prec, z1)

  fun computeHalfPi (prec : int) : RealBall.t =
    RealBall.mul2Exp (pi prec, IntInf.~ z1)

  val tau : int -> RealBall.t = makeCached cacheTau computeTau
  val halfPi : int -> RealBall.t = makeCached cacheHalfPi computeHalfPi

  (* ---- Binary splitting for e = sum 1/k! ---- *)

  fun bsExp1 (a : int, b : int) : IntInf.int * IntInf.int =
    if Int.- (b, a) = 1 then
      let val q = if a = 0 then z1 else IntInf.fromInt a
      in (q, z1) end
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
        val (qL, tL) = bsExp1 (a, m)
        val (qR, tR) = bsExp1 (m, b)
      in
        (IntInf.* (qL, qR), IntInf.+ (IntInf.* (tL, qR), tR))
      end

  fun chooseExpTerms (targetBits : int) : int =
    (* Find N >= 2 such that log2(N!) >= targetBits *)
    let
      fun loop (k, accBits) =
        if Real.>= (accBits, Real.fromInt targetBits) then k
        else loop (Int.+ (k, 1), accBits + Math.ln (Real.fromInt k) / Math.ln 2.0)
    in
      loop (2, 0.0)
    end

  fun computeE (prec : int) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
      val n = chooseExpTerms (Int.+ (prec, 36))
      val (q, t) = bsExp1 (0, n)
      val ratio = RealBall.divide pw (RealBall.fromIntInf t, RealBall.fromIntInf q)
      val nFactLo = Mag.mulLower (Mag.fromInt n, Mag.fromIntInfLower q)
      val tailErr = Mag.divide (Mag.fromInt 2, nFactLo)
    in
      RealBall.add prec (RealBall.addError (ratio, tailErr), RealBall.zero)
    end

  val e : int -> RealBall.t = makeCached cacheE computeE

  (* ---- Binary splitting for atanh(1 / q) -> ln2 and ln10 ---- *)

  (* Binary splitting for sum_{k=a}^{b-1} 1 / ((2k + 1) * q2^k) = T / (B * Q). *)
  fun bsAtanhInv (q2 : IntInf.int) (a : int, b : int) : IntInf.int * IntInf.int * IntInf.int =
    if Int.- (b, a) = 1 then
      let
        val q = if a = 0 then z1 else q2
        val br = IntInf.fromInt (Int.+ (Int.* (2, a), 1))
      in
        (q, br, z1)
      end
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
        val (qL, bL, tL) = bsAtanhInv q2 (a, m)
        val (qR, bR, tR) = bsAtanhInv q2 (m, b)
        val q = IntInf.* (qL, qR)
        val br = IntInf.* (bL, bR)
        val t = IntInf.+ (IntInf.* (IntInf.* (bR, qR), tL), IntInf.* (bL, tR))
      in
        (q, br, t)
      end

  fun atanhRecip (pw : int, qInt : int) : RealBall.t =
    let
      val q = IntInf.fromInt qInt
      val q2 = IntInf.* (q, q)
      val bitsPerTerm = 2.0 * Math.ln (Real.fromInt qInt) / Math.ln 2.0
      val n = Int.+ (Real.ceil (Real.fromInt (Int.+ (pw, 32)) / bitsPerTerm), 2)
      val (qProd, bProd, tProd) = bsAtanhInv q2 (0, n)
      val den = IntInf.* (IntInf.* (q, bProd), qProd)
      val approx = RealBall.divide pw (RealBall.fromIntInf tProd, RealBall.fromIntInf den)
      (* Tail <= 1 / ((2N + 1) * q^(2N + 1) * (1 - 1/q^2)). Since qProd = q^(2*(N-1)),
         q^(2N + 1) = q^3 * qProd. *)
      val q3 = IntInf.* (q2, q)
      val qPow2N1Lo = Mag.mulLower (Mag.fromIntInfLower q3, Mag.fromIntInfLower qProd)
      val factorLo = Mag.subLower (Mag.one, Mag.inv (Mag.fromIntInfLower q2))
      val denomLo = Mag.mulLower (Mag.mulLower (Mag.fromInt (Int.+ (Int.* (2, n), 1)), qPow2N1Lo), factorLo)
      val tailErr = Mag.inv denomLo
    in
      RealBall.addError (approx, tailErr)
    end

  fun computeLn2 (prec : int) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
      val t1 = RealBall.mul pw (RealBall.fromInt 18, atanhRecip (pw, 26))
      val t2 = RealBall.mul pw (RealBall.fromInt 2, atanhRecip (pw, 4801))
      val t3 = RealBall.mul pw (RealBall.fromInt 8, atanhRecip (pw, 8749))
    in
      RealBall.add prec (RealBall.sub pw (t1, t2), t3)
    end

  fun computeLn10 (prec : int) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
      val t1 = RealBall.mul pw (RealBall.fromInt 46, atanhRecip (pw, 31))
      val t2 = RealBall.mul pw (RealBall.fromInt 34, atanhRecip (pw, 49))
      val t3 = RealBall.mul pw (RealBall.fromInt 20, atanhRecip (pw, 161))
    in
      RealBall.add prec (RealBall.add pw (t1, t2), t3)
    end

  val ln2 : int -> RealBall.t = makeCached cacheLn2 computeLn2
  val ln10 : int -> RealBall.t = makeCached cacheLn10 computeLn10

  (* ---- Internal certified lnBall & expBall for M3 constants ---- *)

  (* Certified ln(x) for positive finite RealBall x. *)
  fun lnBall (prec : int, x : RealBall.t) : RealBall.t =
    if not (RealBall.isPositive x) then RealBall.indeterminate
    else
      let
        val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
        val m = RealBall.mid x
        val {man, exp} = valOf (BigFloat.toManExp m)
        val b = Int.+ (IntInf.log2 man, 1)
        val top = IntInf.+ (exp, IntInf.fromInt (Int.- (b, 1)))
        (* Scale u = x * 2^(-top) so midpoint(u) is in [1, 2). *)
        val u0 = RealBall.mul2Exp (x, IntInf.~ top)
        (* Halve argument via square roots r = 12 times so |u - 1| <= 2^-11. *)
        val r = 12
        fun sqrtLoop (0, u) = u
          | sqrtLoop (k, u) = sqrtLoop (Int.- (k, 1), RealBall.sqrt pw u)
        val u = sqrtLoop (r, u0)
        (* v = (u - 1) / (u + 1), |v| < 2^-11, ln(u) = 2 * sum_{j>=0} v^(2j+1)/(2j+1). *)
        val v = RealBall.divide pw (RealBall.sub pw (u, RealBall.one), RealBall.add pw (u, RealBall.one))
        val v2 = RealBall.sqr pw v
        val terms = Int.+ (Int.quot (pw, 20), 4)
        fun sumAtanh (j, power, acc) =
          if Int.>= (j, terms) then
            let
              val pMag = Mag.add (BigFloat.magUpper (RealBall.mid power), RealBall.rad power)
              val v2Mag = Mag.add (BigFloat.magUpper (RealBall.mid v2), RealBall.rad v2)
              val geom = Mag.divide (pMag, Mag.subLower (Mag.one, v2Mag))
              val tail = Mag.divide (geom, Mag.fromInt (Int.+ (Int.* (2, j), 1)))
            in
              RealBall.addError (acc, tail)
            end
          else
            let
              val term = RealBall.divide pw (power, RealBall.fromInt (Int.+ (Int.* (2, j), 1)))
            in
              sumAtanh (Int.+ (j, 1), RealBall.mul pw (power, v2), RealBall.add pw (acc, term))
            end
        val lnU = RealBall.mul2Exp (sumAtanh (0, v, RealBall.zero), IntInf.fromInt (Int.+ (r, 1)))
        val kTerm =
          if IntInf.compare (top, z0) = EQUAL then RealBall.zero
          else RealBall.mul pw (RealBall.fromIntInf top, ln2 pw)
      in
        RealBall.add prec (kTerm, lnU)
      end

  (* Certified exp(x) for small finite RealBall x (|mid x| <= 4). *)
  fun expSmallBall (prec : int, x : RealBall.t) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
      val mx = RealBall.mid x
      val rx = RealBall.rad x
      val r = 14
      val t = RealBall.mul2Exp (RealBall.fromBigFloat mx, IntInf.fromInt (Int.~ r))
      (* |t| <= 4 * 2^-14 = 2^-12 *)
      val terms = Int.+ (Int.quot (pw, 12), 8)
      fun sumExp (k, term, acc) =
        if Int.>= (k, terms) then
          let
            val tMag = Mag.add (BigFloat.magUpper (RealBall.mid term), RealBall.rad term)
            val ratio = Mag.divide (BigFloat.magUpper (RealBall.mid t), Mag.fromInt k)
            val tail = Mag.divide (tMag, Mag.subLower (Mag.one, ratio))
          in
            RealBall.addError (acc, tail)
          end
        else
          let
            val nextTerm = RealBall.divide pw (RealBall.mul pw (term, t), RealBall.fromInt k)
          in
            sumExp (Int.+ (k, 1), nextTerm, RealBall.add pw (acc, nextTerm))
          end
      val expT = sumExp (1, RealBall.one, RealBall.one)
      fun sqrLoop (0, v) = v
        | sqrLoop (k, v) = sqrLoop (Int.- (k, 1), RealBall.sqr pw v)
      val expMid = sqrLoop (r, expT)
      val expMidMag = Mag.add (BigFloat.magUpper (RealBall.mid expMid), RealBall.rad expMid)
      val propErr = Mag.mul (expMidMag, Mag.expm1 rx)
    in
      RealBall.add prec (RealBall.addError (expMid, propErr), RealBall.zero)
    end

  (* ---- Brent-McMillan binary splitting for Euler-Mascheroni gamma ---- *)

  (* Returns (P, Q, C, D, T, U) on [a, b). *)
  fun bsBrentMcMillan (n2 : IntInf.int) (a : int, b : int)
      : IntInf.int * IntInf.int * IntInf.int * IntInf.int * IntInf.int * IntInf.int =
    if Int.- (b, a) = 1 then
      if a = 0 then (z1, z1, z0, z1, z1, z0)
      else
        let
          val k = IntInf.fromInt a
          val k2 = IntInf.* (k, k)
        in
          (n2, k2, z1, k, n2, n2)
        end
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
        val (pL, qL, cL, dL, tL, uL) = bsBrentMcMillan n2 (a, m)
        val (pR, qR, cR, dR, tR, uR) = bsBrentMcMillan n2 (m, b)
        val p = IntInf.* (pL, pR)
        val q = IntInf.* (qL, qR)
        val d = IntInf.* (dL, dR)
        val c = IntInf.+ (IntInf.* (cL, dR), IntInf.* (dL, cR))
        val t = IntInf.+ (IntInf.* (tL, qR), IntInf.* (pL, tR))
        val u = IntInf.+ (IntInf.* (IntInf.* (uL, qR), dR),
                  IntInf.+ (IntInf.* (IntInf.* (IntInf.* (pL, cL), tR), dR),
                            IntInf.* (IntInf.* (pL, dL), uR)))
      in
        (p, q, c, d, t, u)
      end

  fun computeEulerGamma (prec : int) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
      (* n = ceil(0.25 * (prec + 32) * ln 2 + 4) *)
      val n = Int.+ (Real.ceil (0.25 * Real.fromInt (Int.+ (prec, 32)) * Math.ln 2.0), 4)
      val kLim = Int.+ (Real.ceil (3.5911215 * Real.fromInt n), 12)
      val nInf = IntInf.fromInt n
      val n2 = IntInf.* (nInf, nInf)
      val (p, q, _, d, t, u) = bsBrentMcMillan n2 (0, kLim)
      (* S0 = U / (Q * D), I0 = T / Q, so S0 / I0 = U / (T * D). *)
      val ratio = RealBall.divide pw (RealBall.fromIntInf u, RealBall.fromIntInf (IntInf.* (t, d)))
      val lnN = lnBall (pw, RealBall.fromInt n)
      val gamma0 = RealBall.sub pw (ratio, lnN)
      (* Tail + Bessel K0(2n)/I0(2n) bound: < 4 * exp(-4n) + 4 * kLim * P / T *)
      val kesselBound = Mag.mul (Mag.fromInt 4, Mag.expNeg (Mag.fromInt (Int.* (4, n))))
      val truncBound = Mag.divide (Mag.mul (Mag.fromInt (Int.* (4, kLim)), Mag.fromIntInf p), Mag.fromIntInfLower t)
      val totalErr = Mag.add (kesselBound, truncBound)
    in
      RealBall.add prec (RealBall.addError (gamma0, totalErr), RealBall.zero)
    end

  val eulerGamma : int -> RealBall.t = makeCached cacheEulerGamma computeEulerGamma

  (* ---- Catalan's constant G via Lupas binary splitting ---- *)

  fun bsCatalan (a : int, b : int) : IntInf.int * IntInf.int * IntInf.int =
    if Int.- (b, a) = 1 then
      let
        val k = IntInf.fromInt a
        val k2 = IntInf.* (k, k)
        val k3 = IntInf.* (k2, k)
        val twoK1 = IntInf.- (IntInf.* (z2, k), z1)
        val f1 = IntInf.- (IntInf.* (IntInf.fromInt 6, k), IntInf.fromInt 5)
        val f2 = IntInf.- (IntInf.* (IntInf.fromInt 6, k), z1)
        val p = IntInf.* (IntInf.fromInt 32, IntInf.* (k3, twoK1))
        val q = IntInf.* (IntInf.fromInt 9, IntInf.* (IntInf.* (f1, f1), IntInf.* (f2, f2)))
        val poly = IntInf.+ (IntInf.- (IntInf.* (IntInf.fromInt 580, k2), IntInf.* (IntInf.fromInt 184, k)),
                             IntInf.fromInt 15)
        val t = IntInf.* (IntInf.fromInt 32, poly)
      in
        (p, q, t)
      end
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
        val (pL, qL, tL) = bsCatalan (a, m)
        val (pR, qR, tR) = bsCatalan (m, b)
      in
        (IntInf.* (pL, pR), IntInf.* (qL, qR), IntInf.+ (IntInf.* (tL, qR), IntInf.* (pL, tR)))
      end

  fun computeCatalan (prec : int) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 36))
      (* Ratio -> 4/729 = 2^-7.51; conservatively >= 6.5 bits/term for k >= 4. *)
      val n = Int.max (6, Int.+ (Int.quot (Int.+ (prec, 32), 6), 4))
      val (p, q, t) = bsCatalan (1, n)
      val sumBall = RealBall.divide pw (RealBall.fromIntInf t, RealBall.fromIntInf (IntInf.* (IntInf.fromInt 64, q)))
      (* Term n is <= H(n-1) * 32 * 580 / (9 * 36 * n^4) < H(n-1); ratio < 1/32, so tail < 2 * H(n-1) / 64. *)
      val tailErr = Mag.divide (Mag.fromIntInf p, Mag.mulLower (Mag.fromInt 32, Mag.fromIntInfLower q))
    in
      RealBall.add prec (RealBall.addError (sumBall, tailErr), RealBall.zero)
    end

  val catalan : int -> RealBall.t = makeCached cacheCatalan computeCatalan

  (* ---- Apery's constant zeta(3) via Amdeberhan-Zeilberger binary splitting ---- *)

  fun bsApery (a : int, b : int) : IntInf.int * IntInf.int * IntInf.int =
    if Int.- (b, a) = 1 then
      if a = 0 then (z1, z1, IntInf.fromInt 77)
      else
        let
          val k = IntInf.fromInt a
          val k2 = IntInf.* (k, k)
          val k5 = IntInf.* (IntInf.* (k2, k2), k)
          val twoKp1 = IntInf.+ (IntInf.* (z2, k), z1)
          val d2 = IntInf.* (twoKp1, twoKp1)
          val d5 = IntInf.* (IntInf.* (d2, d2), twoKp1)
          val p = IntInf.~ k5
          val q = IntInf.* (IntInf.fromInt 32, d5)
          val poly = IntInf.+ (IntInf.+ (IntInf.* (IntInf.fromInt 205, k2),
                                         IntInf.* (IntInf.fromInt 250, k)),
                               IntInf.fromInt 77)
          val t = IntInf.* (p, poly)
        in
          (p, q, t)
        end
    else
      let
        val m = Int.+ (a, Int.quot (Int.- (b, a), 2))
        val (pL, qL, tL) = bsApery (a, m)
        val (pR, qR, tR) = bsApery (m, b)
      in
        (IntInf.* (pL, pR), IntInf.* (qL, qR), IntInf.+ (IntInf.* (tL, qR), IntInf.* (pL, tR)))
      end

  fun computeApery (prec : int) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
      val n = Int.+ (Int.quot (Int.+ (prec, 32), 10), 3)
      val (_, q, t) = bsApery (0, n)
      val approx = RealBall.divide pw (RealBall.fromIntInf t, RealBall.fromIntInf (IntInf.* (IntInf.fromInt 64, q)))
      val tailExp = IntInf.fromInt (Int.- (1, Int.* (10, n)))
    in
      RealBall.add prec (RealBall.addError2Exp (approx, tailExp), RealBall.zero)
    end

  val apery : int -> RealBall.t = makeCached cacheApery computeApery

  (* ---- Algebraic & Pi-derived constants ---- *)

  fun computeGoldenRatio (prec : int) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12))
      val s5 = RealBall.sqrt pw (RealBall.fromInt 5)
    in
      RealBall.add prec (RealBall.mul2Exp (RealBall.add pw (RealBall.one, s5), IntInf.~ z1), RealBall.zero)
    end

  fun computeSqrt2 (prec : int) : RealBall.t =
    RealBall.sqrt prec (RealBall.fromInt 2)

  fun computeSqrtPi (prec : int) : RealBall.t =
    let val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12))
    in RealBall.sqrt prec (pi pw) end

  fun computeLnPi (prec : int) : RealBall.t =
    let val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 16))
    in lnBall (prec, pi pw) end

  val goldenRatio : int -> RealBall.t = makeCached cacheGoldenRatio computeGoldenRatio
  val sqrt2 : int -> RealBall.t = makeCached cacheSqrt2 computeSqrt2
  val sqrtPi : int -> RealBall.t = makeCached cacheSqrtPi computeSqrtPi
  val lnPi : int -> RealBall.t = makeCached cacheLnPi computeLnPi

  (* ---- Tangent-number Bernoulli B_{2k} helper for Glaisher & Khinchin ---- *)

  (* Returns vector of (num, den) for B_2, B_4, ..., B_{2m} (m >= 1). *)
  fun bernoulliEvenPairs (m : int) : (IntInf.int * IntInf.int) vector =
    let
      val tArr = Array.array (Int.+ (m, 1), z0)
      val () = Array.update (tArr, 1, z1)
      fun fillInit k =
        if Int.> (k, m) then ()
        else
          (Array.update (tArr, k, IntInf.* (IntInf.fromInt (Int.- (k, 1)), Array.sub (tArr, Int.- (k, 1))));
           fillInit (Int.+ (k, 1)))
      val () = fillInit 2
      fun outerLoop k =
        if Int.> (k, m) then ()
        else
          let
            fun innerLoop j =
              if Int.> (j, m) then ()
              else
                let
                  val c1 = IntInf.fromInt (Int.- (j, k))
                  val c2 = IntInf.fromInt (Int.+ (Int.- (j, k), 2))
                  val v = IntInf.+ (IntInf.* (c1, Array.sub (tArr, Int.- (j, 1))),
                                    IntInf.* (c2, Array.sub (tArr, j)))
                in
                  Array.update (tArr, j, v);
                  innerLoop (Int.+ (j, 1))
                end
          in
            innerLoop k;
            outerLoop (Int.+ (k, 1))
          end
      val () = outerLoop 2
      fun mkEntry idx =
        if idx = 0 then (z0, z1)
        else
          let
            val pow4 = IntInf.<< (z1, Word.fromInt (Int.* (2, idx)))
            val rawNum = IntInf.* (IntInf.fromInt (Int.* (2, idx)), Array.sub (tArr, idx))
            val num = if Int.rem (idx, 2) = 1 then rawNum else IntInf.~ rawNum
            val den = IntInf.* (pow4, IntInf.- (pow4, z1))
          in
            (num, den)
          end
    in
      Vector.tabulate (Int.+ (m, 1), mkEntry)
    end

  (* ---- Glaisher-Kinkelin constant A = exp(1/12 - zeta'(-1)) ---- *)

  fun sievePrimesBelow (limit : int) : int list =
    let
      val isComp = Array.array (limit, false)
      fun mark (p, mult) =
        if Int.>= (mult, limit) then ()
        else (Array.update (isComp, mult, true); mark (p, Int.+ (mult, p)))
      fun loop (p, acc) =
        if Int.>= (p, limit) then List.rev acc
        else if Array.sub (isComp, p) then loop (Int.+ (p, 1), acc)
        else
          (if Int.<= (p, Int.quot (limit, p)) then mark (p, Int.* (p, p)) else ();
           loop (Int.+ (p, 1), p :: acc))
    in
      loop (2, [])
    end

  fun computeGlaisher (prec : int) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
      val m = Int.max (16, Int.quot (Int.+ (prec, 64), 9))
      val n = Int.max (16, Int.* (4, m))
      val nMinus1 = Int.- (n, 1)
      val primes = sievePrimesBelow n
      (* sum_{k=1}^{N-1} k ln k = sum_{p < N} (sum_{j>=1} p^j * m_j*(m_j+1)/2) * ln p *)
      fun primeWeight p =
        let
          fun loop (pj, acc) =
            if Int.> (pj, nMinus1) then acc
            else
              let
                val mj = IntInf.fromInt (Int.quot (nMinus1, pj))
                val tri = IntInf.quot (IntInf.* (mj, IntInf.+ (mj, z1)), z2)
                val term = IntInf.* (IntInf.fromInt pj, tri)
                val nextPj = if Int.<= (pj, Int.quot (nMinus1, p)) then Int.* (pj, p) else n
              in
                loop (nextPj, IntInf.+ (acc, term))
              end
        in
          loop (p, z0)
        end
      val sumKLnK =
        List.foldl (fn (p, acc) =>
          let
            val wt = primeWeight p
            val lnP = if p = 2 then ln2 pw else lnBall (pw, RealBall.fromInt p)
          in
            RealBall.add pw (acc, RealBall.mul pw (RealBall.fromIntInf wt, lnP))
          end) RealBall.zero primes
      val nInf = IntInf.fromInt n
      val n2Inf = IntInf.* (nInf, nInf)
      (* coeff = N^2/2 - N/2 + 1/12 = (6 N^2 - 6 N + 1) / 12 *)
      val coeffNum = IntInf.+ (IntInf.- (IntInf.* (IntInf.fromInt 6, n2Inf), IntInf.* (IntInf.fromInt 6, nInf)), z1)
      val coeff = RealBall.divide pw (RealBall.fromIntInf coeffNum, RealBall.fromInt 12)
      val lnN = lnBall (pw, RealBall.fromInt n)
      val quarterN2 = RealBall.divide pw (RealBall.fromIntInf n2Inf, RealBall.fromInt 4)
      val main = RealBall.add pw (RealBall.sub pw (sumKLnK, RealBall.mul pw (coeff, lnN)), quarterN2)
      val bern = bernoulliEvenPairs (Int.+ (m, 2))
      (* Sum j = 1..M: B_{2j+2} / ((2j+2)(2j+1)(2j) * N^(2j)) *)
      val n2Ball = RealBall.fromIntInf n2Inf
      fun sumEM (j, nPow, acc) =
        if Int.> (j, m) then
          let
            val (bNum, bDen) = Vector.sub (bern, Int.+ (j, 1))
            val j2 = IntInf.fromInt (Int.* (2, Int.+ (j, 1)))
            val factor = IntInf.* (IntInf.* (j2, IntInf.- (j2, z1)), IntInf.- (j2, z2))
            val bMag = Mag.divide (Mag.fromIntInf bNum, Mag.fromIntInfLower (IntInf.* (bDen, factor)))
            val nPowLo = Mag.subLower (BigFloat.magLower (RealBall.mid nPow), RealBall.rad nPow)
            val tail = Mag.divide (bMag, nPowLo)
          in
            RealBall.addError (acc, tail)
          end
        else
          let
            val (bNum, bDen) = Vector.sub (bern, Int.+ (j, 1))
            val j2 = IntInf.fromInt (Int.* (2, Int.+ (j, 1)))
            val factor = IntInf.* (IntInf.* (j2, IntInf.- (j2, z1)), IntInf.- (j2, z2))
            val pwJ = Int.max (64, Int.min (pw, Int.- (pw, Int.* (4, j))))
            val bVal = RealBall.divide pwJ (RealBall.fromIntInf bNum, RealBall.fromIntInf (IntInf.* (bDen, factor)))
            val term = RealBall.divide pwJ (bVal, nPow)
            val nextNPow = RealBall.mul pwJ (nPow, n2Ball)
          in
            sumEM (Int.+ (j, 1), nextNPow, RealBall.add pw (acc, term))
          end
      val lnA = sumEM (1, n2Ball, main)
    in
      expSmallBall (prec, lnA)
    end

  val glaisher : int -> RealBall.t = makeCached cacheGlaisher computeGlaisher

  (* ---- Khinchin's constant K_0 via Bailey-Borwein-Crandall zeta(2n) series ---- *)

  fun computeKhinchin (prec : int) : RealBall.t =
    let
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 64))
      val nMax = Int.+ (Int.quot (Int.+ (prec, 32), 2), 18)
      val n0 = Int.min (nMax, Int.max (8, Int.quot (Int.+ (prec, 32), 14)))
      val bern = bernoulliEvenPairs n0
      val piBall = pi pw
      val twoPiSq = RealBall.sqr pw (RealBall.mul2Exp (piBall, z1))
      val kMax =
        if Int.>= (n0, nMax) then 2
        else Int.max (2, Real.ceil (Math.pow (2.0, Real.fromInt (Int.+ (pw, 24)) / Real.fromInt (Int.- (Int.* (2, Int.+ (n0, 1)), 1)))))
      (* Preallocate incremental k^(-2n) array for odd k in [3, kMax]. *)
      val kPowArr = Array.array (Int.+ (kMax, 1), RealBall.zero)
      val kSqArr = Array.tabulate (Int.+ (kMax, 1), fn k => RealBall.fromInt (Int.* (k, k)))
      fun initKPows nStart =
        let
          val eNeg = IntInf.fromInt (Int.~ (Int.* (2, nStart)))
          fun loop k =
            if Int.> (k, kMax) then ()
            else
              (if Int.rem (k, 2) = 1 then
                 Array.update (kPowArr, k, RealBall.powInt pw (RealBall.fromInt k, eNeg))
               else ();
               loop (Int.+ (k, 1)))
        in
          loop 3
        end
      val kInitDone = ref false
      fun sumLoop (n, altH, piPowOverFact, acc) =
        if Int.> (n, nMax) then
          let
            val tail = Mag.divide (Mag.from2Exp (IntInf.fromInt (Int.~ (Int.* (2, nMax)))),
                                   Mag.fromInt (Int.+ (nMax, 1)))
          in
            RealBall.addError (acc, tail)
          end
        else
          let
            val twoN = Int.* (2, n)
            val pwN = Int.max (64, Int.min (pw, Int.+ (Int.- (pw, twoN), 48)))
            val (zetaMinus1, nextPiPow) =
              if Int.<= (n, n0) then
                let
                  val factRatio = IntInf.fromInt (Int.* (Int.- (twoN, 1), twoN))
                  (* Keep full pw precision before subtracting 1 to avoid cancellation loss. *)
                  val piPow = RealBall.divide pw (RealBall.mul pw (piPowOverFact, twoPiSq),
                                              RealBall.fromIntInf factRatio)
                  val (bNum, bDen) = Vector.sub (bern, n)
                  val absB = RealBall.divide pw (RealBall.fromIntInf (IntInf.abs bNum),
                                             RealBall.fromIntInf bDen)
                  val z2n = RealBall.mul2Exp (RealBall.mul pw (absB, piPow), IntInf.~ z1)
                in
                  (RealBall.sub pwN (z2n, RealBall.one), piPow)
                end
              else
                let
                  val () = if !kInitDone then () else (initKPows n; kInitDone := true)
                  val kLim = Int.min (kMax,
                    Int.max (2, Real.ceil (Math.pow (2.0, Real.fromInt (Int.+ (pw, 24)) / Real.fromInt (Int.- (twoN, 1))))))
                  fun oddPartAndTz (x, tz) =
                    if Int.rem (x, 2) = 1 then (x, tz)
                    else oddPartAndTz (Int.quot (x, 2), Int.+ (tz, 1))
                  fun sumZeta (k, zAcc) =
                    if Int.> (k, kLim) then
                      let
                        val kPowDen = IntInf.pow (IntInf.fromInt kLim, Int.- (twoN, 1))
                        val zTail = Mag.divide (Mag.one, Mag.mulLower (Mag.fromInt (Int.- (twoN, 1)), Mag.fromIntInfLower kPowDen))
                        fun stepOdds j =
                          if Int.> (j, kLim) then ()
                          else (Array.update (kPowArr, j, RealBall.divide pwN (Array.sub (kPowArr, j), Array.sub (kSqArr, j)));
                                stepOdds (Int.+ (j, 2)))
                        val () = stepOdds 3
                      in
                        RealBall.addError (zAcc, zTail)
                      end
                    else
                      let
                        val (opart, tz) = oddPartAndTz (k, 0)
                        val base =
                          if opart = 1 then RealBall.one
                          else Array.sub (kPowArr, opart)
                        val kTerm =
                          if tz = 0 then base
                          else RealBall.mul2Exp (base, IntInf.fromInt (Int.~ (Int.* (tz, twoN))))
                      in
                        sumZeta (Int.+ (k, 1), RealBall.add pwN (zAcc, kTerm))
                      end
                in
                  (sumZeta (2, RealBall.zero), piPowOverFact)
                end
            val term = RealBall.divide pwN (RealBall.mul pwN (zetaMinus1, altH), RealBall.fromInt n)
            val stepDen = IntInf.* (IntInf.fromInt twoN, IntInf.fromInt (Int.+ (twoN, 1)))
            val nextAltH = RealBall.sub pwN (altH, RealBall.inv pwN (RealBall.fromIntInf stepDen))
          in
            sumLoop (Int.+ (n, 1), nextAltH, nextPiPow, RealBall.add pw (acc, term))
          end
      val rawSum = sumLoop (1, RealBall.one, RealBall.one, RealBall.zero)
      val lnK0 = RealBall.divide pw (rawSum, ln2 pw)
    in
      expSmallBall (prec, lnK0)
    end

  val khinchin : int -> RealBall.t = makeCached cacheKhinchin computeKhinchin
end
