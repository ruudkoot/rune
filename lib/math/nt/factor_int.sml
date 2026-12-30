(* Multi-stage arbitrary-precision integer factorization (trial division,
   perfect-power splitting, Brent Pollard rho, Shanks SQUFOF, Montgomery ECM,
   and Self-Initializing MPQS), fast Lehmer/half-GCD arithmetic, and
   Coppersmith/Lenstra divisor search. *)

structure FactorInt :> FACTOR_INT =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val fiveI : IntInf.int = IntInf.fromInt 5
  val sixI : IntInf.int = IntInf.fromInt 6
  val eightI : IntInf.int = IntInf.fromInt 8

  type opts = {
    prove : bool,
    trialLimit : IntInf.int option,
    extraPrimes : IntInf.int list,
    budget : MathBudget.t
  }

  type factorization = {
    sign : int,
    factors : (IntInf.int * int) list,
    provenance : MathError.provenance
  }

  val defaultOpts : opts = {
    prove = false,
    trialLimit = NONE,
    extraPrimes = [],
    budget = MathBudget.default
  }

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, zeroI) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun powMod (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun go (b, e, acc) =
        if e = zeroI then acc
        else
          let
            val acc' =
              if IntInf.andb (e, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, b), m)
              else acc
            val b' = IntInf.mod (IntInf.* (b, b), m)
          in
            go (b', IntInf.~>> (e, 0w1), acc')
          end
    in
      if m = oneI then zeroI
      else go (IntInf.mod (base, m), exp, oneI)
    end

  (* ---- DivRem, Lehmer GCD, Extended GCD, Half-GCD, LCM ---- *)

  fun divRem (a : IntInf.int, b : IntInf.int) : IntInf.int * IntInf.int =
    if b = zeroI then
      MathError.raiseError (MathError.DivByZero, "FactorInt.divRem", "division by zero")
    else
      let
        val r = IntInf.mod (a, IntInf.abs b)
        val q = IntInf.quot (IntInf.- (a, r), b)
      in
        (q, r)
      end

  fun lehmerStep (x0 : IntInf.int, y0 : IntInf.int) : IntInf.int * IntInf.int * IntInf.int * IntInf.int =
    (* Compute 2x2 Lehmer co-reduction matrix (u0, v0, u1, v1) using top 60 bits. *)
    let
      val bits = MathBits.bitLength x0
      val shift = bits - 60
      val xTop = IntInf.toLarge (IntInf.~>> (x0, Word.fromInt shift))
      val yTop = IntInf.toLarge (IntInf.~>> (y0, Word.fromInt shift))
      val oneL = Int.toLarge 1
      val zeroL = Int.toLarge 0
      fun loop (xh, yh, u0, v0, u1, v1, even) =
        let
          val den1 = yh + u1
          val den2 = yh + v1
        in
          if den1 <= zeroL orelse den2 <= zeroL then (u0, v0, u1, v1)
          else
            let
              val q1 = (xh + u0) div den1
              val q2 = (xh + v0) div den2
              val (q3, q4) =
                if even then
                  ((xh + u0) div (yh + u1), (xh + v0) div (yh + v1))
                else
                  ((xh + v0) div (yh + u1), (xh + u0) div (yh + v1))
            in
              if q1 <> q2 orelse q1 <> q3 orelse q1 <> q4 orelse q1 = zeroL then
                (u0, v0, u1, v1)
              else
                let
                  val xh' = yh
                  val yh' = xh - q1 * yh
                  val u2 = u0 - q1 * u1
                  val v2 = v0 - q1 * v1
                in
                  loop (xh', yh', u1, v1, u2, v2, not even)
                end
            end
        end
      val (u0, v0, u1, v1) = loop (xTop, yTop, oneL, zeroL, zeroL, oneL, true)
    in
      (IntInf.fromLarge u0, IntInf.fromLarge v0, IntInf.fromLarge u1, IntInf.fromLarge v1)
    end

  fun gcd (a0 : IntInf.int, b0 : IntInf.int) : IntInf.int =
    let
      fun euclid (a, b) =
        if b = zeroI then a
        else if MathBits.bitLength a >= 256 andalso MathBits.bitLength b >= 192 then
          if IntInf.< (a, b) then euclid (b, a)
          else
            let
              val (u0, v0, u1, v1) = lehmerStep (a, b)
            in
              if v0 = zeroI then euclid (b, IntInf.rem (a, b))
              else
                let
                  val a' = IntInf.+ (IntInf.* (u0, a), IntInf.* (v0, b))
                  val b' = IntInf.+ (IntInf.* (u1, a), IntInf.* (v1, b))
                in
                  if IntInf.>= (a', zeroI) andalso IntInf.>= (b', zeroI) then
                    if IntInf.>= (a', b') then euclid (a', b') else euclid (b', a')
                  else
                    euclid (b, IntInf.rem (a, b))
                end
            end
        else euclid (b, IntInf.rem (a, b))
      val aa = IntInf.abs a0
      val bb = IntInf.abs b0
    in
      if IntInf.>= (aa, bb) then euclid (aa, bb) else euclid (bb, aa)
    end

  fun gcdExt (a0 : IntInf.int, b0 : IntInf.int) : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then (r0, s0, t0)
        else if IntInf.>= (r0, r1) andalso MathBits.bitLength r0 >= 256 andalso MathBits.bitLength r1 >= 192 then
          let
            val (u0, v0, u1, v1) = lehmerStep (r0, r1)
          in
            if v0 = zeroI then
              let
                val (q, r2) = IntInf.quotRem (r0, r1)
              in
                go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                    t1, IntInf.- (t0, IntInf.* (q, t1)))
              end
            else
              let
                val r0' = IntInf.+ (IntInf.* (u0, r0), IntInf.* (v0, r1))
                val r1' = IntInf.+ (IntInf.* (u1, r0), IntInf.* (v1, r1))
              in
                if IntInf.>= (r0', zeroI) andalso IntInf.>= (r1', zeroI) then
                  let
                    val s0' = IntInf.+ (IntInf.* (u0, s0), IntInf.* (v0, s1))
                    val s1' = IntInf.+ (IntInf.* (u1, s0), IntInf.* (v1, s1))
                    val t0' = IntInf.+ (IntInf.* (u0, t0), IntInf.* (v0, t1))
                    val t1' = IntInf.+ (IntInf.* (u1, t0), IntInf.* (v1, t1))
                  in
                    go (r0', r1', s0', s1', t0', t1')
                  end
                else
                  let
                    val (q, r2) = IntInf.quotRem (r0, r1)
                  in
                    go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                        t1, IntInf.- (t0, IntInf.* (q, t1)))
                  end
              end
          end
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val (g, uAbs, vAbs) = go (IntInf.abs a0, IntInf.abs b0, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a0, zeroI) then IntInf.~ uAbs else uAbs
      val v = if IntInf.< (b0, zeroI) then IntInf.~ vAbs else vAbs
    in
      {g = g, u = u, v = v}
    end

  fun halfGcd (a0 : IntInf.int, b0 : IntInf.int)
        : {m00 : IntInf.int, m01 : IntInf.int, m10 : IntInf.int, m11 : IntInf.int, a : IntInf.int, b : IntInf.int} =
    let
      val sA = if IntInf.< (a0, zeroI) then IntInf.fromInt ~1 else oneI
      val sB = if IntInf.< (b0, zeroI) then IntInf.fromInt ~1 else oneI
      val aa = IntInf.abs a0
      val bb = IntInf.abs b0
      val lim = #1 (MathBits.sqrtInt (IntInf.max (aa, bb)))
      fun step (a, b, m00, m01, m10, m11) =
        if IntInf.<= (b, lim) then
          {m00 = m00, m01 = m01, m10 = m10, m11 = m11, a = a, b = b}
        else if IntInf.>= (a, b) andalso MathBits.bitLength a >= 256 andalso
                MathBits.bitLength b - MathBits.bitLength lim >= 64 then
          let
            val (u0, v0, u1, v1) = lehmerStep (a, b)
          in
            if v0 = zeroI then
              let
                val (q, r) = IntInf.quotRem (a, b)
              in
                step (b, r, m10, m11, IntInf.- (m00, IntInf.* (q, m10)), IntInf.- (m01, IntInf.* (q, m11)))
              end
            else
              let
                val a' = IntInf.+ (IntInf.* (u0, a), IntInf.* (v0, b))
                val b' = IntInf.+ (IntInf.* (u1, a), IntInf.* (v1, b))
              in
                if IntInf.>= (a', zeroI) andalso IntInf.>= (b', zeroI) andalso IntInf.> (a', lim) then
                  let
                    val nm00 = IntInf.+ (IntInf.* (u0, m00), IntInf.* (v0, m10))
                    val nm01 = IntInf.+ (IntInf.* (u0, m01), IntInf.* (v0, m11))
                    val nm10 = IntInf.+ (IntInf.* (u1, m00), IntInf.* (v1, m10))
                    val nm11 = IntInf.+ (IntInf.* (u1, m01), IntInf.* (v1, m11))
                  in
                    step (a', b', nm00, nm01, nm10, nm11)
                  end
                else
                  let
                    val (q, r) = IntInf.quotRem (a, b)
                  in
                    step (b, r, m10, m11, IntInf.- (m00, IntInf.* (q, m10)), IntInf.- (m01, IntInf.* (q, m11)))
                  end
              end
          end
        else
          let
            val (q, r) = IntInf.quotRem (a, b)
          in
            step (b, r, m10, m11, IntInf.- (m00, IntInf.* (q, m10)), IntInf.- (m01, IntInf.* (q, m11)))
          end
    in
      step (aa, bb, sA, zeroI, zeroI, sB)
    end

  fun lcm (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.* (IntInf.quot (IntInf.abs a, gcd (a, b)), IntInf.abs b)

  (* ---- Small primes and modular arithmetic helpers ---- *)

  val smallPrimes : IntInf.int vector =
    Prime.firstPrimes 3512 (* all primes < 32768 *)

  val smallPrimesInt : int vector = Vector.map IntInf.toInt smallPrimes

  val numSmallPrimes : int = Vector.length smallPrimes

  fun invModOpt (a0 : IntInf.int, m : IntInf.int) : IntInf.int option =
    let
      val a = IntInf.mod (a0, m)
    in
      if a = zeroI then NONE
      else
        let
          val {g, u, ...} = gcdExt (a, m)
        in
          if g = oneI then SOME (IntInf.mod (u, m)) else NONE
        end
    end

  fun tzCount (x : IntInf.int) : int * IntInf.int =
    let
      val mask30 = IntInf.- (IntInf.<< (oneI, 0w30), oneI)
      fun skip30 (y, acc) =
        if IntInf.andb (y, mask30) = zeroI then skip30 (IntInf.~>> (y, 0w30), acc + 30)
        else (y, acc)
      fun skip1 (y, acc) =
        if IntInf.andb (y, oneI) = zeroI then skip1 (IntInf.~>> (y, 0w1), acc + 1)
        else (acc, y)
    in
      if x = zeroI then (0, zeroI)
      else
        let
          val (y0, c0) = skip30 (x, 0)
        in
          skip1 (y0, c0)
        end
    end

  fun jacobi (a0 : IntInf.int, n0 : IntInf.int) : int =
    let
      fun go (a, n, s) =
        if a = zeroI then 0
        else if a = oneI then s
        else
          let
            val (e, a1) = tzCount a
            val s1 =
              if e mod 2 = 1 then
                let
                  val n8 = IntInf.toInt (IntInf.andb (n, IntInf.fromInt 7))
                in
                  if n8 = 3 orelse n8 = 5 then ~s else s
                end
              else s
            val a4 = IntInf.toInt (IntInf.andb (a1, threeI))
            val n4 = IntInf.toInt (IntInf.andb (n, threeI))
            val s2 = if a4 = 3 andalso n4 = 3 then ~s1 else s1
          in
            if a1 = oneI then s2
            else go (IntInf.mod (n, a1), a1, s2)
          end
    in
      if n0 = oneI then 1
      else go (IntInf.mod (a0, n0), n0, 1)
    end

  (* ---- Factoring stages ---- *)

  (* Stage 1: Brent's Pollard rho with batched GCD. *)
  fun pollardRhoBrent (n : IntInf.int, maxSteps : int, spend : int -> unit) : IntInf.int option =
    let
      datatype batch_res = BatchFound of IntInf.int | BatchCollision | BatchContinue
      fun tryC cInt =
        if cInt > 8 then NONE
        else
          let
            val c = IntInf.fromInt cInt
            fun f x = IntInf.mod (IntInf.+ (IntInf.* (x, x), c), n)
            fun loop (y, r, q, steps) =
              if steps >= maxSteps then NONE
              else
                let
                  val adv = Int.min (r, maxSteps - steps)
                  val _ = spend adv
                  fun advance (i, yy) =
                    if i >= adv then yy else advance (i + 1, f yy)
                  val x' = y
                  val y1 = advance (0, y)
                  val steps1 = steps + adv
                in
                  if steps1 >= maxSteps then NONE
                  else
                    let
                      fun batchLoop (k, yy, qq, curYs, curSteps) =
                        if k >= r orelse curSteps >= maxSteps then
                          (BatchContinue, yy, curSteps)
                        else
                          let
                            val m = Int.min (128, Int.min (r - k, maxSteps - curSteps))
                            val _ = spend m
                            fun inner (j, v, prod) =
                              if j >= m then (v, prod)
                              else
                                let
                                  val v' = f v
                                  val diff = IntInf.abs (IntInf.- (x', v'))
                                  val prod' = if diff = zeroI then prod else IntInf.mod (IntInf.* (prod, diff), n)
                                in
                                  inner (j + 1, v', prod')
                                end
                            val (v', prod') = inner (0, yy, qq)
                            val g = gcd (prod', n)
                          in
                            if g = oneI then
                              batchLoop (k + m, v', prod', v', curSteps + m)
                            else if g < n then
                              (BatchFound g, v', curSteps + m)
                            else
                              let
                                fun backtrack (j, v) =
                                  if j >= m then BatchCollision
                                  else
                                    let
                                      val vNext = f v
                                      val g1 = gcd (IntInf.abs (IntInf.- (x', vNext)), n)
                                    in
                                      if g1 = oneI then backtrack (j + 1, vNext)
                                      else if g1 < n then BatchFound g1
                                      else BatchCollision
                                    end
                              in
                                (backtrack (0, curYs), v', curSteps + m)
                              end
                          end
                      val (res, yNext, stepsNext) = batchLoop (0, y1, q, y1, steps1)
                    in
                      case res of
                        BatchFound g => SOME g
                      | BatchCollision => NONE
                      | BatchContinue => loop (yNext, r * 2, oneI, stepsNext)
                    end
                end
          in
            case loop (twoI, 1, oneI, 0) of
              SOME g => SOME g
            | NONE => tryC (cInt + 1)
          end
    in
      tryC 1
    end

  (* Stage 2: Shanks SQUFOF for composites up to ~115 bits. *)
  fun squfof (n : IntInf.int, spend : int -> unit) : IntInf.int option =
    let
      val mults = [1, 3, 5, 7, 11, 15, 21, 35, 105]
      fun tryMult [] = NONE
        | tryMult (k :: ks) =
            let
              val kn = IntInf.* (IntInf.fromInt k, n)
            in
              case MathBits.isSquare kn of
                SOME s =>
                  let
                    val g = gcd (s, n)
                  in
                    if IntInf.> (g, oneI) andalso IntInf.< (g, n) then SOME g else tryMult ks
                  end
              | NONE =>
                  let
                    val s = #1 (MathBits.sqrtInt kn)
                    val lBoundInf = IntInf.* (twoI, #1 (MathBits.sqrtInt (IntInf.* (twoI, s))))
                    val lBound = IntInf.toInt (IntInf.min (lBoundInf, IntInf.fromInt 50000))
                    val maxIter = Int.max (1000, Int.min (200000, 4 * lBound))
                    val q0 = oneI
                    val p0 = s
                    val q1 = IntInf.- (kn, IntInf.* (s, s))
                    fun forward (i, pPrev, qPrev, qCur) =
                      if i > maxIter orelse qCur = zeroI then NONE
                      else
                        let
                          val _ = if i mod 128 = 0 then spend 16 else ()
                          val b = IntInf.quot (IntInf.+ (s, pPrev), qCur)
                          val pCur = IntInf.- (IntInf.* (b, qCur), pPrev)
                          val qNext = IntInf.+ (qPrev, IntInf.* (b, IntInf.- (pPrev, pCur)))
                        in
                          if i mod 2 = 0 then
                            case MathBits.isSquare qCur of
                              SOME r =>
                                if IntInf.> (r, oneI) then
                                  let
                                    (* Reverse phase *)
                                    val b0 = IntInf.quot (IntInf.- (s, pPrev), r)
                                    val p0Rev = IntInf.+ (IntInf.* (b0, r), pPrev)
                                    val q0Rev = r
                                    val q1Rev = IntInf.quot (IntInf.- (kn, IntInf.* (p0Rev, p0Rev)), r)
                                    fun reverse (j, pR, qPrevR, qR) =
                                      if j > maxIter orelse qR = zeroI then NONE
                                      else
                                        let
                                          val bR = IntInf.quot (IntInf.+ (s, pR), qR)
                                          val pNextR = IntInf.- (IntInf.* (bR, qR), pR)
                                          val qNextR = IntInf.+ (qPrevR, IntInf.* (bR, IntInf.- (pR, pNextR)))
                                        in
                                          if pNextR = pR then
                                            let
                                              val gQ = gcd (n, qR)
                                            in
                                              if IntInf.> (gQ, oneI) andalso IntInf.< (gQ, n) then SOME gQ
                                              else
                                                let
                                                  val gP = gcd (n, pNextR)
                                                in
                                                  if IntInf.> (gP, oneI) andalso IntInf.< (gP, n) then SOME gP
                                                  else NONE
                                                end
                                            end
                                          else reverse (j + 1, pNextR, qR, qNextR)
                                        end
                                  in
                                    case reverse (0, p0Rev, q0Rev, q1Rev) of
                                      SOME g => SOME g
                                    | NONE => forward (i + 1, pCur, qCur, qNext)
                                  end
                                else forward (i + 1, pCur, qCur, qNext)
                            | NONE => forward (i + 1, pCur, qCur, qNext)
                          else forward (i + 1, pCur, qCur, qNext)
                        end
                  in
                    case forward (1, p0, q0, q1) of
                      SOME g => SOME g
                    | NONE => tryMult ks
                  end
            end
    in
      if MathBits.bitLength n > 115 then NONE else tryMult mults
    end

  (* Stage 3: Lenstra ECM (Montgomery XZ coordinates, Suyama parametrization, Stage 1 + Stage 2 BSGS). *)
  fun ecmCurve (n : IntInf.int, sigmaInt : int, b1 : int, b2 : int, spend : int -> unit) : IntInf.int option =
    let
      val sigma = IntInf.fromInt sigmaInt
      val u = IntInf.mod (IntInf.- (IntInf.* (sigma, sigma), fiveI), n)
      val v = IntInf.mod (IntInf.* (fourI, sigma), n)
      val u2 = IntInf.mod (IntInf.* (u, u), n)
      val u3 = IntInf.mod (IntInf.* (u2, u), n)
      val v3 = IntInf.mod (IntInf.* (v, IntInf.* (v, v)), n)
      val diffVU = IntInf.mod (IntInf.- (v, u), n)
      val den = IntInf.mod (IntInf.* (IntInf.fromInt 16, IntInf.* (u3, v)), n)
    in
      case invModOpt (den, n) of
        NONE =>
          let
            val g = gcd (den, n)
          in
            if IntInf.> (g, oneI) andalso IntInf.< (g, n) then SOME g else NONE
          end
      | SOME invDen =>
          let
            val diff3 = IntInf.mod (IntInf.* (diffVU, IntInf.* (diffVU, diffVU)), n)
            val term = IntInf.mod (IntInf.+ (IntInf.* (threeI, u), v), n)
            val a24 = IntInf.mod (IntInf.* (IntInf.* (diff3, term), invDen), n)

            fun xDbl (x, z) =
              let
                val s = IntInf.mod (IntInf.+ (x, z), n)
                val d = IntInf.mod (IntInf.- (x, z), n)
                val s2 = IntInf.mod (IntInf.* (s, s), n)
                val d2 = IntInf.mod (IntInf.* (d, d), n)
                val t = IntInf.mod (IntInf.- (s2, d2), n)
                val x2 = IntInf.mod (IntInf.* (s2, d2), n)
                val z2 = IntInf.mod (IntInf.* (t, IntInf.+ (d2, IntInf.* (a24, t))), n)
              in
                (x2, z2)
              end

            fun xAdd ((xp, zp), (xq, zq), (xd, zd)) =
              let
                val uA = IntInf.mod (IntInf.* (IntInf.- (xp, zp), IntInf.+ (xq, zq)), n)
                val vA = IntInf.mod (IntInf.* (IntInf.+ (xp, zp), IntInf.- (xq, zq)), n)
                val s = IntInf.mod (IntInf.+ (uA, vA), n)
                val d = IntInf.mod (IntInf.- (uA, vA), n)
                val xOut = IntInf.mod (IntInf.* (zd, IntInf.* (s, s)), n)
                val zOut = IntInf.mod (IntInf.* (xd, IntInf.* (d, d)), n)
              in
                (xOut, zOut)
              end

            fun xMul (k : IntInf.int, p : IntInf.int * IntInf.int) : IntInf.int * IntInf.int =
              if k = zeroI then (oneI, zeroI)
              else if k = oneI then p
              else
                let
                  val bits = MathBits.bitLength k
                  fun ladder (r0, r1, i) =
                    if i < 0 then r0
                    else if MathBits.bitTest (k, i) then
                      ladder (xAdd (r0, r1, p), xDbl r1, i - 1)
                    else
                      ladder (xDbl r0, xAdd (r0, r1, p), i - 1)
                in
                  ladder (p, xDbl p, bits - 2)
                end

            (* Stage 1 *)
            datatype s1_status = S1Found of IntInf.int | S1Abort | S1Done
            fun stage1 (idx, qPt, zAcc, pCount) =
              if idx >= numSmallPrimes then (S1Done, qPt, zAcc)
              else
                let
                  val pInt = Vector.sub (smallPrimesInt, idx)
                in
                  if pInt > b1 then (S1Done, qPt, zAcc)
                  else
                    let
                      val _ = spend 10
                      val limDiv = b1 div pInt
                      fun powLim pk =
                        if pk <= limDiv then powLim (pk * pInt) else pk
                      val pk = powLim pInt
                      val qPt' = xMul (IntInf.fromInt pk, qPt)
                      val zAcc' = IntInf.mod (IntInf.* (zAcc, #2 qPt'), n)
                    in
                      if pCount mod 32 = 31 then
                        let
                          val g = gcd (zAcc', n)
                        in
                          if IntInf.> (g, oneI) andalso IntInf.< (g, n) then (S1Found g, qPt', oneI)
                          else if g = n then (S1Abort, qPt', oneI)
                          else stage1 (idx + 1, qPt', zAcc', pCount + 1)
                        end
                      else
                        stage1 (idx + 1, qPt', zAcc', pCount + 1)
                    end
                end
            val (s1Res, q1, zAccEnd) = stage1 (0, (u3, v3), oneI, 0)
          in
            case s1Res of
              S1Found g => SOME g
            | S1Abort => NONE
            | S1Done =>
                let
                  val g1 = gcd (zAccEnd, n)
                in
                  if IntInf.> (g1, oneI) andalso IntInf.< (g1, n) then SOME g1
                  else if g1 = n orelse #2 q1 = zeroI then NONE
                  else
                    (* Stage 2 BSGS with D = 210 *)
                    let
                      val wheelD = 210
                      val coprimes =
                        [1, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53, 59, 61, 67,
                         71, 73, 79, 83, 89, 97, 101, 103]
                      val babyPts = Vector.fromList (List.map (fn j => xMul (IntInf.fromInt j, q1)) coprimes)
                      val qD = xMul (IntInf.fromInt wheelD, q1)
                      val kStart = Int.max (1, b1 div wheelD)
                      val kEnd = b2 div wheelD
                      val qInit = xMul (IntInf.fromInt kStart, qD)
                      val qPrevInit = xMul (IntInf.fromInt (kStart - 1), qD)
                      val _ = spend 10
                      fun stage2 (k, qCur, qPrev, acc) =
                        if k > kEnd then
                          let
                            val g = gcd (acc, n)
                          in
                            if IntInf.> (g, oneI) andalso IntInf.< (g, n) then SOME g else NONE
                          end
                        else
                          let
                            val _ = spend 5
                            val (xk, zk) = qCur
                            fun prodBabies (i, a) =
                              if i >= Vector.length babyPts then a
                              else
                                let
                                  val (xb, zb) = Vector.sub (babyPts, i)
                                  val term = IntInf.mod (IntInf.- (IntInf.* (xk, zb), IntInf.* (zk, xb)), n)
                                in
                                  if term = zeroI then prodBabies (i + 1, a)
                                  else prodBabies (i + 1, IntInf.mod (IntInf.* (a, term), n))
                                end
                            val acc' = prodBabies (0, acc)
                          in
                            if (k - kStart) mod 32 = 31 then
                              let
                                val g = gcd (acc', n)
                              in
                                if IntInf.> (g, oneI) andalso IntInf.< (g, n) then SOME g
                                else if g = n then NONE
                                else
                                  let
                                    val qNext = xAdd (qCur, qD, qPrev)
                                  in
                                    stage2 (k + 1, qNext, qCur, oneI)
                                  end
                              end
                            else
                              let
                                val qNext = xAdd (qCur, qD, qPrev)
                              in
                                stage2 (k + 1, qNext, qCur, acc')
                              end
                          end
                    in
                      if kEnd <= kStart then NONE else stage2 (kStart, qInit, qPrevInit, oneI)
                    end
                end
          end
    end

  (* Stage 4: Self-Initializing Quadratic Sieve (SIQS / MPQS) for ~30-65 digit composites. *)
  fun siqsFactor (n : IntInf.int, spend : int -> unit) : IntInf.int option =
    let
      val bits = MathBits.bitLength n
      val (fbTarget, sieveHalf, primeCap) =
        if bits <= 105 then (100, 6144, 8192)
        else if bits <= 140 then (300, 12288, 24576)
        else if bits <= 175 then (700, 24576, 65536)
        else (1100, 32768, 110000)

      val siqsPrimes : IntInf.int vector =
        if primeCap <= 32768 then smallPrimes
        else
          let
            val half = (primeCap + 1) div 2
            val isComp = Word8Array.array (half, 0w0)
            fun mark (p, j) =
              if j >= half then ()
              else (Word8Array.update (isComp, j, 0w1); mark (p, j + p))
            fun sieve i =
              let
                val p = 2 * i + 1
              in
                if p * p > primeCap then ()
                else
                  (if Word8Array.sub (isComp, i) = 0w0 then mark (p, (p * p - 1) div 2) else ();
                   sieve (i + 1))
              end
            val () = sieve 1
            fun collect (i, acc) =
              if i >= half then List.rev acc
              else if Word8Array.sub (isComp, i) = 0w0 then collect (i + 1, IntInf.fromInt (2 * i + 1) :: acc)
              else collect (i + 1, acc)
          in
            Vector.fromList (twoI :: collect (1, []))
          end
      val numSiqsPrimes = Vector.length siqsPrimes

      (* Choose Knuth-Schroeppel multiplier k in small list. *)
      val multCands = [1, 3, 5, 7, 11, 13, 15, 17, 19, 21, 23, 29, 31, 35]
      fun scoreMult k =
        let
          val kn = IntInf.* (IntInf.fromInt k, n)
          val m8 = IntInf.toInt (IntInf.andb (kn, IntInf.fromInt 7))
          val baseScore = if m8 = 1 then 1.386 else if m8 = 5 then 0.693 else 0.0
          fun sumSmall (i, acc) =
            if i >= 20 then acc
            else
              let
                val p = Vector.sub (smallPrimesInt, i)
                val pI = IntInf.fromInt p
                val j = jacobi (kn, pI)
                val addS =
                  if j = 1 then (2.0 * Math.ln (Real.fromInt p)) / Real.fromInt (p - 1)
                  else if j = 0 then Math.ln (Real.fromInt p) / Real.fromInt p
                  else 0.0
              in
                sumSmall (i + 1, acc + addS)
              end
        in
          (k, baseScore + sumSmall (1, 0.0) - 0.5 * Math.ln (Real.fromInt k))
        end
      val bestK =
        let
          val scored = List.map scoreMult multCands
          fun bestOf ([], curK, _) = curK
            | bestOf ((k, sc) :: rest, curK, curS) =
                if sc > curS then bestOf (rest, k, sc) else bestOf (rest, curK, curS)
        in
          case scored of
            [] => 1
          | (k0, s0) :: rest => bestOf (rest, k0, s0)
        end

      val bigN = IntInf.* (IntInf.fromInt bestK, n)
      val sqrtN = #1 (MathBits.sqrtInt bigN)

      (* Build factor base: index 0 is -1, index 1 is 2, indices 2..fbLen-1 are odd primes with jacobi(bigN, p) >= 0. *)
      fun collectFB (i, acc, cnt) =
        if cnt >= fbTarget orelse i >= numSiqsPrimes then List.rev acc
        else
          let
            val pI = Vector.sub (siqsPrimes, i)
            val pInt = IntInf.toInt pI
            val logp = Int.max (1, Real.round (4.0 * Math.ln (Real.fromInt pInt) / Math.ln 2.0))
          in
            if IntInf.rem (bigN, pI) = zeroI then
              collectFB (i + 1, (pInt, pI, zeroI, logp) :: acc, cnt + 1)
            else if jacobi (bigN, pI) = 1 then
              case Prime.sqrtMod (bigN, pI) of
                SOME r => collectFB (i + 1, (pInt, pI, r, logp) :: acc, cnt + 1)
              | NONE => collectFB (i + 1, acc, cnt)
            else
              collectFB (i + 1, acc, cnt)
          end

      val oddFB = Vector.fromList (collectFB (1, [], 0))
      val nOdd = Vector.length oddFB
      val fbLen = 2 + nOdd (* 0: -1, 1: 2, 2..fbLen-1: odd primes *)

      val pMax = if nOdd > 0 then #2 (Vector.sub (oddFB, nOdd - 1)) else twoI
      val lpBound = IntInf.min (IntInf.* (IntInf.fromInt 128, pMax), IntInf.* (pMax, pMax))

      (* Word64 bit-packed relation rows. *)
      val nRelNeeded = fbLen + 16
      val parWords = (fbLen + 63) div 64

      type rel = {
        u : IntInf.int,          (* a*x + b mod n *)
        exps : (int * int) list, (* (fbIndex, exponent) for positive exponents *)
        parity : Word64.word vector
      }

      fun makeParityVec (exps : (int * int) list) : Word64.word vector =
        let
          val arr = Array.array (parWords, 0w0 : Word64.word)
          fun toggle (idx, e) =
            if e mod 2 = 1 then
              let
                val w = idx div 64
                val b = Word.fromInt (idx mod 64)
                val cur = Array.sub (arr, w)
              in
                Array.update (arr, w, Word64.xorb (cur, Word64.<< (0w1, b)))
              end
            else ()
          val () = List.app toggle exps
        in
          Vector.tabulate (parWords, fn i => Array.sub (arr, i))
        end

      fun mergeExps (e1 : (int * int) list, e2 : (int * int) list) : (int * int) list =
        case (e1, e2) of
          ([], _) => e2
        | (_, []) => e1
        | ((i1, v1) :: r1, (i2, v2) :: r2) =>
            if i1 = i2 then (i1, v1 + v2) :: mergeExps (r1, r2)
            else if i1 < i2 then (i1, v1) :: mergeExps (r1, e2)
            else (i2, v2) :: mergeExps (e1, r2)

      (* Simple open-addressed / list-bucket hash table for single large primes. *)
      val lpBuckets = 16384
      val lpTable : (IntInf.int * IntInf.int * (int * int) list) list Array.array =
        Array.array (lpBuckets, [])

      val fullRelsRev : rel list ref = ref []
      val fullCount = ref 0
      val directFactor : IntInf.int option ref = ref NONE

      fun addFullRel (u : IntInf.int, exps : (int * int) list) =
        let
          val r = {u = IntInf.mod (u, n), exps = exps, parity = makeParityVec exps}
        in
          fullRelsRev := r :: !fullRelsRev;
          fullCount := !fullCount + 1
        end

      fun addPartialRel (lp : IntInf.int, u : IntInf.int, exps : (int * int) list) =
        let
          val h = IntInf.toInt (IntInf.andb (lp, IntInf.fromInt (lpBuckets - 1)))
          val bucket = Array.sub (lpTable, h)
          fun find [] = NONE
            | find ((p, u0, e0) :: rest) =
                if p = lp then SOME (u0, e0) else find rest
        in
          case find bucket of
            NONE => Array.update (lpTable, h, (lp, u, exps) :: bucket)
          | SOME (u0, e0) =>
              let
                val uMod = IntInf.mod (u, n)
                val u0Mod = IntInf.mod (u0, n)
              in
                if u0Mod = uMod orelse IntInf.mod (IntInf.+ (u0Mod, uMod), n) = zeroI then ()
                else
                  case invModOpt (lp, n) of
                    NONE =>
                      let
                        val g = gcd (lp, n)
                      in
                        if IntInf.> (g, oneI) andalso IntInf.< (g, n) then directFactor := SOME g
                        else ()
                      end
                  | SOME invLp =>
                      let
                        val uComb = IntInf.mod (IntInf.* (IntInf.* (u0, u), invLp), n)
                        val eComb = mergeExps (e0, exps)
                      in
                        addFullRel (uComb, eComb)
                      end
              end
        end

      (* Target a ~ sqrt(2*bigN) / sieveHalf, choosing sPrimes so each q_i ~ 2^11..2^14 inside oddFB. *)
      val targetA = IntInf.max (threeI, IntInf.quot (IntInf.* (sqrtN, IntInf.fromInt 1414), IntInf.fromInt (1000 * sieveHalf)))
      val targetABits = MathBits.bitLength targetA
      val maxQBits = Int.max (9, MathBits.bitLength pMax)
      val sPrimes = Int.max (2, Int.min (7, (targetABits + maxQBits - 2) div (maxQBits - 1)))
      val targetQ = IntInf.max (IntInf.fromInt 100, MathBits.sqrtnInt (targetA, sPrimes))

      fun findStartIdx i =
        if i >= nOdd - sPrimes - 2 then Int.max (0, nOdd - sPrimes - 2)
        else if IntInf.>= (#2 (Vector.sub (oddFB, i)), targetQ) then i
        else findStartIdx (i + 1)
      val qBaseIdx = findStartIdx 0
      val qHi = Int.min (nOdd - 1, Int.max (qBaseIdx + 48, 4 + sPrimes + 4))
      val qLo = Int.max (4, Int.min (qBaseIdx - 48, qHi - (sPrimes + 4)))
      val eligIdxs : int vector =
        let
          fun collect (idx, acc) =
            if idx > qHi then Vector.fromList (List.rev acc)
            else if #3 (Vector.sub (oddFB, idx)) = zeroI then collect (idx + 1, acc)
            else collect (idx + 1, idx :: acc)
        in
          if qLo > qHi then Vector.fromList []
          else collect (qLo, [])
        end
      val nElig = Vector.length eligIdxs

      val sieveSize = 2 * sieveHalf
      val sieveArr = Array.array (sieveSize, 0)
      val seenA : IntInf.int list ref = ref []

      fun runPolySet (aSeed : int) =
        let
          (* Pick sPrimes distinct eligible oddFB indices around targetQ using RNG, sorted, avoiding duplicate a. *)
          fun pickUniqueA (seedNum, tries) =
            let
              val rng0 = Random.fromSeed (Word64.fromInt (seedNum * 1000003 + tries * 7919 + 17))
              fun drawIdx (0, acc, _) =
                    let
                      fun sortInts [] = []
                        | sortInts (x :: xs) =
                            let
                              fun ins (y, []) = [y]
                                | ins (y, z :: zs) = if y <= z then y :: z :: zs else z :: ins (y, zs)
                            in
                              ins (x, sortInts xs)
                            end
                    in
                      sortInts acc
                    end
                | drawIdx (k, acc, r) =
                    let
                      val (w, r') = Random.below (Word64.fromInt nElig) r
                      val cand = Vector.sub (eligIdxs, Word64.toInt w)
                    in
                      if List.exists (fn y => y = cand) acc then
                        drawIdx (k, acc, r')
                      else
                        drawIdx (k - 1, cand :: acc, r')
                    end
              val idxs = drawIdx (sPrimes, [], rng0)
              val aVal = List.foldl (fn (idx, acc) => IntInf.* (acc, #2 (Vector.sub (oddFB, idx)))) oneI idxs
            in
              if List.exists (fn x => x = aVal) (!seenA) andalso tries < 40 then
                pickUniqueA (seedNum, tries + 1)
              else
                (seenA := aVal :: !seenA; (idxs, aVal))
            end
          val (qIdxs, a) = pickUniqueA (aSeed, 0)
          val qList = List.map (fn idx => (#2 (Vector.sub (oddFB, idx)), #3 (Vector.sub (oddFB, idx)), idx)) qIdxs
          val bTerms =
            List.map (fn (q, rQ, _) =>
              let
                val aStar = IntInf.quot (a, q)
                val invStar = Option.valOf (invModOpt (aStar, q))
                val gamma = IntInf.mod (IntInf.* (rQ, invStar), q)
                val gammaSigned =
                  if IntInf.> (IntInf.* (twoI, gamma), q) then IntInf.- (gamma, q) else gamma
              in
                IntInf.* (aStar, gammaSigned)
              end) qList
          val bTermsV = Vector.fromList bTerms
          val b0 = Vector.foldl IntInf.+ zeroI bTermsV

          (* Precompute a^(-1) mod p and bAinv[j][i] = 2 * B_j * a^(-1) mod p for each FB prime. *)
          val aInvs = Vector.tabulate (nOdd, fn i =>
            let
              val pI = #2 (Vector.sub (oddFB, i))
            in
              case invModOpt (a, pI) of
                SOME invA => invA
              | NONE => zeroI
            end)
          val bAinv = Vector.tabulate (sPrimes, fn j =>
            let
              val twoBj = IntInf.* (twoI, Vector.sub (bTermsV, j))
            in
              Vector.tabulate (nOdd, fn i =>
                let
                  val pInt = #1 (Vector.sub (oddFB, i))
                  val pI = #2 (Vector.sub (oddFB, i))
                  val invA = Vector.sub (aInvs, i)
                in
                  if invA = zeroI then 0
                  else IntInf.toInt (IntInf.mod (IntInf.* (twoBj, invA), pI)) mod pInt
                end)
            end)

          val soln1 = Array.array (nOdd, ~1)
          val soln2 = Array.array (nOdd, ~1)
          val () =
            Vector.appi (fn (i, (pInt, pI, rP, _)) =>
              let
                val invA = Vector.sub (aInvs, i)
              in
                if invA = zeroI then ()
                else
                  let
                    val s1 = IntInf.toInt (IntInf.mod (IntInf.* (IntInf.- (rP, b0), invA), pI))
                    val s2 = IntInf.toInt (IntInf.mod (IntInf.* (IntInf.- (IntInf.~ rP, b0), invA), pI))
                  in
                    Array.update (soln1, i, s1);
                    Array.update (soln2, i, s2)
                  end
              end) oddFB

          val numPolys = IntInf.toInt (IntInf.<< (oneI, Word.fromInt (sPrimes - 1)))
          val aExps = List.map (fn (_, _, idx) => (idx + 2, 1)) qList
          fun sortPairs xs =
            let
              fun ins (p as (k, v), []) = [p]
                | ins (p as (k, v), (q as (kq, vq)) :: rest) =
                    if k = kq then (k, v + vq) :: rest
                    else if k < kq then p :: q :: rest
                    else q :: ins (p, rest)
            in
              List.foldl ins [] xs
            end
          val aExpsSorted = sortPairs aExps

          val st1Arr = Array.array (nOdd, ~1)
          val st2Arr = Array.array (nOdd, ~1)
          fun sieveOne (polyIdx, bCur) =
            if polyIdx >= numPolys orelse !fullCount >= nRelNeeded then ()
            else
              let
                val _ = spend 35
                val c = IntInf.quot (IntInf.- (IntInf.* (bCur, bCur), bigN), a)
                val qMidBits = MathBits.bitLength (IntInf.max (IntInf.abs c, IntInf.* (a, IntInf.fromInt (sieveHalf * sieveHalf))))
                val sieveThresh = Int.max (20, 4 * qMidBits - 4 * MathBits.bitLength lpBound - 48)
                fun clear i =
                  if i >= sieveSize then ()
                  else (Array.update (sieveArr, i, 0); clear (i + 1))
                val () = clear 0
                fun addPrime i =
                  if i >= nOdd then ()
                  else
                    let
                      val s1 = Array.sub (soln1, i)
                    in
                      if s1 < 0 then
                        (Array.update (st1Arr, i, ~1);
                         Array.update (st2Arr, i, ~1);
                         addPrime (i + 1))
                      else
                        let
                          val (pInt, _, _, logp) = Vector.sub (oddFB, i)
                          val s2 = Array.sub (soln2, i)
                          val start1 = (s1 + sieveHalf) mod pInt
                          val start2 = (s2 + sieveHalf) mod pInt
                          fun mark pos =
                            if pos >= sieveSize then ()
                            else (Array.update (sieveArr, pos, Array.sub (sieveArr, pos) + logp); mark (pos + pInt))
                        in
                          Array.update (st1Arr, i, start1);
                          Array.update (st2Arr, i, start2);
                          mark start1;
                          if start2 <> start1 then mark start2 else ();
                          addPrime (i + 1)
                        end
                    end
                val () = addPrime 0

                fun checkPos pos =
                  if pos >= sieveSize orelse !fullCount >= nRelNeeded then ()
                  else
                    (if Array.sub (sieveArr, pos) >= sieveThresh then
                       let
                         val x = IntInf.fromInt (pos - sieveHalf)
                         val qx = IntInf.+ (IntInf.* (IntInf.+ (IntInf.* (a, x), IntInf.* (twoI, bCur)), x), c)
                       in
                         if qx <> zeroI then
                           let
                             val negSign = IntInf.< (qx, zeroI)
                             val aq = IntInf.abs qx
                             val (v2, aqOdd) = tzCount aq
                             fun trialFB (i, rem, exps) =
                               if rem = oneI orelse i >= nOdd then (rem, exps)
                               else
                                 let
                                   val st1 = Array.sub (st1Arr, i)
                                   val pInt = #1 (Vector.sub (oddFB, i))
                                   val hit =
                                     if st1 < 0 then true
                                     else
                                       let
                                         val rPos = pos mod pInt
                                       in
                                         rPos = st1 orelse rPos = Array.sub (st2Arr, i)
                                       end
                                 in
                                   if not hit then trialFB (i + 1, rem, exps)
                                   else
                                     let
                                       val pI = #2 (Vector.sub (oddFB, i))
                                       fun strip (m, cnt) =
                                         let
                                           val (q, r) = IntInf.quotRem (m, pI)
                                         in
                                           if r = zeroI then strip (q, cnt + 1) else (m, cnt)
                                         end
                                       val (rem', cnt) = strip (rem, 0)
                                     in
                                       trialFB (i + 1, rem', if cnt > 0 then (i + 2, cnt) :: exps else exps)
                                     end
                                 end
                             val (rem, oddExps) = trialFB (0, aqOdd, [])
                             val exps0 = List.rev oddExps
                             val exps1 = if v2 > 0 then (1, v2) :: exps0 else exps0
                             val exps2 = if negSign then (0, 1) :: exps1 else exps1
                             val fullExps = mergeExps (aExpsSorted, exps2)
                             val uVal = IntInf.+ (IntInf.* (a, x), bCur)
                           in
                             if rem = oneI then addFullRel (uVal, fullExps)
                             else if IntInf.<= (rem, lpBound) then addPartialRel (rem, uVal, fullExps)
                             else ()
                           end
                         else ()
                       end
                     else ();
                     checkPos (pos + 1))
                val () = checkPos 0
              in
                if polyIdx + 1 < numPolys andalso !fullCount < nRelNeeded then
                  let
                    (* Gray code update: find bit v where (polyIdx+1) flips, i.e. 2*v = tz(polyIdx+1) + 1. *)
                    val nextP = polyIdx + 1
                    fun findBit (k, v) = if k mod 2 = 1 then v else findBit (k div 2, v + 1)
                    val v = findBit (nextP, 1) (* 1 <= v < sPrimes *)
                    val signFlip = ((nextP div (Word.toInt (Word.<< (0w1, Word.fromInt v)))) mod 2) = 1
                    val bv = Vector.sub (bTermsV, v)
                    val bNext =
                      if signFlip then IntInf.+ (bCur, IntInf.* (twoI, bv))
                      else IntInf.- (bCur, IntInf.* (twoI, bv))
                    val deltaV = Vector.sub (bAinv, v)
                    fun updateSolns i =
                      if i >= nOdd then ()
                      else
                        let
                          val s1 = Array.sub (soln1, i)
                        in
                          if s1 >= 0 then
                            let
                              val pInt = #1 (Vector.sub (oddFB, i))
                              val d = Vector.sub (deltaV, i)
                              val s2 = Array.sub (soln2, i)
                              val (s1', s2') =
                                if signFlip then
                                  ((s1 - d + pInt) mod pInt, (s2 - d + pInt) mod pInt)
                                else
                                  ((s1 + d) mod pInt, (s2 + d) mod pInt)
                            in
                              Array.update (soln1, i, s1');
                              Array.update (soln2, i, s2')
                            end
                          else ();
                          updateSolns (i + 1)
                        end
                    val () = updateSolns 0
                  in
                    sieveOne (nextP, bNext)
                  end
                else ()
              end
        in
          sieveOne (0, b0)
        end

      fun solveGF2 (rels : rel vector) : IntInf.int option =
        let
          val m = Vector.length rels
          val hWords = (m + 63) div 64
          val parArr = Array.tabulate (m, fn r =>
            let
              val pv = #parity (Vector.sub (rels, r))
            in
              Array.tabulate (parWords, fn w => Vector.sub (pv, w))
            end)
          val histArr = Array.tabulate (m, fn r =>
            let
              val row = Array.array (hWords, 0w0 : Word64.word)
              val w = r div 64
              val b = Word.fromInt (r mod 64)
            in
              Array.update (row, w, Word64.<< (0w1, b));
              row
            end)
          val used = Array.array (m, false)

          fun xorRows (dstRow : int, srcRow : int) =
            let
              val dp = Array.sub (parArr, dstRow)
              val sp = Array.sub (parArr, srcRow)
              val dh = Array.sub (histArr, dstRow)
              val sh = Array.sub (histArr, srcRow)
              fun loopP w =
                if w >= parWords then ()
                else (Array.update (dp, w, Word64.xorb (Array.sub (dp, w), Array.sub (sp, w))); loopP (w + 1))
              fun loopH w =
                if w >= hWords then ()
                else (Array.update (dh, w, Word64.xorb (Array.sub (dh, w), Array.sub (sh, w))); loopH (w + 1))
            in
              loopP 0;
              loopH 0
            end

          fun elimCol col =
            if col >= fbLen then ()
            else
              let
                val w = col div 64
                val mask = Word64.<< (0w1, Word.fromInt (col mod 64))
                fun findPivot r =
                  if r >= m then NONE
                  else if not (Array.sub (used, r)) andalso
                          Word64.andb (Array.sub (Array.sub (parArr, r), w), mask) <> 0w0 then
                    SOME r
                  else findPivot (r + 1)
              in
                case findPivot 0 of
                  NONE => elimCol (col + 1)
                | SOME piv =>
                    let
                      val () = Array.update (used, piv, true)
                      fun clearOthers r =
                        if r >= m then ()
                        else
                          (if r <> piv andalso
                              Word64.andb (Array.sub (Array.sub (parArr, r), w), mask) <> 0w0 then
                             xorRows (r, piv)
                           else ();
                           clearOthers (r + 1))
                    in
                      clearOthers 0;
                      elimCol (col + 1)
                    end
              end
          val () = elimCol 0

          fun testNullRow r =
            if r >= m then NONE
            else if Array.sub (used, r) then testNullRow (r + 1)
            else
              let
                val pr = Array.sub (parArr, r)
                fun isAllZero w =
                  if w >= parWords then true
                  else if Array.sub (pr, w) <> 0w0 then false
                  else isAllZero (w + 1)
              in
                if not (isAllZero 0) then testNullRow (r + 1)
                else
                  let
                    val hr = Array.sub (histArr, r)
                    val expTotal = Array.array (fbLen, 0)
                    val xProd = ref oneI
                    fun accumRel idx =
                      if idx >= m then ()
                      else
                        let
                          val w = idx div 64
                          val mask = Word64.<< (0w1, Word.fromInt (idx mod 64))
                        in
                          if Word64.andb (Array.sub (hr, w), mask) <> 0w0 then
                            let
                              val rel = Vector.sub (rels, idx)
                            in
                              xProd := IntInf.mod (IntInf.* (!xProd, #u rel), n);
                              List.app (fn (fbIdx, e) =>
                                Array.update (expTotal, fbIdx, Array.sub (expTotal, fbIdx) + e)) (#exps rel)
                            end
                          else ();
                          accumRel (idx + 1)
                        end
                    val () = accumRel 0
                    fun buildY (fbIdx, yAcc) =
                      if fbIdx >= fbLen then yAcc
                      else
                        let
                          val halfE = Array.sub (expTotal, fbIdx) div 2
                        in
                          if halfE = 0 then buildY (fbIdx + 1, yAcc)
                          else
                            let
                              val pI =
                                if fbIdx = 1 then twoI
                                else #2 (Vector.sub (oddFB, fbIdx - 2))
                              val pPow = powMod (pI, IntInf.fromInt halfE, n)
                            in
                              buildY (fbIdx + 1, IntInf.mod (IntInf.* (yAcc, pPow), n))
                            end
                        end
                    val y = buildY (1, oneI)
                    val x = !xProd
                    val g = gcd (IntInf.- (x, y), n)
                  in
                    if IntInf.> (g, oneI) andalso IntInf.< (g, n) then SOME g
                    else testNullRow (r + 1)
                  end
              end
        in
          testNullRow 0
        end

      fun drive (seed, extraRounds) =
        case !directFactor of
          SOME g => SOME g
        | NONE =>
            if extraRounds > 4 then NONE
            else if !fullCount < nRelNeeded + extraRounds * 16 then
              (runPolySet seed; drive (seed + 1, extraRounds))
            else
              let
                val rels = Vector.fromList (List.rev (!fullRelsRev))
              in
                case solveGF2 rels of
                  SOME g => SOME g
                | NONE => drive (seed + 1, extraRounds + 1)
              end
    in
      if nOdd < sPrimes + 9 orelse nElig < sPrimes then NONE else drive (0, 0)
    end

  (* ---- Main factor driver ---- *)

  fun factor (opts : opts) (n : IntInf.int) : factorization =
    if n = zeroI then
      {sign = 0, factors = [], provenance = MathError.Proven}
    else if n = oneI then
      {sign = 1, factors = [], provenance = MathError.Proven}
    else if n = IntInf.fromInt ~1 then
      {sign = ~1, factors = [], provenance = MathError.Proven}
    else
      let
        val budget = #budget opts
        val () = MathBudget.checkBits (budget, "FactorInt.factor", MathBits.bitLength n)
        val sign = if IntInf.< (n, zeroI) then ~1 else 1
          val absN = IntInf.abs n
          val prove = #prove opts
          val workUsed = ref 0
          fun spend (w : int) =
            (workUsed := !workUsed + w;
             if !workUsed > #maxFactorWork budget then
               MathError.raiseError
                 (MathError.Budget, "FactorInt.factor",
                  "factoring work exceeded budget (" ^ Int.toString (#maxFactorWork budget) ^ ")")
             else ())

          fun addFactor (p : IntInf.int, e : int, []) = [(p, e)]
            | addFactor (p, e, (q, eq) :: rest) =
                if p = q then (q, eq + e) :: rest
                else if IntInf.< (p, q) then (p, e) :: (q, eq) :: rest
                else (q, eq) :: addFactor (p, e, rest)

          fun stripPower (m, p) =
            let
              fun go (cur, e) =
                let
                  val (q, r) = IntInf.quotRem (cur, p)
                in
                  if r = zeroI then go (q, e + 1) else (cur, e)
                end
            in
              go (m, 0)
            end

          fun checkPrime (p : IntInf.int) : bool =
            if prove then Prime.isPrime p else Prime.isPseudoPrime p

          (* Strip extraPrimes first. *)
          fun applyExtra ([], m, acc, allProven) = (m, acc, allProven)
            | applyExtra (p0 :: ps, m, acc, allProven) =
                let
                  val p = IntInf.abs p0
                in
                  if IntInf.<= (p, oneI) then applyExtra (ps, m, acc, allProven)
                  else
                    let
                      val (m', e) = stripPower (m, p)
                    in
                      if e > 0 then
                        if checkPrime p then
                          applyExtra (ps, m', addFactor (p, e, acc),
                                      allProven andalso (prove orelse IntInf.<= (p, IntInf.fromInt 1000000)))
                        else
                          (* Extra value is composite: leave to general factoring by factoring p later or just splitting m. *)
                          applyExtra (ps, m, acc, allProven)
                      else applyExtra (ps, m, acc, allProven)
                    end
                end
          val (mAfterExtra, accExtra, prov0) = applyExtra (#extraPrimes opts, absN, [], true)

          (* Trial division up to limitOpt (or numSmallPrimes when NONE). *)
          fun trialDivide (m, limOpt, acc) =
            let
              fun loopSmall (i, cur, curAcc) =
                if cur = oneI orelse i >= numSmallPrimes then (cur, curAcc)
                else
                  let
                    val p = Vector.sub (smallPrimes, i)
                    val overLim =
                      case limOpt of
                        NONE => false
                      | SOME lim => IntInf.> (p, lim)
                  in
                    if overLim then (cur, curAcc)
                    else if IntInf.> (IntInf.* (p, p), cur) then
                      (oneI, addFactor (cur, 1, curAcc))
                    else
                      let
                        val (cur', e) = stripPower (cur, p)
                      in
                        loopSmall (i + 1, cur', if e > 0 then addFactor (p, e, curAcc) else curAcc)
                      end
                  end
              val (m1, acc1) = loopSmall (0, m, acc)
            in
              case limOpt of
                NONE => (m1, acc1)
              | SOME lim =>
                  let
                    val lastSmall = Vector.sub (smallPrimes, numSmallPrimes - 1)
                    fun loopOdd (d, cur, curAcc) =
                      if cur = oneI orelse IntInf.> (d, lim) then (cur, curAcc)
                      else if IntInf.> (IntInf.* (d, d), cur) then (oneI, addFactor (cur, 1, curAcc))
                      else
                        let
                          val _ = spend 1
                          val (cur', e) = stripPower (cur, d)
                        in
                          loopOdd (IntInf.+ (d, twoI), cur', if e > 0 then addFactor (d, e, curAcc) else curAcc)
                        end
                  in
                    if m1 = oneI orelse IntInf.<= (lim, lastSmall) then (m1, acc1)
                    else loopOdd (IntInf.+ (lastSmall, twoI), m1, acc1)
                  end
            end

          fun factorComposite (m : IntInf.int, mult : int, acc : (IntInf.int * int) list, prov : bool)
                : (IntInf.int * int) list * bool =
            if m = oneI then (acc, prov)
            else if Prime.isPseudoPrime m then
              let
                val ok = if prove then Prime.isPrime m else true
              in
                (addFactor (m, mult, acc), prov andalso ok)
              end
            else
              case MathBits.isPower (m, NONE) of
                SOME (k, r) => factorComposite (r, mult * k, acc, prov)
              | NONE =>
                  let
                    val bits = MathBits.bitLength m
                    val rhoSteps = if bits <= 75 then 40000 else 12000
                  in
                    case pollardRhoBrent (m, rhoSteps, spend) of
                      SOME g =>
                        let
                          val (acc1, p1) = factorComposite (g, mult, acc, prov)
                        in
                          factorComposite (IntInf.quot (m, g), mult, acc1, p1)
                        end
                    | NONE =>
                        (case squfof (m, spend) of
                           SOME g =>
                             let
                               val (acc1, p1) = factorComposite (g, mult, acc, prov)
                             in
                               factorComposite (IntInf.quot (m, g), mult, acc1, p1)
                             end
                         | NONE =>
                             let
                               fun tryEcm (sigma, maxSigma, b1, b2) =
                                 if sigma > maxSigma then NONE
                                 else
                                   case ecmCurve (m, sigma, b1, b2, spend) of
                                     SOME g => SOME g
                                   | NONE => tryEcm (sigma + 1, maxSigma, b1, b2)
                             in
                               case tryEcm (6, 13, 600, 30000) of
                                 SOME g =>
                                   let
                                     val (acc1, p1) = factorComposite (g, mult, acc, prov)
                                   in
                                     factorComposite (IntInf.quot (m, g), mult, acc1, p1)
                                   end
                               | NONE =>
                                   let
                                     val mpqsRes = if bits <= 215 then siqsFactor (m, spend) else NONE
                                   in
                                     case mpqsRes of
                                       SOME g =>
                                         let
                                           val (acc1, p1) = factorComposite (g, mult, acc, prov)
                                         in
                                           factorComposite (IntInf.quot (m, g), mult, acc1, p1)
                                         end
                                     | NONE =>
                                         let
                                           fun escalate (b1, b2, sig0, count) =
                                             case tryEcm (sig0, sig0 + count - 1, b1, b2) of
                                               SOME g =>
                                                 let
                                                   val (acc1, p1) = factorComposite (g, mult, acc, prov)
                                                 in
                                                   factorComposite (IntInf.quot (m, g), mult, acc1, p1)
                                                 end
                                             | NONE => escalate (b1 * 3, b2 * 3, sig0 + count, count + 10)
                                         in
                                           escalate (4000, 200000, 21, 25)
                                         end
                                   end
                             end)
                  end
        in
          case #trialLimit opts of
            SOME lim =>
              if IntInf.< (lim, zeroI) then
                MathError.raiseError (MathError.Domain, "FactorInt.factor", "trialLimit must be >= 0")
              else
                let
                  val (rem, acc1) = trialDivide (mAfterExtra, SOME lim, accExtra)
                in
                  if rem = oneI then
                    {sign = sign, factors = acc1, provenance = if prov0 then MathError.Proven else MathError.Probable}
                  else if Prime.isPseudoPrime rem then
                    let
                      val ok = if prove then Prime.isPrime rem else false
                    in
                      {sign = sign,
                       factors = addFactor (rem, 1, acc1),
                       provenance = if prov0 andalso ok then MathError.Proven else MathError.Probable}
                    end
                  else
                    {sign = sign, factors = addFactor (rem, 1, acc1), provenance = MathError.Probable}
                end
          | NONE =>
              let
                val (rem, acc1) = trialDivide (mAfterExtra, NONE, accExtra)
                val (finalFactors, allProved) = factorComposite (rem, 1, acc1, prov0)
                val prov =
                  if prove then
                    if allProved then MathError.Proven else MathError.Probable
                  else
                    if List.all (fn (p, _) => IntInf.<= (p, IntInf.fromInt 1000000)) finalFactors then
                      MathError.Proven
                    else MathError.Probable
              in
                {sign = sign, factors = finalFactors, provenance = prov}
              end
        end

  fun factorInt (n : IntInf.int) : factorization = factor defaultOpts n

  fun factorIntProven (n : IntInf.int) : factorization =
    factor {prove = true, trialLimit = NONE, extraPrimes = [], budget = MathBudget.default} n

  fun factorRational (opts : opts) (r : Rational.t)
        : {sign : int, factors : (IntInf.int * int) list, provenance : MathError.provenance} =
    if Rational.isZero r then
      MathError.raiseError (MathError.Domain, "FactorInt.factorRational", "cannot factor zero rational")
    else
      let
        val fnNum = factor opts (Rational.num r)
        val fnDen = factor opts (Rational.den r)
        fun merge ([], ys) = List.map (fn (p, e) => (p, ~e)) ys
          | merge (xs, []) = xs
          | merge ((px, ex) :: xs, (py, ey) :: ys) =
              if px = py then
                let
                  val e = ex - ey
                in
                  if e = 0 then merge (xs, ys) else (px, e) :: merge (xs, ys)
                end
              else if IntInf.< (px, py) then (px, ex) :: merge (xs, (py, ey) :: ys)
              else (py, ~ey) :: merge ((px, ex) :: xs, ys)
        val prov =
          case (#provenance fnNum, #provenance fnDen) of
            (MathError.Proven, MathError.Proven) => MathError.Proven
          | _ => MathError.Probable
      in
        {sign = #sign fnNum, factors = merge (#factors fnNum, #factors fnDen), provenance = prov}
      end

  fun factorBack (f : factorization) : IntInf.int =
    if #sign f = 0 then zeroI
    else
      let
        val prod =
          List.foldl (fn ((p, e), acc) =>
            if e < 0 then
              MathError.raiseError (MathError.Domain, "FactorInt.factorBack", "negative exponent in integer factorization")
            else
              IntInf.* (acc, powInf (p, e))) (IntInf.fromInt (#sign f)) (#factors f)
      in
        prod
      end

  fun factorBackList (pairs : (IntInf.int * int) list, modOpt : IntInf.int option) : IntInf.int =
    case modOpt of
      NONE =>
        List.foldl (fn ((b, e), acc) =>
          if e < 0 then
            if b = oneI then acc
            else if b = IntInf.fromInt ~1 then if e mod 2 = 0 then acc else IntInf.~ acc
            else MathError.raiseError (MathError.Domain, "FactorInt.factorBackList", "negative exponent without modulus")
          else
            IntInf.* (acc, powInf (b, e))) oneI pairs
    | SOME m =>
        if IntInf.<= (m, zeroI) then
          MathError.raiseError (MathError.Domain, "FactorInt.factorBackList", "modulus must be >= 1")
        else
          let
            val ring = Zn.make m
            val res =
              List.foldl (fn ((b, e), acc) =>
                let
                  val bEl = Zn.ofInt (ring, b)
                  val pw = Zn.pow (ring, bEl, IntInf.fromInt e)
                in
                  Zn.mul (ring, acc, pw)
                end) (Zn.one ring) pairs
          in
            Zn.lift res
          end

  (* ---- Divisors and Coppersmith/Lenstra divisorsLenstra ---- *)

  fun sortUniqueInf (xs : IntInf.int list) : IntInf.int list =
    let
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (x :: y :: rest) =
            let
              val (l, r) = split rest
            in
              (x :: l, y :: r)
            end
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            case IntInf.compare (x, y) of
              LESS => x :: merge (xs, y :: ys)
            | GREATER => y :: merge (x :: xs, ys)
            | EQUAL => x :: merge (xs, ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort l =
            let
              val (a, b) = split l
            in
              merge (msort a, msort b)
            end
    in
      msort xs
    end

  fun divisors (n : IntInf.int) : IntInf.int vector =
    if n = zeroI then
      MathError.raiseError (MathError.Domain, "FactorInt.divisors", "zero has infinitely many divisors")
    else
      let
        val {factors, ...} = factorInt (IntInf.abs n)
        fun expand ([], acc) = acc
          | expand ((p, e) :: rest, acc) =
              let
                fun powers (0, cur) = [cur]
                  | powers (k, cur) = cur :: powers (k - 1, IntInf.* (cur, p))
                val pws = powers (e, oneI)
                val nextAcc = List.concat (List.map (fn d => List.map (fn pk => IntInf.* (d, pk)) pws) acc)
              in
                expand (rest, nextAcc)
              end
      in
        Vector.fromList (sortUniqueInf (expand (factors, [oneI])))
      end

  fun divisorsFactored (n : IntInf.int) : (IntInf.int * factorization) vector =
    if n = zeroI then
      MathError.raiseError (MathError.Domain, "FactorInt.divisorsFactored", "zero has infinitely many divisors")
    else
      let
        val {factors, provenance, ...} = factorInt (IntInf.abs n)
        fun expand ([], acc) = acc
          | expand ((p, e) :: rest, acc) =
              let
                fun powers (k, cur, listAcc) =
                  if k > e then List.rev listAcc
                  else powers (k + 1, IntInf.* (cur, p), (k, cur) :: listAcc)
                val pws = powers (0, oneI, [])
                val nextAcc =
                  List.concat
                    (List.map (fn (d, facRev) =>
                       List.map (fn (k, pk) =>
                         (IntInf.* (d, pk), if k = 0 then facRev else (p, k) :: facRev)) pws) acc)
              in
                expand (rest, nextAcc)
              end
        val raw = expand (factors, [(oneI, [])])
        fun cmp ((d1, _), (d2, _)) = IntInf.compare (d1, d2)
        fun split [] = ([], [])
          | split [x] = ([x], [])
          | split (x :: y :: rest) =
              let
                val (l, r) = split rest
              in
                (x :: l, y :: r)
              end
        fun merge ([], ys) = ys
          | merge (xs, []) = xs
          | merge (x :: xs, y :: ys) =
              case cmp (x, y) of
                LESS => x :: merge (xs, y :: ys)
              | _ => y :: merge (x :: xs, ys)
        fun msort [] = []
          | msort [x] = [x]
          | msort l =
              let
                val (a, b) = split l
              in
                merge (msort a, msort b)
              end
        val sorted = msort raw
      in
        Vector.fromList
          (List.map (fn (d, fRev) =>
             (d, {sign = 1, factors = List.rev fRev, provenance = provenance})) sorted)
      end

  fun divisorsLenstra (n0 : IntInf.int, rIn : IntInf.int, s0 : IntInf.int) : IntInf.int list =
    if IntInf.<= (n0, zeroI) orelse IntInf.<= (s0, zeroI) then
      MathError.raiseError (MathError.Domain, "FactorInt.divisorsLenstra", "requires n > 0 and s > 0")
    else
      let
        fun solveCoprime (n : IntInf.int, r0 : IntInf.int, s : IntInf.int) : IntInf.int list =
          if n = oneI then
            if IntInf.mod (oneI, s) = r0 then [oneI] else []
          else if IntInf.<= (n, s) then
            if IntInf.> (r0, zeroI) andalso IntInf.rem (n, r0) = zeroI then [r0] else []
          else if IntInf.<= (IntInf.* (s, IntInf.* (s, s)), n) then
            if MathBits.bitLength n <= 180 then
              List.filter (fn d => IntInf.mod (d, s) = r0) (Vector.foldr (op ::) [] (divisors n))
            else
              MathError.raiseError (MathError.Domain, "FactorInt.divisorsLenstra", "requires s > n^(1/3)")
          else
            let
              val invR0 = Option.valOf (invModOpt (r0, s))
              val r1 = IntInf.mod (IntInf.* (n, invR0), s)
              val c = IntInf.quot (IntInf.- (n, IntInf.* (r0, r1)), s)
              (* Solve s*x*y + r1*x + r0*y = c with x >= 0, y >= 0. *)
              val cands = ref ([] : IntInf.int list)
              val () =
                if IntInf.rem (n, r0) = zeroI then cands := r0 :: !cands else ()
              val () =
                if IntInf.> (r1, zeroI) andalso IntInf.rem (n, r1) = zeroI then
                  cands := IntInf.quot (n, r1) :: !cands
                else ()
              (* Lattice L = {(X, Y) : r1*X + r0*Y = 0 (mod s)}, i.e. Y = u*X (mod s). *)
              val u = IntInf.mod (IntInf.* (IntInf.~ r1, invR0), s)
              (* Particular solution (xP0, yP0) to r1*x + r0*y = c (mod s): (0, c * r0^-1 mod s). *)
              val yPart0 = IntInf.mod (IntInf.* (c, invR0), s)
              val logS = MathBits.bitLength s

              fun tryScale k =
                if k > logS then ()
                else
                  let
                    val (sx, sy) =
                      if k >= 0 then (oneI, IntInf.<< (oneI, Word.fromInt k))
                      else (IntInf.<< (oneI, Word.fromInt (~k)), oneI)
                    (* Rescaled basis of L_k: w1 = (0, sy*s), w2 = (sx, sy*u). *)
                    fun norm2 (vx, vy) = IntInf.+ (IntInf.* (vx, vx), IntInf.* (vy, vy))
                    fun dot ((x1, y1), (x2, y2)) = IntInf.+ (IntInf.* (x1, x2), IntInf.* (y1, y2))
                    fun gaussReduce (v1 as (x1, y1), v2 as (x2, y2)) =
                      let
                        val (a, b) = if IntInf.<= (norm2 v1, norm2 v2) then (v1, v2) else (v2, v1)
                        val na = norm2 a
                        val d = dot (a, b)
                        val twoNa = IntInf.* (twoI, na)
                        val q =
                          if IntInf.>= (d, zeroI) then IntInf.quot (IntInf.+ (IntInf.* (twoI, d), na), twoNa)
                          else IntInf.~ (IntInf.quot (IntInf.+ (IntInf.* (twoI, IntInf.~ d), na), twoNa))
                      in
                        if q = zeroI then (a, b)
                        else
                          let
                            val b' = (IntInf.- (#1 b, IntInf.* (q, #1 a)), IntInf.- (#2 b, IntInf.* (q, #2 a)))
                          in
                            if IntInf.< (norm2 b', na) then gaussReduce (b', a)
                            else (a, b')
                          end
                      end
                    val (v1 as (v1x, v1y), v2 as (v2x, v2y)) =
                      gaussReduce ((zeroI, IntInf.* (sy, s)), (sx, IntInf.* (sy, u)))
                    val det = IntInf.- (IntInf.* (v1x, v2y), IntInf.* (v1y, v2x))
                    (* Reduce particular solution p0 = (0, sy * yPart0) modulo (v1, v2). *)
                    val p0x = zeroI
                    val p0y = IntInf.* (sy, yPart0)
                    val q2 = IntInf.- (IntInf.* (v1x, p0y), IntInf.* (v1y, p0x))
                    val absDet = IntInf.abs det
                    val k2 =
                      let
                        val signDet = if IntInf.< (det, zeroI) then ~1 else 1
                        val qAbs = IntInf.quot (IntInf.+ (IntInf.abs q2, IntInf.~>> (absDet, 0w1)), absDet)
                      in
                        if IntInf.>= (q2, zeroI) then IntInf.* (IntInf.fromInt signDet, qAbs)
                        else IntInf.~ (IntInf.* (IntInf.fromInt signDet, qAbs))
                      end
                    fun testBeta betaInt =
                      let
                        val beta = IntInf.- (IntInf.fromInt betaInt, k2)
                        val bx = IntInf.quot (IntInf.+ (p0x, IntInf.* (beta, v2x)), sx)
                        val by = IntInf.quot (IntInf.+ (p0y, IntInf.* (beta, v2y)), sy)
                        val dx = IntInf.quot (v1x, sx)
                        val dy = IntInf.quot (v1y, sy)
                        (* Substitute x = bx + alpha*dx, y = by + alpha*dy into s*x*y + r1*x + r0*y - c = 0. *)
                        val qA = IntInf.* (s, IntInf.* (dx, dy))
                        val qB = IntInf.+ (IntInf.* (s, IntInf.+ (IntInf.* (bx, dy), IntInf.* (by, dx))),
                                           IntInf.+ (IntInf.* (r1, dx), IntInf.* (r0, dy)))
                        val qC = IntInf.- (IntInf.+ (IntInf.* (s, IntInf.* (bx, by)),
                                                     IntInf.+ (IntInf.* (r1, bx), IntInf.* (r0, by))), c)
                        fun checkAlpha alpha =
                          let
                            val x = IntInf.+ (bx, IntInf.* (alpha, dx))
                            val y = IntInf.+ (by, IntInf.* (alpha, dy))
                          in
                            if IntInf.>= (x, zeroI) andalso IntInf.>= (y, zeroI) then
                              let
                                val d = IntInf.+ (r0, IntInf.* (x, s))
                              in
                                if IntInf.> (d, zeroI) andalso IntInf.rem (n, d) = zeroI then
                                  cands := d :: !cands
                                else ()
                              end
                            else ()
                          end
                      in
                        if qA = zeroI then
                          if qB <> zeroI then
                            let
                              val (alpha, rem) = IntInf.quotRem (IntInf.~ qC, qB)
                            in
                              if rem = zeroI then checkAlpha alpha else ()
                            end
                          else ()
                        else
                          let
                            val disc = IntInf.- (IntInf.* (qB, qB), IntInf.* (fourI, IntInf.* (qA, qC)))
                          in
                            case MathBits.isSquare disc of
                              NONE => ()
                            | SOME sd =>
                                let
                                  val twoA = IntInf.* (twoI, qA)
                                  val (a1, r1q) = IntInf.quotRem (IntInf.+ (IntInf.~ qB, sd), twoA)
                                  val (a2, r2q) = IntInf.quotRem (IntInf.- (IntInf.~ qB, sd), twoA)
                                in
                                  if r1q = zeroI then checkAlpha a1 else ();
                                  if r2q = zeroI then checkAlpha a2 else ()
                                end
                          end
                      end
                    fun loopBeta b =
                      if b > 3 then ()
                      else (testBeta b; loopBeta (b + 1))
                  in
                    loopBeta ~3;
                    tryScale (k + 1)
                  end
            in
              tryScale (~logS);
              sortUniqueInf (!cands)
            end

        fun solveGeneral (n : IntInf.int, rIn : IntInf.int, s : IntInf.int) : IntInf.int list =
          let
            val r0 = IntInf.mod (rIn, s)
          in
            if r0 = zeroI then
              if IntInf.rem (n, s) <> zeroI then []
              else List.map (fn d => IntInf.* (s, d)) (Vector.foldr (op ::) [] (divisors (IntInf.quot (n, s))))
            else
              let
                val g0 = gcd (r0, s)
              in
                if IntInf.> (g0, oneI) then
                  if IntInf.rem (n, g0) <> zeroI then []
                  else List.map (fn d => IntInf.* (g0, d))
                         (solveGeneral (IntInf.quot (n, g0), IntInf.quot (r0, g0), IntInf.quot (s, g0)))
                else
                  let
                    fun stripCommon curN =
                      let
                        val g1 = gcd (curN, s)
                      in
                        if g1 = oneI then curN else stripCommon (IntInf.quot (curN, g1))
                      end
                    val nClean = stripCommon n
                  in
                    solveCoprime (nClean, r0, s)
                  end
              end
          end
      in
        solveGeneral (n0, rIn, s0)
      end
end
