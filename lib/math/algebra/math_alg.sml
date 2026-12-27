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

  val gcdInf : IntInf.int * IntInf.int -> IntInf.int = MathAlgNtInternal.gcdInf
  val extGcdInf : IntInf.int * IntInf.int -> {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    MathAlgNtInternal.extGcdInf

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
      else if n = zeroI orelse a = oneI then oneI
      else if a = zeroI then zeroI
      else if a = IntInf.fromInt (~1) then
        if IntInf.andb (n, oneI) = zeroI then oneI else a
      else
        let
          fun go (b, e, acc) =
            let
              val acc' = if IntInf.andb (e, oneI) <> zeroI then IntInf.* (acc, b) else acc
              val e' = IntInf.~>> (e, 0w1)
            in
              if e' = zeroI then acc'
              else go (IntInf.* (b, b), e', acc')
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
      else if n = zeroI orelse a = Rational.one then Rational.one
      else if Rational.isZero a then Rational.zero
      else if a = Rational.~ Rational.one then
        if IntInf.andb (n, oneI) = zeroI then Rational.one else a
      else
        let
          fun go (b, e, acc) =
            let
              val acc' = if IntInf.andb (e, oneI) <> zeroI then Rational.* (acc, b) else acc
              val e' = IntInf.~>> (e, 0w1)
            in
              if e' = zeroI then acc'
              else go (Rational.* (b, b), e', acc')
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

    fun findPrimRootInf (p : IntInf.int) : IntInf.int =
      if p = twoI then oneI
      else
        let
          val pm1 = IntInf.- (p, oneI)
          val qs = MathAlgNtInternal.distinctPrimes pm1
          val exps = List.map (fn q => IntInf.quot (pm1, q)) qs
          fun search g =
            if List.all (fn e => MathAlgNtInternal.modPow (g, e, p) <> oneI) exps then g
            else search (IntInf.+ (g, oneI))
        in
          search twoI
        end
  in
    val validModulus : bool = MathAlgNtInternal.isPrime modulus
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

    fun norm (a : t) : t =
      if IntInf.>= (a, zeroI) andalso IntInf.< (a, modulus) then a
      else IntInf.mod (a, modulus)

    fun equal (a : t, b : t) : bool = (ensurePrime "equal"; norm a = norm b)
    fun compare (a : t, b : t) : order = (ensurePrime "compare"; IntInf.compare (norm a, norm b))
    fun toString (a : t) : string = (ensurePrime "toString"; MathAlg.IntRing.toString (norm a))

    fun isZero (a : t) : bool = (ensurePrime "isZero"; norm a = zeroI)
    fun isOne (a : t) : bool = (ensurePrime "isOne"; norm a = oneI)

    fun fromInt (n : IntInf.int) : t =
      (ensurePrime "fromInt"; IntInf.mod (n, modulus))

    fun add (a : t, b : t) : t =
      let
        val () = ensurePrime "add"
        val s = IntInf.+ (norm a, norm b)
      in
        if IntInf.>= (s, modulus) then IntInf.- (s, modulus) else s
      end

    fun sub (a : t, b : t) : t =
      let
        val () = ensurePrime "sub"
        val d = IntInf.- (norm a, norm b)
      in
        if IntInf.< (d, zeroI) then IntInf.+ (d, modulus) else d
      end

    fun neg (a : t) : t =
      let
        val () = ensurePrime "neg"
        val a0 = norm a
      in
        if a0 = zeroI then zeroI else IntInf.- (modulus, a0)
      end

    fun mul (a : t, b : t) : t =
      (ensurePrime "mul"; IntInf.mod (IntInf.* (norm a, norm b), modulus))

    fun pow (a : t, n : IntInf.int) : t =
      let
        val () = ensurePrime "pow"
      in
        if IntInf.< (n, zeroI) then
          MathError.raiseError (MathError.Domain, "MathPrimeFieldFn.pow", "negative exponent")
        else
          MathAlgNtInternal.modPow (a, n, modulus)
      end

    fun invRaw (oper : string, a : t) : t =
      let
        val a0 = norm a
      in
        if a0 = zeroI then
          MathError.raiseError (MathError.DivByZero, "MathPrimeFieldFn." ^ oper, "division by zero")
        else
          let
            val {g, v, ...} = MathAlg.IntRing.gcdExt (modulus, a0)
          in
            if g <> oneI then
              MathError.raiseError (MathError.DivByZero, "MathPrimeFieldFn." ^ oper, "element is not invertible")
            else
              IntInf.mod (v, modulus)
          end
      end

    fun inv (a : t) : t = (ensurePrime "inv"; invRaw ("inv", a))

    fun invOpt (a : t) : t option =
      let
        val () = ensurePrime "invOpt"
        val a0 = norm a
      in
        if a0 = zeroI then NONE else SOME (invRaw ("invOpt", a0))
      end

    fun divF (a : t, b : t) : t =
      (ensurePrime "divF"; mul (a, invRaw ("divF", b)))

    fun exactDiv (a : t, b : t) : t option =
      let
        val () = ensurePrime "exactDiv"
        val b0 = norm b
      in
        if b0 = zeroI then NONE else SOME (mul (a, invRaw ("exactDiv", b0)))
      end

    fun unitNormal (a : t) : {unitPart : t, canonical : t} =
      let
        val () = ensurePrime "unitNormal"
        val a0 = norm a
      in
        if a0 = zeroI then {unitPart = oneI, canonical = zeroI}
        else {unitPart = a0, canonical = oneI}
      end

    fun divRem (a : t, b : t) : t * t =
      (ensurePrime "divRem"; (mul (a, invRaw ("divRem", b)), zeroI))

    fun gcd (a : t, b : t) : t =
      (ensurePrime "gcd"; if norm a = zeroI andalso norm b = zeroI then zeroI else oneI)

    fun gcdExt (a : t, b : t) : {g : t, u : t, v : t} =
      let
        val () = ensurePrime "gcdExt"
        val a0 = norm a
        val b0 = norm b
      in
        if a0 <> zeroI then {g = oneI, u = invRaw ("gcdExt", a0), v = zeroI}
        else if b0 <> zeroI then {g = oneI, u = zeroI, v = invRaw ("gcdExt", b0)}
        else {g = zeroI, u = zeroI, v = zeroI}
      end

    fun lcm (a : t, b : t) : t =
      (ensurePrime "lcm"; if norm a = zeroI orelse norm b = zeroI then zeroI else oneI)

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
      (ensurePrime "frobenius"; norm a)
  end
end
