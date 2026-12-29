(* Classical multiplicative arithmetic functions, quadratic/Hilbert symbols,
   Dedekind sums, Ramanujan tau, and finite Dirichlet series arithmetic. *)

structure ArithFn :> ARITH_FN =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val fiveI : IntInf.int = IntInf.fromInt 5
  val sixI : IntInf.int = IntInf.fromInt 6
  val sevenI : IntInf.int = IntInf.fromInt 7
  val eightI : IntInf.int = IntInf.fromInt 8
  val twelveI : IntInf.int = IntInf.fromInt 12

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

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = FactorInt.gcdExt (IntInf.mod (a, m), m)
    in
      if g = oneI then IntInf.mod (u, m)
      else MathError.raiseError (MathError.DivByZero, "ArithFn.invMod", "non-invertible residue")
    end

  (* ---- Classical arithmetic functions ---- *)

  fun eulerPhi (n : IntInf.int) : IntInf.int =
    let
      val a = IntInf.abs n
    in
      if a = zeroI then zeroI
      else if a = oneI then oneI
      else
        let
          val {factors, ...} = FactorInt.factorInt a
          fun mulTerm ((p, e), acc) =
            IntInf.* (acc, IntInf.* (IntInf.- (p, oneI), powInf (p, e - 1)))
        in
          List.foldl mulTerm oneI factors
        end
    end

  fun isTotient (n : IntInf.int) : IntInf.int option =
    if IntInf.<= (n, zeroI) then NONE
    else if n = oneI then SOME oneI
    else if IntInf.andb (n, oneI) <> zeroI then NONE
    else
      let
        val divs = FactorInt.divisors n
        fun collectPrimes (i, acc) =
          if i >= Vector.length divs then acc
          else
            let
              val d = Vector.sub (divs, i)
              val p = IntInf.+ (d, oneI)
              val acc' =
                if IntInf.> (p, twoI) andalso Prime.isPrime p then p :: acc
                else acc
            in
              collectPrimes (i + 1, acc')
            end
        (* Descending order of odd primes p with (p - 1) | n *)
        val candPrimes = collectPrimes (0, [])
        val best : IntInf.int option ref = ref NONE
        fun record cand =
          case !best of
            NONE => best := SOME cand
          | SOME b => if IntInf.< (cand, b) then best := SOME cand else ()
        fun pruned (curK, rem) =
          case !best of
            NONE => false
          | SOME b =>
              if rem = oneI then IntInf.>= (curK, b)
              else IntInf.>= (IntInf.* (curK, IntInf.+ (rem, oneI)), b)
        fun isPow2 x =
          IntInf.> (x, zeroI) andalso IntInf.andb (x, IntInf.- (x, oneI)) = zeroI
        fun search (curK, rem, ps) =
          if pruned (curK, rem) then ()
          else if rem = oneI then record curK
          else
            let
              val () =
                if isPow2 rem then record (IntInf.* (curK, IntInf.* (twoI, rem)))
                else ()
            in
              case ps of
                [] => ()
              | p :: rest =>
                  let
                    val pm1 = IntInf.- (p, oneI)
                    fun tryExps (kMul, phiFactor) =
                      let
                        val (q, r) = IntInf.quotRem (rem, phiFactor)
                      in
                        if r <> zeroI then ()
                        else
                          let
                            val nextK = IntInf.* (curK, kMul)
                          in
                            search (nextK, q, rest);
                            if IntInf.rem (q, p) = zeroI then
                              tryExps (IntInf.* (kMul, p), IntInf.* (phiFactor, p))
                            else ()
                          end
                      end
                    val () =
                      if IntInf.rem (rem, pm1) = zeroI then tryExps (p, pm1)
                      else ()
                  in
                    search (curK, rem, rest)
                  end
            end
      in
        search (oneI, n, candPrimes);
        !best
      end

  fun moebius (n : IntInf.int) : int =
    let
      val a = IntInf.abs n
    in
      if a = zeroI then 0
      else if a = oneI then 1
      else
        let
          val {factors, ...} = FactorInt.factorInt a
          fun go ([], k) = if k mod 2 = 1 then ~1 else 1
            | go ((_, e) :: rest, k) =
                if e > 1 then 0 else go (rest, k + 1)
        in
          go (factors, 0)
        end
    end

  fun numDiv (n : IntInf.int) : IntInf.int =
    let
      val a = IntInf.abs n
    in
      if a = zeroI then zeroI
      else if a = oneI then oneI
      else
        let
          val {factors, ...} = FactorInt.factorInt a
        in
          List.foldl (fn ((_, e), acc) => IntInf.* (acc, IntInf.fromInt (e + 1))) oneI factors
        end
    end

  fun sigma (n : IntInf.int, k : int) : IntInf.int =
    if k < 0 then
      MathError.raiseError (MathError.Domain, "ArithFn.sigma", "exponent k must be >= 0")
    else
      let
        val a = IntInf.abs n
      in
        if a = zeroI then zeroI
        else if a = oneI then oneI
        else if k = 0 then numDiv a
        else
          let
            val {factors, ...} = FactorInt.factorInt a
            fun factorSum (p, e) =
              let
                val pk = powInf (p, k)
                fun loop (i, acc) =
                  if i >= e then acc
                  else loop (i + 1, IntInf.+ (IntInf.* (acc, pk), oneI))
              in
                loop (0, oneI)
              end
          in
            List.foldl (fn (pe, acc) => IntInf.* (acc, factorSum pe)) oneI factors
          end
      end

  fun omega (n : IntInf.int) : int =
    let
      val a = IntInf.abs n
    in
      if a = zeroI orelse a = oneI then 0
      else List.length (#factors (FactorInt.factorInt a))
    end

  fun bigOmega (n : IntInf.int) : int =
    let
      val a = IntInf.abs n
    in
      if a = zeroI orelse a = oneI then 0
      else List.foldl (fn ((_, e), acc) => acc + e) 0 (#factors (FactorInt.factorInt a))
    end

  fun core (n : IntInf.int) : IntInf.int * IntInf.int =
    if n = zeroI then (zeroI, oneI)
    else
      let
        val {factors, ...} = FactorInt.factorInt (IntInf.abs n)
        fun go ((p, e), (c, f)) =
          let
            val c' = if e mod 2 = 1 then IntInf.* (c, p) else c
            val f' = IntInf.* (f, powInf (p, e div 2))
          in
            (c', f')
          end
        val (c0, f0) = List.foldl go (oneI, oneI) factors
      in
        (if IntInf.< (n, zeroI) then IntInf.~ c0 else c0, f0)
      end

  fun coreDisc (n : IntInf.int) : IntInf.int * IntInf.int =
    if n = zeroI then (zeroI, oneI)
    else
      let
        val m4 = IntInf.mod (n, fourI)
      in
        if m4 <> zeroI andalso m4 <> oneI then
          MathError.raiseError
            (MathError.Domain, "ArithFn.coreDisc",
             "discriminant must satisfy n mod 4 in {0, 1}")
        else
          let
            val (c, f) = core n
          in
            if IntInf.mod (c, fourI) = oneI then (c, f)
            else (IntInf.* (fourI, c), IntInf.quot (f, twoI))
          end
      end

  fun isSquareFree (n : IntInf.int) : bool =
    if n = zeroI then false
    else
      let
        val a = IntInf.abs n
      in
        if a = oneI then true
        else if IntInf.rem (a, fourI) = zeroI then false
        else if IntInf.rem (a, IntInf.fromInt 9) = zeroI then false
        else if IntInf.rem (a, IntInf.fromInt 25) = zeroI then false
        else
          List.all (fn (_, e) => e = 1) (#factors (FactorInt.factorInt a))
      end

  fun isFundamental (d : IntInf.int) : bool =
    if d = oneI then true
    else if d = zeroI then false
    else
      let
        val m4 = IntInf.mod (d, fourI)
      in
        if m4 = oneI then isSquareFree d
        else if m4 = zeroI then
          let
            val m = IntInf.quot (d, fourI)
            val mm4 = IntInf.mod (m, fourI)
          in
            (mm4 = twoI orelse mm4 = threeI) andalso isSquareFree m
          end
        else false
      end

  fun isPowerful (n : IntInf.int) : bool =
    let
      val a = IntInf.abs n
    in
      if a = zeroI orelse a = oneI then true
      else List.all (fn (_, e) => e >= 2) (#factors (FactorInt.factorInt a))
    end

  (* ---- Quadratic reciprocity, Hilbert symbol, Dedekind sums, Ramanujan tau ---- *)

  fun kronecker (a0 : IntInf.int, b0 : IntInf.int) : int =
    if b0 = zeroI then
      if IntInf.abs a0 = oneI then 1 else 0
    else
      let
        val (vB, b1Raw) =
          case MathBits.valuation (b0, twoI) of
            SOME p => p
          | NONE => (0, zeroI)
      in
        if vB > 0 andalso IntInf.andb (a0, oneI) = zeroI then 0
        else
          let
            val k0 =
              if vB mod 2 = 1 then
                let
                  val aMod8 = IntInf.toInt (IntInf.andb (a0, sevenI))
                in
                  if aMod8 = 3 orelse aMod8 = 5 then ~1 else 1
                end
              else 1
            val (b1, k1) =
              if IntInf.< (b1Raw, zeroI) then
                (IntInf.~ b1Raw, if IntInf.< (a0, zeroI) then ~k0 else k0)
              else (b1Raw, k0)
            fun loop (a, b, k) =
              if b = oneI then k
              else if a = zeroI then 0
              else
                let
                  val (vA, a1) =
                    case MathBits.valuation (a, twoI) of
                      SOME p => p
                    | NONE => (0, zeroI)
                  val k' =
                    if vA mod 2 = 1 then
                      let
                        val bMod8 = IntInf.toInt (IntInf.andb (b, sevenI))
                      in
                        if bMod8 = 3 orelse bMod8 = 5 then ~k else k
                      end
                    else k
                  val k'' =
                    if IntInf.andb (IntInf.andb (a1, b), twoI) <> zeroI then ~k' else k'
                  val aAbs = IntInf.abs a1
                in
                  loop (IntInf.mod (b, aAbs), aAbs, k'')
                end
          in
            loop (a0, b1, k1)
          end
      end

  fun hilbert (a : Rational.t, b : Rational.t, pOpt : IntInf.int option) : int =
    if Rational.isZero a orelse Rational.isZero b then
      MathError.raiseError (MathError.Domain, "ArithFn.hilbert", "arguments must be nonzero")
    else
      case pOpt of
        NONE =>
          if Rational.sign a < 0 andalso Rational.sign b < 0 then ~1 else 1
      | SOME p =>
          if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
            MathError.raiseError (MathError.Domain, "ArithFn.hilbert", "p must be prime")
          else
            let
              fun squareFreeUnit (r : Rational.t) : int * IntInf.int =
                let
                  val (vn, nu) = Option.valOf (MathBits.valuation (Rational.num r, p))
                  val (vd, du) = Option.valOf (MathBits.valuation (Rational.den r, p))
                  val v = vn - vd
                  val parity = if v mod 2 = 0 then 0 else 1
                in
                  (parity, IntInf.* (nu, du))
                end
              val (alpha, u) = squareFreeUnit a
              val (beta, v) = squareFreeUnit b
            in
              if p = twoI then
                let
                  fun eps x = if IntInf.andb (x, threeI) = threeI then 1 else 0
                  fun omega2 x =
                    let
                      val m8 = IntInf.toInt (IntInf.andb (x, sevenI))
                    in
                      if m8 = 3 orelse m8 = 5 then 1 else 0
                    end
                  val e = (eps u * eps v + alpha * omega2 v + beta * omega2 u) mod 2
                in
                  if e = 0 then 1 else ~1
                end
              else
                let
                  val s1 =
                    if alpha = 1 andalso beta = 1
                       andalso IntInf.andb (IntInf.- (p, oneI), twoI) <> zeroI
                    then ~1 else 1
                  val s2 = if beta = 1 then kronecker (u, p) else 1
                  val s3 = if alpha = 1 then kronecker (v, p) else 1
                in
                  s1 * s2 * s3
                end
            end

  fun sumDedekind (h : IntInf.int, k : IntInf.int) : Rational.t =
    if IntInf.<= (k, zeroI) then
      MathError.raiseError (MathError.Domain, "ArithFn.sumDedekind", "k must be positive")
    else
      let
        val g = FactorInt.gcd (h, k)
      in
        if g <> oneI then
          MathError.raiseError (MathError.Domain, "ArithFn.sumDedekind", "h and k must be coprime")
        else if k = oneI then Rational.zero
        else
          let
            val h0 = IntInf.mod (h, k)
            fun euclid (a, b, sign, qSum, mOdd) =
              if b = zeroI then (qSum, mOdd)
              else
                let
                  val (q, r) = IntInf.quotRem (a, b)
                  val qSum' = if sign > 0 then IntInf.+ (qSum, q) else IntInf.- (qSum, q)
                in
                  euclid (b, r, ~sign, qSum', not mOdd)
                end
            val (qSum, mOdd) = euclid (k, h0, 1, zeroI, false)
            val hInv = invMod (h0, k)
            val hTerm = if mOdd then hInv else IntInf.- (hInv, k)
            val qPart =
              if mOdd then IntInf.* (k, IntInf.- (qSum, threeI))
              else IntInf.* (k, qSum)
            val num = IntInf.+ (qPart, IntInf.+ (h0, hTerm))
          in
            Rational.make (num, IntInf.* (twelveI, k))
          end
      end

  local
    fun nieburTauPrime (p : int) : IntInf.int =
      let
        val sigArr = Array.array (p + 1, zeroI)
        fun fillD d =
          if d > p then ()
          else
            let
              val dI = IntInf.fromInt d
              fun mark m =
                if m > p then ()
                else
                  (Array.update (sigArr, m, IntInf.+ (Array.sub (sigArr, m), dI));
                   mark (m + d))
            in
              mark d;
              fillD (d + 1)
            end
        val () = fillD 1
        val pI = IntInf.fromInt p
        val p2 = IntInf.* (pI, pI)
        val p4 = IntInf.* (p2, p2)
        val c18p2 = IntInf.* (IntInf.fromInt 18, p2)
        val c52p = IntInf.* (IntInf.fromInt 52, pI)
        val c35 = IntInf.fromInt 35
        fun loop (k, acc) =
          if k >= p then acc
          else
            let
              val kI = IntInf.fromInt k
              val k2 = IntInf.* (kI, kI)
              val poly =
                IntInf.* (k2, IntInf.+ (IntInf.- (IntInf.* (c35, k2), IntInf.* (c52p, kI)), c18p2))
              val prodSig = IntInf.* (Array.sub (sigArr, k), Array.sub (sigArr, p - k))
            in
              loop (k + 1, IntInf.+ (acc, IntInf.* (poly, prodSig)))
            end
        val sumVal = loop (1, zeroI)
      in
        IntInf.- (IntInf.* (p4, IntInf.+ (pI, oneI)), IntInf.* (IntInf.fromInt 24, sumVal))
      end

    (* Local Hurwitz class number H(n) for Eichler-Selberg trace formula on large primes *)
    fun hurwitzNum (n : IntInf.int) : Rational.t =
      if n = zeroI then Rational.make (IntInf.fromInt ~1, twelveI)
      else
        let
          val m4 = IntInf.toInt (IntInf.mod (n, fourI))
        in
          if m4 = 1 orelse m4 = 2 then Rational.zero
          else
            let
              val d = IntInf.~ n
              val maxA = #1 (MathBits.sqrtInt (IntInf.quot (n, threeI)))
              fun loopA (a, acc) =
                if IntInf.> (a, maxA) then acc
                else
                  let
                    val bStart = if IntInf.andb (n, oneI) = zeroI then zeroI else oneI
                    fun loopB (b, bAcc) =
                      if IntInf.> (b, a) then bAcc
                      else
                        let
                          val num = IntInf.+ (IntInf.* (b, b), n)
                          val fourA = IntInf.* (fourI, a)
                          val (c, r) = IntInf.quotRem (num, fourA)
                          val bAcc' =
                            if r <> zeroI orelse IntInf.< (c, a) then bAcc
                            else
                              let
                                fun contrib (bSign) =
                                  let
                                    val g = FactorInt.gcd (a, FactorInt.gcd (bSign, c))
                                    val a0 = IntInf.quot (a, g)
                                    val b0 = IntInf.quot (bSign, g)
                                    val c0 = IntInf.quot (c, g)
                                    val w =
                                      if a0 = oneI andalso b0 = zeroI andalso c0 = oneI then twoI
                                      else if a0 = oneI andalso IntInf.abs b0 = oneI andalso c0 = oneI then threeI
                                      else oneI
                                  in
                                    Rational.make (oneI, w)
                                  end
                                val w1 = contrib b
                                val w2 =
                                  if b > zeroI andalso b < a andalso IntInf.< (a, c) then contrib (IntInf.~ b)
                                  else Rational.zero
                              in
                                Rational.+ (bAcc, Rational.+ (w1, w2))
                              end
                        in
                          loopB (IntInf.+ (b, twoI), bAcc')
                        end
                  in
                    loopA (IntInf.+ (a, oneI), loopB (bStart, acc))
                  end
            in
              loopA (oneI, Rational.zero)
            end
        end

    fun eichlerSelbergPrime (p : IntInf.int) : IntInf.int =
      let
        val p2 = IntInf.* (p, p)
        val p3 = IntInf.* (p2, p)
        val p4 = IntInf.* (p2, p2)
        val p5 = IntInf.* (p4, p)
        fun poly12 (t : IntInf.int) : IntInf.int =
          let
            val t2 = IntInf.* (t, t)
            val t4 = IntInf.* (t2, t2)
            val t6 = IntInf.* (t4, t2)
            val t8 = IntInf.* (t4, t4)
            val t10 = IntInf.* (t8, t2)
          in
            IntInf.-
              (IntInf.+
                 (IntInf.-
                    (IntInf.+
                       (IntInf.- (t10, IntInf.* (IntInf.fromInt 9, IntInf.* (t8, p))),
                        IntInf.* (IntInf.fromInt 28, IntInf.* (t6, p2))),
                     IntInf.* (IntInf.fromInt 35, IntInf.* (t4, p3))),
                  IntInf.* (IntInf.fromInt 15, IntInf.* (t2, p4))),
               p5)
          end
        val fourP = IntInf.* (fourI, p)
        val tMax = #1 (MathBits.sqrtInt fourP)
        val s0 = Rational.* (Rational.fromIntInf (poly12 zeroI), hurwitzNum fourP)
        fun loop (t, acc) =
          if IntInf.> (t, tMax) then acc
          else
            let
              val d = IntInf.- (fourP, IntInf.* (t, t))
              val term = Rational.* (Rational.fromIntInf (IntInf.* (twoI, poly12 t)), hurwitzNum d)
            in
              loop (IntInf.+ (t, oneI), Rational.+ (acc, term))
            end
        val total = loop (oneI, s0)
        val tauQ = Rational.- (Rational.fromInt ~1, Rational.* (Rational.make (oneI, twoI), total))
      in
        Rational.num tauQ
      end

    fun tauPrime (p : IntInf.int) : IntInf.int =
      if IntInf.<= (p, IntInf.fromInt 5000) then nieburTauPrime (IntInf.toInt p)
      else eichlerSelbergPrime p
  in
    fun ramanujanTau (n : IntInf.int) : IntInf.int =
      if IntInf.< (n, oneI) then
        MathError.raiseError (MathError.Domain, "ArithFn.ramanujanTau", "n must be >= 1")
      else if n = oneI then oneI
      else
        let
          val {factors, ...} = FactorInt.factorInt n
          fun tauPow (p, e) =
            let
              val tp = tauPrime p
              val p11 = powInf (p, 11)
              fun step (i, tPrev, tCurr) =
                if i >= e then tCurr
                else
                  let
                    val tNext = IntInf.- (IntInf.* (tp, tCurr), IntInf.* (p11, tPrev))
                  in
                    step (i + 1, tCurr, tNext)
                  end
            in
              step (1, oneI, tp)
            end
        in
          List.foldl (fn (pe, acc) => IntInf.* (acc, tauPow pe)) oneI factors
        end
  end

  (* ---- Divisor sums and Dirichlet series ---- *)

  fun sumDiv (ctx : 'a RingCtx.ring_ctx) (n : IntInf.int, f : IntInf.int -> 'a) : 'a =
    if n = zeroI then
      MathError.raiseError (MathError.Domain, "ArithFn.sumDiv", "n must be nonzero")
    else
      let
        val ds = FactorInt.divisors (IntInf.abs n)
      in
        Vector.foldl (fn (d, acc) => #add ctx (acc, f d)) (#zero ctx) ds
      end

  fun sumDivMult (ctx : 'a RingCtx.ring_ctx) (n : IntInf.int, f : IntInf.int * int -> 'a) : 'a =
    if n = zeroI then
      MathError.raiseError (MathError.Domain, "ArithFn.sumDivMult", "n must be nonzero")
    else
      let
        val {factors, ...} = FactorInt.factorInt (IntInf.abs n)
        fun sumPrime (p, e) =
          let
            fun go (j, acc) =
              if j > e then acc
              else go (j + 1, #add ctx (acc, f (p, j)))
          in
            go (1, #one ctx)
          end
      in
        List.foldl (fn (pe, acc) => #mul ctx (acc, sumPrime pe)) (#one ctx) factors
      end

  fun dirMul (ctx : 'a RingCtx.ring_ctx) (a : 'a vector, b : 'a vector) : 'a vector =
    let
      val n = Int.min (Vector.length a, Vector.length b)
      val arr = Array.array (n, #zero ctx)
      fun loopI i =
        if i > n then ()
        else
          let
            val ai = Vector.sub (a, i - 1)
            fun loopJ j =
              let
                val ij = i * j
              in
                if ij > n then ()
                else
                  (Array.update
                     (arr, ij - 1,
                      #add ctx (Array.sub (arr, ij - 1), #mul ctx (ai, Vector.sub (b, j - 1))));
                   loopJ (j + 1))
              end
          in
            if not (#isZero ctx ai) then loopJ 1 else ();
            loopI (i + 1)
          end
    in
      loopI 1;
      Array.vector arr
    end

  fun dirDiv (ctx : 'a RingCtx.ring_ctx) (a : 'a vector, b : 'a vector) : 'a vector =
    let
      val n = Int.min (Vector.length a, Vector.length b)
    in
      if n = 0 then Vector.fromList []
      else
        let
          val b1 = Vector.sub (b, 0)
          val invB1 =
            case #invOpt ctx b1 of
              SOME inv => inv
            | NONE =>
                MathError.raiseError
                  (MathError.DivByZero, "ArithFn.dirDiv",
                   "leading Dirichlet coefficient b(1) is not invertible")
          val acc = Array.array (n, #zero ctx)
          val res = Array.array (n, #zero ctx)
          fun loopI i =
            if i > n then ()
            else
              let
                val diff = #sub ctx (Vector.sub (a, i - 1), Array.sub (acc, i - 1))
                val ci = #mul ctx (diff, invB1)
                val () = Array.update (res, i - 1, ci)
                fun loopJ j =
                  let
                    val ij = i * j
                  in
                    if ij > n then ()
                    else
                      (Array.update
                         (acc, ij - 1,
                          #add ctx (Array.sub (acc, ij - 1), #mul ctx (ci, Vector.sub (b, j - 1))));
                       loopJ (j + 1))
                  end
              in
                if not (#isZero ctx ci) then loopJ 2 else ();
                loopI (i + 1)
              end
        in
          loopI 1;
          Array.vector res
        end
    end

  fun dirEuler (ctx : 'a RingCtx.ring_ctx) (localFactor : IntInf.int -> 'a vector, maxN : int) : 'a vector =
    if maxN < 0 then
      MathError.raiseError (MathError.Domain, "ArithFn.dirEuler", "maxN must be >= 0")
    else if maxN = 0 then Vector.fromList []
    else
      let
        val res = Array.array (maxN, #zero ctx)
        val () = Array.update (res, 0, #one ctx)
        val ps = Prime.primesInRange (twoI, IntInf.fromInt maxN)
        fun applyPrime pI =
          let
            val p = IntInf.toInt pI
            val fp = localFactor pI
            val d = Vector.length fp - 1
          in
            if d < 0 then
              MathError.raiseError
                (MathError.Domain, "ArithFn.dirEuler", "local factor polynomial cannot be empty")
            else
              let
                val c0 = Vector.sub (fp, 0)
                val invC0 =
                  case #invOpt ctx c0 of
                    SOME v => v
                  | NONE =>
                      MathError.raiseError
                        (MathError.DivByZero, "ArithFn.dirEuler",
                         "local factor constant term is not invertible")
                (* Compute maxK such that p^maxK <= maxN *)
                fun findMaxK (pw, k) =
                  if pw > maxN div p then k else findMaxK (pw * p, k + 1)
                val maxK = findMaxK (1, 0)
                val bArr = Array.array (maxK + 1, #zero ctx)
                val () = Array.update (bArr, 0, invC0)
                fun computeB k =
                  if k > maxK then ()
                  else
                    let
                      val lim = Int.min (k, d)
                      fun sumJ (j, acc) =
                        if j > lim then acc
                        else sumJ (j + 1, #add ctx (acc, #mul ctx (Vector.sub (fp, j), Array.sub (bArr, k - j))))
                      val bk = #mul ctx (#neg ctx invC0, sumJ (1, #zero ctx))
                    in
                      Array.update (bArr, k, bk);
                      computeB (k + 1)
                    end
                val () = computeB 1
                fun sumPow (m, k, acc) =
                  let
                    val q = m div p
                  in
                    if m mod p <> 0 orelse k + 1 > maxK then acc
                    else
                      let
                        val term = #mul ctx (Array.sub (res, q - 1), Array.sub (bArr, k + 1))
                      in
                        sumPow (q, k + 1, #add ctx (acc, term))
                      end
                  end
                fun updateAll n =
                  if n < 1 then ()
                  else
                    let
                      val baseTerm = #mul ctx (Array.sub (res, n - 1), invC0)
                      val total = sumPow (n, 0, baseTerm)
                    in
                      Array.update (res, n - 1, total);
                      updateAll (n - 1)
                    end
                fun updateMults n =
                  if n < p then ()
                  else
                    let
                      val baseTerm = Array.sub (res, n - 1)
                      val total = sumPow (n, 0, baseTerm)
                    in
                      Array.update (res, n - 1, total);
                      updateMults (n - p)
                    end
              in
                if #equal ctx (invC0, #one ctx) then updateMults ((maxN div p) * p)
                else updateAll maxN
              end
          end
      in
        Vector.app applyPrime ps;
        Array.vector res
      end

  fun dirPowers (prec : int) (n : int, s : ComplexBall.t) : ComplexBall.t vector =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "ArithFn.dirPowers", "prec must be >= 1")
    else if n < 0 then
      MathError.raiseError (MathError.Domain, "ArithFn.dirPowers", "n must be >= 0")
    else if n = 0 then Vector.fromList []
    else
      let
        val wp = prec + 24
        val spf = Array.array (n + 1, 0)
        fun sieve i =
          if i > n then ()
          else
            (if Array.sub (spf, i) = 0 then
               let
                 fun mark j =
                   if j > n then ()
                   else (if Array.sub (spf, j) = 0 then Array.update (spf, j, i) else (); mark (j + i))
               in
                 mark i
               end
             else ();
             sieve (i + 1))
        val () = sieve 2
        val vals = Array.array (n, ComplexBall.one)
        fun fill k =
          if k > n then ()
          else
            let
              val v =
                if k = 1 then ComplexBall.one
                else
                  let
                    val p = Array.sub (spf, k)
                  in
                    if p = k then
                      let
                        val lnp = RealElem.ln wp (RealBall.fromInt k)
                      in
                        ComplexElem.exp wp (ComplexBall.scale wp (lnp, s))
                      end
                    else
                      ComplexBall.mul wp (Array.sub (vals, p - 1), Array.sub (vals, (k div p) - 1))
                  end
            in
              Array.update (vals, k - 1, v);
              fill (k + 1)
            end
      in
        fill 1;
        Array.vector vals
      end

  fun dirPowersSum (prec : int) (n : int, s : ComplexBall.t, fOpt : (IntInf.int -> ComplexBall.t) option) : ComplexBall.t =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "ArithFn.dirPowersSum", "prec must be >= 1")
    else if n < 0 then
      MathError.raiseError (MathError.Domain, "ArithFn.dirPowersSum", "n must be >= 0")
    else if n = 0 then ComplexBall.zero
    else
      let
        val wp = prec + 24
        val pw = dirPowers prec (n, s)
        fun loop (k, acc) =
          if k > n then acc
          else
            let
              val term =
                case fOpt of
                  NONE => Vector.sub (pw, k - 1)
                | SOME f => ComplexBall.mul wp (f (IntInf.fromInt k), Vector.sub (pw, k - 1))
            in
              loop (k + 1, ComplexBall.add wp (acc, term))
            end
      in
        loop (1, ComplexBall.zero)
      end

  (* ---- Rational continued fractions ---- *)

  fun contFracRat (r : Rational.t) : IntInf.int list =
    let
      fun go (cur, acc) =
        let
          val a = Rational.floor cur
          val rem = Rational.- (cur, Rational.fromIntInf a)
        in
          if Rational.isZero rem then List.rev (a :: acc)
          else go (Rational.inv rem, a :: acc)
        end
    in
      go (r, [])
    end

  fun contFracPnqn (terms : IntInf.int list, keepAll : bool) : (IntInf.int * IntInf.int) list =
    case terms of
      [] => []
    | a0 :: rest =>
        let
          fun go ([], _, _, pCur, qCur, acc) =
                if keepAll then List.rev acc else [(pCur, qCur)]
            | go (a :: rs, pPrev, qPrev, pCur, qCur, acc) =
                let
                  val pNext = IntInf.+ (IntInf.* (a, pCur), pPrev)
                  val qNext = IntInf.+ (IntInf.* (a, qCur), qPrev)
                in
                  go (rs, pCur, qCur, pNext, qNext, (pNext, qNext) :: acc)
                end
        in
          go (rest, oneI, zeroI, a0, oneI, [(a0, oneI)])
        end

  (* ---- Shared exact integer LLL core (Cohen Algorithm 2.6.7 + 2.6.8 MLLL) ---- *)

  local
    fun checkDelta (oper : string, delta : Rational.t) : IntInf.int * IntInf.int =
      let
        val q14 = Rational.make (oneI, fourI)
      in
        if Rational.<= (delta, q14) orelse Rational.> (delta, Rational.one) then
          MathError.raiseError (MathError.Domain, oper, "delta must satisfy 1/4 < delta <= 1")
        else
          (Rational.num delta, Rational.den delta)
      end

    fun roundDivNearest (num : IntInf.int, den : IntInf.int) : IntInf.int =
      let
        val twoNum = IntInf.* (twoI, num)
        val shifted =
          if IntInf.>= (num, zeroI) then IntInf.+ (twoNum, den)
          else IntInf.- (twoNum, den)
        val twoDen = IntInf.* (twoI, den)
      in
        IntInf.quot (shifted, twoDen)
      end

    fun lllGramImpl (oper : string, delta : Rational.t, gram : IntInf.int array array) : {
      u : IntInf.int array array,
      d : IntInf.int array,
      lam : IntInf.int array array,
      zeroCount : int
    } =
      let
        val (aLov, bLov) = checkDelta (oper, delta)
        val n = Array.length gram
        fun checkSquare i =
          if i >= n then ()
          else if Array.length (Array.sub (gram, i)) <> n then
            MathError.raiseError (MathError.DimensionMismatch, oper, "gram matrix must be square")
          else checkSquare (i + 1)
        val () = checkSquare 0
        fun checkSym (i, j) =
          if i >= n then ()
          else if j >= n then checkSym (i + 1, i + 2)
          else if Array.sub (Array.sub (gram, i), j) <> Array.sub (Array.sub (gram, j), i) then
            MathError.raiseError (MathError.Domain, oper, "gram matrix must be symmetric")
          else checkSym (i, j + 1)
        val () = checkSym (0, 1)
      in
        if n = 0 then
          {u = Array.fromList [],
           d = Array.fromList [oneI],
           lam = Array.fromList [],
           zeroCount = 0}
        else
          let
            val g = Array.tabulate (n, fn i =>
              Array.tabulate (n, fn j => Array.sub (Array.sub (gram, i), j)))
            val u = Array.tabulate (n, fn i =>
              Array.tabulate (n, fn j => if i = j then oneI else zeroI))
            val d = Array.array (n + 1, oneI)
            val lam = Array.tabulate (n, fn _ => Array.array (n, zeroI))
            val z = ref 0
            val kmax = ref ~1

            fun gSub (i, j) = Array.sub (Array.sub (g, i), j)
            fun gSet (i, j, x) = Array.update (Array.sub (g, i), j, x)
            fun uSub (i, j) = Array.sub (Array.sub (u, i), j)
            fun uSet (i, j, x) = Array.update (Array.sub (u, i), j, x)

            fun checkRowAllZero k =
              let
                fun go j =
                  if j >= n then ()
                  else if gSub (k, j) <> zeroI then
                    MathError.raiseError (MathError.Domain, oper, "gram matrix is not positive semidefinite")
                  else go (j + 1)
              in
                go 0
              end

            fun reduceCol (k, l, q) =
              if q = zeroI then ()
              else
                let
                  fun updU i =
                    if i >= n then ()
                    else (uSet (i, k, IntInf.- (uSub (i, k), IntInf.* (q, uSub (i, l)))); updU (i + 1))
                  val gkk = gSub (k, k)
                  val gkl = gSub (k, l)
                  val gll = gSub (l, l)
                  val newGkk =
                    IntInf.+ (IntInf.- (gkk, IntInf.* (twoI, IntInf.* (q, gkl))),
                              IntInf.* (IntInf.* (q, q), gll))
                  fun updG j =
                    if j >= n then ()
                    else if j = k then updG (j + 1)
                    else
                      let
                        val v = IntInf.- (gSub (k, j), IntInf.* (q, gSub (l, j)))
                      in
                        gSet (k, j, v);
                        gSet (j, k, v);
                        updG (j + 1)
                      end
                in
                  updU 0;
                  updG 0;
                  gSet (k, k, newGkk)
                end

            fun swapCols (k, l) =
              if k = l then ()
              else
                let
                  fun swU i =
                    if i >= n then ()
                    else
                      let val t = uSub (i, k) in
                        uSet (i, k, uSub (i, l));
                        uSet (i, l, t);
                        swU (i + 1)
                      end
                  fun swRow i =
                    if i >= n then ()
                    else
                      let val t = gSub (k, i) in
                        gSet (k, i, gSub (l, i));
                        gSet (l, i, t);
                        swRow (i + 1)
                      end
                  fun swCol i =
                    if i >= n then ()
                    else
                      let val t = gSub (i, k) in
                        gSet (i, k, gSub (i, l));
                        gSet (i, l, t);
                        swCol (i + 1)
                      end
                in
                  swU 0;
                  swRow 0;
                  swCol 0
                end

            fun moveZeroToFront k =
              let
                val z0 = !z
                val km = !kmax
                fun step j =
                  if j <= z0 then ()
                  else (swapCols (j, j - 1); step (j - 1))
                fun shiftD j =
                  if j <= z0 then ()
                  else (Array.update (d, j + 1, Array.sub (d, j)); shiftD (j - 1))
                fun shiftLam i =
                  if i <= z0 + 1 then ()
                  else
                    let
                      val rowDst = Array.sub (lam, i)
                      val rowSrc = Array.sub (lam, i - 1)
                      fun cp j =
                        if j <= z0 then ()
                        else (Array.update (rowDst, j, Array.sub (rowSrc, j - 1)); cp (j - 1))
                    in
                      cp (i - 1);
                      shiftLam (i - 1)
                    end
              in
                step k;
                shiftD (km + 1);
                Array.update (d, z0 + 1, oneI);
                shiftLam (km + 1);
                z := z0 + 1;
                kmax := km + 1
              end

            fun redi (kIdx, l) =
              let
                val lamK = Array.sub (lam, kIdx)
                val lamKL = Array.sub (lamK, l)
                val dLp1 = Array.sub (d, l + 1)
              in
                if IntInf.> (IntInf.* (twoI, IntInf.abs lamKL), dLp1) then
                  let
                    val q = roundDivNearest (lamKL, dLp1)
                    val lamL = Array.sub (lam, l)
                    fun updLam i =
                      if i >= l then ()
                      else
                        (Array.update (lamK, i, IntInf.- (Array.sub (lamK, i), IntInf.* (q, Array.sub (lamL, i))));
                         updLam (i + 1))
                  in
                    reduceCol (kIdx, l, q);
                    Array.update (lamK, l, IntInf.- (lamKL, IntInf.* (q, dLp1)));
                    updLam (!z)
                  end
                else ()
              end

            fun swapi kIdx =
              let
                val () = swapCols (kIdx, kIdx - 1)
                val lamK = Array.sub (lam, kIdx)
                val lamKm1 = Array.sub (lam, kIdx - 1)
                fun swapPrev j =
                  if j >= kIdx - 1 then ()
                  else
                    let val t = Array.sub (lamK, j) in
                      Array.update (lamK, j, Array.sub (lamKm1, j));
                      Array.update (lamKm1, j, t);
                      swapPrev (j + 1)
                    end
                val () = swapPrev (!z)
                val lamVal = Array.sub (lamK, kIdx - 1)
                val dKm1 = Array.sub (d, kIdx - 1)
                val dK = Array.sub (d, kIdx)
                val dKp1 = Array.sub (d, kIdx + 1)
                val newDK = IntInf.quot (IntInf.+ (IntInf.* (dKp1, dKm1), IntInf.* (lamVal, lamVal)), dK)
                val km = !kmax
                fun updRest i =
                  if i > km then ()
                  else
                    let
                      val lamI = Array.sub (lam, i)
                      val t = Array.sub (lamI, kIdx)
                      val likm1 = Array.sub (lamI, kIdx - 1)
                      val newLikm1 = IntInf.quot (IntInf.+ (IntInf.* (lamVal, likm1), IntInf.* (dKm1, t)), dK)
                      val newLik = IntInf.quot (IntInf.- (IntInf.* (dKp1, likm1), IntInf.* (lamVal, t)), dK)
                    in
                      Array.update (lamI, kIdx - 1, newLikm1);
                      Array.update (lamI, kIdx, newLik);
                      updRest (i + 1)
                    end
              in
                updRest (kIdx + 1);
                Array.update (d, kIdx, newDK)
              end

            fun computeGS kIdx =
              let
                val z0 = !z
                val lamK = Array.sub (lam, kIdx)
                fun loopJ j =
                  if j > kIdx then ()
                  else
                    let
                      val lamJ = Array.sub (lam, j)
                      fun inner (l, acc) =
                        if l >= j then acc
                        else
                          let
                            val num = IntInf.- (IntInf.* (Array.sub (d, l + 1), acc),
                                                IntInf.* (Array.sub (lamK, l), Array.sub (lamJ, l)))
                          in
                            inner (l + 1, IntInf.quot (num, Array.sub (d, l)))
                          end
                      val uFinal = inner (z0, gSub (kIdx, j))
                    in
                      if j < kIdx then Array.update (lamK, j, uFinal)
                      else Array.update (d, kIdx + 1, uFinal);
                      loopJ (j + 1)
                    end
              in
                loopJ z0
              end

            fun mainLoop kIdx =
              if kIdx >= n then ()
              else if kIdx > !kmax then
                let
                  val gkk = gSub (kIdx, kIdx)
                in
                  if IntInf.< (gkk, zeroI) then
                    MathError.raiseError (MathError.Domain, oper, "gram matrix is not positive semidefinite")
                  else if gkk = zeroI then
                    (checkRowAllZero kIdx;
                     moveZeroToFront kIdx;
                     mainLoop (kIdx + 1))
                  else
                    let
                      val () = computeGS kIdx
                      val dKp1 = Array.sub (d, kIdx + 1)
                    in
                      if IntInf.< (dKp1, zeroI) then
                        MathError.raiseError (MathError.Domain, oper, "gram matrix is not positive semidefinite")
                      else if IntInf.> (dKp1, zeroI) then
                        (kmax := kIdx;
                         mainLoop kIdx)
                      else
                        let
                          val z0 = !z
                          fun redAll l =
                            if l < z0 then ()
                            else (redi (kIdx, l); redAll (l - 1))
                          val () = redAll (kIdx - 1)
                          val gkk2 = gSub (kIdx, kIdx)
                        in
                          if IntInf.< (gkk2, zeroI) then
                            MathError.raiseError (MathError.Domain, oper, "gram matrix is not positive semidefinite")
                          else if gkk2 = zeroI then
                            (checkRowAllZero kIdx;
                             moveZeroToFront kIdx;
                             mainLoop (kIdx + 1))
                          else
                            let
                              val lamK = Array.sub (lam, kIdx)
                              val lamVal = Array.sub (lamK, kIdx - 1)
                              val dK = Array.sub (d, kIdx)
                              val () = swapCols (kIdx, kIdx - 1)
                            in
                              if lamVal = zeroI then
                                (kmax := kIdx - 2;
                                 Array.update (d, kIdx, oneI);
                                 mainLoop (kIdx - 1))
                              else
                                let
                                  val lamKm1 = Array.sub (lam, kIdx - 1)
                                  fun cpJ j =
                                    if j >= kIdx - 1 then ()
                                    else (Array.update (lamKm1, j, Array.sub (lamK, j)); cpJ (j + 1))
                                  val newDK = IntInf.quot (IntInf.* (lamVal, lamVal), dK)
                                in
                                  cpJ z0;
                                  Array.update (d, kIdx, newDK);
                                  kmax := kIdx - 1;
                                  mainLoop (Int.max (z0 + 1, kIdx - 1))
                                end
                            end
                        end
                    end
                end
              else if kIdx <= !z then
                mainLoop (!z + 1)
              else
                let
                  val () = redi (kIdx, kIdx - 1)
                  val lamVal = Array.sub (Array.sub (lam, kIdx), kIdx - 1)
                  val lhs =
                    IntInf.* (bLov,
                      IntInf.+ (IntInf.* (Array.sub (d, kIdx + 1), Array.sub (d, kIdx - 1)),
                                IntInf.* (lamVal, lamVal)))
                  val rhs = IntInf.* (aLov, IntInf.* (Array.sub (d, kIdx), Array.sub (d, kIdx)))
                in
                  if IntInf.< (lhs, rhs) then
                    (swapi kIdx;
                     mainLoop (Int.max (!z + 1, kIdx - 1)))
                  else
                    let
                      val z0 = !z
                      fun redRest l =
                        if l < z0 then ()
                        else (redi (kIdx, l); redRest (l - 1))
                    in
                      redRest (kIdx - 2);
                      mainLoop (kIdx + 1)
                    end
                end

            val () = mainLoop 0
          in
            {u = u, d = d, lam = lam, zeroCount = !z}
          end
      end
  in
    fun lllGramCore {delta : Rational.t} (gram : IntInf.int array array) =
      lllGramImpl ("ArithFn.lllGramCore", delta, gram)

    fun integralLll {delta : Rational.t} (rows : IntInf.int list list)
        : IntInf.int array array * IntInf.int array =
      let
        val _ = checkDelta ("ArithFn.integralLll", delta)
        val m = List.length rows
      in
        if m = 0 then (Array.fromList [], Array.fromList [oneI])
        else
          let
            val bIn = Array.fromList (List.map Array.fromList rows)
            val ncols = Array.length (Array.sub (bIn, 0))
            fun checkLen i =
              if i >= m then ()
              else if Array.length (Array.sub (bIn, i)) <> ncols then
                MathError.raiseError
                  (MathError.DimensionMismatch, "ArithFn.integralLll",
                   "rows must have equal length")
              else checkLen (i + 1)
            val () = checkLen 1
            fun dotRows (i, j) =
              let
                val ri = Array.sub (bIn, i)
                val rj = Array.sub (bIn, j)
                fun loop (c, acc) =
                  if c >= ncols then acc
                  else loop (c + 1, IntInf.+ (acc, IntInf.* (Array.sub (ri, c), Array.sub (rj, c))))
              in
                loop (0, zeroI)
              end
            val gram = Array.tabulate (m, fn _ => Array.array (m, zeroI))
            fun fillGram (i, j) =
              if i >= m then ()
              else if j >= m then fillGram (i + 1, i + 1)
              else
                let
                  val v = dotRows (i, j)
                in
                  Array.update (Array.sub (gram, i), j, v);
                  Array.update (Array.sub (gram, j), i, v);
                  fillGram (i, j + 1)
                end
            val () = fillGram (0, 0)
            val {u, d, ...} = lllGramImpl ("ArithFn.integralLll", delta, gram)
            val bOut =
              Array.tabulate (m, fn i =>
                Array.tabulate (ncols, fn c =>
                  let
                    fun sumR (r, acc) =
                      if r >= m then acc
                      else
                        sumR (r + 1,
                              IntInf.+ (acc,
                                        IntInf.* (Array.sub (Array.sub (u, r), i),
                                                  Array.sub (Array.sub (bIn, r), c))))
                  in
                    sumR (0, zeroI)
                  end))
          in
            (bOut, d)
          end
      end
  end
end
