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

  fun tildeToMinus (s : string) : string =
    let
      val n = String.size s
      fun hasTilde i =
        if i >= n then false
        else if String.sub (s, i) = #"~" then true
        else hasTilde (i + 1)
    in
      if not (hasTilde 0) then s
      else
        String.translate (fn #"~" => "-" | c => String.str c) s
    end

  fun lowerAscii (s : string) : string =
    String.map Char.toLower s

  fun repeatChar (c : char, n : int) : string =
    if n <= 0 then ""
    else CharVector.tabulate (n, fn _ => c)

  fun padLeftZero (s : string, width : int) : string =
    let val len = String.size s
    in if len >= width then s else repeatChar (#"0", width - len) ^ s end

  fun padYear4 (y : int) : string =
    if y < 0 then "-" ^ padLeftZero (Int.toString (~y), 4)
    else padLeftZero (Int.toString y, 4)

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
    val ieeeSignMask : Word64.word = 0wx8000000000000000
    val ieeeNanKey : Word64.word = 0wxFFF8000000000000

    fun packRealBytesToWord64 (v : Word8Vector.vector) : Word64.word =
      let
        fun b i = Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
        val hi =
          Word64.orb
            (Word64.orb (Word64.<< (b 0, 0w56), Word64.<< (b 1, 0w48)),
             Word64.orb (Word64.<< (b 2, 0w40), Word64.<< (b 3, 0w32)))
        val lo =
          Word64.orb
            (Word64.orb (Word64.<< (b 4, 0w24), Word64.<< (b 5, 0w16)),
             Word64.orb (Word64.<< (b 6, 0w8), b 7))
      in
        Word64.orb (hi, lo)
      end

    fun canonRealKey (r : real) : Word64.word =
      if Real.isNan r then ieeeNanKey
      else
        let
          val r' = if Real.== (r, 0.0) then 0.0 else r
          val u = packRealBytesToWord64 (PackRealBig.toBytes r')
        in
          if Word64.>= (u, ieeeSignMask) then Word64.notb u
          else Word64.xorb (u, ieeeSignMask)
        end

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
          | (VReal x, VReal y) => Word64.compare (canonRealKey x, canonRealKey y)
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

  (* ---- SSAS / Excel `FORMAT_STRING` ---- *)

  datatype preset_kind =
      PresetGeneral
    | PresetYesNo
    | PresetTrueFalse
    | PresetOnOff
    | PresetShortDate
    | PresetIsoDate

  datatype digit_slot = SlotZero | SlotHash | SlotSpace

  type sci_spec = {
    upper : bool,
    alwaysPlus : bool,
    expDigits : int
  }

  datatype sec_token =
      TokLit of string
    | TokDigit of digit_slot
    | TokDecPoint
    | TokComma
    | TokPercent
    | TokSci of sci_spec
    | TokTextSlot

  type numeric_section = {
    prefix : sec_token list,
    intSlots : sec_token list,
    hasDec : bool,
    fracSlots : sec_token list,
    sci : sci_spec option,
    suffix : sec_token list,
    useGrouping : bool,
    scaleCommas : int,
    pctCount : int,
    intZeroCount : int,
    intDigitCount : int,
    fracZeroCount : int,
    fracDigitCount : int
  }

  datatype compiled_section =
      SecEmpty
    | SecLiteralOnly of string
    | SecText of sec_token list
    | SecDate of string
    | SecNumeric of numeric_section

  datatype format_spec =
      FmtPreset of preset_kind
    | FmtSections of compiled_section list

  (* Split `pattern` into 1..4 semicolon-separated section strings,
     respecting `"..."`, `\c`, and `[...]`. *)
  fun splitSections (pat : string) : string list =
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

  fun parseBracketTag (inner : string) : sec_token option =
    let val len = String.size inner
    in
      if len >= 1 andalso String.sub (inner, 0) = #"$" then
        (* [$sym-locale] -> emit sym before '-' if non-empty *)
        let
          fun findDash k =
            if k >= len then len
            else if String.sub (inner, k) = #"-" then k
            else findDash (k + 1)
          val dash = findDash 1
          val sym = String.substring (inner, 1, dash - 1)
        in
          if sym = "" then NONE else SOME (TokLit sym)
        end
      else
        NONE
    end

  fun lexSection (sec : string) : sec_token list =
    let
      val n = String.size sec
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else
          let val c = String.sub (sec, i)
          in
            case c of
              #"\"" =>
                let
                  val buf = CharBuf.new 16
                  fun scanQ j =
                    if j >= n then
                      raise FormatError "Unterminated quoted literal in FORMAT_STRING"
                    else
                      let val ch = String.sub (sec, j)
                      in
                        if ch = #"\"" then
                          loop (j + 1, TokLit (CharBuf.toString buf) :: acc)
                        else
                          (CharBuf.pushChar (buf, ch); scanQ (j + 1))
                      end
                in
                  scanQ (i + 1)
                end
            | #"\\" =>
                if i + 1 >= n then
                  raise FormatError "Trailing backslash in FORMAT_STRING"
                else
                  loop (i + 2, TokLit (String.str (String.sub (sec, i + 1))) :: acc)
            | #"[" =>
                let
                  val buf = CharBuf.new 16
                  fun scanB j =
                    if j >= n then
                      raise FormatError "Unterminated bracket token in FORMAT_STRING"
                    else
                      let val ch = String.sub (sec, j)
                      in
                        if ch = #"]" then
                          case parseBracketTag (CharBuf.toString buf) of
                            SOME tok => loop (j + 1, tok :: acc)
                          | NONE => loop (j + 1, acc)
                        else
                          (CharBuf.pushChar (buf, ch); scanB (j + 1))
                      end
                in
                  scanB (i + 1)
                end
            | #"0" => loop (i + 1, TokDigit SlotZero :: acc)
            | #"#" => loop (i + 1, TokDigit SlotHash :: acc)
            | #"?" => loop (i + 1, TokDigit SlotSpace :: acc)
            | #"." => loop (i + 1, TokDecPoint :: acc)
            | #"," => loop (i + 1, TokComma :: acc)
            | #"%" => loop (i + 1, TokPercent :: acc)
            | #"@" => loop (i + 1, TokTextSlot :: acc)
            | _ =>
                if (c = #"E" orelse c = #"e")
                   andalso i + 1 < n
                   andalso (String.sub (sec, i + 1) = #"+" orelse String.sub (sec, i + 1) = #"-")
                then
                  let
                    val alwaysPlus = (String.sub (sec, i + 1) = #"+")
                    fun countExpDigits (j, cnt) =
                      if j >= n then (j, cnt)
                      else
                        let val ch = String.sub (sec, j)
                        in
                          if ch = #"0" orelse ch = #"#" orelse ch = #"?" then
                            countExpDigits (j + 1, cnt + 1)
                          else (j, cnt)
                        end
                    val (nextIdx, dcnt) = countExpDigits (i + 2, 0)
                  in
                    if dcnt = 0 then
                      raise FormatError "Scientific exponent in FORMAT_STRING requires digit placeholders"
                    else
                      loop (nextIdx, TokSci {upper = (c = #"E"), alwaysPlus = alwaysPlus, expDigits = dcnt} :: acc)
                  end
                else
                  loop (i + 1, TokLit (String.str c) :: acc)
          end
    in
      loop (0, [])
    end

  fun looksLikeDatePattern (sec : string) : bool =
    let
      val low = lowerAscii sec
      fun containsSub sub =
        let
          val m = String.size sub
          val n = String.size low
          fun check i =
            if i + m > n then false
            else if String.substring (low, i, m) = sub then true
            else check (i + 1)
        in
          check 0
        end
    in
      (containsSub "yyyy" orelse containsSub "yy" orelse containsSub "mm" orelse containsSub "dd")
      andalso not (containsSub "\"")
    end

  fun isDigitTok (TokDigit _) = true
    | isDigitTok _ = false

  fun isDecTok TokDecPoint = true
    | isDecTok _ = false

  fun isSciTok (TokSci _) = true
    | isSciTok _ = false

  fun isTextSlot TokTextSlot = true
    | isTextSlot _ = false

  fun countPercent (toks : sec_token list) : int =
    List.foldl (fn (TokPercent, acc) => acc + 1 | (_, acc) => acc) 0 toks

  fun concatLiteralTokens (toks : sec_token list) : string =
    let
      val buf = CharBuf.new 16
      fun add tok =
        case tok of
          TokLit s => CharBuf.pushString (buf, s)
        | TokPercent => CharBuf.pushChar (buf, #"%")
        | TokComma => CharBuf.pushChar (buf, #",")
        | _ => ()
    in
      List.app add toks;
      CharBuf.toString buf
    end

  fun compileNumericSection (toks : sec_token list) : numeric_section =
    let
      val decCount = List.length (List.filter isDecTok toks)
      val sciCount = List.length (List.filter isSciTok toks)
      val () =
        if decCount > 1 then
          raise FormatError "Multiple decimal points in FORMAT_STRING section"
        else if sciCount > 1 then
          raise FormatError "Multiple scientific exponents in FORMAT_STRING section"
        else ()

      (* Split at TokSci *)
      fun splitAtSci ([], pre) = (List.rev pre, NONE, [])
        | splitAtSci (TokSci sp :: rest, pre) = (List.rev pre, SOME sp, rest)
        | splitAtSci (t :: rest, pre) = splitAtSci (rest, t :: pre)
      val (mantToks, sciOpt, afterSciToks) = splitAtSci (toks, [])
      val () =
        if List.exists (fn t => isDigitTok t orelse isDecTok t) afterSciToks then
          raise FormatError "Digit placeholders or decimal point cannot follow exponent in FORMAT_STRING"
        else ()

      (* Split mantissa at TokDecPoint *)
      fun splitAtDec ([], pre) = (List.rev pre, false, [])
        | splitAtDec (TokDecPoint :: rest, pre) = (List.rev pre, true, rest)
        | splitAtDec (t :: rest, pre) = splitAtDec (rest, t :: pre)
      val (preDecToks, hasDec, postDecToks) = splitAtDec (mantToks, [])

      (* Partition preDecToks around digit placeholders *)
      fun findFirstDigit ([], _) = NONE
        | findFirstDigit (t :: rest, idx) =
            if isDigitTok t then SOME idx else findFirstDigit (rest, idx + 1)

      fun findLastDigit ([], _, last) = last
        | findLastDigit (t :: rest, idx, last) =
            findLastDigit (rest, idx + 1, if isDigitTok t then SOME idx else last)

      val firstIntOpt = findFirstDigit (preDecToks, 0)
      val lastIntOpt = findLastDigit (preDecToks, 0, NONE)

      val preVec = Vector.fromList preDecToks
      val preLen = Vector.length preVec
      fun slicePre (lo, hi) =
        if lo >= hi then []
        else List.tabulate (hi - lo, fn k => Vector.sub (preVec, lo + k))

      val (prefixPre, intCoreRaw, postIntPre, useGrouping, scaleCommas) =
        case (firstIntOpt, lastIntOpt) of
          (SOME fi, SOME li) =>
            let
              val pfx = slicePre (0, fi)
              val coreWithCommas = slicePre (fi, li + 1)
              val grp = List.exists (fn TokComma => true | _ => false) coreWithCommas
              val core = List.filter (fn TokComma => false | _ => true) coreWithCommas
              fun countTrailingCommas idx =
                if idx < preLen andalso Vector.sub (preVec, idx) = TokComma then
                  countTrailingCommas (idx + 1)
                else idx
              val afterCommasIdx = countTrailingCommas (li + 1)
              val scCommas = afterCommasIdx - (li + 1)
              val remPre = slicePre (afterCommasIdx, preLen)
            in
              (pfx, core, remPre, grp, scCommas)
            end
        | _ => (preDecToks, [], [], false, 0)

      val postVec = Vector.fromList postDecToks
      val postLen = Vector.length postVec
      fun slicePost (lo, hi) =
        if lo >= hi then []
        else List.tabulate (hi - lo, fn k => Vector.sub (postVec, lo + k))

      val (fracCore, fracSuffix, postScaleCommas) =
        if not hasDec then ([], [], 0)
        else
          case findLastDigit (postDecToks, 0, NONE) of
            SOME lf =>
              let
                fun countTrailingPostCommas idx =
                  if idx < postLen andalso Vector.sub (postVec, idx) = TokComma then
                    countTrailingPostCommas (idx + 1)
                  else idx
                val afterCommasIdx = countTrailingPostCommas (lf + 1)
                val scPost = afterCommasIdx - (lf + 1)
              in
                (slicePost (0, lf + 1), slicePost (afterCommasIdx, postLen), scPost)
              end
          | NONE => ([], postDecToks, 0)

      val (prefix, intSlots, suffix) =
        if hasDec then
          (prefixPre, intCoreRaw @ postIntPre, fracSuffix @ afterSciToks)
        else
          (prefixPre, intCoreRaw, postIntPre @ afterSciToks)

      fun countZeros slots =
        List.foldl (fn (TokDigit SlotZero, a) => a + 1
                     | (TokDigit SlotSpace, a) => a + 1
                     | (_, a) => a) 0 slots
      fun countDigits slots =
        List.foldl (fn (TokDigit _, a) => a + 1 | (_, a) => a) 0 slots

      val pctCount =
        countPercent prefix + countPercent intSlots + countPercent fracCore + countPercent suffix
    in
      {
        prefix = prefix,
        intSlots = intSlots,
        hasDec = hasDec,
        fracSlots = fracCore,
        sci = sciOpt,
        suffix = suffix,
        useGrouping = useGrouping,
        scaleCommas = scaleCommas + postScaleCommas,
        pctCount = pctCount,
        intZeroCount = countZeros intSlots,
        intDigitCount = countDigits intSlots,
        fracZeroCount = countZeros fracCore,
        fracDigitCount = countDigits fracCore
      }
    end

  fun compileSection (secStr : string) : compiled_section =
    if secStr = "" then SecEmpty
    else
      let val toks = lexSection secStr
      in
        if List.exists (fn t => isDigitTok t orelse isDecTok t) toks then
          SecNumeric (compileNumericSection toks)
        else if List.exists isSciTok toks then
          raise FormatError "Exponent in FORMAT_STRING requires mantissa digit placeholders"
        else if looksLikeDatePattern secStr then
          SecDate secStr
        else if List.exists isTextSlot toks then
          SecText toks
        else
          SecLiteralOnly (concatLiteralTokens toks)
      end

  fun parseFormat (pat : string) : format_spec =
    case lowerAscii pat of
      "" => FmtPreset PresetGeneral
    | "general" => FmtPreset PresetGeneral
    | "general number" => FmtPreset PresetGeneral
    | "standard" => FmtSections (List.map compileSection (splitSections "#,##0.00"))
    | "currency" => FmtSections (List.map compileSection (splitSections "$#,##0.00;($#,##0.00);\"$0.00\""))
    | "fixed" => FmtSections (List.map compileSection (splitSections "0.00"))
    | "percent" => FmtSections (List.map compileSection (splitSections "0.00%"))
    | "scientific" => FmtSections (List.map compileSection (splitSections "0.00E+00"))
    | "yes/no" => FmtPreset PresetYesNo
    | "true/false" => FmtPreset PresetTrueFalse
    | "on/off" => FmtPreset PresetOnOff
    | "short date" => FmtPreset PresetShortDate
    | "iso date" => FmtPreset PresetIsoDate
    | _ => FmtSections (List.map compileSection (splitSections pat))

  (* ---- Exact Rational Decimal Formatting (IntInf-only, half-away-from-zero) ---- *)

  local
    val z0 = IntInf.fromInt 0
    val z1 = IntInf.fromInt 1
    val z2 = IntInf.fromInt 2
    val z10 = IntInf.fromInt 10
    val z100 = IntInf.fromInt 100
    val z1000 = IntInf.fromInt 1000

    (* Round non-negative rational `mag * 10^scale` half-away-from-zero to IntInf.int *)
    fun roundScaled (mag : Rational.t, fracPlaces : int) : IntInf.int * IntInf.int =
      let
        val tenPow = IntInf.pow (z10, fracPlaces)
        val scaled = Rational.* (mag, Rational.fromIntInf tenPow)
        val n = Rational.num scaled
        val d = Rational.den scaled
        val (qInt, rem) = IntInf.quotRem (n, d)
        val rounded =
          if IntInf.>= (IntInf.* (rem, z2), d) then IntInf.+ (qInt, z1)
          else qInt
      in
        (rounded, tenPow)
      end

    (* Compute exact `e = floor(log10(mag))` for positive `mag > 0`. *)
    fun floorLog10 (mag : Rational.t) : int =
      let
        val n = Rational.num mag
        val d = Rational.den mag
        val nd = String.size (IntInf.toString n)
        val dd = String.size (IntInf.toString d)
        fun gePow10 e =
          if e >= 0 then IntInf.>= (n, IntInf.* (d, IntInf.pow (z10, e)))
          else IntInf.>= (IntInf.* (n, IntInf.pow (z10, ~e)), d)
        fun ltPow10 e = not (gePow10 e)
        fun up e = if gePow10 (e + 1) then up (e + 1) else e
        fun down e = if ltPow10 e then down (e - 1) else e
      in
        down (up (nd - dd))
      end

    fun insertCommas (s : string) : string =
      let
        val n = String.size s
      in
        if n <= 3 then s
        else
          let
            val buf = CharBuf.new (n + n div 3)
            fun loop i =
              if i >= n then ()
              else
                let val rem = n - i
                in
                  if i > 0 andalso rem mod 3 = 0 then CharBuf.pushChar (buf, #",") else ();
                  CharBuf.pushChar (buf, String.sub (s, i));
                  loop (i + 1)
                end
          in
            loop 0;
            CharBuf.toString buf
          end
      end

    fun emitTokenList (buf : CharBuf.t, toks : sec_token list) : unit =
      List.app (fn TokLit s => CharBuf.pushString (buf, s)
                 | TokPercent => CharBuf.pushChar (buf, #"%")
                 | TokComma => CharBuf.pushChar (buf, #",")
                 | TokTextSlot => ()
                 | _ => ()) toks

    fun formatIntPart (buf : CharBuf.t, intStrRaw : string, spec : numeric_section) : unit =
      let
        val zc = #intZeroCount spec
        val padded =
          if String.size intStrRaw >= zc then intStrRaw
          else repeatChar (#"0", zc - String.size intStrRaw) ^ intStrRaw
        val hasLits = List.exists (fn TokLit _ => true | TokPercent => true | _ => false) (#intSlots spec)
      in
        if not hasLits then
          let val grouped = if #useGrouping spec then insertCommas padded else padded
          in CharBuf.pushString (buf, grouped) end
        else
          (* Interleaved literals inside integer slots: fill digit slots right-to-left *)
          let
            val grouped = if #useGrouping spec then insertCommas padded else padded
            val digOnly = padded
            val slotsRev = List.rev (#intSlots spec)
            val dLen = String.size digOnly
            fun fill ([], dIdx, out) =
                  let
                    val extra = if dIdx >= 0 then String.substring (digOnly, 0, dIdx + 1) else ""
                  in
                    extra ^ String.concat out
                  end
              | fill (TokDigit slot :: rest, dIdx, out) =
                  if dIdx >= 0 then
                    fill (rest, dIdx - 1, String.str (String.sub (digOnly, dIdx)) :: out)
                  else
                    let
                      val ch =
                        case slot of
                          SlotZero => "0"
                        | SlotSpace => " "
                        | SlotHash => ""
                    in
                      fill (rest, dIdx, ch :: out)
                    end
              | fill (TokLit s :: rest, dIdx, out) = fill (rest, dIdx, s :: out)
              | fill (TokPercent :: rest, dIdx, out) = fill (rest, dIdx, "%" :: out)
              | fill (_ :: rest, dIdx, out) = fill (rest, dIdx, out)
          in
            CharBuf.pushString (buf, fill (slotsRev, dLen - 1, []))
          end
      end

    fun formatFracPart (fracPart : IntInf.int, spec : numeric_section) : string =
      let
        val ft = #fracDigitCount spec
      in
        if ft = 0 then ""
        else
          let
            val raw = padLeftZero (IntInf.toString fracPart, ft)
            (* Trim trailing zeros where slot is SlotHash *)
            val slots = List.filter isDigitTok (#fracSlots spec)
            val slotVec = Vector.fromList slots
            fun lastKeep idx =
              if idx < 0 then ~1
              else
                case Vector.sub (slotVec, idx) of
                  TokDigit SlotHash =>
                    if String.sub (raw, idx) = #"0" then lastKeep (idx - 1) else idx
                | _ => idx
            val keepEnd = lastKeep (ft - 1)
          in
            if keepEnd < 0 then ""
            else
              let
                val buf = CharBuf.new (keepEnd + 1)
                (* Walk fracSlots up to keepEnd+1 digits *)
                fun walk ([], _) = ()
                  | walk (TokDigit SlotSpace :: rest, dIdx) =
                      if dIdx > keepEnd then ()
                      else
                        let val ch = String.sub (raw, dIdx)
                        in
                          (* Trailing spaces if beyond last non-zero and slot is Space? Keep digit as char *)
                          CharBuf.pushChar (buf, ch);
                          walk (rest, dIdx + 1)
                        end
                  | walk (TokDigit _ :: rest, dIdx) =
                      if dIdx > keepEnd then ()
                      else (CharBuf.pushChar (buf, String.sub (raw, dIdx)); walk (rest, dIdx + 1))
                  | walk (TokLit s :: rest, dIdx) =
                      if dIdx > keepEnd andalso dIdx > 0 then ()
                      else (CharBuf.pushString (buf, s); walk (rest, dIdx))
                  | walk (TokPercent :: rest, dIdx) =
                      if dIdx > keepEnd andalso dIdx > 0 then ()
                      else (CharBuf.pushChar (buf, #"%"); walk (rest, dIdx))
                  | walk (_ :: rest, dIdx) = walk (rest, dIdx)
              in
                walk (#fracSlots spec, 0);
                CharBuf.toString buf
              end
          end
      end

    fun formatMantissaAndExp (buf : CharBuf.t,
                              intStrRaw : string,
                              fracPart : IntInf.int,
                              spec : numeric_section,
                              expOpt : int option) : unit =
      let
        val () = emitTokenList (buf, #prefix spec)
        val () = formatIntPart (buf, intStrRaw, spec)
        val fracStr = formatFracPart (fracPart, spec)
        val () =
          if #hasDec spec then
            if fracStr <> "" orelse #fracDigitCount spec = 0 then
              (CharBuf.pushChar (buf, #"."); CharBuf.pushString (buf, fracStr))
            else ()
          else ()
        val () =
          case (expOpt, #sci spec) of
            (SOME e, SOME sp) =>
              let
                val () = CharBuf.pushChar (buf, if #upper sp then #"E" else #"e")
                val () =
                  if e < 0 then CharBuf.pushChar (buf, #"-")
                  else if #alwaysPlus sp then CharBuf.pushChar (buf, #"+")
                  else ()
                val absE = Int.abs e
              in
                CharBuf.pushString (buf, padLeftZero (Int.toString absE, #expDigits sp))
              end
          | _ => ()
        val () = emitTokenList (buf, #suffix spec)
      in
        ()
      end
  in
    fun formatRationalNumeric (spec : numeric_section, emitMinus : bool, mag0 : Rational.t) : string =
      let
        val mag1 =
          if #pctCount spec = 0 then mag0
          else Rational.* (mag0, Rational.fromIntInf (IntInf.pow (z100, #pctCount spec)))
        val mag =
          if #scaleCommas spec = 0 then mag1
          else Rational./ (mag1, Rational.fromIntInf (IntInf.pow (z1000, #scaleCommas spec)))
        val buf = CharBuf.new 32
      in
        case #sci spec of
          NONE =>
            let
              val (rounded, tenPow) = roundScaled (mag, #fracDigitCount spec)
              val (intPart, fracPart) = IntInf.quotRem (rounded, tenPow)
              val intStrRaw =
                if IntInf.compare (intPart, z0) = EQUAL then ""
                else IntInf.toString intPart
              val isRoundedZero = (IntInf.compare (rounded, z0) = EQUAL)
            in
              if emitMinus andalso not isRoundedZero then CharBuf.pushChar (buf, #"-") else ();
              formatMantissaAndExp (buf, intStrRaw, fracPart, spec, NONE);
              CharBuf.toString buf
            end
        | SOME _ =>
            let
              val intGroupDigits =
                if #intDigitCount spec > 1 then #intDigitCount spec else 1
              val (e, mant) =
                if Rational.isZero mag then (0, Rational.zero)
                else
                  let
                    val e0 = floorLog10 mag
                    val eAdj =
                      if intGroupDigits = 1 then e0
                      else
                        let val m = e0 mod intGroupDigits
                        in e0 - m end
                    val scale =
                      if eAdj >= 0 then Rational.make (z1, IntInf.pow (z10, eAdj))
                      else Rational.fromIntInf (IntInf.pow (z10, ~eAdj))
                  in
                    (eAdj, Rational.* (mag, scale))
                  end
              val (rounded0, tenPow) = roundScaled (mant, #fracDigitCount spec)
              val overflowLimit = IntInf.* (IntInf.pow (z10, intGroupDigits), tenPow)
              val (finalRounded, finalE) =
                if not (Rational.isZero mag) andalso IntInf.>= (rounded0, overflowLimit) then
                  let
                    val step = Rational.fromIntInf (IntInf.pow (z10, intGroupDigits))
                    val (qR, _) = roundScaled (Rational./ (mant, step), #fracDigitCount spec)
                  in (qR, e + intGroupDigits) end
                else
                  (rounded0, e)
              val (intPart, fracPart) = IntInf.quotRem (finalRounded, tenPow)
              val intStrRaw =
                if IntInf.compare (intPart, z0) = EQUAL then ""
                else IntInf.toString intPart
              val isRoundedZero = (IntInf.compare (finalRounded, z0) = EQUAL)
            in
              if emitMinus andalso not isRoundedZero then CharBuf.pushChar (buf, #"-") else ();
              formatMantissaAndExp (buf, intStrRaw, fracPart, spec, SOME finalE);
              CharBuf.toString buf
            end
      end
  end

  fun realToShortestRational (r : real) : Rational.t =
    let
      val dec = Real.toDecimal r
      val digits = #digits dec
      val exp = #exp dec
      val sign = #sign dec
      val k = List.length digits
    in
      if k = 0 then Rational.zero
      else
        let
          val z10 = IntInf.fromInt 10
          val magInt =
            List.foldl (fn (d, acc) => IntInf.+ (IntInf.* (acc, z10), IntInf.fromInt d))
                       (IntInf.fromInt 0) digits
          val signedInt = if sign then IntInf.~ magInt else magInt
          val p = exp - k
        in
          if p >= 0 then Rational.fromIntInf (IntInf.* (signedInt, IntInf.pow (z10, p)))
          else Rational.make (signedInt, IntInf.pow (z10, ~p))
        end
    end

  fun formatDatePattern (pat : string, d : CivilDate.t) : string =
    let
      val {year, month, day} = CivilDate.toYmd d
      val n = String.size pat
      val buf = CharBuf.new 16
      fun runLen (i, ch) =
        if i >= n then 0
        else if Char.toLower (String.sub (pat, i)) = ch then 1 + runLen (i + 1, ch)
        else 0
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let
            val c = String.sub (pat, i)
            val lc = Char.toLower c
          in
            case lc of
              #"y" =>
                let val k = runLen (i, #"y")
                in
                  if k <= 2 then
                    CharBuf.pushString (buf, padLeftZero (Int.toString ((Int.abs year) mod 100), 2))
                  else
                    CharBuf.pushString (buf, padYear4 year);
                  loop (i + k)
                end
            | #"m" =>
                let val k = runLen (i, #"m")
                in
                  if k = 1 then CharBuf.pushString (buf, Int.toString month)
                  else CharBuf.pushString (buf, padLeftZero (Int.toString month, 2));
                  loop (i + k)
                end
            | #"d" =>
                let val k = runLen (i, #"d")
                in
                  if k = 1 then CharBuf.pushString (buf, Int.toString day)
                  else CharBuf.pushString (buf, padLeftZero (Int.toString day, 2));
                  loop (i + k)
                end
            | _ =>
                (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop 0
    end

  fun renderTextTokens (toks : sec_token list, txt : string) : string =
    let
      val buf = CharBuf.new (String.size txt + 8)
      fun emit tok =
        case tok of
          TokLit s => CharBuf.pushString (buf, s)
        | TokTextSlot => CharBuf.pushString (buf, txt)
        | TokPercent => CharBuf.pushChar (buf, #"%")
        | TokComma => CharBuf.pushChar (buf, #",")
        | _ => ()
    in
      List.app emit toks;
      CharBuf.toString buf
    end

  fun formatSectionRational (sec : compiled_section, emitMinus : bool, mag : Rational.t) : string =
    case sec of
      SecEmpty => ""
    | SecLiteralOnly s => s
    | SecText toks => renderTextTokens (toks, Rational.toString mag)
    | SecDate _ => Rational.toString mag
    | SecNumeric nspec => formatRationalNumeric (nspec, emitMinus, mag)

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
        | FmtSections secs =>
            let
              val nSecs = List.length secs
              fun nthSec idx = List.nth (secs, idx)
            in
              case v of
                Empty =>
                  if nSecs >= 4 then
                    (case nthSec 3 of
                       SecEmpty => ""
                     | SecLiteralOnly s => s
                     | SecText toks => renderTextTokens (toks, "")
                     | SecDate _ => ""
                     | SecNumeric nspec => formatRationalNumeric (nspec, false, Rational.zero))
                  else ""
              | VString s =>
                  if nSecs >= 4 then
                    (case nthSec 3 of
                       SecText toks => renderTextTokens (toks, s)
                     | SecLiteralOnly lit => lit
                     | _ => s)
                  else s
              | VDate d =>
                  (case nthSec 0 of
                     SecDate pat => formatDatePattern (pat, d)
                   | _ => CalendarFormat.toIsoDate d)
              | VBool _ => toString v
              | VReal r =>
                  if not (Real.isFinite r) then formatRealPlain r
                  else
                    let
                      val q = realToShortestRational r
                      val sgn = Rational.sign q
                    in
                      if sgn > 0 then
                        formatSectionRational (nthSec 0, false, q)
                      else if sgn < 0 then
                        if nSecs >= 2 then
                          formatSectionRational (nthSec 1, false, Rational.abs q)
                        else
                          formatSectionRational (nthSec 0, true, Rational.abs q)
                      else
                        if nSecs >= 3 then
                          formatSectionRational (nthSec 2, false, Rational.zero)
                        else
                          formatSectionRational (nthSec 0, false, Rational.zero)
                    end
              | VRational q =>
                  let val sgn = Rational.sign q
                  in
                    if sgn > 0 then
                      formatSectionRational (nthSec 0, false, q)
                    else if sgn < 0 then
                      if nSecs >= 2 then
                        formatSectionRational (nthSec 1, false, Rational.abs q)
                      else
                        formatSectionRational (nthSec 0, true, Rational.abs q)
                    else
                      if nSecs >= 3 then
                        formatSectionRational (nthSec 2, false, Rational.zero)
                      else
                        formatSectionRational (nthSec 0, false, Rational.zero)
                  end
              | VInt64 i =>
                  let val q = Rational.fromIntInf (Int64.toLarge i)
                      val sgn = Rational.sign q
                  in
                    if sgn > 0 then
                      formatSectionRational (nthSec 0, false, q)
                    else if sgn < 0 then
                      if nSecs >= 2 then
                        formatSectionRational (nthSec 1, false, Rational.abs q)
                      else
                        formatSectionRational (nthSec 0, true, Rational.abs q)
                    else
                      if nSecs >= 3 then
                        formatSectionRational (nthSec 2, false, Rational.zero)
                      else
                        formatSectionRational (nthSec 0, false, Rational.zero)
                  end
              | VError e => errorTag e
            end

  fun formatWithString (pat : string) (v : cell_val) : string =
    formatVal (parseFormat pat) v
end
