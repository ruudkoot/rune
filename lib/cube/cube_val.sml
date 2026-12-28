(* Dual-precision OLAP cell values, MDX Empty-propagating arithmetic,
   Excel/SSAS 4-section FORMAT_STRING rendering, and explicit DoS limits.

   Implements: CUBE_VAL *)
structure CubeVal :> CUBE_VAL =
struct
  (* ---- Types & Exceptions ---- *)

  datatype cell_error =
      DivByZero
    | Cycle of string
    | TypeError of string
    | Overflow
    | SecurityDenied
    | LimitExceeded of string
    | EvalError of string

  datatype cell_val =
      Empty
    | VReal of real
    | VRational of Rational.t
    | VInt64 of Int64.int
    | VBool of bool
    | VString of string
    | VDate of CivilDate.t
    | VError of cell_error

  type limits = {
    maxCells : int,
    maxAxisTuples : int,
    maxRecursionDepth : int,
    maxSetSize : int,
    maxCuboidBytes : int,
    maxWritebackLeaves : int,
    maxSchemaBytes : int,
    maxXmlDepth : int
  }

  exception FormatError of string

  (* ---- Defaults & Predicates ---- *)

  val defaultLimits : limits = {
    maxCells = 1000000,
    maxAxisTuples = 100000,
    maxRecursionDepth = 64,
    maxSetSize = 250000,
    maxCuboidBytes = 8 * 1024 * 1024,
    maxWritebackLeaves = 100000,
    maxSchemaBytes = 16 * 1024 * 1024,
    maxXmlDepth = 128
  }

  fun isEmpty Empty = true
    | isEmpty _ = false

  fun isError (VError _) = true
    | isError _ = false

  fun isNumeric (VReal _) = true
    | isNumeric (VRational _) = true
    | isNumeric (VInt64 _) = true
    | isNumeric _ = false

  (* ---- String Helpers ---- *)

  val tildeToMinus = CubeUtil.tildeToMinus
  val lowerAscii = CubeUtil.lowerAscii
  val repeatChar = CubeUtil.repeatChar
  val padLeftZero = CubeUtil.padLeftZero
  val padYear4 = CubeUtil.padYear4

  (* ---- Conversions & Comparisons ---- *)

  fun toRealOpt (v : cell_val) : real option =
    case v of
      VReal r => SOME r
    | VRational q => SOME (Rational.toReal q)
    | VInt64 i => SOME (Real.fromLargeInt (Int64.toLarge i))
    | _ => NONE

  fun toRationalOpt (v : cell_val) : Rational.t option =
    case v of
      VRational q => SOME q
    | VInt64 i => SOME (Rational.fromIntInf (Int64.toLarge i))
    | VReal r => Rational.fromRealExact r
    | _ => NONE

  fun toIntOpt (v : cell_val) : int option =
    case v of
      VInt64 i => (SOME (Int64.toInt i) handle General.Overflow => NONE)
    | VRational q =>
        if Rational.isInt q then
          (SOME (IntInf.toInt (Rational.num q)) handle General.Overflow => NONE)
        else NONE
    | _ => NONE

  fun toBoolOpt (v : cell_val) : bool option =
    case v of
      VBool b => SOME b
    | VInt64 i => SOME (i <> (0 : Int64.int))
    | VRational q => SOME (not (Rational.isZero q))
    | VReal r =>
        if Real.isNan r then NONE
        else SOME (not (Real.== (r, 0.0)))
    | _ => NONE

  fun errorTag (err : cell_error) : string =
    case err of
      DivByZero => "#DIV/0!"
    | Cycle _ => "#CYCLE!"
    | TypeError _ => "#VALUE!"
    | Overflow => "#NUM!"
    | SecurityDenied => "#N/A"
    | LimitExceeded _ => "#LIMIT!"
    | EvalError _ => "#ERR!"

  fun formatRealPlain (r : real) : string =
    if Real.isNan r then "NaN"
    else if not (Real.isFinite r) then
      if Real.signBit r then "-inf" else "inf"
    else if Real.== (r, 0.0) then "0"
    else tildeToMinus (Real.toString r)

  fun toString (v : cell_val) : string =
    case v of
      Empty => ""
    | VReal r => formatRealPlain r
    | VRational q => Rational.toString q
    | VInt64 i => tildeToMinus (Int64.toString i)
    | VBool true => "true"
    | VBool false => "false"
    | VString s => s
    | VDate d => CalendarFormat.toIsoDate d
    | VError e => errorTag e

  local
    fun errorRankAndMsg (e : cell_error) : int * string =
      case e of
        DivByZero => (0, "")
      | Cycle s => (1, s)
      | TypeError s => (2, s)
      | Overflow => (3, "")
      | SecurityDenied => (4, "")
      | LimitExceeded s => (5, s)
      | EvalError s => (6, s)

    fun valRank (v : cell_val) : int =
      case v of
        Empty => 0
      | VBool _ => 1
      | VInt64 _ => 2
      | VRational _ => 3
      | VReal _ => 4
      | VDate _ => 5
      | VString _ => 6
      | VError _ => 7
  in
    fun compareError (e1 : cell_error, e2 : cell_error) : order =
      let
        val (r1, m1) = errorRankAndMsg e1
        val (r2, m2) = errorRankAndMsg e2
      in
        case Int.compare (r1, r2) of
          EQUAL => String.compare (m1, m2)
        | ord => ord
      end

    fun compare (a : cell_val, b : cell_val) : order =
      let
        val ra = valRank a
        val rb = valRank b
      in
        if ra <> rb then Int.compare (ra, rb)
        else
          case (a, b) of
            (Empty, Empty) => EQUAL
          | (VBool x, VBool y) =>
              (case (x, y) of
                 (false, true) => LESS
               | (true, false) => GREATER
               | _ => EQUAL)
          | (VInt64 x, VInt64 y) => Int64.compare (x, y)
          | (VRational x, VRational y) => Rational.compare (x, y)
          | (VReal x, VReal y) => #compare OrdHash.realTotal (x, y)
          | (VDate x, VDate y) => CivilDate.compare (x, y)
          | (VString x, VString y) => String.compare (x, y)
          | (VError x, VError y) => compareError (x, y)
          | _ => EQUAL
      end
  end

  fun equal (a : cell_val, b : cell_val) : bool =
    case (a, b) of
      (Empty, Empty) => true
    | (VBool x, VBool y) => x = y
    | (VDate x, VDate y) => CivilDate.compare (x, y) = EQUAL
    | (VString x, VString y) => x = y
    | (VError x, VError y) => compareError (x, y) = EQUAL
    | (VInt64 x, VInt64 y) => x = y
    | (VRational x, VRational y) => x = y
    | (VInt64 x, VRational y) => Rational.fromIntInf (Int64.toLarge x) = y
    | (VRational x, VInt64 y) => x = Rational.fromIntInf (Int64.toLarge y)
    | (VReal x, VReal y) =>
        if Real.isNan x orelse Real.isNan y then false
        else Real.== (x, y)
    | (VReal r, VRational q) =>
        (case Rational.fromRealExact r of
           SOME rq => rq = q
         | NONE => false)
    | (VRational q, VReal r) =>
        (case Rational.fromRealExact r of
           SOME rq => q = rq
         | NONE => false)
    | (VReal r, VInt64 i) =>
        (case Rational.fromRealExact r of
           SOME rq => rq = Rational.fromIntInf (Int64.toLarge i)
         | NONE => false)
    | (VInt64 i, VReal r) =>
        (case Rational.fromRealExact r of
           SOME rq => Rational.fromIntInf (Int64.toLarge i) = rq
         | NONE => false)
    | _ => false

  (* ---- MDX Empty-Propagating Arithmetic ---- *)

  fun toRealUnsafe (v : cell_val) : real =
    case v of
      VReal r => r
    | VRational q => Rational.toReal q
    | VInt64 i => Real.fromLargeInt (Int64.toLarge i)
    | _ => 0.0

  fun wrapReal (r : real) : cell_val =
    if Real.isFinite r then VReal r else VError Overflow

  fun neg (a : cell_val) : cell_val =
    case a of
      Empty => Empty
    | VError e => VError e
    | VInt64 i => (VInt64 (Int64.~ i) handle General.Overflow => VError Overflow)
    | VRational q => VRational (Rational.~ q)
    | VReal r => if Real.isFinite r then wrapReal (Real.~ r) else VError Overflow
    | _ => VError (TypeError "Cannot negate non-numeric value")

  fun add (a : cell_val, b : cell_val) : cell_val =
    case a of
      VError e => VError e
    | Empty =>
        (case b of
           VError e => VError e
         | Empty => Empty
         | VReal r => wrapReal r
         | VRational _ => b
         | VInt64 _ => b
         | _ => VError (TypeError "Expected numeric operand in '+'"))
    | _ =>
        (case b of
           VError e => VError e
         | Empty =>
             (case a of
                VReal r => wrapReal r
              | VRational _ => a
              | VInt64 _ => a
              | _ => VError (TypeError "Expected numeric operand in '+'"))
         | _ =>
             if not (isNumeric a) orelse not (isNumeric b) then
               VError (TypeError "Expected numeric operands in '+'")
             else
               case (a, b) of
                 (VInt64 x, VInt64 y) =>
                   (VInt64 (Int64.+ (x, y)) handle General.Overflow => VError Overflow)
               | (VRational x, VRational y) => VRational (Rational.+ (x, y))
               | (VRational x, VInt64 y) =>
                   VRational (Rational.+ (x, Rational.fromIntInf (Int64.toLarge y)))
               | (VInt64 x, VRational y) =>
                   VRational (Rational.+ (Rational.fromIntInf (Int64.toLarge x), y))
               | _ =>
                   let
                     val rx = toRealUnsafe a
                     val ry = toRealUnsafe b
                   in
                     if Real.isFinite rx andalso Real.isFinite ry then
                       wrapReal (rx + ry)
                     else VError Overflow
                   end)

  fun sub (a : cell_val, b : cell_val) : cell_val =
    case a of
      VError e => VError e
    | Empty =>
        (case b of
           VError e => VError e
         | Empty => Empty
         | _ => neg b)
    | _ =>
        (case b of
           VError e => VError e
         | Empty =>
             (case a of
                VReal r => wrapReal r
              | VRational _ => a
              | VInt64 _ => a
              | _ => VError (TypeError "Expected numeric operand in '-'"))
         | _ =>
             if not (isNumeric a) orelse not (isNumeric b) then
               VError (TypeError "Expected numeric operands in '-'")
             else
               case (a, b) of
                 (VInt64 x, VInt64 y) =>
                   (VInt64 (Int64.- (x, y)) handle General.Overflow => VError Overflow)
               | (VRational x, VRational y) => VRational (Rational.- (x, y))
               | (VRational x, VInt64 y) =>
                   VRational (Rational.- (x, Rational.fromIntInf (Int64.toLarge y)))
               | (VInt64 x, VRational y) =>
                   VRational (Rational.- (Rational.fromIntInf (Int64.toLarge x), y))
               | _ =>
                   let
                     val rx = toRealUnsafe a
                     val ry = toRealUnsafe b
                   in
                     if Real.isFinite rx andalso Real.isFinite ry then
                       wrapReal (rx - ry)
                     else VError Overflow
                   end)

  fun mul (a : cell_val, b : cell_val) : cell_val =
    case a of
      VError e => VError e
    | Empty =>
        (case b of
           VError e => VError e
         | Empty => Empty
         | _ =>
             if isNumeric b then Empty
             else VError (TypeError "Expected numeric operand in '*'"))
    | _ =>
        (case b of
           VError e => VError e
         | Empty =>
             if isNumeric a then Empty
             else VError (TypeError "Expected numeric operand in '*'")
         | _ =>
             if not (isNumeric a) orelse not (isNumeric b) then
               VError (TypeError "Expected numeric operands in '*'")
             else
               case (a, b) of
                 (VInt64 x, VInt64 y) =>
                   (VInt64 (Int64.* (x, y)) handle General.Overflow => VError Overflow)
               | (VRational x, VRational y) => VRational (Rational.* (x, y))
               | (VRational x, VInt64 y) =>
                   VRational (Rational.* (x, Rational.fromIntInf (Int64.toLarge y)))
               | (VInt64 x, VRational y) =>
                   VRational (Rational.* (Rational.fromIntInf (Int64.toLarge x), y))
               | _ =>
                   let
                     val rx = toRealUnsafe a
                     val ry = toRealUnsafe b
                   in
                     if Real.isFinite rx andalso Real.isFinite ry then
                       wrapReal (rx * ry)
                     else VError Overflow
                   end)

  fun divide (a : cell_val, b : cell_val) : cell_val =
    case a of
      VError e => VError e
    | Empty =>
        (case b of
           VError e => VError e
         | Empty => Empty
         | _ =>
             if isNumeric b then Empty
             else VError (TypeError "Expected numeric operand in '/'"))
    | _ =>
        (case b of
           VError e => VError e
         | Empty =>
             if isNumeric a then Empty
             else VError (TypeError "Expected numeric operand in '/'")
         | _ =>
             if not (isNumeric a) orelse not (isNumeric b) then
               VError (TypeError "Expected numeric operands in '/'")
             else
               case (a, b) of
                 (VInt64 x, VInt64 y) =>
                   (VRational (Rational.make (Int64.toLarge x, Int64.toLarge y))
                    handle Rational.DivByZero => VError DivByZero)
               | (VRational x, VRational y) =>
                   (VRational (Rational./ (x, y))
                    handle Rational.DivByZero => VError DivByZero)
               | (VRational x, VInt64 y) =>
                   (VRational (Rational./ (x, Rational.fromIntInf (Int64.toLarge y)))
                    handle Rational.DivByZero => VError DivByZero)
               | (VInt64 x, VRational y) =>
                   (VRational (Rational./ (Rational.fromIntInf (Int64.toLarge x), y))
                    handle Rational.DivByZero => VError DivByZero)
               | _ =>
                   let
                     val rx = toRealUnsafe a
                     val ry = toRealUnsafe b
                   in
                     if not (Real.isFinite rx) orelse not (Real.isFinite ry) then
                       VError Overflow
                     else if Real.== (ry, 0.0) then
                       VError DivByZero
                     else
                       wrapReal (rx / ry)
                   end)

  fun coalesceEmpty (Empty, b) = b
    | coalesceEmpty (a, _) = a

  (* ---- SSAS / Excel `FORMAT_STRING` (backed by FormulaNumFmt) ---- *)

  datatype preset_kind =
      PresetGeneral
    | PresetYesNo
    | PresetTrueFalse
    | PresetOnOff
    | PresetShortDate
    | PresetIsoDate

  type compiled_extra = {
    compiled : FormulaNumFmt.compiled_format,
    nSecs : int,
    hasTextSlot : bool,
    isDate : bool,
    sec0TextOnly : bool,
    secScales : int vector
  }

  datatype format_spec =
      FmtPreset of preset_kind
    | FmtCompiled of compiled_extra

  (* Split `pattern` into 1..4 semicolon-separated sections with strict validation
     (raising `FormatError` on >4 sections, unterminated `"..."` / `[...]`, or trailing `\`). *)
  fun splitSectionsStrict (pat : string) : string list =
    let
      val n = String.size pat
      val buf = CharBuf.new 32
      fun loop (i, acc) =
        if i >= n then
          let
            val last = CharBuf.toString buf
            val res = List.rev (last :: acc)
          in
            if List.length res > 4 then
              raise FormatError "FORMAT_STRING has more than 4 sections"
            else res
          end
        else
          let val c = String.sub (pat, i)
          in
            case c of
              #"\"" =>
                let
                  val () = CharBuf.pushChar (buf, c)
                  fun scanQ j =
                    if j >= n then
                      raise FormatError "Unterminated quoted literal in FORMAT_STRING"
                    else
                      let val ch = String.sub (pat, j)
                      in
                        CharBuf.pushChar (buf, ch);
                        if ch = #"\"" then loop (j + 1, acc)
                        else scanQ (j + 1)
                      end
                in
                  scanQ (i + 1)
                end
            | #"\\" =>
                if i + 1 >= n then
                  raise FormatError "Trailing backslash in FORMAT_STRING"
                else
                  (CharBuf.pushChar (buf, c);
                   CharBuf.pushChar (buf, String.sub (pat, i + 1));
                   loop (i + 2, acc))
            | #"[" =>
                let
                  val () = CharBuf.pushChar (buf, c)
                  fun scanB j =
                    if j >= n then
                      raise FormatError "Unterminated bracket token in FORMAT_STRING"
                    else
                      let val ch = String.sub (pat, j)
                      in
                        CharBuf.pushChar (buf, ch);
                        if ch = #"]" then loop (j + 1, acc)
                        else scanB (j + 1)
                      end
                in
                  scanB (i + 1)
                end
            | #";" =>
                let
                  val sec = CharBuf.toString buf
                  val () = CharBuf.clear buf
                in
                  if List.length acc >= 3 then
                    raise FormatError "FORMAT_STRING has more than 4 sections"
                  else
                    loop (i + 1, sec :: acc)
                end
            | _ =>
                (CharBuf.pushChar (buf, c);
                 loop (i + 1, acc))
          end
    in
      loop (0, [])
    end

  (* Validate numeric/text tokens in one section, and if it combines interior
     thousands-grouping commas (`#,##0`) with trailing scaling commas (e.g. `#,##0,"K"`),
     strip the trailing scaling commas from the string handed to `FormulaNumFmt`
     while returning the `3 * k` extra decimal scale so both grouping and scaling work. *)
  fun analyzeAndNormalizeSection (sec : string) : {norm : string, extraScale : int, hasTextSlot : bool, textOnly : bool} =
    let
      val n = String.size sec
      val decCount = ref 0
      val sciCount = ref 0
      val sawSci = ref false
      val sawDigit = ref false
      val sawDot = ref false
      val hasTextSlot = ref false
      val lastIntDigitPos = ref ~1
      val firstIntDigitPos = ref n
      val commaPositions = ref ([] : int list)
      val dropCommaPositions = ref ([] : int list)

      fun scan i =
        if i >= n then ()
        else
          let val c = String.sub (sec, i)
          in
            case c of
              #"\"" =>
                let
                  fun fq j =
                    if j >= n then raise FormatError "Unterminated quoted literal in FORMAT_STRING"
                    else if String.sub (sec, j) = #"\"" then j + 1
                    else fq (j + 1)
                in
                  scan (fq (i + 1))
                end
            | #"\\" =>
                if i + 1 >= n then raise FormatError "Trailing backslash in FORMAT_STRING"
                else scan (i + 2)
            | #"[" =>
                let
                  fun fb j =
                    if j >= n then raise FormatError "Unterminated bracket token in FORMAT_STRING"
                    else if String.sub (sec, j) = #"]" then j + 1
                    else fb (j + 1)
                in
                  scan (fb (i + 1))
                end
            | #"0" =>
                (if !sawSci then
                   raise FormatError "Digit placeholders or decimal point cannot follow exponent in FORMAT_STRING"
                 else ();
                 sawDigit := true;
                 if not (!sawDot) then
                   (if i < !firstIntDigitPos then firstIntDigitPos := i else ();
                    lastIntDigitPos := i;
                    dropCommaPositions := [])
                 else ();
                 scan (i + 1))
            | #"#" =>
                (if !sawSci then
                   raise FormatError "Digit placeholders or decimal point cannot follow exponent in FORMAT_STRING"
                 else ();
                 sawDigit := true;
                 if not (!sawDot) then
                   (if i < !firstIntDigitPos then firstIntDigitPos := i else ();
                    lastIntDigitPos := i;
                    dropCommaPositions := [])
                 else ();
                 scan (i + 1))
            | #"?" =>
                (if !sawSci then
                   raise FormatError "Digit placeholders or decimal point cannot follow exponent in FORMAT_STRING"
                 else ();
                 sawDigit := true;
                 if not (!sawDot) then
                   (if i < !firstIntDigitPos then firstIntDigitPos := i else ();
                    lastIntDigitPos := i;
                    dropCommaPositions := [])
                 else ();
                 scan (i + 1))
            | #"." =>
                (if !sawSci then
                   raise FormatError "Digit placeholders or decimal point cannot follow exponent in FORMAT_STRING"
                 else ();
                 decCount := !decCount + 1;
                 if !decCount > 1 then
                   raise FormatError "Multiple decimal points in FORMAT_STRING section"
                 else ();
                 sawDot := true;
                 scan (i + 1))
            | #"," =>
                (if !sawDigit andalso not (!sawDot) andalso not (!sawSci) then
                   (commaPositions := i :: !commaPositions;
                    dropCommaPositions := i :: !dropCommaPositions)
                 else ();
                 scan (i + 1))
            | #"@" =>
                (hasTextSlot := true;
                 scan (i + 1))
            | _ =>
                if (c = #"E" orelse c = #"e")
                   andalso i + 1 < n
                   andalso (String.sub (sec, i + 1) = #"+" orelse String.sub (sec, i + 1) = #"-")
                then
                  let
                    val () = sciCount := !sciCount + 1
                    val () =
                      if !sciCount > 1 then
                        raise FormatError "Multiple scientific exponents in FORMAT_STRING section"
                      else ()
                    fun countExp (j, cnt) =
                      if j >= n then (j, cnt)
                      else
                        let val ch = String.sub (sec, j)
                        in
                          if ch = #"0" orelse ch = #"#" orelse ch = #"?" then
                            countExp (j + 1, cnt + 1)
                          else (j, cnt)
                        end
                    val (nextIdx, dcnt) = countExp (i + 2, 0)
                  in
                    if dcnt = 0 then
                      raise FormatError "Scientific exponent in FORMAT_STRING requires digit placeholders"
                    else
                      (sawSci := true; scan nextIdx)
                  end
                else scan (i + 1)
          end

      val () = scan 0
      val () =
        if !sciCount > 0 andalso not (!sawDigit) andalso !decCount = 0 then
          raise FormatError "Exponent in FORMAT_STRING requires mantissa digit placeholders"
        else ()
      val trailList = !dropCommaPositions
      val nTrail = List.length trailList
      val hasInteriorComma =
        List.exists (fn pos =>
          pos > !firstIntDigitPos andalso pos < !lastIntDigitPos) (!commaPositions)
      val norm =
        if hasInteriorComma andalso nTrail > 0 andalso !sawDigit then
          let
            val buf = CharBuf.new n
            fun skipComma p = List.exists (fn q => p = q) trailList
            fun build i =
              if i >= n then ()
              else (if not (skipComma i) then CharBuf.pushChar (buf, String.sub (sec, i)) else ();
                    build (i + 1))
          in
            build 0;
            CharBuf.toString buf
          end
        else sec
      val extraScale =
        if hasInteriorComma andalso nTrail > 0 andalso !sawDigit then 3 * nTrail else 0
      val textOnly = not (!sawDigit) andalso !decCount = 0 andalso !hasTextSlot
    in
      {norm = norm, extraScale = extraScale, hasTextSlot = !hasTextSlot, textOnly = textOnly}
    end

  fun compileCustomPattern (pat : string) : format_spec =
    let
      val rawSecs = splitSectionsStrict pat
      val analyzed = List.map analyzeAndNormalizeSection rawSecs
      val normPat = String.concatWith ";" (List.map #norm analyzed)
      val scales = Vector.fromList (List.map #extraScale analyzed)
      val hasTextSlot = List.exists #hasTextSlot analyzed
      val sec0TextOnly =
        case analyzed of
          a :: _ => #textOnly a
        | [] => false
      val compiled = FormulaNumFmt.compile normPat
      val isDate = FormulaNumFmt.isDateFormat normPat
    in
      FmtCompiled
        {compiled = compiled,
         nSecs = List.length rawSecs,
         hasTextSlot = hasTextSlot,
         isDate = isDate,
         sec0TextOnly = sec0TextOnly,
         secScales = scales}
    end

  fun parseFormat (pat : string) : format_spec =
    case lowerAscii pat of
      "" => FmtPreset PresetGeneral
    | "general" => FmtPreset PresetGeneral
    | "general number" => FmtPreset PresetGeneral
    | "standard" => compileCustomPattern "#,##0.00"
    | "currency" => compileCustomPattern "$#,##0.00;($#,##0.00);\"$0.00\""
    | "fixed" => compileCustomPattern "0.00"
    | "percent" => compileCustomPattern "0.00%"
    | "scientific" => compileCustomPattern "0.00E+00"
    | "yes/no" => FmtPreset PresetYesNo
    | "true/false" => FmtPreset PresetTrueFalse
    | "on/off" => FmtPreset PresetOnOff
    | "short date" => FmtPreset PresetShortDate
    | "iso date" => FmtPreset PresetIsoDate
    | _ => compileCustomPattern pat

  local
    val z0 = IntInf.fromInt 0
    val z1 = IntInf.fromInt 1
    val z2 = IntInf.fromInt 2
    val z5 = IntInf.fromInt 5
    val z10 = IntInf.fromInt 10
    val targetFracDigits = 32
    val maxExactPower = 128
    val maxAdaptiveShift = 2048
    val tenTarget = IntInf.pow (z10, targetFracDigits)

    fun factorOutBounded (d : IntInf.int, p : IntInf.int, cnt : int) : IntInf.int * int =
      if cnt > maxExactPower then (d, cnt)
      else if IntInf.mod (d, p) = z0 then factorOutBounded (IntInf.div (d, p), p, cnt + 1)
      else (d, cnt)

    fun rationalToDec (q : Rational.t, extraScale : int) : {sign : int, mantissa : IntInf.int, scale : int} =
      if Rational.isZero q then
        {sign = 1, mantissa = z0, scale = 0}
      else
        let
          val sgn = Rational.sign q
          val aq = Rational.abs q
          val num = Rational.num aq
          val den = Rational.den aq
          val (d1, c2) = factorOutBounded (den, z2, 0)
          val (rest, c5) =
            if c2 > maxExactPower then (d1, 0)
            else factorOutBounded (d1, z5, 0)
        in
          if rest = z1 andalso c2 <= maxExactPower andalso c5 <= maxExactPower then
            let
              val sc = Int.max (c2, c5)
              val mul = IntInf.* (IntInf.pow (z2, sc - c2), IntInf.pow (z5, sc - c5))
              val mant = IntInf.* (num, mul)
            in
              {sign = sgn, mantissa = mant, scale = sc + extraScale}
            end
          else
            let
              val extraShift =
                if IntInf.< (num, den) then
                  let
                    val bitDiff = Int.min (maxAdaptiveShift * 4, Int.max (0, IntInf.log2 den - IntInf.log2 num))
                  in
                    Int.min (maxAdaptiveShift, (bitDiff * 30103) div 100000 + 1)
                  end
                else 0
              val shift = targetFracDigits + extraShift
              val tenShift =
                if extraShift = 0 then tenTarget
                else IntInf.pow (z10, shift)
              val (qInt, rem) = IntInf.quotRem (IntInf.* (num, tenShift), den)
              val mant =
                if IntInf.>= (IntInf.* (rem, z2), den) then IntInf.+ (qInt, z1)
                else qInt
            in
              {sign = sgn, mantissa = mant, scale = shift + extraScale}
            end
        end

    fun realToDecScaled (r : real, extraScale : int) : {sign : int, mantissa : IntInf.int, scale : int} =
      let
        val {sign, digits, exp, ...} = Real.toDecimal r
        val k = List.length digits
      in
        if k = 0 then {sign = 1, mantissa = z0, scale = 0}
        else
          let
            val mag = List.foldl (fn (d, acc) => IntInf.+ (IntInf.* (acc, z10), IntInf.fromInt d)) z0 digits
            val sc = (k - exp) + extraScale
          in
            {sign = if sign then ~1 else 1, mantissa = mag, scale = sc}
          end
      end

    fun extraScaleForSign (scales : int vector, sgn : int) : int =
      let val n = Vector.length scales
      in
        if n = 0 then 0
        else if sgn > 0 then Vector.sub (scales, 0)
        else if sgn < 0 then
          if n >= 2 then Vector.sub (scales, 1) else Vector.sub (scales, 0)
        else
          if n >= 3 then Vector.sub (scales, 2) else Vector.sub (scales, 0)
      end

    val numFmtCfg = {dateSystem = FormulaNumFmt.Date1900}
  in
    fun formatVal (spec : format_spec) (v : cell_val) : string =
      case v of
        VError e => errorTag e
      | _ =>
          case spec of
            FmtPreset PresetGeneral => toString v
          | FmtPreset PresetYesNo =>
              (case toBoolOpt v of
                 SOME true => "Yes"
               | SOME false => "No"
               | NONE => toString v)
          | FmtPreset PresetTrueFalse =>
              (case toBoolOpt v of
                 SOME true => "True"
               | SOME false => "False"
               | NONE => toString v)
          | FmtPreset PresetOnOff =>
              (case toBoolOpt v of
                 SOME true => "On"
               | SOME false => "Off"
               | NONE => toString v)
          | FmtPreset PresetShortDate =>
              (case v of
                 VDate d =>
                   let val {year, month, day} = CivilDate.toYmd d
                   in Int.toString month ^ "/" ^ Int.toString day ^ "/" ^ padYear4 year end
               | _ => toString v)
          | FmtPreset PresetIsoDate =>
              (case v of
                 VDate d => CalendarFormat.toIsoDate d
               | _ => toString v)
          | FmtCompiled {compiled, nSecs, hasTextSlot, isDate, sec0TextOnly, secScales} =>
              case v of
                Empty =>
                  if nSecs >= 4 then FormulaNumFmt.formatText compiled ""
                  else ""
              | VString s =>
                  if nSecs >= 4 orelse hasTextSlot then FormulaNumFmt.formatText compiled s
                  else s
              | VDate d =>
                  if isDate then
                    let
                      val serial =
                        FormulaNumFmt.dateTimeToSerial FormulaNumFmt.Date1900
                          (DateTime.makePlain (d, TimeOfDay.midnight))
                    in
                      FormulaNumFmt.formatReal numFmtCfg compiled serial
                    end
                  else
                    CalendarFormat.toIsoDate d
              | VBool _ => toString v
              | VReal r =>
                  if not (Real.isFinite r) then formatRealPlain r
                  else if sec0TextOnly then FormulaNumFmt.formatText compiled (formatRealPlain r)
                  else
                    let
                      val sgn = if Real.== (r, 0.0) then 0 else if r < 0.0 then ~1 else 1
                      val extra = extraScaleForSign (secScales, sgn)
                    in
                      FormulaNumFmt.formatDecimal numFmtCfg compiled (realToDecScaled (r, extra))
                    end
              | VRational q =>
                  if sec0TextOnly then FormulaNumFmt.formatText compiled (Rational.toString q)
                  else
                    let
                      val extra = extraScaleForSign (secScales, Rational.sign q)
                    in
                      FormulaNumFmt.formatDecimal numFmtCfg compiled (rationalToDec (q, extra))
                    end
              | VInt64 i =>
                  if sec0TextOnly then FormulaNumFmt.formatText compiled (tildeToMinus (Int64.toString i))
                  else
                    let
                      val big = Int64.toLarge i
                      val sgn = IntInf.compare (big, z0)
                      val sgnInt = case sgn of LESS => ~1 | GREATER => 1 | EQUAL => 0
                      val extra = extraScaleForSign (secScales, sgnInt)
                    in
                      FormulaNumFmt.formatDecimal numFmtCfg compiled
                        {sign = sgnInt, mantissa = IntInf.abs big, scale = extra}
                    end
              | VError e => errorTag e
  end

  fun formatWithString (pat : string) (v : cell_val) : string =
    formatVal (parseFormat pat) v
end
