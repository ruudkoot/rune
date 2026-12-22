(* Core SML '97 algebraic domain implementations (`IntRing`, `RatField`,
   `Gf2Field`, and `MathPrimeFieldFn`). *)

structure MathAlg :> MATH_ALG =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, zeroI) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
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

  structure IntRing : EUCLIDEAN_DOMAIN where type t = IntInf.int =
  struct
    type t = IntInf.int

    fun equal (a : t, b : t) : bool = (a = b)
    val compare : t * t -> order = IntInf.compare
    val toString : t -> string = intInfToAscii

    val zero : t = zeroI
    val one : t = oneI
    fun isZero (a : t) : bool = (a = zeroI)
    fun isOne (a : t) : bool = (a = oneI)

    val add : t * t -> t = IntInf.+
    val mul : t * t -> t = IntInf.*

    fun pow (a : t, n : IntInf.int) : t =
      if IntInf.< (n, zeroI) then
        MathError.raiseError (MathError.Domain, "IntRing.pow", "negative exponent in Z")
      else
        let
          fun go (b, e, acc) =
            if e = zeroI then acc
            else
              let
                val acc' = if IntInf.andb (e, oneI) <> zeroI then IntInf.* (acc, b) else acc
              in
                go (IntInf.* (b, b), IntInf.~>> (e, 0w1), acc')
              end
        in
          go (a, n, oneI)
        end

    val neg : t -> t = IntInf.~
    val sub : t * t -> t = IntInf.-
    fun fromInt (n : IntInf.int) : t = n
    val characteristic : IntInf.int = zeroI

    fun invOpt (a : t) : t option =
      if a = oneI then SOME oneI
      else if a = IntInf.fromInt (~1) then SOME a
      else NONE

    fun exactDiv (a : t, b : t) : t option =
      if b = zeroI then NONE
      else
        let
          val (q, r) = IntInf.quotRem (a, b)
        in
          if r = zeroI then SOME q else NONE
        end

    fun unitNormal (a : t) : {unitPart : t, canonical : t} =
      if a = zeroI then {unitPart = oneI, canonical = zeroI}
      else if IntInf.< (a, zeroI) then {unitPart = IntInf.fromInt (~1), canonical = IntInf.~ a}
      else {unitPart = oneI, canonical = a}

    fun divRem (a : t, b : t) : t * t =
      if b = zeroI then
        MathError.raiseError (MathError.DivByZero, "IntRing.divRem", "division by zero")
      else if IntInf.> (b, zeroI) then
        IntInf.divMod (a, b)
      else
        let
          val (q0, r0) = IntInf.divMod (a, IntInf.~ b)
        in
          (IntInf.~ q0, r0)
        end

    val gcd : t * t -> t = gcdInf
    val gcdExt : t * t -> {g : t, u : t, v : t} = extGcdInf

    fun lcm (a : t, b : t) : t =
      if a = zeroI orelse b = zeroI then zeroI
      else IntInf.abs (IntInf.* (IntInf.quot (a, gcdInf (a, b)), b))
  end

  structure RatField : ORDERED_FIELD where type t = Rational.t =
  struct
    type t = Rational.t

    fun equal (a : t, b : t) : bool = (a = b)
    val compare : t * t -> order = Rational.compare
    val toString : t -> string = Rational.toString

    val zero : t = Rational.zero
    val one : t = Rational.one
    val isZero : t -> bool = Rational.isZero
    fun isOne (a : t) : bool = (a = Rational.one)

    val add : t * t -> t = Rational.+
    val mul : t * t -> t = Rational.*

    fun pow (a : t, n : IntInf.int) : t =
      if IntInf.< (n, zeroI) then
        MathError.raiseError (MathError.Domain, "RatField.pow", "negative exponent in SEMI_RING.pow")
      else
        let
          fun go (b, e, acc) =
            if e = zeroI then acc
            else
              let
                val acc' = if IntInf.andb (e, oneI) <> zeroI then Rational.* (acc, b) else acc
              in
                go (Rational.* (b, b), IntInf.~>> (e, 0w1), acc')
              end
        in
          go (a, n, Rational.one)
        end

    val neg : t -> t = Rational.~
    val sub : t * t -> t = Rational.-
    val fromInt : IntInf.int -> t = Rational.fromIntInf
    val characteristic : IntInf.int = zeroI

    fun invOpt (a : t) : t option =
      if Rational.isZero a then NONE else SOME (Rational.inv a)

    fun exactDiv (a : t, b : t) : t option =
      if Rational.isZero b then NONE else SOME (Rational./ (a, b))

    fun unitNormal (a : t) : {unitPart : t, canonical : t} =
      if Rational.isZero a then {unitPart = Rational.one, canonical = Rational.zero}
      else {unitPart = a, canonical = Rational.one}

    fun inv (a : t) : t =
      Rational.inv a
      handle Rational.DivByZero =>
        MathError.raiseError (MathError.DivByZero, "RatField.inv", "division by zero")

    fun divF (a : t, b : t) : t =
      Rational./ (a, b)
      handle Rational.DivByZero =>
        MathError.raiseError (MathError.DivByZero, "RatField.divF", "division by zero")

    fun divRem (a : t, b : t) : t * t =
      if Rational.isZero b then
        MathError.raiseError (MathError.DivByZero, "RatField.divRem", "division by zero")
      else (Rational./ (a, b), Rational.zero)

    fun gcd (a : t, b : t) : t =
      if Rational.isZero a andalso Rational.isZero b then Rational.zero
      else Rational.one

    fun gcdExt (a : t, b : t) : {g : t, u : t, v : t} =
      if not (Rational.isZero a) then
        {g = Rational.one, u = Rational.inv a, v = Rational.zero}
      else if not (Rational.isZero b) then
        {g = Rational.one, u = Rational.zero, v = Rational.inv b}
      else
        {g = Rational.zero, u = Rational.zero, v = Rational.zero}

    fun lcm (a : t, b : t) : t =
      if Rational.isZero a orelse Rational.isZero b then Rational.zero
      else Rational.one

    fun fromRational (r : Rational.t) : t = r
    val sign : t -> int = Rational.sign
    val abs : t -> t = Rational.abs
  end

  structure Gf2Field : FINITE_FIELD where type t = bool =
  struct
    type t = bool

    fun equal (a : t, b : t) : bool = (a = b)
    fun compare (false, false) = EQUAL
      | compare (false, true) = LESS
      | compare (true, false) = GREATER
      | compare (true, true) = EQUAL
    fun toString false = "0"
      | toString true = "1"

    val zero : t = false
    val one : t = true
    fun isZero (a : t) : bool = not a
    fun isOne (a : t) : bool = a

    fun add (a : t, b : t) : t = (a <> b)
    fun mul (a : t, b : t) : t = (a andalso b)

    fun pow (a : t, n : IntInf.int) : t =
      if IntInf.< (n, zeroI) then
        MathError.raiseError (MathError.Domain, "Gf2Field.pow", "negative exponent")
      else if n = zeroI then true
      else a

    fun neg (a : t) : t = a
    fun sub (a : t, b : t) : t = (a <> b)
    fun fromInt (n : IntInf.int) : t = IntInf.rem (n, twoI) <> zeroI
    val characteristic : IntInf.int = twoI

    fun invOpt false = NONE
      | invOpt true = SOME true

    fun exactDiv (_, false) = NONE
      | exactDiv (a, true) = SOME a

    fun unitNormal false = {unitPart = true, canonical = false}
      | unitNormal true = {unitPart = true, canonical = true}

    fun divRem (_, false) =
          MathError.raiseError (MathError.DivByZero, "Gf2Field.divRem", "division by zero")
      | divRem (a, true) = (a, false)

    fun gcd (false, false) = false
      | gcd _ = true

    fun gcdExt (true, _) = {g = true, u = true, v = false}
      | gcdExt (false, true) = {g = true, u = false, v = true}
      | gcdExt (false, false) = {g = false, u = false, v = false}

    fun lcm (false, _) = false
      | lcm (_, false) = false
      | lcm (true, true) = true

    fun inv true = true
      | inv false =
          MathError.raiseError (MathError.DivByZero, "Gf2Field.inv", "division by zero")

    fun divF (a, true) = a
      | divF (_, false) =
          MathError.raiseError (MathError.DivByZero, "Gf2Field.divF", "division by zero")

    fun fromRational (r : Rational.t) : t =
      if IntInf.rem (Rational.den r, twoI) = zeroI then
        MathError.raiseError (MathError.DivByZero, "Gf2Field.fromRational", "denominator divisible by 2")
      else
        IntInf.rem (Rational.num r, twoI) <> zeroI

    val prime : IntInf.int = twoI
    val degree : int = 1
    val order : IntInf.int = twoI
    val primRoot : t = true
    fun frobenius (a : t, _ : int) : t = a
  end
end

(* MathPrimeFieldFn: static finite prime field F_p = Z/pZ.

   Implements: FINITE_FIELD where type t = IntInf.int *)
functor MathPrimeFieldFn (val modulus : IntInf.int) :> FINITE_FIELD where type t = IntInf.int =
struct
  local
    val zeroI : IntInf.int = IntInf.fromInt 0
    val oneI : IntInf.int = IntInf.fromInt 1
    val twoI : IntInf.int = IntInf.fromInt 2
    val fourI : IntInf.int = IntInf.fromInt 4
    val fiveI : IntInf.int = IntInf.fromInt 5
    val pow2_64 : IntInf.int = IntInf.<< (oneI, 0w64)

    fun modPow (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
      let
        fun go (b, e, acc) =
          if e = zeroI then acc
          else
            let
              val acc' =
                if IntInf.andb (e, oneI) <> zeroI then
                  IntInf.mod (IntInf.* (acc, b), m)
                else acc
              val b' = IntInf.mod (IntInf.* (b, b), m)
            in
              go (b', IntInf.~>> (e, 0w1), acc')
            end
      in
        go (IntInf.mod (base, m), exp, oneI)
      end

    fun factorTwos (d : IntInf.int, s : int) : IntInf.int * int =
      if IntInf.andb (d, oneI) = zeroI then
        factorTwos (IntInf.~>> (d, 0w1), s + 1)
      else
        (d, s)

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
            if x0 = oneI orelse x0 = nm1 then true
            else sqLoop (x0, 1)
          end
      end

    val smallPrimes : IntInf.int list =
      List.map IntInf.fromInt
        [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41,
         43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89, 97]

    val det64Witnesses : IntInf.int list =
      [IntInf.fromInt 2,
       IntInf.fromInt 325,
       IntInf.fromInt 9375,
       IntInf.fromInt 28178,
       IntInf.fromInt 450775,
       IntInf.fromInt 9780504,
       IntInf.fromInt 1795265022]

    fun isPerfectSquareInf (n : IntInf.int) : bool =
      if IntInf.< (n, zeroI) then false
      else if n = zeroI orelse n = oneI then true
      else
        let
          fun bitLen (x, acc) =
            if x = zeroI then acc
            else bitLen (IntInf.~>> (x, 0w1), acc + 1)
          val bits = bitLen (n, 0)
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
      if isPerfectSquareInf n then false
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

    fun isPrimeInf (n : IntInf.int) : bool =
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

    fun pollardRho (n : IntInf.int) : IntInf.int =
      if IntInf.rem (n, twoI) = zeroI then twoI
      else
        let
          fun tryC c =
            let
              fun f x = IntInf.mod (IntInf.+ (IntInf.* (x, x), c), n)
              fun loop (x, y, q, r) =
                let
                  fun stepInner (k, xx, yy, qq, xxPrev, yyPrev) =
                    if k >= r then (xx, yy, qq, xxPrev, yyPrev, oneI)
                    else
                      let
                        val xx' = f xx
                        val diff = IntInf.abs (IntInf.- (yy, xx'))
                        val qq' = IntInf.mod (IntInf.* (qq, diff), n)
                      in
                        if (k + 1) mod 64 = 0 orelse k + 1 = r then
                          let
                            val g = MathAlg.IntRing.gcd (qq', n)
                          in
                            if IntInf.> (g, oneI) then (xx', yy, qq', xxPrev, yyPrev, g)
                            else stepInner (k + 1, xx', yy, qq', xx', yy)
                          end
                        else
                          stepInner (k + 1, xx', yy, qq', xxPrev, yyPrev)
                      end
                  val (_, _, _, xBack, yBack, g) = stepInner (0, x, y, q, x, y)
                in
                  if g = n then
                    let
                      fun backtrack (xx, yy) =
                        let
                          val xx' = f xx
                          val gg = MathAlg.IntRing.gcd (IntInf.abs (IntInf.- (yy, xx')), n)
                        in
                          if gg = oneI then backtrack (xx', yy)
                          else gg
                        end
                      val g2 = backtrack (xBack, yBack)
                    in
                      if g2 = n then tryC (IntInf.+ (c, oneI)) else g2
                    end
                  else if IntInf.> (g, oneI) then g
                  else
                    let
                      fun advance (0, yy) = yy
                        | advance (k, yy) = advance (k - 1, f yy)
                      val yNext = advance (r, y)
                    in
                      loop (yNext, yNext, oneI, r * 2)
                    end
                end
            in
              loop (twoI, twoI, oneI, 1)
            end
        in
          tryC oneI
        end

    fun factorDistinctPrimes (n0 : IntInf.int) : IntInf.int list =
      let
        fun stripDiv (x, d) =
          if IntInf.rem (x, d) = zeroI then stripDiv (IntInf.quot (x, d), d) else x
        fun insertUnique (p, []) = [p]
          | insertUnique (p, q :: qs) =
              case IntInf.compare (p, q) of
                LESS => p :: q :: qs
              | EQUAL => q :: qs
              | GREATER => q :: insertUnique (p, qs)
        fun trialLoop (x, d, acc) =
          if IntInf.< (x, twoI) then (x, acc)
          else if IntInf.> (IntInf.* (d, d), x) then (oneI, insertUnique (x, acc))
          else if IntInf.> (d, IntInf.fromInt 1000) then (x, acc)
          else if IntInf.rem (x, d) = zeroI then
            trialLoop (stripDiv (IntInf.quot (x, d), d), IntInf.+ (d, twoI), insertUnique (d, acc))
          else
            trialLoop (x, IntInf.+ (d, twoI), acc)
        val (x1, acc1) =
          if IntInf.rem (n0, twoI) = zeroI then
            trialLoop (stripDiv (n0, twoI), IntInf.fromInt 3, [twoI])
          else
            trialLoop (n0, IntInf.fromInt 3, [])
        fun split (x, acc) =
          if IntInf.< (x, twoI) then acc
          else if isPrimeInf x then insertUnique (x, acc)
          else
            let
              val d = pollardRho x
              val acc' = split (d, acc)
            in
              split (IntInf.quot (x, d), acc')
            end
      in
        split (x1, acc1)
      end

    fun findPrimRootInf (p : IntInf.int) : IntInf.int =
      if p = twoI then oneI
      else
        let
          val pm1 = IntInf.- (p, oneI)
          val qs = factorDistinctPrimes pm1
          val exps = List.map (fn q => IntInf.quot (pm1, q)) qs
          fun search g =
            if List.all (fn e => modPow (g, e, p) <> oneI) exps then g
            else search (IntInf.+ (g, oneI))
        in
          search twoI
        end
  in
    val validModulus : bool = isPrimeInf modulus
    val invalidKind : MathError.kind =
      if IntInf.< (modulus, twoI) then MathError.Domain else MathError.NotPrime

    fun ensurePrime (oper : string) : unit =
      if validModulus then ()
      else
        MathError.raiseError
          (invalidKind, "MathPrimeFieldFn." ^ oper,
           "modulus " ^ MathAlg.IntRing.toString modulus ^ " is not a prime >= 2")

    type t = IntInf.int

    val zero : t = zeroI
    val one : t = oneI
    val characteristic : IntInf.int = modulus
    val prime : IntInf.int = modulus
    val degree : int = 1
    val order : IntInf.int = modulus
    val primRoot : t = if validModulus then findPrimRootInf modulus else zeroI

    fun equal (a : t, b : t) : bool = (ensurePrime "equal"; a = b)
    fun compare (a : t, b : t) : order = (ensurePrime "compare"; IntInf.compare (a, b))
    fun toString (a : t) : string = (ensurePrime "toString"; MathAlg.IntRing.toString a)

    fun isZero (a : t) : bool = (ensurePrime "isZero"; a = zeroI)
    fun isOne (a : t) : bool = (ensurePrime "isOne"; a = oneI)

    fun fromInt (n : IntInf.int) : t =
      (ensurePrime "fromInt"; IntInf.mod (n, modulus))

    fun add (a : t, b : t) : t =
      let
        val () = ensurePrime "add"
        val s = IntInf.+ (a, b)
      in
        if IntInf.>= (s, modulus) then IntInf.- (s, modulus) else s
      end

    fun sub (a : t, b : t) : t =
      let
        val () = ensurePrime "sub"
        val d = IntInf.- (a, b)
      in
        if IntInf.< (d, zeroI) then IntInf.+ (d, modulus) else d
      end

    fun neg (a : t) : t =
      (ensurePrime "neg"; if a = zeroI then zeroI else IntInf.- (modulus, a))

    fun mul (a : t, b : t) : t =
      (ensurePrime "mul"; IntInf.mod (IntInf.* (a, b), modulus))

    fun pow (a : t, n : IntInf.int) : t =
      let
        val () = ensurePrime "pow"
      in
        if IntInf.< (n, zeroI) then
          MathError.raiseError (MathError.Domain, "MathPrimeFieldFn.pow", "negative exponent")
        else
          modPow (a, n, modulus)
      end

    fun invRaw (oper : string, a : t) : t =
      if a = zeroI then
        MathError.raiseError (MathError.DivByZero, "MathPrimeFieldFn." ^ oper, "division by zero")
      else
        let
          val {g, v, ...} = MathAlg.IntRing.gcdExt (modulus, a)
        in
          if g <> oneI then
            MathError.raiseError (MathError.DivByZero, "MathPrimeFieldFn." ^ oper, "element is not invertible")
          else
            IntInf.mod (v, modulus)
        end

    fun inv (a : t) : t = (ensurePrime "inv"; invRaw ("inv", a))

    fun invOpt (a : t) : t option =
      (ensurePrime "invOpt"; if a = zeroI then NONE else SOME (invRaw ("invOpt", a)))

    fun divF (a : t, b : t) : t =
      (ensurePrime "divF"; mul (a, invRaw ("divF", b)))

    fun exactDiv (a : t, b : t) : t option =
      (ensurePrime "exactDiv"; if b = zeroI then NONE else SOME (mul (a, invRaw ("exactDiv", b))))

    fun unitNormal (a : t) : {unitPart : t, canonical : t} =
      (ensurePrime "unitNormal";
       if a = zeroI then {unitPart = oneI, canonical = zeroI}
       else {unitPart = a, canonical = oneI})

    fun divRem (a : t, b : t) : t * t =
      (ensurePrime "divRem"; (mul (a, invRaw ("divRem", b)), zeroI))

    fun gcd (a : t, b : t) : t =
      (ensurePrime "gcd"; if a = zeroI andalso b = zeroI then zeroI else oneI)

    fun gcdExt (a : t, b : t) : {g : t, u : t, v : t} =
      (ensurePrime "gcdExt";
       if a <> zeroI then {g = oneI, u = invRaw ("gcdExt", a), v = zeroI}
       else if b <> zeroI then {g = oneI, u = zeroI, v = invRaw ("gcdExt", b)}
       else {g = zeroI, u = zeroI, v = zeroI})

    fun lcm (a : t, b : t) : t =
      (ensurePrime "lcm"; if a = zeroI orelse b = zeroI then zeroI else oneI)

    fun fromRational (r : Rational.t) : t =
      let
        val () = ensurePrime "fromRational"
        val d = IntInf.mod (Rational.den r, modulus)
      in
        if d = zeroI then
          MathError.raiseError (MathError.DivByZero, "MathPrimeFieldFn.fromRational", "denominator vanishes modulo p")
        else
          IntInf.mod (IntInf.* (Rational.num r, invRaw ("fromRational", d)), modulus)
      end

    fun frobenius (a : t, _ : int) : t =
      (ensurePrime "frobenius"; IntInf.mod (a, modulus))
  end
end
