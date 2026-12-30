(* Prime generation, wheel sieves, BPSW / deterministic MR primality,
   Pocklington and Atkin-Morain ECPP primality proving, independent certificate
   verification, exact Meissel-Lehmer prime counting, and Kummer regularity. *)

structure Prime :> PRIME =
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
  val nineI : IntInf.int = IntInf.fromInt 9
  val twelveI : IntInf.int = IntInf.fromInt 12
  val twentySevenI : IntInf.int = IntInf.fromInt 27
  val pow2_64 : IntInf.int = IntInf.<< (oneI, 0w64)
  val certBaseLimit : IntInf.int = IntInf.fromInt 1000000

  datatype cert_format =
      CertPari
    | CertPrimo
    | CertJson

  datatype cert =
      SmallPrime of IntInf.int
    | Pocklington of {
        n : IntInf.int,
        f : IntInf.int,
        witnesses : (IntInf.int * int * IntInf.int * cert) list
      }
    | Ecpp of {
        n : IntInf.int,
        disc : IntInf.int,
        a : IntInf.int,
        b : IntInf.int,
        m : IntInf.int,
        s : IntInf.int,
        q : IntInf.int,
        px : IntInf.int,
        py : IntInf.int,
        sub : cert
      }

  (* ---- ASCII formatting and basic arithmetic ---- *)

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, zeroI) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int * IntInf.int * IntInf.int =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then (r0, s0, t0)
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val (g, u0, v0) = go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      (g, u, v)
    end

  fun invModOpt (a : IntInf.int, m : IntInf.int) : IntInf.int option =
    let
      val a0 = IntInf.mod (a, m)
    in
      if a0 = zeroI then NONE
      else
        let
          val (g, u, _) = extGcdInf (a0, m)
        in
          if g = oneI then SOME (IntInf.mod (u, m)) else NONE
        end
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

  (* Jacobi symbol (a | n) for odd positive n >= 1. *)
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
                  val n8 = IntInf.toInt (IntInf.andb (n, sevenI))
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

  (* Tonelli-Shanks square root modulo odd prime (or returns wrong root if composite). *)
  fun sqrtModPOpt (a0 : IntInf.int, p : IntInf.int) : IntInf.int option =
    let
      val a = IntInf.mod (a0, p)
    in
      if a = zeroI then SOME zeroI
      else if p = twoI then SOME a
      else if jacobi (a, p) <> 1 then NONE
      else if IntInf.andb (p, threeI) = threeI then
        let
          val r = powMod (a, IntInf.~>> (IntInf.+ (p, oneI), 0w2), p)
        in
          if IntInf.mod (IntInf.* (r, r), p) = a then SOME r else NONE
        end
      else
        let
          val (s, q) = tzCount (IntInf.- (p, oneI))
          fun findZ z =
            if jacobi (z, p) = ~1 then z else findZ (IntInf.+ (z, oneI))
          val z = findZ twoI
          val c0 = powMod (z, q, p)
          val r0 = powMod (a, IntInf.~>> (IntInf.+ (q, oneI), 0w1), p)
          val t0 = powMod (a, q, p)
          fun loop (m, c, t, r) =
            if t = zeroI then SOME zeroI
            else if t = oneI then
              if IntInf.mod (IntInf.* (r, r), p) = a then SOME r else NONE
            else
              let
                fun findI (i, tt) =
                  if i >= m then m
                  else if tt = oneI then i
                  else findI (i + 1, IntInf.mod (IntInf.* (tt, tt), p))
                val i = findI (1, IntInf.mod (IntInf.* (t, t), p))
              in
                if i >= m then NONE
                else
                  let
                    val b = powMod (c, IntInf.<< (oneI, Word.fromInt (m - i - 1)), p)
                    val b2 = IntInf.mod (IntInf.* (b, b), p)
                  in
                    loop (i, b2, IntInf.mod (IntInf.* (t, b2), p), IntInf.mod (IntInf.* (r, b), p))
                  end
              end
        in
          loop (s, c0, t0, r0)
        end
    end

  (* ---- Small primes table up to 32768 ---- *)

  val smallPrimeBound : int = 32768

  val smallPrimes : int vector =
    let
      val half = smallPrimeBound div 2
      val isComp = Word8Array.array (half, 0w0)
      fun mark (p, j) =
        if j >= half then ()
        else (Word8Array.update (isComp, j, 0w1); mark (p, j + p))
      fun sieve i =
        let
          val p = 2 * i + 1
        in
          if p * p >= smallPrimeBound then ()
          else
            (if Word8Array.sub (isComp, i) = 0w0 then mark (p, (p * p - 1) div 2) else ();
             sieve (i + 1))
        end
      val () = sieve 1
      fun collect (i, acc) =
        if i >= half then List.rev acc
        else if Word8Array.sub (isComp, i) = 0w0 then collect (i + 1, (2 * i + 1) :: acc)
        else collect (i + 1, acc)
    in
      Vector.fromList (2 :: collect (1, []))
    end

  val smallPrimesInf : IntInf.int vector =
    Vector.map IntInf.fromInt smallPrimes

  val smallTrialCount : int = Vector.length smallPrimes

  (* ---- Miller-Rabin and Baillie-PSW ---- *)

  fun millerRabinBase (n : IntInf.int, a0 : IntInf.int) : bool =
    let
      val a = IntInf.mod (a0, n)
    in
      if a = zeroI then true
      else
        let
          val nm1 = IntInf.- (n, oneI)
          val (s, d) = tzCount nm1
          val x0 = powMod (a, d, n)
        in
          if x0 = oneI orelse x0 = nm1 then true
          else
            let
              fun step (r, x) =
                if r >= s then false
                else
                  let
                    val x' = IntInf.mod (IntInf.* (x, x), n)
                  in
                    if x' = nm1 then true
                    else if x' = oneI then false
                    else step (r + 1, x')
                  end
            in
              step (1, x0)
            end
        end
    end

  val mr64Bases : IntInf.int list =
    List.map IntInf.fromInt [2, 325, 9375, 28178, 450775, 9780504, 1795265022]

  (* Strong Lucas probable prime test using Selfridge's parameters. *)
  fun strongLucas (n : IntInf.int) : bool =
    case MathBits.isSquare n of
      SOME _ => false
    | NONE =>
        let
          fun findD (dAbs, sign) =
            let
              val d = if sign then dAbs else IntInf.~ dAbs
              val j = jacobi (d, n)
            in
              if j = ~1 then SOME d
              else if j = 0 then
                let
                  val g = gcdInf (dAbs, n)
                in
                  if IntInf.> (g, oneI) andalso IntInf.< (g, n) then NONE
                  else findD (IntInf.+ (dAbs, twoI), not sign)
                end
              else findD (IntInf.+ (dAbs, twoI), not sign)
            end
        in
          case findD (fiveI, true) of
            NONE => false
          | SOME d =>
              let
                val inv2 = IntInf.~>> (IntInf.+ (n, oneI), 0w1)
                val q = IntInf.mod (IntInf.quot (IntInf.- (oneI, d), fourI), n)
                val (s, k) = tzCount (IntInf.+ (n, oneI))
                val bits = MathBits.bitLength k
                fun lucasStep (u, v, qk, bitIdx) =
                  if bitIdx < 0 then (u, v, qk)
                  else
                    let
                      val u2 = IntInf.mod (IntInf.* (u, v), n)
                      val v2 = IntInf.mod (IntInf.- (IntInf.* (v, v), IntInf.* (twoI, qk)), n)
                      val q2 = IntInf.mod (IntInf.* (qk, qk), n)
                    in
                      if MathBits.bitTest (k, bitIdx) then
                        let
                          val uNum = IntInf.+ (u2, v2)
                          val u' = IntInf.mod (IntInf.* (uNum, inv2), n)
                          val vNum = IntInf.+ (v2, IntInf.* (d, u2))
                          val v' = IntInf.mod (IntInf.* (vNum, inv2), n)
                          val q' = IntInf.mod (IntInf.* (q2, q), n)
                        in
                          lucasStep (u', v', q', bitIdx - 1)
                        end
                      else
                        lucasStep (u2, v2, q2, bitIdx - 1)
                    end
                val (uK, vK, qK) = lucasStep (oneI, oneI, q, bits - 2)
              in
                if uK = zeroI orelse vK = zeroI then true
                else
                  let
                    fun doubleV (r, v, qk) =
                      if r >= s then false
                      else
                        let
                          val v' = IntInf.mod (IntInf.- (IntInf.* (v, v), IntInf.* (twoI, qk)), n)
                          val qk' = IntInf.mod (IntInf.* (qk, qk), n)
                        in
                          if v' = zeroI then true
                          else doubleV (r + 1, v', qk')
                        end
                  in
                    doubleV (1, vK, qK)
                  end
              end
        end

  fun trialSmall (n : IntInf.int, limit : int) : bool option =
    let
      val len = Int.min (smallTrialCount, limit)
      fun loop i =
        if i >= len then NONE
        else
          let
            val p = Vector.sub (smallPrimesInf, i)
            val p2 = IntInf.* (p, p)
          in
            if IntInf.> (p2, n) then SOME true
            else if IntInf.rem (n, p) = zeroI then SOME (n = p)
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun isPseudoPrime (n : IntInf.int) : bool =
    if IntInf.<= (n, oneI) then false
    else
      case trialSmall (n, 168) of
        SOME res => res
      | NONE =>
          if IntInf.< (n, pow2_64) then
            List.all (fn a => millerRabinBase (n, a)) mr64Bases
          else
            millerRabinBase (n, twoI) andalso strongLucas n

  fun isPseudoPrimePower (n : IntInf.int) : (IntInf.int * int) option =
    if IntInf.<= (n, oneI) then NONE
    else if isPseudoPrime n then SOME (n, 1)
    else
      case MathBits.isPower (n, NONE) of
        NONE => NONE
      | SOME (k, r) => if isPseudoPrime r then SOME (r, k) else NONE

  (* ---- Independent certificate verifier ---- *)

  fun isPrimeSmallTrial (p : IntInf.int) : bool =
    if IntInf.<= (p, oneI) orelse IntInf.> (p, certBaseLimit) then false
    else
      case trialSmall (p, smallTrialCount) of
        SOME res => res
      | NONE => false

  (* Exact integer test for q > (N^(1/4) + 1)^2, for q >= 2, N >= 2. *)
  fun ecppBoundOk (n : IntInf.int, q : IntInf.int) : bool =
    if IntInf.<= (q, oneI) then false
    else
      let
        val a = IntInf.+ (q, oneI)
        val lhs = IntInf.- (IntInf.+ (IntInf.* (a, a), IntInf.* (fourI, q)), n)
      in
        IntInf.> (lhs, zeroI) andalso
        IntInf.> (IntInf.* (lhs, lhs), IntInf.* (IntInf.fromInt 16, IntInf.* (IntInf.* (a, a), q)))
      end

  datatype ec_pt =
      EcInf
    | EcPt of IntInf.int * IntInf.int
    | EcFail

  fun ecAdd (n : IntInf.int, a : IntInf.int, p1 : ec_pt, p2 : ec_pt) : ec_pt =
    case (p1, p2) of
      (EcFail, _) => EcFail
    | (_, EcFail) => EcFail
    | (EcInf, _) => p2
    | (_, EcInf) => p1
    | (EcPt (x1, y1), EcPt (x2, y2)) =>
        if x1 = x2 then
          if IntInf.mod (IntInf.+ (y1, y2), n) = zeroI then EcInf
          else if y1 = y2 then
            let
              val den = IntInf.mod (IntInf.* (twoI, y1), n)
            in
              case invModOpt (den, n) of
                NONE => EcFail
              | SOME invD =>
                  let
                    val num = IntInf.mod (IntInf.+ (IntInf.* (threeI, IntInf.* (x1, x1)), a), n)
                    val lam = IntInf.mod (IntInf.* (num, invD), n)
                    val x3 = IntInf.mod (IntInf.- (IntInf.* (lam, lam), IntInf.* (twoI, x1)), n)
                    val y3 = IntInf.mod (IntInf.- (IntInf.* (lam, IntInf.- (x1, x3)), y1), n)
                  in
                    EcPt (x3, y3)
                  end
            end
          else EcFail
        else
          let
            val dx = IntInf.mod (IntInf.- (x2, x1), n)
          in
            case invModOpt (dx, n) of
              NONE => EcFail
            | SOME invDx =>
                let
                  val dy = IntInf.mod (IntInf.- (y2, y1), n)
                  val lam = IntInf.mod (IntInf.* (dy, invDx), n)
                  val x3 = IntInf.mod (IntInf.- (IntInf.- (IntInf.* (lam, lam), x1), x2), n)
                  val y3 = IntInf.mod (IntInf.- (IntInf.* (lam, IntInf.- (x1, x3)), y1), n)
                in
                  EcPt (x3, y3)
                end
          end

  fun ecMul (n : IntInf.int, a : IntInf.int, k : IntInf.int, p : ec_pt) : ec_pt =
    let
      fun go (base, e, acc) =
        if e = zeroI then acc
        else if base = EcFail orelse acc = EcFail then EcFail
        else
          let
            val acc' =
              if IntInf.andb (e, oneI) <> zeroI then ecAdd (n, a, acc, base)
              else acc
            val e' = IntInf.~>> (e, 0w1)
          in
            if e' = zeroI then acc'
            else go (ecAdd (n, a, base, base), e', acc')
          end
    in
      if IntInf.< (k, zeroI) then EcFail
      else go (p, k, EcInf)
    end

  fun verifyCert (c : cert) : bool =
    case c of
      SmallPrime p => isPrimeSmallTrial p
    | Pocklington {n, f, witnesses} =>
        if IntInf.<= (n, twoI) orelse IntInf.<= (f, oneI) then false
        else if IntInf.<= (IntInf.* (f, f), n) then false
        else if IntInf.rem (IntInf.- (n, oneI), f) <> zeroI then false
        else
          let
            val nm1 = IntInf.- (n, oneI)
            fun checkWitnesses ([], prod) = prod = f
              | checkWitnesses ((q, e, a, sub) :: rest, prod) =
                  if e < 1 orelse IntInf.>= (q, n) orelse IntInf.<= (q, oneI) then false
                  else if certifiedPrime sub <> q then false
                  else if not (verifyCert sub) then false
                  else if powMod (a, nm1, n) <> oneI then false
                  else
                    let
                      val expQ = IntInf.quot (nm1, q)
                      val t = powMod (a, expQ, n)
                    in
                      if gcdInf (IntInf.- (t, oneI), n) <> oneI then false
                      else
                        let
                          fun powE (b, k, acc) =
                            if k = 0 then acc else powE (b, k - 1, IntInf.* (acc, b))
                        in
                          checkWitnesses (rest, powE (q, e, prod))
                        end
                    end
          in
            checkWitnesses (witnesses, oneI)
          end
    | Ecpp {n, disc = _, a, b, m, s, q, px, py, sub} =>
        if IntInf.<= (n, threeI) then false
        else if gcdInf (n, sixI) <> oneI then false
        else if IntInf.<= (q, oneI) orelse IntInf.>= (q, n) then false
        else if IntInf.<= (s, zeroI) orelse IntInf.* (s, q) <> m then false
        else if not (ecppBoundOk (n, q)) then false
        else if certifiedPrime sub <> q then false
        else if not (verifyCert sub) then false
        else
          let
            val a0 = IntInf.mod (a, n)
            val b0 = IntInf.mod (b, n)
            val discE =
              IntInf.mod
                (IntInf.+
                   (IntInf.* (fourI, IntInf.* (a0, IntInf.* (a0, a0))),
                    IntInf.* (twentySevenI, IntInf.* (b0, b0))),
                 n)
          in
            if gcdInf (discE, n) <> oneI then false
            else
              let
                val x = IntInf.mod (px, n)
                val y = IntInf.mod (py, n)
                val lhs = IntInf.mod (IntInf.* (y, y), n)
                val rhs =
                  IntInf.mod (IntInf.+ (IntInf.* (x, IntInf.* (x, x)), IntInf.+ (IntInf.* (a0, x), b0)), n)
              in
                if lhs <> rhs then false
                else
                  case ecMul (n, a0, s, EcPt (x, y)) of
                    EcFail => false
                  | EcInf => false
                  | ptQ =>
                      (case ecMul (n, a0, q, ptQ) of
                         EcInf => true
                       | _ => false)
              end
          end

  and certifiedPrime (c : cert) : IntInf.int =
    case c of
      SmallPrime p => p
    | Pocklington {n, ...} => n
    | Ecpp {n, ...} => n

  (* ---- 512-bit fixed-point complex arithmetic for Hilbert class polynomials ---- *)

  val fpBits : int = 512
  val fpOne : IntInf.int = IntInf.<< (oneI, Word.fromInt fpBits)

  fun fpMul (x : IntInf.int, y : IntInf.int) : IntInf.int =
    IntInf.~>> (IntInf.* (x, y), Word.fromInt fpBits)

  fun fpDiv (x : IntInf.int, y : IntInf.int) : IntInf.int =
    IntInf.quot (IntInf.<< (x, Word.fromInt fpBits), y)

  fun fpSqrt (x : IntInf.int) : IntInf.int =
    #1 (MathBits.sqrtInt (IntInf.<< (x, Word.fromInt fpBits)))

  type cpx = IntInf.int * IntInf.int

  fun cAdd ((r1, i1) : cpx, (r2, i2) : cpx) : cpx = (IntInf.+ (r1, r2), IntInf.+ (i1, i2))
  fun cSub ((r1, i1) : cpx, (r2, i2) : cpx) : cpx = (IntInf.- (r1, r2), IntInf.- (i1, i2))
  fun cMul ((r1, i1) : cpx, (r2, i2) : cpx) : cpx =
    (IntInf.- (fpMul (r1, r2), fpMul (i1, i2)),
     IntInf.+ (fpMul (r1, i2), fpMul (i1, r2)))
  fun cDiv ((r1, i1) : cpx, (r2, i2) : cpx) : cpx =
    let
      val den = IntInf.+ (fpMul (r2, r2), fpMul (i2, i2))
    in
      (fpDiv (IntInf.+ (fpMul (r1, r2), fpMul (i1, i2)), den),
       fpDiv (IntInf.- (fpMul (i1, r2), fpMul (r1, i2)), den))
    end
  fun cScale (s : IntInf.int, (r, i) : cpx) : cpx = (IntInf.* (s, r), IntInf.* (s, i))
  fun cScaleFp (s : IntInf.int, (r, i) : cpx) : cpx = (fpMul (s, r), fpMul (s, i))

  (* pi to 512+ bits via Machin's formula: pi = 16*atan(1/5) - 4*atan(1/239). *)
  val fpPi : IntInf.int =
    let
      val guard = 32
      val unit = IntInf.<< (oneI, Word.fromInt (fpBits + guard))
      fun atanInv (m : int) : IntInf.int =
        let
          val mI = IntInf.fromInt m
          val m2 = IntInf.* (mI, mI)
          fun go (k, term, acc, sign) =
            if term = zeroI then acc
            else
              let
                val contrib = IntInf.quot (term, IntInf.fromInt k)
                val acc' = if sign then IntInf.+ (acc, contrib) else IntInf.- (acc, contrib)
              in
                go (k + 2, IntInf.quot (term, m2), acc', not sign)
              end
        in
          go (1, IntInf.quot (unit, mI), zeroI, true)
        end
      val p = IntInf.- (IntInf.* (IntInf.fromInt 16, atanInv 5), IntInf.* (fourI, atanInv 239))
    in
      IntInf.~>> (p, Word.fromInt guard)
    end

  fun fpExpNeg (x : IntInf.int) : IntInf.int =
    (* Compute exp(-x) for x >= 0 via exp(-x) = (exp(-x / 2^k))^(2^k). *)
    let
      fun halve (y, k) =
        if IntInf.<= (y, IntInf.~>> (fpOne, 0w3)) then (y, k)
        else halve (IntInf.~>> (y, 0w1), k + 1)
      val (y0, k) = halve (x, 0)
      fun taylor (n, term, acc, sign) =
        if term = zeroI then acc
        else
          let
            val acc' = if sign then IntInf.+ (acc, term) else IntInf.- (acc, term)
            val term' = IntInf.quot (fpMul (term, y0), IntInf.fromInt (n + 1))
          in
            taylor (n + 1, term', acc', not sign)
          end
      val e0 = taylor (0, fpOne, zeroI, true)
      fun square (v, 0) = v
        | square (v, j) = square (fpMul (v, v), j - 1)
    in
      square (e0, k)
    end

  fun fpCosSin (theta : IntInf.int) : IntInf.int * IntInf.int =
    (* Compute (cos theta, sin theta) for |theta| <= 2*pi. *)
    let
      val c =
        let
          val t2 = fpMul (theta, theta)
          fun go (k, term, acc, sign) =
            if term = zeroI then acc
            else
              let
                val acc' = if sign then IntInf.+ (acc, term) else IntInf.- (acc, term)
                val den = IntInf.fromInt ((k + 1) * (k + 2))
                val term' = IntInf.quot (fpMul (term, t2), den)
              in
                go (k + 2, term', acc', not sign)
              end
        in
          go (0, fpOne, zeroI, true)
        end
      val s =
        let
          val t2 = fpMul (theta, theta)
          fun go (k, term, acc, sign) =
            if term = zeroI then acc
            else
              let
                val acc' = if sign then IntInf.+ (acc, term) else IntInf.- (acc, term)
                val den = IntInf.fromInt ((k + 1) * (k + 2))
                val term' = IntInf.quot (fpMul (term, t2), den)
              in
                go (k + 2, term', acc', not sign)
              end
        in
          go (1, theta, zeroI, true)
        end
    in
      (c, s)
    end

  (* j(tau) for reduced form (a, b, c) with D = b^2 - 4ac < 0. *)
  fun jInvariantForm (a : IntInf.int, b : IntInf.int, dAbs : IntInf.int) : cpx =
    let
      val sqrtD = fpSqrt (IntInf.<< (dAbs, Word.fromInt fpBits))
      val expArg = IntInf.quot (fpMul (fpPi, sqrtD), a)
      val qAbs = fpExpNeg expArg
      val theta = IntInf.quot (IntInf.* (IntInf.~ b, fpPi), a)
      val (ct, st) = fpCosSin theta
      val q : cpx = (fpMul (qAbs, ct), fpMul (qAbs, st))
      val cOne : cpx = (fpOne, zeroI)
      val cZero : cpx = (zeroI, zeroI)
      (* E_4(q) = 1 + 240 * sum_{n>=1} n^3 * q^n / (1 - q^n), Delta(q) = q * prod (1 - q^n)^24. *)
      fun loop (n, qn, e4Sum, prodEta) =
        if #1 qn = zeroI andalso #2 qn = zeroI then (e4Sum, prodEta)
        else if n > 120 then (e4Sum, prodEta)
        else
          let
            val nI = IntInf.fromInt n
            val n3 = IntInf.* (nI, IntInf.* (nI, nI))
            val oneMinusQn = cSub (cOne, qn)
            val term = cScale (n3, cDiv (qn, oneMinusQn))
            val e4Sum' = cAdd (e4Sum, term)
            val prodEta' = cMul (prodEta, oneMinusQn)
            val qn' = cMul (qn, q)
          in
            loop (n + 1, qn', e4Sum', prodEta')
          end
      val (e4Sum, prodEta) = loop (1, q, cZero, cOne)
      val e4 = cAdd (cOne, cScale (IntInf.fromInt 240, e4Sum))
      val e4_3 = cMul (e4, cMul (e4, e4))
      fun cPow (z, 0) = cOne
        | cPow (z, k) =
            let
              val h = cPow (z, k div 2)
              val h2 = cMul (h, h)
            in
              if k mod 2 = 1 then cMul (h2, z) else h2
            end
      val delta = cMul (q, cPow (prodEta, 24))
    in
      cDiv (e4_3, delta)
    end

  fun roundFpNearest (x : IntInf.int) : IntInf.int * IntInf.int =
    let
      val half = IntInf.~>> (fpOne, 0w1)
      val shifted = if IntInf.>= (x, zeroI) then IntInf.+ (x, half) else IntInf.- (x, half)
      val rounded = IntInf.quot (shifted, fpOne)
      val err = IntInf.abs (IntInf.- (x, IntInf.<< (rounded, Word.fromInt fpBits)))
    in
      (rounded, err)
    end

  fun reducedForms (dNeg : IntInf.int) : (IntInf.int * IntInf.int) list =
    (* Returns reduced primitive forms (a, b) with b^2 - 4ac = dNeg < 0. *)
    let
      val dAbs = IntInf.~ dNeg
      val aMax = #1 (MathBits.sqrtInt (IntInf.quot (dAbs, threeI)))
      fun loopA (a, acc) =
        if IntInf.> (a, aMax) then List.rev acc
        else
          let
            val parity = IntInf.toInt (IntInf.mod (dAbs, twoI))
            val bStart = IntInf.fromInt parity
            fun loopB (b, accB) =
              if IntInf.> (b, a) then accB
              else
                let
                  val num = IntInf.+ (IntInf.* (b, b), dAbs)
                  val fourA = IntInf.* (fourI, a)
                  val (c, r) = IntInf.quotRem (num, fourA)
                in
                  if r = zeroI andalso IntInf.<= (a, c) andalso gcdInf (a, gcdInf (b, c)) = oneI then
                    let
                      val acc1 = (a, b) :: accB
                      val acc2 =
                        if IntInf.> (b, zeroI) andalso IntInf.< (b, a) andalso IntInf.< (a, c) then
                          (a, IntInf.~ b) :: acc1
                        else acc1
                    in
                      loopB (IntInf.+ (b, twoI), acc2)
                    end
                  else loopB (IntInf.+ (b, twoI), accB)
                end
          in
            loopA (IntInf.+ (a, oneI), loopB (bStart, acc))
          end
    in
      loopA (oneI, [])
    end

  (* Precomputed h=1 Hilbert class polynomials (exact). *)
  fun h1ClassPoly (d : int) : IntInf.int list option =
    case d of
      ~3 => SOME [zeroI, oneI]
    | ~4 => SOME [IntInf.fromInt ~1728, oneI]
    | ~7 => SOME [IntInf.fromInt 3375, oneI]
    | ~8 => SOME [IntInf.fromInt ~8000, oneI]
    | ~11 => SOME [IntInf.fromInt 32768, oneI]
    | ~12 => SOME [IntInf.fromInt ~54000, oneI]
    | ~16 => SOME [IntInf.fromInt ~287496, oneI]
    | ~19 => SOME [IntInf.fromInt 884736, oneI]
    | ~27 => SOME [IntInf.fromInt 12288000, oneI]
    | ~28 => SOME [IntInf.fromInt ~16581375, oneI]
    | ~43 => SOME [IntInf.fromInt 884736000, oneI]
    | ~67 => SOME [IntInf.fromInt 147197952000, oneI]
    | ~163 => SOME [IntInf.~ (IntInf.* (IntInf.fromInt 640320, IntInf.* (IntInf.fromInt 640320, IntInf.fromInt 640320))), oneI]
    | _ => NONE

  (* Compute H_D(X) in Z[X] (ascending coefficients c_0, c_1, ..., 1) or NONE if precision check fails. *)
  fun hilbertClassPoly (dNeg : IntInf.int) : IntInf.int list option =
    case h1ClassPoly (IntInf.toInt dNeg) handle Overflow => NONE of
      SOME p => SOME p
    | NONE =>
        let
          val dAbs = IntInf.~ dNeg
          val forms = reducedForms dNeg
          fun mulLinear (poly : cpx list, root : cpx) : cpx list =
            let
              val negR = (IntInf.~ (#1 root), IntInf.~ (#2 root))
              val shifted = (zeroI, zeroI) :: poly
              val scaled = (List.map (fn c => cMul (c, negR)) poly) @ [(zeroI, zeroI)]
            in
              ListPair.map cAdd (shifted, scaled)
            end
          fun mulRealQuad (poly : cpx list, c0 : IntInf.int, c1 : IntInf.int) : cpx list =
            (* Multiply by (X^2 + c1*X + c0) with fp coefficients. *)
            let
              val n = List.length poly
              val z = (zeroI, zeroI)
              val t0 = (List.map (fn x => cScaleFp (c0, x)) poly) @ [z, z]
              val t1 = z :: ((List.map (fn x => cScaleFp (c1, x)) poly) @ [z])
              val t2 = z :: (z :: poly)
              fun add3 ([], [], []) = []
                | add3 (a :: ra, b :: rb, c :: rc) = cAdd (a, cAdd (b, c)) :: add3 (ra, rb, rc)
                | add3 _ = []
              val _ = n
            in
              add3 (t0, t1, t2)
            end
          fun build ([], poly) = poly
            | build ((a, b) :: rest, poly) =
                if IntInf.> (b, zeroI) then
                  case rest of
                    (a2, b2) :: rest2 =>
                      if a2 = a andalso b2 = IntInf.~ b then
                        let
                          val (jr, ji) = jInvariantForm (a, b, dAbs)
                          val c1 = IntInf.~ (IntInf.* (twoI, jr))
                          val c0 = IntInf.+ (fpMul (jr, jr), fpMul (ji, ji))
                        in
                          build (rest2, mulRealQuad (poly, c0, c1))
                        end
                      else
                        build (rest, mulLinear (poly, jInvariantForm (a, b, dAbs)))
                  | [] => build ([], mulLinear (poly, jInvariantForm (a, b, dAbs)))
                else
                  build (rest, mulLinear (poly, jInvariantForm (a, b, dAbs)))
          val cPoly = build (forms, [(fpOne, zeroI)])
          val maxErr = IntInf.<< (oneI, Word.fromInt (fpBits - 64))
          fun checkAndRound ([], acc) = SOME (List.rev acc)
            | checkAndRound ((re, im) :: rest, acc) =
                if IntInf.> (IntInf.abs im, maxErr) then NONE
                else
                  let
                    val (rInt, err) = roundFpNearest re
                  in
                    if IntInf.> (err, maxErr) then NONE
                    else checkAndRound (rest, rInt :: acc)
                  end
        in
          if List.null forms then NONE else checkAndRound (cPoly, [])
        end

  (* ---- Polynomials over Z/nZ and Cantor-Zassenhaus root finding ---- *)

  fun polyTrim (p : IntInf.int list, n : IntInf.int) : IntInf.int list =
    let
      val p' = List.map (fn c => IntInf.mod (c, n)) p
      fun dropTrail [] = []
        | dropTrail (x :: xs) =
            let
              val ys = dropTrail xs
            in
              if List.null ys andalso x = zeroI then [] else x :: ys
            end
    in
      dropTrail p'
    end

  fun polyAdd (a : IntInf.int list, b : IntInf.int list, n : IntInf.int) : IntInf.int list =
    let
      fun go ([], ys) = ys
        | go (xs, []) = xs
        | go (x :: xs, y :: ys) = IntInf.mod (IntInf.+ (x, y), n) :: go (xs, ys)
    in
      polyTrim (go (a, b), n)
    end

  fun polySub (a : IntInf.int list, b : IntInf.int list, n : IntInf.int) : IntInf.int list =
    let
      fun go ([], ys) = List.map (fn y => IntInf.mod (IntInf.~ y, n)) ys
        | go (xs, []) = xs
        | go (x :: xs, y :: ys) = IntInf.mod (IntInf.- (x, y), n) :: go (xs, ys)
    in
      polyTrim (go (a, b), n)
    end

  fun polyMul (a : IntInf.int list, b : IntInf.int list, n : IntInf.int) : IntInf.int list =
    let
      val la = List.length a
      val lb = List.length b
    in
      if la = 0 orelse lb = 0 then []
      else
        let
          val av = Vector.fromList a
          val bv = Vector.fromList b
          val len = la + lb - 1
          val out = Array.array (len, zeroI)
          fun loopI i =
            if i >= la then ()
            else
              let
                val ai = Vector.sub (av, i)
                fun loopJ j =
                  if j >= lb then ()
                  else
                    let
                      val cur = Array.sub (out, i + j)
                      val prod = IntInf.* (ai, Vector.sub (bv, j))
                    in
                      Array.update (out, i + j, IntInf.mod (IntInf.+ (cur, prod), n));
                      loopJ (j + 1)
                    end
              in
                if ai <> zeroI then loopJ 0 else ();
                loopI (i + 1)
              end
          val () = loopI 0
        in
          polyTrim (Array.foldr (op ::) [] out, n)
        end
    end

  fun polyRemOpt (a0 : IntInf.int list, b0 : IntInf.int list, n : IntInf.int) : IntInf.int list option =
    let
      val a = polyTrim (a0, n)
      val b = polyTrim (b0, n)
      val db = List.length b - 1
    in
      if db < 0 then NONE
      else
        let
          val bv = Vector.fromList b
          val lcB = Vector.sub (bv, db)
        in
          case invModOpt (lcB, n) of
            NONE => NONE
          | SOME invLcB =>
              let
                val la = List.length a
                val rem = Array.fromList a
                fun step i =
                  if i < db then ()
                  else
                    let
                      val c = Array.sub (rem, i)
                    in
                      if c <> zeroI then
                        let
                          val factor = IntInf.mod (IntInf.* (c, invLcB), n)
                          fun subJ j =
                            if j > db then ()
                            else
                              let
                                val idx = i - db + j
                                val cur = Array.sub (rem, idx)
                                val subVal = IntInf.* (factor, Vector.sub (bv, j))
                              in
                                Array.update (rem, idx, IntInf.mod (IntInf.- (cur, subVal), n));
                                subJ (j + 1)
                              end
                        in
                          subJ 0
                        end
                      else ();
                      step (i - 1)
                    end
                val () = step (la - 1)
              in
                SOME (polyTrim (Array.foldr (op ::) [] rem, n))
              end
        end
    end

  fun polyGcdOpt (a0 : IntInf.int list, b0 : IntInf.int list, n : IntInf.int) : IntInf.int list option =
    let
      fun go (a, b) =
        let
          val a' = polyTrim (a, n)
          val b' = polyTrim (b, n)
        in
          if List.null b' then SOME a'
          else
            case polyRemOpt (a', b', n) of
              NONE => NONE
            | SOME r => go (b', r)
        end
    in
      case go (a0, b0) of
        NONE => NONE
      | SOME g =>
          if List.null g then SOME []
          else
            let
              val lc = List.last g
            in
              case invModOpt (lc, n) of
                NONE => NONE
              | SOME invLc => SOME (List.map (fn c => IntInf.mod (IntInf.* (c, invLc), n)) g)
            end
    end

  fun polyPowModOpt (base : IntInf.int list, exp : IntInf.int, m : IntInf.int list, n : IntInf.int) : IntInf.int list option =
    let
      fun mulM (x, y) = polyRemOpt (polyMul (x, y, n), m, n)
      fun go (b, e, acc) =
        if e = zeroI then SOME acc
        else
          let
            val accRes =
              if IntInf.andb (e, oneI) <> zeroI then mulM (acc, b)
              else SOME acc
          in
            case accRes of
              NONE => NONE
            | SOME acc' =>
                let
                  val e' = IntInf.~>> (e, 0w1)
                in
                  if e' = zeroI then SOME acc'
                  else
                    case mulM (b, b) of
                      NONE => NONE
                    | SOME b' => go (b', e', acc')
                end
          end
    in
      go (base, exp, [oneI])
    end

  (* Find one root in Z/nZ of monic polynomial H(X) known to split mod prime n. *)
  fun findOneRootOpt (coeffs : IntInf.int list, n : IntInf.int, rng0 : Random.gen) : (IntInf.int * Random.gen) option =
    let
      val f0 = polyTrim (coeffs, n)
      val deg = List.length f0 - 1
    in
      if deg <= 0 then NONE
      else if deg = 1 then
        SOME (IntInf.mod (IntInf.~ (List.hd f0), n), rng0)
      else if deg = 2 then
        let
          val c0 = List.nth (f0, 0)
          val c1 = List.nth (f0, 1)
          val disc = IntInf.mod (IntInf.- (IntInf.* (c1, c1), IntInf.* (fourI, c0)), n)
        in
          case sqrtModPOpt (disc, n) of
            NONE => NONE
          | SOME sd =>
              let
                val inv2 = IntInf.~>> (IntInf.+ (n, oneI), 0w1)
                val r = IntInf.mod (IntInf.* (IntInf.- (sd, c1), inv2), n)
              in
                SOME (r, rng0)
              end
        end
      else
        let
          val halfNm1 = IntInf.~>> (IntInf.- (n, oneI), 0w1)
          fun cz (f, rng, tries) =
            let
              val d = List.length f - 1
            in
              if d = 1 then SOME (IntInf.mod (IntInf.~ (List.hd f), n), rng)
              else if d <= 0 orelse tries > 40 then NONE
              else
                let
                  val (w, rng') = Random.word64 rng
                  val shift = IntInf.mod (IntInf.fromLarge (Word64.toLargeInt w), n)
                  val lin = [shift, oneI]
                in
                  case polyPowModOpt (lin, halfNm1, f, n) of
                    NONE => NONE
                  | SOME xp =>
                      let
                        val g0 = polySub (xp, [oneI], n)
                      in
                        case polyGcdOpt (f, g0, n) of
                          NONE => NONE
                        | SOME g =>
                            let
                              val dg = List.length g - 1
                            in
                              if dg >= 1 andalso dg < d then cz (g, rng', 0)
                              else cz (f, rng', tries + 1)
                            end
                      end
                end
            end
        in
          case polyPowModOpt ([zeroI, oneI], n, f0, n) of
            NONE => NONE
          | SOME xn =>
              let
                val h = polySub (xn, [zeroI, oneI], n)
              in
                case polyGcdOpt (f0, h, n) of
                  NONE => NONE
                | SOME g =>
                    if List.length g - 1 < 1 then NONE
                    else cz (g, rng0, 0)
              end
        end
    end

  (* ---- Lightweight internal splitting for Pocklington (n-1) and ECPP curve orders ---- *)

  fun rhoSplit (n : IntInf.int, maxSteps : int) : IntInf.int option =
    let
      fun step (c, x, y, ys, q, r, k, steps) =
        if steps >= maxSteps then NONE
        else if k >= r then
          let
            val g = gcdInf (q, n)
          in
            if g > oneI then
              if g < n then SOME g else NONE
            else
              step (c, y, y, y, oneI, r * 2, 0, steps)
          end
        else
          let
            val m = Int.min (128, r - k)
            fun inner (i, yy, qq) =
              if i >= m then (yy, qq)
              else
                let
                  val yy' = IntInf.mod (IntInf.+ (IntInf.* (yy, yy), c), n)
                  val diff = IntInf.abs (IntInf.- (x, yy'))
                  val qq' = if diff = zeroI then qq else IntInf.mod (IntInf.* (qq, diff), n)
                in
                  inner (i + 1, yy', qq')
                end
            val (y', q') = inner (0, y, q)
            val g = gcdInf (q', n)
          in
            if g = oneI then step (c, x, y', y', q', r, k + m, steps + m)
            else if g < n then SOME g
            else
              let
                fun backtrack (i, yy) =
                  if i >= m then NONE
                  else
                    let
                      val yy' = IntInf.mod (IntInf.+ (IntInf.* (yy, yy), c), n)
                      val g1 = gcdInf (IntInf.abs (IntInf.- (x, yy')), n)
                    in
                      if g1 = oneI then backtrack (i + 1, yy')
                      else if g1 < n then SOME g1
                      else NONE
                    end
              in
                backtrack (0, ys)
              end
          end
      fun tryC cInt =
        if cInt > 5 then NONE
        else
          case step (IntInf.fromInt cInt, twoI, twoI, twoI, oneI, 1, 0, 0) of
            SOME g => SOME g
          | NONE => tryC (cInt + 1)
    in
      tryC 1
    end

  (* Extract small/medium prime factors of m, returning (cofactor, [(p, e)]). *)
  fun factorSmoothPart (m0 : IntInf.int, rhoMax : int) : IntInf.int * (IntInf.int * int) list =
    let
      fun stripPrime (m, p, acc) =
        let
          val (q, r) = IntInf.quotRem (m, p)
        in
          if r = zeroI then stripPrime (q, p, acc + 1) else (m, acc)
        end
      fun trialLoop (i, m, acc) =
        if m = oneI orelse i >= smallTrialCount then (m, acc)
        else
          let
            val p = Vector.sub (smallPrimesInf, i)
          in
            if IntInf.> (IntInf.* (p, p), m) then
              (oneI, (m, 1) :: acc)
            else
              let
                val (m', e) = stripPrime (m, p, 0)
              in
                trialLoop (i + 1, m', if e > 0 then (p, e) :: acc else acc)
              end
          end
      val (m1, acc1) = trialLoop (0, m0, [])
      fun addPrimeFactor (p, e, []) = [(p, e)]
        | addPrimeFactor (p, e, (q, eq) :: rest) =
            if p = q then (q, eq + e) :: rest
            else if IntInf.< (p, q) then (p, e) :: (q, eq) :: rest
            else (q, eq) :: addPrimeFactor (p, e, rest)
      fun splitMedium (m, acc, budget) =
        if m = oneI then (oneI, acc)
        else if isPseudoPrime m then (oneI, addPrimeFactor (m, 1, acc))
        else if budget <= 0 then (m, acc)
        else
          case MathBits.isPower (m, NONE) of
            SOME (k, r) =>
              let
                val (rem, subAcc) = splitMedium (r, [], budget)
                val acc' = List.foldl (fn ((p, e), a) => addPrimeFactor (p, e * k, a)) acc subAcc
                fun powInf (b, 0) = oneI
                  | powInf (b, j) = IntInf.* (b, powInf (b, j - 1))
              in
                (powInf (rem, k), acc')
              end
          | NONE =>
              case rhoSplit (m, Int.min (rhoMax, budget)) of
                NONE => (m, acc)
              | SOME g =>
                  let
                    val (r1, accA) = splitMedium (g, acc, budget div 2)
                    val (r2, accB) = splitMedium (IntInf.quot (m, g), accA, budget div 2)
                  in
                    (IntInf.* (r1, r2), accB)
                  end
    in
      splitMedium (m1, List.rev acc1, rhoMax)
    end

  (* ---- Cornacchia solver for 4*N = u^2 + |D|*v^2 ---- *)

  fun cornacchia4 (n : IntInf.int, dNeg : IntInf.int) : (IntInf.int * IntInf.int) option =
    let
      val dAbs = IntInf.~ dNeg
      val dModN = IntInf.mod (dNeg, n)
    in
      if IntInf.<= (dAbs, zeroI) orelse IntInf.>= (dAbs, IntInf.* (fourI, n)) then NONE
      else if jacobi (dModN, n) <> 1 then NONE
      else
        case sqrtModPOpt (dModN, n) of
          NONE => NONE
        | SOME x0Raw =>
            let
              val parity = IntInf.mod (dAbs, twoI)
              val x0 =
                if IntInf.mod (x0Raw, twoI) = parity then x0Raw
                else IntInf.- (n, x0Raw)
              val fourN = IntInf.* (fourI, n)
              fun euclid (a, b) =
                if IntInf.<= (IntInf.* (b, b), fourN) then b
                else euclid (b, IntInf.rem (a, b))
              val u = euclid (IntInf.* (twoI, n), x0)
              val rem = IntInf.- (fourN, IntInf.* (u, u))
              val (v2, r) = IntInf.quotRem (rem, dAbs)
            in
              if r <> zeroI then NONE
              else
                case MathBits.isSquare v2 of
                  NONE => NONE
                | SOME v => SOME (u, v)
            end
    end

  (* ---- Atkin-Morain ECPP + Pocklington prover ---- *)

  fun tryPocklington (n : IntInf.int, proveRec : IntInf.int -> cert option) : cert option =
    let
      val nm1 = IntInf.- (n, oneI)
      val (_, primeFactors) = factorSmoothPart (nm1, 4000)
      (* Keep largest factors first to reach F > sqrt(n) quickly. *)
      fun powInf (b, 0) = oneI
        | powInf (b, e) = IntInf.* (b, powInf (b, e - 1))
      fun selectFactors ([], fAcc, chosen) = (fAcc, chosen)
        | selectFactors ((q, e) :: rest, fAcc, chosen) =
            if IntInf.> (IntInf.* (fAcc, fAcc), n) then (fAcc, chosen)
            else
              let
                val qe = powInf (q, e)
              in
                selectFactors (rest, IntInf.* (fAcc, qe), (q, e) :: chosen)
              end
      val (f, chosen) = selectFactors (List.rev primeFactors, oneI, [])
    in
      if IntInf.<= (IntInf.* (f, f), n) then NONE
      else
        let
          fun findWitness (q, aInt) =
            if aInt > 50 then NONE
            else
              let
                val a = IntInf.fromInt aInt
              in
                if powMod (a, nm1, n) <> oneI then NONE
                else
                  let
                    val t = powMod (a, IntInf.quot (nm1, q), n)
                    val g = gcdInf (IntInf.- (t, oneI), n)
                  in
                    if g = oneI then SOME a
                    else if IntInf.< (g, n) then NONE
                    else findWitness (q, aInt + 1)
                  end
              end
          fun build ([], acc) = SOME (Pocklington {n = n, f = f, witnesses = List.rev acc})
            | build ((q, e) :: rest, acc) =
                case findWitness (q, 2) of
                  NONE => NONE
                | SOME a =>
                    (case proveRec q of
                       NONE => NONE
                     | SOME sub => build (rest, (q, e, a, sub) :: acc))
        in
          build (chosen, [])
        end
    end

  (* Lazily precompute discriminants -3 >= D >= -4000 grouped by small class numbers. *)
  val ecppDiscsRef : (IntInf.int * int) list option ref = ref NONE

  fun getEcppDiscs () : (IntInf.int * int) list =
    case !ecppDiscsRef of
      SOME ds => ds
    | NONE =>
        let
          fun scan (d, acc) =
            if d > 4000 then List.rev acc
            else if d mod 4 = 0 orelse d mod 4 = 3 then
              let
                val dNeg = IntInf.fromInt (~d)
                val h = List.length (reducedForms dNeg)
              in
                if h >= 1 andalso h <= 20 then scan (d + 1, (dNeg, h) :: acc)
                else scan (d + 1, acc)
              end
            else scan (d + 1, acc)
          val all = scan (3, [])
          fun byH h = List.filter (fn (_, hh) => hh = h) all
          fun byRange (lo, hi) = List.filter (fn (_, hh) => hh >= lo andalso hh <= hi) all
          val ds = byH 1 @ byH 2 @ byRange (3, 4) @ byRange (5, 10) @ byRange (11, 20)
        in
          ecppDiscsRef := SOME ds;
          ds
        end

  fun candidateOrders (n : IntInf.int, dNeg : IntInf.int, u : IntInf.int, v : IntInf.int) : IntInf.int list =
    let
      val np1 = IntInf.+ (n, oneI)
      val dInt = IntInf.toInt dNeg handle Overflow => 0
    in
      if dInt = ~4 then
        [IntInf.- (np1, u), IntInf.+ (np1, u),
         IntInf.- (np1, IntInf.* (twoI, v)), IntInf.+ (np1, IntInf.* (twoI, v))]
      else if dInt = ~3 then
        let
          val t1 = IntInf.quot (IntInf.+ (u, IntInf.* (threeI, v)), twoI)
          val t2 = IntInf.quot (IntInf.- (u, IntInf.* (threeI, v)), twoI)
        in
          [IntInf.- (np1, u), IntInf.+ (np1, u),
           IntInf.- (np1, t1), IntInf.+ (np1, t1),
           IntInf.- (np1, t2), IntInf.+ (np1, t2)]
        end
      else
        [IntInf.- (np1, u), IntInf.+ (np1, u)]
    end

  (* Extract largest prime factor q of m if m = s * q with s small/smooth and q > (n^(1/4)+1)^2. *)
  fun splitCurveOrder (n : IntInf.int, m : IntInf.int) : (IntInf.int * IntInf.int) option =
    if IntInf.<= (m, oneI) then NONE
    else
      let
        fun stripTrial (cur, i) =
          if i >= smallTrialCount then cur
          else
            let
              val p = Vector.sub (smallPrimesInf, i)
              fun divAll x =
                let
                  val (q, r) = IntInf.quotRem (x, p)
                in
                  if r = zeroI then divAll q else x
                end
            in
              if IntInf.> (IntInf.* (p, p), cur) then cur
              else stripTrial (divAll cur, i + 1)
            end
        val q0 = stripTrial (m, 0)
        fun splitRho cur =
          if IntInf.>= (cur, n) then NONE
          else if not (ecppBoundOk (n, cur)) then NONE
          else if isPseudoPrime cur then SOME (IntInf.quot (m, cur), cur)
          else
            case rhoSplit (cur, 1500) of
              NONE => NONE
            | SOME g =>
                let
                  val g' = IntInf.max (g, IntInf.quot (cur, g))
                in
                  splitRho g'
                end
      in
        if ecppBoundOk (n, q0) then splitRho q0 else NONE
      end

  fun findPointAndVerifyCurve
        (n : IntInf.int, a : IntInf.int, b : IntInf.int, m : IntInf.int, s : IntInf.int)
        : (IntInf.int * IntInf.int) option =
    let
      fun tryX (xInt, tries) =
        if tries > 32 then NONE
        else
          let
            val x = IntInf.fromInt xInt
            val rhs = IntInf.mod (IntInf.+ (IntInf.* (x, IntInf.* (x, x)), IntInf.+ (IntInf.* (a, x), b)), n)
          in
            case sqrtModPOpt (rhs, n) of
              NONE => tryX (xInt + 1, tries + 1)
            | SOME y =>
                if IntInf.mod (IntInf.* (y, y), n) <> rhs then NONE
                else
                  let
                    val pt = EcPt (x, y)
                  in
                    case ecMul (n, a, s, pt) of
                      EcFail => NONE
                    | EcInf => tryX (xInt + 1, tries + 1)
                    | ptQ =>
                        (case ecMul (n, a, IntInf.quot (m, s), ptQ) of
                           EcInf => SOME (x, y)
                         | _ => NONE)
                  end
          end
    in
      tryX (1, 0)
    end

  fun curveTwists (n : IntInf.int, dNeg : IntInf.int, j0 : IntInf.int, rng0 : Random.gen)
        : (IntInf.int * IntInf.int) list * Random.gen =
    let
      fun nonResidue r =
        let
          val (w, r') = Random.word64 r
          val c = IntInf.+ (twoI, IntInf.mod (IntInf.fromLarge (Word64.toLargeInt w), IntInf.- (n, twoI)))
        in
          if jacobi (c, n) = ~1 then (c, r') else nonResidue r'
        end
      val (c, rng1) = nonResidue rng0
      val dInt = IntInf.toInt dNeg handle Overflow => 0
    in
      if dInt = ~3 orelse j0 = zeroI then
        (* j = 0: y^2 = x^3 + b, twists b = 1, g, g^2, g^3, g^4, g^5 for non-cube/non-square g. *)
        let
          fun findGen r =
            let
              val (w, r') = Random.word64 r
              val g = IntInf.+ (twoI, IntInf.mod (IntInf.fromLarge (Word64.toLargeInt w), IntInf.- (n, twoI)))
            in
              if powMod (g, IntInf.quot (IntInf.- (n, oneI), twoI), n) <> oneI andalso
                 powMod (g, IntInf.quot (IntInf.- (n, oneI), threeI), n) <> oneI then (g, r')
              else findGen r'
            end
          val (g, rng2) =
            if IntInf.rem (IntInf.- (n, oneI), threeI) = zeroI then findGen rng1
            else (c, rng1)
          val g2 = IntInf.mod (IntInf.* (g, g), n)
          val g3 = IntInf.mod (IntInf.* (g2, g), n)
          val g4 = IntInf.mod (IntInf.* (g3, g), n)
          val g5 = IntInf.mod (IntInf.* (g4, g), n)
        in
          ([(zeroI, oneI), (zeroI, g), (zeroI, g2), (zeroI, g3), (zeroI, g4), (zeroI, g5)], rng2)
        end
      else if dInt = ~4 orelse j0 = IntInf.fromInt 1728 then
        (* j = 1728: y^2 = x^3 + a*x, twists a = 1, c, c^2, c^3. *)
        let
          val c2 = IntInf.mod (IntInf.* (c, c), n)
          val c3 = IntInf.mod (IntInf.* (c2, c), n)
        in
          ([(oneI, zeroI), (c, zeroI), (c2, zeroI), (c3, zeroI)], rng1)
        end
      else
        case invModOpt (IntInf.mod (IntInf.- (IntInf.fromInt 1728, j0), n), n) of
          NONE => ([], rng1)
        | SOME invDen =>
            let
              val k = IntInf.mod (IntInf.* (j0, invDen), n)
              val a0 = IntInf.mod (IntInf.* (threeI, k), n)
              val b0 = IntInf.mod (IntInf.* (twoI, k), n)
              val c2 = IntInf.mod (IntInf.* (c, c), n)
              val c3 = IntInf.mod (IntInf.* (c2, c), n)
            in
              ([(a0, b0), (IntInf.mod (IntInf.* (a0, c2), n), IntInf.mod (IntInf.* (b0, c3), n))], rng1)
            end
    end

  fun provePrime (n : IntInf.int) : cert option =
    let
      fun prove (p : IntInf.int, rng : Random.gen) : (cert * Random.gen) option =
        if IntInf.<= (p, oneI) then NONE
        else if IntInf.<= (p, certBaseLimit) then
          if isPrimeSmallTrial p then SOME (SmallPrime p, rng) else NONE
        else if not (isPseudoPrime p) then NONE
        else
          case tryPocklington (p, fn q => Option.map #1 (prove (q, rng))) of
            SOME c => SOME (c, rng)
          | NONE =>
              let
                fun tryDiscs ([], _) = NONE
                  | tryDiscs ((dNeg, _) :: rest, r) =
                      case cornacchia4 (p, dNeg) of
                        NONE => tryDiscs (rest, r)
                      | SOME (u, v) =>
                          let
                            val orders = candidateOrders (p, dNeg, u, v)
                            val splitOrders =
                              List.mapPartial
                                (fn m =>
                                  case splitCurveOrder (p, m) of
                                    SOME (s, q) => SOME (m, s, q)
                                  | NONE => NONE)
                                orders
                          in
                            case splitOrders of
                              [] => tryDiscs (rest, r)
                            | _ =>
                                (case hilbertClassPoly dNeg of
                                   NONE => tryDiscs (rest, r)
                                 | SOME hPoly =>
                                     (case findOneRootOpt (hPoly, p, r) of
                                        NONE => tryDiscs (rest, r)
                                      | SOME (j0, r1) =>
                                          let
                                            val (twists, r2) = curveTwists (p, dNeg, j0, r1)
                                            fun tryOrders ([], rCur) = tryDiscs (rest, rCur)
                                              | tryOrders ((m, s, q) :: os, rCur) =
                                                  let
                                                    fun tryTwists [] = tryOrders (os, rCur)
                                                      | tryTwists ((a, b) :: ts) =
                                                          let
                                                            val discE =
                                                              IntInf.mod
                                                                (IntInf.+
                                                                   (IntInf.* (fourI, IntInf.* (a, IntInf.* (a, a))),
                                                                    IntInf.* (twentySevenI, IntInf.* (b, b))),
                                                                 p)
                                                          in
                                                            if gcdInf (discE, p) <> oneI then tryTwists ts
                                                            else
                                                              case findPointAndVerifyCurve (p, a, b, m, s) of
                                                                NONE => tryTwists ts
                                                              | SOME (px, py) =>
                                                                  (case prove (q, rCur) of
                                                                     NONE => tryOrders (os, rCur)
                                                                   | SOME (subC, r3) =>
                                                                       SOME (Ecpp {
                                                                         n = p, disc = dNeg,
                                                                         a = a, b = b, m = m, s = s, q = q,
                                                                         px = px, py = py, sub = subC
                                                                       }, r3))
                                                          end
                                                  in
                                                    tryTwists twists
                                                  end
                                          in
                                            tryOrders (splitOrders, r2)
                                          end))
                          end
              in
                tryDiscs (getEcppDiscs (), rng)
              end
    in
      Option.map #1 (prove (n, Random.fromSeed 0wx517CC1B727220A95))
    end

  fun isPrime (n : IntInf.int) : bool =
    if IntInf.<= (n, oneI) then false
    else if IntInf.< (n, pow2_64) then isPseudoPrime n
    else if not (isPseudoPrime n) then false
    else
      case provePrime n of
        SOME c => verifyCert c
      | NONE =>
          MathError.raiseError
            (MathError.Budget, "Prime.isPrime",
             "failed to construct primality certificate for probable prime")

  fun isPrimePower (n : IntInf.int) : (IntInf.int * int) option =
    if IntInf.<= (n, oneI) then NONE
    else if isPrime n then SOME (n, 1)
    else
      case MathBits.isPower (n, NONE) of
        NONE => NONE
      | SOME (k, r) => if isPrime r then SOME (r, k) else NONE

  (* ---- Certificate export ---- *)

  fun flattenCertSteps (c : cert) : cert list =
    case c of
      SmallPrime _ => [c]
    | Pocklington {witnesses, ...} =>
        c :: List.concat (List.map (fn (_, _, _, sub) => flattenCertSteps sub) witnesses)
    | Ecpp {sub, ...} => c :: flattenCertSteps sub

  fun jsonEscape (s : string) : string =
    String.translate
      (fn #"\"" => "\\\""
        | #"\\" => "\\\\"
        | #"\n" => "\\n"
        | c => String.str c)
      s

  fun exportCert (fmt : cert_format, c : cert) : string =
    let
      val steps = flattenCertSteps c
    in
      case fmt of
        CertPari =>
          let
            fun stepStr (SmallPrime p) = "[" ^ intInfToAscii p ^ "]"
              | stepStr (Pocklington {n, f, witnesses}) =
                  let
                    val wStr =
                      String.concatWith ", "
                        (List.map (fn (q, _, a, _) =>
                           "[" ^ intInfToAscii q ^ ", " ^ intInfToAscii a ^ "]") witnesses)
                  in
                    "[" ^ intInfToAscii n ^ ", " ^ intInfToAscii f ^ ", [" ^ wStr ^ "]]"
                  end
              | stepStr (Ecpp {n, a, b, m, q, px, py, ...}) =
                  "[" ^ intInfToAscii n ^ ", " ^ intInfToAscii a ^ ", " ^ intInfToAscii b
                  ^ ", " ^ intInfToAscii m ^ ", " ^ intInfToAscii q ^ ", ["
                  ^ intInfToAscii px ^ ", " ^ intInfToAscii py ^ "]]"
          in
            "[" ^ String.concatWith "; " (List.map stepStr steps) ^ "]"
          end
      | CertPrimo =>
          let
            val nTop = certifiedPrime c
            fun formatStep (_, SmallPrime p) =
                  "[SmallPrime]\nN=" ^ intInfToAscii p ^ "\n"
              | formatStep (idx, Pocklington {n, f, witnesses}) =
                  "[" ^ Int.toString idx ^ "]\nType=Pocklington\nN=" ^ intInfToAscii n
                  ^ "\nF=" ^ intInfToAscii f ^ "\n"
                  ^ String.concat
                      (List.map (fn (q, _, a, _) =>
                         "Q=" ^ intInfToAscii q ^ "\nW=" ^ intInfToAscii a ^ "\n") witnesses)
              | formatStep (idx, Ecpp {n, disc, a, b, m, s, q, px, py, ...}) =
                  "[" ^ Int.toString idx ^ "]\nType=ECPP\nN=" ^ intInfToAscii n
                  ^ "\nD=" ^ intInfToAscii disc ^ "\nA=" ^ intInfToAscii a
                  ^ "\nB=" ^ intInfToAscii b ^ "\nM=" ^ intInfToAscii m
                  ^ "\nS=" ^ intInfToAscii s ^ "\nQ=" ^ intInfToAscii q
                  ^ "\nX=" ^ intInfToAscii px ^ "\nY=" ^ intInfToAscii py ^ "\n"
            fun numberSteps (_, []) = []
              | numberSteps (i, x :: xs) = formatStep (i, x) :: numberSteps (i + 1, xs)
          in
            "[PRIMO - Primality Certificate]\n[Candidate]\nN=" ^ intInfToAscii nTop ^ "\n\n"
            ^ String.concatWith "\n" (numberSteps (1, steps))
          end
      | CertJson =>
          let
            fun stepJson (SmallPrime p) =
                  "{\"type\":\"small\",\"n\":\"" ^ intInfToAscii p ^ "\"}"
              | stepJson (Pocklington {n, f, witnesses}) =
                  let
                    val ws =
                      String.concatWith ","
                        (List.map (fn (q, e, a, _) =>
                           "{\"q\":\"" ^ intInfToAscii q ^ "\",\"e\":" ^ Int.toString e
                           ^ ",\"a\":\"" ^ intInfToAscii a ^ "\"}") witnesses)
                  in
                    "{\"type\":\"pocklington\",\"n\":\"" ^ intInfToAscii n
                    ^ "\",\"f\":\"" ^ intInfToAscii f ^ "\",\"witnesses\":[" ^ ws ^ "]}"
                  end
              | stepJson (Ecpp {n, disc, a, b, m, s, q, px, py, ...}) =
                  "{\"type\":\"ecpp\",\"n\":\"" ^ intInfToAscii n
                  ^ "\",\"d\":\"" ^ intInfToAscii disc
                  ^ "\",\"a\":\"" ^ intInfToAscii a
                  ^ "\",\"b\":\"" ^ intInfToAscii b
                  ^ "\",\"m\":\"" ^ intInfToAscii m
                  ^ "\",\"s\":\"" ^ intInfToAscii s
                  ^ "\",\"q\":\"" ^ intInfToAscii q
                  ^ "\",\"point\":[\"" ^ intInfToAscii px ^ "\",\"" ^ intInfToAscii py ^ "\"]}"
          in
            "{\"prime\":\"" ^ jsonEscape (intInfToAscii (certifiedPrime c))
            ^ "\",\"steps\":[" ^ String.concatWith "," (List.map stepJson steps) ^ "]}"
          end
    end

  (* ---- Prime enumeration and segmented sieves ---- *)

  fun nextPrime (n : IntInf.int) : IntInf.int =
    if IntInf.<= (n, twoI) then twoI
    else
      let
        val start = if IntInf.andb (n, oneI) = zeroI then IntInf.+ (n, oneI) else n
        fun scan c =
          if isPrime c then c else scan (IntInf.+ (c, twoI))
      in
        scan start
      end

  fun precPrime (n : IntInf.int) : IntInf.int option =
    if IntInf.< (n, twoI) then NONE
    else if n = twoI then SOME twoI
    else
      let
        val start = if IntInf.andb (n, oneI) = zeroI then IntInf.- (n, oneI) else n
        fun scan c =
          if IntInf.< (c, twoI) then NONE
          else if c = twoI then SOME twoI
          else if isPrime c then SOME c
          else scan (IntInf.- (c, twoI))
      in
        scan start
      end

  fun sieveUpTo (hi : int) : int vector =
    if hi < 2 then Vector.fromList []
    else
      let
        val half = (hi + 1) div 2
        val isComp = Word8Array.array (half, 0w0)
        fun mark (p, j) =
          if j >= half then ()
          else (Word8Array.update (isComp, j, 0w1); mark (p, j + p))
        fun sieve i =
          let
            val p = 2 * i + 1
          in
            if p * p > hi then ()
            else
              (if Word8Array.sub (isComp, i) = 0w0 then mark (p, (p * p - 1) div 2) else ();
               sieve (i + 1))
          end
        val () = sieve 1
        fun collect (i, acc) =
          if i >= half then List.rev acc
          else if Word8Array.sub (isComp, i) = 0w0 then collect (i + 1, (2 * i + 1) :: acc)
          else collect (i + 1, acc)
      in
        Vector.fromList (2 :: collect (1, []))
      end

  fun primesInRange (lo0 : IntInf.int, hi : IntInf.int) : IntInf.int vector =
    if IntInf.< (hi, twoI) orelse IntInf.< (hi, lo0) then Vector.fromList []
    else
      let
        val lo = IntInf.max (lo0, twoI)
        val span = IntInf.+ (IntInf.- (hi, lo), oneI)
        val smallMaxHi = IntInf.fromInt 1000000000000 (* 10^12 *)
      in
        if IntInf.<= (hi, IntInf.fromInt smallPrimeBound) then
          let
            val loI = IntInf.toInt lo
            val hiI = IntInf.toInt hi
            fun collect (i, acc) =
              if i >= smallTrialCount then List.rev acc
              else
                let
                  val p = Vector.sub (smallPrimes, i)
                in
                  if p > hiI then List.rev acc
                  else if p >= loI then collect (i + 1, IntInf.fromInt p :: acc)
                  else collect (i + 1, acc)
                end
          in
            Vector.fromList (collect (0, []))
          end
        else if IntInf.<= (hi, smallMaxHi) andalso IntInf.<= (span, IntInf.fromInt 50000000) then
          let
            val rootHi = IntInf.toInt (#1 (MathBits.sqrtInt hi))
            val basePrimes = sieveUpTo rootHi
            val nBase = Vector.length basePrimes
            val segSize = 65536
            val buf = Word8Array.array (segSize, 0w0)
            fun processSeg (segLo, acc) =
              if IntInf.> (segLo, hi) then List.rev acc
              else
                let
                  val segHi = IntInf.min (hi, IntInf.- (IntInf.+ (segLo, IntInf.fromInt segSize), oneI))
                  val segLen = IntInf.toInt (IntInf.+ (IntInf.- (segHi, segLo), oneI))
                  fun clear i =
                    if i >= segLen then ()
                    else (Word8Array.update (buf, i, 0w0); clear (i + 1))
                  val () = clear 0
                  fun markPrime idx =
                    if idx >= nBase then ()
                    else
                      let
                        val pInt = Vector.sub (basePrimes, idx)
                        val p = IntInf.fromInt pInt
                        val p2 = IntInf.* (p, p)
                      in
                        if IntInf.> (p2, segHi) then ()
                        else
                          let
                            val rem = IntInf.rem (segLo, p)
                            val first0 = if rem = zeroI then segLo else IntInf.+ (segLo, IntInf.- (p, rem))
                            val first = IntInf.max (first0, p2)
                            fun markPos off =
                              if off >= segLen then ()
                              else (Word8Array.update (buf, off, 0w1); markPos (off + pInt))
                          in
                            if IntInf.<= (first, segHi) then
                              markPos (IntInf.toInt (IntInf.- (first, segLo)))
                            else ();
                            markPrime (idx + 1)
                          end
                      end
                  val () = markPrime 0
                  fun collectSeg (i, curAcc) =
                    if i >= segLen then curAcc
                    else if Word8Array.sub (buf, i) = 0w0 then
                      collectSeg (i + 1, IntInf.+ (segLo, IntInf.fromInt i) :: curAcc)
                    else collectSeg (i + 1, curAcc)
                  val acc' = collectSeg (0, acc)
                in
                  processSeg (IntInf.+ (segHi, oneI), acc')
                end
          in
            Vector.fromList (processSeg (lo, []))
          end
        else
          let
            val initAcc = if lo = twoI then [twoI] else []
            val startOdd =
              if lo = twoI then threeI
              else if IntInf.andb (lo, oneI) = zeroI then IntInf.+ (lo, oneI)
              else lo
            fun scan (c, acc) =
              if IntInf.> (c, hi) then Vector.fromList (List.rev acc)
              else if isPrime c then scan (IntInf.+ (c, twoI), c :: acc)
              else scan (IntInf.+ (c, twoI), acc)
          in
            scan (startOdd, initAcc)
          end
      end

  fun firstPrimes (n : int) : IntInf.int vector =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "Prime.firstPrimes", "count must be >= 0")
    else if n > 50000000 then
      MathError.raiseError (MathError.Budget, "Prime.firstPrimes", "count exceeds sieve budget")
    else if n = 0 then Vector.fromList []
    else if n <= smallTrialCount then
      Vector.tabulate (n, fn i => Vector.sub (smallPrimesInf, i))
    else
      let
        val nf = Real.fromInt n
        val logN = Math.ln nf
        val logLogN = Math.ln logN
        val bound =
          if n < 6 then 13
          else Real.ceil (nf * (logN + logLogN)) + 32
        val basePrimes = sieveUpTo (Real.ceil (Math.sqrt (Real.fromInt bound)) + 16)
        val nBase = Vector.length basePrimes
        val segSize = 65536
        val buf = Word8Array.array (segSize, 0w0)
        fun processSeg (segLo, count, acc) =
          if count >= n then List.rev acc
          else
            let
              val segHi = segLo + segSize - 1
              fun clear i =
                if i >= segSize then ()
                else (Word8Array.update (buf, i, 0w0); clear (i + 1))
              val () = clear 0
              fun markPrime idx =
                if idx >= nBase then ()
                else
                  let
                    val p = Vector.sub (basePrimes, idx)
                    val p2 = p * p
                  in
                    if p2 > segHi then ()
                    else
                      let
                        val rem = segLo mod p
                        val first0 = if rem = 0 then segLo else segLo + (p - rem)
                        val first = Int.max (first0, p2)
                        fun markPos off =
                          if off >= segSize then ()
                          else (Word8Array.update (buf, off, 0w1); markPos (off + p))
                      in
                        if first <= segHi then markPos (first - segLo) else ();
                        markPrime (idx + 1)
                      end
                  end
              val () = markPrime 0
              fun collectSeg (i, cnt, curAcc) =
                if i >= segSize orelse cnt >= n then (cnt, curAcc)
                else if Word8Array.sub (buf, i) = 0w0 then
                  collectSeg (i + 1, cnt + 1, IntInf.fromInt (segLo + i) :: curAcc)
                else collectSeg (i + 1, cnt, curAcc)
              val (count', acc') = collectSeg (0, count, acc)
            in
              processSeg (segHi + 1, count', acc')
            end
      in
        Vector.fromList (processSeg (2, 0, []))
      end

  (* ---- Exact Meissel-Lehmer primePi ---- *)

  val piWheelProd : int = 30030
  val piWheelPhi : int = 5760
  val piWheelTblRef : int vector option ref = ref NONE
  val primePiMaxX : IntInf.int = IntInf.fromInt 100000000000000

  fun getPiWheelTbl () : int vector =
    case !piWheelTblRef of
      SOME v => v
    | NONE =>
        let
          val arr = Array.array (piWheelProd + 1, 0)
          fun ok x =
            x mod 2 <> 0 andalso x mod 3 <> 0 andalso x mod 5 <> 0
            andalso x mod 7 <> 0 andalso x mod 11 <> 0 andalso x mod 13 <> 0
          fun fill (i, c) =
            if i > piWheelProd then ()
            else
              let
                val c' = if i > 0 andalso ok i then c + 1 else c
              in
                Array.update (arr, i, c');
                fill (i + 1, c')
              end
          val () = fill (0, 0)
          val v = Vector.tabulate (piWheelProd + 1, fn i => Array.sub (arr, i))
        in
          piWheelTblRef := SOME v;
          v
        end

  fun primePi (x : IntInf.int) : IntInf.int =
    if IntInf.< (x, twoI) then zeroI
    else if IntInf.<= (x, IntInf.fromInt smallPrimeBound) then
      let
        val xInt = IntInf.toInt x
        fun bsearch (lo, hi) =
          if lo > hi then lo
          else
            let
              val mid = (lo + hi) div 2
            in
              if Vector.sub (smallPrimes, mid) <= xInt then bsearch (mid + 1, hi)
              else bsearch (lo, mid - 1)
            end
      in
        IntInf.fromInt (bsearch (0, smallTrialCount - 1))
      end
    else if IntInf.> (x, primePiMaxX) then
      MathError.raiseError (MathError.Budget, "Prime.primePi", "x exceeds primePi sieve budget (10^14)")
    else
      let
        (* Choose sieve limit S = max(floor(x^(1/2)), min(floor(x^(2/3)), 8000000)). *)
        val r2 = IntInf.toInt (#1 (MathBits.sqrtInt x))
        val r3 = IntInf.toInt (MathBits.sqrtnInt (x, 3))
        val x23 = IntInf.quot (x, IntInf.fromInt (Int.max (1, r3)))
        val maxS = IntInf.fromInt 8000000
        val sieveLim = Int.max (r2 + 2, IntInf.toInt (IntInf.min (x23 + 2, maxS)))
        (* Odd-only bitset or byte array up to sieveLim and prefix pi count. *)
        val half = (sieveLim + 1) div 2
        val isComp = Word8Array.array (half, 0w0)
        fun mark (p, j) =
          if j >= half then ()
          else (Word8Array.update (isComp, j, 0w1); mark (p, j + p))
        fun sieve i =
          let
            val p = 2 * i + 1
          in
            if p * p > sieveLim then ()
            else
              (if Word8Array.sub (isComp, i) = 0w0 then mark (p, (p * p - 1) div 2) else ();
               sieve (i + 1))
          end
        val () = sieve 1
        (* piOdd[i] = pi(2*i + 1) for i >= 0, with piOdd[0] = 0 (1 is not prime). *)
        val piOdd = Array.array (half, 0)
        fun buildPi (i, cnt, plist) =
          if i >= half then List.rev plist
          else
            let
              val isP = Word8Array.sub (isComp, i) = 0w0
              val cnt' = if isP then cnt + 1 else cnt
              val plist' = if isP then (2 * i + 1) :: plist else plist
            in
              Array.update (piOdd, i, cnt');
              buildPi (i + 1, cnt', plist')
            end
        val () = Array.update (piOdd, 0, 1) (* 2 is <= 1? Actually pi(2*0+1) -> special-case m < 2. *)
        val primeList = 2 :: buildPi (1, 1, [])
        val primesV = Vector.fromList primeList
        val nPrimes = Vector.length primesV

        fun piSmall (m : int) : int =
          if m < 2 then 0
          else if m = 2 then 1
          else Array.sub (piOdd, (m - 1) div 2)

        val wheelTbl = getPiWheelTbl ()

        fun phi6 (m : IntInf.int) : IntInf.int =
          let
            val (q, r) = IntInf.quotRem (m, IntInf.fromInt piWheelProd)
          in
            IntInf.+ (IntInf.* (q, IntInf.fromInt piWheelPhi),
                      IntInf.fromInt (Vector.sub (wheelTbl, IntInf.toInt r)))
          end

        (* Memoize phi(m, c) for small m <= 32768 and c <= 256. *)
        val memoM = 16384
        val memoC = 128
        val memo = Array.array (memoM * memoC, ~1)

        fun phi (m : IntInf.int, c : int) : IntInf.int =
          if c = 0 then m
          else if c = 6 andalso IntInf.>= (m, zeroI) then phi6 m
          else if IntInf.<= (m, zeroI) then zeroI
          else if m = oneI then oneI
          else
            let
              val pc = Vector.sub (primesV, c - 1) (* 1-based c: p_1 = 2 at index 0 *)
              val pcI = IntInf.fromInt pc
            in
              if IntInf.< (m, pcI) then oneI
              else if IntInf.<= (m, IntInf.fromInt sieveLim) then
                let
                  val mInt = IntInf.toInt m
                  val pNext = if c < nPrimes then Vector.sub (primesV, c) else sieveLim + 1
                  val pNext2 = IntInf.* (IntInf.fromInt pNext, IntInf.fromInt pNext)
                in
                  if IntInf.< (m, pNext2) then
                    IntInf.fromInt (piSmall mInt - c + 1)
                  else if mInt < memoM andalso c < memoC then
                    let
                      val idx = mInt * memoC + c
                      val cached = Array.sub (memo, idx)
                    in
                      if cached >= 0 then IntInf.fromInt cached
                      else
                        let
                          val res = IntInf.- (phi (m, c - 1), phi (IntInf.quot (m, pcI), c - 1))
                        in
                          if IntInf.< (res, IntInf.fromInt 1073741824) then
                            Array.update (memo, idx, IntInf.toInt res)
                          else ();
                          res
                        end
                    end
                  else
                    IntInf.- (phi (m, c - 1), phi (IntInf.quot (m, pcI), c - 1))
                end
              else
                IntInf.- (phi (m, c - 1), phi (IntInf.quot (m, pcI), c - 1))
            end

        fun piAny (y : IntInf.int) : IntInf.int =
          if IntInf.<= (y, IntInf.fromInt sieveLim) then
            IntInf.fromInt (piSmall (IntInf.toInt y))
          else
            primePi y

        val a = piSmall r3
        val b = piSmall r2
        val phiXA = phi (x, a)
        val abTerm =
          IntInf.quot
            (IntInf.* (IntInf.fromInt (b + a - 2), IntInf.fromInt (b - a + 1)), twoI)
        fun sumPi (i, acc) =
          if i >= b then acc
          else
            let
              val piVal = piAny (IntInf.quot (x, IntInf.fromInt (Vector.sub (primesV, i))))
            in
              sumPi (i + 1, IntInf.+ (acc, piVal))
            end
        val p2Sum = sumPi (a, zeroI)
      in
        IntInf.- (IntInf.+ (phiXA, abTerm), p2Sum)
      end

  fun nthPrime (k : int) : IntInf.int =
    if k < 1 then
      MathError.raiseError (MathError.Domain, "Prime.nthPrime", "index k must be >= 1")
    else if k <= smallTrialCount then
      Vector.sub (smallPrimesInf, k - 1)
    else
      let
        val kf = Real.fromInt k
        val lk = Math.ln kf
        val llk = Math.ln lk
        val est =
          IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST (kf * (lk + llk - 1.0 + (llk - 2.0) / lk)))
        val loGuess = IntInf.max (twoI, IntInf.- (est, IntInf.fromInt (Int.max (1000, k div 50))))
        val hiGuess = IntInf.+ (est, IntInf.fromInt (Int.max (1000, k div 25)))
        val kI = IntInf.fromInt k
        fun bsearch (lo, hi) =
          if IntInf.>= (lo, hi) then lo
          else
            let
              val mid = IntInf.quot (IntInf.+ (lo, hi), twoI)
              val cnt = primePi mid
            in
              if IntInf.< (cnt, kI) then bsearch (IntInf.+ (mid, oneI), hi)
              else bsearch (lo, mid)
            end
        val approx = bsearch (loGuess, hiGuess)
        val c0 = primePi (IntInf.- (approx, oneI))
        val approxPrime = isPrime approx
      in
        if c0 = IntInf.fromInt (k - 1) andalso approxPrime then approx
        else
          let
            fun scanUp (p, cnt) =
              if isPrime p then
                if cnt + 1 = k then p else scanUp (IntInf.+ (p, oneI), cnt + 1)
              else scanUp (IntInf.+ (p, oneI), cnt)
            fun scanDown (p, cnt) =
              if isPrime p then
                if cnt = k then p else scanDown (IntInf.- (p, oneI), cnt - 1)
              else scanDown (IntInf.- (p, oneI), cnt)
            val cntApprox = IntInf.toInt c0 + (if approxPrime then 1 else 0)
          in
            if cntApprox < k then scanUp (IntInf.+ (approx, oneI), cntApprox)
            else scanDown (approx, cntApprox)
          end
      end

  (* ---- Uniform randomPrime ---- *)

  fun randomBelowInf (bound : IntInf.int, rng0 : Random.gen) : IntInf.int * Random.gen =
    let
      val bits = MathBits.bitLength (IntInf.- (bound, oneI))
      val words = (bits + 63) div 64
      val topBits = bits - (words - 1) * 64
      val topMask =
        if topBits = 64 then Word64.fromInt ~1
        else Word64.- (Word64.<< (0w1, Word.fromInt topBits), 0w1)
      fun draw (0, acc, r) = (acc, r)
        | draw (k, acc, r) =
            let
              val (w, r') = Random.word64 r
              val w' = if k = words then Word64.andb (w, topMask) else w
              val acc' = IntInf.+ (IntInf.<< (acc, 0w64), IntInf.fromLarge (Word64.toLargeInt w'))
            in
              draw (k - 1, acc', r')
            end
      fun reject r =
        let
          val (x, r') = draw (words, zeroI, r)
        in
          if IntInf.< (x, bound) then (x, r') else reject r'
        end
    in
      reject rng0
    end

  fun randomPrime (rng0 : Random.gen, bound : IntInf.int, congOpt : (IntInf.int * IntInf.int) option)
        : IntInf.int * Random.gen =
    if IntInf.<= (bound, twoI) then
      MathError.raiseError (MathError.Domain, "Prime.randomPrime", "bound must be > 2")
    else
      case congOpt of
        NONE =>
          if IntInf.<= (bound, IntInf.fromInt 10000) then
            let
              val ps = primesInRange (twoI, IntInf.- (bound, oneI))
              val len = Vector.length ps
            in
              if len = 0 then
                MathError.raiseError (MathError.Domain, "Prime.randomPrime", "no primes below bound")
              else
                let
                  val (idx, rng1) = Random.below (Word64.fromInt len) rng0
                in
                  (Vector.sub (ps, Word64.toInt idx), rng1)
                end
            end
          else
            let
              fun tryDraw r =
                let
                  val (x, r') = randomBelowInf (bound, r)
                in
                  if IntInf.>= (x, twoI) andalso isPrime x then (x, r')
                  else tryDraw r'
                end
            in
              tryDraw rng0
            end
      | SOME (a, q) =>
          if IntInf.<= (q, zeroI) then
            MathError.raiseError (MathError.Domain, "Prime.randomPrime", "congruence modulus q must be >= 1")
          else
            let
              val a0 = IntInf.mod (a, q)
              val g = gcdInf (a0, q)
            in
              if IntInf.> (g, oneI) then
                if IntInf.mod (g, q) = a0 andalso IntInf.< (g, bound) andalso isPrime g then (g, rng0)
                else
                  MathError.raiseError
                    (MathError.Domain, "Prime.randomPrime",
                     "no prime exists in congruence class")
              else if q = oneI then
                randomPrime (rng0, bound, NONE)
              else
                let
                  val minK = if IntInf.>= (a0, twoI) then zeroI else oneI
                  val maxK = IntInf.div (IntInf.- (IntInf.- (bound, oneI), a0), q)
                in
                  if IntInf.< (maxK, minK) then
                    MathError.raiseError
                      (MathError.Domain, "Prime.randomPrime",
                       "no prime exists below bound in congruence class")
                  else
                    let
                      val countK = IntInf.+ (IntInf.- (maxK, minK), oneI)
                    in
                      if IntInf.<= (countK, IntInf.fromInt 2000) then
                        let
                          fun collect (k, acc) =
                            if IntInf.> (k, maxK) then List.rev acc
                            else
                              let
                                val c = IntInf.+ (a0, IntInf.* (k, q))
                              in
                                if isPrime c then collect (IntInf.+ (k, oneI), c :: acc)
                                else collect (IntInf.+ (k, oneI), acc)
                              end
                          val valid = Vector.fromList (collect (minK, []))
                          val len = Vector.length valid
                        in
                          if len = 0 then
                            MathError.raiseError
                              (MathError.Domain, "Prime.randomPrime",
                               "no prime exists below bound in congruence class")
                          else
                            let
                              val (idx, rng1) = Random.below (Word64.fromInt len) rng0
                            in
                              (Vector.sub (valid, Word64.toInt idx), rng1)
                            end
                        end
                      else
                        let
                          fun tryDraw (r, tries) =
                            if tries > 100000 then
                              MathError.raiseError
                                (MathError.Domain, "Prime.randomPrime",
                                 "no prime found in congruence class")
                            else
                              let
                                val (kOff, r') = randomBelowInf (countK, r)
                                val c = IntInf.+ (a0, IntInf.* (IntInf.+ (minK, kOff), q))
                              in
                                if IntInf.>= (c, twoI) andalso isPrime c then (c, r')
                                else tryDraw (r', tries + 1)
                              end
                        in
                          tryDraw (rng0, 0)
                        end
                    end
                end
            end

  (* ---- Kummer regularity: B_2, ..., B_{p-3} mod p ---- *)

  fun isRegularPrime (p : IntInf.int) : bool =
    if IntInf.<= (p, twoI) orelse not (isPrime p) then
      MathError.raiseError (MathError.NotPrime, "Prime.isRegularPrime", "expected an odd prime")
    else if IntInf.< (p, IntInf.fromInt 37) then true
    else
      let
        (* Invert F(x) = sum_{j=0}^{p-3} x^j / (j+1)! mod (p, x^{p-2}). *)
        val pInt =
          if IntInf.<= (p, IntInf.fromInt 1000000) then IntInf.toInt p
          else
            MathError.raiseError
              (MathError.Budget, "Prime.isRegularPrime", "prime exceeds O(p^2) regularity budget")
        val deg = pInt - 2 (* compute g_0 .. g_{p-3} *)
        (* Precompute c[j] = 1/(j+1)! mod p for j = 0 .. deg-1 with a single inversion. *)
        val cArr = Array.array (deg, zeroI)
        fun prodFact (k, acc) =
          if k > deg then acc
          else prodFact (k + 1, IntInf.mod (IntInf.* (acc, IntInf.fromInt k), p))
        val factDeg = prodFact (2, oneI)
        val invDeg =
          case invModOpt (factDeg, p) of
            SOME v => v
          | NONE => zeroI
        fun fillBack (j, invCur) =
          if j < 0 then ()
          else
            (Array.update (cArr, j, invCur);
             fillBack (j - 1, IntInf.mod (IntInf.* (invCur, IntInf.fromInt (j + 1)), p)))
        val () = fillBack (deg - 1, invDeg)
        val gArr = Array.array (deg, zeroI)
        val () = Array.update (gArr, 0, oneI)
        val () =
          if deg > 1 then
            Array.update (gArr, 1, IntInf.~>> (IntInf.- (p, oneI), 0w1))
          else ()
        (* B_m / m! = g_m mod p, and B_m = 0 for odd m >= 3. *)
        fun computeEven m =
          if m >= deg then true
          else
            let
              (* g_m = - sum_{j=1}^m c_j * g_{m-j} mod p, skipping odd m-j >= 3. *)
              val s0 = IntInf.* (Array.sub (cArr, m - 1), Array.sub (gArr, 1))
              fun sumEven (j, acc) =
                if j > m then acc
                else
                  let
                    val term = IntInf.* (Array.sub (cArr, j), Array.sub (gArr, m - j))
                  in
                    sumEven (j + 2, IntInf.mod (IntInf.+ (acc, term), p))
                  end
              val total = IntInf.mod (IntInf.+ (s0, sumEven (2, zeroI)), p)
              val gm = if total = zeroI then zeroI else IntInf.- (p, total)
            in
              if gm = zeroI then false
              else
                (Array.update (gArr, m, gm);
                 computeEven (m + 2))
            end
      in
        computeEven 2
      end

  (* ---- Modular square roots modulo prime ---- *)

  fun sqrtMod (a0 : IntInf.int, p : IntInf.int) : IntInf.int option =
    if IntInf.< (p, twoI) orelse not (isPrime p) then
      MathError.raiseError (MathError.NotPrime, "Prime.sqrtMod", "modulus must be prime")
    else
      sqrtModPOpt (a0, p)
end
