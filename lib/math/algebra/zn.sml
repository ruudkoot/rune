(* Modular integer rings `Z/nZ` with arbitrary runtime modulus `n >= 1`,
   Montgomery multiplication for large odd moduli, arbitrary-modulus CRT,
   centered lifting, and first-class `RingCtx` / `FieldCtx` adapters. *)

structure Zn :> ZN =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val montThresh : IntInf.int = IntInf.<< (oneI, 0w128)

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

  val bitLen : IntInf.int -> int = MathAlgNtInternal.bitLen
  val extGcd : IntInf.int * IntInf.int -> {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    MathAlgNtInternal.extGcdInf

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

  fun fieldCtxOpt (r : ring) : elem RingCtx.field_ctx option =
    let
      val n = #n r
    in
      if not (MathAlgNtInternal.isPrime n) then NONE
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
