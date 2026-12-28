(* Canonical arbitrary-precision dyadic floating-point numbers with explicit bit
   precision and all five IEEE-754 rounding modes (docs/plans/lib/realinf.md,
   Section 2). *)

structure BigFloat :> BIG_FLOAT =
struct
  datatype rounding =
      ToNearestEven
    | ToPosInf
    | ToNegInf
    | ToZero
    | AwayFromZero

  datatype class =
      ClassZero
    | ClassFinite
    | ClassPosInf
    | ClassNegInf
    | ClassNan

  datatype t =
      Zero
    | PosInf
    | NegInf
    | Nan
    | Fin of {man : IntInf.int, exp : IntInf.int}

  val maxPrecBits : int = 1048576
  val maxExpBits : IntInf.int = IntInf.fromInt 1000000000

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z10 : IntInf.int = IntInf.fromInt 10

  val zero : t = Zero
  val one : t = Fin {man = z1, exp = z0}
  val negOne : t = Fin {man = IntInf.~ z1, exp = z0}
  val posInf : t = PosInf
  val negInf : t = NegInf
  val nan : t = Nan

  val log10Two128 : IntInf.int =
    case IntInf.fromString "102435199438739363750012109250103232701" of
      SOME v => v
    | NONE => raise Fail "BigFloat: bad constant"

  fun checkPrec (prec : int) : unit =
    if Int.< (prec, 1) then
      MathError.raiseError (MathError.Precision, "BigFloat", "precision must be >= 1: " ^ Int.toString prec)
    else if Int.> (prec, maxPrecBits) then
      MathError.raiseError (MathError.Budget, "BigFloat", "precision exceeds maxPrecBits: " ^ Int.toString prec)
    else ()

  (* Strip trailing binary zeros from nonzero m and accumulate into exp. *)
  fun mkFin (m : IntInf.int, e : IntInf.int) : t =
    if IntInf.compare (m, z0) = EQUAL then Zero
    else if IntInf.compare (IntInf.andb (m, z1), z0) <> EQUAL then
      Fin {man = m, exp = e}
    else
      let
        val tz = IntInf.log2 (IntInf.andb (m, IntInf.~ m))
        val m' = IntInf.~>> (m, Word.fromInt tz)
        val e' = IntInf.+ (e, IntInf.fromInt tz)
      in
        Fin {man = m', exp = e'}
      end

  fun fromInt (n : int) : t = mkFin (IntInf.fromInt n, z0)

  fun fromIntInf (n : IntInf.int) : t = mkFin (n, z0)

  fun fromManExp (man : IntInf.int, exp : IntInf.int) : t = mkFin (man, exp)

  fun from2Exp (e : IntInf.int) : t = Fin {man = z1, exp = e}

  fun fromRealExact (x : real) : t =
    if Real.isNan x then Nan
    else if not (Real.isFinite x) then
      if Real.< (x, 0.0) then NegInf else PosInf
    else if Real.== (x, 0.0) then Zero
    else
      let
        val isNeg = Real.< (x, 0.0)
        val ax = Real.abs x
        val {man, exp} = Real.toManExp ax
        val scaled = Real.fromManExp {man = man, exp = 53}
        val m0 = Real.toLargeInt IEEEReal.TO_ZERO scaled
        val signedM = if isNeg then IntInf.~ m0 else m0
      in
        mkFin (signedM, IntInf.fromInt (Int.- (exp, 53)))
      end

  fun classOf Zero = ClassZero
    | classOf (Fin _) = ClassFinite
    | classOf PosInf = ClassPosInf
    | classOf NegInf = ClassNegInf
    | classOf Nan = ClassNan

  fun isZero Zero = true
    | isZero _ = false

  fun isFinite Zero = true
    | isFinite (Fin _) = true
    | isFinite _ = false

  fun isInf PosInf = true
    | isInf NegInf = true
    | isInf _ = false

  fun isNan Nan = true
    | isNan _ = false

  fun sign Zero = 0
    | sign PosInf = 1
    | sign NegInf = ~1
    | sign Nan = MathError.raiseError (MathError.Domain, "BigFloat.sign", "NaN has no sign")
    | sign (Fin {man, ...}) = IntInf.sign man

  fun toManExp (Fin {man, exp}) = SOME {man = man, exp = exp}
    | toManExp _ = NONE

  fun bitLength (Fin {man, ...}) = Int.+ (IntInf.log2 (IntInf.abs man), 1)
    | bitLength _ = 0

  fun magUpper Zero = Mag.zero
    | magUpper PosInf = Mag.posInf
    | magUpper NegInf = Mag.posInf
    | magUpper Nan = Mag.posInf
    | magUpper (Fin {man, exp}) = Mag.mul2Exp (Mag.fromIntInf man, exp)

  fun magLower Zero = Mag.zero
    | magLower PosInf = Mag.posInf
    | magLower NegInf = Mag.posInf
    | magLower Nan = Mag.zero
    | magLower (Fin {man, exp}) = Mag.mul2Exp (Mag.fromIntInfLower man, exp)

  fun equal (Nan, _) = false
    | equal (_, Nan) = false
    | equal (Zero, Zero) = true
    | equal (PosInf, PosInf) = true
    | equal (NegInf, NegInf) = true
    | equal (Fin {man = m1, exp = e1}, Fin {man = m2, exp = e2}) =
        IntInf.compare (e1, e2) = EQUAL andalso IntInf.compare (m1, m2) = EQUAL
    | equal _ = false

  fun same (Nan, Nan) = true
    | same (x, y) = equal (x, y)

  fun compare (Nan, _) = MathError.raiseError (MathError.Domain, "BigFloat.compare", "cannot compare NaN")
    | compare (_, Nan) = MathError.raiseError (MathError.Domain, "BigFloat.compare", "cannot compare NaN")
    | compare (PosInf, PosInf) = EQUAL
    | compare (PosInf, _) = GREATER
    | compare (_, PosInf) = LESS
    | compare (NegInf, NegInf) = EQUAL
    | compare (NegInf, _) = LESS
    | compare (_, NegInf) = GREATER
    | compare (Zero, Zero) = EQUAL
    | compare (Zero, Fin {man, ...}) = if IntInf.sign man > 0 then LESS else GREATER
    | compare (Fin {man, ...}, Zero) = if IntInf.sign man > 0 then GREATER else LESS
    | compare (Fin {man = m1, exp = e1}, Fin {man = m2, exp = e2}) =
        let
          val s1 = IntInf.sign m1
          val s2 = IntInf.sign m2
        in
          if s1 <> s2 then Int.compare (s1, s2)
          else
            let
              val top1 = IntInf.+ (e1, IntInf.fromInt (IntInf.log2 (IntInf.abs m1)))
              val top2 = IntInf.+ (e2, IntInf.fromInt (IntInf.log2 (IntInf.abs m2)))
            in
              case IntInf.compare (top1, top2) of
                EQUAL =>
                  (case IntInf.compare (e1, e2) of
                     EQUAL => IntInf.compare (m1, m2)
                   | GREATER =>
                       let val d = Word.fromInt (IntInf.toInt (IntInf.- (e1, e2)))
                       in IntInf.compare (IntInf.<< (m1, d), m2) end
                   | LESS =>
                       let val d = Word.fromInt (IntInf.toInt (IntInf.- (e2, e1)))
                       in IntInf.compare (m1, IntInf.<< (m2, d)) end)
              | ord => if s1 > 0 then ord else (case ord of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
            end
        end

  fun lt (Nan, _) = false
    | lt (_, Nan) = false
    | lt (x, y) = compare (x, y) = LESS

  fun le (Nan, _) = false
    | le (_, Nan) = false
    | le (x, y) = compare (x, y) <> GREATER

  fun gt (Nan, _) = false
    | gt (_, Nan) = false
    | gt (x, y) = compare (x, y) = GREATER

  fun ge (Nan, _) = false
    | ge (_, Nan) = false
    | ge (x, y) = compare (x, y) <> LESS

  fun min (x, y) =
    if isNan x orelse isNan y then Nan
    else if le (x, y) then x else y

  fun max (x, y) =
    if isNan x orelse isNan y then Nan
    else if ge (x, y) then x else y

  fun neg Zero = Zero
    | neg PosInf = NegInf
    | neg NegInf = PosInf
    | neg Nan = Nan
    | neg (Fin {man, exp}) = Fin {man = IntInf.~ man, exp = exp}

  fun abs Zero = Zero
    | abs PosInf = PosInf
    | abs NegInf = PosInf
    | abs Nan = Nan
    | abs (Fin {man, exp}) = Fin {man = IntInf.abs man, exp = exp}

  fun mul2Exp (Zero, _) = Zero
    | mul2Exp (PosInf, _) = PosInf
    | mul2Exp (NegInf, _) = NegInf
    | mul2Exp (Nan, _) = Nan
    | mul2Exp (Fin {man, exp}, e) = Fin {man = man, exp = IntInf.+ (exp, e)}

  (* Single-rounding helper: rounds (absMan + theta) * 2^exp to prec bits,
     where theta = 0 if not stickyBit else 0 < theta < 1. *)
  fun roundSticky (prec : int, mode : rounding, isNeg : bool,
                   absMan : IntInf.int, exp : IntInf.int, stickyBit : bool) : t =
    let
      val b = Int.+ (IntInf.log2 absMan, 1)
    in
      if Int.<= (b, prec) andalso not stickyBit then
        mkFin (if isNeg then IntInf.~ absMan else absMan, exp)
      else if Int.<= (b, prec) then
        raise Fail "BigFloat.roundSticky: insufficient bits for sticky bit"
      else
        let
          val s = Int.- (b, prec)
          val sw = Word.fromInt s
          val q = IntInf.~>> (absMan, sw)
          val rem = IntInf.- (absMan, IntInf.<< (q, sw))
          val hasRem = stickyBit orelse IntInf.compare (rem, z0) <> EQUAL
          val roundUp =
            case mode of
              ToZero => false
            | AwayFromZero => hasRem
            | ToPosInf => (not isNeg) andalso hasRem
            | ToNegInf => isNeg andalso hasRem
            | ToNearestEven =>
                let
                  val half = IntInf.<< (z1, Word.fromInt (Int.- (s, 1)))
                in
                  case IntInf.compare (rem, half) of
                    LESS => false
                  | GREATER => true
                  | EQUAL =>
                      if stickyBit then true
                      else IntInf.compare (IntInf.andb (q, z1), z0) <> EQUAL
                end
          val q' = if roundUp then IntInf.+ (q, z1) else q
          val signedQ = if isNeg then IntInf.~ q' else q'
          val exp' = IntInf.+ (exp, IntInf.fromInt s)
        in
          mkFin (signedQ, exp')
        end
    end

  fun round (prec : int, mode : rounding, x : t) : t =
    let
      val () = checkPrec prec
    in
      case x of
        Zero => Zero
      | PosInf => PosInf
      | NegInf => NegInf
      | Nan => Nan
      | Fin {man, exp} =>
          roundSticky (prec, mode, IntInf.sign man < 0, IntInf.abs man, exp, false)
    end

  fun addFinite (prec : int, mode : rounding,
                 m1 : IntInf.int, e1 : IntInf.int,
                 m2 : IntInf.int, e2 : IntInf.int) : t =
    let
      val b1 = Int.+ (IntInf.log2 (IntInf.abs m1), 1)
      val b2 = Int.+ (IntInf.log2 (IntInf.abs m2), 1)
      val top1 = IntInf.+ (e1, IntInf.fromInt (Int.- (b1, 1)))
      val top2 = IntInf.+ (e2, IntInf.fromInt (Int.- (b2, 1)))
    in
      if IntInf.compare (top1, top2) = LESS then
        addFinite (prec, mode, m2, e2, m1, e1)
      else
        let
          val gap = IntInf.- (top1, top2)
        in
          if IntInf.compare (gap, IntInf.fromInt 2) <> GREATER then
            (* Close magnitudes: |e1 - e2| <= max(b1, b2) + 2, exact addition. *)
            let
              val eMin = IntInf.min (e1, e2)
              val s1 = IntInf.toInt (IntInf.- (e1, eMin))
              val s2 = IntInf.toInt (IntInf.- (e2, eMin))
              val sum = IntInf.+ (IntInf.<< (m1, Word.fromInt s1), IntInf.<< (m2, Word.fromInt s2))
            in
              if IntInf.compare (sum, z0) = EQUAL then Zero
              else roundSticky (prec, mode, IntInf.sign sum < 0, IntInf.abs sum, eMin, false)
            end
          else
            (* gap >= 3: no catastrophic cancellation; keep x exact at cut and collapse y below cut. *)
            let
              val cut = IntInf.min (e1, IntInf.- (top1, IntInf.fromInt (Int.+ (prec, 4))))
              val s1 = IntInf.toInt (IntInf.- (e1, cut))
              val hi1 = IntInf.<< (m1, Word.fromInt s1)
            in
              if IntInf.compare (e2, cut) <> LESS then
                let
                  val s2 = IntInf.toInt (IntInf.- (e2, cut))
                  val sum = IntInf.+ (hi1, IntInf.<< (m2, Word.fromInt s2))
                in
                  roundSticky (prec, mode, IntInf.sign sum < 0, IntInf.abs sum, cut, false)
                end
              else if IntInf.compare (top2, cut) = LESS then
                (* y is strictly below cut: 0 < |y| < 2^cut. *)
                let
                  val s2Neg = IntInf.sign m2 < 0
                in
                  if IntInf.sign hi1 > 0 then
                    if not s2Neg then
                      roundSticky (prec, mode, false, hi1, cut, true)
                    else
                      roundSticky (prec, mode, false, IntInf.- (hi1, z1), cut, true)
                  else
                    if s2Neg then
                      roundSticky (prec, mode, true, IntInf.abs hi1, cut, true)
                    else
                      roundSticky (prec, mode, true, IntInf.- (IntInf.abs hi1, z1), cut, true)
                end
              else
                (* y straddles cut: split y at cut with non-negative remainder 0 <= rem2 < 2^shift. *)
                let
                  val shift = IntInf.toInt (IntInf.- (cut, e2))
                  val sw = Word.fromInt shift
                  val q2 = IntInf.~>> (m2, sw)
                  val rem2 = IntInf.- (m2, IntInf.<< (q2, sw))
                  val hi = IntInf.+ (hi1, q2)
                  val hasRem = IntInf.compare (rem2, z0) <> EQUAL
                in
                  if not hasRem then
                    roundSticky (prec, mode, IntInf.sign hi < 0, IntInf.abs hi, cut, false)
                  else if IntInf.sign hi > 0 then
                    roundSticky (prec, mode, false, hi, cut, true)
                  else
                    roundSticky (prec, mode, true, IntInf.- (IntInf.abs hi, z1), cut, true)
                end
            end
        end
    end

  fun add (prec : int, mode : rounding, x : t, y : t) : t =
    let
      val () = checkPrec prec
    in
      case (x, y) of
        (Nan, _) => Nan
      | (_, Nan) => Nan
      | (PosInf, NegInf) => Nan
      | (NegInf, PosInf) => Nan
      | (PosInf, _) => PosInf
      | (_, PosInf) => PosInf
      | (NegInf, _) => NegInf
      | (_, NegInf) => NegInf
      | (Zero, _) => round (prec, mode, y)
      | (_, Zero) => round (prec, mode, x)
      | (Fin {man = m1, exp = e1}, Fin {man = m2, exp = e2}) =>
          addFinite (prec, mode, m1, e1, m2, e2)
    end

  fun sub (prec : int, mode : rounding, x : t, y : t) : t =
    add (prec, mode, x, neg y)

  fun mul (prec : int, mode : rounding, x : t, y : t) : t =
    let
      val () = checkPrec prec
    in
      case (x, y) of
        (Nan, _) => Nan
      | (_, Nan) => Nan
      | (Zero, PosInf) => Nan
      | (Zero, NegInf) => Nan
      | (PosInf, Zero) => Nan
      | (NegInf, Zero) => Nan
      | (PosInf, b) => if sign b > 0 then PosInf else NegInf
      | (NegInf, b) => if sign b > 0 then NegInf else PosInf
      | (a, PosInf) => if sign a > 0 then PosInf else NegInf
      | (a, NegInf) => if sign a > 0 then NegInf else PosInf
      | (Zero, _) => Zero
      | (_, Zero) => Zero
      | (Fin {man = m1, exp = e1}, Fin {man = m2, exp = e2}) =>
          let
            val p = IntInf.* (m1, m2)
            val e = IntInf.+ (e1, e2)
          in
            roundSticky (prec, mode, IntInf.sign p < 0, IntInf.abs p, e, false)
          end
    end

  fun divide (prec : int, mode : rounding, x : t, y : t) : t =
    let
      val () = checkPrec prec
    in
      case (x, y) of
        (Nan, _) => Nan
      | (_, Nan) => Nan
      | (PosInf, PosInf) => Nan
      | (PosInf, NegInf) => Nan
      | (NegInf, PosInf) => Nan
      | (NegInf, NegInf) => Nan
      | (Zero, Zero) => Nan
      | (PosInf, b) => if sign b >= 0 then PosInf else NegInf
      | (NegInf, b) => if sign b >= 0 then NegInf else PosInf
      | (a, Zero) => if sign a > 0 then PosInf else NegInf
      | (Zero, _) => Zero
      | (_, PosInf) => Zero
      | (_, NegInf) => Zero
      | (Fin {man = m1, exp = e1}, Fin {man = m2, exp = e2}) =>
          let
            val isNeg = IntInf.sign m1 <> IntInf.sign m2
            val u1 = IntInf.abs m1
            val u2 = IntInf.abs m2
            val b1 = Int.+ (IntInf.log2 u1, 1)
            val b2 = Int.+ (IntInf.log2 u2, 1)
            val shift = Int.max (0, Int.- (Int.+ (prec, 3), Int.- (b1, b2)))
            val num = if shift = 0 then u1 else IntInf.<< (u1, Word.fromInt shift)
            val (q, rem) = IntInf.quotRem (num, u2)
            val sticky = IntInf.compare (rem, z0) <> EQUAL
            val exp' = IntInf.- (IntInf.- (e1, e2), IntInf.fromInt shift)
          in
            roundSticky (prec, mode, isNeg, q, exp', sticky)
          end
    end

  fun inv (prec : int, mode : rounding, x : t) : t =
    divide (prec, mode, one, x)

  fun sqr (prec : int, mode : rounding, x : t) : t =
    mul (prec, mode, x, x)

  (* Precision-doubling Newton integer square root: floor(sqrt(n)) for n >= 0. *)
  fun isqrt (n : IntInf.int) : IntInf.int =
    if IntInf.compare (n, z0) <> GREATER then z0
    else
      let
        val bits = Int.+ (IntInf.log2 n, 1)
      in
        if Int.<= (bits, 52) then
          let
            val s = IntInf.fromInt (Real.floor (Math.sqrt (Real.fromLargeInt n)))
            fun adjDown u =
              if IntInf.compare (IntInf.* (u, u), n) = GREATER then adjDown (IntInf.- (u, z1)) else u
            fun adjUp u =
              let val u' = IntInf.+ (u, z1)
              in if IntInf.compare (IntInf.* (u', u'), n) <> GREATER then adjUp u' else u end
          in
            adjUp (adjDown s)
          end
        else
          let
            val halfBits = Int.quot (bits, 2)
            val s = Int.* (Int.quot (halfBits, 2), 2)
            val uHi = isqrt (IntInf.~>> (n, Word.fromInt s))
            val u0 = IntInf.<< (IntInf.+ (uHi, z1), Word.fromInt (Int.quot (s, 2)))
            fun adjDown u =
              if IntInf.compare (IntInf.* (u, u), n) = GREATER then adjDown (IntInf.- (u, z1)) else u
            fun adjUp u =
              let val u' = IntInf.+ (u, z1)
              in if IntInf.compare (IntInf.* (u', u'), n) <> GREATER then adjUp u' else u end
            fun newton u =
              let
                val u1 = IntInf.~>> (IntInf.+ (u, IntInf.quot (n, u)), 0w1)
              in
                if IntInf.compare (u1, u) <> LESS then adjUp (adjDown u)
                else newton u1
              end
          in
            newton u0
          end
      end

  fun sqrt (prec : int, mode : rounding, x : t) : t =
    let
      val () = checkPrec prec
    in
      case x of
        Zero => Zero
      | PosInf => PosInf
      | NegInf => Nan
      | Nan => Nan
      | Fin {man, exp} =>
          if IntInf.sign man < 0 then Nan
          else
            let
              val b = Int.+ (IntInf.log2 man, 1)
              val need = Int.max (0, Int.- (Int.+ (Int.* (2, prec), 4), b))
              val isEven =
                IntInf.compare (IntInf.andb (IntInf.- (exp, IntInf.fromInt need), z1), z0) = EQUAL
              val shift = if isEven then need else Int.+ (need, 1)
              val n = if shift = 0 then man else IntInf.<< (man, Word.fromInt shift)
              val exp' = IntInf.quot (IntInf.- (exp, IntInf.fromInt shift), z2)
              val u = isqrt n
              val sticky = IntInf.compare (IntInf.- (n, IntInf.* (u, u)), z0) <> EQUAL
            in
              roundSticky (prec, mode, false, u, exp', sticky)
            end
    end

  fun fma (prec : int, mode : rounding, a : t, b : t, c : t) : t =
    let
      val () = checkPrec prec
    in
      case (a, b, c) of
        (Nan, _, _) => Nan
      | (_, Nan, _) => Nan
      | (_, _, Nan) => Nan
      | (Zero, PosInf, _) => Nan
      | (Zero, NegInf, _) => Nan
      | (PosInf, Zero, _) => Nan
      | (NegInf, Zero, _) => Nan
      | _ =>
          if isInf a orelse isInf b then
            let
              val abPos = (sign a > 0) = (sign b > 0)
              val ab = if abPos then PosInf else NegInf
            in
              add (prec, mode, ab, c)
            end
          else if isZero a orelse isZero b then
            round (prec, mode, c)
          else if isInf c then
            c
          else
            case (a, b, c) of
              (Fin {man = ma, exp = ea}, Fin {man = mb, exp = eb}, Zero) =>
                let val p = IntInf.* (ma, mb)
                in roundSticky (prec, mode, IntInf.sign p < 0, IntInf.abs p, IntInf.+ (ea, eb), false) end
            | (Fin {man = ma, exp = ea}, Fin {man = mb, exp = eb}, Fin {man = mc, exp = ec}) =>
                addFinite (prec, mode, IntInf.* (ma, mb), IntInf.+ (ea, eb), mc, ec)
            | _ => Nan
    end

  fun fromRational (prec : int, mode : rounding, q : Rational.t) : t =
    let
      val () = checkPrec prec
      val n = Rational.num q
      val d = Rational.den q
    in
      if IntInf.compare (n, z0) = EQUAL then Zero
      else divide (prec, mode, fromIntInf n, fromIntInf d)
    end

  fun floor Zero = z0
    | floor (Fin {man, exp}) =
        if IntInf.compare (exp, z0) <> LESS then
          if IntInf.compare (exp, IntInf.fromInt maxPrecBits) = GREATER then
            MathError.raiseError (MathError.Budget, "BigFloat.floor", "exponent exceeds maxPrecBits")
          else IntInf.<< (man, Word.fromInt (IntInf.toInt exp))
        else
          let
            val b = Int.+ (IntInf.log2 (IntInf.abs man), 1)
            val top1 = IntInf.+ (IntInf.fromInt b, exp)
            val isNeg = IntInf.sign man < 0
          in
            if IntInf.compare (top1, z0) <> GREATER then
              if isNeg then IntInf.~ z1 else z0
            else if IntInf.compare (top1, IntInf.fromInt maxPrecBits) = GREATER then
              MathError.raiseError (MathError.Budget, "BigFloat.floor", "integer result exceeds maxPrecBits")
            else
              let
                val s = IntInf.toInt (IntInf.~ exp)
                val q = IntInf.~>> (IntInf.abs man, Word.fromInt s)
              in
                if isNeg then IntInf.~ (IntInf.+ (q, z1)) else q
              end
          end
    | floor _ = MathError.raiseError (MathError.Domain, "BigFloat.floor", "input must be finite")

  fun ceil Zero = z0
    | ceil (Fin {man, exp}) =
        if IntInf.compare (exp, z0) <> LESS then
          if IntInf.compare (exp, IntInf.fromInt maxPrecBits) = GREATER then
            MathError.raiseError (MathError.Budget, "BigFloat.ceil", "exponent exceeds maxPrecBits")
          else IntInf.<< (man, Word.fromInt (IntInf.toInt exp))
        else
          let
            val b = Int.+ (IntInf.log2 (IntInf.abs man), 1)
            val top1 = IntInf.+ (IntInf.fromInt b, exp)
            val isNeg = IntInf.sign man < 0
          in
            if IntInf.compare (top1, z0) <> GREATER then
              if isNeg then z0 else z1
            else if IntInf.compare (top1, IntInf.fromInt maxPrecBits) = GREATER then
              MathError.raiseError (MathError.Budget, "BigFloat.ceil", "integer result exceeds maxPrecBits")
            else
              let
                val s = IntInf.toInt (IntInf.~ exp)
                val q = IntInf.~>> (IntInf.abs man, Word.fromInt s)
              in
                if isNeg then IntInf.~ q else IntInf.+ (q, z1)
              end
          end
    | ceil _ = MathError.raiseError (MathError.Domain, "BigFloat.ceil", "input must be finite")

  fun trunc Zero = z0
    | trunc (Fin {man, exp}) =
        if IntInf.compare (exp, z0) <> LESS then
          if IntInf.compare (exp, IntInf.fromInt maxPrecBits) = GREATER then
            MathError.raiseError (MathError.Budget, "BigFloat.trunc", "exponent exceeds maxPrecBits")
          else IntInf.<< (man, Word.fromInt (IntInf.toInt exp))
        else
          let
            val b = Int.+ (IntInf.log2 (IntInf.abs man), 1)
            val top1 = IntInf.+ (IntInf.fromInt b, exp)
            val isNeg = IntInf.sign man < 0
          in
            if IntInf.compare (top1, z0) <> GREATER then z0
            else if IntInf.compare (top1, IntInf.fromInt maxPrecBits) = GREATER then
              MathError.raiseError (MathError.Budget, "BigFloat.trunc", "integer result exceeds maxPrecBits")
            else
              let
                val s = IntInf.toInt (IntInf.~ exp)
                val q = IntInf.~>> (IntInf.abs man, Word.fromInt s)
              in
                if isNeg then IntInf.~ q else q
              end
          end
    | trunc _ = MathError.raiseError (MathError.Domain, "BigFloat.trunc", "input must be finite")

  fun roundInt Zero = z0
    | roundInt (Fin {man, exp}) =
        if IntInf.compare (exp, z0) <> LESS then
          if IntInf.compare (exp, IntInf.fromInt maxPrecBits) = GREATER then
            MathError.raiseError (MathError.Budget, "BigFloat.roundInt", "exponent exceeds maxPrecBits")
          else IntInf.<< (man, Word.fromInt (IntInf.toInt exp))
        else
          let
            val b = Int.+ (IntInf.log2 (IntInf.abs man), 1)
            val top1 = IntInf.+ (IntInf.fromInt b, exp)
            val isNeg = IntInf.sign man < 0
            val absM = IntInf.abs man
          in
            if IntInf.compare (top1, z0) = LESS then z0
            else if IntInf.compare (top1, z0) = EQUAL then
              (* 0.5 <= |x| < 1; x = +-0.5 iff |man| = 1 and exp = ~1 (ties to even 0). *)
              if IntInf.compare (absM, z1) = EQUAL andalso IntInf.compare (exp, IntInf.~ z1) = EQUAL then z0
              else if isNeg then IntInf.~ z1 else z1
            else if IntInf.compare (top1, IntInf.fromInt maxPrecBits) = GREATER then
              MathError.raiseError (MathError.Budget, "BigFloat.roundInt", "integer result exceeds maxPrecBits")
            else
              let
                val s = IntInf.toInt (IntInf.~ exp)
                val sw = Word.fromInt s
                val q = IntInf.~>> (absM, sw)
                val rem = IntInf.- (absM, IntInf.<< (q, sw))
                val half = IntInf.<< (z1, Word.fromInt (Int.- (s, 1)))
                val q' =
                  case IntInf.compare (rem, half) of
                    LESS => q
                  | GREATER => IntInf.+ (q, z1)
                  | EQUAL =>
                      if IntInf.compare (IntInf.andb (q, z1), z0) = EQUAL then q
                      else IntInf.+ (q, z1)
              in
                if isNeg then IntInf.~ q' else q'
              end
          end
    | roundInt _ = MathError.raiseError (MathError.Domain, "BigFloat.roundInt", "input must be finite")

  fun toRational Zero = SOME Rational.zero
    | toRational (Fin {man, exp}) =
        if IntInf.compare (IntInf.abs exp, IntInf.fromInt (Int.* (maxPrecBits, 2))) = GREATER then
          MathError.raiseError (MathError.Budget, "BigFloat.toRational", "exponent exceeds budget")
        else if IntInf.compare (exp, z0) <> LESS then
          SOME (Rational.fromIntInf (IntInf.<< (man, Word.fromInt (IntInf.toInt exp))))
        else
          SOME (Rational.make (man, IntInf.<< (z1, Word.fromInt (IntInf.toInt (IntInf.~ exp)))))
    | toRational _ = NONE

  fun toReal (_, Nan) = 0.0 / 0.0
    | toReal (_, PosInf) = Real.posInf
    | toReal (_, NegInf) = Real.negInf
    | toReal (_, Zero) = 0.0
    | toReal (mode, x as Fin {man, exp}) =
        let
          val isNeg = IntInf.sign man < 0
          val absM = IntInf.abs man
          val b = Int.+ (IntInf.log2 absM, 1)
          val top = IntInf.+ (exp, IntInf.fromInt (Int.- (b, 1)))
        in
          if IntInf.compare (top, IntInf.fromInt 1024) <> LESS then
            case (isNeg, mode) of
              (false, ToZero) => Real.maxFinite
            | (false, ToNegInf) => Real.maxFinite
            | (false, _) => Real.posInf
            | (true, ToZero) => Real.~ Real.maxFinite
            | (true, ToPosInf) => Real.~ Real.maxFinite
            | (true, _) => Real.negInf
          else if IntInf.compare (top, IntInf.fromInt ~1075) = LESS then
            case (isNeg, mode) of
              (_, ToNearestEven) => 0.0
            | (_, ToZero) => 0.0
            | (false, ToPosInf) => Real.minPos
            | (false, AwayFromZero) => Real.minPos
            | (false, ToNegInf) => 0.0
            | (true, ToNegInf) => Real.~ Real.minPos
            | (true, AwayFromZero) => Real.~ Real.minPos
            | (true, ToPosInf) => 0.0
          else
            let
              val topI = IntInf.toInt top
              val lsbExp = if Int.>= (topI, ~1022) then Int.- (topI, 52) else ~1074
              (* Round absM * 2^exp to multiple of 2^lsbExp. *)
              val shift = IntInf.- (IntInf.fromInt lsbExp, exp)
              val q =
                if IntInf.compare (shift, z0) <> GREATER then
                  IntInf.<< (absM, Word.fromInt (IntInf.toInt (IntInf.~ shift)))
                else
                  let
                    val si = IntInf.toInt shift
                    val sw = Word.fromInt si
                    val q0 = IntInf.~>> (absM, sw)
                    val rem = IntInf.- (absM, IntInf.<< (q0, sw))
                    val hasRem = IntInf.compare (rem, z0) <> EQUAL
                    val up =
                      case mode of
                        ToZero => false
                      | AwayFromZero => hasRem
                      | ToPosInf => (not isNeg) andalso hasRem
                      | ToNegInf => isNeg andalso hasRem
                      | ToNearestEven =>
                          let
                            val half = IntInf.<< (z1, Word.fromInt (Int.- (si, 1)))
                          in
                            case IntInf.compare (rem, half) of
                              LESS => false
                            | GREATER => true
                            | EQUAL => IntInf.compare (IntInf.andb (q0, z1), z0) <> EQUAL
                          end
                  in
                    if up then IntInf.+ (q0, z1) else q0
                  end
              val r = Real.fromManExp {man = Real.fromLargeInt q, exp = lsbExp}
            in
              if isNeg then Real.~ r else r
            end
        end

  local
    fun hexDigit (n : int) : char =
      if Int.< (n, 10) then Char.chr (Int.+ (48, n))
      else Char.chr (Int.+ (87, n))

    fun hexVal (c : char) : int option =
      let val code = Char.ord c
      in
        if Int.>= (code, 48) andalso Int.<= (code, 57) then SOME (Int.- (code, 48))
        else if Int.>= (code, 97) andalso Int.<= (code, 102) then SOME (Int.- (code, 87))
        else if Int.>= (code, 65) andalso Int.<= (code, 70) then SOME (Int.- (code, 55))
        else NONE
      end

    fun fmtExpSign (e : IntInf.int) : string =
      if IntInf.compare (e, z0) = LESS then "-" ^ IntInf.toString (IntInf.abs e)
      else "+" ^ IntInf.toString e

    fun intInfToHexFrac (v : IntInf.int, totalNibbles : int) : string =
      let
        val mask15 = IntInf.fromInt 15
        fun loop (k, x, acc) =
          if k = 0 then String.implode acc
          else
            let
              val d = IntInf.toInt (IntInf.andb (x, mask15))
            in
              loop (Int.- (k, 1), IntInf.~>> (x, 0w4), hexDigit d :: acc)
            end
      in
        loop (totalNibbles, v, [])
      end
    (* Compute 10^n rounded to w bits in direction mode (n >= 0). *)
    fun pow10Big (w : int, mode : rounding, n : IntInf.int) : t =
      let
        fun loop (base : t, e : IntInf.int, acc : t) =
          if IntInf.compare (e, z0) = EQUAL then acc
          else
            let
              val acc' =
                if IntInf.compare (IntInf.andb (e, z1), z0) <> EQUAL then
                  mul (w, mode, acc, base)
                else acc
              val e' = IntInf.~>> (e, 0w1)
            in
              if IntInf.compare (e', z0) = EQUAL then acc'
              else loop (mul (w, mode, base, base), e', acc')
            end
      in
        loop (fromInt 10, n, one)
      end

    (* Parse integer hex digits into IntInf without quadratic overhead. *)
    fun parseDigitsBase16 (s : string, start : int, stop : int) : IntInf.int =
      let
        val len = Int.- (stop, start)
      in
        if Int.<= (len, 0) then z0
        else if Int.<= (len, 14) then
          let
            fun loop (i, acc) =
              if Int.>= (i, stop) then acc
              else
                case hexVal (String.sub (s, i)) of
                  SOME hv => loop (Int.+ (i, 1), IntInf.+ (IntInf.<< (acc, 0w4), IntInf.fromInt hv))
                | NONE => acc
          in
            loop (start, z0)
          end
        else
          let
            val mid = Int.+ (start, Int.quot (len, 2))
            val rightLen = Int.- (stop, mid)
            val hi = parseDigitsBase16 (s, start, mid)
            val lo = parseDigitsBase16 (s, mid, stop)
          in
            if IntInf.compare (hi, z0) = EQUAL then lo
            else IntInf.+ (IntInf.<< (hi, Word.fromInt (Int.* (4, rightLen))), lo)
          end
      end

    (* Parse integer decimal digits into IntInf without quadratic overhead. *)
    fun parseDigitsBase10 (s : string, start : int, stop : int) : IntInf.int =
      let
        val len = Int.- (stop, start)
      in
        if Int.<= (len, 0) then z0
        else if Int.<= (len, 18) then
          case IntInf.fromString (String.substring (s, start, len)) of
            SOME v => v
          | NONE => z0
        else
          let
            val mid = Int.+ (start, Int.quot (len, 2))
            val rightLen = Int.- (stop, mid)
            val hi = parseDigitsBase10 (s, start, mid)
            val lo = parseDigitsBase10 (s, mid, stop)
          in
            IntInf.+ (IntInf.* (hi, IntInf.pow (z10, rightLen)), lo)
          end
      end

    fun parseDecExp (s : string, i : int, n : int) : IntInf.int option =
      if Int.>= (i, n) then NONE
      else
        let
          val (isNeg, j) =
            case String.sub (s, i) of
              #"+" => (false, Int.+ (i, 1))
            | #"-" => (true, Int.+ (i, 1))
            | #"~" => (true, Int.+ (i, 1))
            | _ => (false, i)
        in
          if Int.>= (j, n) then NONE
          else
            let
              fun scan (k, acc, over) =
                if Int.>= (k, n) then SOME (if over then IntInf.+ (maxExpBits, z1) else if isNeg then IntInf.~ acc else acc)
                else
                  let val c = String.sub (s, k)
                  in
                    if Char.isDigit c then
                      if over then scan (Int.+ (k, 1), acc, true)
                      else
                        let
                          val d = IntInf.fromInt (Int.- (Char.ord c, 48))
                          val acc' = IntInf.+ (IntInf.* (acc, z10), d)
                          val over' = IntInf.compare (acc', maxExpBits) = GREATER
                        in
                          scan (Int.+ (k, 1), acc', over')
                        end
                    else NONE
                  end
            in
              scan (j, z0, false)
            end
        end

    fun convertDec (prec : int, mode : rounding, isNeg : bool,
                    absD : IntInf.int, e10 : IntInf.int) : t option =
      let
        val exactLimit = IntInf.fromInt 100000
      in
        if IntInf.compare (e10, z0) = EQUAL then
          let val signedD = if isNeg then IntInf.~ absD else absD
          in SOME (round (prec, mode, fromIntInf signedD)) end
        else if IntInf.compare (IntInf.abs e10, exactLimit) <> GREATER then
          let
            val ei = IntInf.toInt (IntInf.abs e10)
            val p10 = IntInf.pow (z10, ei)
            val signedD = if isNeg then IntInf.~ absD else absD
          in
            if IntInf.compare (e10, z0) = GREATER then
              SOME (round (prec, mode, fromIntInf (IntInf.* (signedD, p10))))
            else
              SOME (divide (prec, mode, fromIntInf signedD, fromIntInf p10))
          end
        else
          let
            val dBf = fromIntInf (if isNeg then IntInf.~ absD else absD)
            val absE = IntInf.abs e10
            fun ziv w =
              let
                val p10Lo = pow10Big (w, ToNegInf, absE)
                val p10Hi = pow10Big (w, ToPosInf, absE)
                val (valLo, valHi) =
                  if IntInf.compare (e10, z0) = GREATER then
                    if isNeg then (mul (w, ToNegInf, dBf, p10Hi), mul (w, ToPosInf, dBf, p10Lo))
                    else (mul (w, ToNegInf, dBf, p10Lo), mul (w, ToPosInf, dBf, p10Hi))
                  else
                    if isNeg then (divide (w, ToNegInf, dBf, p10Lo), divide (w, ToPosInf, dBf, p10Hi))
                    else (divide (w, ToNegInf, dBf, p10Hi), divide (w, ToPosInf, dBf, p10Lo))
                val rLo = round (prec, mode, valLo)
                val rHi = round (prec, mode, valHi)
              in
                if same (rLo, rHi) then SOME rLo
                else if Int.>= (w, maxPrecBits) then
                  SOME (case mode of
                          ToPosInf => rHi
                        | ToNegInf => rLo
                        | ToZero => if isNeg then rHi else rLo
                        | AwayFromZero => if isNeg then rLo else rHi
                        | ToNearestEven => rLo)
                else ziv (Int.min (maxPrecBits, Int.* (w, 2)))
              end
          in
            ziv (Int.min (maxPrecBits, Int.+ (prec, 64)))
          end
      end

    fun padLeft (n, ch, s) =
      if Int.>= (String.size s, n) then s
      else String.implode (List.tabulate (Int.- (n, String.size s), fn _ => ch)) ^ s

    fun stripTrailingZeros s =
      let
        fun findLast i =
          if Int.<= (i, 0) then 1
          else if String.sub (s, i) = #"0" then findLast (Int.- (i, 1))
          else Int.+ (i, 1)
        val n = String.size s
      in
        if Int.<= (n, 1) then s
        else String.substring (s, 0, findLast (Int.- (n, 1)))
      end

    fun fmtDecSignedExp (e : IntInf.int) : string =
      if IntInf.compare (e, z0) = LESS then "-" ^ IntInf.toString (IntInf.abs e)
      else IntInf.toString e

    fun formatDecimalDigits (isNeg : bool, sigDigits : int, q : IntInf.int, decExp : IntInf.int) : string =
      let
        val signStr = if isNeg then "-" else ""
        val raw = IntInf.toString q
        val rawPadded = if Int.< (String.size raw, sigDigits) then padLeft (sigDigits, #"0", raw) else raw
        val stripped = stripTrailingZeros rawPadded
        val len = String.size stripped
      in
        if IntInf.compare (decExp, z0) <> LESS andalso
           IntInf.compare (decExp, IntInf.fromInt sigDigits) = LESS then
          let
            val de = IntInf.toInt decExp
          in
            if Int.<= (len, Int.+ (de, 1)) then
              signStr ^ stripped ^
              String.implode (List.tabulate (Int.- (Int.+ (de, 1), len), fn _ => #"0"))
            else
              signStr ^ String.substring (stripped, 0, Int.+ (de, 1)) ^ "." ^
              String.substring (stripped, Int.+ (de, 1), Int.- (len, Int.+ (de, 1)))
          end
        else if IntInf.compare (decExp, z0) = LESS andalso
                IntInf.compare (decExp, IntInf.fromInt ~4) <> LESS then
          let
            val zeros = Int.- (IntInf.toInt (IntInf.abs decExp), 1)
          in
            signStr ^ "0." ^ String.implode (List.tabulate (zeros, fn _ => #"0")) ^ stripped
          end
        else if len = 1 then
          signStr ^ stripped ^ "e" ^ fmtDecSignedExp decExp
        else
          signStr ^ String.substring (stripped, 0, 1) ^ "." ^
          String.substring (stripped, 1, Int.- (len, 1)) ^ "e" ^ fmtDecSignedExp decExp
      end

    fun roundDecSticky (mode : rounding, isNeg : bool, q : IntInf.int,
                        rem : IntInf.int, den : IntInf.int, sticky : bool) : IntInf.int =
      let
        val hasRem = sticky orelse IntInf.compare (rem, z0) <> EQUAL
        val up =
          case mode of
            ToZero => false
          | AwayFromZero => hasRem
          | ToPosInf => (not isNeg) andalso hasRem
          | ToNegInf => isNeg andalso hasRem
          | ToNearestEven =>
              let
                val r2 = IntInf.+ (rem, rem)
              in
                case IntInf.compare (r2, den) of
                  LESS => false
                | GREATER => true
                | EQUAL =>
                    if sticky then true
                    else IntInf.compare (IntInf.andb (q, z1), z0) <> EQUAL
              end
      in
        if up then IntInf.+ (q, z1) else q
      end
  in
    fun toHexString Zero = "0x0p+0"
      | toHexString PosInf = "inf"
      | toHexString NegInf = "-inf"
      | toHexString Nan = "nan"
      | toHexString (Fin {man, exp}) =
          let
            val isNeg = IntInf.sign man < 0
            val absM = IntInf.abs man
            val b = Int.+ (IntInf.log2 absM, 1)
            val pExp = IntInf.+ (exp, IntInf.fromInt (Int.- (b, 1)))
            val fracBits = Int.- (b, 1)
            val prefix = if isNeg then "-0x1" else "0x1"
          in
            if fracBits = 0 then
              prefix ^ "p" ^ fmtExpSign pExp
            else
              let
                val leadBit = IntInf.<< (z1, Word.fromInt fracBits)
                val frac = IntInf.- (absM, leadBit)
                val rem4 = Int.rem (fracBits, 4)
                val padBits = if rem4 = 0 then 0 else Int.- (4, rem4)
                val nibbles = Int.quot (Int.+ (fracBits, padBits), 4)
                val aligned = if padBits = 0 then frac else IntInf.<< (frac, Word.fromInt padBits)
              in
                prefix ^ "." ^ intInfToHexFrac (aligned, nibbles) ^ "p" ^ fmtExpSign pExp
              end
          end

    fun fromString (prec : int, mode : rounding, raw : string) : t option =
      let
        val () = checkPrec prec
        val n = String.size raw
        fun skipL i = if Int.< (i, n) andalso Char.isSpace (String.sub (raw, i)) then skipL (Int.+ (i, 1)) else i
        fun skipR i = if Int.> (i, 0) andalso Char.isSpace (String.sub (raw, Int.- (i, 1))) then skipR (Int.- (i, 1)) else i
        val lo = skipL 0
        val hi = skipR n
      in
        if Int.>= (lo, hi) then NONE
        else
          let
            val s = String.substring (raw, lo, Int.- (hi, lo))
            val len = String.size s
            val (isNeg, hasSign, pos) =
              case String.sub (s, 0) of
                #"-" => (true, true, 1)
              | #"~" => (true, true, 1)
              | #"+" => (false, true, 1)
              | _ => (false, false, 0)
            val rest = String.substring (s, pos, Int.- (len, pos))
            val lower = String.map Char.toLower rest
          in
            if rest = "" then NONE
            else if lower = "nan" then (if hasSign then NONE else SOME Nan)
            else if lower = "inf" orelse lower = "infinity" then
              SOME (if isNeg then NegInf else PosInf)
            else if String.isPrefix "0x" lower then
              let
                val hexStart = Int.+ (pos, 2)
                fun findP i =
                  if Int.>= (i, len) then len
                  else if String.sub (s, i) = #"p" orelse String.sub (s, i) = #"P" then i
                  else findP (Int.+ (i, 1))
                val pIdx = findP hexStart
                val expOpt =
                  if Int.< (pIdx, len) then parseDecExp (s, Int.+ (pIdx, 1), len)
                  else SOME z0
              in
                case expOpt of
                  NONE => NONE
                | SOME pExp =>
                    if IntInf.compare (IntInf.abs pExp, maxExpBits) = GREATER then NONE
                    else
                      let
                        fun findHexDot i =
                          if Int.>= (i, pIdx) then NONE
                          else if String.sub (s, i) = #"." then SOME i
                          else findHexDot (Int.+ (i, 1))
                        fun allHex (i, stop) =
                          if Int.>= (i, stop) then true
                          else Option.isSome (hexVal (String.sub (s, i))) andalso allHex (Int.+ (i, 1), stop)
                      in
                        case findHexDot hexStart of
                          NONE =>
                            let val digits = Int.- (pIdx, hexStart)
                            in
                              if digits = 0 orelse Int.> (digits, maxPrecBits) orelse
                                 not (allHex (hexStart, pIdx)) then NONE
                              else
                                let val manAcc = parseDigitsBase16 (s, hexStart, pIdx)
                                in
                                  if IntInf.compare (manAcc, z0) = EQUAL then SOME Zero
                                  else
                                    let val signedM = if isNeg then IntInf.~ manAcc else manAcc
                                    in SOME (round (prec, mode, mkFin (signedM, pExp))) end
                                end
                            end
                        | SOME dIdx =>
                            let
                              val intNibbles = Int.- (dIdx, hexStart)
                              val fracNibbles = Int.- (pIdx, Int.+ (dIdx, 1))
                              val digits = Int.+ (intNibbles, fracNibbles)
                            in
                              if digits = 0 orelse Int.> (digits, maxPrecBits) orelse
                                 not (allHex (hexStart, dIdx)) orelse
                                 not (allHex (Int.+ (dIdx, 1), pIdx)) then NONE
                              else
                                let
                                  val totalExp = IntInf.- (pExp, IntInf.fromInt (Int.* (4, fracNibbles)))
                                in
                                  if IntInf.compare (IntInf.abs totalExp, maxExpBits) = GREATER then NONE
                                  else
                                    let
                                      val hiPart = parseDigitsBase16 (s, hexStart, dIdx)
                                      val loPart = parseDigitsBase16 (s, Int.+ (dIdx, 1), pIdx)
                                      val manAcc =
                                        if IntInf.compare (hiPart, z0) = EQUAL then loPart
                                        else IntInf.+ (IntInf.<< (hiPart, Word.fromInt (Int.* (4, fracNibbles))), loPart)
                                    in
                                      if IntInf.compare (manAcc, z0) = EQUAL then SOME Zero
                                      else
                                        let val signedM = if isNeg then IntInf.~ manAcc else manAcc
                                        in SOME (round (prec, mode, mkFin (signedM, totalExp))) end
                                    end
                                end
                            end
                      end
              end
            else
              (* Decimal literal *)
              let
                fun findE i =
                  if Int.>= (i, len) then len
                  else if String.sub (s, i) = #"e" orelse String.sub (s, i) = #"E" then i
                  else findE (Int.+ (i, 1))
                val eIdx = findE pos
                val expOpt =
                  if Int.< (eIdx, len) then parseDecExp (s, Int.+ (eIdx, 1), len)
                  else SOME z0
              in
                case expOpt of
                  NONE => NONE
                | SOME e10 =>
                    if IntInf.compare (IntInf.abs e10, maxExpBits) = GREATER then NONE
                    else
                      let
                        fun findDot i =
                          if Int.>= (i, eIdx) then NONE
                          else if String.sub (s, i) = #"." then SOME i
                          else findDot (Int.+ (i, 1))
                        fun allDigits (i, stop) =
                          if Int.>= (i, stop) then true
                          else Char.isDigit (String.sub (s, i)) andalso allDigits (Int.+ (i, 1), stop)
                      in
                        case findDot pos of
                          NONE =>
                            if Int.>= (pos, eIdx) orelse not (allDigits (pos, eIdx)) then NONE
                            else
                              let
                                val numDigits = Int.- (eIdx, pos)
                              in
                                if Int.> (numDigits, maxPrecBits) then NONE
                                else
                                  let
                                    val m = parseDigitsBase10 (s, pos, eIdx)
                                  in
                                    if IntInf.compare (m, z0) = EQUAL then SOME Zero
                                    else convertDec (prec, mode, isNeg, m, e10)
                                  end
                              end
                        | SOME dIdx =>
                            let
                              val intDigits = Int.- (dIdx, pos)
                              val fracDigits = Int.- (eIdx, Int.+ (dIdx, 1))
                            in
                              if Int.+ (intDigits, fracDigits) = 0 orelse
                                 not (allDigits (pos, dIdx)) orelse
                                 not (allDigits (Int.+ (dIdx, 1), eIdx)) then NONE
                              else if Int.> (Int.+ (intDigits, fracDigits), maxPrecBits) then NONE
                              else
                                let
                                  val hiPart = parseDigitsBase10 (s, pos, dIdx)
                                  val loPart = parseDigitsBase10 (s, Int.+ (dIdx, 1), eIdx)
                                  val m =
                                    if IntInf.compare (hiPart, z0) = EQUAL then loPart
                                    else IntInf.+ (IntInf.* (hiPart, IntInf.pow (z10, fracDigits)), loPart)
                                  val effE10 = IntInf.- (e10, IntInf.fromInt fracDigits)
                                in
                                  if IntInf.compare (IntInf.abs effE10, maxExpBits) = GREATER then NONE
                                  else if IntInf.compare (m, z0) = EQUAL then SOME Zero
                                  else convertDec (prec, mode, isNeg, m, effE10)
                                end
                            end
                      end
              end
          end
      end

    fun toDecimalString (sigDigits : int, mode : rounding, x : t) : string =
      let
        val () =
          if Int.< (sigDigits, 1) then
            MathError.raiseError (MathError.Domain, "BigFloat.toDecimalString",
              "sigDigits must be >= 1: " ^ Int.toString sigDigits)
          else if Int.> (sigDigits, 400000) then
            MathError.raiseError (MathError.Budget, "BigFloat.toDecimalString",
              "sigDigits exceeds budget: " ^ Int.toString sigDigits)
          else ()
      in
        case x of
          Zero => "0"
        | PosInf => "inf"
        | NegInf => "-inf"
        | Nan => "nan"
        | Fin {man, exp} =>
            let
              val isNeg = IntInf.sign man < 0
              val absM = IntInf.abs man
              val b = Int.+ (IntInf.log2 absM, 1)
              val top = IntInf.+ (exp, IntInf.fromInt (Int.- (b, 1)))
              val two128 = IntInf.<< (z1, 0w128)
              (* Estimate decExp = floor(top * log10(2)) within +-1 for |top| < 10^36. *)
              val estE10 = IntInf.div (IntInf.* (top, log10Two128), two128)
              val scale10 = IntInf.- (IntInf.fromInt (Int.- (sigDigits, 1)), estE10)
              val lowLim = IntInf.pow (z10, Int.- (sigDigits, 1))
              val highLim = IntInf.pow (z10, sigDigits)
            in
              if IntInf.compare (IntInf.abs exp, IntInf.fromInt 150000) <> GREATER andalso
                 IntInf.compare (IntInf.abs scale10, IntInf.fromInt 150000) <> GREATER andalso
                 Int.<= (Int.+ (b, IntInf.toInt (IntInf.abs exp)), 350000) then
                let
                  val s10i = IntInf.toInt scale10
                  val (num, den) =
                    if Int.>= (s10i, 0) then
                      let val p10 = IntInf.pow (z10, s10i)
                      in
                        if IntInf.compare (exp, z0) <> LESS then
                          (IntInf.* (IntInf.<< (absM, Word.fromInt (IntInf.toInt exp)), p10), z1)
                        else
                          (IntInf.* (absM, p10), IntInf.<< (z1, Word.fromInt (IntInf.toInt (IntInf.~ exp))))
                      end
                    else
                      let val p10 = IntInf.pow (z10, Int.~ s10i)
                      in
                        if IntInf.compare (exp, z0) <> LESS then
                          (IntInf.<< (absM, Word.fromInt (IntInf.toInt exp)), p10)
                        else
                          (absM, IntInf.* (IntInf.<< (z1, Word.fromInt (IntInf.toInt (IntInf.~ exp))), p10))
                      end
                  val (q0, r0) = IntInf.quotRem (num, den)
                  val (q1, r1, d1, decExp0) =
                    if IntInf.compare (q0, lowLim) = LESS then
                      let
                        val (q', r') = IntInf.quotRem (IntInf.* (num, z10), den)
                      in
                        (q', r', den, IntInf.- (estE10, z1))
                      end
                    else if IntInf.compare (q0, highLim) <> LESS then
                      let
                        val den10 = IntInf.* (den, z10)
                        val (q', r') = IntInf.quotRem (num, den10)
                      in
                        (q', r', den10, IntInf.+ (estE10, z1))
                      end
                    else
                      (q0, r0, den, estE10)
                  val qRounded = roundDecSticky (mode, isNeg, q1, r1, d1, false)
                  val (qFinal, decExpFinal) =
                    if IntInf.compare (qRounded, highLim) <> LESS then
                      (lowLim, IntInf.+ (decExp0, z1))
                    else
                      (qRounded, decExp0)
                in
                  formatDecimalDigits (isNeg, sigDigits, qFinal, decExpFinal)
                end
              else
                (* Huge exponent path: refine decimal exponent, then Ziv bracketed scaling via pow10. *)
                let
                  val absX = Fin {man = absM, exp = exp}
                  val targetTop = IntInf.fromInt (IntInf.log2 lowLim)
                  fun refineEstE10 (0, eCur) = eCur
                    | refineEstE10 (iters, eCur) =
                        let
                          val sCur = IntInf.- (IntInf.fromInt (Int.- (sigDigits, 1)), eCur)
                          val pEst = pow10Big (128, ToNearestEven, IntInf.abs sCur)
                          val vEst =
                            if IntInf.compare (sCur, z0) <> LESS then
                              mul (128, ToNearestEven, absX, pEst)
                            else
                              divide (128, ToNearestEven, absX, pEst)
                        in
                          case toManExp vEst of
                            NONE => eCur
                          | SOME {man = mv, exp = ev} =>
                              let
                                val topV = IntInf.+ (ev, IntInf.fromInt (IntInf.log2 (IntInf.abs mv)))
                                val topDiff = IntInf.- (topV, targetTop)
                              in
                                if IntInf.compare (IntInf.abs topDiff, IntInf.fromInt 8) <> GREATER then eCur
                                else
                                  let
                                    val deltaE = IntInf.quot (IntInf.* (topDiff, log10Two128), two128)
                                  in
                                    if IntInf.compare (deltaE, z0) = EQUAL then eCur
                                    else refineEstE10 (Int.- (iters, 1), IntInf.+ (eCur, deltaE))
                                  end
                              end
                        end
                  val refE10 = refineEstE10 (32, estE10)
                  val refScale10 = IntInf.- (IntInf.fromInt (Int.- (sigDigits, 1)), refE10)
                  fun tryScale w =
                    let
                      val absS = IntInf.abs refScale10
                      val p10Lo = pow10Big (w, ToNegInf, absS)
                      val p10Hi = pow10Big (w, ToPosInf, absS)
                      val (vLo, vHi) =
                        if IntInf.compare (refScale10, z0) <> LESS then
                          (mul (w, ToNegInf, absX, p10Lo), mul (w, ToPosInf, absX, p10Hi))
                        else
                          (divide (w, ToNegInf, absX, p10Hi), divide (w, ToPosInf, absX, p10Lo))
                      fun finish (v, decE) =
                        let
                          val qi = trunc v
                          val frac = sub (w, ToZero, v, fromIntInf qi)
                          val hasFrac = not (isZero frac)
                          val half = fromManExp (z1, IntInf.~ z1)
                          val dir =
                            case mode of
                              ToZero => false
                            | AwayFromZero => hasFrac
                            | ToPosInf => (not isNeg) andalso hasFrac
                            | ToNegInf => isNeg andalso hasFrac
                            | ToNearestEven =>
                                (case compare (frac, half) of
                                   LESS => false
                                 | GREATER => true
                                 | EQUAL => IntInf.compare (IntInf.andb (qi, z1), z0) <> EQUAL)
                          val qR = if dir then IntInf.+ (qi, z1) else qi
                          val (qF, dF) =
                            if IntInf.compare (qR, highLim) <> LESS then (lowLim, IntInf.+ (decE, z1))
                            else (qR, decE)
                        in
                          formatDecimalDigits (isNeg, sigDigits, qF, dF)
                        end
                      fun adjustAndFinish (steps, v, decE, dirMode) =
                        let
                          val qi = trunc v
                        in
                          if Int.<= (steps, 0) then finish (v, decE)
                          else if IntInf.compare (qi, lowLim) = LESS then
                            adjustAndFinish (Int.- (steps, 1), mul (w, dirMode, v, fromInt 10),
                                             IntInf.- (decE, z1), dirMode)
                          else if IntInf.compare (qi, highLim) <> LESS then
                            adjustAndFinish (Int.- (steps, 1), divide (w, dirMode, v, fromInt 10),
                                             IntInf.+ (decE, z1), dirMode)
                          else
                            finish (v, decE)
                        end
                      val sLo = adjustAndFinish (16, vLo, refE10, ToNegInf)
                      val sHi = adjustAndFinish (16, vHi, refE10, ToPosInf)
                    in
                      if sLo = sHi then sLo
                      else if Int.>= (w, maxPrecBits) then
                        (case mode of
                           ToPosInf => if isNeg then sLo else sHi
                         | ToNegInf => if isNeg then sHi else sLo
                         | ToZero => sLo
                         | AwayFromZero => sHi
                         | ToNearestEven => sLo)
                      else tryScale (Int.min (maxPrecBits, Int.* (w, 2)))
                    end
                  val initW = Int.min (maxPrecBits, Int.+ (Int.* (sigDigits, 4), 128))
                in
                  tryScale initW
                end
            end
      end
  end

  fun pretty (sigDigits : int, x : t) : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "syn.number")],
       [Compiler.PrettyString (toDecimalString (sigDigits, ToNearestEven, x))])
end
