(* Modular integer rings `Z/nZ` with arbitrary runtime modulus `n >= 1`,
   Montgomery multiplication for large odd moduli, arbitrary-modulus CRT,
   centered lifting, and first-class `RingCtx` / `FieldCtx` adapters. *)

structure Zn :> ZN =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val fourI : IntInf.int = IntInf.fromInt 4
  val fiveI : IntInf.int = IntInf.fromInt 5
  val montThresh : IntInf.int = IntInf.<< (oneI, 0w128)
  val pow2_64 : IntInf.int = IntInf.<< (oneI, 0w64)

  datatype mont =
      NoMont
    | Mont of {
        k : int,
        mask : IntInf.int,
        nPrime : IntInf.int,
        r2 : IntInf.int
      }

  type ring = {
    n : IntInf.int,
    mont : mont
  }

  type elem = IntInf.int

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, zeroI) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun bitLen (x : IntInf.int) : int =
    let
      val mask30 = IntInf.- (IntInf.<< (oneI, 0w30), oneI)
      fun smallLen (0, acc) = acc
        | smallLen (w, acc) = smallLen (w div 2, acc + 1)
      fun go (y, acc) =
        if IntInf.<= (y, mask30) then acc + smallLen (IntInf.toInt y, 0)
        else go (IntInf.~>> (y, 0w30), acc + 30)
    in
      if x = zeroI then 0 else go (IntInf.abs x, 0)
    end

  fun extGcd (a : IntInf.int, b : IntInf.int) : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val {g, u = u0, v = v0} = go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun montRedc (n : IntInf.int, k : int, mask : IntInf.int, nPrime : IntInf.int, t : IntInf.int) : IntInf.int =
    let
      val m = IntInf.andb (IntInf.* (IntInf.andb (t, mask), nPrime), mask)
      val u = IntInf.~>> (IntInf.+ (t, IntInf.* (m, n)), Word.fromInt k)
    in
      if IntInf.>= (u, n) then IntInf.- (u, n) else u
    end

  fun make (n : IntInf.int) : ring =
    if IntInf.<= (n, zeroI) then
      MathError.raiseError
        (MathError.Domain, "Zn.make",
         "modulus must be >= 1, got " ^ intInfToAscii n)
    else if IntInf.>= (n, montThresh) andalso IntInf.andb (n, oneI) <> zeroI then
      let
        val k = bitLen n
        val r = IntInf.<< (oneI, Word.fromInt k)
        val mask = IntInf.- (r, oneI)
        val {u, ...} = extGcd (n, r)
        val nPrime = IntInf.mod (IntInf.~ u, r)
        val r2 = IntInf.mod (IntInf.<< (oneI, Word.fromInt (2 * k)), n)
      in
        {n = n, mont = Mont {k = k, mask = mask, nPrime = nPrime, r2 = r2}}
      end
    else
      {n = n, mont = NoMont}

  fun modulus (r : ring) : IntInf.int = #n r

  fun characteristic (r : ring) : IntInf.int = #n r

  fun ofInt (r : ring, a : IntInf.int) : elem =
    if #n r = oneI then zeroI else IntInf.mod (a, #n r)

  fun lift (x : elem) : IntInf.int = x

  fun centerLift (r : ring, x : elem) : IntInf.int =
    let
      val n = #n r
      val x0 = IntInf.mod (x, n)
    in
      if IntInf.> (IntInf.* (twoI, x0), n) then IntInf.- (x0, n) else x0
    end

  fun zero (_ : ring) : elem = zeroI

  fun one (r : ring) : elem =
    if #n r = oneI then zeroI else oneI

  fun isZero (x : elem) : bool = (x = zeroI)

  fun add (r : ring, a : elem, b : elem) : elem =
    let
      val n = #n r
      val s = IntInf.+ (a, b)
    in
      if IntInf.>= (s, n) then IntInf.- (s, n) else s
    end

  fun sub (r : ring, a : elem, b : elem) : elem =
    let
      val n = #n r
      val d = IntInf.- (a, b)
    in
      if IntInf.< (d, zeroI) then IntInf.+ (d, n) else d
    end

  fun neg (r : ring, a : elem) : elem =
    if a = zeroI then zeroI else IntInf.- (#n r, a)

  fun mul (r : ring, a : elem, b : elem) : elem =
    let
      val n = #n r
    in
      if n = oneI then zeroI
      else
        case #mont r of
          NoMont => IntInf.mod (IntInf.* (a, b), n)
        | Mont {k, mask, nPrime, r2} =>
            let
              val t1 = montRedc (n, k, mask, nPrime, IntInf.* (a, b))
            in
              montRedc (n, k, mask, nPrime, IntInf.* (t1, r2))
            end
    end

  fun invOpt (r : ring, a : elem) : elem option =
    let
      val n = #n r
    in
      if n = oneI then SOME zeroI
      else if a = zeroI then NONE
      else
        let
          val {g, u, ...} = extGcd (a, n)
        in
          if g <> oneI then NONE
          else SOME (IntInf.mod (u, n))
        end
    end

  fun divOpt (r : ring, a : elem, b : elem) : elem option =
    case invOpt (r, b) of
      NONE => NONE
    | SOME bInv => SOME (mul (r, a, bInv))

  fun powNonNeg (r : ring, a : elem, e : IntInf.int) : elem =
    let
      val n = #n r
    in
      if n = oneI then zeroI
      else if e = zeroI then oneI
      else
        case #mont r of
          NoMont =>
            let
              fun go (base, exp, acc) =
                if exp = zeroI then acc
                else
                  let
                    val acc' = if IntInf.andb (exp, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, base), n) else acc
                    val base' = IntInf.mod (IntInf.* (base, base), n)
                  in
                    go (base', IntInf.~>> (exp, 0w1), acc')
                  end
            in
              go (a, e, oneI)
            end
        | Mont {k, mask, nPrime, r2} =>
            let
              val aM = montRedc (n, k, mask, nPrime, IntInf.* (a, r2))
              val accM0 = montRedc (n, k, mask, nPrime, r2)
              fun go (baseM, exp, accM) =
                if exp = zeroI then montRedc (n, k, mask, nPrime, accM)
                else
                  let
                    val accM' =
                      if IntInf.andb (exp, oneI) <> zeroI then
                        montRedc (n, k, mask, nPrime, IntInf.* (accM, baseM))
                      else accM
                    val baseM' = montRedc (n, k, mask, nPrime, IntInf.* (baseM, baseM))
                  in
                    go (baseM', IntInf.~>> (exp, 0w1), accM')
                  end
            in
              go (aM, e, accM0)
            end
    end

  fun pow (r : ring, a : elem, e : IntInf.int) : elem =
    if IntInf.< (e, zeroI) then
      case invOpt (r, a) of
        NONE =>
          MathError.raiseError
            (MathError.DivByZero, "Zn.pow",
             "non-unit base with negative exponent")
      | SOME aInv => powNonNeg (r, aInv, IntInf.~ e)
    else
      powNonNeg (r, a, e)

  fun chinese ((r1 : ring, a1 : elem), (r2 : ring, a2 : elem)) : (ring * elem) option =
    let
      val n1 = #n r1
      val n2 = #n r2
      val x1 = ofInt (r1, a1)
      val x2 = ofInt (r2, a2)
      val {g, u, ...} = extGcd (n1, n2)
      val (q, rem) = IntInf.quotRem (IntInf.- (x2, x1), g)
    in
      if rem <> zeroI then NONE
      else
        let
          val n2DivG = IntInf.quot (n2, g)
          val lcm = IntInf.* (IntInf.quot (n1, g), n2)
          val k = IntInf.mod (IntInf.* (q, u), n2DivG)
          val x = IntInf.mod (IntInf.+ (x1, IntInf.* (n1, k)), lcm)
          val rOut = make lcm
        in
          SOME (rOut, ofInt (rOut, x))
        end
    end

  fun chineseList (eqs : (ring * elem) list) : (ring * elem) option =
    case eqs of
      [] => SOME (make oneI, zeroI)
    | (r0, a0) :: rest =>
        let
          fun loop (acc, []) = SOME acc
            | loop (acc, eq :: tl) =
                case chinese (acc, eq) of
                  NONE => NONE
                | SOME acc' => loop (acc', tl)
        in
          loop ((r0, ofInt (r0, a0)), rest)
        end

  fun ringCtx (r : ring) : elem RingCtx.ring_ctx =
    let
      val n = #n r
    in
      {
        name = "Z/" ^ intInfToAscii n ^ "Z",
        isCommutative = true,
        characteristic = n,
        zero = zero r,
        one = one r,
        isZero = isZero,
        equal = fn (a, b) => a = b,
        compare = IntInf.compare,
        toString = intInfToAscii,
        add = fn (a, b) => add (r, a, b),
        sub = fn (a, b) => sub (r, a, b),
        neg = fn a => neg (r, a),
        mul = fn (a, b) => mul (r, a, b),
        fromInt = fn k => ofInt (r, k),
        invOpt = fn a => invOpt (r, a)
      }
    end

  (* Deterministic < 2^64 + BPSW >= 2^64 matching MathAlg.MathPrimeFieldFn *)
  local
    fun modPow (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
      let
        fun go (b, e, acc) =
          if e = zeroI then acc
          else
            let
              val acc' = if IntInf.andb (e, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, b), m) else acc
              val b' = IntInf.mod (IntInf.* (b, b), m)
            in
              go (b', IntInf.~>> (e, 0w1), acc')
            end
      in
        go (IntInf.mod (base, m), exp, oneI)
      end

    fun factorTwos (d : IntInf.int, s : int) : IntInf.int * int =
      if IntInf.andb (d, oneI) = zeroI then factorTwos (IntInf.~>> (d, 0w1), s + 1)
      else (d, s)

    fun passesWitness (n : IntInf.int, d : IntInf.int, s : int, a : IntInf.int) : bool =
      let
        val aMod = IntInf.mod (a, n)
      in
        if aMod = zeroI then true
        else
          let
            val x0 = modPow (aMod, d, n)
            val nm1 = IntInf.- (n, oneI)
            fun sqLoop (x, r) =
              if r >= s then false
              else
                let
                  val x' = IntInf.mod (IntInf.* (x, x), n)
                in
                  if x' = nm1 then true
                  else if x' = oneI then false
                  else sqLoop (x', r + 1)
                end
          in
            if x0 = oneI orelse x0 = nm1 then true else sqLoop (x0, 1)
          end
      end

    val smallPrimes : IntInf.int list =
      List.map IntInf.fromInt
        [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41,
         43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89, 97]

    val det64Witnesses : IntInf.int list =
      [IntInf.fromInt 2, IntInf.fromInt 325, IntInf.fromInt 9375, IntInf.fromInt 28178,
       IntInf.fromInt 450775, IntInf.fromInt 9780504,
       IntInf.+ (IntInf.* (IntInf.fromInt 17952, IntInf.fromInt 100000), IntInf.fromInt 65022)]

    fun isPerfectSquare (n : IntInf.int) : bool =
      if IntInf.< (n, zeroI) then false
      else if n = zeroI orelse n = oneI then true
      else
        let
          val bits = bitLen n
          val init = IntInf.<< (oneI, Word.fromInt ((bits + 1) div 2))
          fun newton x =
            let
              val y = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), twoI)
            in
              if IntInf.>= (y, x) then x else newton y
            end
          val s = newton init
        in
          IntInf.* (s, s) = n
        end

    fun jacobi (a0 : IntInf.int, n0 : IntInf.int) : int =
      let
        fun go (a, n, t) =
          if a = zeroI then (if n = oneI then t else 0)
          else
            let
              fun strip2 (x, nMod8, curT) =
                if IntInf.andb (x, oneI) = zeroI then
                  let
                    val curT' = if nMod8 = 3 orelse nMod8 = 5 then ~curT else curT
                  in
                    strip2 (IntInf.~>> (x, 0w1), nMod8, curT')
                  end
                else (x, curT)
              val nMod8 = IntInf.toInt (IntInf.andb (n, IntInf.fromInt 7))
              val (a1, t1) = strip2 (a, nMod8, t)
              val aMod4 = IntInf.toInt (IntInf.andb (a1, IntInf.fromInt 3))
              val nMod4 = IntInf.toInt (IntInf.andb (n, IntInf.fromInt 3))
              val t2 = if aMod4 = 3 andalso nMod4 = 3 then ~t1 else t1
            in
              go (IntInf.mod (n, a1), a1, t2)
            end
      in
        go (IntInf.mod (a0, n0), n0, 1)
      end

    fun findSelfridgeD (n : IntInf.int) : IntInf.int option =
      let
        fun loop (absD : IntInf.int, neg : bool) =
          let
            val d = if neg then IntInf.~ absD else absD
            val j = jacobi (d, n)
          in
            if j = ~1 then SOME d
            else if j = 0 andalso IntInf.< (absD, n) then NONE
            else loop (IntInf.+ (absD, twoI), not neg)
          end
      in
        loop (fiveI, false)
      end

    fun strongLucasPsp (n : IntInf.int) : bool =
      if isPerfectSquare n then false
      else
        case findSelfridgeD n of
          NONE => false
        | SOME dVal =>
            let
              val pVal = oneI
              val qVal = IntInf.quot (IntInf.- (oneI, dVal), fourI)
              val (dExp, s) = factorTwos (IntInf.+ (n, oneI), 0)
              fun halfMod x =
                let
                  val x' = if IntInf.andb (x, oneI) <> zeroI then IntInf.+ (x, n) else x
                in
                  IntInf.mod (IntInf.~>> (x', 0w1), n)
                end
              fun bitsOf (e, acc) =
                if e = zeroI then acc
                else bitsOf (IntInf.~>> (e, 0w1), (IntInf.andb (e, oneI) <> zeroI) :: acc)
              val bits =
                case bitsOf (dExp, []) of
                  _ :: rest => rest
                | [] => []
              val qMod = IntInf.mod (qVal, n)
              val dMod = IntInf.mod (dVal, n)
              fun step (bit, (u, v, qk)) =
                let
                  val u2 = IntInf.mod (IntInf.* (u, v), n)
                  val v2 = IntInf.mod (IntInf.- (IntInf.* (v, v), IntInf.* (twoI, qk)), n)
                  val q2 = IntInf.mod (IntInf.* (qk, qk), n)
                in
                  if not bit then (u2, v2, q2)
                  else
                    let
                      val u3 = halfMod (IntInf.+ (IntInf.* (pVal, u2), v2))
                      val v3 = halfMod (IntInf.+ (IntInf.* (dMod, u2), IntInf.* (pVal, v2)))
                      val q3 = IntInf.mod (IntInf.* (q2, qMod), n)
                    in
                      (u3, v3, q3)
                    end
                end
              val (uD, vD, qD) = List.foldl step (oneI, IntInf.mod (pVal, n), qMod) bits
              fun checkV (_, _, 0) = false
                | checkV (v, qk, rem) =
                    let
                      val vNext = IntInf.mod (IntInf.- (IntInf.* (v, v), IntInf.* (twoI, qk)), n)
                    in
                      if vNext = zeroI then true
                      else checkV (vNext, IntInf.mod (IntInf.* (qk, qk), n), rem - 1)
                    end
            in
              uD = zeroI orelse vD = zeroI orelse checkV (vD, qD, s - 1)
            end
  in
    fun isPrime (n : IntInf.int) : bool =
      if IntInf.< (n, twoI) then false
      else
        let
          fun checkSmall [] =
                if IntInf.< (n, IntInf.fromInt 10201) then true
                else
                  let
                    val (d, s) = factorTwos (IntInf.- (n, oneI), 0)
                  in
                    if IntInf.< (n, pow2_64) then
                      List.all (fn a => passesWitness (n, d, s, a)) det64Witnesses
                    else
                      List.all (fn a => passesWitness (n, d, s, a)) smallPrimes
                      andalso strongLucasPsp n
                  end
            | checkSmall (p :: ps) =
                if n = p then true
                else if IntInf.rem (n, p) = zeroI then false
                else checkSmall ps
        in
          checkSmall smallPrimes
        end
  end

  fun fieldCtxOpt (r : ring) : elem RingCtx.field_ctx option =
    let
      val n = #n r
    in
      if not (isPrime n) then NONE
      else
        let
          val rc = ringCtx r
          fun inv (a : elem) : elem =
            case invOpt (r, a) of
              SOME v => v
            | NONE => MathError.raiseError (MathError.DivByZero, "Zn.fieldCtx.inv", "division by zero")
          fun divF (a : elem, b : elem) : elem = mul (r, a, inv b)
          fun fromRational (q : Rational.t) : elem =
            let
              val d = ofInt (r, Rational.den q)
            in
              if d = zeroI then
                MathError.raiseError (MathError.DivByZero, "Zn.fieldCtx.fromRational", "denominator vanishes modulo p")
              else
                mul (r, ofInt (r, Rational.num q), inv d)
            end
        in
          SOME {
            ring = rc,
            inv = inv,
            divF = divF,
            fromRational = fromRational
          }
        end
    end
end
