(* Full ANSI Common Lisp Chapter 12 numeric tower (`cl_num_sig.sml`).

   Implements: CL_NUM *)
structure ClNum :> CL_NUM =
struct
  structure V = ClVal

  datatype num_err =
      ErrType
    | ErrDivZero
    | ErrDomain
    | ErrOverflow
    | ErrProgram

  datatype 'a num_res =
      NumOk of 'a
    | NumErr of num_err * string

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z2 = IntInf.fromInt 2
  val zM1 = IntInf.fromInt ~1
  val nanVal = Real.posInf - Real.posInf

  fun errType msg = NumErr (ErrType, msg)
  fun errDiv msg = NumErr (ErrDivZero, msg)
  fun errDom msg = NumErr (ErrDomain, msg)
  fun errProg msg = NumErr (ErrProgram, msg)

  (* ---- Predicates ---- *)

  fun isFixnum (V.Fixnum _) = true
    | isFixnum _ = false

  fun isBignum (V.Bignum _) = true
    | isBignum _ = false

  fun isInteger (V.Fixnum _) = true
    | isInteger (V.Bignum _) = true
    | isInteger _ = false

  fun isRatio (V.Rat _) = true
    | isRatio _ = false

  fun isRational (V.Fixnum _) = true
    | isRational (V.Bignum _) = true
    | isRational (V.Rat _) = true
    | isRational _ = false

  fun isSingleFloat (V.SFloat _) = true
    | isSingleFloat _ = false

  fun isDoubleFloat (V.DFloat _) = true
    | isDoubleFloat _ = false

  fun isFloat (V.SFloat _) = true
    | isFloat (V.DFloat _) = true
    | isFloat _ = false

  fun isReal v = isRational v orelse isFloat v

  fun isComplex (V.Complex _) = true
    | isComplex _ = false

  fun isNumber v = isReal v orelse isComplex v

  (* ---- Real-part helpers and contagion ---- *)

  fun realToRat (rn : V.cl_real) : Rational.t option =
    case rn of
      V.Fix n => SOME (Rational.fromInt n)
    | V.Big z => SOME (Rational.fromIntInf z)
    | V.Ratio q => SOME q
    | V.SingleFloat f => Rational.fromRealExact f
    | V.DoubleFloat f => Rational.fromRealExact f

  fun realToDouble (rn : V.cl_real) : real =
    case rn of
      V.Fix n => Real.fromLargeInt (IntInf.fromInt n)
    | V.Big z => Rational.toReal (Rational.fromIntInf z)
    | V.Ratio q => Rational.toReal q
    | V.SingleFloat f => f
    | V.DoubleFloat f => f

  fun realToSingleFloat (rn : V.cl_real) : real =
    case rn of
      V.Fix n => Real32.toLarge (Real32.fromLargeInt (IntInf.fromInt n))
    | V.Big z => Real32.toLarge (Real32.fromLargeInt z)
    | V.Ratio q => V.realToSingle (Rational.toReal q)
    | V.SingleFloat f => V.realToSingle f
    | V.DoubleFloat f => V.realToSingle f

  fun isExactReal (V.Fix _) = true
    | isExactReal (V.Big _) = true
    | isExactReal (V.Ratio _) = true
    | isExactReal _ = false

  fun isZeroReal (V.Fix n) = n = 0
    | isZeroReal (V.Big z) = IntInf.compare (z, z0) = EQUAL
    | isZeroReal (V.Ratio q) = Rational.isZero q
    | isZeroReal (V.SingleFloat f) = Real.== (f, 0.0)
    | isZeroReal (V.DoubleFloat f) = Real.== (f, 0.0)

  fun isExactZeroReal (V.Fix 0) = true
    | isExactZeroReal (V.Big z) = IntInf.compare (z, z0) = EQUAL
    | isExactZeroReal (V.Ratio q) = Rational.isZero q
    | isExactZeroReal _ = false

  fun valToComp (v : V.cl_val) : (V.cl_real * V.cl_real) option =
    case v of
      V.Complex (re, im) => SOME (re, im)
    | _ => Option.map (fn r => (r, V.Fix 0)) (V.valToReal v)

  fun rnFromRat (q : Rational.t) : V.cl_real =
    if Rational.isInt q then
      let val n = Rational.num q in
        if V.fitsFixnum n then V.Fix (IntInf.toInt n) else V.Big n
      end
    else V.Ratio q

  fun rnFromIntInf (z : IntInf.int) : V.cl_real =
    if V.fitsFixnum z then V.Fix (IntInf.toInt z) else V.Big z

  fun addRN (a : V.cl_real, b : V.cl_real) : V.cl_real =
    case (a, b) of
      (V.Fix x, V.Fix y) => rnFromIntInf (IntInf.+ (IntInf.fromInt x, IntInf.fromInt y))
    | (V.DoubleFloat x, _) => V.DoubleFloat (x + realToDouble b)
    | (_, V.DoubleFloat y) => V.DoubleFloat (realToDouble a + y)
    | (V.SingleFloat x, _) => V.SingleFloat (V.realToSingle (x + realToSingleFloat b))
    | (_, V.SingleFloat y) => V.SingleFloat (V.realToSingle (realToSingleFloat a + y))
    | _ =>
        let
          val qa = valOf (realToRat a)
          val qb = valOf (realToRat b)
        in
          rnFromRat (Rational.+ (qa, qb))
        end

  fun subRN (a : V.cl_real, b : V.cl_real) : V.cl_real =
    case (a, b) of
      (V.Fix x, V.Fix y) => rnFromIntInf (IntInf.- (IntInf.fromInt x, IntInf.fromInt y))
    | (V.DoubleFloat x, _) => V.DoubleFloat (x - realToDouble b)
    | (_, V.DoubleFloat y) => V.DoubleFloat (realToDouble a - y)
    | (V.SingleFloat x, _) => V.SingleFloat (V.realToSingle (x - realToSingleFloat b))
    | (_, V.SingleFloat y) => V.SingleFloat (V.realToSingle (realToSingleFloat a - y))
    | _ =>
        let
          val qa = valOf (realToRat a)
          val qb = valOf (realToRat b)
        in
          rnFromRat (Rational.- (qa, qb))
        end

  fun mulRN (a : V.cl_real, b : V.cl_real) : V.cl_real =
    case (a, b) of
      (V.Fix x, V.Fix y) => rnFromIntInf (IntInf.* (IntInf.fromInt x, IntInf.fromInt y))
    | (V.DoubleFloat x, _) => V.DoubleFloat (x * realToDouble b)
    | (_, V.DoubleFloat y) => V.DoubleFloat (realToDouble a * y)
    | (V.SingleFloat x, _) => V.SingleFloat (V.realToSingle (x * realToSingleFloat b))
    | (_, V.SingleFloat y) => V.SingleFloat (V.realToSingle (realToSingleFloat a * y))
    | _ =>
        let
          val qa = valOf (realToRat a)
          val qb = valOf (realToRat b)
        in
          rnFromRat (Rational.* (qa, qb))
        end

  fun divRN (a : V.cl_real, b : V.cl_real) : V.cl_real num_res =
    if isZeroReal b then errDiv "division by zero"
    else
      case (a, b) of
        (V.DoubleFloat x, _) => NumOk (V.DoubleFloat (x / realToDouble b))
      | (_, V.DoubleFloat y) => NumOk (V.DoubleFloat (realToDouble a / y))
      | (V.SingleFloat x, _) => NumOk (V.SingleFloat (V.realToSingle (x / realToSingleFloat b)))
      | (_, V.SingleFloat y) => NumOk (V.SingleFloat (V.realToSingle (realToSingleFloat a / y)))
      | _ =>
          let
            val qa = valOf (realToRat a)
            val qb = valOf (realToRat b)
          in
            NumOk (rnFromRat (Rational./ (qa, qb)))
          end

  fun negRN (a : V.cl_real) : V.cl_real =
    case a of
      V.Fix x => rnFromIntInf (IntInf.~ (IntInf.fromInt x))
    | V.Big z => rnFromIntInf (IntInf.~ z)
    | V.Ratio q => V.Ratio (Rational.~ q)
    | V.SingleFloat f => V.SingleFloat (Real.~ f)
    | V.DoubleFloat f => V.DoubleFloat (Real.~ f)

  (* ---- Predicates with numeric checks ---- *)

  fun zerop v =
    case valToComp v of
      SOME (re, im) => NumOk (isZeroReal re andalso isZeroReal im)
    | NONE => errType "zerop: expected number"

  fun plusp v =
    case V.valToReal v of
      SOME (V.Fix n) => NumOk (n > 0)
    | SOME (V.Big z) => NumOk (IntInf.> (z, z0))
    | SOME (V.Ratio q) => NumOk (Rational.sign q > 0)
    | SOME (V.SingleFloat f) => NumOk (Real.> (f, 0.0))
    | SOME (V.DoubleFloat f) => NumOk (Real.> (f, 0.0))
    | NONE => errType "plusp: expected real number"

  fun minusp v =
    case V.valToReal v of
      SOME (V.Fix n) => NumOk (n < 0)
    | SOME (V.Big z) => NumOk (IntInf.< (z, z0))
    | SOME (V.Ratio q) => NumOk (Rational.sign q < 0)
    | SOME (V.SingleFloat f) => NumOk (Real.< (f, 0.0))
    | SOME (V.DoubleFloat f) => NumOk (Real.< (f, 0.0))
    | NONE => errType "minusp: expected real number"

  fun evenp v =
    case V.valToIntInf v of
      SOME z => NumOk (IntInf.compare (IntInf.rem (z, z2), z0) = EQUAL)
    | NONE => errType "evenp: expected integer"

  fun oddp v =
    case V.valToIntInf v of
      SOME z => NumOk (IntInf.compare (IntInf.rem (z, z2), z0) <> EQUAL)
    | NONE => errType "oddp: expected integer"

  (* ---- Arithmetic ---- *)

  fun addBin (a : V.cl_val, b : V.cl_val) : V.cl_val num_res =
    case (valToComp a, valToComp b) of
      (SOME (ar, ai), SOME (br, bi)) =>
        NumOk (V.makeComplex (addRN (ar, br), addRN (ai, bi)))
    | _ => errType "+: expected number"

  fun subBin (a : V.cl_val, b : V.cl_val) : V.cl_val num_res =
    case (valToComp a, valToComp b) of
      (SOME (ar, ai), SOME (br, bi)) =>
        NumOk (V.makeComplex (subRN (ar, br), subRN (ai, bi)))
    | _ => errType "-: expected number"

  fun mulBin (a : V.cl_val, b : V.cl_val) : V.cl_val num_res =
    case (valToComp a, valToComp b) of
      (SOME (ar, ai), SOME (br, bi)) =>
        if isExactZeroReal ai andalso isExactZeroReal bi then
          NumOk (V.realToVal (mulRN (ar, br)))
        else
          let
            val re = subRN (mulRN (ar, br), mulRN (ai, bi))
            val im = addRN (mulRN (ar, bi), mulRN (ai, br))
          in
            NumOk (V.makeComplex (re, im))
          end
    | _ => errType "*: expected number"

  fun promoteRealFloat (r : V.cl_real, isDF : bool, isSF : bool) : V.cl_real =
    if isDF then V.DoubleFloat (realToDouble r)
    else if isSF then V.SingleFloat (realToSingleFloat r)
    else r

  fun divBin (a : V.cl_val, b : V.cl_val) : V.cl_val num_res =
    case (valToComp a, valToComp b) of
      (SOME (ar, ai), SOME (br, bi)) =>
        if isExactZeroReal ai andalso isExactZeroReal bi then
          case divRN (ar, br) of
            NumOk q => NumOk (V.realToVal q)
          | NumErr e => NumErr e
        else if isZeroReal br andalso isZeroReal bi then
          errDiv "/: division by zero"
        else
          let
            val isDF =
              case (ar, ai, br, bi) of
                (V.DoubleFloat _, _, _, _) => true
              | (_, V.DoubleFloat _, _, _) => true
              | (_, _, V.DoubleFloat _, _) => true
              | (_, _, _, V.DoubleFloat _) => true
              | _ => false
            val isSF =
              not isDF andalso
              (case (ar, ai, br, bi) of
                 (V.SingleFloat _, _, _, _) => true
               | (_, V.SingleFloat _, _, _) => true
               | (_, _, V.SingleFloat _, _) => true
               | (_, _, _, V.SingleFloat _) => true
               | _ => false)
          in
            if isDF orelse isSF then
              let
                val za = {re = realToDouble ar, im = realToDouble ai}
                val zb = {re = realToDouble br, im = realToDouble bi}
                val w = Complex.div (za, zb)
              in
                if isDF then
                  NumOk (V.makeComplex (V.DoubleFloat (#re w), V.DoubleFloat (#im w)))
                else
                  NumOk (V.makeComplex (V.SingleFloat (V.realToSingle (#re w)),
                                        V.SingleFloat (V.realToSingle (#im w))))
              end
            else
              let
                val denom = addRN (mulRN (br, br), mulRN (bi, bi))
                val reNum = addRN (mulRN (ar, br), mulRN (ai, bi))
                val imNum = subRN (mulRN (ai, br), mulRN (ar, bi))
              in
                case (divRN (reNum, denom), divRN (imNum, denom)) of
                  (NumOk re, NumOk im) => NumOk (V.makeComplex (re, im))
                | (NumErr e, _) => NumErr e
                | (_, NumErr e) => NumErr e
              end
          end
    | _ => errType "/: expected number"

  fun foldBin (init : V.cl_val, f : V.cl_val * V.cl_val -> V.cl_val num_res, xs : V.cl_val list) =
    let
      fun loop (acc, []) = NumOk acc
        | loop (acc, y :: ys) =
            case f (acc, y) of
              NumOk acc' => loop (acc', ys)
            | NumErr e => NumErr e
    in
      loop (init, xs)
    end

  fun add xs = foldBin (V.Fixnum 0, addBin, xs)

  fun sub [] = errProg "-: requires at least 1 argument"
    | sub [x] =
        (case valToComp x of
           SOME (re, im) =>
             if isExactZeroReal im then NumOk (V.realToVal (negRN re))
             else NumOk (V.makeComplex (negRN re, negRN im))
         | NONE => errType "-: expected number")
    | sub (x :: xs) =
        if isNumber x then foldBin (x, subBin, xs)
        else errType "-: expected number"

  fun mul xs = foldBin (V.Fixnum 1, mulBin, xs)

  fun divNums [] = errProg "/: requires at least 1 argument"
    | divNums [x] = divBin (V.Fixnum 1, x)
    | divNums (x :: xs) =
        if isNumber x then foldBin (x, divBin, xs)
        else errType "/: expected number"

  fun abs v =
    case v of
      V.Fixnum n => NumOk (V.intInfToVal (IntInf.abs (IntInf.fromInt n)))
    | V.Bignum z => NumOk (V.intInfToVal (IntInf.abs z))
    | V.Rat q => NumOk (V.ratToVal (Rational.abs q))
    | V.SFloat f => NumOk (V.SFloat (Real.abs f))
    | V.DFloat f => NumOk (V.DFloat (Real.abs f))
    | V.Complex (re, im) =>
        let
          val m = Complex.abs {re = realToDouble re, im = realToDouble im}
        in
          case (re, im) of
            (V.DoubleFloat _, _) => NumOk (V.DFloat m)
          | (_, V.DoubleFloat _) => NumOk (V.DFloat m)
          | _ => NumOk (V.SFloat (V.realToSingle m))
        end
    | _ => errType "abs: expected number"

  fun signum v =
    case v of
      V.Fixnum n =>
        NumOk (V.Fixnum (if n < 0 then ~1 else if n > 0 then 1 else 0))
    | V.Bignum z =>
        let val s = IntInf.compare (z, z0) in
          NumOk (V.Fixnum (case s of LESS => ~1 | GREATER => 1 | EQUAL => 0))
        end
    | V.Rat q => NumOk (V.Fixnum (Rational.sign q))
    | V.SFloat f =>
        if Real.isNan f then NumOk (V.SFloat f)
        else if Real.== (f, 0.0) then NumOk (V.SFloat f)
        else if f > 0.0 then NumOk (V.SFloat 1.0)
        else NumOk (V.SFloat ~1.0)
    | V.DFloat f =>
        if Real.isNan f then NumOk (V.DFloat f)
        else if Real.== (f, 0.0) then NumOk (V.DFloat f)
        else if f > 0.0 then NumOk (V.DFloat 1.0)
        else NumOk (V.DFloat ~1.0)
    | V.Complex (re, im) =>
        if isZeroReal re andalso isZeroReal im then NumOk v
        else
          (case abs v of
             NumOk m => divBin (v, m)
           | NumErr e => NumErr e)
    | _ => errType "signum: expected number"

  fun conjugate v =
    case v of
      V.Complex (re, im) => NumOk (V.makeComplex (re, negRN im))
    | _ => if isReal v then NumOk v else errType "conjugate: expected number"

  fun phase v =
    case valToComp v of
      SOME (re, im) =>
        let
          val isDF =
            case (re, im) of
              (V.DoubleFloat _, _) => true
            | (_, V.DoubleFloat _) => true
            | _ => false
          val th = Math.atan2 (realToDouble im, realToDouble re)
        in
          if isDF then NumOk (V.DFloat th)
          else NumOk (V.SFloat (V.realToSingle th))
        end
    | NONE => errType "phase: expected number"

  fun cis v =
    case V.valToReal v of
      SOME rn =>
        let
          val x = realToDouble rn
          val c = Math.cos x
          val s = Math.sin x
        in
          case rn of
            V.DoubleFloat _ => NumOk (V.makeComplex (V.DoubleFloat c, V.DoubleFloat s))
          | _ => NumOk (V.makeComplex (V.SingleFloat (V.realToSingle c), V.SingleFloat (V.realToSingle s)))
        end
    | NONE => errType "cis: expected real number"

  (* ---- Comparisons ---- *)

  fun compareReal (a : V.cl_real, b : V.cl_real) : order option =
    if isExactReal a andalso isExactReal b then
      SOME (Rational.compare (valOf (realToRat a), valOf (realToRat b)))
    else
      let
        val ra = realToDouble a
        val rb = realToDouble b
      in
        if Real.isNan ra orelse Real.isNan rb then NONE
        else if not (Real.isFinite ra) orelse not (Real.isFinite rb) then
          SOME (Real.compare (ra, rb))
        else if isExactReal a then
          case Rational.fromRealExact rb of
            SOME qb => SOME (Rational.compare (valOf (realToRat a), qb))
          | NONE => NONE
        else if isExactReal b then
          case Rational.fromRealExact ra of
            SOME qa => SOME (Rational.compare (qa, valOf (realToRat b)))
          | NONE => NONE
        else
          SOME (Real.compare (ra, rb))
      end

  fun realToDFloat (V.DFloat _ ) = true
    | realToDFloat _ = false

  fun floatContagionPromote (v : V.cl_val, hasDF : bool, hasSF : bool) : V.cl_val =
    case V.valToReal v of
      NONE => v
    | SOME r =>
        if hasDF then V.DFloat (realToDouble r)
        else if hasSF then V.SFloat (realToSingleFloat r)
        else v

  fun minMax (chooseBetter : order -> bool, name : string, xs : V.cl_val list) : V.cl_val num_res =
    case xs of
      [] => errProg (name ^ ": requires at least 1 argument")
    | x :: rest =>
        let
          fun loop (best, hasDF, hasSF, []) =
                NumOk (floatContagionPromote (best, hasDF, hasSF))
            | loop (best, hasDF, hasSF, y :: ys) =
                case (V.valToReal best, V.valToReal y) of
                  (SOME rb, SOME ry) =>
                    let
                      val hasDF' = hasDF orelse realToDFloat best orelse realToDFloat y
                      val hasSF' = (not hasDF') andalso (hasSF orelse isSingleFloat best orelse isSingleFloat y)
                    in
                      case compareReal (ry, rb) of
                        NONE => errDom (name ^ ": NaN in comparison")
                      | SOME ord =>
                          loop (if chooseBetter ord then y else best, hasDF', hasSF', ys)
                    end
                | _ => errType (name ^ ": expected real number")
        in
          case V.valToReal x of
            SOME _ => loop (x, isDoubleFloat x, isSingleFloat x, rest)
          | NONE => errType (name ^ ": expected real number")
        end

  fun min xs = minMax (fn ord => ord = LESS, "min", xs)
  fun max xs = minMax (fn ord => ord = GREATER, "max", xs)

  fun pairNumEq (a : V.cl_val, b : V.cl_val) : bool option =
    case (valToComp a, valToComp b) of
      (SOME (ar, ai), SOME (br, bi)) =>
        SOME (compareReal (ar, br) = SOME EQUAL andalso compareReal (ai, bi) = SOME EQUAL)
    | _ => NONE

  fun numEq [] = errProg "=: requires at least 1 argument"
    | numEq [x] = if isNumber x then NumOk true else errType "=: expected number"
    | numEq (a :: rest) =
        if not (isNumber a) then errType "=: expected number"
        else
          let
            fun loop [] = NumOk true
              | loop (b :: bs) =
                  case pairNumEq (a, b) of
                    NONE => errType "=: expected number"
                  | SOME true => loop bs
                  | SOME false =>
                      if List.all isNumber bs then NumOk false
                      else errType "=: expected number"
          in
            loop rest
          end

  fun numNeq [] = errProg "/=: requires at least 1 argument"
    | numNeq xs =
        if not (List.all isNumber xs) then errType "/=: expected number"
        else
          let
            fun loop [] = NumOk true
              | loop (a :: rest) =
                  if List.exists (fn b => pairNumEq (a, b) = SOME true) rest then NumOk false
                  else loop rest
          in
            loop xs
          end

  fun cmpChain (okOrd : order -> bool, name : string, xs : V.cl_val list) : bool num_res =
    case xs of
      [] => errProg (name ^ ": requires at least 1 argument")
    | [x] => if isReal x then NumOk true else errType (name ^ ": expected real number")
    | _ =>
        let
          fun loop [] = NumOk true
            | loop [_] = NumOk true
            | loop (a :: (rest as b :: _)) =
                case (V.valToReal a, V.valToReal b) of
                  (SOME ra, SOME rb) =>
                    (case compareReal (ra, rb) of
                       SOME ord =>
                         if okOrd ord then loop rest
                         else if List.all isReal rest then NumOk false
                         else errType (name ^ ": expected real number")
                     | NONE =>
                         if List.all isReal rest then NumOk false
                         else errType (name ^ ": expected real number"))
                | _ => errType (name ^ ": expected real number")
        in
          loop xs
        end

  fun numLt xs = cmpChain (fn ord => ord = LESS, "<", xs)
  fun numGt xs = cmpChain (fn ord => ord = GREATER, ">", xs)
  fun numLe xs = cmpChain (fn ord => ord <> GREATER, "<=", xs)
  fun numGe xs = cmpChain (fn ord => ord <> LESS, ">=", xs)

  (* ---- Division and rounding ---- *)

  datatype round_mode = RFloor | RCeil | RTrunc | RRound

  fun divRoundCore (mode : round_mode, floatQuot : bool, name : string, a : V.cl_val, b : V.cl_val)
      : (V.cl_val * V.cl_val) num_res =
    case (V.valToReal a, V.valToReal b) of
      (SOME ra, SOME rb) =>
        if isZeroReal rb then errDiv (name ^ ": division by zero")
        else
          (case (realToRat ra, realToRat rb) of
             (SOME qa, SOME qb) =>
               let
                 val qRat = Rational./ (qa, qb)
                 val qInt =
                   case mode of
                     RFloor => Rational.floor qRat
                   | RCeil => Rational.ceil qRat
                   | RTrunc => Rational.trunc qRat
                   | RRound => Rational.round qRat
                 val remRat = Rational.- (qa, Rational.* (Rational.fromIntInf qInt, qb))
                 val isDF = isDoubleFloat a orelse isDoubleFloat b
                 val isSF = (not isDF) andalso (isSingleFloat a orelse isSingleFloat b)
                 val quotVal =
                   if not floatQuot then V.intInfToVal qInt
                   else if isDF then V.DFloat (Rational.toReal (Rational.fromIntInf qInt))
                   else V.SFloat (V.realToSingle (Rational.toReal (Rational.fromIntInf qInt)))
                 val remVal =
                   if isDF then V.DFloat (Rational.toReal remRat)
                   else if isSF then V.SFloat (V.realToSingle (Rational.toReal remRat))
                   else V.ratToVal remRat
               in
                 NumOk (quotVal, remVal)
               end
           | _ => errDom (name ^ ": non-finite float"))
    | _ => errType (name ^ ": expected real numbers")

  fun floor (a, b) = divRoundCore (RFloor, false, "floor", a, b)
  fun ceiling (a, b) = divRoundCore (RCeil, false, "ceiling", a, b)
  fun truncate (a, b) = divRoundCore (RTrunc, false, "truncate", a, b)
  fun round (a, b) = divRoundCore (RRound, false, "round", a, b)
  fun ffloor (a, b) = divRoundCore (RFloor, true, "ffloor", a, b)
  fun fceiling (a, b) = divRoundCore (RCeil, true, "fceiling", a, b)
  fun ftruncate (a, b) = divRoundCore (RTrunc, true, "ftruncate", a, b)
  fun fround (a, b) = divRoundCore (RRound, true, "fround", a, b)

  fun modOp (a, b) =
    case floor (a, b) of
      NumOk (_, r) => NumOk r
    | NumErr e => NumErr e

  fun remOp (a, b) =
    case truncate (a, b) of
      NumOk (_, r) => NumOk r
    | NumErr e => NumErr e

  (* ---- GCD, LCM, ISQRT, Rational, Complex parts ---- *)

  fun gcdIntInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun g (x, y) =
        if IntInf.compare (y, z0) = EQUAL then x
        else g (y, IntInf.rem (x, y))
    in
      g (IntInf.abs a, IntInf.abs b)
    end

  fun lcmIntInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if IntInf.compare (a, z0) = EQUAL orelse IntInf.compare (b, z0) = EQUAL then z0
    else IntInf.abs (IntInf.* (IntInf.quot (a, gcdIntInf (a, b)), b))

  fun gcd xs =
    let
      fun loop (g, []) = NumOk (V.intInfToVal g)
        | loop (g, y :: ys) =
            case V.valToIntInf y of
              SOME zy => loop (gcdIntInf (g, zy), ys)
            | NONE => errType "gcd: expected integer"
    in
      loop (z0, xs)
    end

  fun lcm xs =
    let
      fun loop (l, []) = NumOk (V.intInfToVal l)
        | loop (l, y :: ys) =
            case V.valToIntInf y of
              SOME zy => loop (lcmIntInf (l, zy), ys)
            | NONE => errType "lcm: expected integer"
    in
      loop (z1, xs)
    end

  fun isqrtIntInf (n : IntInf.int) : IntInf.int =
    if IntInf.compare (n, z0) = EQUAL then z0
    else
      let
        val bits = IntInf.log2 n
        val g0 = IntInf.<< (z1, Word.fromInt (bits div 2 + 1))
        fun newton x =
          let val y = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), z2) in
            if IntInf.>= (y, x) then x else newton y
          end
      in
        newton g0
      end

  fun isqrt v =
    case V.valToIntInf v of
      SOME n =>
        if IntInf.< (n, z0) then errDom "isqrt: expected non-negative integer"
        else NumOk (V.intInfToVal (isqrtIntInf n))
    | NONE => errType "isqrt: expected non-negative integer"

  fun numerator v =
    case V.valToIntInf v of
      SOME _ => NumOk v
    | NONE =>
        case v of
          V.Rat q => NumOk (V.intInfToVal (Rational.num q))
        | _ => errType "numerator: expected rational"

  fun denominator v =
    case V.valToIntInf v of
      SOME _ => NumOk (V.Fixnum 1)
    | NONE =>
        case v of
          V.Rat q => NumOk (V.intInfToVal (Rational.den q))
        | _ => errType "denominator: expected rational"

  fun rational v =
    case V.valToReal v of
      SOME rn =>
        (case realToRat rn of
           SOME q => NumOk (V.ratToVal q)
         | NONE => errDom "rational: non-finite float")
    | NONE => errType "rational: expected real"

  fun rationalize v =
    case V.valToReal v of
      SOME (V.Fix _) => NumOk v
    | SOME (V.Big _) => NumOk v
    | SOME (V.Ratio _) => NumOk v
    | SOME (V.SingleFloat f) =>
        (case Rational.fromRealExact f of
           NONE => errDom "rationalize: non-finite float"
         | SOME q =>
             let
               val lo = Real32.toLarge (Real32.nextAfter (Real32.fromLarge IEEEReal.TO_NEAREST f, Real32.negInf))
               val hi = Real32.toLarge (Real32.nextAfter (Real32.fromLarge IEEEReal.TO_NEAREST f, Real32.posInf))
               val eps =
                 case (Rational.fromRealExact lo, Rational.fromRealExact hi) of
                   (SOME qlo, SOME qhi) =>
                     let
                       val d1 = Rational.abs (Rational.- (q, qlo))
                       val d2 = Rational.abs (Rational.- (qhi, q))
                       val half = Rational.make (z1, z2)
                     in
                       Rational.* (Rational.min (d1, d2), half)
                     end
                 | _ => Rational.zero
             in
               case Rational.rationalizeExact (q, eps) of
                 SOME r => NumOk (V.ratToVal r)
               | NONE => NumOk (V.ratToVal q)
             end)
    | SOME (V.DoubleFloat f) =>
        (case Rational.fromRealExact f of
           NONE => errDom "rationalize: non-finite float"
         | SOME q =>
             let
               val lo = Real.nextAfter (f, Real.negInf)
               val hi = Real.nextAfter (f, Real.posInf)
               val eps =
                 case (Rational.fromRealExact lo, Rational.fromRealExact hi) of
                   (SOME qlo, SOME qhi) =>
                     let
                       val d1 = Rational.abs (Rational.- (q, qlo))
                       val d2 = Rational.abs (Rational.- (qhi, q))
                       val half = Rational.make (z1, z2)
                     in
                       Rational.* (Rational.min (d1, d2), half)
                     end
                 | _ => Rational.zero
             in
               case Rational.rationalizeExact (q, eps) of
                 SOME r => NumOk (V.ratToVal r)
               | NONE => NumOk (V.ratToVal q)
             end)
    | NONE => errType "rationalize: expected real"

  fun realpart v =
    case valToComp v of
      SOME (re, _) => NumOk (V.realToVal re)
    | NONE => errType "realpart: expected number"

  fun imagpart v =
    case valToComp v of
      SOME (_, im) =>
        (case (v, im) of
           (V.Complex _, _) => NumOk (V.realToVal im)
         | (V.SFloat _, _) => NumOk (V.SFloat 0.0)
         | (V.DFloat _, _) => NumOk (V.DFloat 0.0)
         | _ => NumOk (V.Fixnum 0))
    | NONE => errType "imagpart: expected number"

  fun complex (reVal, imOpt) =
    let
      val imVal = case imOpt of SOME v => v | NONE => V.Fixnum 0
    in
      case (V.valToReal reVal, V.valToReal imVal) of
        (SOME re, SOME im) => NumOk (V.makeComplex (re, im))
      | _ => errType "complex: expected real numbers"
    end

  fun floatConv (xVal, protoOpt) =
    case V.valToReal xVal of
      NONE => errType "float: expected real number"
    | SOME rx =>
        case protoOpt of
          NONE =>
            (case rx of
               V.DoubleFloat _ => NumOk xVal
             | _ => NumOk (V.SFloat (realToSingleFloat rx)))
        | SOME (V.SFloat _) => NumOk (V.SFloat (realToSingleFloat rx))
        | SOME (V.DFloat _) => NumOk (V.DFloat (realToDouble rx))
        | SOME _ => errType "float: prototype must be a float"

  (* ---- Complex elementary functions with CLHS §12.1.5.3 branch cuts ---- *)

  fun cexp ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.== (y, 0.0) then {re = Math.exp x, im = y}
    else
      let val r = Math.exp x in
        {re = r * Math.cos y, im = r * Math.sin y}
      end

  fun cln ({re = x, im = y} : Complex.t) : Complex.t =
    let
      val r =
        if (not (Real.isFinite x) andalso not (Real.isNan x))
           orelse (not (Real.isFinite y) andalso not (Real.isNan y)) then
          Real.posInf
        else if Real.isNan x orelse Real.isNan y then
          nanVal
        else
          let
            val ax = Real.abs x
            val ay = Real.abs y
            val m = Real.max (ax, ay)
            val n = Real.min (ax, ay)
          in
            if Real.== (m, 0.0) then Real.negInf
            else let val ratio = n / m in Math.ln m + 0.5 * Math.ln (1.0 + ratio * ratio) end
          end
      val theta = Math.atan2 (y, x)
    in
      {re = r, im = theta}
    end

  fun csqrt ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then
      {re = 0.0, im = Real.copySign (0.0, y)}
    else if (not (Real.isFinite y)) andalso (not (Real.isNan y)) then
      {re = Real.posInf, im = y}
    else if (not (Real.isFinite x)) andalso (not (Real.isNan x)) then
      if x < 0.0 then {re = 0.0, im = Real.copySign (Real.posInf, y)}
      else {re = Real.posInf, im = Real.copySign (0.0, y)}
    else
      let val r = Complex.abs {re = x, im = y} in
        if x >= 0.0 then
          let
            val u = Math.sqrt (0.5 * r + 0.5 * x)
            val v = if Real.== (u, 0.0) then Real.copySign (0.0, y) else y / (2.0 * u)
          in
            {re = u, im = v}
          end
        else
          let
            val vMag = Math.sqrt (0.5 * r - 0.5 * x)
            val v = Real.copySign (vMag, y)
            val u = if Real.== (vMag, 0.0) then 0.0 else Real.abs y / (2.0 * vMag)
          in
            {re = u, im = v}
          end
      end

  fun casin (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) andalso Real.abs x <= 1.0 then
      {re = Math.asin x, im = y}
    else
      let
        val w = Complex.asin z
        val imMag = Real.abs (#im w)
        val imSigned = if Real.signBit y then ~imMag else imMag
      in
        {re = #re w, im = imSigned}
      end

  fun cacos (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) andalso Real.abs x <= 1.0 then
      {re = Math.acos x, im = ~y}
    else
      let
        val w = Complex.acos z
        val imMag = Real.abs (#im w)
        val imSigned = if Real.signBit y then imMag else ~imMag
      in
        {re = #re w, im = imSigned}
      end

  fun catan (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) then
      {re = Math.atan x, im = y}
    else if Real.== (x, 0.0) andalso Real.abs y > 1.0 then
      let
        val rePart = Real.copySign (0.5 * Math.pi, x)
        val w = Complex.atan z
      in
        {re = rePart, im = #im w}
      end
    else
      Complex.atan z

  (* CLHS §12.1.5.3: asinh(z) = -i * asin(i * z) *)
  fun casinh ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) then
      let
        val ax = Real.abs x
        val r =
          if ax < 1.0e8 then Math.ln (ax + Math.sqrt (ax * ax + 1.0))
          else Math.ln ax + Math.ln 2.0
      in
        {re = if Real.signBit x then ~r else r, im = y}
      end
    else
      let
        val iz = {re = ~y, im = x}
        val w = casin iz
      in
        {re = #im w, im = ~(#re w)}
      end

  (* CLHS §12.1.5.3: acosh(z) = 2 * log(sqrt((z+1)/2) + sqrt((z-1)/2)) *)
  fun cacosh ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) andalso x >= 1.0 then
      {re = Math.ln (x + Math.sqrt (x * x - 1.0)), im = 0.0}
    else
      let
        val zp1 = csqrt {re = 0.5 * (x + 1.0), im = 0.5 * y}
        val zm1 = csqrt {re = 0.5 * (x - 1.0), im = 0.5 * y}
        val w = cln (Complex.add (zp1, zm1))
      in
        {re = 2.0 * #re w, im = 2.0 * #im w}
      end

  (* CLHS §12.1.5.3: atanh(z) = (log(1 + z) - log(1 - z)) / 2 *)
  fun catanh ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) andalso Real.abs x < 1.0 then
      {re = 0.5 * Math.ln ((1.0 + x) / (1.0 - x)), im = y}
    else
      let
        val l1 = cln {re = 1.0 + x, im = y}
        val l2 = cln {re = 1.0 - x, im = ~y}
        val d = Complex.sub (l1, l2)
      in
        {re = 0.5 * #re d, im = 0.5 * #im d}
      end

  fun isDoubleNum (v : V.cl_val) : bool =
    case v of
      V.DFloat _ => true
    | V.Complex (V.DoubleFloat _, _) => true
    | V.Complex (_, V.DoubleFloat _) => true
    | _ => false

  fun toFloatResult (re : real, im : real, forceComplex : bool, isDF : bool) : V.cl_val =
    if isDF then
      if not forceComplex andalso Real.== (im, 0.0) then V.DFloat re
      else V.Complex (V.DoubleFloat re, V.DoubleFloat im)
    else
      let
        val sre = V.realToSingle re
        val sim = V.realToSingle im
      in
        if not forceComplex andalso Real.== (sim, 0.0) then V.SFloat sre
        else V.Complex (V.SingleFloat sre, V.SingleFloat sim)
      end

  fun applyTranscendental (name : string, f : Complex.t -> Complex.t, v : V.cl_val) : V.cl_val num_res =
    case valToComp v of
      NONE => errType (name ^ ": expected number")
    | SOME (re, im) =>
        let
          val isDF = isDoubleNum v
          val z = f {re = realToDouble re, im = realToDouble im}
        in
          NumOk (toFloatResult (#re z, #im z, isComplex v, isDF))
        end

  fun exp v = applyTranscendental ("exp", cexp, v)
  fun sin v = applyTranscendental ("sin", Complex.sin, v)
  fun cos v = applyTranscendental ("cos", Complex.cos, v)
  fun tan v = applyTranscendental ("tan", Complex.tan, v)
  fun asin v = applyTranscendental ("asin", casin, v)
  fun acos v = applyTranscendental ("acos", cacos, v)
  fun atan1 v = applyTranscendental ("atan", catan, v)
  fun sinh v = applyTranscendental ("sinh", Complex.sinh, v)
  fun cosh v = applyTranscendental ("cosh", Complex.cosh, v)
  fun tanh v = applyTranscendental ("tanh", Complex.tanh, v)
  fun asinh v = applyTranscendental ("asinh", casinh, v)
  fun acosh v = applyTranscendental ("acosh", cacosh, v)
  fun atanh v = applyTranscendental ("atanh", catanh, v)

  fun atan2 (yVal, xVal) =
    case (V.valToReal yVal, V.valToReal xVal) of
      (SOME ry, SOME rx) =>
        let
          val isDF = isDoubleFloat yVal orelse isDoubleFloat xVal
          val r = Math.atan2 (realToDouble ry, realToDouble rx)
        in
          if isDF then NumOk (V.DFloat r)
          else NumOk (V.SFloat (V.realToSingle r))
        end
    | _ => errType "atan: expected real numbers"

  fun ln1 (v : V.cl_val) : V.cl_val num_res =
    case valToComp v of
      NONE => errType "log: expected number"
    | SOME (re, im) =>
        if isZeroReal re andalso isZeroReal im then errDiv "log: logarithm of zero"
        else
          let
            val isDF = isDoubleNum v
            val z = cln {re = realToDouble re, im = realToDouble im}
          in
            NumOk (toFloatResult (#re z, #im z, isComplex v, isDF))
          end

  fun ln (v, NONE) = ln1 v
    | ln (v, SOME base) =
        case (ln1 v, ln1 base) of
          (NumOk lv, NumOk lb) => divBin (lv, lb)
        | (NumErr e, _) => NumErr e
        | (_, NumErr e) => NumErr e

  fun isExactSquare (n : IntInf.int) : IntInf.int option =
    if IntInf.< (n, z0) then NONE
    else
      let val s = isqrtIntInf n in
        if IntInf.compare (IntInf.* (s, s), n) = EQUAL then SOME s else NONE
      end

  fun sqrt v =
    case v of
      V.Fixnum n =>
        if n >= 0 then
          (case isExactSquare (IntInf.fromInt n) of
             SOME s => NumOk (V.intInfToVal s)
           | NONE => NumOk (V.SFloat (V.realToSingle (Math.sqrt (Real.fromInt n)))))
        else
          let val r = Math.sqrt (Real.fromInt (~n)) in
            NumOk (V.Complex (V.SingleFloat 0.0, V.SingleFloat (V.realToSingle r)))
          end
    | V.Bignum z =>
        if IntInf.>= (z, z0) then
          (case isExactSquare z of
             SOME s => NumOk (V.intInfToVal s)
           | NONE => NumOk (V.SFloat (V.realToSingle (Math.sqrt (Rational.toReal (Rational.fromIntInf z))))))
        else
          let val r = Math.sqrt (Rational.toReal (Rational.fromIntInf (IntInf.~ z))) in
            NumOk (V.Complex (V.SingleFloat 0.0, V.SingleFloat (V.realToSingle r)))
          end
    | V.Rat q =>
        if Rational.sign q >= 0 then
          (case (isExactSquare (Rational.num q), isExactSquare (Rational.den q)) of
             (SOME sn, SOME sd) => NumOk (V.ratToVal (Rational.make (sn, sd)))
           | _ => NumOk (V.SFloat (V.realToSingle (Math.sqrt (Rational.toReal q)))))
        else
          let val r = Math.sqrt (~(Rational.toReal q)) in
            NumOk (V.Complex (V.SingleFloat 0.0, V.SingleFloat (V.realToSingle r)))
          end
    | V.SFloat f =>
        if Real.isNan f then NumOk (V.SFloat f)
        else if f >= 0.0 then NumOk (V.SFloat (V.realToSingle (Math.sqrt f)))
        else NumOk (V.Complex (V.SingleFloat 0.0, V.SingleFloat (V.realToSingle (Math.sqrt (~f)))))
    | V.DFloat f =>
        if Real.isNan f then NumOk (V.DFloat f)
        else if f >= 0.0 then NumOk (V.DFloat (Math.sqrt f))
        else NumOk (V.Complex (V.DoubleFloat 0.0, V.DoubleFloat (Math.sqrt (~f))))
    | V.Complex (re, im) =>
        let
          val isDF = isDoubleNum v
          val z = csqrt {re = realToDouble re, im = realToDouble im}
        in
          NumOk (toFloatResult (#re z, #im z, true, isDF))
        end
    | _ => errType "sqrt: expected number"

  fun powCompExact (re : V.cl_real, im : V.cl_real, n : IntInf.int) : V.cl_val num_res =
    let
      val neg = IntInf.< (n, z0)
      val absN = IntInf.abs n
      fun mulC ((r1, i1), (r2, i2)) =
        (subRN (mulRN (r1, r2), mulRN (i1, i2)), addRN (mulRN (r1, i2), mulRN (i1, r2)))
      fun loop (b, k, acc) =
        if IntInf.compare (k, z0) = EQUAL then acc
        else
          let
            val acc' =
              if IntInf.compare (IntInf.rem (k, z2), z1) = EQUAL then mulC (acc, b)
              else acc
          in
            if IntInf.compare (k, z1) = EQUAL then acc'
            else loop (mulC (b, b), IntInf.quot (k, z2), acc')
          end
      val (rr, ri) = loop ((re, im), absN, (V.Fix 1, V.Fix 0))
      val res = V.makeComplex (rr, ri)
    in
      if neg then divBin (V.Fixnum 1, res) else NumOk res
    end

  fun expt (a, b) =
    case (valToComp a, valToComp b) of
      (SOME (r1, i1), SOME (r2, i2)) =>
        let
          val exactA = isExactReal r1 andalso isExactReal i1
          val exactB = isExactReal r2 andalso isExactReal i2
          val isDF = isDoubleNum a orelse isDoubleNum b
          val isComp = isComplex a orelse isComplex b
        in
          if isZeroReal r2 andalso isZeroReal i2 then
            if exactA andalso exactB then NumOk (V.Fixnum 1)
            else if isComp then
              if isDF then NumOk (V.Complex (V.DoubleFloat 1.0, V.DoubleFloat 0.0))
              else NumOk (V.Complex (V.SingleFloat 1.0, V.SingleFloat 0.0))
            else if isDF then NumOk (V.DFloat 1.0)
            else NumOk (V.SFloat 1.0)
          else if exactA andalso exactB andalso isExactZeroReal i2 andalso
                  (case r2 of V.Fix _ => true | V.Big _ => true | _ => false) then
            let
              val e = case r2 of V.Fix n => IntInf.fromInt n | V.Big z => z | _ => z0
            in
              if isExactZeroReal i1 then
                (let
                   val qa = valOf (realToRat r1)
                   val ei = IntInf.toInt e handle Overflow => raise Domain
                 in
                   NumOk (V.ratToVal (Rational.pow (qa, ei)))
                 end handle Rational.DivByZero => errDiv "expt: zero to negative power"
                          | Domain => errDom "expt: exponent too large")
              else
                powCompExact (r1, i1, e)
            end
          else if isZeroReal r1 andalso isZeroReal i1 then
            if compareReal (r2, V.Fix 0) = SOME GREATER then
              if exactA andalso exactB then NumOk (V.Fixnum 0)
              else if isComp then
                if isDF then NumOk (V.Complex (V.DoubleFloat 0.0, V.DoubleFloat 0.0))
                else NumOk (V.Complex (V.SingleFloat 0.0, V.SingleFloat 0.0))
              else if isDF then NumOk (V.DFloat 0.0)
              else NumOk (V.SFloat 0.0)
            else
              errDiv "expt: zero to non-positive power"
          else
            let
              val z1c = {re = realToDouble r1, im = realToDouble i1}
              val z2c = {re = realToDouble r2, im = realToDouble i2}
              val w = cexp (Complex.mul (z2c, cln z1c))
              val forceC = isComplex a orelse isComplex b orelse not (Real.== (#im w, 0.0))
            in
              if isExactZeroReal i1 andalso isExactZeroReal i2 andalso Real.>= (#re z1c, 0.0) then
                let val p = Math.pow (#re z1c, #re z2c) in
                  if isDF then NumOk (V.DFloat p) else NumOk (V.SFloat (V.realToSingle p))
                end
              else
                NumOk (toFloatResult (#re w, #im w, forceC, isDF))
            end
        end
    | _ => errType "expt: expected numbers"

  (* ---- Bitwise & byte-specifier operations ---- *)

  fun boole (opCode : int, a : V.cl_val, b : V.cl_val) : V.cl_val num_res =
    case (V.valToIntInf a, V.valToIntInf b) of
      (SOME za, SOME zb) =>
        (let
          val res =
            case opCode of
              0 => z0                                           (* BOOLE-CLR *)
            | 1 => zM1                                          (* BOOLE-SET *)
            | 2 => za                                           (* BOOLE-1 *)
            | 3 => zb                                           (* BOOLE-2 *)
            | 4 => IntInf.notb za                               (* BOOLE-C1 *)
            | 5 => IntInf.notb zb                               (* BOOLE-C2 *)
            | 6 => IntInf.andb (za, zb)                         (* BOOLE-AND *)
            | 7 => IntInf.orb (za, zb)                          (* BOOLE-IOR *)
            | 8 => IntInf.xorb (za, zb)                         (* BOOLE-XOR *)
            | 9 => IntInf.notb (IntInf.xorb (za, zb))           (* BOOLE-EQV *)
            | 10 => IntInf.notb (IntInf.andb (za, zb))          (* BOOLE-NAND *)
            | 11 => IntInf.notb (IntInf.orb (za, zb))           (* BOOLE-NOR *)
            | 12 => IntInf.andb (IntInf.notb za, zb)            (* BOOLE-ANDC1 *)
            | 13 => IntInf.andb (za, IntInf.notb zb)            (* BOOLE-ANDC2 *)
            | 14 => IntInf.orb (IntInf.notb za, zb)             (* BOOLE-ORC1 *)
            | 15 => IntInf.orb (za, IntInf.notb zb)             (* BOOLE-ORC2 *)
            | _ => raise Domain
        in
          NumOk (V.intInfToVal res)
        end handle Domain => errDom "boole: invalid op code (expected 0..15)")
    | _ => errType "boole: expected integers"

  fun ash (nVal, cntVal) =
    case (V.valToIntInf nVal, V.valToIntInf cntVal) of
      (SOME n, SOME cnt) =>
        if IntInf.compare (n, z0) = EQUAL then NumOk (V.Fixnum 0)
        else
          (let
             val sh = IntInf.toInt cnt
           in
             if sh >= 0 then NumOk (V.intInfToVal (IntInf.<< (n, Word.fromInt sh)))
             else NumOk (V.intInfToVal (IntInf.~>> (n, Word.fromInt (~sh))))
           end handle Overflow =>
             if IntInf.< (cnt, z0) then
               NumOk (V.Fixnum (if IntInf.< (n, z0) then ~1 else 0))
             else
               errDom "ash: shift count overflow")
    | _ => errType "ash: expected integers"

  fun foldBitwise (init : IntInf.int, f : IntInf.int * IntInf.int -> IntInf.int, name : string, xs : V.cl_val list) =
    let
      fun loop (acc, []) = NumOk (V.intInfToVal acc)
        | loop (acc, x :: rest) =
            case V.valToIntInf x of
              SOME z => loop (f (acc, z), rest)
            | NONE => errType (name ^ ": expected integer")
    in
      loop (init, xs)
    end

  fun logand xs = foldBitwise (zM1, IntInf.andb, "logand", xs)
  fun logior xs = foldBitwise (z0, IntInf.orb, "logior", xs)
  fun logxor xs = foldBitwise (z0, IntInf.xorb, "logxor", xs)
  fun logeqv xs = foldBitwise (zM1, fn (a, b) => IntInf.notb (IntInf.xorb (a, b)), "logeqv", xs)

  fun binBit (f : IntInf.int * IntInf.int -> IntInf.int, name : string, a : V.cl_val, b : V.cl_val) =
    case (V.valToIntInf a, V.valToIntInf b) of
      (SOME za, SOME zb) => NumOk (V.intInfToVal (f (za, zb)))
    | _ => errType (name ^ ": expected integers")

  fun lognand (a, b) = binBit (fn (x, y) => IntInf.notb (IntInf.andb (x, y)), "lognand", a, b)
  fun lognor (a, b) = binBit (fn (x, y) => IntInf.notb (IntInf.orb (x, y)), "lognor", a, b)
  fun logandc1 (a, b) = binBit (fn (x, y) => IntInf.andb (IntInf.notb x, y), "logandc1", a, b)
  fun logandc2 (a, b) = binBit (fn (x, y) => IntInf.andb (x, IntInf.notb y), "logandc2", a, b)
  fun logorc1 (a, b) = binBit (fn (x, y) => IntInf.orb (IntInf.notb x, y), "logorc1", a, b)
  fun logorc2 (a, b) = binBit (fn (x, y) => IntInf.orb (x, IntInf.notb y), "logorc2", a, b)

  fun lognot v =
    case V.valToIntInf v of
      SOME z => NumOk (V.intInfToVal (IntInf.notb z))
    | NONE => errType "lognot: expected integer"

  fun logtest (a, b) =
    case (V.valToIntInf a, V.valToIntInf b) of
      (SOME za, SOME zb) => NumOk (IntInf.compare (IntInf.andb (za, zb), z0) <> EQUAL)
    | _ => errType "logtest: expected integers"

  fun logbitp (idxVal, nVal) =
    case (V.valToIntInf idxVal, V.valToIntInf nVal) of
      (SOME idx, SOME n) =>
        if IntInf.< (idx, z0) then errDom "logbitp: negative bit index"
        else
          (let val i = IntInf.toInt idx in
             NumOk (IntInf.compare (IntInf.andb (IntInf.~>> (n, Word.fromInt i), z1), z0) <> EQUAL)
           end handle Overflow => NumOk (IntInf.< (n, z0)))
    | _ => errType "logbitp: expected integers"

  fun popCountPos (z : IntInf.int) : int =
    let
      fun lp (x, acc) =
        if IntInf.compare (x, z0) = EQUAL then acc
        else lp (IntInf.~>> (x, 0w1), acc + (if IntInf.compare (IntInf.andb (x, z1), z0) <> EQUAL then 1 else 0))
    in
      lp (z, 0)
    end

  fun logcount v =
    case V.valToIntInf v of
      SOME z =>
        let val norm = if IntInf.< (z, z0) then IntInf.notb z else z in
          NumOk (V.Fixnum (popCountPos norm))
        end
    | NONE => errType "logcount: expected integer"

  fun integerLength v =
    case V.valToIntInf v of
      SOME z =>
        let
          val norm = if IntInf.< (z, z0) then IntInf.notb z else z
          val len =
            if IntInf.compare (norm, z0) = EQUAL then 0
            else IntInf.log2 norm + 1
        in
          NumOk (V.Fixnum len)
        end
    | NONE => errType "integer-length: expected integer"

  fun byteMask (size : int) : IntInf.int =
    if size <= 0 then z0
    else IntInf.- (IntInf.<< (z1, Word.fromInt size), z1)

  fun ldb (size, pos, nVal) =
    if size < 0 orelse pos < 0 then errDom "ldb: negative byte size or position"
    else
      case V.valToIntInf nVal of
        SOME n =>
          let
            val shifted = IntInf.~>> (n, Word.fromInt pos)
          in
            NumOk (V.intInfToVal (IntInf.andb (shifted, byteMask size)))
          end
      | NONE => errType "ldb: expected integer"

  fun ldbTest (size, pos, nVal) =
    case ldb (size, pos, nVal) of
      NumOk (V.Fixnum 0) => NumOk false
    | NumOk _ => NumOk true
    | NumErr e => NumErr e

  fun maskField (size, pos, nVal) =
    if size < 0 orelse pos < 0 then errDom "mask-field: negative byte size or position"
    else
      case V.valToIntInf nVal of
        SOME n =>
          let
            val mask = IntInf.<< (byteMask size, Word.fromInt pos)
          in
            NumOk (V.intInfToVal (IntInf.andb (n, mask)))
          end
      | NONE => errType "mask-field: expected integer"

  fun dpb (newByteVal, size, pos, nVal) =
    if size < 0 orelse pos < 0 then errDom "dpb: negative byte size or position"
    else
      case (V.valToIntInf newByteVal, V.valToIntInf nVal) of
        (SOME nb, SOME n) =>
          let
            val m = byteMask size
            val fieldMask = IntInf.<< (m, Word.fromInt pos)
            val fieldVal = IntInf.<< (IntInf.andb (nb, m), Word.fromInt pos)
          in
            NumOk (V.intInfToVal (IntInf.orb (IntInf.andb (n, IntInf.notb fieldMask), fieldVal)))
          end
      | _ => errType "dpb: expected integers"

  fun depositField (newByteVal, size, pos, nVal) =
    if size < 0 orelse pos < 0 then errDom "deposit-field: negative byte size or position"
    else
      case (V.valToIntInf newByteVal, V.valToIntInf nVal) of
        (SOME nb, SOME n) =>
          let
            val fieldMask = IntInf.<< (byteMask size, Word.fromInt pos)
          in
            NumOk (V.intInfToVal (IntInf.orb (IntInf.andb (n, IntInf.notb fieldMask), IntInf.andb (nb, fieldMask))))
          end
      | _ => errType "deposit-field: expected integers"

  (* ---- Float inspection ---- *)

  fun decodeFloat (v : V.cl_val) =
    let
      fun decode (f : real, wrap : real -> V.cl_val) =
        if not (Real.isFinite f) then errDom "decode-float: non-finite float"
        else
          let
            val sgn = if Real.signBit f then ~1.0 else 1.0
          in
            if Real.== (f, 0.0) then
              NumOk (wrap 0.0, V.Fixnum 0, wrap sgn)
            else
              let val {man, exp} = Real.toManExp (Real.abs f) in
                NumOk (wrap man, V.Fixnum exp, wrap sgn)
              end
          end
    in
      case v of
        V.SFloat f => decode (f, V.SFloat)
      | V.DFloat f => decode (f, V.DFloat)
      | _ => errType "decode-float: expected float"
    end

  fun integerDecodeFloat (v : V.cl_val) =
    let
      fun decode (f : real, prec : int) =
        if not (Real.isFinite f) then errDom "integer-decode-float: non-finite float"
        else
          let
            val sgn = if Real.signBit f then ~1 else 1
          in
            if Real.== (f, 0.0) then
              NumOk (V.Fixnum 0, V.Fixnum 0, V.Fixnum sgn)
            else
              let
                val {man, exp} = Real.toManExp (Real.abs f)
                val scaled = Real.fromManExp {man = man, exp = prec}
                val mantInt = Real.toLargeInt IEEEReal.TO_NEAREST scaled
              in
                NumOk (V.intInfToVal mantInt, V.Fixnum (exp - prec), V.Fixnum sgn)
              end
          end
    in
      case v of
        V.SFloat f => decode (f, 24)
      | V.DFloat f => decode (f, 53)
      | _ => errType "integer-decode-float: expected float"
    end

  fun scaleFloat (fVal, kVal) =
    case V.valToIntInf kVal of
      NONE => errType "scale-float: expected integer exponent"
    | SOME kz =>
        let val k = IntInf.toInt kz handle Overflow => if IntInf.< (kz, z0) then ~10000 else 10000 in
          case fVal of
            V.SFloat f => NumOk (V.SFloat (V.realToSingle (Real.fromManExp {man = f, exp = k})))
          | V.DFloat f => NumOk (V.DFloat (Real.fromManExp {man = f, exp = k}))
          | _ => errType "scale-float: expected float"
        end

  fun floatRadix v =
    if isFloat v then NumOk (V.Fixnum 2)
    else errType "float-radix: expected float"

  fun floatSign (f1, f2Opt) =
    let
      fun signOf (V.SFloat f) = SOME (Real.signBit f, true)
        | signOf (V.DFloat f) = SOME (Real.signBit f, false)
        | signOf _ = NONE
    in
      case signOf f1 of
        NONE => errType "float-sign: expected float"
      | SOME (neg1, isSF1) =>
          case f2Opt of
            NONE =>
              let val mag = if neg1 then ~1.0 else 1.0 in
                NumOk (if isSF1 then V.SFloat mag else V.DFloat mag)
              end
          | SOME f2 =>
              case f2 of
                V.SFloat x2 => NumOk (V.SFloat (Real.copySign (x2, if neg1 then ~1.0 else 1.0)))
              | V.DFloat x2 => NumOk (V.DFloat (Real.copySign (x2, if neg1 then ~1.0 else 1.0)))
              | _ => errType "float-sign: expected float second argument"
    end

  fun floatDigits (V.SFloat _) = NumOk (V.Fixnum 24)
    | floatDigits (V.DFloat _) = NumOk (V.Fixnum 53)
    | floatDigits _ = errType "float-digits: expected float"

  fun floatPrecision v =
    case v of
      V.SFloat f =>
        if Real.== (f, 0.0) then NumOk (V.Fixnum 0)
        else if not (Real.isFinite f) orelse Real32.isNormal (Real32.fromLarge IEEEReal.TO_NEAREST f) then
          NumOk (V.Fixnum 24)
        else
          let val {exp, ...} = Real.toManExp (Real.abs f) in
            NumOk (V.Fixnum (Int.max (1, 24 + (exp + 125))))
          end
    | V.DFloat f =>
        if Real.== (f, 0.0) then NumOk (V.Fixnum 0)
        else if not (Real.isFinite f) orelse Real.isNormal f then
          NumOk (V.Fixnum 53)
        else
          let val {exp, ...} = Real.toManExp (Real.abs f) in
            NumOk (V.Fixnum (Int.max (1, 53 + (exp + 1021))))
          end
    | _ => errType "float-precision: expected float"

  (* ---- Random state & random ---- *)

  val defaultRandomState : V.cl_val = V.RandomState (ref (Random.fromSeed 0wx123456789ABCDEF1))

  fun makeRandomState argOpt =
    case argOpt of
      NONE =>
        (case defaultRandomState of
           V.RandomState r => NumOk (V.RandomState (ref (!r)))
         | _ => errType "make-random-state: internal error")
    | SOME V.Nil =>
        (case defaultRandomState of
           V.RandomState r => NumOk (V.RandomState (ref (!r)))
         | _ => errType "make-random-state: internal error")
    | SOME (V.RandomState r) => NumOk (V.RandomState (ref (!r)))
    | SOME v =>
        if ClVal.isTruthy v andalso V.valTag v = V.valTag V.tVal andalso
           (case V.resolveSym v of SOME s => ClSym.isT s | NONE => false) then
          NumOk (V.RandomState (ref (Random.fromEntropy ())))
        else
          errType "make-random-state: expected NIL, T, or random-state"

  fun random (limitVal, stateOpt) =
    let
      val stateRef =
        case stateOpt of
          NONE =>
            (case defaultRandomState of
               V.RandomState r => r
             | _ => raise Fail "defaultRandomState")
        | SOME (V.RandomState r) => r
        | SOME _ => raise Domain
    in
      case limitVal of
        V.Fixnum n =>
          if n <= 0 then errDom "random: limit must be positive"
          else
            let val (w, g') = Random.below (Word64.fromInt n) (!stateRef) in
              stateRef := g';
              NumOk (V.Fixnum (Word64.toInt w))
            end
      | V.Bignum z =>
          if IntInf.<= (z, z0) then errDom "random: limit must be positive"
          else
            let
              val bits = IntInf.log2 z + 64
              fun drawBits (k, acc, g) =
                if k <= 0 then (acc, g)
                else
                  let
                    val (w, g') = Random.word64 g
                    val wi = Word64.toLargeInt w
                  in
                    drawBits (k - 64, IntInf.+ (IntInf.<< (acc, 0w64), wi), g')
                  end
              val (raw, g') = drawBits (bits, z0, !stateRef)
              val () = stateRef := g'
            in
              NumOk (V.intInfToVal (IntInf.rem (raw, z)))
            end
      | V.SFloat f =>
          if not (Real.isFinite f) orelse f <= 0.0 then errDom "random: limit must be positive"
          else
            let val (u, g') = Random.real (!stateRef) in
              stateRef := g';
              NumOk (V.SFloat (V.realToSingle (u * f)))
            end
      | V.DFloat f =>
          if not (Real.isFinite f) orelse f <= 0.0 then errDom "random: limit must be positive"
          else
            let val (u, g') = Random.real (!stateRef) in
              stateRef := g';
              NumOk (V.DFloat (u * f))
            end
      | _ => errType "random: expected positive integer or float"
    end handle Domain => errType "random: expected random-state"

  (* ---- Float formatting ---- *)

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n)) else Int.toString n

  fun formatReal (isSingle : bool, r : real) : string =
    if Real.isNan r then
      "#<NAN>"
    else if not (Real.isFinite r) then
      if Real.signBit r then "#<-INF>" else "#<+INF>"
    else if Real.== (r, 0.0) then
      let val base = if Real.signBit r then "-0.0" else "0.0" in
        if isSingle then base else base ^ "d0"
      end
    else
      let
        val {digits, exp, sign, ...} =
          if isSingle then Real32.toDecimal (Real32.fromLarge IEEEReal.TO_NEAREST r)
          else Real.toDecimal r
        val sgn = if sign then "-" else ""
        fun zeros k = if k <= 0 then "" else String.implode (List.tabulate (k, fn _ => #"0"))
        fun dsStr ds = String.implode (List.map (fn d => Char.chr (48 + d)) ds)
        val body =
          case digits of
            [] => sgn ^ "0.0"
          | d0 :: rest =>
              let val len = List.length digits in
                if exp >= 1 andalso exp <= 7 then
                  if len <= exp then sgn ^ dsStr digits ^ zeros (exp - len) ^ ".0"
                  else sgn ^ dsStr (List.take (digits, exp)) ^ "." ^ dsStr (List.drop (digits, exp))
                else if exp >= ~2 andalso exp <= 0 then
                  sgn ^ "0." ^ zeros (~exp) ^ dsStr digits
                else
                  sgn ^ String.str (Char.chr (48 + d0)) ^ "."
                  ^ (if List.null rest then "0" else dsStr rest)
                  ^ (if isSingle then "e" else "d") ^ fmtInt (exp - 1)
              end
      in
        if isSingle then body
        else if CharVector.exists (fn c => c = #"d" orelse c = #"D") body then body
        else body ^ "d0"
      end
end
