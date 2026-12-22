(* libraries: test/unit unicode rational bdd simplex fd language/prolog *)
(* Comprehensive unit tests for the Prolog SML runtime support layer:
   PlArith, PlIo, PlDb, PlSolvers, PlTabling, PlBuiltins, and PlSupport
   (docs/plans/language/prolog.md, M8, M11, M12, M19, M20-M26). *)
structure PlRuntimeTest =
struct
  val check = Expect.that

  fun z n = IntInf.fromInt n

  fun atomT (st, s) = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, s))

  fun str1 (st, name, a1) =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 1)
    in
      PlTerm.Str1 (fid, a1)
    end

  fun str2 (st, name, a1, a2) =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 2)
    in
      PlTerm.Str2 (fid, a1, a2)
    end

  fun str3 (st, name, a1, a2, a3) =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 3)
    in
      PlTerm.Str3 (fid, a1, a2, a3)
    end

  fun approxEq (a : real, b : real, tol : real) : bool =
    Real.abs (a - b) <= tol

  fun errorKind (st : PlTerm.state, ball : PlTerm.term) : string =
    case PlTerm.deref ball of
      PlTerm.Str2 (_, err, _) =>
        (case PlTerm.deref err of
           PlTerm.Atom aid => PlTerm.atomName (PlTerm.atoms st, aid)
         | PlTerm.Str1 (fid, a1) =>
             let
               val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid)
               val nm = PlTerm.atomName (PlTerm.atoms st, aid)
             in
               case PlTerm.deref a1 of
                 PlTerm.Atom a => nm ^ "(" ^ PlTerm.atomName (PlTerm.atoms st, a) ^ ")"
               | _ => nm
             end
         | PlTerm.Str2 (fid, a1, _) =>
             let
               val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid)
               val nm = PlTerm.atomName (PlTerm.atoms st, aid)
             in
               case PlTerm.deref a1 of
                 PlTerm.Atom a => nm ^ "(" ^ PlTerm.atomName (PlTerm.atoms st, a) ^ ")"
               | _ => nm
             end
         | PlTerm.Str3 (fid, a1, a2, _) =>
             let
               val (aid, _) = PlTerm.functorInfo (PlTerm.functors st, fid)
               val nm = PlTerm.atomName (PlTerm.atoms st, aid)
             in
               case (PlTerm.deref a1, PlTerm.deref a2) of
                 (PlTerm.Atom x, PlTerm.Atom y) =>
                   nm ^ "(" ^ PlTerm.atomName (PlTerm.atoms st, x) ^ "," ^ PlTerm.atomName (PlTerm.atoms st, y) ^ ")"
               | _ => nm
             end
         | _ => "other")
    | _ => "not_error"

  fun expectArithErr (label, st, cfg, expr, wantKind) =
    let
      val got =
        (ignore (PlArith.eval (st, cfg, expr)); "NO_ERROR")
        handle PlArith.IsoError ball => errorKind (st, ball)
    in
      Expect.eq (fn s => s) (label, wantKind, fn () => got)
    end

  (* ---- 1. PlArith tests ---- *)

  fun testArithIsoCore () =
    let
      val st = PlTerm.newState ()
      val iso = PlArith.strictIsoConfig
      fun evalI e =
        case PlArith.eval (st, iso, e) of
          PlArith.AInt k => k
        | _ => (Expect.fail "expected AInt"; z 0)
      fun evalF e =
        case PlArith.eval (st, iso, e) of
          PlArith.AFloat r => r
        | _ => (Expect.fail "expected AFloat"; 0.0)

      val () = check ("unary +", evalI (str1 (st, "+", PlTerm.Int (z 7))) = z 7)
      val () = check ("unary -", evalI (str1 (st, "-", PlTerm.Int (z 7))) = z ~7)
      val () = check ("add", evalI (str2 (st, "+", PlTerm.Int (z 19), PlTerm.Int (z 23))) = z 42)
      val () = check ("sub", evalI (str2 (st, "-", PlTerm.Int (z 10), PlTerm.Int (z 15))) = z ~5)
      val () = check ("mul", evalI (str2 (st, "*", PlTerm.Int (z 6), PlTerm.Int (z 7))) = z 42)
      val () = check ("float div", approxEq (evalF (str2 (st, "/", PlTerm.Int (z 7), PlTerm.Int (z 2))), 3.5, 1e~12))

      (* Truncated // and rem vs floored TC2 div and mod *)
      val () = check ("-7 // 3 = -2", evalI (str2 (st, "//", PlTerm.Int (z ~7), PlTerm.Int (z 3))) = z ~2)
      val () = check ("-7 rem 3 = -1", evalI (str2 (st, "rem", PlTerm.Int (z ~7), PlTerm.Int (z 3))) = z ~1)
      val () = check ("-7 div 3 = -3", evalI (str2 (st, "div", PlTerm.Int (z ~7), PlTerm.Int (z 3))) = z ~3)
      val () = check ("7 div -3 = -3", evalI (str2 (st, "div", PlTerm.Int (z 7), PlTerm.Int (z ~3))) = z ~3)
      val () = check ("-7 div -3 = 2", evalI (str2 (st, "div", PlTerm.Int (z ~7), PlTerm.Int (z ~3))) = z 2)
      val () = check ("-7 mod 3 = 2", evalI (str2 (st, "mod", PlTerm.Int (z ~7), PlTerm.Int (z 3))) = z 2)
      val () = check ("7 mod -3 = -2", evalI (str2 (st, "mod", PlTerm.Int (z 7), PlTerm.Int (z ~3))) = z ~2)
      val () = check ("-7 mod -3 = -1", evalI (str2 (st, "mod", PlTerm.Int (z ~7), PlTerm.Int (z ~3))) = z ~1)

      (* Powers: ** and ^ (TC2) *)
      val () = check ("2 ** 3 = 8.0", approxEq (evalF (str2 (st, "**", PlTerm.Int (z 2), PlTerm.Int (z 3))), 8.0, 1e~12))
      val () = check ("0 ** 0 = 1.0", approxEq (evalF (str2 (st, "**", PlTerm.Int (z 0), PlTerm.Int (z 0))), 1.0, 1e~12))
      val () = check ("0 ^ 0 = 1", evalI (str2 (st, "^", PlTerm.Int (z 0), PlTerm.Int (z 0))) = z 1)
      val () = check ("2 ^ 100 exact", evalI (str2 (st, "^", PlTerm.Int (z 2), PlTerm.Int (z 100))) = IntInf.pow (z 2, 100))
      val () = check ("(-1) ^ (-3) = -1", evalI (str2 (st, "^", PlTerm.Int (z ~1), PlTerm.Int (z ~3))) = z ~1)
      val () = check ("1 ^ (-5) = 1", evalI (str2 (st, "^", PlTerm.Int (z 1), PlTerm.Int (z ~5))) = z 1)
      val () = expectArithErr ("2 ^ (-1) strict ISO", st, iso, str2 (st, "^", PlTerm.Int (z 2), PlTerm.Int (z ~1)), "type_error(float)")
      val () = expectArithErr ("(-2) ** 0.5 undefined", st, iso, str2 (st, "**", PlTerm.Int (z ~2), PlTerm.Float 0.5), "evaluation_error(undefined)")

      (* Strict ISO 9.1.6 round(X) = floor(X + 0.5) without double rounding! *)
      val () = check ("round(0.5) = 1", evalI (str1 (st, "round", PlTerm.Float 0.5)) = z 1)
      val () = check ("round(-0.5) = 0", evalI (str1 (st, "round", PlTerm.Float ~0.5)) = z 0)
      val () = check ("round(-1.5) = -1", evalI (str1 (st, "round", PlTerm.Float ~1.5)) = z ~1)
      val () = check ("round(0.49999999999999994) = 0 (no double rounding)",
                      evalI (str1 (st, "round", PlTerm.Float 0.49999999999999994)) = z 0)
      val () = check ("floor(-2.1) = -3", evalI (str1 (st, "floor", PlTerm.Float ~2.1)) = z ~3)
      val () = check ("ceiling(2.1) = 3", evalI (str1 (st, "ceiling", PlTerm.Float 2.1)) = z 3)
      val () = check ("truncate(-2.9) = -2", evalI (str1 (st, "truncate", PlTerm.Float ~2.9)) = z ~2)
      val () = expectArithErr ("floor(3) strict ISO", st, iso, str1 (st, "floor", PlTerm.Int (z 3)), "type_error(float)")
      val () = expectArithErr ("round(3) strict ISO", st, iso, str1 (st, "round", PlTerm.Int (z 3)), "type_error(float)")

      (* float parts, abs, sign, float/1 *)
      val () = check ("float_integer_part(-3.75)", approxEq (evalF (str1 (st, "float_integer_part", PlTerm.Float ~3.75)), ~3.0, 1e~12))
      val () = check ("float_fractional_part(-3.75)", approxEq (evalF (str1 (st, "float_fractional_part", PlTerm.Float ~3.75)), ~0.75, 1e~12))
      val () = check ("abs(-5)", evalI (str1 (st, "abs", PlTerm.Int (z ~5))) = z 5)
      val () = check ("sign(-5)", evalI (str1 (st, "sign", PlTerm.Int (z ~5))) = z ~1)
      val () = check ("sign(-2.5)", approxEq (evalF (str1 (st, "sign", PlTerm.Float ~2.5)), ~1.0, 1e~12))
      val () = check ("float(3)", approxEq (evalF (str1 (st, "float", PlTerm.Int (z 3))), 3.0, 1e~12))
      val () = expectArithErr ("float(10^400) overflow", st, iso,
                 str1 (st, "float", PlTerm.Int (IntInf.pow (z 10, 400))), "evaluation_error(float_overflow)")

      (* Transcendental + pi + max/min *)
      val () = check ("sin(pi/2) ~ 1", approxEq (evalF (str1 (st, "sin", str2 (st, "/", atomT (st, "pi"), PlTerm.Int (z 2)))), 1.0, 1e~12))
      val () = check ("cos(0) = 1", approxEq (evalF (str1 (st, "cos", PlTerm.Int (z 0))), 1.0, 1e~12))
      val () = check ("tan(0) = 0", approxEq (evalF (str1 (st, "tan", PlTerm.Int (z 0))), 0.0, 1e~12))
      val () = check ("asin(0) = 0", approxEq (evalF (str1 (st, "asin", PlTerm.Int (z 0))), 0.0, 1e~12))
      val () = check ("acos(1) = 0", approxEq (evalF (str1 (st, "acos", PlTerm.Int (z 1))), 0.0, 1e~12))
      val () = check ("atan(1) ~ pi/4", approxEq (evalF (str1 (st, "atan", PlTerm.Int (z 1))), Math.pi / 4.0, 1e~12))
      val () = check ("atan2(0, -1) ~ pi", approxEq (evalF (str2 (st, "atan2", PlTerm.Int (z 0), PlTerm.Int (z ~1))), Math.pi, 1e~12))
      val () = check ("exp(0) = 1", approxEq (evalF (str1 (st, "exp", PlTerm.Int (z 0))), 1.0, 1e~12))
      val () = check ("log(1) = 0", approxEq (evalF (str1 (st, "log", PlTerm.Int (z 1))), 0.0, 1e~12))
      val () = check ("sqrt(9) = 3", approxEq (evalF (str1 (st, "sqrt", PlTerm.Int (z 9))), 3.0, 1e~12))
      val () = check ("max(3, 5) = 5", evalI (str2 (st, "max", PlTerm.Int (z 3), PlTerm.Int (z 5))) = z 5)
      val () = check ("min(3.5, 4) = 3.5", approxEq (evalF (str2 (st, "min", PlTerm.Float 3.5, PlTerm.Int (z 4))), 3.5, 1e~12))

      (* Unbounded two's complement bitwise ops *)
      val () = check ("1 << 70", evalI (str2 (st, "<<", PlTerm.Int (z 1), PlTerm.Int (z 70))) = IntInf.pow (z 2, 70))
      val () = check ("(1 << 70) >> 70 = 1",
                      evalI (str2 (st, ">>", str2 (st, "<<", PlTerm.Int (z 1), PlTerm.Int (z 70)), PlTerm.Int (z 70))) = z 1)
      val () = check ("(-1) >> 5 = -1", evalI (str2 (st, ">>", PlTerm.Int (z ~1), PlTerm.Int (z 5))) = z ~1)
      val () = check ("5 /\\ 3 = 1", evalI (str2 (st, "/\\", PlTerm.Int (z 5), PlTerm.Int (z 3))) = z 1)
      val () = check ("5 \\/ 2 = 7", evalI (str2 (st, "\\/", PlTerm.Int (z 5), PlTerm.Int (z 2))) = z 7)
      val () = check ("5 xor 3 = 6", evalI (str2 (st, "xor", PlTerm.Int (z 5), PlTerm.Int (z 3))) = z 6)
      val () = check ("\\ 0 = -1", evalI (str1 (st, "\\", PlTerm.Int (z 0))) = z ~1)

      (* ISO error cases *)
      val () = expectArithErr ("unbound var", st, iso, PlTerm.freshVar st, "instantiation_error")
      val () = expectArithErr ("unknown atom", st, iso, atomT (st, "foo"), "type_error(evaluable)")
      val () = expectArithErr ("list [97] not evaluable", st, iso, PlTerm.makeList [PlTerm.Int (z 97)], "type_error(evaluable)")
      val () = expectArithErr ("1 // 0", st, iso, str2 (st, "//", PlTerm.Int (z 1), PlTerm.Int (z 0)), "evaluation_error(zero_divisor)")
      val () = expectArithErr ("atan2(0, 0)", st, iso, str2 (st, "atan2", PlTerm.Int (z 0), PlTerm.Int (z 0)), "evaluation_error(undefined)")
      val () = expectArithErr ("log(0)", st, iso, str1 (st, "log", PlTerm.Int (z 0)), "evaluation_error(undefined)")
      val () = expectArithErr ("sqrt(-1)", st, iso, str1 (st, "sqrt", PlTerm.Int (z ~1)), "evaluation_error(undefined)")
      val () = expectArithErr ("exp(1000)", st, iso, str1 (st, "exp", PlTerm.Int (z 1000)), "evaluation_error(float_overflow)")
    in
      ()
    end

  fun testArithRationalsAndExactCompare () =
    let
      val st = PlTerm.newState ()
      val iso = PlArith.strictIsoConfig
      val rat = PlArith.rationalConfig

      (* Rational arithmetic *)
      val r1 = PlArith.evalToTerm (st, rat, str2 (st, "+", PlTerm.Rat (z 1, z 3), PlTerm.Rat (z 1, z 6)))
      val () = check ("1r3 + 1r6 = 1r2", PlTerm.termEq (r1, PlTerm.Rat (z 1, z 2)))
      val r2 = PlArith.evalToTerm (st, rat, str2 (st, "^", PlTerm.Int (z 2), PlTerm.Int (z ~1)))
      val () = check ("2^(-1) = 1r2 under rationals", PlTerm.termEq (r2, PlTerm.Rat (z 1, z 2)))
      val r3 = PlArith.evalToTerm (st, rat, str2 (st, "rdiv", PlTerm.Int (z 6), PlTerm.Int (z 4)))
      val () = check ("6 rdiv 4 = 3r2", PlTerm.termEq (r3, PlTerm.Rat (z 3, z 2)))
      val r4 = PlArith.evalToTerm (st, rat, str1 (st, "numerator", PlTerm.Rat (z 3, z 4)))
      val r5 = PlArith.evalToTerm (st, rat, str1 (st, "denominator", PlTerm.Rat (z 3, z 4)))
      val () = check ("numerator/denominator", PlTerm.termEq (r4, PlTerm.Int (z 3)) andalso PlTerm.termEq (r5, PlTerm.Int (z 4)))
      val r6 = PlArith.evalToTerm (st, rat, str1 (st, "rational", PlTerm.Float 0.75))
      val () = check ("rational(0.75) = 3r4", PlTerm.termEq (r6, PlTerm.Rat (z 3, z 4)))
      val r7 = PlArith.evalToTerm (st, rat, str1 (st, "rationalize", PlTerm.Float (1.0 / 3.0)))
      val () = check ("rationalize(1.0/3.0) = 1r3", PlTerm.termEq (r7, PlTerm.Rat (z 1, z 3)))

      (* Exact comparison without losing precision on 2^53 + 1 vs float(2^53) *)
      val two53 = IntInf.pow (z 2, 53)
      val two53p1 = IntInf.+ (two53, z 1)
      val fTwo53 = str1 (st, "float", PlTerm.Int two53)
      val () = check ("2^53 =:= float(2^53)", PlArith.eq (st, iso, PlTerm.Int two53, fTwo53))
      val () = check ("2^53 + 1 =\\= float(2^53)", PlArith.neq (st, iso, PlTerm.Int two53p1, fTwo53))
      val () = check ("2^53 + 1 > float(2^53)", PlArith.gt (st, iso, PlTerm.Int two53p1, fTwo53))
      val () = check ("10^400 > 1e308", PlArith.gt (st, iso, PlTerm.Int (IntInf.pow (z 10, 400)), PlTerm.Float 1.0e308))
      val () = check ("-0.0 =:= 0.0", PlArith.eq (st, iso, PlTerm.Float ~0.0, PlTerm.Float 0.0))
      val () = check ("10^400 / 10^400 =:= 1.0 (no spurious inf/inf)",
                      PlArith.eq (st, iso, str2 (st, "/", PlTerm.Int (IntInf.pow (z 10, 400)), PlTerm.Int (IntInf.pow (z 10, 400))), PlTerm.Float 1.0))
    in
      ()
    end

  (* ---- 2. PlIo tests ---- *)

  fun testIoStreamsAndTermRoundTrip () =
    let
      val st = PlTerm.newState ()
      val io = PlIo.create ()

      (* UTF-8 string output & input with 1..4 byte scalars *)
      val outId = PlIo.openStringOut (st, io, PlIo.defaultOpenOpts)
      val () = PlIo.putCode (st, io, outId, 0x41)     (* 'A' *)
      val () = PlIo.putCode (st, io, outId, 0x03BB)   (* lambda *)
      val () = PlIo.putCode (st, io, outId, 0x20AC)   (* euro *)
      val () = PlIo.putCode (st, io, outId, 0x1F600)  (* grinning face *)
      val () = PlIo.putCode (st, io, outId, 10)       (* '\n' *)
      val written = PlIo.getStringOut (io, outId)
      val posOut = PlIo.getPosition (st, io, outId)
      val () = check ("utf8 charCount = 5", #charCount posOut = 5)
      val () = check ("utf8 byteOffset = 1+2+3+4+1 = 11", #byteOffset posOut = 11)
      val () = check ("utf8 lineCount = 2, linePos = 0", #lineCount posOut = 2 andalso #linePos posOut = 0)

      val inId = PlIo.openStringIn (st, io, written, PlIo.defaultOpenOpts)
      val p0 = PlIo.getPosition (st, io, inId)
      val () = check ("peekCode 'A'", PlIo.peekCode (st, io, inId) = 0x41)
      val () = check ("getCode 'A'", PlIo.getCode (st, io, inId) = 0x41)
      val p1 = PlIo.getPosition (st, io, inId)
      val () = check ("getCode lambda", PlIo.getCode (st, io, inId) = 0x03BB)
      val () = check ("getCode euro", PlIo.getCode (st, io, inId) = 0x20AC)
      val () = check ("getCode emoji", PlIo.getCode (st, io, inId) = 0x1F600)
      val () = check ("getCode LF", PlIo.getCode (st, io, inId) = 10)
      val () = check ("atEndOfStream = EofAt", PlIo.atEndOfStream (st, io, inId) = PlIo.EofAt)
      val () = check ("getCode EOF = -1", PlIo.getCode (st, io, inId) = ~1)
      val () = check ("atEndOfStream = EofPast", PlIo.atEndOfStream (st, io, inId) = PlIo.EofPast)

      (* Rewind via setPosition *)
      val () = PlIo.setPosition (st, io, inId, p1)
      val () = check ("after rewind to p1, getCode is lambda", PlIo.getCode (st, io, inId) = 0x03BB)
      val () = PlIo.setPosition (st, io, inId, p0)
      val () = check ("after rewind to p0, getChar is 'A'", PlIo.getChar (st, io, inId) = "A")

      (* Surrogate rejection *)
      val surrErr =
        (PlIo.putCode (st, io, outId, 0xD800); "NONE")
        handle PlIo.IoError b => errorKind (st, b)
      val () = Expect.eq (fn s => s) ("surrogate put_code rejected", "representation_error(character_code)", fn () => surrErr)

      (* Binary stream + EofError *)
      val binOpts : PlIo.open_opts = {streamType = PlIo.TypeBinary, alias = SOME "bin_in", eofAction = PlIo.EofError, reposition = true}
      val binIn = PlIo.openStringIn (st, io, String.implode [Char.chr 0, Char.chr 255], binOpts)
      val () = check ("resolve alias bin_in", PlIo.resolveStream (st, io, atomT (st, "bin_in"), "test") = binIn)
      val () = check ("getByte 0", PlIo.getByte (st, io, binIn) = 0)
      val () = check ("peekByte 255", PlIo.peekByte (st, io, binIn) = 255)
      val () = check ("getByte 255", PlIo.getByte (st, io, binIn) = 255)
      val () = check ("getByte EOF = -1", PlIo.getByte (st, io, binIn) = ~1)
      val pastErr =
        (ignore (PlIo.getByte (st, io, binIn)); "NONE")
        handle PlIo.IoError b => errorKind (st, b)
      val () = Expect.eq (fn s => s) ("eof_action(error) past EOF", "permission_error(input,past_end_of_stream)", fn () => pastErr)

      (* read_term / write_term round-trip + comments + 0'. + variable_names + singletons *)
      val src = "% leading comment .\nfoo(X, 0'., 'a.b', X, Y, _Z).\n/* block . */ bar(1 + 2 * 3).\n"
      val rId = PlIo.openStringIn (st, io, src, PlIo.defaultOpenOpts)
      val rr1 = PlIo.readTerm (st, io, rId, PlParser.strictIsoState)
      val () = check ("rr1 has 3 distinct vars", List.length (#variables rr1) = 3)
      val () = check ("rr1 has 3 named vars", List.length (#variableNames rr1) = 3)
      val () = check ("rr1 has 1 non-underscore singleton (Y)",
                      List.length (#singletons rr1) = 1 andalso #1 (hd (#singletons rr1)) = "Y")
      val rr2 = PlIo.readTerm (st, io, rId, PlParser.strictIsoState)
      val rr3 = PlIo.readTerm (st, io, rId, PlParser.strictIsoState)
      val () = check ("rr3 is end_of_file", PlTerm.termEq (#term rr3, atomT (st, "end_of_file")))

      val wId = PlIo.openStringOut (st, io, PlIo.defaultOpenOpts)
      val () = PlIo.writeTerm (st, io, wId, #term rr2, {
        quoted = true, ignoreOps = false, numbervars = false,
        maxDepth = NONE, variableNames = [], opTable = PlOp.iso
      })
      val () = Expect.eq (fn s => s) ("write_term operator precedence", "bar(1 + 2 * 3)", fn () => PlIo.getStringOut (io, wId))

      (* Round-trip write_term -> read_term exact structural match *)
      val rtIn = PlIo.openStringIn (st, io, PlIo.getStringOut (io, wId) ^ ".\n", PlIo.defaultOpenOpts)
      val rtRes = PlIo.readTerm (st, io, rtIn, PlParser.strictIsoState)
      val () = check ("write_term -> read_term round-trip", PlTerm.termEq (#term rr2, #term rtRes))

      (* numbervars and cycle-safe write_term *)
      val nvTerm = str2 (st, "pair", str1 (st, "$VAR", PlTerm.Int (z 0)), str1 (st, "$VAR", PlTerm.Int (z 26)))
      val nvStr = PlIo.formatTerm (st, nvTerm, {
        quoted = false, ignoreOps = false, numbervars = true,
        maxDepth = NONE, variableNames = [], opTable = PlOp.iso
      })
      val () = Expect.eq (fn s => s) ("numbervars formatting", "pair(A, A1)", fn () => nvStr)

      val cyc = PlTerm.freshVar st
      val _ = PlTerm.unify st (cyc, str1 (st, "f", cyc))
      val cycStr = PlIo.formatTerm (st, cyc, PlIo.defaultWriteOpts)
      val () = check ("cyclic write_term terminates", String.size cycStr > 0)

      (* Real disk file open / write / close / read / seek / remove *)
      val tmpPath = OS.FileSys.tmpName ()
      val fOut = PlIo.openFile (st, io, tmpPath, PlIo.ModeWrite, PlIo.defaultOpenOpts)
      val () = PlIo.putString (st, io, fOut, "hello('" ^ Utf8.encode 0x03BB ^ "').\nworld(42).\n")
      val () = PlIo.close (st, io, fOut, false)
      val fIn = PlIo.openFile (st, io, tmpPath, PlIo.ModeRead, PlIo.defaultOpenOpts)
      val fPos0 = PlIo.getPosition (st, io, fIn)
      val fr1 = PlIo.readTerm (st, io, fIn, PlParser.strictIsoState)
      val fr2 = PlIo.readTerm (st, io, fIn, PlParser.strictIsoState)
      val () = PlIo.setPosition (st, io, fIn, fPos0)
      val fr1Again = PlIo.readTerm (st, io, fIn, PlParser.strictIsoState)
      val () = PlIo.close (st, io, fIn, false)
      val () = OS.FileSys.remove tmpPath
      val () = check ("disk file read + seek round-trip",
                      PlTerm.termEq (#term fr1, #term fr1Again)
                      andalso PlTerm.termEq (#term fr2, str1 (st, "world", PlTerm.Int (z 42))))
    in
      ()
    end

  (* ---- 3. PlDb (Logical Update View) tests ---- *)

  fun testDbLogicalUpdateView () =
    let
      val st = PlTerm.newState ()
      val db = PlDb.create ()
      val piP : Wam.pi = {module = "user", name = "p", arity = 1}
      val mutCount = ref 0
      val () = PlDb.setOnMutation (db, SOME (fn _ => mutCount := !mutCount + 1))

      fun mkP n = str1 (st, "p", PlTerm.Int (z n))
      val tTrue = PlTerm.Atom PlTerm.atomTrue

      val _ = PlDb.assertz (db, st, piP, mkP 1, tTrue)
      val _ = PlDb.assertz (db, st, piP, mkP 2, tTrue)
      val _ = PlDb.assertz (db, st, piP, mkP 3, tTrue)
      val () = check ("3 mutations recorded", !mutCount = 3)

      (* Freeze snapshot S1 before mutations *)
      val s1 = PlDb.snapshot (db, piP, NONE)
      val () = check ("S1 sees 3 clauses", List.length (#clauses s1) = 3)

      (* Mutate while S1 is active *)
      val _ = PlDb.asserta (db, st, piP, mkP 0, tTrue)
      val _ = PlDb.assertz (db, st, piP, mkP 4, tTrue)
      val () = check ("retract p(2) succeeds", PlDb.retractFirst (db, st, piP, mkP 2, tTrue))
      val s2 = PlDb.snapshot (db, piP, NONE)

      (* S2 sees [0, 1, 3, 4], while S1 STILL sees [1, 2, 3]! *)
      fun clauseArgs snap =
        List.map (fn c =>
          case #head c of
            PlTerm.Str1 (_, PlTerm.Fix k) => k
          | PlTerm.Str1 (_, PlTerm.Int k) => IntInf.toInt k
          | _ => ~99) (#clauses snap)
      val () = check ("LUV: S1 unchanged [1,2,3]", clauseArgs s1 = [1, 2, 3])
      val () = check ("LUV: S2 sees [0,1,3,4]", clauseArgs s2 = [0, 1, 3, 4])

      (* First-arg indexing preserves clause order with Var clauses *)
      val _ = PlDb.assertz (db, st, piP, str1 (st, "p", PlTerm.freshVar st), tTrue)
      val sIdx = PlDb.snapshot (db, piP, SOME (PlTerm.Int (z 3)))
      val () = check ("indexed snapshot matches p(3) and p(Var)", List.length (#clauses sIdx) = 2)

      (* Abolish hides predicate from new snapshots while leaving S1/S2 intact *)
      val () = PlDb.abolish (db, st, piP)
      val s3 = PlDb.snapshot (db, piP, NONE)
      val () = check ("S3 empty after abolish", List.null (#clauses s3))
      val () = check ("S1 still [1,2,3] after abolish", clauseArgs s1 = [1, 2, 3])
      val () = check ("p/1 absent from currentPredicates", List.null (PlDb.currentPredicates db))

      (* Static predicate protection *)
      val piStatic : Wam.pi = {module = "user", name = "fixed", arity = 1}
      val () = PlDb.declareProp (db, piStatic, PlDb.PropStatic)
      val staticErr =
        (ignore (PlDb.assertz (db, st, piStatic, str1 (st, "fixed", PlTerm.Int (z 1)), tTrue)); "NONE")
        handle PlDb.DbError b => errorKind (st, b)
      val () = Expect.eq (fn s => s) ("assert into static throws permission_error",
                 "permission_error(modify,static_procedure)", fn () => staticErr)
    in
      ()
    end

  (* ---- 4. PlSolvers (CLP(B/Q/R/FD) + CHR with trail checkpoint/restore) tests ---- *)

  fun testSolversAndTrailSync () =
    let
      val st = PlTerm.newState ()
      val sv = PlSolvers.create ()

      (* --- CLP(B) with checkpoint/restore --- *)
      val bx = PlTerm.freshVar st
      val by = PlTerm.freshVar st
      val m0 = PlSolvers.checkpointAll sv
      val fSat = str2 (st, "*", bx, str2 (st, "=<", bx, by)) (* X * (X =< Y) forces X=1, Y=1 *)
      val unitsOpt = PlSolvers.clpbSat (sv, st, fSat)
      val () =
        case unitsOpt of
          SOME us => check ("clpb forces 2 units", List.length us = 2 andalso List.all #2 us)
        | NONE => Expect.fail "clpb sat failed"
      val () = check ("clpb taut(X =:= 1) is SOME true", PlSolvers.clpbTaut (sv, st, bx) = SOME true)
      val () = check ("clpb sat(~X) fails under store", not (Option.isSome (PlSolvers.clpbSat (sv, st, str1 (st, "~", bx)))))
      val () = PlSolvers.restoreAll (sv, m0)
      val () = check ("after restore, clpb sat(~X) succeeds!", Option.isSome (PlSolvers.clpbSat (sv, st, str1 (st, "~", bx))))

      (* Cardinality & model counting *)
      val () = PlSolvers.restoreAll (sv, m0)
      val b1 = PlTerm.freshVar st
      val b2 = PlTerm.freshVar st
      val b3 = PlTerm.freshVar st
      val cardF = str2 (st, "card", PlTerm.makeList [str2 (st, "-", PlTerm.Int (z 1), PlTerm.Int (z 2))],
                        PlTerm.makeList [b1, b2, b3])
      val bv1 = PlSolvers.clpbVarId (sv, st, b1)
      val bv2 = PlSolvers.clpbVarId (sv, st, b2)
      val bv3 = PlSolvers.clpbVarId (sv, st, b3)
      val () = check ("card([1-2], [b1,b2,b3]) has 6 models",
                      PlSolvers.clpbSatCount (sv, st, [bv1, bv2, bv3], SOME cardF) = z 6)

      (* --- CLP(Q) with exact rationals & checkpoint/restore --- *)
      val qx = PlSolvers.clpqFreshVar sv
      val mq = PlSolvers.checkpointAll sv
      val () = check ("clpq 3*x - 1 = 0",
                      PlSolvers.clpqAdd (sv, ([(Rational.fromInt 3, qx)], Rational.fromInt ~1), RationalSimplex.Eq))
      val () = check ("clpq fixed x = 1/3",
                      PlSolvers.clpqFixed (sv, qx) = SOME (Rational.make (z 1, z 3)))
      val () = check ("clpq entails x > 0",
                      PlSolvers.clpqEntailed (sv, ([(Rational.one, qx)], Rational.zero), RationalSimplex.Gt))
      val () = PlSolvers.restoreAll (sv, mq)
      val () = check ("clpq restored: x no longer fixed", not (Option.isSome (PlSolvers.clpqFixed (sv, qx))))

      (* --- CLP(R) --- *)
      val rx = PlSolvers.clprFreshVar sv
      val mr = PlSolvers.checkpointAll sv
      val () = check ("clpr x >= 2.5", PlSolvers.clprAdd (sv, ([(1.0, rx)], ~2.5), FloatSimplex.Ge))
      val () =
        case PlSolvers.clprInf (sv, ([(1.0, rx)], 0.0)) of
          FloatSimplex.Optimal (v, false) => check ("clpr inf = 2.5", approxEq (v, 2.5, 1e~9))
        | _ => Expect.fail "clpr inf unexpected"
      val () = PlSolvers.restoreAll (sv, mr)
      val () = check ("clpr restored: inf unbounded",
                      case PlSolvers.clprInf (sv, ([(1.0, rx)], 0.0)) of
                        FloatSimplex.Unbounded => true
                      | _ => false)

      (* --- CLP(FD): 4-Queens + checkpoint/restore --- *)
      val mfd = PlSolvers.checkpointAll sv
      val dom14 = FdDomain.interval (FdDomain.Finite (z 1), FdDomain.Finite (z 4))
      val qs = List.tabulate (4, fn _ => PlSolvers.clpfdNewVar (sv, dom14))
      val () = check ("4-queens allDistinct", PlSolvers.clpfdAllDistinct (sv, qs))
      fun addDiags [] = true
        | addDiags ((i, qi) :: rest) =
            List.all (fn (j, qj) =>
              PlSolvers.clpfdLinear (sv, [(z 1, qi), (z ~1, qj)], FdSolver.Neq, z (j - i))
              andalso PlSolvers.clpfdLinear (sv, [(z 1, qi), (z ~1, qj)], FdSolver.Neq, z (i - j))) rest
            andalso addDiags rest
      val indexed = ListPair.zip ([0, 1, 2, 3], qs)
      val () = check ("4-queens diagonals", addDiags indexed)
      val qSols = PlSolvers.clpfdLabelAll (sv, {vars = qs, sel = FdSolver.FirstFail, ord = FdSolver.Up, obj = FdSolver.NoObj}, NONE)
      val () = check ("4-queens has exactly 2 solutions", List.length qSols = 2)
      val () = PlSolvers.restoreAll (sv, mfd)

      (* --- CHR store + propagation history with checkpoint/restore --- *)
      val mchr = PlSolvers.checkpointAll sv
      val c1 = PlSolvers.chrStoreAdd (sv, 10, Vector.fromList [PlTerm.Int (z 1)])
      val () = check ("chr c1 alive", PlSolvers.chrStoreAlive (sv, c1))
      val () = check ("chr history first add = true", PlSolvers.chrHistoryCheckAdd (sv, "r1", [c1]))
      val () = check ("chr history repeat = false", not (PlSolvers.chrHistoryCheckAdd (sv, "r1", [c1])))
      val mchr2 = PlSolvers.checkpointAll sv
      val () = check ("chr kill c1 = true", PlSolvers.chrStoreKill (sv, c1))
      val () = check ("chr c1 dead after kill", not (PlSolvers.chrStoreAlive (sv, c1)))
      val c2 = PlSolvers.chrStoreAdd (sv, 10, Vector.fromList [PlTerm.Int (z 2)])
      val () = check ("chr lookup sees only c2", List.length (PlSolvers.chrStoreLookup (sv, 10)) = 1)
      val () = PlSolvers.restoreAll (sv, mchr2)
      val () = check ("after restore mchr2: c1 resurrected", PlSolvers.chrStoreAlive (sv, c1))
      val () = check ("after restore mchr2: c2 undone", not (PlSolvers.chrStoreAlive (sv, c2)))
      val () = PlSolvers.restoreAll (sv, mchr)
      val () = check ("after restore mchr: history undone (can fire again)", PlSolvers.chrHistoryCheckAdd (sv, "r1", [c1]))
    in
      ()
    end

  (* ---- 5. PlTabling (Variant, Subsumption, WFS, IDG) tests ---- *)

  fun testTablingWfsAndIdg () =
    let
      val st = PlTerm.newState ()
      val tbl = PlTabling.create ()
      val piP : Wam.pi = {module = "user", name = "p", arity = 2}

      (* Variant canonicalization: p(X, X) =@= p(Y, Y), distinct from p(X, Y) *)
      val v1 = PlTerm.freshVar st
      val v2 = PlTerm.freshVar st
      val v3 = PlTerm.freshVar st
      val (id1, _, st1) = PlTabling.lookupOrCreate (tbl, st, piP, Vector.fromList [v1, v1], PlTabling.SubVariant, false)
      val (id1b, _, _) = PlTabling.lookupOrCreate (tbl, st, piP, Vector.fromList [v2, v2], PlTabling.SubVariant, false)
      val (id2, _, _) = PlTabling.lookupOrCreate (tbl, st, piP, Vector.fromList [v1, v3], PlTabling.SubVariant, false)
      val () = check ("variant calls share entry", id1 = id1b andalso st1 = PlTabling.Fresh)
      val () = check ("non-variant call gets distinct entry", id1 <> id2)

      (* Answer subsumption: SubMin *)
      val piDist : Wam.pi = {module = "user", name = "dist", arity = 2}
      val (dId, _, _) = PlTabling.lookupOrCreate (tbl, st, piDist, Vector.fromList [atomT (st, "a"), PlTerm.freshVar st], PlTabling.SubMin, false)
      val _ = PlTabling.addAnswer (tbl, st, dId, Vector.fromList [atomT (st, "b"), PlTerm.Int (z 10)], [])
      val _ = PlTabling.addAnswer (tbl, st, dId, Vector.fromList [atomT (st, "b"), PlTerm.Int (z 15)], [])
      val _ = PlTabling.addAnswer (tbl, st, dId, Vector.fromList [atomT (st, "b"), PlTerm.Int (z 4)], [])
      val distAns = PlTabling.answers (tbl, dId)
      val () = check ("SubMin keeps single minimum answer 4",
                      List.length distAns = 1
                      andalso PlTerm.termEq (Vector.sub (#skel (hd distAns), 1), PlTerm.Int (z 4)))

      (* WFS stratified 4-step simplification: p :- tnot(q). q :- r. r :- tnot(s). s. *)
      fun mkSub name =
        #1 (PlTabling.lookupOrCreate (tbl, st, {module = "user", name = name, arity = 0}, Vector.fromList [], PlTabling.SubVariant, false))
      val wp = mkSub "wp"
      val wq = mkSub "wq"
      val wr = mkSub "wr"
      val ws = mkSub "ws"
      val _ = PlTabling.addAnswer (tbl, st, wr, Vector.fromList [], [PlTabling.NegDelay ws])
      val _ = PlTabling.addAnswer (tbl, st, wq, Vector.fromList [], [PlTabling.PosDelay (wr, 0)])
      val _ = PlTabling.addAnswer (tbl, st, wp, Vector.fromList [], [PlTabling.NegDelay wq])
      val () = PlTabling.completeScc (tbl, [wr, wq, wp])
      (* Now s gets an unconditional answer -> r fails -> q fails -> p becomes unconditionally TRUE! *)
      val _ = PlTabling.addAnswer (tbl, st, ws, Vector.fromList [], [])
      val () = PlTabling.completeScc (tbl, [ws])
      val () = check ("WFS: wr simplified to failed", PlTabling.isCompletelyFailed (tbl, wr))
      val () = check ("WFS: wq simplified to failed", PlTabling.isCompletelyFailed (tbl, wq))
      val () = check ("WFS: wp simplified to unconditionally TRUE", PlTabling.hasUnconditionalAnswer (tbl, wp))

      (* WFS negative 2-cycle: cyc1 :- tnot(cyc2). cyc2 :- tnot(cyc1). -> BOTH undefined *)
      val c1 = mkSub "cyc1"
      val c2 = mkSub "cyc2"
      val _ = PlTabling.addAnswer (tbl, st, c1, Vector.fromList [], [PlTabling.NegDelay c2])
      val _ = PlTabling.addAnswer (tbl, st, c2, Vector.fromList [], [PlTabling.NegDelay c1])
      val () = PlTabling.completeScc (tbl, [c1, c2])
      val () = check ("WFS negative cycle: c1 has no uncond answer", not (PlTabling.hasUnconditionalAnswer (tbl, c1)))
      val () = check ("WFS negative cycle: c1 not failed", not (PlTabling.isCompletelyFailed (tbl, c1)))
      val resProg = PlTabling.callResidualProgram (tbl, c1)
      val () = check ("WFS residual program has 2 conditional clauses", List.length resProg = 2)

      (* IDG incremental maintenance *)
      val piEdge : Wam.pi = {module = "user", name = "edge", arity = 2}
      val piPath : Wam.pi = {module = "user", name = "path", arity = 1}
      val piReach : Wam.pi = {module = "user", name = "reach", arity = 1}
      val (ePath, _, _) = PlTabling.lookupOrCreate (tbl, st, piPath, Vector.fromList [PlTerm.freshVar st], PlTabling.SubVariant, true)
      val (eReach, _, _) = PlTabling.lookupOrCreate (tbl, st, piReach, Vector.fromList [PlTerm.freshVar st], PlTabling.SubVariant, true)
      val () = PlTabling.recordDepPi (tbl, ePath, piEdge)
      val () = PlTabling.recordDepEntry (tbl, eReach, ePath)
      val _ = PlTabling.addAnswer (tbl, st, ePath, Vector.fromList [atomT (st, "b")], [])
      val () = PlTabling.completeScc (tbl, [ePath, eReach])
      val inv = PlTabling.invalidatePi (tbl, piEdge)
      val () = check ("IDG invalidates both path and reach", List.length inv = 2)
      val () = check ("IDG isInvalid reach = true", PlTabling.isInvalid (tbl, eReach))
      val () = check ("IDG transDepends reach includes edge/2",
                      List.exists (fn p => Wam.piEq (p, piEdge)) (#pis (PlTabling.transDepends (tbl, eReach))))
      (* Lazy re-evaluation short-circuit when answers unchanged *)
      val () = PlTabling.beginReeval (tbl, ePath)
      val _ = PlTabling.addAnswer (tbl, st, ePath, Vector.fromList [atomT (st, "b")], [])
      val changedSame = PlTabling.finishReeval (tbl, ePath)
      val () = check ("IDG re-eval unchanged -> false", not changedSame)
      val () = PlTabling.beginReeval (tbl, ePath)
      val _ = PlTabling.addAnswer (tbl, st, ePath, Vector.fromList [atomT (st, "b")], [])
      val _ = PlTabling.addAnswer (tbl, st, ePath, Vector.fromList [atomT (st, "c")], [])
      (* Additional subsumption modes: SubMax, SubSum, SubFirst, SubLast, SubLattice *)
      val piAgg : Wam.pi = {module = "user", name = "agg", arity = 1}
      val (idMax, _, _) = PlTabling.lookupOrCreate (tbl, st, {module = "user", name = "agg_max", arity = 1}, Vector.fromList [PlTerm.freshVar st], PlTabling.SubMax, false)
      val _ = PlTabling.addAnswer (tbl, st, idMax, Vector.fromList [PlTerm.Int (z 3)], [])
      val _ = PlTabling.addAnswer (tbl, st, idMax, Vector.fromList [PlTerm.Int (z 9)], [])
      val _ = PlTabling.addAnswer (tbl, st, idMax, Vector.fromList [PlTerm.Int (z 5)], [])
      val () = check ("SubMax keeps 9", PlTerm.termEq (Vector.sub (#skel (hd (PlTabling.answers (tbl, idMax))), 0), PlTerm.Int (z 9)))

      val (idSum, _, _) = PlTabling.lookupOrCreate (tbl, st, {module = "user", name = "agg_sum", arity = 1}, Vector.fromList [PlTerm.freshVar st], PlTabling.SubSum, false)
      val _ = PlTabling.addAnswer (tbl, st, idSum, Vector.fromList [PlTerm.Int (z 3)], [])
      val _ = PlTabling.addAnswer (tbl, st, idSum, Vector.fromList [PlTerm.Int (z 7)], [])
      val () = check ("SubSum totals 10", PlTerm.termEq (Vector.sub (#skel (hd (PlTabling.answers (tbl, idSum))), 0), PlTerm.Int (z 10)))

      val (idLat, _, _) = PlTabling.lookupOrCreate (tbl, st, piAgg, Vector.fromList [PlTerm.freshVar st], PlTabling.SubLattice {module = "user", name = "join", arity = 3}, false)
      val _ = PlTabling.addAnswerWithJoin (tbl, st, idLat, Vector.fromList [PlTerm.Int (z 5)], [], fn (_, _) => NONE)
      val _ = PlTabling.addAnswerWithJoin (tbl, st, idLat, Vector.fromList [PlTerm.Int (z 3)], [],
                fn (a, b) =>
                  case (PlTerm.toIntInf a, PlTerm.toIntInf b) of
                    (SOME ia, SOME ib) => SOME (PlTerm.fromIntInf (IntInf.orb (ia, ib)))
                  | _ => NONE)
      val () = check ("SubLattice bitwise-or join 5|3 = 7",
                      PlTerm.termEq (Vector.sub (#skel (hd (PlTabling.answers (tbl, idLat))), 0), PlTerm.Int (z 7)))

      (* Unfounded positive cycle: u1 :- u2. u2 :- u1. u3 :- tnot(u1). -> u3 becomes TRUE *)
      val u1 = mkSub "u1"
      val u2 = mkSub "u2"
      val u3 = mkSub "u3"
      val _ = PlTabling.addAnswer (tbl, st, u3, Vector.fromList [], [PlTabling.NegDelay u1])
      val () = PlTabling.completeScc (tbl, [u1, u2])
      val () = check ("unfounded positive cycle simplifies tnot(u1) -> u3 TRUE",
                      PlTabling.hasUnconditionalAnswer (tbl, u3))
    in
      ()
    end

  fun testBuiltinsDispatchAndWiring () =
    let
      val env = PlBuiltins.createSwiEnv ()
      val st = #term env
      fun call (nm, args) = PlBuiltins.dispatch (env, nm, args)
      fun isOk (WamInterp.BuiltinOk _) = true | isOk _ = false
      fun isFail WamInterp.BuiltinFail = true | isFail _ = false

      (* functor/3, arg/3, =../2, copy_term/3, term_variables/2 *)
      val fTerm = PlTerm.freshVar st
      val () = check ("functor construct f/2", isOk (call ("functor", [fTerm, atomT (st, "f"), PlTerm.Int (z 2)])))
      val a2 = PlTerm.freshVar st
      val () = check ("arg(2, f(X,Y), 99)", isOk (call ("arg", [PlTerm.Int (z 2), fTerm, PlTerm.Int (z 99)]))
                      andalso isOk (call ("arg", [PlTerm.Int (z 2), fTerm, a2]))
                      andalso PlTerm.termEq (a2, PlTerm.Int (z 99)))
      val uList = PlTerm.freshVar st
      val () = check ("univ f(X,99) =.. [f,X,99]", isOk (call ("=..", [fTerm, uList])))
      val uBack = PlTerm.freshVar st
      val () = check ("univ reverse", isOk (call ("=..", [uBack, uList])) andalso PlTerm.termEq (uBack, fTerm))

      val attV = PlTerm.freshVar st
      val () = check ("put_attr for copy_term/3", isOk (call ("put_attr", [attV, atomT (st, "clp"), PlTerm.Int (z 7)])))
      val cpOut = PlTerm.freshVar st
      val cpGoals = PlTerm.freshVar st
      val () = check ("copy_term/3 extracts attr goal",
                      isOk (call ("copy_term_3", [str1 (st, "wrap", attV), cpOut, cpGoals]))
                      andalso isFail (call ("attvar", [cpOut]))
                      andalso not (PlTerm.termEq (cpGoals, PlTerm.Atom PlTerm.atomNil)))

      (* op/3, char_conversion/2, split_string/4, select_dict/3 *)
      val () = check ("op(500, xfx, myop)", isOk (call ("op", [PlTerm.Int (z 500), atomT (st, "xfx"), atomT (st, "myop")])))
      val opP = PlTerm.freshVar st
      val () = check ("current_op finds myop",
                      isOk (call ("current_op", [opP, atomT (st, "xfx"), atomT (st, "myop")]))
                      andalso PlTerm.termEq (opP, PlTerm.Int (z 500)))
      val () = check ("char_conversion(a, b)", isOk (call ("char_conversion", [atomT (st, "a"), atomT (st, "b")])))
      val ccOut = PlTerm.freshVar st
      val () = check ("current_char_conversion(a, b)",
                      isOk (call ("current_char_conversion", [atomT (st, "a"), ccOut]))
                      andalso PlTerm.termEq (ccOut, atomT (st, "b")))
      val spOut = PlTerm.freshVar st
      val () = check ("split_string",
                      isOk (call ("split_string", [PlTerm.String "  a, b ,c ", PlTerm.String ",", PlTerm.String " ", spOut]))
                      andalso PlTerm.termEq (spOut, PlTerm.makeList [PlTerm.String "a", PlTerm.String "b", PlTerm.String "c"]))

      (* Solver builtins dispatched via PlBuiltins.dispatch *)
      val fdV1 = PlTerm.freshVar st
      val fdV2 = PlTerm.freshVar st
      val () = check ("$clpfd_new_var 1..5", isOk (call ("$clpfd_new_var", [str2 (st, "..", PlTerm.Int (z 1), PlTerm.Int (z 5)), fdV1])))
      val () = check ("$clpfd_new_var 1..5", isOk (call ("$clpfd_new_var", [str2 (st, "..", PlTerm.Int (z 1), PlTerm.Int (z 5)), fdV2])))
      val () = check ("$clpfd_linear v1 + v2 = 9",
                      isOk (call ("$clpfd_linear", [
                        PlTerm.makeList [str2 (st, "*", PlTerm.Int (z 1), fdV1), str2 (st, "*", PlTerm.Int (z 1), fdV2)],
                        atomT (st, "eq"), PlTerm.Int (z 9)])))
      val solsOut = PlTerm.freshVar st
      val () = check ("$clpfd_label finds 2 solutions (4+5, 5+4)",
                      isOk (call ("$clpfd_label", [PlTerm.makeList [fdV1, fdV2], PlTerm.Atom PlTerm.atomNil, solsOut]))
                      andalso PlTerm.termEq (solsOut, PlTerm.makeList [
                        PlTerm.makeList [PlTerm.Int (z 4), PlTerm.Int (z 5)],
                        PlTerm.makeList [PlTerm.Int (z 5), PlTerm.Int (z 4)]]))

      (* DB mutation automatically invalidates incremental tabled subgoal via wired callback! *)
      val eidOut = PlTerm.freshVar st
      val cvOut = PlTerm.freshVar st
      val stOut = PlTerm.freshVar st
      val piT = str2 (st, "/", atomT (st, "t_reach"), PlTerm.Int (z 1))
      val piDyn = str2 (st, "/", atomT (st, "dyn_edge"), PlTerm.Int (z 2))
      val () = check ("$tbl_lookup incremental",
                      isOk (call ("$tbl_lookup", [piT, PlTerm.makeList [PlTerm.freshVar st], atomT (st, "variant"), atomT (st, "true"), eidOut, cvOut, stOut])))
      val () = check ("$tbl_record_dep_pi", isOk (call ("$tbl_record_dep_pi", [eidOut, piDyn])))
      val () = check ("$tbl_complete_scc", isOk (call ("$tbl_complete_scc", [PlTerm.makeList [eidOut]])))
      val () = check ("initially valid", isFail (call ("$tbl_is_invalid", [eidOut])))
      val () = check ("assertz dyn_edge(a,b) auto-invalidates table!",
                      isOk (call ("assertz", [str2 (st, "dyn_edge", atomT (st, "a"), atomT (st, "b"))]))
                      andalso isOk (call ("$tbl_is_invalid", [eidOut])))

      (* PlSupport prompt/forward-trail + wakeups + solver_mark/restore *)
      val () = PlSupport.rt_init_swi ()
      val sEnv = PlSupport.rt_env ()
      val sst = #term sEnv
      val wv = PlSupport.rt_fresh_var ()
      val mId = PlSupport.rt_intern_atom "my_attr"
      val _ = PlTerm.putAttr sst (wv, mId, PlTerm.Int (z 88))
      val () = check ("no wakeups yet", not (PlSupport.rt_has_wakeups ()))
      val _ = PlSupport.rt_unify (PlTerm.List (wv, PlTerm.Int (z 99)))
      val () = check ("wakeup queued after binding attvar", PlSupport.rt_has_wakeups ())
      val wList = PlSupport.rt_take_wakeups ()
      val () = check ("rt_take_wakeups drained list",
                      not (PlSupport.rt_has_wakeups ()) andalso not (PlTerm.termEq (wList, PlTerm.Atom PlTerm.atomNil)))

      val fv = PlSupport.rt_fresh_var ()
      val pMark = PlSupport.rt_trail_mark ()
      val _ = PlSupport.rt_prompt_push (PlTerm.String "p0")
      val () = check ("prompt depth = 1", PlSupport.rt_prompt_depth () = 1)
      val _ = PlSupport.rt_unify (PlTerm.List (fv, PlTerm.Int (z 55)))
      val slHandle = PlSupport.rt_trail_slice pMark
      val () = PlSupport.rt_trail_undo pMark
      val () = check ("fv unbound after trail undo",
                      case PlSupport.rt_deref fv of PlTerm.Var _ => true | _ => false)
      val () = PlSupport.rt_trail_replay slHandle
      val () = check ("fv = 55 restored by rt_trail_replay", PlTerm.termEq (fv, PlTerm.Int (z 55)))
      val popped = PlSupport.rt_prompt_pop ()
      val () = check ("prompt popped and depth = 0",
                      PlTerm.termEq (popped, PlTerm.String "p0") andalso PlSupport.rt_prompt_depth () = 0)
    in
      ()
    end

  fun testLibraryGlueAdditions () =
    let
      val env = PlBuiltins.createSwiEnv ()
      val st = #term env
      fun call (nm, args) = PlBuiltins.dispatch (env, nm, args)
      fun isOk (WamInterp.BuiltinOk _) = true | isOk _ = false
      fun isFail WamInterp.BuiltinFail = true | isFail _ = false

      (* 1. CHR flexible RuleId ($chr_history_check_add & $chr_hist_check_add) + $chr_get *)
      val cidOut = PlTerm.freshVar st
      val keyT = str2 (st, "/", atomT (st, "leq"), PlTerm.Int (z 2))
      val cTerm = str2 (st, "leq", PlTerm.Int (z 1), PlTerm.Int (z 2))
      val () = check ("$chr_add", isOk (call ("$chr_add", [PlTerm.Int (z 1), PlTerm.makeList [keyT, cTerm], cidOut])))
      val kOut = PlTerm.freshVar st
      val tOut = PlTerm.freshVar st
      val () = check ("$chr_get/3 O(1) lookup",
                      isOk (call ("$chr_get", [cidOut, kOut, tOut]))
                      andalso PlTerm.termEq (kOut, keyT)
                      andalso PlTerm.termEq (tOut, cTerm))
      val idsArg = PlTerm.makeList [cidOut]
      val () = check ("$chr_history_check_add with Int 7 succeeds first time",
                      isOk (call ("$chr_history_check_add", [PlTerm.Int (z 7), idsArg])))
      val () = check ("$chr_hist_check_add with atom 'r_7' collides with Int 7!",
                      isFail (call ("$chr_hist_check_add", [atomT (st, "r_7"), idsArg])))
      val ruleTerm = str2 (st, "$chr_rule", atomT (st, "trans"), PlTerm.Int (z 3))
      val () = check ("$chr_history_check_add with '$chr_rule'(trans, 3) succeeds first time",
                      isOk (call ("$chr_history_check_add", [ruleTerm, idsArg])))
      val () = check ("$chr_hist_check_add with atom 'trans_3' collides with '$chr_rule'(trans, 3)!",
                      isFail (call ("$chr_hist_check_add", [atomT (st, "trans_3"), idsArg])))
      val () = check ("$chr_kill then $chr_get fails",
                      isOk (call ("$chr_kill", [cidOut]))
                      andalso isFail (call ("$chr_get", [cidOut, PlTerm.freshVar st, PlTerm.freshVar st])))

      (* 2. Five $-prefixed non-recursive aliases *)
      val acOut = PlTerm.freshVar st
      val () = check ("$atom_chars", isOk (call ("$atom_chars", [atomT (st, "hi"), acOut]))
                      andalso PlTerm.termEq (acOut, PlTerm.makeList [atomT (st, "h"), atomT (st, "i")]))
      val cdOut = PlTerm.freshVar st
      val () = check ("$atom_codes", isOk (call ("$atom_codes", [atomT (st, "AB"), cdOut]))
                      andalso PlTerm.termEq (cdOut, PlTerm.makeList [PlTerm.Int (z 65), PlTerm.Int (z 66)]))
      val ncOut = PlTerm.freshVar st
      val () = check ("$number_chars", isOk (call ("$number_chars", [PlTerm.Int (z 12), ncOut]))
                      andalso PlTerm.termEq (ncOut, PlTerm.makeList [atomT (st, "1"), atomT (st, "2")]))
      val ncdOut = PlTerm.freshVar st
      val () = check ("$number_codes", isOk (call ("$number_codes", [ncdOut, PlTerm.makeList [PlTerm.Int (z 57)]]))
                      andalso PlTerm.termEq (ncdOut, PlTerm.Int (z 9)))
      val () = check ("assertz then $db_abolish",
                      isOk (call ("assertz", [str1 (st, "tmp_p", PlTerm.Int (z 1))]))
                      andalso isOk (call ("$db_abolish", [str2 (st, "/", atomT (st, "tmp_p"), PlTerm.Int (z 1))])))
      val snapOut = PlTerm.freshVar st
      val () = check ("$db_abolish cleared tmp_p/1",
                      isOk (call ("$db_snapshot", [str2 (st, "/", atomT (st, "tmp_p"), PlTerm.Int (z 1)), PlTerm.freshVar st, snapOut]))
                      andalso PlTerm.termEq (snapOut, PlTerm.Atom PlTerm.atomNil))

      (* 3. $tbl_update_answer/5 for lattice/po external join *)
      val eidOut = PlTerm.freshVar st
      val cvOut = PlTerm.freshVar st
      val stOut = PlTerm.freshVar st
      val latSpec = str1 (st, "lattice", str2 (st, "/", atomT (st, "my_join"), PlTerm.Int (z 3)))
      val () = check ("$tbl_lookup lattice",
                      isOk (call ("$tbl_lookup", [str2 (st, "/", atomT (st, "lat_p"), PlTerm.Int (z 1)),
                                                  PlTerm.makeList [PlTerm.freshVar st], latSpec, atomT (st, "false"),
                                                  eidOut, cvOut, stOut])))
      val r1 = PlTerm.freshVar st
      val () = check ("$tbl_add_answer first insert -> new(0)",
                      isOk (call ("$tbl_add_answer", [eidOut, PlTerm.makeList [PlTerm.Int (z 5)], PlTerm.Atom PlTerm.atomNil, r1]))
                      andalso PlTerm.termEq (r1, str1 (st, "new", PlTerm.Int (z 0))))
      val r2 = PlTerm.freshVar st
      val () = check ("$tbl_add_answer second insert -> needs_join",
                      isOk (call ("$tbl_add_answer", [eidOut, PlTerm.makeList [PlTerm.Int (z 3)], PlTerm.Atom PlTerm.atomNil, r2])))
      val uRes1 = PlTerm.freshVar st
      val () = check ("$tbl_update_answer to 7 -> updated(0)",
                      isOk (call ("$tbl_update_answer", [eidOut, PlTerm.Int (z 0), PlTerm.makeList [PlTerm.Int (z 7)],
                                                         PlTerm.Atom PlTerm.atomNil, uRes1]))
                      andalso PlTerm.termEq (uRes1, str1 (st, "updated", PlTerm.Int (z 0))))
      val uRes2 = PlTerm.freshVar st
      val () = check ("$tbl_update_answer same 7 -> dup(0)",
                      isOk (call ("$tbl_update_answer", [eidOut, PlTerm.Int (z 0), PlTerm.makeList [PlTerm.Int (z 7)],
                                                         PlTerm.Atom PlTerm.atomNil, uRes2]))
                      andalso PlTerm.termEq (uRes2, str1 (st, "dup", PlTerm.Int (z 0))))
      val ansList = PlTerm.freshVar st
      val () = check ("$tbl_answers reflects updated skeleton [7]",
                      isOk (call ("$tbl_answers", [eidOut, ansList]))
                      andalso PlTerm.termEq (ansList, PlTerm.makeList [
                        str3 (st, "ans", PlTerm.Int (z 0), PlTerm.makeList [PlTerm.Int (z 7)],
                              PlTerm.makeList [PlTerm.Atom PlTerm.atomNil])]))

      (* 4. rational/3 *)
      val rn1 = PlTerm.freshVar st
      val rd1 = PlTerm.freshVar st
      val () = check ("rational(5, N, D) -> 5, 1",
                      isOk (call ("rational", [PlTerm.Int (z 5), rn1, rd1]))
                      andalso PlTerm.termEq (rn1, PlTerm.Int (z 5))
                      andalso PlTerm.termEq (rd1, PlTerm.Int (z 1)))
      val rn2 = PlTerm.freshVar st
      val rd2 = PlTerm.freshVar st
      val () = check ("rational(3r4, N, D) -> 3, 4",
                      isOk (call ("rational", [PlTerm.Rat (z 3, z 4), rn2, rd2]))
                      andalso PlTerm.termEq (rn2, PlTerm.Int (z 3))
                      andalso PlTerm.termEq (rd2, PlTerm.Int (z 4)))
      val () = check ("rational(1.5, _, _) fails",
                      isFail (call ("rational", [PlTerm.Float 1.5, PlTerm.freshVar st, PlTerm.freshVar st])))
      val () = check ("rational(Var, _, _) fails",
                      isFail (call ("rational", [PlTerm.freshVar st, PlTerm.freshVar st, PlTerm.freshVar st])))

      (* 5. solverTrailHooks rewinds CLP(FD), CHR, and b_set_dict together *)
      val hooks = PlBuiltins.solverTrailHooks env
      val dVar = PlTerm.freshVar st
      val () = check ("dict_create for hooks test",
                      isOk (call ("dict_create", [dVar, atomT (st, "box"),
                        PlTerm.makeList [str2 (st, ":", atomT (st, "v"), PlTerm.Int (z 10))]])))
      val fdV = PlTerm.freshVar st
      val () = check ("fd var 1..5", isOk (call ("$clpfd_new_var", [str2 (st, "..", PlTerm.Int (z 1), PlTerm.Int (z 5)), fdV])))
      val mk = #mark hooks ()
      val () = check ("b_set_dict(v, D, 99)", isOk (call ("b_set_dict", [atomT (st, "v"), dVar, PlTerm.Int (z 99)])))
      val () = check ("$clpfd_in fdV 3..3", isOk (call ("$clpfd_in", [fdV, PlTerm.Int (z 3)])))
      val chrId2 = PlTerm.freshVar st
      val () = check ("$chr_add inside hook mark",
                      isOk (call ("$chr_add", [PlTerm.Int (z 2), PlTerm.makeList [atomT (st, "k"), atomT (st, "t")], chrId2])))
      val () = #restore hooks mk
      val dValAfter = PlTerm.freshVar st
      val () = check ("hooks.restore rewound b_set_dict -> 10",
                      isOk (call ("get_dict", [atomT (st, "v"), dVar, dValAfter]))
                      andalso PlTerm.termEq (dValAfter, PlTerm.Int (z 10)))
      val domAfter = PlTerm.freshVar st
      val () = check ("hooks.restore rewound CLP(FD) -> [1..5]",
                      isOk (call ("$clpfd_domain", [fdV, domAfter]))
                      andalso PlTerm.termEq (domAfter, PlTerm.makeList [str2 (st, "..", PlTerm.Int (z 1), PlTerm.Int (z 5))]))
      val () = check ("hooks.restore rewound CHR constraint",
                      isFail (call ("$chr_alive", [chrId2])))
    in
      ()
    end

  (* ---- 6. PlBuiltins & PlSupport ABI tests ---- *)

  fun testBuiltinsAndSupportAbi () =
    let
      val env = PlBuiltins.createSwiEnv ()
      val st = #term env
      fun call (nm, args) = PlBuiltins.dispatch (env, nm, args)
      fun isOk (WamInterp.BuiltinOk _) = true | isOk _ = false
      fun isFail WamInterp.BuiltinFail = true | isFail _ = false

      (* Flags *)
      val vBounded = PlTerm.freshVar st
      val () = check ("bounded = false", isOk (call ("current_prolog_flag", [atomT (st, "bounded"), vBounded]))
                      andalso PlTerm.termEq (vBounded, atomT (st, "false")))
      val () =
        case call ("set_prolog_flag", [atomT (st, "bounded"), atomT (st, "true")]) of
          WamInterp.BuiltinThrow b => Expect.eq (fn s => s) ("read-only flag", "permission_error(modify,flag)", fn () => errorKind (st, b))
        | _ => Expect.fail "expected permission_error for bounded"

      (* Strict ISO rejects double_quotes = string *)
      val isoEnv = PlBuiltins.createEnv ()
      val () =
        case PlBuiltins.dispatch (isoEnv, "set_prolog_flag",
               [atomT (#term isoEnv, "double_quotes"), atomT (#term isoEnv, "string")]) of
          WamInterp.BuiltinThrow b =>
            Expect.eq (fn s => s) ("strict ISO rejects double_quotes=string", "domain_error(flag_value)", fn () => errorKind (#term isoEnv, b))
        | _ => Expect.fail "expected domain_error"

      (* subsumes_term/2 ISO TC2 8.2.4 tricky shared-variable cases *)
      val sx = PlTerm.freshVar st
      val sy = PlTerm.freshVar st
      val sz = PlTerm.freshVar st
      val () = check ("subsumes_term(f(X,Y), f(Z,Z)) = true",
                      isOk (call ("subsumes_term", [str2 (st, "f", sx, sy), str2 (st, "f", sz, sz)])))
      val () = check ("subsumes_term(f(X,Y), f(Y,X)) = false",
                      isFail (call ("subsumes_term", [str2 (st, "f", sx, sy), str2 (st, "f", sy, sx)])))
      val () = check ("subsumes_term(X, f(X)) = false",
                      isFail (call ("subsumes_term", [sx, str1 (st, "f", sx)])))

      (* sort/2 and keysort/2 *)
      val sOut = PlTerm.freshVar st
      val () = check ("sort deduplicates and orders",
                      isOk (call ("sort", [PlTerm.makeList [PlTerm.Int (z 3), PlTerm.Int (z 1), PlTerm.Int (z 2), PlTerm.Int (z 1)], sOut]))
                      andalso PlTerm.termEq (sOut, PlTerm.makeList [PlTerm.Int (z 1), PlTerm.Int (z 2), PlTerm.Int (z 3)]))
      val kOut = PlTerm.freshVar st
      val kIn = PlTerm.makeList [
        str2 (st, "-", PlTerm.Int (z 2), atomT (st, "a")),
        str2 (st, "-", PlTerm.Int (z 1), atomT (st, "first")),
        str2 (st, "-", PlTerm.Int (z 1), atomT (st, "second"))
      ]
      val () = check ("keysort stable",
                      isOk (call ("keysort", [kIn, kOut]))
                      andalso PlTerm.termEq (kOut, PlTerm.makeList [
                        str2 (st, "-", PlTerm.Int (z 1), atomT (st, "first")),
                        str2 (st, "-", PlTerm.Int (z 1), atomT (st, "second")),
                        str2 (st, "-", PlTerm.Int (z 2), atomT (st, "a"))
                      ]))

      (* Unicode atom/char/code/number builtins *)
      val lamStr = Utf8.encode 0x03BB
      val capLamStr = Utf8.encode 0x039B
      val triUni = Utf8.encode 0x03BB ^ Utf8.encode 0x20AC ^ Utf8.encode 0x1F600
      val chLam = PlTerm.freshVar st
      val () = check ("char_code(Ch, 955) -> lambda",
                      isOk (call ("char_code", [chLam, PlTerm.Int (z 955)]))
                      andalso PlTerm.termEq (chLam, atomT (st, lamStr)))
      val lenOut = PlTerm.freshVar st
      val () = check ("atom_length(3 unicode scalars, 3)",
                      isOk (call ("atom_length", [atomT (st, triUni), lenOut]))
                      andalso PlTerm.termEq (lenOut, PlTerm.Int (z 3)))
      val nOut = PlTerm.freshVar st
      val () = check ("number_chars(-42, ['-','4','2'])",
                      isOk (call ("number_chars", [nOut, PlTerm.makeList [atomT (st, "-"), atomT (st, "4"), atomT (st, "2")]]))
                      andalso PlTerm.termEq (nOut, PlTerm.Int (z ~42)))

      (* SWI-7 strings & dicts including backtrackable b_set_dict vs nb_set_dict *)
      val upOut = PlTerm.freshVar st
      val () = check ("string_upper(lambda^ab, Lambda^AB)",
                      isOk (call ("string_upper", [PlTerm.String (lamStr ^ "ab"), upOut]))
                      andalso PlTerm.termEq (upOut, PlTerm.String (capLamStr ^ "AB")))
      val dVar = PlTerm.freshVar st
      val () = check ("dict_create",
                      isOk (call ("dict_create", [dVar, atomT (st, "pt"),
                        PlTerm.makeList [str2 (st, ":", atomT (st, "x"), PlTerm.Int (z 1)),
                                         str2 (st, ":", atomT (st, "y"), PlTerm.Int (z 2))]])))
      val dm = PlBuiltins.dictTrailMark env
      val () = check ("b_set_dict(x, D, 99)", isOk (call ("b_set_dict", [atomT (st, "x"), dVar, PlTerm.Int (z 99)])))
      val gx1 = PlTerm.freshVar st
      val () = check ("get_dict after b_set_dict = 99",
                      isOk (call ("get_dict", [atomT (st, "x"), dVar, gx1])) andalso PlTerm.termEq (gx1, PlTerm.Int (z 99)))
      val () = PlBuiltins.dictTrailUndo (env, dm)
      val gx2 = PlTerm.freshVar st
      val () = check ("get_dict after dictTrailUndo = 1",
                      isOk (call ("get_dict", [atomT (st, "x"), dVar, gx2])) andalso PlTerm.termEq (gx2, PlTerm.Int (z 1)))
      val () = check ("nb_set_dict(x, D, 77)", isOk (call ("nb_set_dict", [atomT (st, "x"), dVar, PlTerm.Int (z 77)])))
      val () = PlBuiltins.dictTrailUndo (env, dm)
      val gx3 = PlTerm.freshVar st
      val () = check ("nb_set_dict survives undo = 77",
                      isOk (call ("get_dict", [atomT (st, "x"), dVar, gx3])) andalso PlTerm.termEq (gx3, PlTerm.Int (z 77)))

      (* Attributed variables *)
      val av = PlTerm.freshVar st
      val () = check ("put_attr", isOk (call ("put_attr", [av, atomT (st, "dom"), PlTerm.Int (z 5)])))
      val () = check ("attvar(av)", isOk (call ("attvar", [av])))
      val aOut = PlTerm.freshVar st
      val () = check ("get_attr = 5", isOk (call ("get_attr", [av, atomT (st, "dom"), aOut])) andalso PlTerm.termEq (aOut, PlTerm.Int (z 5)))
      val () = check ("del_attrs", isOk (call ("del_attrs", [av])) andalso isFail (call ("attvar", [av])))

      (* PlSupport flat 1-arg ABI round-trip *)
      val () = PlSupport.rt_init_swi ()
      val sEnv = PlSupport.rt_env ()
      val outCap = PlIo.openStringOut (#term sEnv, #io sEnv, PlIo.defaultOpenOpts)
      val () = PlIo.setCurrentOutput (#term sEnv, #io sEnv, outCap)
      val vA = PlSupport.rt_fresh_var ()
      val resIso = PlSupport.rt_builtin_vec (Vector.fromList [
        PlTerm.String "is", vA, str2 (#term sEnv, "+", PlTerm.Int (z 20), PlTerm.Int (z 22))
      ])
      val () = check ("PlSupport rt_builtin_vec is/2 = 1", resIso = 1 andalso PlTerm.termEq (vA, PlTerm.Int (z 42)))
      val () = PlSupport.rt_print_binding (PlTerm.List (PlTerm.String "Answer", vA))
      val () = Expect.eq (fn s => s) ("PlSupport rt_print_binding", "Answer = 42", fn () => PlIo.getStringOut (#io sEnv, outCap))

      (* PlSupport catch/throw unwinds both trail and solver state *)
      val vC = PlSupport.rt_fresh_var ()
      val _ = PlSupport.rt_bump_cp_gen ()
      val _ = PlSupport.rt_catch_push (PlTerm.String "handler1")
      val _ = PlSupport.rt_unify (PlTerm.List (vC, PlTerm.Int (z 123)))
      val thrown = PlSupport.rt_catch_throw (PlTerm.String "boom")
      val () =
        case thrown of
          PlTerm.List (PlTerm.String "handler1", PlTerm.String "boom") =>
            check ("vC unwound after rt_catch_throw",
                   case PlSupport.rt_deref vC of PlTerm.Var _ => true | _ => false)
        | _ => Expect.fail "rt_catch_throw payload mismatch"

      (* Halt hook test *)
      val haltedCode = ref ~1
      val () = #haltHook sEnv := SOME (fn c => haltedCode := c)
      val () = PlSupport.rt_halt 7
      val () = check ("rt_halt invokes hook with 7", !haltedCode = 7)
    in
      ()
    end

  (* ---- 7. End-to-end WamInterp + PlBuiltins integration ---- *)

  fun testWamInterpIntegration () =
    let
      val at = PlTerm.newAtomTable ()
      val ft = PlTerm.newFunctorTable ()
      val aPlus = PlTerm.internAtom (at, "+")
      val fPlus2 = PlTerm.internFunctor (ft, aPlus, 2)
      val piCalc : Wam.pi = {module = "user", name = "calc", arity = 1}
      (* calc(X) :- X is 20 + 22. *)
      val prog : Wam.program = {
        atoms = PlTerm.atomTableToVector at,
        functors = PlTerm.functorTableToVector ft,
        procs = [{
          pi = piCalc,
          det = Wam.Det,
          shift_free = true,
          dynamic = false,
          arity = 1,
          nregs = 4,
          entry = 0,
          blocks = [{
            label = 0,
            instrs = [
              Wam.PutInt (1, z 20),
              Wam.PutInt (2, z 22),
              Wam.PutStr (3, fPlus2, [1, 2]),
              Wam.Builtin ("is", [0, 3], NONE),
              Wam.Proceed
            ]
          }]
        }],
        init = []
      }
      val envRef : PlBuiltins.runtime_env option ref = ref NONE
      (* Hook PlBuiltins using a thin adapter sharing WamInterp's PlTerm.state *)
      val lazyBuiltins : (string * WamInterp.builtin_fn) list =
        List.map (fn nm =>
          (nm, fn (pst, args) =>
            let
              val e =
                case !envRef of
                  SOME existing => existing
                | NONE =>
                    let val fresh = PlBuiltins.createEnvWithTerm (pst, false) in
                      envRef := SOME fresh; fresh
                    end
            in
              PlBuiltins.dispatch (e, nm, args)
            end)) PlBuiltins.allBuiltinNames
      val cfg : WamInterp.config = {
        steps = NONE,
        occurs_check = PlTerm.OccursFalse,
        builtins = lazyBuiltins,
        wakeup = NONE,
        dynamic = NONE
      }
      val vm = WamInterp.create (prog, cfg)
      val outVar = PlTerm.freshVar (WamInterp.state vm)
    in
      case WamInterp.runFirst (vm, piCalc, [outVar]) of
        WamInterp.Success [res] =>
          check ("WamInterp + PlBuiltins is/2 = 42", PlTerm.termEq (res, PlTerm.Int (z 42)))
      | _ => Expect.fail "WamInterp integration failed"
    end

  (* ---- 11. B52 Scaling Regression: O(1) assertz & O(1) tabling answers/consumers ---- *)

  fun testDbAndTablingScaling () =
    let
      val st = PlTerm.newState ()
      val db = PlDb.create ()
      val piScale : Wam.pi = {module = "user", name = "scale_p", arity = 1}
      val tTrue = PlTerm.Atom PlTerm.atomTrue
      val nClauses = 3000
      fun assertLoop i =
        if i >= nClauses then ()
        else
          let
            val _ = PlDb.assertz (db, st, piScale, str1 (st, "scale_p", PlTerm.Int (z i)), tTrue)
          in
            assertLoop (i + 1)
          end
      val () = assertLoop 0
      val snap = PlDb.snapshot (db, piScale, NONE)
      fun checkOrder ([], i) = i = nClauses
        | checkOrder (c :: cs, i) =
            (case #head c of
               PlTerm.Str1 (_, PlTerm.Fix k) => k = i andalso checkOrder (cs, i + 1)
             | PlTerm.Str1 (_, PlTerm.Int k) => IntInf.toInt k = i andalso checkOrder (cs, i + 1)
             | _ => false)
      val () = check ("B52 assertz preserves FIFO order across " ^ Int.toString nClauses ^ " clauses",
                      checkOrder (#clauses snap, 0))

      val tbl = PlTabling.create ()
      val piTab : Wam.pi = {module = "user", name = "scale_t", arity = 1}
      val (tid, _, _) =
        PlTabling.lookupOrCreate (tbl, st, piTab, Vector.fromList [PlTerm.freshVar st],
                                  PlTabling.SubVariant, false)
      val nAns = 2000
      fun ansLoop i =
        if i >= nAns then ()
        else
          let
            val _ = PlTabling.addAnswer (tbl, st, tid, Vector.fromList [PlTerm.Int (z i)], [])
          in
            ansLoop (i + 1)
          end
      val () = ansLoop 0
      val dupRes = PlTabling.addAnswer (tbl, st, tid, Vector.fromList [PlTerm.Int (z 1234)], [])
      val ansList = PlTabling.answers (tbl, tid)
      fun checkAns ([], i) = i = nAns
        | checkAns (a :: rest, i) =
            PlTerm.termEq (Vector.sub (#skel a, 0), PlTerm.Int (z i))
            andalso #idx a = i
            andalso checkAns (rest, i + 1)
      val () = check ("B52 addAnswer duplicate detected at existing idx",
                      case dupRes of PlTabling.AnswerDup 1234 => true | _ => false)
      val () = check ("B52 answers returns all " ^ Int.toString nAns ^ " in index order",
                      checkAns (ansList, 0))

      val nCons = 2000
      fun consLoop i =
        if i >= nCons then ()
        else
          let
            val c : PlTabling.consumer = {
              contBlob = PlTerm.Int (z i),
              targetVars = Vector.fromList [],
              delayCtx = [],
              nextAnsIdx = ref 0,
              ownerMeta = tTrue
            }
            val () = PlTabling.addConsumer (tbl, tid, c)
          in
            consLoop (i + 1)
          end
      val () = consLoop 0
      val consList = PlTabling.consumers (tbl, tid)
      fun checkCons ([], i) = i = nCons
        | checkCons (c :: rest, i) =
            PlTerm.termEq (#contBlob c, PlTerm.Int (z i))
            andalso checkCons (rest, i + 1)
      val () = check ("B52 consumers preserves registration order across " ^ Int.toString nCons ^ " entries",
                      checkCons (consList, 0))
    in
      ()
    end

  fun testFix63Runtime () =
    let
      val env = PlBuiltins.createSwiEnv ()
      val st = #term env
      val iso = PlArith.strictIsoConfig
      val overMax = IntInf.+ (PlTerm.fixMax, z 1)
      val underMin = IntInf.- (PlTerm.fixMin, z 1)
      val tMax = PlTerm.fromIntInf PlTerm.fixMax
      val tMin = PlTerm.fromIntInf PlTerm.fixMin
      val v1 = PlArith.evalToTerm (st, iso, str2 (st, "+", tMax, PlTerm.Fix 1))
      val v2 = PlArith.evalToTerm (st, iso, str2 (st, "-", tMin, PlTerm.Fix 1))
      val v3 = PlArith.evalToTerm (st, iso, str2 (st, "//", tMin, PlTerm.Fix ~1))
      val () = check ("PlArith fixMax + 1 overflows to Int",
                      case v1 of PlTerm.Int k => k = overMax | _ => false)
      val () = check ("PlArith fixMin - 1 overflows to Int",
                      case v2 of PlTerm.Int k => k = underMin | _ => false)
      val () = check ("PlArith fixMin // ~1 overflows to Int",
                      case v3 of PlTerm.Int k => k = IntInf.~ PlTerm.fixMin | _ => false)
      val () = check ("PlArith Fix == Int eq",
                      PlArith.eq (st, iso, PlTerm.Fix 123, PlTerm.Int (z 123)))
      val () = check ("PlArith Fix < overMax",
                      PlArith.lt (st, iso, tMax, v1))
      val sFix = PlIo.formatTerm (st, PlTerm.Fix ~42, PlIo.defaultWriteOpts)
      val () = check ("PlIo formats Fix ~42 as -42", sFix = "-42")
      fun call nm args = PlBuiltins.dispatch (env, nm, args)
      val () = check ("integer(Fix 7) succeeds",
                      case call "integer" [PlTerm.Fix 7] of WamInterp.BuiltinOk _ => true | _ => false)
      val () = check ("number(Fix 7) succeeds",
                      case call "number" [PlTerm.Fix 7] of WamInterp.BuiltinOk _ => true | _ => false)
    in
      ()
    end

  val tests =
    Test.describe "prolog/runtime" [
      Test.it "pl-arith-iso-core" testArithIsoCore,
      Test.it "pl-arith-rationals-and-exact-compare" testArithRationalsAndExactCompare,
      Test.it "pl-io-streams-and-term-roundtrip" testIoStreamsAndTermRoundTrip,
      Test.it "pl-db-logical-update-view" testDbLogicalUpdateView,
      Test.it "pl-solvers-and-trail-sync" testSolversAndTrailSync,
      Test.it "pl-tabling-wfs-and-idg" testTablingWfsAndIdg,
      Test.it "pl-builtins-dispatch-and-wiring" testBuiltinsDispatchAndWiring,
      Test.it "pl-library-glue-additions" testLibraryGlueAdditions,
      Test.it "pl-builtins-and-support-abi" testBuiltinsAndSupportAbi,
      Test.it "wam-interp-integration" testWamInterpIntegration,
      Test.it "b52-db-and-tabling-scaling" testDbAndTablingScaling,
      Test.it "m8-fix63-runtime" testFix63Runtime
    ]
end

structure PlRuntimeMain = Main (struct val name = "prolog/runtime" val tests = PlRuntimeTest.tests end)
val () = PlRuntimeMain.main ()
