(* Unified Code for Units of Measure (UCUM v2.1) parser, validator, formatter,
   canonicalizer, and non-linear special unit evaluator.

   Implements: UCUM *)
structure Ucum :> UCUM =
struct
  datatype code_mode =
      CaseSensitive
    | CaseInsensitive

  type annotation = {
    text : string,
    position : int
  }

  type parsed = {
    unit : Unit.t,
    annotations : annotation list,
    arbitrary : string option,
    canonicalCode : string
  }

  val ucumVersion = UcumData.ucumVersion

  (* ---- Lookup Tables Built from UcumData ---- *)

  fun baseDimFromCode (s : string) : Dimension.base_dim =
    case s of
      "L" => Dimension.Length
    | "M" => Dimension.Mass
    | "T" => Dimension.Time
    | "I" => Dimension.Current
    | "Theta" => Dimension.Temperature
    | "N" => Dimension.Amount
    | "J" => Dimension.LuminousIntensity
    | "Info" => Dimension.Information
    | _ => Dimension.Custom s

  fun kindFromString (s : string) : Dimension.quantity_kind =
    case s of
      "" => Dimension.KindPlain
    | "Angle" => Dimension.KindAngle
    | "SolidAngle" => Dimension.KindSolidAngle
    | "Torque" => Dimension.KindTorque
    | "Energy" => Dimension.KindEnergy
    | "Frequency" => Dimension.KindFrequency
    | "AngularVelocity" => Dimension.KindAngularVelocity
    | "Activity" => Dimension.KindActivity
    | "AbsorbedDose" => Dimension.KindAbsorbedDose
    | "EquivalentDose" => Dimension.KindEquivalentDose
    | "LogRatio" => Dimension.KindLogRatio
    | _ => Dimension.KindCustom s

  fun buildDim (pairs : (string * int * int) list, kindStr : string, arbCode : string option) : Dimension.t =
    let
      val basePairs =
        List.map (fn (b, n, d) =>
          (baseDimFromCode b, Rational.make (IntInf.fromInt n, IntInf.fromInt d))) pairs
      val allPairs =
        case arbCode of
          NONE => basePairs
        | SOME c => (Dimension.Custom ("ucum:" ^ c), Rational.one) :: basePairs
      val d0 = Dimension.fromExponents allPairs
    in
      Dimension.withKind (kindFromString kindStr, d0)
    end

  fun mkPrefixRec (p : UcumData.prefix_entry) : Unit.prefix = {
    name = #name p,
    symbol = #csCode p,
    unicodeSymbol = #unicodeSymbol p,
    ucumCode = #csCode p,
    base = #base p,
    exponent = #exponent p
  }

  val prefixByCs : UcumData.prefix_entry StringMap.map =
    List.foldl (fn (p : UcumData.prefix_entry, m) =>
      StringMap.insert (m, #csCode p, p)) StringMap.empty UcumData.prefixes

  val prefixByCi : UcumData.prefix_entry StringMap.map =
    List.foldl (fn (p : UcumData.prefix_entry, m) =>
      StringMap.insert (m, #ciCode p, p)) StringMap.empty UcumData.prefixes

  val atomByCs : UcumData.atom_entry StringMap.map =
    List.foldl (fn (a : UcumData.atom_entry, m) =>
      StringMap.insert (m, #csCode a, a)) StringMap.empty UcumData.atoms

  val atomByCi : UcumData.atom_entry StringMap.map =
    List.foldl (fn (a : UcumData.atom_entry, m) =>
      StringMap.insert (m, #ciCode a, a)) StringMap.empty UcumData.atoms

  val specialSet : StringSet.set =
    List.foldl (fn (id, s) => StringSet.add (s, id)) StringSet.empty UcumData.specialIds

  (* ---- All 21 UCUM Special Non-Linear Functions ---- *)

  fun ln10 x = Math.ln x / Math.ln 10.0
  fun ln2 x = Math.ln x / Math.ln 2.0

  fun checkPos (name, y) =
    if not (Real.isFinite y) orelse y <= 0.0 then
      UnitError.fail (UnitError.LogScaleError,
        "UCUM special unit '" ^ name ^ "' requires strictly positive linear input")
    else ()

  fun checkFinite (name, y) =
    if Real.isFinite y then y
    else UnitError.fail (UnitError.Overflow,
      "UCUM special unit '" ^ name ^ "' produced non-finite value")

  fun specialUnitFromSpec (id : string, name : string, sym : string, dim : Dimension.t, prefRat : Rational.t) : Unit.t =
    let
      val s = Rational.toReal prefRat
      fun mkAffine (fRat, offRat) =
        Unit.withAffine {
          name = name,
          symbol = sym,
          factor = Unit.factorFromRational (Rational.* (fRat, prefRat)),
          offset = Unit.factorFromRational offRat,
          dim = dim
        }
      fun mkLog2 (refVal : real) =
        Unit.withSpecial {
          name = name, symbol = sym, id = "ucum:" ^ id, dim = dim,
          toLinear = fn x => checkFinite (sym, refVal * Math.pow (10.0, (x * s) / 2.0)),
          fromLinear = fn y => (checkPos (sym, y); checkFinite (sym, (2.0 * ln10 (y / refVal)) / s))
        }
      fun mkLog1 (refVal : real) =
        Unit.withSpecial {
          name = name, symbol = sym, id = "ucum:" ^ id, dim = dim,
          toLinear = fn x => checkFinite (sym, refVal * Math.pow (10.0, x * s)),
          fromLinear = fn y => (checkPos (sym, y); checkFinite (sym, ln10 (y / refVal) / s))
        }
      fun mkTan100 () =
        Unit.withSpecial {
          name = name, symbol = sym, id = "ucum:" ^ id, dim = dim,
          toLinear = fn x => checkFinite (sym, Math.atan ((x * s) / 100.0)),
          fromLinear = fn th =>
            let
              val c = Math.cos th
            in
              if not (Real.isFinite th) orelse Real.abs c < 1.0e~15 then
                UnitError.fail (UnitError.LogScaleError,
                  "UCUM special unit '" ^ sym ^ "' tan singularity at pi/2")
              else checkFinite (sym, (100.0 * Math.tan th) / s)
            end
        }
      fun mkHomeo (base : real, lnBase : real) =
        Unit.withSpecial {
          name = name, symbol = sym, id = "ucum:" ^ id, dim = dim,
          toLinear = fn x => checkFinite (sym, Math.pow (base, ~(x * s))),
          fromLinear = fn y => (checkPos (sym, y); checkFinite (sym, (~(Math.ln y / lnBase)) / s))
        }
    in
      case id of
        "Cel" => mkAffine (Rational.one, Rational.make (5463, 20))
      | "[degF]" => mkAffine (Rational.make (5, 9), Rational.make (45967, 180))
      | "[degRe]" => mkAffine (Rational.make (5, 4), Rational.make (5463, 20))
      | "[pH]" =>
          Unit.withSpecial {
            name = name, symbol = sym, id = "ucum:[pH]", dim = dim,
            toLinear = fn x => checkFinite (sym, 1000.0 * Math.pow (10.0, ~(x * s))),
            fromLinear = fn y => (checkPos (sym, y); checkFinite (sym, (~(ln10 (y / 1000.0))) / s))
          }
      | "Np" =>
          Unit.withSpecial {
            name = name, symbol = sym, id = "ucum:Np", dim = dim,
            toLinear = fn x => checkFinite (sym, Math.exp (x * s)),
            fromLinear = fn y => (checkPos (sym, y); checkFinite (sym, Math.ln y / s))
          }
      | "B" => mkLog1 1.0
      | "B[SPL]" => mkLog2 20.0e~6
      | "B[V]" => mkLog2 1.0
      | "B[mV]" => mkLog2 1.0e~3
      | "B[uV]" => mkLog2 1.0e~6
      | "B[10.nV]" => mkLog2 1.0e~8
      | "B[W]" => mkLog1 1.0
      | "B[kW]" => mkLog1 1000.0
      | "bit_s" =>
          Unit.withSpecial {
            name = name, symbol = sym, id = "ucum:bit_s", dim = dim,
            toLinear = fn x => checkFinite (sym, Math.pow (2.0, x * s)),
            fromLinear = fn y => (checkPos (sym, y); checkFinite (sym, ln2 y / s))
          }
      | "[p'diop]" => mkTan100 ()
      | "%[slope]" => mkTan100 ()
      | "[mesh_i]" =>
          Unit.withSpecial {
            name = name, symbol = sym, id = "ucum:[mesh_i]", dim = dim,
            toLinear = fn x =>
              if not (Real.isFinite x) orelse Real.== (x, 0.0) then
                UnitError.fail (UnitError.LogScaleError, "UCUM [mesh_i] requires non-zero input")
              else checkFinite (sym, 0.0254 / (x * s)),
            fromLinear = fn y =>
              if not (Real.isFinite y) orelse Real.== (y, 0.0) then
                UnitError.fail (UnitError.LogScaleError, "UCUM [mesh_i] requires non-zero input")
              else checkFinite (sym, (0.0254 / y) / s)
          }
      | "[hp'X]" => mkHomeo (10.0, Math.ln 10.0)
      | "[hp'C]" => mkHomeo (100.0, Math.ln 100.0)
      | "[hp'M]" => mkHomeo (1000.0, Math.ln 1000.0)
      | "[hp'Q]" => mkHomeo (50000.0, Math.ln 50000.0)
      | _ =>
          UnitError.fail (UnitError.UnknownUnit, "Unknown UCUM special function: " ^ id)
    end

  fun buildAtomUnit (a : UcumData.atom_entry, prefOpt : UcumData.prefix_entry option) : Unit.t =
    let
      val arbOpt = if #isArbitrary a then SOME (#csCode a) else NONE
      val dim = buildDim (#dim a, #kind a, arbOpt)
    in
      case #specialId a of
        SOME spId =>
          let
            val (sym, nm, pRat) =
              case prefOpt of
                NONE => (#csCode a, #name a, Rational.one)
              | SOME p =>
                  let
                    val pRec = mkPrefixRec p
                    val pf = Unit.prefixFactor pRec
                  in
                    (#csCode p ^ #csCode a, #name p ^ #name a, pf)
                  end
          in
            specialUnitFromSpec (spId, nm, sym, dim, pRat)
          end
      | NONE =>
          let
            val baseFac =
              case #exactRatPi a of
                SOME (nStr, dStr, piExp) =>
                  let
                    val nInf = Option.valOf (IntInf.fromString nStr)
                    val dInf = Option.valOf (IntInf.fromString dStr)
                  in
                    Unit.factorFromPi (Rational.make (nInf, dInf), Rational.fromInt piExp)
                  end
              | NONE =>
                  let
                    val (v, u) = #realFactor a
                  in
                    Unit.factorMeasured (v, u)
                  end
            val u0 = Unit.derived {
              name = #name a,
              symbol = #csCode a,
              factor = baseFac,
              dim = dim
            }
          in
            case prefOpt of
              NONE => u0
            | SOME p => Unit.withPrefix (mkPrefixRec p, u0)
          end
    end

  (* ---- Atom Resolution (c/s & c/i) ---- *)

  fun resolveAtom (mode : code_mode, sym : string)
      : (UcumData.atom_entry * UcumData.prefix_entry option) option =
    let
      val key = case mode of CaseSensitive => sym | CaseInsensitive => Ascii.toUpper sym
      val atomMap = case mode of CaseSensitive => atomByCs | CaseInsensitive => atomByCi
      val prefMap = case mode of CaseSensitive => prefixByCs | CaseInsensitive => prefixByCi
    in
      case StringMap.find (atomMap, key) of
        SOME a => SOME (a, NONE)
      | NONE =>
          let
            val n = String.size key
            fun tryPrefixLen k =
              if k <= 0 then NONE
              else
                let
                  val pStr = String.substring (key, 0, k)
                  val aStr = String.extract (key, k, NONE)
                in
                  case (StringMap.find (prefMap, pStr), StringMap.find (atomMap, aStr)) of
                    (SOME p, SOME a) =>
                      if #isMetric a then SOME (a, SOME p)
                      else tryPrefixLen (k - 1)
                  | _ => tryPrefixLen (k - 1)
                end
          in
            if n <= 1 then NONE
            else tryPrefixLen (Int.min (n - 1, 3))
          end
    end

  (* ---- UCUM Lexer & Parser ---- *)

  datatype tok =
      TDot of SourcePos.span
    | TSlash of SourcePos.span
    | TLParen of SourcePos.span
    | TRParen of SourcePos.span
    | TInt of IntInf.int * SourcePos.span
    | TTenPow of IntInf.int * SourcePos.span
    | TAtom of string * IntInf.int option * SourcePos.span

  fun tokSpan t =
    case t of
      TDot sp => sp
    | TSlash sp => sp
    | TLParen sp => sp
    | TRParen sp => sp
    | TInt (_, sp) => sp
    | TTenPow (_, sp) => sp
    | TAtom (_, _, sp) => sp

  fun mkSpan (c1, c2) : SourcePos.span = {
    source = NONE,
    startPos = {byteOffset = IntInf.fromInt (c1 - 1), bitOffset = 0, line = 1, column = c1},
    endPos = {byteOffset = IntInf.fromInt (c2 - 1), bitOffset = 0, line = 1, column = c2}
  }

  fun isSimpleUnitChar c =
    Ascii.isAlpha c orelse c = #"_" orelse c = #"%" orelse c = #"'"

  fun parseSignedDigits (s : string, startIdx : int, len : int) : (IntInf.int * int) option =
    if startIdx >= len then NONE
    else
      let
        val (sign, i0) =
          case String.sub (s, startIdx) of
            #"+" => (1, startIdx + 1)
          | #"-" => (~1, startIdx + 1)
          | _ => (1, startIdx)
        fun takeDigits j =
          if j < len andalso Ascii.isDigit (String.sub (s, j)) then takeDigits (j + 1) else j
        val jEnd = takeDigits i0
      in
        if jEnd = i0 then NONE
        else
          case IntInf.fromString (String.substring (s, i0, jEnd - i0)) of
            SOME v => SOME (if sign < 0 then IntInf.~ v else v, jEnd)
          | NONE => NONE
      end

  fun scanUcum (lim : UnitLimits.t, code : string)
      : tok list * annotation list * unit =
    let
      val len = String.size code
      val () =
        if len > #maxInputBytes lim then
          UnitError.fail (UnitError.LimitExceeded,
            "UCUM expression exceeds maxInputBytes (" ^ Int.toString (#maxInputBytes lim) ^ ")")
        else ()
      val () =
        if len = 0 then
          UnitError.fail (UnitError.ParseError, "Empty UCUM expression")
        else ()

      fun scan (i, tokAcc, annAcc, tokCount) =
        if i >= len then (List.rev tokAcc, List.rev annAcc, ())
        else if tokCount >= #maxTokens lim then
          UnitError.failAt (UnitError.LimitExceeded, mkSpan (i + 1, i + 2),
            "UCUM expression exceeds maxTokens")
        else
          let
            val c = String.sub (code, i)
          in
            if Ascii.isSpace c then
              UnitError.failAt (UnitError.ParseError, mkSpan (i + 1, i + 2),
                "Whitespace is not permitted in UCUM codes")
            else if c = #"{" then
              let
                fun scanAnn j =
                  if j >= len then
                    UnitError.failAt (UnitError.ParseError, mkSpan (i + 1, len + 1),
                      "Unterminated '{' annotation in UCUM code")
                  else
                    let
                      val cj = String.sub (code, j)
                      val ord = Char.ord cj
                    in
                      if cj = #"}" then j
                      else if cj = #"{" then
                        UnitError.failAt (UnitError.ParseError, mkSpan (j + 1, j + 2),
                          "Nested '{' inside UCUM annotation")
                      else if ord < 32 orelse ord > 126 then
                        UnitError.failAt (UnitError.ParseError, mkSpan (j + 1, j + 2),
                          "Invalid non-ASCII character inside UCUM annotation")
                      else scanAnn (j + 1)
                    end
                val jEnd = scanAnn (i + 1)
                val txt = String.substring (code, i + 1, jEnd - i - 1)
                val ann = {text = txt, position = i}
                val sp = mkSpan (i + 1, jEnd + 2)
                val standalone =
                  case tokAcc of
                    [] => true
                  | TDot _ :: _ => true
                  | TSlash _ :: _ => true
                  | TLParen _ :: _ => true
                  | _ => false
                val tokAcc' = if standalone then TInt (1, sp) :: tokAcc else tokAcc
              in
                scan (jEnd + 1, tokAcc', ann :: annAcc, if standalone then tokCount + 1 else tokCount)
              end
            else if c = #"." then
              scan (i + 1, TDot (mkSpan (i + 1, i + 2)) :: tokAcc, annAcc, tokCount + 1)
            else if c = #"/" then
              scan (i + 1, TSlash (mkSpan (i + 1, i + 2)) :: tokAcc, annAcc, tokCount + 1)
            else if c = #"(" then
              scan (i + 1, TLParen (mkSpan (i + 1, i + 2)) :: tokAcc, annAcc, tokCount + 1)
            else if c = #")" then
              scan (i + 1, TRParen (mkSpan (i + 1, i + 2)) :: tokAcc, annAcc, tokCount + 1)
            else if c = #"*" orelse c = #"^" then
              UnitError.failAt (UnitError.ParseError, mkSpan (i + 1, i + 2),
                "Unexpected operator '" ^ Char.toString c ^ "' in UCUM expression")
            else if Ascii.isDigit c then
              let
                fun takeDigits j =
                  if j < len andalso Ascii.isDigit (String.sub (code, j)) then takeDigits (j + 1) else j
                val jEnd = takeDigits i
                val numStr = String.substring (code, i, jEnd - i)
              in
                if numStr = "10" andalso jEnd < len
                   andalso (String.sub (code, jEnd) = #"*" orelse String.sub (code, jEnd) = #"^") then
                  case parseSignedDigits (code, jEnd + 1, len) of
                    SOME (expVal, kEnd) =>
                      let
                        val maxN = IntInf.fromInt (#maxExponentNum lim)
                        val sp = mkSpan (i + 1, kEnd + 1)
                        val () =
                          if IntInf.abs expVal > maxN then
                            UnitError.failAt (UnitError.LimitExceeded, sp,
                              "UCUM power-of-10 exponent exceeds maxExponentNum")
                          else ()
                      in
                        scan (kEnd, TTenPow (expVal, sp) :: tokAcc, annAcc, tokCount + 1)
                      end
                  | NONE =>
                      UnitError.failAt (UnitError.ParseError, mkSpan (jEnd + 1, jEnd + 2),
                        "Expected integer exponent after '10*'")
                else
                  case IntInf.fromString numStr of
                    SOME iv =>
                      let
                        val sp = mkSpan (i + 1, jEnd + 1)
                        val () =
                          if iv <= 0 then
                            UnitError.failAt (UnitError.InvalidArgument, sp,
                              "Numeric UCUM factor must be strictly positive")
                          else ()
                      in
                        scan (jEnd, TInt (iv, sp) :: tokAcc, annAcc, tokCount + 1)
                      end
                  | NONE =>
                      UnitError.failAt (UnitError.ParseError, mkSpan (i + 1, jEnd + 1),
                        "Invalid numeric token in UCUM")
              end
            else if isSimpleUnitChar c orelse c = #"[" then
              let
                fun scanAtom j =
                  if j >= len then j
                  else
                    let
                      val cj = String.sub (code, j)
                    in
                      if cj = #"[" then
                        let
                          fun scanBrack k =
                            if k >= len then
                              UnitError.failAt (UnitError.ParseError, mkSpan (j + 1, len + 1),
                                "Unterminated '[' in UCUM unit symbol")
                            else
                              let
                                val ck = String.sub (code, k)
                                val ord = Char.ord ck
                              in
                                if ck = #"]" then k + 1
                                else if ck = #"[" then
                                  UnitError.failAt (UnitError.ParseError, mkSpan (k + 1, k + 2),
                                    "Nested '[' in UCUM unit symbol")
                                else if ord < 33 orelse ord > 126 then
                                  UnitError.failAt (UnitError.ParseError, mkSpan (k + 1, k + 2),
                                    "Invalid character inside '['...']' UCUM symbol")
                                else scanBrack (k + 1)
                              end
                        in
                          scanAtom (scanBrack (j + 1))
                        end
                      else if isSimpleUnitChar cj then scanAtom (j + 1)
                      else j
                    end
                val symEnd = scanAtom i
                val symStr = String.substring (code, i, symEnd - i)
                val (expOpt, tokEnd) =
                  if symEnd < len then
                    let
                      val nc = String.sub (code, symEnd)
                    in
                      if nc = #"+" orelse nc = #"-" orelse Ascii.isDigit nc then
                        case parseSignedDigits (code, symEnd, len) of
                          SOME (eVal, kEnd) => (SOME eVal, kEnd)
                        | NONE =>
                            UnitError.failAt (UnitError.ParseError, mkSpan (symEnd + 1, symEnd + 2),
                              "Invalid exponent after UCUM atom '" ^ symStr ^ "'")
                      else (NONE, symEnd)
                    end
                  else (NONE, symEnd)
                val sp = mkSpan (i + 1, tokEnd + 1)
                val () =
                  case expOpt of
                    NONE => ()
                  | SOME eVal =>
                      if IntInf.abs eVal > IntInf.fromInt (#maxExponentNum lim) then
                        UnitError.failAt (UnitError.LimitExceeded, sp,
                          "UCUM atom exponent exceeds maxExponentNum")
                      else ()
              in
                scan (tokEnd, TAtom (symStr, expOpt, sp) :: tokAcc, annAcc, tokCount + 1)
              end
            else
              UnitError.failAt (UnitError.ParseError, mkSpan (i + 1, i + 2),
                "Unexpected character '" ^ Char.toString c ^ "' in UCUM expression")
          end
    in
      scan (0, [], [], 0)
    end

  fun parseWith {mode : code_mode, limits : UnitLimits.t} (code : string) : parsed =
    let
      val () = UnitLimits.validate limits
      val (toks, anns, ()) = scanUcum (limits, code)
      val arbRef : string option ref = ref NONE
      val hasCompoundRef : bool ref = ref false
      val termCountRef : int ref = ref 0

      fun noteArb (a : UcumData.atom_entry) =
        if #isArbitrary a then
          case !arbRef of
            NONE => arbRef := SOME (#csCode a)
          | SOME _ => ()
        else ()

      fun intInfBitLen (x : IntInf.int) : int =
        let val ax = IntInf.abs x
        in if ax = 0 then 0 else IntInf.log2 ax + 1 end

      fun checkUnitBounds (sp : SourcePos.span, u : Unit.t) : Unit.t =
        let
          val () =
            if List.length (Unit.terms u) > #maxTerms limits then
              UnitError.failAt (UnitError.LimitExceeded, sp, "UCUM expression exceeds maxTerms")
            else ()
          val () =
            case Unit.factor u of
              Unit.ExactFactor {rat, ...} =>
                let val maxB = #maxFactorBits limits
                in
                  if intInfBitLen (Rational.num rat) > maxB
                     orelse intInfBitLen (Rational.den rat) > maxB then
                    UnitError.failAt (UnitError.LimitExceeded, sp,
                      "UCUM factor exceeds maxFactorBits (" ^ Int.toString maxB ^ ")")
                  else ()
                end
            | Unit.MeasuredFactor _ => ()
        in
          u
        end

      val tenUnit = Unit.derived {
        name = "10", symbol = "10", factor = Unit.factorFromInt 10, dim = Dimension.one
      }

      fun checkTermCap sp =
        let
          val c = !termCountRef + 1
        in
          if c > #maxTerms limits then
            UnitError.failAt (UnitError.LimitExceeded, sp,
              "UCUM expression exceeds maxTerms")
          else termCountRef := c
        end

      fun evalAtom (sym : string, expOpt : IntInf.int option, sp : SourcePos.span) : Unit.t * bool =
        let
          val () = checkTermCap sp
        in
          case resolveAtom (mode, sym) of
            NONE =>
              UnitError.failAt (UnitError.UnknownUnit, sp,
                "Unknown UCUM unit code '" ^ sym ^ "'")
          | SOME (a, prefOpt) =>
              let
                val () = noteArb a
                val u0 = buildAtomUnit (a, prefOpt)
                val isSpec = Option.isSome (#specialId a)
                val e = Option.getOpt (expOpt, 1)
              in
                if isSpec then
                  if e <> 1 then
                    UnitError.failAt (UnitError.ParseError, sp,
                      "UCUM special unit '" ^ sym ^ "' cannot carry exponent " ^ IntInf.toString e)
                  else (u0, true)
                else if e = 1 then (u0, false)
                else
                  let
                    val uPow = Unit.powRatWith limits (u0, Rational.fromIntInf e)
                  in
                    (uPow, false)
                  end
              end
        end

      fun parseComponent (depth : int, ts : tok list) : (Unit.t * bool) * tok list =
        if depth > #maxDepth limits then
          UnitError.fail (UnitError.LimitExceeded, "UCUM parenthesis depth exceeds maxDepth")
        else
          case ts of
            TLParen sp :: rest =>
              let
                val ((u, isSpec), rest1) = parseTerm (depth + 1, rest)
              in
                case rest1 of
                  TRParen _ :: TAtom (_, _, sp2) :: _ =>
                    UnitError.failAt (UnitError.ParseError, sp2,
                      "Unexpected atom after ')' in UCUM")
                | TRParen _ :: TInt (_, sp2) :: _ =>
                    UnitError.failAt (UnitError.ParseError, sp2,
                      "UCUM parenthesized groups cannot carry exponents")
                | TRParen _ :: rest2 =>
                    if isSpec then
                      UnitError.failAt (UnitError.ParseError, sp,
                        "UCUM special unit cannot be parenthesized in compound")
                    else ((u, false), rest2)
                | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected ')' in UCUM")
                | [] => UnitError.failAt (UnitError.ParseError, sp, "Unclosed '(' in UCUM")
              end
          | TInt (iv, sp) :: rest =>
              let
                val () = checkTermCap sp
                val () =
                  if intInfBitLen iv > #maxFactorBits limits then
                    UnitError.failAt (UnitError.LimitExceeded, sp,
                      "UCUM integer factor exceeds maxFactorBits")
                  else ()
                val u =
                  if iv = 1 then Unit.dimensionless
                  else
                    Unit.derived {
                      name = IntInf.toString iv,
                      symbol = IntInf.toString iv,
                      factor = Unit.factorFromRational (Rational.fromIntInf iv),
                      dim = Dimension.one
                    }
              in
                ((u, false), rest)
              end
          | TTenPow (e, sp) :: rest =>
              let
                val () = checkTermCap sp
                val uPow = Unit.powRatWith limits (tenUnit, Rational.fromIntInf e)
                val sym = "10*" ^ IntInf.toString e
                val u = Unit.derived {name = sym, symbol = sym, factor = Unit.factor uPow, dim = Dimension.one}
              in
                ((u, false), rest)
              end
          | TAtom (sym, expOpt, sp) :: rest =>
              (evalAtom (sym, expOpt, sp), rest)
          | t :: _ =>
              UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected UCUM unit component")
          | [] =>
              UnitError.fail (UnitError.ParseError, "Unexpected end of UCUM expression")

      and parseTerm (depth : int, ts : tok list) : (Unit.t * bool) * tok list =
        let
          val ((firstU, firstSpec), rest0) =
            case ts of
              TSlash sp :: rest =>
                let
                  val () = hasCompoundRef := true
                  val ((denomU, denomSpec), r1) = parseComponent (depth, rest)
                in
                  if denomSpec then
                    UnitError.failAt (UnitError.ParseError, sp,
                      "UCUM special unit cannot appear in denominator")
                  else ((Unit.inv denomU, false), r1)
                end
            | _ => parseComponent (depth, ts)
          fun loop (accU, accSpec, r) =
            case r of
              TDot sp :: r1 =>
                let
                  val () = hasCompoundRef := true
                  val ((rhsU, rhsSpec), r2) = parseComponent (depth, r1)
                in
                  if accSpec orelse rhsSpec then
                    UnitError.failAt (UnitError.ParseError, sp,
                      "UCUM special unit cannot be combined in a product")
                  else loop (checkUnitBounds (sp, Unit.mul (accU, rhsU)), false, r2)
                end
            | TSlash sp :: r1 =>
                let
                  val () = hasCompoundRef := true
                  val ((rhsU, rhsSpec), r2) = parseComponent (depth, r1)
                in
                  if accSpec orelse rhsSpec then
                    UnitError.failAt (UnitError.ParseError, sp,
                      "UCUM special unit cannot be combined in a quotient")
                  else loop (checkUnitBounds (sp, Unit.divOp (accU, rhsU)), false, r2)
                end
            | _ => ((accU, accSpec), r)
        in
          loop (firstU, firstSpec, rest0)
        end

      val uFinal =
        case (toks, anns) of
          ([], _ :: _) => Unit.dimensionless
        | _ =>
            let
              val ((u, _), rem) = parseTerm (0, toks)
            in
              case rem of
                [] => u
              | t :: _ =>
                  UnitError.failAt (UnitError.ParseError, tokSpan t,
                    "Unexpected trailing token in UCUM expression")
            end

      fun canonicalTerm (u : Unit.t) : string =
        if Unit.isSpecial u orelse Unit.isAffine u then Unit.symbol u
        else
          let
            val ts = Unit.terms u
            fun fmtTerm (t : Unit.term) =
              let
                val p = case #prefix t of NONE => "" | SOME pr => #ucumCode pr
                val base = p ^ #symbol t
                val e = #exp t
              in
                if e = Rational.one then base
                else if Rational.isInt e then
                  base ^ (if Rational.sign e < 0 then "-" ^ IntInf.toString (IntInf.abs (Rational.num e))
                          else IntInf.toString (Rational.num e))
                else base ^ "^(" ^ Rational.toString e ^ ")"
              end
          in
            case ts of
              [] => "1"
            | _ => String.concatWith "." (List.map fmtTerm ts)
          end
    in
      {
        unit = uFinal,
        annotations = anns,
        arbitrary = !arbRef,
        canonicalCode = canonicalTerm uFinal
      }
    end

  fun parse (code : string) : parsed =
    parseWith {mode = CaseSensitive, limits = UnitLimits.default} code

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

  fun parseQuantity (text : string) : Quantity.t =
    let
      val () =
        if String.size text > #maxInputBytes UnitLimits.default then
          UnitError.fail (UnitError.LimitExceeded, "UCUM quantity exceeds maxInputBytes")
        else ()
      val trimmed = Ascii.trim text
      val n = String.size trimmed
      fun findSplit i =
        if i >= n then NONE
        else if Ascii.isSpace (String.sub (trimmed, i)) then SOME i
        else findSplit (i + 1)
    in
      case findSplit 0 of
        NONE =>
          (case parseStrictReal trimmed of
            SOME v => Quantity.scalar v
          | NONE => UnitError.fail (UnitError.ParseError, "Expected '<value> <ucum_code>'"))
      | SOME idx =>
          let
            val numStr = String.substring (trimmed, 0, idx)
            val restStr = Ascii.trim (String.extract (trimmed, idx, NONE))
          in
            case parseStrictReal numStr of
              NONE => UnitError.fail (UnitError.ParseError, "Invalid numeric value '" ^ numStr ^ "'")
            | SOME v =>
                let
                  val p = parse restStr
                in
                  Quantity.make (v, #unit p)
                end
          end
    end

  fun validate {mode : code_mode} (code : string) : UnitError.detail option =
    (ignore (parseWith {mode = mode, limits = UnitLimits.default} code); NONE)
    handle UnitError.Error d => SOME d

  fun mapToUcumBase (sym : string) : string =
    case sym of
      "Ohm" => "Ohm"
    | "Angstrom" => "Ao"
    | "deg" => "deg"
    | "degC" => "Cel"
    | "degF" => "[degF]"
    | "degRe" => "[degRe]"
    | "pH" => "[pH]"
    | "B_log" => "B"
    | "dBW" => "dB[W]"
    | "dBV" => "dB[V]"
    | "dBSPL" => "dB[SPL]"
    | "in" => "[in_i]"
    | "ft" => "[ft_i]"
    | "ft_us" => "[ft_us]"
    | "yd" => "[yd_i]"
    | "mi" => "[mi_i]"
    | "nmi" => "[nmi_i]"
    | "kt" => "[kn_i]"
    | "lb" => "[lb_av]"
    | "oz" => "[oz_av]"
    | "ozt" => "[oz_tr]"
    | "psi" => "[psi]"
    | "lbf" => "[lbf_av]"
    | "Btu" => "[Btu]"
    | "hp" => "[HP]"
    | "B" => "By"
    | "Da" => "u"
    | "yr" => "a"
    | "ly" => "[ly]"
    | "mmHg" => "mm[Hg]"
    | "pt" => "[pt_ps]"
    | "kWh" => "kW.h"
    | "ppm" => "[ppm]"
    | "ppb" => "[ppb]"
    | "gal_us" => "[gal_us]"
    | "gal_uk" => "[gal_br]"
    | "arcmin" => "'"
    | "arcsec" => "''"
    | _ => sym

  fun format {mode : code_mode} (u : Unit.t) : string =
    let
      fun convertPrefixCode (p : Unit.prefix) : string =
        case mode of
          CaseSensitive => #ucumCode p
        | CaseInsensitive =>
            (case StringMap.find (prefixByCs, #ucumCode p) of
              SOME pe => #ciCode pe
            | NONE => Ascii.toUpper (#ucumCode p))
      fun convertAtomCode (sym : string) : string =
        let
          val cs = mapToUcumBase sym
        in
          case mode of
            CaseSensitive => cs
          | CaseInsensitive =>
              if cs = "kW.h" then "KW.HR"
              else
                (case StringMap.find (atomByCs, cs) of
                  SOME ae => #ciCode ae
                | NONE =>
                    (case resolveAtom (CaseSensitive, cs) of
                      SOME (ae, SOME pe) => #ciCode pe ^ #ciCode ae
                    | SOME (ae, NONE) => #ciCode ae
                    | NONE => Ascii.toUpper cs))
        end
      val ts = Unit.terms u
      fun fmtTerm (t : Unit.term) : string =
        let
          val pStr = case #prefix t of NONE => "" | SOME p => convertPrefixCode p
          val bStr = convertAtomCode (#symbol t)
          val e = #exp t
        in
          if e = Rational.one then pStr ^ bStr
          else if Rational.isInt e then
            let
              val n = Rational.num e
              val absS = IntInf.toString (IntInf.abs n)
            in
              if n < 0 then pStr ^ bStr ^ "-" ^ absS else pStr ^ bStr ^ absS
            end
          else
            UnitError.fail (UnitError.InvalidArgument,
              "UCUM does not support fractional unit exponent " ^ Rational.toString e)
        end
    in
      case ts of
        [] => "1"
      | _ => String.concatWith "." (List.map fmtTerm ts)
    end

  fun formatCanonical (u : Unit.t) : {factor : real, code : string} =
    let
      val () =
        if Unit.isLog u orelse (Unit.isSpecial u andalso not (Unit.isAffine u)) then
          UnitError.fail (UnitError.LogScaleError,
            "Cannot compute linear canonical UCUM representation for non-linear unit " ^ Unit.symbol u)
        else ()
      val d = Unit.dimension u
      val f0 = Unit.factorToReal (Unit.factor u)
      val mExp = Dimension.exponentOf (d, Dimension.Mass)
      val iExp = Dimension.exponentOf (d, Dimension.Current)
      val tExp = Dimension.exponentOf (d, Dimension.Time)
      val nExp = Dimension.exponentOf (d, Dimension.Amount)
      val massScale =
        if Rational.isZero mExp then 1.0
        else Math.pow (1000.0, Rational.toReal mExp)
      val avogadroScale =
        if Rational.isZero nExp then 1.0
        else Math.pow (6.02214076e23, Rational.toReal nExp)
      val factorOut = f0 * massScale * avogadroScale
      val lExp = Dimension.exponentOf (d, Dimension.Length)
      val sExp = Rational.- (tExp, iExp)
      val kExp = Dimension.exponentOf (d, Dimension.Temperature)
      val cdExp = Dimension.exponentOf (d, Dimension.LuminousIntensity)
      val infoExp = Dimension.exponentOf (d, Dimension.Information)
      val radExp =
        case Dimension.kind d of
          Dimension.KindAngle => Rational.one
        | Dimension.KindSolidAngle => Rational.fromInt 2
        | _ => Rational.zero
      fun formatCustomName (s : string) : string =
        let
          val raw =
            if String.isPrefix "ucum:" s then String.extract (s, 5, NONE)
            else s
          val n = String.size raw
        in
          if n >= 2 andalso String.sub (raw, 0) = #"[" andalso String.sub (raw, n - 1) = #"]" then
            raw
          else "[" ^ raw ^ "]"
        end
      val customSlots =
        List.mapPartial (fn (bd, e) =>
          case bd of
            Dimension.Custom s => SOME (formatCustomName s, e)
          | _ => NONE) (Dimension.exponents d)
      val slots = [
        ("m", lExp),
        ("g", mExp),
        ("s", sExp),
        ("rad", radExp),
        ("K", kExp),
        ("C", iExp),
        ("cd", cdExp),
        ("bit", infoExp)
      ] @ customSlots
      fun fmtSlot (sym, e) =
        if Rational.isZero e then NONE
        else if e = Rational.one then SOME sym
        else if Rational.isInt e then
          let
            val n = Rational.num e
            val absS = IntInf.toString (IntInf.abs n)
          in
            SOME (if n < 0 then sym ^ "-" ^ absS else sym ^ absS)
          end
        else SOME (sym ^ "^(" ^ Rational.toString e ^ ")")
      val parts = List.mapPartial fmtSlot slots
      val codeStr = case parts of [] => "1" | _ => String.concatWith "." parts
    in
      {factor = factorOut, code = codeStr}
    end

  fun isCommensurable (codeA : string, codeB : string) : bool =
    let
      val pa = parse codeA
      val pb = parse codeB
    in
      UnitConvert.canConvert {
        src = #unit pa,
        dst = #unit pb,
        policy = UnitConvert.ignoreKindsPolicy
      }
    end
    handle UnitError.Error _ => false

  fun convert {value : real, fromCode : string, toCode : string} : real =
    let
      val pa = parse fromCode
      val pb = parse toCode
    in
      UnitConvert.convertRealWith UnitConvert.ignoreKindsPolicy {
        src = #unit pa,
        dst = #unit pb,
        value = value
      }
    end

  fun isSpecialCode (code : string) : bool =
    let
      val trimmed = Ascii.trim code
    in
      if StringSet.member (specialSet, trimmed) then true
      else
        case resolveAtom (CaseSensitive, trimmed) of
          SOME (a, _) => Option.isSome (#specialId a)
        | NONE =>
            (case resolveAtom (CaseInsensitive, trimmed) of
              SOME (a, _) => Option.isSome (#specialId a)
            | NONE => false)
    end

  fun specialUnitIds () : string list = UcumData.specialIds
end
