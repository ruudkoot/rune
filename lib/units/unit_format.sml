(* Human / Pint / SI expression parser and multi-style formatter for units and
   quantities.

   Implements: UNIT_FORMAT *)
structure UnitFormat :> UNIT_FORMAT =
struct
  datatype style =
      StyleAscii
    | StyleUnicode
    | StyleLatex
    | StyleSiunitx
    | StyleUcum
    | StyleUdunits

  datatype unc_style =
      UncParen
    | UncPlusMinus
    | UncPlusMinusAscii

  type fmt_config = {
    style : style,
    sigDigits : int option,
    uncStyle : unc_style,
    uncDigits : int,
    useSlash : bool,
    showKind : bool
  }

  val defaultConfig : fmt_config = {
    style = StyleAscii,
    sigDigits = NONE,
    uncStyle = UncPlusMinusAscii,
    uncDigits = 2,
    useSlash = true,
    showKind = false
  }

  val unicodeConfig : fmt_config = {
    style = StyleUnicode,
    sigDigits = NONE,
    uncStyle = UncPlusMinus,
    uncDigits = 2,
    useSlash = true,
    showKind = false
  }

  val siunitxConfig : fmt_config = {
    style = StyleSiunitx,
    sigDigits = NONE,
    uncStyle = UncPlusMinus,
    uncDigits = 2,
    useSlash = true,
    showKind = false
  }

  (* ---- Numeric Formatting Helpers ---- *)

  fun tildeToMinus (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun fmtReal (sigOpt : int option) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else if Real.== (x, 0.0) then "0"
    else
      case sigOpt of
        NONE => tildeToMinus (Real.toString x)
      | SOME k =>
          let
            val d = Int.max (1, Int.min (17, k))
          in
            tildeToMinus (Real.fmt (StringCvt.GEN (SOME d)) x)
          end

  (* ---- Unicode Superscript & Symbol Normalization ---- *)

  (* Converts UTF-8 superscript sequences inside a unit expression into ^(...) *)
  fun normalizeSuperscripts (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new (n + 16)
      fun isSupAt i =
        if i + 1 < n andalso String.sub (s, i) = #"\194" then
          let val b = String.sub (s, i + 1)
          in
            if b = #"\185" then SOME (#"1", i + 2)
            else if b = #"\178" then SOME (#"2", i + 2)
            else if b = #"\179" then SOME (#"3", i + 2)
            else NONE
          end
        else if i + 2 < n andalso String.sub (s, i) = #"\226" andalso String.sub (s, i + 1) = #"\129" then
          let val b = String.sub (s, i + 2)
          in
            if b = #"\176" then SOME (#"0", i + 3)
            else if b = #"\180" then SOME (#"4", i + 3)
            else if b = #"\181" then SOME (#"5", i + 3)
            else if b = #"\182" then SOME (#"6", i + 3)
            else if b = #"\183" then SOME (#"7", i + 3)
            else if b = #"\184" then SOME (#"8", i + 3)
            else if b = #"\185" then SOME (#"9", i + 3)
            else if b = #"\186" then SOME (#"+", i + 3)
            else if b = #"\187" then SOME (#"-", i + 3)
            else if b = #"\132" then SOME (#"/", i + 3)
            else NONE
          end
        else NONE
      fun collectSup (i, acc) =
        case isSupAt i of
          SOME (ch, nextI) => collectSup (nextI, ch :: acc)
        | NONE => (String.implode (List.rev acc), i)
      fun loop i =
        if i >= n then ()
        else
          case isSupAt i of
            SOME (ch, nextI) =>
              let
                val (restSup, endI) = collectSup (nextI, [ch])
              in
                CharBuf.pushString (buf, "^(" ^ restSup ^ ")");
                loop endI
              end
          | NONE =>
              let val c = String.sub (s, i)
              in
                CharBuf.pushChar (buf, c);
                loop (i + 1)
              end
    in
      loop 0;
      CharBuf.toString buf
    end

  (* ---- Unit Expression Lexer & Parser ---- *)

  datatype tok =
      TId of string * SourcePos.span
    | TNum of real * Rational.t option * SourcePos.span
    | TPlus of SourcePos.span
    | TMinus of SourcePos.span
    | TStar of SourcePos.span
    | TSlash of SourcePos.span
    | TCaret of SourcePos.span
    | TLParen of SourcePos.span
    | TRParen of SourcePos.span
    | TSpace of SourcePos.span

  fun tokSpan t =
    case t of
      TId (_, sp) => sp
    | TNum (_, _, sp) => sp
    | TPlus sp => sp
    | TMinus sp => sp
    | TStar sp => sp
    | TSlash sp => sp
    | TCaret sp => sp
    | TLParen sp => sp
    | TRParen sp => sp
    | TSpace sp => sp

  fun mkSpan (c1, c2) : SourcePos.span = {
    source = NONE,
    startPos = {byteOffset = IntInf.fromInt (c1 - 1), bitOffset = 0, line = 1, column = c1},
    endPos = {byteOffset = IntInf.fromInt (c2 - 1), bitOffset = 0, line = 1, column = c2}
  }

  fun parseStrictReal (s : string) : real option =
    let
      val trimmed = Ascii.trim s
    in
      if trimmed = "" then NONE
      else
        case Real.scan Substring.getc (Substring.full trimmed) of
          SOME (v, rem) =>
            if Substring.isEmpty rem then SOME v else NONE
        | NONE => NONE
    end

  fun parseUnsignedIntInf (s : string) : IntInf.int option =
    if s = "" then NONE
    else if CharVector.all Ascii.isDigit s then IntInf.fromString s
    else NONE

  fun parseSignedIntInf (s : string) : IntInf.int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else if String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"~" then
        Option.map IntInf.~ (parseUnsignedIntInf (String.extract (s, 1, NONE)))
      else if String.sub (s, 0) = #"+" then
        parseUnsignedIntInf (String.extract (s, 1, NONE))
      else parseUnsignedIntInf s
    end

  fun parseRationalFromFloatStr (s : string) : Rational.t option =
    let
      val trimmed = Ascii.trim s
      val (neg, body) =
        if String.size trimmed > 0
           andalso (String.sub (trimmed, 0) = #"-" orelse String.sub (trimmed, 0) = #"~") then
          (true, String.extract (trimmed, 1, NONE))
        else if String.size trimmed > 0 andalso String.sub (trimmed, 0) = #"+" then
          (false, String.extract (trimmed, 1, NONE))
        else (false, trimmed)
      fun splitExp i =
        if i >= String.size body then (body, SOME (IntInf.fromInt 0))
        else if String.sub (body, i) = #"e" orelse String.sub (body, i) = #"E" then
          let
            val mant = String.substring (body, 0, i)
            val expS = String.extract (body, i + 1, NONE)
          in
            (mant, parseSignedIntInf expS)
          end
        else splitExp (i + 1)
      val (mant, expOpt) = splitExp 0
      fun splitDot i =
        if i >= String.size mant then (mant, "")
        else if String.sub (mant, i) = #"." then
          (String.substring (mant, 0, i), String.extract (mant, i + 1, NONE))
        else splitDot (i + 1)
      val (whole, frac) = splitDot 0
      val digits = whole ^ frac
    in
      case expOpt of
        NONE => NONE
      | SOME exp10Inf =>
          let
            val shiftInf = IntInf.- (exp10Inf, IntInf.fromInt (String.size frac))
          in
            if IntInf.abs shiftInf > 60 orelse String.size digits > 120 then NONE
            else
              let val shift = IntInf.toInt shiftInf
              in
                case parseUnsignedIntInf digits of
                  NONE => NONE
                | SOME iv0 =>
                    let val iv = if neg then IntInf.~ iv0 else iv0
                    in
                      if shift >= 0 then
                        SOME (Rational.fromIntInf (IntInf.* (iv, IntInf.pow (10, shift))))
                      else
                        SOME (Rational.make (iv, IntInf.pow (10, ~shift)))
                    end
              end
          end
    end

  fun isSepUtf8 (s : string, i : int) : bool =
    let
      val len = String.size s
      val c = String.sub (s, i)
    in
      (c = #"\194" andalso i + 1 < len andalso String.sub (s, i + 1) = #"\183")
      orelse (c = #"\195" andalso i + 1 < len andalso String.sub (s, i + 1) = #"\151")
      orelse (c = #"\226" andalso i + 2 < len andalso String.sub (s, i + 1) = #"\139"
              andalso String.sub (s, i + 2) = #"\133")
    end

  fun isIdentStart (s : string, i : int) : bool =
    let
      val c = String.sub (s, i)
    in
      not (isSepUtf8 (s, i))
      andalso (Ascii.isAlpha c orelse c = #"_" orelse c = #"%" orelse Char.ord c >= 128)
    end

  fun isIdentCont (s : string, i : int) : bool =
    let
      val c = String.sub (s, i)
    in
      not (isSepUtf8 (s, i))
      andalso (Ascii.isAlpha c orelse c = #"_" orelse c = #"%" orelse Char.ord c >= 128)
    end

  fun tokenize (lim : UnitLimits.t, s : string) : tok list =
    let
      val len = String.size s
      fun scan (i, acc, count) =
        if i >= len then List.rev acc
        else if count >= #maxTokens lim then
          UnitError.failAt (UnitError.LimitExceeded, mkSpan (i + 1, i + 2),
            "Unit expression exceeds maxTokens")
        else
          let
            val c = String.sub (s, i)
          in
            if Ascii.isSpace c then
              let
                fun skipSp j = if j < len andalso Ascii.isSpace (String.sub (s, j)) then skipSp (j + 1) else j
                val jEnd = skipSp (i + 1)
              in
                case acc of
                  [] => scan (jEnd, acc, count)
                | TSpace _ :: _ => scan (jEnd, acc, count)
                | _ =>
                    if jEnd >= len then List.rev acc
                    else scan (jEnd, TSpace (mkSpan (i + 1, jEnd + 1)) :: acc, count + 1)
              end
            else if c = #"*" andalso i + 1 < len andalso String.sub (s, i + 1) = #"*" then
              scan (i + 2, TCaret (mkSpan (i + 1, i + 3)) :: acc, count + 1)
            else if c = #"*" orelse c = #"." then
              scan (i + 1, TStar (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #"\194" andalso i + 1 < len andalso String.sub (s, i + 1) = #"\183" then
              scan (i + 2, TStar (mkSpan (i + 1, i + 3)) :: acc, count + 1)
            else if c = #"\195" andalso i + 1 < len andalso String.sub (s, i + 1) = #"\151" then
              scan (i + 2, TStar (mkSpan (i + 1, i + 3)) :: acc, count + 1)
            else if c = #"\226" andalso i + 2 < len andalso String.sub (s, i + 1) = #"\139"
                    andalso String.sub (s, i + 2) = #"\133" then
              scan (i + 3, TStar (mkSpan (i + 1, i + 4)) :: acc, count + 1)
            else if c = #"/" then
              scan (i + 1, TSlash (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #"^" then
              scan (i + 1, TCaret (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #"(" then
              scan (i + 1, TLParen (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #")" then
              scan (i + 1, TRParen (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #"+" then
              scan (i + 1, TPlus (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #"-" orelse c = #"~" then
              scan (i + 1, TMinus (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if Ascii.isDigit c then
              let
                fun takeDigits j = if j < len andalso Ascii.isDigit (String.sub (s, j)) then takeDigits (j + 1) else j
                val j0 = takeDigits i
                val j1 =
                  if j0 + 1 < len andalso String.sub (s, j0) = #"."
                     andalso Ascii.isDigit (String.sub (s, j0 + 1)) then
                    takeDigits (j0 + 1)
                  else j0
                val jEnd =
                  if j1 < len andalso (String.sub (s, j1) = #"e" orelse String.sub (s, j1) = #"E") then
                    let
                      val j2 =
                        if j1 + 1 < len
                           andalso (String.sub (s, j1 + 1) = #"+"
                                    orelse String.sub (s, j1 + 1) = #"-"
                                    orelse String.sub (s, j1 + 1) = #"~") then
                          j1 + 2
                        else j1 + 1
                      val j3 = takeDigits j2
                    in
                      if j3 > j2 then j3 else j1
                    end
                  else j1
                val txt = String.substring (s, i, jEnd - i)
                val sp = mkSpan (i + 1, jEnd + 1)
                val rv =
                  case parseStrictReal txt of
                    SOME r => r
                  | NONE => UnitError.failAt (UnitError.ParseError, sp, "Invalid number '" ^ txt ^ "'")
                val qOpt = parseRationalFromFloatStr txt
              in
                scan (jEnd, TNum (rv, qOpt, sp) :: acc, count + 1)
              end
            else if isIdentStart (s, i) then
              let
                fun takeId j =
                  if j < len andalso isIdentCont (s, j) then takeId (j + 1) else j
                val jEnd = takeId (i + 1)
                val txt = String.substring (s, i, jEnd - i)
                val sp = mkSpan (i + 1, jEnd + 1)
              in
                if txt = "per" then scan (jEnd, TSlash sp :: acc, count + 1)
                else scan (jEnd, TId (txt, sp) :: acc, count + 1)
              end
            else
              UnitError.failAt (UnitError.ParseError, mkSpan (i + 1, i + 2),
                "Unexpected character '" ^ Char.toString c ^ "' in unit expression")
          end
    in
      scan (0, [], 0)
    end

  fun resolveIdent (reg : UnitRegistry.t, id : string) : Unit.t option =
    case UnitRegistry.lookupWithPrefix (reg, id) of
      SOME u => SOME u
    | NONE =>
        (case id of
          "%" => SOME SiUnits.percent
        | "percent" => SOME SiUnits.percent
        | "ppm" => SOME SiUnits.ppm
        | "ppb" => SOME SiUnits.ppb
        | "dimensionless" => SOME Unit.dimensionless
        | "unity" => SOME Unit.dimensionless
        | "ohm" => UnitRegistry.lookupWithPrefix (reg, "Ohm")
        | "kWh" => SOME SiUnits.kilowattHour
        | "acre" => SOME SiUnits.acre
        | "ozt" => SOME SiUnits.troyOunce
        | "delta_degC" => SOME SiUnits.deltaDegC
        | "delta_degF" => SOME SiUnits.deltaDegF
        | "\206\148\194\176C" => SOME SiUnits.deltaDegC
        | "\206\148\194\176F" => SOME SiUnits.deltaDegF
        | "\194\176C" => SOME SiUnits.degC
        | "\194\176F" => SOME SiUnits.degF
        | "\194\176" => SOME SiUnits.degree
        | _ => NONE)

  fun parseUnitWith {registry : UnitRegistry.t, limits : UnitLimits.t} (text : string) : Unit.t =
    let
      val () = UnitLimits.validate limits
      val () =
        if String.size text > #maxInputBytes limits then
          UnitError.fail (UnitError.LimitExceeded, "Unit expression exceeds maxInputBytes")
        else ()
      val norm = normalizeSuperscripts (Ascii.trim text)
      val () =
        if norm = "" then UnitError.fail (UnitError.ParseError, "Empty unit expression")
        else ()
      val toks = tokenize (limits, norm)
      val termCountRef = ref 0
      fun bumpTerms sp =
        let val c = !termCountRef + 1
        in
          if c > #maxTerms limits then
            UnitError.failAt (UnitError.LimitExceeded, sp, "Unit expression exceeds maxTerms")
          else termCountRef := c
        end

      fun intInfBitLen (x : IntInf.int) : int =
        let val ax = IntInf.abs x
        in if ax = 0 then 0 else IntInf.log2 ax + 1 end

      fun checkUnitBounds (sp : SourcePos.span, u : Unit.t) : Unit.t =
        let
          val () =
            if List.length (Unit.terms u) > #maxTerms limits then
              UnitError.failAt (UnitError.LimitExceeded, sp, "Unit expression exceeds maxTerms")
            else ()
          val () =
            case Unit.factor u of
              Unit.ExactFactor {rat, ...} =>
                let val maxB = #maxFactorBits limits
                in
                  if intInfBitLen (Rational.num rat) > maxB
                     orelse intInfBitLen (Rational.den rat) > maxB then
                    UnitError.failAt (UnitError.LimitExceeded, sp,
                      "Unit factor exceeds maxFactorBits (" ^ Int.toString maxB ^ ")")
                  else ()
                end
            | Unit.MeasuredFactor _ => ()
        in
          u
        end

      fun stripSp (TSpace _ :: rest) = stripSp rest
        | stripSp ts = ts

      fun isSignedIntNum (rv : real, qOpt : Rational.t option) : IntInf.int option =
        case qOpt of
          SOME q => if Rational.isInt q then SOME (Rational.num q) else NONE
        | NONE =>
            if Real.isFinite rv andalso Real.== (rv, Real.realRound rv) then
              (SOME (Real.toLargeInt IEEEReal.TO_NEAREST rv) handle Overflow => NONE)
            else NONE

      fun parseSignedNum ts =
        case ts of
          TMinus _ :: TNum (rv, qOpt, sp) :: rest =>
            (Option.map Rational.~ qOpt, ~rv, sp, rest)
        | TPlus _ :: TNum (rv, qOpt, sp) :: rest =>
            (qOpt, rv, sp, rest)
        | TNum (rv, qOpt, sp) :: rest =>
            (qOpt, rv, sp, rest)
        | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected number")
        | [] => UnitError.fail (UnitError.ParseError, "Unexpected end of unit expression")

      fun requireExactExp (qOpt, rv, sp) : Rational.t =
        case qOpt of
          SOME q => q
        | NONE =>
            if not (Real.isFinite rv) orelse Real.abs rv > Real.fromInt (#maxExponentNum limits) then
              UnitError.failAt (UnitError.LimitExceeded, sp, "Exponent exceeds UnitLimits")
            else
              UnitError.failAt (UnitError.ParseError, sp, "Exponent must be an exact rational")

      fun parseExponent ts =
        case stripSp ts of
          TLParen sp :: rest =>
            let
              val (qOpt, rv, spEnd, r1) = parseSignedNum (stripSp rest)
              val q = requireExactExp (qOpt, rv, spEnd)
              val (qFin, rFin) =
                case stripSp r1 of
                  TSlash _ :: r2 =>
                    let
                      val (qDenOpt, rvDen, spDen, r3) = parseSignedNum (stripSp r2)
                      val qDen = requireExactExp (qDenOpt, rvDen, spDen)
                    in
                      if Rational.isZero qDen then
                        UnitError.failAt (UnitError.Overflow, spEnd, "Zero denominator in exponent")
                      else (Rational./ (q, qDen), r3)
                    end
                | r => (q, r)
            in
              case stripSp rFin of
                TRParen _ :: rOut => (qFin, sp, rOut)
              | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected ')' after exponent")
              | [] => UnitError.failAt (UnitError.ParseError, sp, "Unclosed '(' in exponent")
            end
        | ts' =>
            let
              val (qOpt, rv, sp, rest) = parseSignedNum ts'
            in
              case isSignedIntNum (rv, qOpt) of
                SOME n => (Rational.fromIntInf n, sp, rest)
              | NONE =>
                  if not (Real.isFinite rv) orelse Real.abs rv > Real.fromInt (#maxExponentNum limits) then
                    UnitError.failAt (UnitError.LimitExceeded, sp, "Exponent exceeds UnitLimits")
                  else
                    UnitError.failAt (UnitError.ParseError, sp, "Non-integer exponent must be parenthesized")
            end

      fun parseAtom (depth : int, ts : tok list) : Unit.t * tok list =
        if depth > #maxDepth limits then
          UnitError.fail (UnitError.LimitExceeded, "Parenthesis nesting exceeds maxDepth")
        else
          case stripSp ts of
            TLParen sp :: rest =>
              let
                val (u, r1) = parseMulDiv (depth + 1, rest)
              in
                case stripSp r1 of
                  TRParen _ :: r2 => (u, r2)
                | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected ')'")
                | [] => UnitError.failAt (UnitError.ParseError, sp, "Unclosed '('")
              end
          | TId (id, sp) :: rest =>
              let
                val () = bumpTerms sp
                val u0 =
                  case resolveIdent (registry, id) of
                    SOME u => u
                  | NONE =>
                      UnitError.failAt (UnitError.UnknownUnit, sp,
                        "Unknown unit '" ^ id ^ "'")
              in
                case rest of
                  TNum (rv, qOpt, spE) :: r1 =>
                    (case isSignedIntNum (rv, qOpt) of
                      SOME eVal =>
                        if IntInf.abs eVal > IntInf.fromInt (#maxExponentNum limits) then
                          UnitError.failAt (UnitError.LimitExceeded, spE, "Exponent exceeds maxExponentNum")
                        else (Unit.powRatWith limits (u0, Rational.fromIntInf eVal), r1)
                    | NONE => (u0, rest))
                | _ => (u0, rest)
              end
          | TNum (rv, qOpt, sp) :: rest =>
              let
                val () = bumpTerms sp
                val () =
                  if not (Real.isFinite rv) orelse rv <= 0.0 then
                    UnitError.failAt (UnitError.InvalidArgument, sp,
                      "Numeric unit multiplier must be positive and finite")
                  else ()
                val fac =
                  case qOpt of
                    SOME q =>
                      let
                        val maxB = #maxFactorBits limits
                        val () =
                          if intInfBitLen (Rational.num q) > maxB
                             orelse intInfBitLen (Rational.den q) > maxB then
                            UnitError.failAt (UnitError.LimitExceeded, sp,
                              "Numeric unit factor exceeds maxFactorBits")
                          else ()
                      in
                        Unit.factorFromRational q
                      end
                  | NONE => Unit.factorMeasured (rv, 0.0)
                val sym = fmtReal NONE rv
              in
                (Unit.derived {name = sym, symbol = sym, factor = fac, dim = Dimension.one}, rest)
              end
          | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected unit")
          | [] => UnitError.fail (UnitError.ParseError, "Unexpected end of unit expression")

      and parsePower (depth : int, ts : tok list) : Unit.t * tok list =
        let
          val (lhs, rest) = parseAtom (depth, ts)
        in
          case stripSp rest of
            TCaret _ :: r1 =>
              let
                val (q, spQ, r2) = parseExponent r1
                val maxN = IntInf.fromInt (#maxExponentNum limits)
                val maxD = IntInf.fromInt (#maxExponentDen limits)
                val () =
                  if IntInf.abs (Rational.num q) > maxN orelse Rational.den q > maxD then
                    UnitError.failAt (UnitError.LimitExceeded, spQ, "Exponent exceeds UnitLimits")
                  else ()
              in
                (Unit.powRatWith limits (lhs, q), r2)
              end
          | _ => (lhs, rest)
        end

      and parseMulDiv (depth : int, ts : tok list) : Unit.t * tok list =
        let
          val (first, rest) = parsePower (depth, ts)
          fun loop (acc, r) =
            case r of
              TStar sp :: r1 =>
                let val (rhs, r2) = parsePower (depth, r1)
                in loop (checkUnitBounds (sp, Unit.mul (acc, rhs)), r2) end
            | TSlash sp :: r1 =>
                let val (rhs, r2) = parsePower (depth, r1)
                in loop (checkUnitBounds (sp, Unit.divOp (acc, rhs)), r2) end
            | TSpace sp :: r1 =>
                (case r1 of
                  [] => (acc, [])
                | TRParen _ :: _ => (acc, r1)
                | TStar _ :: _ => loop (acc, r1)
                | TSlash _ :: _ => loop (acc, r1)
                | _ =>
                    let val (rhs, r2) = parsePower (depth, r1)
                    in loop (checkUnitBounds (sp, Unit.mul (acc, rhs)), r2) end)
            | _ => (acc, r)
        in
          loop (first, rest)
        end

      val (u, rem) = parseMulDiv (0, toks)
    in
      case stripSp rem of
        [] => u
      | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Unexpected trailing token in unit expression")
    end

  fun parseUnit (text : string) : Unit.t =
    parseUnitWith {registry = UnitRegistry.default, limits = UnitLimits.default} text

  (* ---- Quantity / Point / Exact / Uncertain / Mixed Parsers ---- *)

  fun scanLeadingReal (s : string, start : int) : (real * int) option =
    let
      val len = String.size s
      fun skipSp i = if i < len andalso Ascii.isSpace (String.sub (s, i)) then skipSp (i + 1) else i
      val i0 = skipSp start
    in
      if i0 >= len then NONE
      else
        let
          val i1 =
            if String.sub (s, i0) = #"+" orelse String.sub (s, i0) = #"-" orelse String.sub (s, i0) = #"~" then
              i0 + 1
            else i0
          fun takeDigits j = if j < len andalso Ascii.isDigit (String.sub (s, j)) then takeDigits (j + 1) else j
          val j0 = takeDigits i1
          val j1 =
            if j0 < len andalso String.sub (s, j0) = #"." then takeDigits (j0 + 1) else j0
        in
          if j0 = i1 andalso j1 = j0 then NONE
          else
            let
              val jEnd =
                if j1 < len andalso (String.sub (s, j1) = #"e" orelse String.sub (s, j1) = #"E") then
                  let
                    val j2 =
                      if j1 + 1 < len
                         andalso (String.sub (s, j1 + 1) = #"+"
                                  orelse String.sub (s, j1 + 1) = #"-"
                                  orelse String.sub (s, j1 + 1) = #"~") then
                        j1 + 2
                      else j1 + 1
                    val j3 = takeDigits j2
                  in
                    if j3 > j2 then j3 else j1
                  end
                else j1
              val raw = String.substring (s, i0, jEnd - i0)
            in
              case parseStrictReal raw of
                SOME rv => SOME (rv, jEnd)
              | NONE => NONE
            end
        end
    end

  fun parseQuantityWith {registry : UnitRegistry.t, limits : UnitLimits.t} (text : string) : Quantity.t =
    let
      val () = UnitLimits.validate limits
      val () =
        if String.size text > #maxInputBytes limits then
          UnitError.fail (UnitError.LimitExceeded, "Quantity string exceeds maxInputBytes")
        else ()
    in
      case scanLeadingReal (text, 0) of
        NONE => UnitError.fail (UnitError.ParseError, "Expected numeric value in quantity '" ^ text ^ "'")
      | SOME (v, idx) =>
          let
            val rest = Ascii.trim (String.extract (text, idx, NONE))
            val u =
              if rest = "" then Unit.dimensionless
              else parseUnitWith {registry = registry, limits = limits} rest
          in
            Quantity.make (v, u)
          end
    end

  fun parseQuantity (text : string) : Quantity.t =
    parseQuantityWith {registry = UnitRegistry.default, limits = UnitLimits.default} text

  fun parsePoint (text : string) : Quantity.point =
    let
      val () =
        if String.size text > #maxInputBytes UnitLimits.default then
          UnitError.fail (UnitError.LimitExceeded, "Point string exceeds maxInputBytes")
        else ()
    in
      case scanLeadingReal (text, 0) of
        NONE => UnitError.fail (UnitError.ParseError, "Expected numeric value in point '" ^ text ^ "'")
      | SOME (v, idx) =>
          let
            val rest = Ascii.trim (String.extract (text, idx, NONE))
            val u = if rest = "" then Unit.dimensionless else parseUnit rest
          in
            Quantity.point (v, u)
          end
    end

  fun parseExact (text : string) : ExactQuantity.t =
    let
      val () =
        if String.size text > #maxInputBytes UnitLimits.default then
          UnitError.fail (UnitError.LimitExceeded, "Exact quantity string exceeds maxInputBytes")
        else ()
      val trimmed = Ascii.trim text
      val n = String.size trimmed
      fun findSpace i =
        if i >= n then NONE
        else if Ascii.isSpace (String.sub (trimmed, i)) then SOME i
        else findSpace (i + 1)
      val (numStr, unitStr) =
        case findSpace 0 of
          NONE => (trimmed, "")
        | SOME idx => (String.substring (trimmed, 0, idx), Ascii.trim (String.extract (trimmed, idx + 1, NONE)))
      fun parseRatTok (s : string) : Rational.t =
        let
          val clean = String.map (fn #"~" => #"-" | c => c) s
        in
          case Rational.fromString clean of
            SOME q => q
          | NONE =>
              (case parseRationalFromFloatStr clean of
                SOME q => q
              | NONE => UnitError.fail (UnitError.ParseError, "Invalid exact rational '" ^ s ^ "'"))
        end
      val q =
        case String.fields (fn c => c = #"/") numStr of
          [a] => parseRatTok a
        | [a, b] =>
            let
              val qa = parseRatTok a
              val qb = parseRatTok b
            in
              if Rational.isZero qb then UnitError.fail (UnitError.Overflow, "Division by zero in exact scalar")
              else Rational./ (qa, qb)
            end
        | _ => UnitError.fail (UnitError.ParseError, "Malformed rational literal '" ^ numStr ^ "'")
      val u = if unitStr = "" then Unit.dimensionless else parseUnit unitStr
    in
      ExactQuantity.make (q, u)
    end

  fun parseUncertain (text : string) : UncertainQuantity.t =
    let
      val () =
        if String.size text > #maxInputBytes UnitLimits.default then
          UnitError.fail (UnitError.LimitExceeded, "Uncertain quantity string exceeds maxInputBytes")
        else ()
      val trimmed = Ascii.trim text
      val len = String.size trimmed
      val () =
        if len = 0 then UnitError.fail (UnitError.ParseError, "Empty uncertain quantity")
        else ()
      fun findSub (pat : string) : int option =
        let
          val m = String.size pat
          fun lp i =
            if i + m > len then NONE
            else if String.substring (trimmed, i, m) = pat then SOME i
            else lp (i + 1)
        in
          lp 0
        end
      fun parsePlusMinusSplit (idx : int, sepLen : int) =
        let
          val leftRaw = Ascii.trim (String.substring (trimmed, 0, idx))
          val hasOpenParen = String.size leftRaw > 0 andalso String.sub (leftRaw, 0) = #"("
          val leftStr =
            if hasOpenParen then Ascii.trim (String.extract (leftRaw, 1, NONE))
            else leftRaw
          val rightStr = Ascii.trim (String.extract (trimmed, idx + sepLen, NONE))
          val v =
            case scanLeadingReal (leftStr, 0) of
              SOME (rv, endI) =>
                if Ascii.trim (String.extract (leftStr, endI, NONE)) = "" then rv
                else UnitError.fail (UnitError.ParseError, "Unexpected text in uncertain value '" ^ leftStr ^ "'")
            | NONE => UnitError.fail (UnitError.ParseError, "Invalid nominal value '" ^ leftStr ^ "'")
          val (unc, unitStart) =
            case scanLeadingReal (rightStr, 0) of
              SOME pair => pair
            | NONE => UnitError.fail (UnitError.ParseError, "Invalid uncertainty value '" ^ rightStr ^ "'")
          val rem = Ascii.trim (String.extract (rightStr, unitStart, NONE))
          val rem2 =
            if hasOpenParen then
              if String.size rem > 0 andalso String.sub (rem, 0) = #")" then
                Ascii.trim (String.extract (rem, 1, NONE))
              else UnitError.fail (UnitError.ParseError, "Unclosed '(' in uncertain quantity")
            else rem
          val u = if rem2 = "" then Unit.dimensionless else parseUnit rem2
        in
          UncertainQuantity.fromValUnc {value = v, stdUnc = unc, unit = u, tag = NONE}
        end
      (* Recognize PDG parenthesis notation ONLY when '(' immediately follows a
         leading numeric mantissa (no intervening whitespace or unit tokens). *)
      fun findPdgParen () : int option =
        let
          fun lp i =
            if i >= len then NONE
            else
              let val c = String.sub (trimmed, i)
              in
                if c = #"(" then
                  if i > 0 then SOME i else NONE
                else if Ascii.isDigit c orelse c = #"."
                        orelse (i = 0 andalso (c = #"+" orelse c = #"-" orelse c = #"~")) then
                  lp (i + 1)
                else NONE
              end
        in
          lp 0
        end
    in
      case findSub "+/-" of
        SOME idx => parsePlusMinusSplit (idx, 3)
      | NONE =>
          (case findSub "\194\177" of
            SOME idx => parsePlusMinusSplit (idx, 2)
          | NONE =>
              case findPdgParen () of
                SOME lp =>
                  let
                    fun findRP i =
                      if i >= len then NONE
                      else if String.sub (trimmed, i) = #")" then SOME i
                      else findRP (i + 1)
                  in
                    case findRP (lp + 1) of
                      NONE => UnitError.fail (UnitError.ParseError, "Unclosed '(' in uncertain quantity")
                    | SOME rp =>
                        let
                          val mantStr = String.substring (trimmed, 0, lp)
                          val uncDigs = Ascii.trim (String.substring (trimmed, lp + 1, rp - lp - 1))
                          val afterRP = String.extract (trimmed, rp + 1, NONE)
                          val (expVal, unitPart) =
                            if String.size afterRP > 0
                               andalso (String.sub (afterRP, 0) = #"e" orelse String.sub (afterRP, 0) = #"E") then
                              let
                                val an = String.size afterRP
                                val i1 =
                                  if an > 1 andalso (String.sub (afterRP, 1) = #"+"
                                                     orelse String.sub (afterRP, 1) = #"-"
                                                     orelse String.sub (afterRP, 1) = #"~") then 2
                                  else 1
                                fun takeD j =
                                  if j < an andalso Ascii.isDigit (String.sub (afterRP, j)) then takeD (j + 1) else j
                                val jEnd = takeD i1
                              in
                                if jEnd = i1 then
                                  UnitError.fail (UnitError.ParseError,
                                    "Expected integer exponent in PDG uncertainty: " ^ trimmed)
                                else if jEnd < an andalso String.sub (afterRP, jEnd) = #"." then
                                  UnitError.fail (UnitError.ParseError,
                                    "Non-integer exponent in PDG uncertainty: " ^ trimmed)
                                else
                                  let
                                    val expStr = String.substring (afterRP, 1, jEnd - 1)
                                    val eInf =
                                      case parseSignedIntInf expStr of
                                        SOME v => v
                                      | NONE => UnitError.fail (UnitError.ParseError, "Invalid exponent '" ^ expStr ^ "'")
                                    val () =
                                      if IntInf.abs eInf > 10000 then
                                        UnitError.fail (UnitError.Overflow, "Exponent overflows IEEE-754 real")
                                      else ()
                                  in
                                    (IntInf.toInt eInf, Ascii.trim (String.extract (afterRP, jEnd, NONE)))
                                  end
                              end
                            else (0, Ascii.trim afterRP)
                          val () =
                            if uncDigs = "" orelse not (CharVector.all Ascii.isDigit uncDigs) then
                              UnitError.fail (UnitError.ParseError,
                                "Expected digits inside '()' for PDG uncertainty: " ^ trimmed)
                            else ()
                          val fracCount =
                            case String.fields (fn c => c = #".") mantStr of
                              [_] => 0
                            | [_, frac] => String.size frac
                            | _ => UnitError.fail (UnitError.ParseError, "Invalid mantissa '" ^ mantStr ^ "'")
                          val mantReal =
                            case parseStrictReal mantStr of
                              SOME r => r
                            | NONE => UnitError.fail (UnitError.ParseError, "Invalid mantissa '" ^ mantStr ^ "'")
                          val uncIntReal =
                            case parseUnsignedIntInf uncDigs of
                              SOME n => Real.fromLargeInt n
                            | NONE => UnitError.fail (UnitError.ParseError, "Invalid uncertainty digits")
                          fun intToAsciiStr (n : int) : string =
                            if n < 0 then "-" ^ Int.toString (~n) else Int.toString n
                          val valFinal =
                            if expVal = 0 then mantReal
                            else
                              case parseStrictReal (mantStr ^ "e" ^ intToAsciiStr expVal) of
                                SOME r => r
                              | NONE => mantReal * Math.pow (10.0, Real.fromInt expVal)
                          val uncExp = expVal - fracCount
                          val uncFinal =
                            if uncExp = 0 then uncIntReal
                            else
                              case parseStrictReal (uncDigs ^ "e" ^ intToAsciiStr uncExp) of
                                SOME r => r
                              | NONE => uncIntReal * Math.pow (10.0, Real.fromInt uncExp)
                          val u = if unitPart = "" then Unit.dimensionless else parseUnit unitPart
                        in
                          UncertainQuantity.fromValUnc {
                            value = valFinal, stdUnc = uncFinal, unit = u, tag = NONE
                          }
                        end
                  end
              | NONE =>
                  UncertainQuantity.fromQuantity (parseQuantity trimmed))
    end

  fun parseMixed (text : string) : Quantity.t list =
    let
      val lim = UnitLimits.default
      val () =
        if String.size text > #maxInputBytes lim then
          UnitError.fail (UnitError.LimitExceeded, "Mixed quantity string exceeds maxInputBytes")
        else ()
      val trimmed = Ascii.trim text
      val len = String.size trimmed
      fun scanPairs (i, acc, cnt) =
        if i >= len then List.rev acc
        else if cnt >= #maxTerms lim then
          UnitError.fail (UnitError.LimitExceeded, "Mixed quantity exceeds maxTerms")
        else
          case scanLeadingReal (trimmed, i) of
            NONE =>
              UnitError.fail (UnitError.ParseError,
                "Expected numeric value in mixed quantity at '" ^ String.extract (trimmed, i, NONE) ^ "'")
          | SOME (v, afterNum) =>
              let
                fun skipSp j = if j < len andalso Ascii.isSpace (String.sub (trimmed, j)) then skipSp (j + 1) else j
                val uStart = skipSp afterNum
                (* Consume unit expression until whitespace followed by a digit/sign *)
                fun findUnitEnd j =
                  if j >= len then len
                  else if Ascii.isSpace (String.sub (trimmed, j)) then
                    let val k = skipSp j
                    in
                      if k >= len then len
                      else
                        let val ck = String.sub (trimmed, k)
                        in
                          if Ascii.isDigit ck orelse ck = #"+" orelse ck = #"-" orelse ck = #"~" then j
                          else findUnitEnd k
                        end
                    end
                  else findUnitEnd (j + 1)
                val uEnd = findUnitEnd uStart
                val uStr = Ascii.trim (String.substring (trimmed, uStart, uEnd - uStart))
                val u = if uStr = "" then Unit.dimensionless else parseUnit uStr
                val q = Quantity.make (v, u)
              in
                scanPairs (skipSp uEnd, q :: acc, cnt + 1)
              end
      val parts = scanPairs (0, [], 0)
    in
      case parts of
        [] => UnitError.fail (UnitError.ParseError, "Empty mixed quantity string")
      | first :: rest =>
          (List.app (fn q => ignore (Quantity.add (first, q))) rest; parts)
    end

  (* ---- Formatting Helpers ---- *)

  fun unicodeSupChar c =
    case c of
      #"0" => "\226\129\176"
    | #"1" => "\194\185"
    | #"2" => "\194\178"
    | #"3" => "\194\179"
    | #"4" => "\226\129\180"
    | #"5" => "\226\129\181"
    | #"6" => "\226\129\182"
    | #"7" => "\226\129\183"
    | #"8" => "\226\129\184"
    | #"9" => "\226\129\185"
    | #"-" => "\226\129\187"
    | #"+" => "\226\129\186"
    | #"/" => "\226\129\132"
    | _ => Char.toString c

  fun toUnicodeSup (s : string) : string =
    String.concat (List.map unicodeSupChar (String.explode s))

  fun ratToAsciiStr (q : Rational.t) : string =
    if Rational.isInt q then tildeToMinus (IntInf.toString (Rational.num q))
    else tildeToMinus (Rational.toString q)

  fun latexPrefix (p : Unit.prefix) : string =
    if #symbol p = "u" then "\\mu" else "\\mathrm{" ^ #symbol p ^ "}"

  fun latexAtom (sym : string) : string =
    case sym of
      "Ohm" => "\\Omega"
    | "ohm" => "\\Omega"
    | "degC" => "^{\\circ}\\mathrm{C}"
    | "degF" => "^{\\circ}\\mathrm{F}"
    | "degRe" => "^{\\circ}\\mathrm{Re}"
    | "deg" => "^{\\circ}"
    | "Angstrom" => "\\text{\\AA}"
    | "%" => "\\%"
    | _ => "\\mathrm{" ^ sym ^ "}"

  fun unicodeAtom (sym : string) : string =
    case sym of
      "Ohm" => "\206\169"
    | "ohm" => "\206\169"
    | "degC" => "\194\176C"
    | "degF" => "\194\176F"
    | "degRe" => "\194\176Re"
    | "deg" => "\194\176"
    | "Angstrom" => "\195\133"
    | "delta_degC" => "\206\148\194\176C"
    | "delta_degF" => "\206\148\194\176F"
    | _ => sym

  fun siunitxPrefix (p : Unit.prefix) : string =
    if #name p = "deka" then "\\deca" else "\\" ^ #name p

  fun siunitxAtom (sym : string) : string =
    case sym of
      "m" => "\\metre"
    | "kg" => "\\kilogram"
    | "g" => "\\gram"
    | "s" => "\\second"
    | "A" => "\\ampere"
    | "K" => "\\kelvin"
    | "mol" => "\\mole"
    | "cd" => "\\candela"
    | "Hz" => "\\hertz"
    | "N" => "\\newton"
    | "Pa" => "\\pascal"
    | "J" => "\\joule"
    | "W" => "\\watt"
    | "C" => "\\coulomb"
    | "V" => "\\volt"
    | "F" => "\\farad"
    | "Ohm" => "\\ohm"
    | "ohm" => "\\ohm"
    | "S" => "\\siemens"
    | "Wb" => "\\weber"
    | "T" => "\\tesla"
    | "H" => "\\henry"
    | "lm" => "\\lumen"
    | "lx" => "\\lux"
    | "Bq" => "\\becquerel"
    | "Gy" => "\\gray"
    | "Sv" => "\\sievert"
    | "kat" => "\\katal"
    | "rad" => "\\radian"
    | "sr" => "\\steradian"
    | "deg" => "\\degree"
    | "arcmin" => "\\arcminute"
    | "arcsec" => "\\arcsecond"
    | "L" => "\\litre"
    | "l" => "\\litre"
    | "h" => "\\hour"
    | "min" => "\\minute"
    | "d" => "\\day"
    | "t" => "\\tonne"
    | "eV" => "\\electronvolt"
    | "Da" => "\\dalton"
    | "bar" => "\\bar"
    | "%" => "\\percent"
    | "degC" => "\\celsius"
    | "degF" => "\\fahrenheit"
    | "Angstrom" => "\\angstrom"
    | "bit" => "\\bit"
    | "B" => "\\byte"
    | _ => "\\text{" ^ sym ^ "}"

  fun formatSiunitxBody (cfg : fmt_config) (u : Unit.t) : string =
    let
      val ts = Unit.terms u
      fun fmtTerm (isDenom : bool) (t : Unit.term) : string =
        let
          val pStr = case #prefix t of NONE => "" | SOME p => siunitxPrefix p
          val aStr = siunitxAtom (#symbol t)
          val base = pStr ^ aStr
          val e = if isDenom then Rational.~ (#exp t) else #exp t
        in
          if e = Rational.one then base
          else if e = Rational.fromInt 2 then base ^ "\\squared"
          else if e = Rational.fromInt 3 then base ^ "\\cubed"
          else base ^ "\\tothe{" ^ ratToAsciiStr e ^ "}"
        end
    in
      case ts of
        [] => "1"
      | _ =>
          if #useSlash cfg then
            let
              val pos = List.filter (fn t => Rational.sign (#exp t) > 0) ts
              val neg = List.filter (fn t => Rational.sign (#exp t) < 0) ts
              val posStr = String.concat (List.map (fmtTerm false) pos)
              val negStr = String.concat (List.map (fn t => "\\per" ^ fmtTerm true t) neg)
            in
              if posStr = "" andalso negStr = "" then "1"
              else posStr ^ negStr
            end
          else
            String.concat (List.map (fmtTerm false) ts)
    end

  fun formatUnitBody (cfg : fmt_config) (u : Unit.t) : string =
    case #style cfg of
      StyleUcum => Ucum.format {mode = Ucum.CaseSensitive} u
    | StyleUdunits => Udunits.format u
    | StyleSiunitx => formatSiunitxBody cfg u
    | StyleAscii =>
        if Unit.isAffine u orelse Unit.isLog u orelse Unit.isSpecial u then Unit.symbol u
        else
          let
            val ts = Unit.terms u
            fun fmtTerm isDenom (t : Unit.term) =
              let
                val p = case #prefix t of NONE => "" | SOME pr => #symbol pr
                val base = p ^ #symbol t
                val e = if isDenom then Rational.~ (#exp t) else #exp t
              in
                if e = Rational.one then base
                else if Rational.isInt e then base ^ "^" ^ ratToAsciiStr e
                else base ^ "^(" ^ ratToAsciiStr e ^ ")"
              end
          in
            case ts of
              [] => "1"
            | _ =>
                if #useSlash cfg then
                  let
                    val pos = List.filter (fn t => Rational.sign (#exp t) > 0) ts
                    val neg = List.filter (fn t => Rational.sign (#exp t) < 0) ts
                    val posStr = case pos of [] => "1" | _ => String.concatWith "*" (List.map (fmtTerm false) pos)
                  in
                    case neg of
                      [] => posStr
                    | [s] => posStr ^ "/" ^ fmtTerm true s
                    | _ => posStr ^ "/(" ^ String.concatWith "*" (List.map (fmtTerm true) neg) ^ ")"
                  end
                else
                  String.concatWith "*" (List.map (fmtTerm false) ts)
          end
    | StyleUnicode =>
        let
          val ts = Unit.terms u
          fun fmtTerm isDenom (t : Unit.term) =
            let
              val p = case #prefix t of NONE => "" | SOME pr => #unicodeSymbol pr
              val base = p ^ unicodeAtom (#symbol t)
              val e = if isDenom then Rational.~ (#exp t) else #exp t
            in
              if e = Rational.one then base
              else base ^ toUnicodeSup (ratToAsciiStr e)
            end
        in
          case ts of
            [] => "1"
          | _ =>
              if Unit.isAffine u orelse Unit.isLog u orelse Unit.isSpecial u then
                unicodeAtom (Unit.symbol u)
              else if #useSlash cfg then
                let
                  val pos = List.filter (fn t => Rational.sign (#exp t) > 0) ts
                  val neg = List.filter (fn t => Rational.sign (#exp t) < 0) ts
                  val posStr =
                    case pos of [] => "1" | _ => String.concatWith "\194\183" (List.map (fmtTerm false) pos)
                in
                  case neg of
                    [] => posStr
                  | [s] => posStr ^ "/" ^ fmtTerm true s
                  | _ => posStr ^ "/(" ^ String.concatWith "\194\183" (List.map (fmtTerm true) neg) ^ ")"
                end
              else
                String.concatWith "\194\183" (List.map (fmtTerm false) ts)
        end
    | StyleLatex =>
        let
          val ts = Unit.terms u
          fun fmtTerm isDenom (t : Unit.term) =
            let
              val p = case #prefix t of NONE => "" | SOME pr => latexPrefix pr
              val a = latexAtom (#symbol t)
              val base = p ^ a
              val e = if isDenom then Rational.~ (#exp t) else #exp t
            in
              if e = Rational.one then base
              else base ^ "^{" ^ ratToAsciiStr e ^ "}"
            end
        in
          case ts of
            [] => "1"
          | _ =>
              if Unit.isAffine u orelse Unit.isLog u orelse Unit.isSpecial u then
                latexAtom (Unit.symbol u)
              else if #useSlash cfg then
                let
                  val pos = List.filter (fn t => Rational.sign (#exp t) > 0) ts
                  val neg = List.filter (fn t => Rational.sign (#exp t) < 0) ts
                  val posStr =
                    case pos of [] => "1" | _ => String.concatWith "\\cdot " (List.map (fmtTerm false) pos)
                in
                  case neg of
                    [] => posStr
                  | _ => "\\frac{" ^ posStr ^ "}{" ^ String.concatWith "\\cdot " (List.map (fmtTerm true) neg) ^ "}"
                end
              else
                String.concatWith "\\cdot " (List.map (fmtTerm false) ts)
        end

  fun kindSuffix (cfg : fmt_config) (u : Unit.t) : string =
    if not (#showKind cfg) then ""
    else
      case Unit.kind u of
        Dimension.KindPlain => ""
      | k => " [" ^ Dimension.kindToString k ^ "]"

  fun formatUnit (cfg : fmt_config) (u : Unit.t) : string =
    let
      val body = formatUnitBody cfg u
    in
      case #style cfg of
        StyleSiunitx => "\\unit{" ^ body ^ "}" ^ kindSuffix cfg u
      | _ => body ^ kindSuffix cfg u
    end

  fun formatDimension (cfg : fmt_config) (d : Dimension.t) : string =
    case #style cfg of
      StyleUnicode =>
        let
          val exps = Dimension.exponents d
          fun fmtPair (b, e) =
            let
              val bStr =
                case b of
                  Dimension.Temperature => "\206\152"
                | _ => Dimension.baseToString b
            in
              if e = Rational.one then bStr
              else bStr ^ toUnicodeSup (ratToAsciiStr e)
            end
          val core =
            case exps of
              [] => "1"
            | _ => String.concatWith "\194\183" (List.map fmtPair exps)
        in
          if #showKind cfg andalso Dimension.kind d <> Dimension.KindPlain then
            "[" ^ core ^ "] (" ^ Dimension.kindToString (Dimension.kind d) ^ ")"
          else "[" ^ core ^ "]"
        end
    | StyleLatex =>
        let
          val exps = Dimension.exponents d
          fun fmtPair (b, e) =
            let
              val bStr =
                case b of
                  Dimension.Temperature => "\\Theta"
                | _ => "\\mathsf{" ^ Dimension.baseToString b ^ "}"
            in
              if e = Rational.one then bStr
              else bStr ^ "^{" ^ ratToAsciiStr e ^ "}"
            end
          val core =
            case exps of
              [] => "1"
            | _ => String.concatWith " " (List.map fmtPair exps)
        in
          core
        end
    | _ => Dimension.toString d

  fun formatValAndUnit (cfg : fmt_config) (valStr : string, u : Unit.t) : string =
    case #style cfg of
      StyleSiunitx =>
        "\\qty{" ^ valStr ^ "}{" ^ formatSiunitxBody cfg u ^ "}" ^ kindSuffix cfg u
    | _ =>
        let
          val uStr = formatUnitBody cfg u ^ kindSuffix cfg u
        in
          if Unit.isDimensionless u andalso uStr = "1" then valStr
          else valStr ^ " " ^ uStr
        end

  fun formatQuantity (cfg : fmt_config) (q : Quantity.t) : string =
    formatValAndUnit cfg (fmtReal (#sigDigits cfg) (Quantity.value q), Quantity.unit q)

  fun formatPoint (cfg : fmt_config) (p : Quantity.point) : string =
    formatValAndUnit cfg (fmtReal (#sigDigits cfg) (Quantity.pointValue p), Quantity.pointUnit p)

  fun formatExact (cfg : fmt_config) (q : ExactQuantity.t) : string =
    formatValAndUnit cfg (tildeToMinus (Rational.toString (ExactQuantity.value q)), ExactQuantity.unit q)

  fun formatUncertain (cfg : fmt_config) (q : UncertainQuantity.t) : string =
    let
      val u = UncertainQuantity.unit q
      val bodyNum =
        case #uncStyle cfg of
          UncParen =>
            let
              val raw = UncertainQuantity.formatParen {uncDigits = #uncDigits cfg} q
              val n = String.size raw
              fun findSp i =
                if i >= n then n
                else if String.sub (raw, i) = #" " then i
                else findSp (i + 1)
            in
              String.substring (raw, 0, findSp 0)
            end
        | UncPlusMinus =>
            let
              val d = Option.getOpt (#sigDigits cfg, 6)
              val vs = fmtReal (SOME d) (UncertainQuantity.value q)
              val us = fmtReal (SOME (Int.max (1, #uncDigits cfg))) (UncertainQuantity.stdUnc q)
            in
              case #style cfg of
                StyleLatex => vs ^ " \\pm " ^ us
              | StyleSiunitx => vs ^ " \\pm " ^ us
              | _ => vs ^ " \194\177 " ^ us
            end
        | UncPlusMinusAscii =>
            let
              val d = Option.getOpt (#sigDigits cfg, 6)
              val vs = fmtReal (SOME d) (UncertainQuantity.value q)
              val us = fmtReal (SOME (Int.max (1, #uncDigits cfg))) (UncertainQuantity.stdUnc q)
            in
              vs ^ " +/- " ^ us
            end
    in
      formatValAndUnit cfg (bodyNum, u)
    end

  fun formatMixed (cfg : fmt_config) (parts : Quantity.t list) : string =
    String.concatWith " " (List.map (formatQuantity cfg) parts)

  fun prettyUnit (cfg : fmt_config) (u : Unit.t) : unit Pretty.doc =
    Pretty.text (formatUnit cfg u)

  fun prettyQuantity (cfg : fmt_config) (q : Quantity.t) : unit Pretty.doc =
    Pretty.text (formatQuantity cfg q)

  fun prettyUncertain (cfg : fmt_config) (q : UncertainQuantity.t) : unit Pretty.doc =
    Pretty.text (formatUncertain cfg q)
end
