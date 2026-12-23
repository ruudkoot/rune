(* ISO/IEC 13211-1 Clause 9, TC2, and opt-in rational arithmetic evaluator
   (pl_arith_sig.sml).

   Implements: PL_ARITH *)
structure PlArith : PL_ARITH =
struct
  datatype arith_val =
      AInt of IntInf.int
    | AFloat of real
    | ARat of Rational.t

  type config = {
    rationals : bool,
    preferRationals : bool
  }

  exception IsoError of PlTerm.term

  val strictIsoConfig : config = {rationals = false, preferRationals = false}
  val rationalConfig : config = {rationals = true, preferRationals = true}

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val zm1 = IntInf.fromInt ~1
  val z2 = IntInf.fromInt 2
  val halfRat = Rational.make (z1, z2)

  (* ---- ISO error term builders ---- *)

  fun atom (st : PlTerm.state, name : string) : PlTerm.term =
    PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, name))

  fun str1 (st : PlTerm.state, name : string, a1 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 1)
    in
      PlTerm.Str1 (fid, a1)
    end

  fun str2 (st : PlTerm.state, name : string, a1 : PlTerm.term, a2 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 2)
    in
      PlTerm.Str2 (fid, a1, a2)
    end

  fun makeError (st : PlTerm.state, err : PlTerm.term, ctx : string) : PlTerm.term =
    str2 (st, "error", err, atom (st, ctx))

  fun errInst (st : PlTerm.state, ctx : string) : 'a =
    raise IsoError (makeError (st, atom (st, "instantiation_error"), ctx))

  fun errType (st : PlTerm.state, expected : string, culprit : PlTerm.term, ctx : string) : 'a =
    raise IsoError (makeError (st, str2 (st, "type_error", atom (st, expected), culprit), ctx))

  fun errEval (st : PlTerm.state, kind : string, ctx : string) : 'a =
    raise IsoError (makeError (st, str1 (st, "evaluation_error", atom (st, kind)), ctx))

  fun errResource (st : PlTerm.state, kind : string, ctx : string) : 'a =
    raise IsoError (makeError (st, str1 (st, "resource_error", atom (st, kind)), ctx))

  fun errNotEvaluable (st : PlTerm.state, name : string, arity : int, ctx : string) : 'a =
    let
      val pi = str2 (st, "/", atom (st, name), PlTerm.fromInt arity)
    in
      errType (st, "evaluable", pi, ctx)
    end

  (* ---- Value normalization and conversions ---- *)

  fun normRat (r : Rational.t) : arith_val =
    if Rational.isInt r then AInt (Rational.num r) else ARat r

  fun toTerm (AInt z) = PlTerm.fromIntInf z
    | toTerm (AFloat r) = PlTerm.Float r
    | toTerm (ARat q) =
        if Rational.isInt q then PlTerm.fromIntInf (Rational.num q)
        else PlTerm.Rat (Rational.num q, Rational.den q)

  fun checkReal (st : PlTerm.state, ctx : string, r : real) : real =
    if Real.isNan r then errEval (st, "undefined", ctx)
    else if not (Real.isFinite r) then errEval (st, "float_overflow", ctx)
    else r

  fun intInfToReal (st : PlTerm.state, ctx : string, z : IntInf.int) : real =
    checkReal (st, ctx, Rational.toReal (Rational.fromIntInf z))

  fun valToReal (st : PlTerm.state, ctx : string, v : arith_val) : real =
    case v of
      AFloat r => checkReal (st, ctx, r)
    | AInt z => intInfToReal (st, ctx, z)
    | ARat q => checkReal (st, ctx, Rational.toReal q)

  fun valToRat (st : PlTerm.state, ctx : string, v : arith_val) : Rational.t =
    case v of
      AInt z => Rational.fromIntInf z
    | ARat q => q
    | AFloat r => errType (st, "rational", PlTerm.Float r, ctx)

  fun expectInt (st : PlTerm.state, ctx : string, v : arith_val) : IntInf.int =
    case v of
      AInt z => z
    | other => errType (st, "integer", toTerm other, ctx)

  fun expectFloat (st : PlTerm.state, ctx : string, v : arith_val) : real =
    case v of
      AFloat r => checkReal (st, ctx, r)
    | other => errType (st, "float", toTerm other, ctx)

  fun isZeroVal (AInt z) = z = z0
    | isZeroVal (AFloat r) = Real.== (r, 0.0)
    | isZeroVal (ARat q) = Rational.isZero q

  (* ---- Exact comparison across IntInf, Rational, and IEEE-754 real ---- *)

  fun compareRealRat (r : real, q : Rational.t) : order =
    case Rational.fromRealExact r of
      SOME rq => Rational.compare (rq, q)
    | NONE =>
        if Real.isNan r then EQUAL
        else if r < 0.0 then LESS
        else GREATER

  fun invertOrder LESS = GREATER
    | invertOrder EQUAL = EQUAL
    | invertOrder GREATER = LESS

  fun compareVals (v1 : arith_val, v2 : arith_val) : order =
    case (v1, v2) of
      (AInt a, AInt b) => IntInf.compare (a, b)
    | (ARat a, ARat b) => Rational.compare (a, b)
    | (AInt a, ARat b) => Rational.compare (Rational.fromIntInf a, b)
    | (ARat a, AInt b) => Rational.compare (a, Rational.fromIntInf b)
    | (AFloat a, AFloat b) => Real.compare (a, b)
    | (AFloat a, AInt b) => compareRealRat (a, Rational.fromIntInf b)
    | (AInt a, AFloat b) => invertOrder (compareRealRat (b, Rational.fromIntInf a))
    | (AFloat a, ARat b) => compareRealRat (a, b)
    | (ARat a, AFloat b) => invertOrder (compareRealRat (b, a))

  (* ---- Bitwise shift helpers (unbounded two's complement) ---- *)

  (* Bound shift counts so absurd shifts like 1 << (10^20) raise a clean ISO
     error rather than exhausting VM memory. *)
  val maxShiftBits : IntInf.int = IntInf.fromInt 1048576

  fun shiftLeft (st : PlTerm.state, ctx : string, x : IntInf.int, s : IntInf.int) : IntInf.int =
    if x = z0 orelse s = z0 then x
    else if IntInf.< (s, z0) then shiftRight (st, ctx, x, IntInf.~ s)
    else if IntInf.> (s, maxShiftBits) then errEval (st, "int_overflow", ctx)
    else
      let
        val w = Word.fromInt (IntInf.toInt s)
      in
        IntInf.<< (x, w)
        handle Overflow => errEval (st, "int_overflow", ctx)
             | Size => errResource (st, "memory", ctx)
      end

  and shiftRight (st : PlTerm.state, ctx : string, x : IntInf.int, s : IntInf.int) : IntInf.int =
    if x = z0 orelse s = z0 then x
    else if IntInf.< (s, z0) then shiftLeft (st, ctx, x, IntInf.~ s)
    else if IntInf.> (s, maxShiftBits) then
      if IntInf.< (x, z0) then zm1 else z0
    else
      let
        val w = Word.fromInt (IntInf.toInt s)
      in
        IntInf.~>> (x, w)
      end

  (* ---- Power helpers ---- *)

  fun evalFloatPow (st : PlTerm.state, ctx : string, x : real, y : real) : arith_val =
    if Real.== (y, 0.0) then AFloat 1.0
    else if Real.== (x, 0.0) andalso y < 0.0 then errEval (st, "undefined", ctx)
    else
      let
        val res = Math.pow (x, y)
      in
        AFloat (checkReal (st, ctx, res))
      end

  fun evalIntNonNegPow (st : PlTerm.state, ctx : string, x : IntInf.int, y : IntInf.int) : IntInf.int =
    if y = z0 then z1
    else if x = z0 then z0
    else if x = z1 then z1
    else if x = zm1 then (if IntInf.rem (y, z2) = z0 then z1 else zm1)
    else if IntInf.> (y, maxShiftBits) then errEval (st, "int_overflow", ctx)
    else
      let
        val e = IntInf.toInt y
      in
        IntInf.pow (x, e)
        handle Overflow => errEval (st, "int_overflow", ctx)
             | Size => errResource (st, "memory", ctx)
      end

  fun evalRatIntPow (st : PlTerm.state, ctx : string, r : Rational.t, y : IntInf.int) : arith_val =
    if y = z0 then AInt z1
    else if Rational.isZero r then
      if IntInf.< (y, z0) then errEval (st, "undefined", ctx)
      else AInt z0
    else if Rational.isInt r andalso Rational.num r = z1 then AInt z1
    else if Rational.isInt r andalso Rational.num r = zm1 then
      AInt (if IntInf.rem (y, z2) = z0 then z1 else zm1)
    else if IntInf.> (IntInf.abs y, maxShiftBits) then errEval (st, "int_overflow", ctx)
    else
      let
        val e = IntInf.toInt y
      in
        normRat (Rational.pow (r, e))
        handle Rational.DivByZero => errEval (st, "undefined", ctx)
             | Overflow => errEval (st, "int_overflow", ctx)
             | Size => errResource (st, "memory", ctx)
      end

  (* ---- Rounding helpers (exact via Rational.fromRealExact) ---- *)

  fun exactRatOfReal (st : PlTerm.state, ctx : string, r : real) : Rational.t =
    case Rational.fromRealExact r of
      SOME q => q
    | NONE => errEval (st, if Real.isNan r then "undefined" else "float_overflow", ctx)

  (* Strict ISO 9.1.6: round(X) = floor(X + 0.5), without float double-rounding. *)
  fun roundRatIso (q : Rational.t) : IntInf.int =
    Rational.floor (Rational.+ (q, halfRat))

  fun evalRounding (st : PlTerm.state, cfg : config, ctx : string,
                    fRat : Rational.t -> IntInf.int, v : arith_val) : arith_val =
    case v of
      AFloat r => AInt (fRat (exactRatOfReal (st, ctx, checkReal (st, ctx, r))))
    | ARat q =>
        if #rationals cfg then AInt (fRat q)
        else errType (st, "float", toTerm v, ctx)
    | AInt z =>
        if #rationals cfg then AInt z
        else errType (st, "float", PlTerm.fromIntInf z, ctx)

  (* ---- Binary arithmetic dispatch ---- *)

  fun evalAddSubMul (st : PlTerm.state, ctx : string,
                     intOp : IntInf.int * IntInf.int -> IntInf.int,
                     ratOp : Rational.t * Rational.t -> Rational.t,
                     realOp : real * real -> real,
                     v1 : arith_val, v2 : arith_val) : arith_val =
    case (v1, v2) of
      (AInt a, AInt b) => AInt (intOp (a, b))
    | (ARat a, ARat b) => normRat (ratOp (a, b))
    | (AInt a, ARat b) => normRat (ratOp (Rational.fromIntInf a, b))
    | (ARat a, AInt b) => normRat (ratOp (a, Rational.fromIntInf b))
    | _ =>
        let
          val x = valToReal (st, ctx, v1)
          val y = valToReal (st, ctx, v2)
        in
          AFloat (checkReal (st, ctx, realOp (x, y)))
        end

  fun evalDiv (st : PlTerm.state, cfg : config, v1 : arith_val, v2 : arith_val) : arith_val =
    if isZeroVal v2 then errEval (st, "zero_divisor", "//2")
    else if #preferRationals cfg then
      case (v1, v2) of
        (AInt a, AInt b) => normRat (Rational.make (a, b))
      | (ARat a, ARat b) => normRat (Rational./ (a, b))
      | (AInt a, ARat b) => normRat (Rational./ (Rational.fromIntInf a, b))
      | (ARat a, AInt b) => normRat (Rational./ (a, Rational.fromIntInf b))
      | _ =>
          let
            val x = valToReal (st, "//2", v1)
            val y = valToReal (st, "//2", v2)
          in
            AFloat (checkReal (st, "//2", Real./ (x, y)))
          end
    else
      case (v1, v2) of
        (* Exact rational reduction before converting to binary64 avoids spurious
           overflow when dividing two bignums whose quotient is finite. *)
        (AInt a, AInt b) => AFloat (checkReal (st, "//2", Rational.toReal (Rational.make (a, b))))
      | (ARat a, ARat b) => normRat (Rational./ (a, b))
      | (AInt a, ARat b) => normRat (Rational./ (Rational.fromIntInf a, b))
      | (ARat a, AInt b) => normRat (Rational./ (a, Rational.fromIntInf b))
      | _ =>
          let
            val x = valToReal (st, "//2", v1)
            val y = valToReal (st, "//2", v2)
          in
            AFloat (checkReal (st, "//2", Real./ (x, y)))
          end

  (* ---- Rationalize tolerance (half ULP of binary64) ---- *)

  fun halfUlp (r : real) : real =
    let
      val ar = Real.abs r
    in
      if Real.== (ar, 0.0) then 0.0
      else
        let
          val next = Real.nextAfter (ar, Real.posInf)
          val diff = next - ar
        in
          if Real.isFinite diff andalso diff > 0.0 then diff * 0.5
          else Real.minPos
        end
    end

  (* ---- Main expression evaluator ---- *)

  fun eval (st : PlTerm.state, cfg : config, t : PlTerm.term) : arith_val =
    case PlTerm.deref t of
      PlTerm.Var _ => errInst (st, "is/2")
    | PlTerm.Fix n => AInt (IntInf.fromInt n)
    | PlTerm.Int z => AInt z
    | PlTerm.Float r => AFloat (checkReal (st, "is/2", r))
    | PlTerm.Rat (p, q) =>
        if #rationals cfg then
          (normRat (Rational.make (p, q))
           handle Rational.DivByZero => errEval (st, "zero_divisor", "is/2"))
        else
          errType (st, "evaluable", PlTerm.Rat (p, q), "is/2")
    | PlTerm.Atom aid =>
        let
          val name = PlTerm.atomName (PlTerm.atoms st, aid)
        in
          if name = "pi" then AFloat Math.pi
          else errNotEvaluable (st, name, 0, "is/2")
        end
    | PlTerm.List _ =>
        errNotEvaluable (st, ".", 2, "is/2")
    | PlTerm.Str1 (fid, a1) =>
        let
          val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid)
          val name = PlTerm.atomName (PlTerm.atoms st, aid)
        in
          evalUnary (st, cfg, name, a1)
        end
    | PlTerm.Str2 (fid, a1, a2) =>
        let
          val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid)
          val name = PlTerm.atomName (PlTerm.atoms st, aid)
        in
          evalBinary (st, cfg, name, a1, a2)
        end
    | PlTerm.Str3 (fid, _, _, _) =>
        let
          val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid)
          val name = PlTerm.atomName (PlTerm.atoms st, aid)
        in
          errNotEvaluable (st, name, ar, "is/2")
        end
    | PlTerm.Str (fid, args) =>
        let
          val (aid, ar) = PlTerm.functorInfo (PlTerm.functors st, fid)
          val name = PlTerm.atomName (PlTerm.atoms st, aid)
        in
          if ar = 0 andalso Vector.length args = 0 then
            if name = "pi" then AFloat Math.pi
            else errNotEvaluable (st, name, 0, "is/2")
          else if ar = 1 andalso Vector.length args = 1 then
            evalUnary (st, cfg, name, Vector.sub (args, 0))
          else if ar = 2 andalso Vector.length args = 2 then
            evalBinary (st, cfg, name, Vector.sub (args, 0), Vector.sub (args, 1))
          else
            errNotEvaluable (st, name, ar, "is/2")
        end
    | other => errType (st, "evaluable", other, "is/2")

  and evalUnary (st : PlTerm.state, cfg : config, name : string, a1 : PlTerm.term) : arith_val =
    case name of
      "+" => eval (st, cfg, a1)
    | "-" =>
        (case eval (st, cfg, a1) of
           AInt z => AInt (IntInf.~ z)
         | AFloat r => AFloat (Real.~ r)
         | ARat q => normRat (Rational.~ q))
    | "abs" =>
        (case eval (st, cfg, a1) of
           AInt z => AInt (IntInf.abs z)
         | AFloat r => AFloat (Real.abs r)
         | ARat q => normRat (Rational.abs q))
    | "sign" =>
        (case eval (st, cfg, a1) of
           AInt z => AInt (IntInf.fromInt (IntInf.sign z))
         | ARat q => AInt (IntInf.fromInt (Rational.sign q))
         | AFloat r =>
             AFloat (if Real.== (r, 0.0) then 0.0
                     else if r < 0.0 then ~1.0
                     else 1.0))
    | "float_integer_part" =>
        let
          val r = expectFloat (st, "float_integer_part/1", eval (st, cfg, a1))
        in
          AFloat (#whole (Real.split r))
        end
    | "float_fractional_part" =>
        let
          val r = expectFloat (st, "float_fractional_part/1", eval (st, cfg, a1))
        in
          AFloat (#frac (Real.split r))
        end
    | "float" =>
        AFloat (valToReal (st, "float/1", eval (st, cfg, a1)))
    | "floor" =>
        evalRounding (st, cfg, "floor/1", Rational.floor, eval (st, cfg, a1))
    | "truncate" =>
        evalRounding (st, cfg, "truncate/1", Rational.trunc, eval (st, cfg, a1))
    | "round" =>
        evalRounding (st, cfg, "round/1", roundRatIso, eval (st, cfg, a1))
    | "ceiling" =>
        evalRounding (st, cfg, "ceiling/1", Rational.ceil, eval (st, cfg, a1))
    | "sin" =>
        let val x = valToReal (st, "sin/1", eval (st, cfg, a1))
        in AFloat (checkReal (st, "sin/1", Math.sin x)) end
    | "cos" =>
        let val x = valToReal (st, "cos/1", eval (st, cfg, a1))
        in AFloat (checkReal (st, "cos/1", Math.cos x)) end
    | "tan" =>
        let val x = valToReal (st, "tan/1", eval (st, cfg, a1))
        in AFloat (checkReal (st, "tan/1", Math.tan x)) end
    | "asin" =>
        let
          val x = valToReal (st, "asin/1", eval (st, cfg, a1))
        in
          if x < ~1.0 orelse x > 1.0 then errEval (st, "undefined", "asin/1")
          else AFloat (checkReal (st, "asin/1", Math.asin x))
        end
    | "acos" =>
        let
          val x = valToReal (st, "acos/1", eval (st, cfg, a1))
        in
          if x < ~1.0 orelse x > 1.0 then errEval (st, "undefined", "acos/1")
          else AFloat (checkReal (st, "acos/1", Math.acos x))
        end
    | "atan" =>
        let val x = valToReal (st, "atan/1", eval (st, cfg, a1))
        in AFloat (checkReal (st, "atan/1", Math.atan x)) end
    | "exp" =>
        let val x = valToReal (st, "exp/1", eval (st, cfg, a1))
        in AFloat (checkReal (st, "exp/1", Math.exp x)) end
    | "log" =>
        let
          val x = valToReal (st, "log/1", eval (st, cfg, a1))
        in
          if x <= 0.0 then errEval (st, "undefined", "log/1")
          else AFloat (checkReal (st, "log/1", Math.ln x))
        end
    | "sqrt" =>
        let
          val x = valToReal (st, "sqrt/1", eval (st, cfg, a1))
        in
          if x < 0.0 then errEval (st, "undefined", "sqrt/1")
          else AFloat (checkReal (st, "sqrt/1", Math.sqrt x))
        end
    | "\\" =>
        let val z = expectInt (st, "\\/1", eval (st, cfg, a1))
        in AInt (IntInf.notb z) end
    | "numerator" =>
        if not (#rationals cfg) then errNotEvaluable (st, "numerator", 1, "is/2")
        else
          let val q = valToRat (st, "numerator/1", eval (st, cfg, a1))
          in AInt (Rational.num q) end
    | "denominator" =>
        if not (#rationals cfg) then errNotEvaluable (st, "denominator", 1, "is/2")
        else
          let val q = valToRat (st, "denominator/1", eval (st, cfg, a1))
          in AInt (Rational.den q) end
    | "rational" =>
        if not (#rationals cfg) then errNotEvaluable (st, "rational", 1, "is/2")
        else
          (case eval (st, cfg, a1) of
             AInt z => AInt z
           | ARat q => normRat q
           | AFloat r => normRat (exactRatOfReal (st, "rational/1", r)))
    | "rationalize" =>
        if not (#rationals cfg) then errNotEvaluable (st, "rationalize", 1, "is/2")
        else
          (case eval (st, cfg, a1) of
             AInt z => AInt z
           | ARat q => normRat q
           | AFloat r =>
               let
                 val r' = checkReal (st, "rationalize/1", r)
               in
                 if Real.== (r', 0.0) then AInt z0
                 else
                   case Rational.rationalize (r', halfUlp r') of
                     SOME q => normRat q
                   | NONE => errEval (st, "undefined", "rationalize/1")
               end)
    | _ => errNotEvaluable (st, name, 1, "is/2")

  and evalBinary (st : PlTerm.state, cfg : config, name : string,
                  a1 : PlTerm.term, a2 : PlTerm.term) : arith_val =
    case name of
      "+" =>
        let
          val v1 = eval (st, cfg, a1)
          val v2 = eval (st, cfg, a2)
        in
          evalAddSubMul (st, "+/2", IntInf.+, Rational.+, Real.+, v1, v2)
        end
    | "-" =>
        let
          val v1 = eval (st, cfg, a1)
          val v2 = eval (st, cfg, a2)
        in
          evalAddSubMul (st, "-/2", IntInf.-, Rational.-, Real.-, v1, v2)
        end
    | "*" =>
        let
          val v1 = eval (st, cfg, a1)
          val v2 = eval (st, cfg, a2)
        in
          evalAddSubMul (st, "*/2", IntInf.*, Rational.*, Real.*, v1, v2)
        end
    | "/" =>
        let
          val v1 = eval (st, cfg, a1)
          val v2 = eval (st, cfg, a2)
        in
          evalDiv (st, cfg, v1, v2)
        end
    | "rdiv" =>
        if not (#rationals cfg) then errNotEvaluable (st, "rdiv", 2, "is/2")
        else
          let
            val q1 = valToRat (st, "rdiv/2", eval (st, cfg, a1))
            val q2 = valToRat (st, "rdiv/2", eval (st, cfg, a2))
          in
            if Rational.isZero q2 then errEval (st, "zero_divisor", "rdiv/2")
            else normRat (Rational./ (q1, q2))
          end
    | "//" =>
        let
          val x = expectInt (st, "///2", eval (st, cfg, a1))
          val y = expectInt (st, "///2", eval (st, cfg, a2))
        in
          if y = z0 then errEval (st, "zero_divisor", "///2")
          else AInt (IntInf.quot (x, y))
        end
    | "rem" =>
        let
          val x = expectInt (st, "rem/2", eval (st, cfg, a1))
          val y = expectInt (st, "rem/2", eval (st, cfg, a2))
        in
          if y = z0 then errEval (st, "zero_divisor", "rem/2")
          else AInt (IntInf.rem (x, y))
        end
    | "div" =>
        let
          val x = expectInt (st, "div/2", eval (st, cfg, a1))
          val y = expectInt (st, "div/2", eval (st, cfg, a2))
        in
          if y = z0 then errEval (st, "zero_divisor", "div/2")
          else AInt (IntInf.div (x, y))
        end
    | "mod" =>
        let
          val x = expectInt (st, "mod/2", eval (st, cfg, a1))
          val y = expectInt (st, "mod/2", eval (st, cfg, a2))
        in
          if y = z0 then errEval (st, "zero_divisor", "mod/2")
          else AInt (IntInf.mod (x, y))
        end
    | "**" =>
        let
          val x = valToReal (st, "**/2", eval (st, cfg, a1))
          val y = valToReal (st, "**/2", eval (st, cfg, a2))
        in
          evalFloatPow (st, "**/2", x, y)
        end
    | "^" =>
        let
          val v1 = eval (st, cfg, a1)
          val v2 = eval (st, cfg, a2)
        in
          case (v1, v2) of
            (AInt x, AInt y) =>
              if IntInf.>= (y, z0) then AInt (evalIntNonNegPow (st, "^/2", x, y))
              else if x = z0 then errEval (st, "undefined", "^/2")
              else if x = z1 then AInt z1
              else if x = zm1 then AInt (if IntInf.rem (y, z2) = z0 then z1 else zm1)
              else if #preferRationals cfg then
                evalRatIntPow (st, "^/2", Rational.fromIntInf x, y)
              else if #rationals cfg then
                evalFloatPow (st, "^/2", intInfToReal (st, "^/2", x), intInfToReal (st, "^/2", y))
              else
                errType (st, "float", PlTerm.fromIntInf x, "^/2")
          | (ARat r, AInt y) => evalRatIntPow (st, "^/2", r, y)
          | _ =>
              let
                val x = valToReal (st, "^/2", v1)
                val y = valToReal (st, "^/2", v2)
              in
                evalFloatPow (st, "^/2", x, y)
              end
        end
    | "atan2" =>
        let
          val y = valToReal (st, "atan2/2", eval (st, cfg, a1))
          val x = valToReal (st, "atan2/2", eval (st, cfg, a2))
        in
          if Real.== (y, 0.0) andalso Real.== (x, 0.0) then
            errEval (st, "undefined", "atan2/2")
          else
            AFloat (checkReal (st, "atan2/2", Math.atan2 (y, x)))
        end
    | "max" =>
        let
          val v1 = eval (st, cfg, a1)
          val v2 = eval (st, cfg, a2)
        in
          case compareVals (v1, v2) of
            LESS => v2
          | GREATER => v1
          | EQUAL =>
              (case (v1, v2) of
                 (AFloat _, _) => v1
               | (_, AFloat _) => v2
               | _ => v1)
        end
    | "min" =>
        let
          val v1 = eval (st, cfg, a1)
          val v2 = eval (st, cfg, a2)
        in
          case compareVals (v1, v2) of
            LESS => v1
          | GREATER => v2
          | EQUAL =>
              (case (v1, v2) of
                 (AFloat _, _) => v1
               | (_, AFloat _) => v2
               | _ => v1)
        end
    | ">>" =>
        let
          val x = expectInt (st, ">>/2", eval (st, cfg, a1))
          val s = expectInt (st, ">>/2", eval (st, cfg, a2))
        in
          AInt (shiftRight (st, ">>/2", x, s))
        end
    | "<<" =>
        let
          val x = expectInt (st, "<</2", eval (st, cfg, a1))
          val s = expectInt (st, "<</2", eval (st, cfg, a2))
        in
          AInt (shiftLeft (st, "<</2", x, s))
        end
    | "/\\" =>
        let
          val x = expectInt (st, "/\\/2", eval (st, cfg, a1))
          val y = expectInt (st, "/\\/2", eval (st, cfg, a2))
        in
          AInt (IntInf.andb (x, y))
        end
    | "\\/" =>
        let
          val x = expectInt (st, "\\//2", eval (st, cfg, a1))
          val y = expectInt (st, "\\//2", eval (st, cfg, a2))
        in
          AInt (IntInf.orb (x, y))
        end
    | "xor" =>
        let
          val x = expectInt (st, "xor/2", eval (st, cfg, a1))
          val y = expectInt (st, "xor/2", eval (st, cfg, a2))
        in
          AInt (IntInf.xorb (x, y))
        end
    | _ => errNotEvaluable (st, name, 2, "is/2")

  fun evalToTerm (st, cfg, t) = toTerm (eval (st, cfg, t))

  fun compare (st, cfg, t1, t2) =
    let
      val v1 = eval (st, cfg, t1)
      val v2 = eval (st, cfg, t2)
    in
      compareVals (v1, v2)
    end

  fun eq (st, cfg, t1, t2) = compare (st, cfg, t1, t2) = EQUAL
  fun neq (st, cfg, t1, t2) = compare (st, cfg, t1, t2) <> EQUAL
  fun lt (st, cfg, t1, t2) = compare (st, cfg, t1, t2) = LESS
  fun le (st, cfg, t1, t2) = compare (st, cfg, t1, t2) <> GREATER
  fun gt (st, cfg, t1, t2) = compare (st, cfg, t1, t2) = GREATER
  fun ge (st, cfg, t1, t2) = compare (st, cfg, t1, t2) <> LESS
end
