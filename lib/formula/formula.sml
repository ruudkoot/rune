(* Shared spreadsheet formula lexer, parser, AST, dialect converter, relative
   address shifter, dependency extractor, and pure-SML evaluator for both
   ECMA-376 SpreadsheetML (`ExcelA1`) and OASIS OpenFormula (`OpenFormula`).

   Implements: FORMULA *)
structure Formula :> FORMULA =
struct
  datatype dialect = ExcelA1 | OpenFormula

  datatype date_epoch =
      EpochExcel1900
    | EpochExcel1904
    | EpochNullDate of CivilDate.t

  type cell_ref = {
    col : int,
    row : int,
    colAbs : bool,
    rowAbs : bool
  }

  datatype area_ref =
      SingleCell of {sheet : string option, sheetAbs : bool, endSheet : string option, cell : cell_ref}
    | CellRange of {sheet : string option, sheetAbs : bool, endSheet : string option, topLeft : cell_ref, bottomRight : cell_ref}
    | ColRange of {sheet : string option, col1 : int, abs1 : bool, col2 : int, abs2 : bool}
    | RowRange of {sheet : string option, row1 : int, abs1 : bool, row2 : int, abs2 : bool}
    | StructRef of {table : string option, spec : string}

  datatype formula_error =
      ErrNull | ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA
    | ErrGettingData | ErrSpill | ErrCalc | ErrCode of int

  datatype value =
      VEmpty
    | VNum of real
    | VStr of string
    | VBool of bool
    | VErr of formula_error
    | VArray of value list list

  datatype expr =
      ENum of real
    | EStr of string
    | EBool of bool
    | EErr of formula_error
    | ERef of area_ref
    | EName of {sheet : string option, name : string}
    | EArray of expr list list
    | EUnary of string * expr
    | EBinary of string * expr * expr
    | EPostfix of string * expr
    | ECall of string * expr list
    | EMissingArg

  exception FormulaError of {offset : int, message : string}

  type eval_env = {
    currentSheet : string,
    currentCell : {row : int, col : int},
    dateEpoch : date_epoch,
    resolveCell : string * int * int -> value,
    resolveName : string option * string -> expr option,
    resolveStructRef : string option * string -> value option
  }

  val maxExcelRow : int = 1048576
  val maxExcelCol : int = 16384
  val maxParseDepth : int = 256
  val maxAstNodes : int = 20000
  val maxEvalDepth : int = 256
  val maxEvalSteps : int = 500000
  val maxCells : IntInf.int = IntInf.fromInt 200000
  val maxStringLen : int = 32767
  val maxCellMemo : int = 4096

  val odfDefaultEpoch : date_epoch =
    EpochNullDate (CivilDate.fromYmd {year = 1899, month = 12, day = 30})

  fun fail (off, msg) = raise FormulaError {offset = off, message = msg}

  (* ---- Strict overflow-safe integer & real parsing ---- *)

  fun parseUnsignedBounded (s : string, minV : int, maxV : int, allowLeadZero : bool) : int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else if not allowLeadZero andalso n > 1 andalso String.sub (s, 0) = #"0" then NONE
      else
        let
          fun lp (i, acc) =
            if i >= n then
              if acc >= minV andalso acc <= maxV then SOME acc else NONE
            else
              let val c = String.sub (s, i)
              in
                if Char.isDigit c then
                  let val d = Char.ord c - Char.ord #"0"
                  in
                    if acc > (maxV - d) div 10 then NONE
                    else lp (i + 1, acc * 10 + d)
                  end
                else NONE
              end
        in lp (0, 0) end
    end

  fun parseSignedBounded (s : string, maxAbs : int) : int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val (neg, i0) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
        in
          if i0 >= n then NONE
          else
            case parseUnsignedBounded (String.extract (s, i0, NONE), 0, maxAbs, true) of
              SOME v => SOME (if neg then ~v else v)
            | NONE => NONE
        end
    end

  fun parseExcelNumber (raw : string) : real option =
    let
      val s0 = Ascii.trim raw
      val n0 = String.size s0
    in
      if n0 = 0 then NONE
      else
        let
          val (isPct, s1) =
            if String.sub (s0, n0 - 1) = #"%" then
              (true, Ascii.trim (String.substring (s0, 0, n0 - 1)))
            else (false, s0)
          val n = String.size s1
        in
          if n = 0 then NONE
          else
            let
              val i0 =
                case String.sub (s1, 0) of
                  #"+" => 1
                | #"-" => 1
                | _ => 0
              fun rdDigs j = if j < n andalso Char.isDigit (String.sub (s1, j)) then rdDigs (j + 1) else j
              val i1 = rdDigs i0
              val (i2, hasFrac) =
                if i1 < n andalso String.sub (s1, i1) = #"." then
                  let val j = rdDigs (i1 + 1) in (j, j > i1 + 1) end
                else (i1, false)
              val hasMant = i1 > i0 orelse hasFrac
              val (i3, expOk) =
                if i2 < n andalso (String.sub (s1, i2) = #"e" orelse String.sub (s1, i2) = #"E") then
                  let
                    val k0 =
                      if i2 + 1 < n andalso (String.sub (s1, i2 + 1) = #"+" orelse String.sub (s1, i2 + 1) = #"-")
                      then i2 + 2
                      else i2 + 1
                    val k1 = rdDigs k0
                  in (k1, k1 > k0) end
                else (i2, true)
            in
              if not hasMant orelse not expOk orelse i3 <> n then NONE
              else
                let
                  val smlNum = String.map (fn #"-" => #"~" | c => c) s1
                in
                  case Real.fromString smlNum of
                    SOME r =>
                      if Real.isFinite r then
                        let val v = if isPct then r / 100.0 else r
                        in if Real.isFinite v then SOME (if Real.== (v, 0.0) then 0.0 else v) else NONE end
                      else NONE
                  | NONE => NONE
                end
            end
        end
    end

  fun errorToString e =
    case e of
      ErrNull => "#NULL!" | ErrDiv0 => "#DIV/0!" | ErrValue => "#VALUE!"
    | ErrRef => "#REF!" | ErrName => "#NAME?" | ErrNum => "#NUM!"
    | ErrNA => "#N/A" | ErrGettingData => "#GETTING_DATA"
    | ErrSpill => "#SPILL!" | ErrCalc => "#CALC!"
    | ErrCode c => "Err:" ^ Int.toString c

  fun parseError s =
    let val u = Ascii.toUpper (Ascii.trim s)
    in
      case u of
        "#NULL!" => SOME ErrNull | "#DIV/0!" => SOME ErrDiv0 | "#VALUE!" => SOME ErrValue
      | "#REF!" => SOME ErrRef | "#NAME?" => SOME ErrName | "#NUM!" => SOME ErrNum
      | "#N/A" => SOME ErrNA | "#GETTING_DATA" => SOME ErrGettingData
      | "#SPILL!" => SOME ErrSpill | "#CALC!" => SOME ErrCalc
      | _ =>
          if String.isPrefix "ERR:" u then
            Option.map ErrCode (parseUnsignedBounded (String.extract (u, 4, NONE), 0, 1000000, true))
          else NONE
    end

  (* ---- A1 & R1C1 codecs (0-based) ---- *)

  fun colToLetters (col : int) : string =
    let
      fun lp (n, acc) =
        let val d = n mod 26
            val ch = Char.chr (Char.ord #"A" + d)
            val q = n div 26
        in if q = 0 then String.implode (ch :: acc) else lp (q - 1, ch :: acc) end
    in if col < 0 then "A" else lp (col, []) end

  fun lettersToCol (s : string) : int option =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then
          if acc >= 1 andalso acc <= maxExcelCol then SOME (acc - 1) else NONE
        else
          let val c = Char.toUpper (String.sub (s, i))
          in
            if c >= #"A" andalso c <= #"Z" then
              lp (i + 1, acc * 26 + (Char.ord c - Char.ord #"A" + 1))
            else NONE
          end
    in if n = 0 orelse n > 3 then NONE else lp (0, 0) end

  fun parseRow1Based (s : string) : int option =
    parseUnsignedBounded (s, 1, maxExcelRow, false)

  fun parseA1 (raw : string) : cell_ref option =
    let
      val s = Ascii.trim raw
      val n = String.size s
      fun takeWhile pred i = if i < n andalso pred (String.sub (s, i)) then takeWhile pred (i + 1) else i
      val (colAbs, i0) = if n > 0 andalso String.sub (s, 0) = #"$" then (true, 1) else (false, 0)
      val i1 = takeWhile Char.isAlpha i0
      val (rowAbs, i2) = if i1 < n andalso String.sub (s, i1) = #"$" then (true, i1 + 1) else (false, i1)
      val i3 = takeWhile Char.isDigit i2
    in
      if i1 = i0 orelse i3 = i2 orelse i3 <> n then NONE
      else
        case (lettersToCol (String.substring (s, i0, i1 - i0)),
              parseRow1Based (String.substring (s, i2, i3 - i2))) of
          (SOME c, SOME r) =>
            SOME {col = c, row = r - 1, colAbs = colAbs, rowAbs = rowAbs}
        | _ => NONE
    end

  fun formatA1 ({col, row, colAbs, rowAbs} : cell_ref) : string =
    (if colAbs then "$" else "") ^ colToLetters col ^ (if rowAbs then "$" else "") ^ Int.toString (row + 1)

  fun parseR1C1 {baseRow : int, baseCol : int} (raw : string) : cell_ref option =
    let
      val s = Ascii.toUpper (Ascii.trim raw)
      val n = String.size s
      fun parsePart (i, base, maxBound) =
        if i >= n then
          if base >= 0 andalso base < maxBound then SOME (base, false, i) else NONE
        else if String.sub (s, i) = #"[" then
          let
            fun fEnd j = if j >= n then ~1 else if String.sub (s, j) = #"]" then j else fEnd (j + 1)
            val e = fEnd (i + 1)
          in
            if e < 0 then NONE
            else
              case parseSignedBounded (String.substring (s, i + 1, e - i - 1), maxBound) of
                SOME d =>
                  let val v = IntInf.+ (IntInf.fromInt base, IntInf.fromInt d)
                  in
                    if IntInf.>= (v, IntInf.fromInt 0) andalso IntInf.< (v, IntInf.fromInt maxBound) then
                      SOME (IntInf.toInt v, false, e + 1)
                    else NONE
                  end
              | NONE => NONE
          end
        else
          let
            fun fDig j = if j < n andalso Char.isDigit (String.sub (s, j)) then fDig (j + 1) else j
            val e = fDig i
          in
            if e = i then
              if base >= 0 andalso base < maxBound then SOME (base, false, i) else NONE
            else
              case parseUnsignedBounded (String.substring (s, i, e - i), 1, maxBound, false) of
                SOME v => SOME (v - 1, true, e)
              | NONE => NONE
          end
    in
      if n >= 2 andalso String.sub (s, 0) = #"R" then
        case parsePart (1, baseRow, maxExcelRow) of
          SOME (r, rAbs, i1) =>
            if i1 < n andalso String.sub (s, i1) = #"C" then
              (case parsePart (i1 + 1, baseCol, maxExcelCol) of
                 SOME (c, cAbs, i2) =>
                   if i2 = n then SOME {row = r, col = c, rowAbs = rAbs, colAbs = cAbs}
                   else NONE
               | NONE => NONE)
            else NONE
        | NONE => NONE
      else NONE
    end

  fun formatR1C1 {baseRow : int, baseCol : int} ({row, col, rowAbs, colAbs} : cell_ref) : string =
    let
      fun fmt (abs, v, base) =
        if abs then Int.toString (v + 1)
        else
          let
            val d = IntInf.- (IntInf.fromInt v, IntInf.fromInt base)
            val z0 = IntInf.fromInt 0
          in
            if IntInf.compare (d, z0) = EQUAL then ""
            else if IntInf.< (d, z0) then "[-" ^ IntInf.toString (IntInf.~ d) ^ "]"
            else "[" ^ IntInf.toString d ^ "]"
          end
    in "R" ^ fmt (rowAbs, row, baseRow) ^ "C" ^ fmt (colAbs, col, baseCol) end

  (* ---- OpenFormula bracketed reference parser ---- *)

  fun splitOdfSheetAndAddr (s : string, off : int) : string option * bool * string =
    let
      val n = String.size s
      fun skipDollar i = if i < n andalso String.sub (s, i) = #"$" then (true, i + 1) else (false, i)
      val (sheetOpt, sheetAbs, colStart) =
        if n > 0 andalso String.sub (s, 0) = #"." then (NONE, false, 1)
        else
          let val (sAbs, i0) = skipDollar 0
          in
            if i0 < n andalso String.sub (s, i0) = #"'" then
              let
                val buf = CharBuf.new 16
                fun readQ i =
                  if i >= n then fail (off, "unterminated quoted sheet name")
                  else if String.sub (s, i) = #"'" then
                    if i + 1 < n andalso String.sub (s, i + 1) = #"'" then
                      (CharBuf.pushChar (buf, #"'"); readQ (i + 2))
                    else (CharBuf.toString buf, i + 1)
                  else (CharBuf.pushChar (buf, String.sub (s, i)); readQ (i + 1))
                val (shName, afterQ) = readQ (i0 + 1)
                val afterDot =
                  if afterQ < n andalso (String.sub (s, afterQ) = #"." orelse String.sub (s, afterQ) = #"!") then
                    afterQ + 1
                  else fail (off, "expected '.' after quoted sheet name in OpenFormula reference")
              in (SOME shName, sAbs, afterDot) end
            else
              let
                fun findSep i =
                  if i >= n then NONE
                  else if String.sub (s, i) = #"." orelse String.sub (s, i) = #"!" then SOME i
                  else findSep (i + 1)
              in
                case findSep i0 of
                  SOME sep =>
                    let val sh = String.substring (s, i0, sep - i0)
                    in (if sh = "" then NONE else SOME sh, sAbs, sep + 1) end
                | NONE => (NONE, false, 0)
              end
          end
    in
      (sheetOpt, sheetAbs, String.extract (s, colStart, NONE))
    end

  fun parseColPart (raw : string) : (int * bool) option =
    let
      val s = Ascii.trim raw
      val (isAbs, body) =
        if String.size s > 0 andalso String.sub (s, 0) = #"$" then (true, String.extract (s, 1, NONE))
        else (false, s)
    in
      Option.map (fn c => (c, isAbs)) (lettersToCol body)
    end

  fun parseRowPart (raw : string) : (int * bool) option =
    let
      val s = Ascii.trim raw
      val (isAbs, body) =
        if String.size s > 0 andalso String.sub (s, 0) = #"$" then (true, String.extract (s, 1, NONE))
        else (false, s)
    in
      Option.map (fn r => (r - 1, isAbs)) (parseRow1Based body)
    end

  fun parseOdfBracketRef (inner : string, off : int) : area_ref =
    let
      val n = String.size inner
      fun findColon (i, inQ) =
        if i >= n then NONE
        else
          let val c = String.sub (inner, i)
          in
            if c = #"'" then findColon (i + 1, not inQ)
            else if c = #":" andalso not inQ then SOME i
            else findColon (i + 1, inQ)
          end
    in
      case findColon (0, false) of
        NONE =>
          let val (sh, sAbs, a1Str) = splitOdfSheetAndAddr (inner, off)
          in
            case parseA1 a1Str of
              SOME c => SingleCell {sheet = sh, sheetAbs = sAbs, endSheet = NONE, cell = c}
            | NONE => fail (off, "invalid OpenFormula cell reference '" ^ inner ^ "'")
          end
      | SOME ci =>
          let
            val p1 = String.substring (inner, 0, ci)
            val p2 = String.extract (inner, ci + 1, NONE)
            val (sh1, sAbs1, a1) = splitOdfSheetAndAddr (p1, off)
            val (sh2, _, a2) = splitOdfSheetAndAddr (p2, off + ci + 1)
            val endSh = case sh2 of SOME s => if SOME s = sh1 then NONE else SOME s | NONE => NONE
          in
            case (parseA1 a1, parseA1 a2) of
              (SOME c1, SOME c2) =>
                CellRange {sheet = sh1, sheetAbs = sAbs1, endSheet = endSh, topLeft = c1, bottomRight = c2}
            | _ =>
                (case (parseColPart a1, parseColPart a2) of
                   (SOME (c1, abs1), SOME (c2, abs2)) =>
                     ColRange {sheet = sh1, col1 = c1, abs1 = abs1, col2 = c2, abs2 = abs2}
                 | _ =>
                     (case (parseRowPart a1, parseRowPart a2) of
                        (SOME (r1, abs1), SOME (r2, abs2)) =>
                          RowRange {sheet = sh1, row1 = r1, abs1 = abs1, row2 = r2, abs2 = abs2}
                      | _ => fail (off, "invalid OpenFormula range reference '" ^ inner ^ "'")))
          end
    end

  (* ---- Shared Lexer & Recursive-Descent Parser ---- *)

  datatype tok =
      TNum of real
    | TStr of string
    | TIdent of string
    | TQuoted of string
    | TStruct of string
    | TOdfRef of area_ref
    | TErr of formula_error
    | TOp of string
    | TLParen | TRParen | TLBrace | TRBrace
    | TPipe
    | TEof

  fun lexFormula (dl : dialect, rawSrc : string) : (tok * int * bool) list =
    let
      val src =
        case dl of
          OpenFormula =>
            let
              val s0 = Ascii.trim rawSrc
              val s1 =
                if String.size s0 >= 3 andalso Ascii.toLower (String.substring (s0, 0, 3)) = "of:" then
                  String.extract (s0, 3, NONE)
                else s0
            in if String.size s1 > 0 andalso String.sub (s1, 0) = #"=" then String.extract (s1, 1, NONE) else s1 end
        | ExcelA1 =>
            let val s0 = Ascii.trim rawSrc
            in if String.size s0 > 0 andalso String.sub (s0, 0) = #"=" then String.extract (s0, 1, NONE) else s0 end
      val n = String.size src
      val toksRev = ref ([] : (tok * int * bool) list)
      fun push t off sp = toksRev := (t, off, sp) :: !toksRev

      fun isIdentChar c = Char.isAlphaNum c orelse c = #"_" orelse c = #"." orelse c = #"$"

      fun lp (i, hadSpace) =
        if i >= n then push TEof n hadSpace
        else
          let val c = String.sub (src, i)
          in
            if Char.isSpace c then lp (i + 1, true)
            else if c = #"\"" then
              let
                val buf = CharBuf.new 32
                fun rd j =
                  if j >= n then fail (i, "unterminated string literal in formula")
                  else if String.sub (src, j) = #"\"" then
                    if j + 1 < n andalso String.sub (src, j + 1) = #"\"" then
                      (CharBuf.pushChar (buf, #"\""); rd (j + 2))
                    else (push (TStr (CharBuf.toString buf)) i hadSpace; lp (j + 1, false))
                  else (CharBuf.pushChar (buf, String.sub (src, j)); rd (j + 1))
              in rd (i + 1) end
            else if c = #"'" then
              let
                val buf = CharBuf.new 16
                fun rd j =
                  if j >= n then fail (i, "unterminated quoted sheet name")
                  else if String.sub (src, j) = #"'" then
                    if j + 1 < n andalso String.sub (src, j + 1) = #"'" then
                      (CharBuf.pushChar (buf, #"'"); rd (j + 2))
                    else (push (TQuoted (CharBuf.toString buf)) i hadSpace; lp (j + 1, false))
                  else (CharBuf.pushChar (buf, String.sub (src, j)); rd (j + 1))
              in rd (i + 1) end
            else if c = #"[" then
              (case dl of
                 OpenFormula =>
                   let
                     fun findClose (j, inQ) =
                       if j >= n then fail (i, "unterminated '[' cell reference")
                       else
                         let val ch = String.sub (src, j)
                         in
                           if ch = #"'" then findClose (j + 1, not inQ)
                           else if ch = #"]" andalso not inQ then j
                           else findClose (j + 1, inQ)
                         end
                     val jEnd = findClose (i + 1, false)
                     val inner = String.substring (src, i + 1, jEnd - (i + 1))
                   in push (TOdfRef (parseOdfBracketRef (inner, i))) i hadSpace; lp (jEnd + 1, false) end
               | ExcelA1 =>
                   let
                     fun rd (j, depth) =
                       if j >= n then fail (i, "unterminated '[' structured reference")
                       else
                         case String.sub (src, j) of
                           #"[" => rd (j + 1, depth + 1)
                         | #"]" => if depth = 1 then j + 1 else rd (j + 1, depth - 1)
                         | _ => rd (j + 1, depth)
                     val e = rd (i + 1, 1)
                   in push (TStruct (String.substring (src, i, e - i))) i hadSpace; lp (e, false) end)
            else if c = #"#" then
              let
                fun rd j =
                  if j < n andalso (Char.isAlphaNum (String.sub (src, j)) orelse String.sub (src, j) = #"/" orelse String.sub (src, j) = #"_" orelse String.sub (src, j) = #"!" orelse String.sub (src, j) = #"?")
                  then
                    let val ch = String.sub (src, j)
                    in if ch = #"!" orelse ch = #"?" then j + 1 else rd (j + 1) end
                  else j
                val e = rd (i + 1)
                val lit = String.substring (src, i, e - i)
              in
                case parseError lit of
                  SOME err => (push (TErr err) i hadSpace; lp (e, false))
                | NONE => (push (TOp "#") i hadSpace; lp (i + 1, false))
              end
            else if Char.isDigit c orelse (c = #"." andalso i + 1 < n andalso Char.isDigit (String.sub (src, i + 1))) then
              let
                fun rdInt j = if j < n andalso Char.isDigit (String.sub (src, j)) then rdInt (j + 1) else j
                val j1 = rdInt i
                val j2 = if j1 < n andalso String.sub (src, j1) = #"." then rdInt (j1 + 1) else j1
                val j3 =
                  if j2 < n andalso (String.sub (src, j2) = #"e" orelse String.sub (src, j2) = #"E") then
                    let
                      val k0 =
                        if j2 + 1 < n andalso (String.sub (src, j2 + 1) = #"+" orelse String.sub (src, j2 + 1) = #"-")
                        then j2 + 2
                        else j2 + 1
                      val k1 = rdInt k0
                    in
                      if k1 = k0 then fail (i, "malformed exponent in numeric literal")
                      else k1
                    end
                  else j2
                val rawNum = String.substring (src, i, j3 - i)
                val numStr = String.map (fn #"-" => #"~" | ch => ch) rawNum
              in
                case Real.fromString numStr of
                  SOME r =>
                    if Real.isFinite r then (push (TNum r) i hadSpace; lp (j3, false))
                    else (push (TErr ErrNum) i hadSpace; lp (j3, false))
                | NONE => fail (i, "invalid numeric literal '" ^ rawNum ^ "'")
              end
            else if c = #"(" then (push TLParen i hadSpace; lp (i + 1, false))
            else if c = #")" then (push TRParen i hadSpace; lp (i + 1, false))
            else if c = #"{" then (push TLBrace i hadSpace; lp (i + 1, false))
            else if c = #"}" then (push TRBrace i hadSpace; lp (i + 1, false))
            else if c = #"|" then (push TPipe i hadSpace; lp (i + 1, false))
            else if i + 1 < n andalso (String.substring (src, i, 2) = "<>" orelse String.substring (src, i, 2) = "<=" orelse String.substring (src, i, 2) = ">=") then
              (push (TOp (String.substring (src, i, 2))) i hadSpace; lp (i + 2, false))
            else if c = #"+" orelse c = #"-" orelse c = #"*" orelse c = #"/" orelse c = #"^"
                    orelse c = #"&" orelse c = #"=" orelse c = #"<" orelse c = #">"
                    orelse c = #":" orelse c = #"," orelse c = #";" orelse c = #"!"
                    orelse c = #"%" orelse c = #"@" orelse c = #"~" then
              (push (TOp (String.str c)) i hadSpace; lp (i + 1, false))
            else if isIdentChar c then
              let
                fun rd j = if j < n andalso isIdentChar (String.sub (src, j)) then rd (j + 1) else j
                val e = rd (i + 1)
              in push (TIdent (String.substring (src, i, e - i))) i hadSpace; lp (e, false) end
            else fail (i, "unexpected character '" ^ String.str c ^ "' in formula")
          end
      val () = lp (0, false)
    in List.rev (!toksRev) end

  fun parse (dl : dialect) (src : string) : expr =
    let
      val ts = Vector.fromList (lexFormula (dl, src))
      val pos = ref 0
      val nodeCount = ref 0
      fun peek () = Vector.sub (ts, !pos)
      fun peekAt k =
        if !pos + k < Vector.length ts then Vector.sub (ts, !pos + k)
        else (TEof, String.size src, false)
      fun bump () =
        let val t = peek ()
        in (case #1 t of TEof => () | _ => pos := !pos + 1); t end
      fun enterDepth (d, off) =
        if d > maxParseDepth then
          fail (off, "formula nesting depth exceeds limit (" ^ Int.toString maxParseDepth ^ ")")
        else ()
      fun bumpNode off =
        (nodeCount := !nodeCount + 1;
         if !nodeCount > maxAstNodes then
           fail (off, "formula AST node count exceeds limit (" ^ Int.toString maxAstNodes ^ ")")
         else ())
      fun mkBin (off, opS, a, b) = (bumpNode off; EBinary (opS, a, b))
      fun mkUn (off, opS, a) = (bumpNode off; EUnary (opS, a))
      fun mkPost (off, opS, a) = (bumpNode off; EPostfix (opS, a))

      fun isArgSep t =
        case (dl, t) of
          (ExcelA1, TOp ",") => true
        | (OpenFormula, TOp ";") => true
        | _ => false

      fun isRefExpr e =
        case e of
          ERef _ => true
        | EName _ => true
        | EBinary (" ", _, _) => true
        | EBinary (":", _, _) => true
        | ECall _ => true
        | _ => false

      fun isRefStarter (t, nextT) =
        case t of
          TIdent _ => true
        | TQuoted _ => true
        | TOdfRef _ => true
        | TStruct _ => true
        | TLParen => true
        | TNum _ => (case nextT of TOp ":" => true | _ => false)
        | _ => false

      fun rowNumFromExpr e =
        case e of
          ENum r =>
            if Real.isFinite r andalso Real.>= (r, 1.0) andalso Real.<= (r, Real.fromInt maxExcelRow)
               andalso Real.== (r, Real.realFloor r) then
              SOME (Real.trunc r - 1, false)
            else NONE
        | EName {sheet = NONE, name} => parseRowPart name
        | _ => NONE

      fun parseExpr d = parseCompare d

      and parseCompare d =
        let
          fun lp lhs =
            case peek () of
              (TOp opStr, off, _) =>
                if opStr = "=" orelse opStr = "<>" orelse opStr = "<" orelse opStr = "<=" orelse opStr = ">" orelse opStr = ">=" then
                  (ignore (bump ()); lp (mkBin (off, opStr, lhs, parseConcat d)))
                else lhs
            | _ => lhs
        in lp (parseConcat d) end

      and parseConcat d =
        let
          fun lp lhs =
            case peek () of
              (TOp "&", off, _) => (ignore (bump ()); lp (mkBin (off, "&", lhs, parseAdd d)))
            | _ => lhs
        in lp (parseAdd d) end

      and parseAdd d =
        let
          fun lp lhs =
            case peek () of
              (TOp "+", off, _) => (ignore (bump ()); lp (mkBin (off, "+", lhs, parseMul d)))
            | (TOp "-", off, _) => (ignore (bump ()); lp (mkBin (off, "-", lhs, parseMul d)))
            | _ => lhs
        in lp (parseMul d) end

      and parseMul d =
        let
          fun lp lhs =
            case peek () of
              (TOp "*", off, _) => (ignore (bump ()); lp (mkBin (off, "*", lhs, parsePow d)))
            | (TOp "/", off, _) => (ignore (bump ()); lp (mkBin (off, "/", lhs, parsePow d)))
            | _ => lhs
        in lp (parsePow d) end

      (* Both ECMA-376 and OpenFormula specify `^` is left-associative and binds
         looser than unary `-`/`+`, so `-2^2 = 4`, `2^-3 = 0.125`, `2^3^2 = 64`. *)
      and parsePow d =
        let
          fun lp lhs =
            case peek () of
              (TOp "^", off, _) => (ignore (bump ()); lp (mkBin (off, "^", lhs, parseUnary d)))
            | _ => lhs
        in lp (parseUnary d) end

      and parseUnary d =
        case peek () of
          (TOp "+", off, _) => (ignore (bump ()); enterDepth (d + 1, off); mkUn (off, "+", parseUnary (d + 1)))
        | (TOp "-", off, _) => (ignore (bump ()); enterDepth (d + 1, off); mkUn (off, "-", parseUnary (d + 1)))
        | (TOp "@", off, _) => (ignore (bump ()); enterDepth (d + 1, off); mkUn (off, "@", parseUnary (d + 1)))
        | _ => parsePostfix d

      and parsePostfix d =
        let
          fun lp (e, k) =
            case peek () of
              (TOp "%", off, _) => (ignore (bump ()); enterDepth (d + k + 1, off); lp (mkPost (off, "%", e), k + 1))
            | (TOp "#", off, _) => (ignore (bump ()); enterDepth (d + k + 1, off); lp (mkPost (off, "#", e), k + 1))
            | _ => e
        in lp (parseUnion d, 0) end

      and parseUnion d =
        let
          fun lp lhs =
            case peek () of
              (TOp "~", off, _) => (ignore (bump ()); lp (mkBin (off, "~", lhs, parseIntersect d)))
            | _ => lhs
        in lp (parseIntersect d) end

      and parseIntersect d =
        let
          fun lp lhs =
            case peek () of
              (TOp "!", off, _) =>
                if dl = OpenFormula then
                  (ignore (bump ()); lp (mkBin (off, " ", lhs, parseRange d)))
                else lhs
            | (t, off, hadSpace) =>
                if hadSpace andalso isRefExpr lhs andalso isRefStarter (t, #1 (peekAt 1)) then
                  lp (mkBin (off, " ", lhs, parseRange d))
                else lhs
        in lp (parseRange d) end

      and parseRange d =
        let
          val lhs = parsePrimary d
        in
          case peek () of
            (TOp ":", off, _) =>
              let
                val () = ignore (bump ())
                val rhs = parsePrimary d
              in
                case (lhs, rhs) of
                  (ERef (SingleCell {sheet = sh1, sheetAbs, endSheet, cell = c1}),
                   ERef (SingleCell {sheet = sh2, cell = c2, ...})) =>
                    let
                      val finalEnd =
                        case endSheet of
                          SOME _ => endSheet
                        | NONE =>
                            (case sh2 of
                               SOME s2 => if SOME s2 = sh1 then NONE else SOME s2
                             | NONE => NONE)
                    in
                      bumpNode off;
                      ERef (CellRange {sheet = sh1, sheetAbs = sheetAbs, endSheet = finalEnd, topLeft = c1, bottomRight = c2})
                    end
                | _ =>
                    (case (rowNumFromExpr lhs, rowNumFromExpr rhs) of
                       (SOME (r1, abs1), SOME (r2, abs2)) =>
                         (bumpNode off;
                          ERef (RowRange {sheet = NONE, row1 = r1, abs1 = abs1, row2 = r2, abs2 = abs2}))
                     | _ => mkBin (off, ":", lhs, rhs))
              end
          | _ => lhs
        end

      and parseAfterBang (sheetOpt : string option, endSheetOpt : string option, d : int) : expr =
        case bump () of
          (TIdent id, off2, _) => parseRefOrName (sheetOpt, endSheetOpt, id, off2, d)
        | (TNum r1, off2, _) =>
            (case #1 (peek ()) of
               TOp ":" =>
                 let
                   val () = ignore (bump ())
                   val r2Tok = bump ()
                   val p1 = rowNumFromExpr (ENum r1)
                   val p2 =
                     case r2Tok of
                       (TNum r2, _, _) => rowNumFromExpr (ENum r2)
                     | (TIdent s2, _, _) => parseRowPart s2
                     | _ => NONE
                 in
                   case (p1, p2) of
                     (SOME (row1, abs1), SOME (row2, abs2)) =>
                       (bumpNode off2;
                        ERef (RowRange {sheet = sheetOpt, row1 = row1, abs1 = abs1, row2 = row2, abs2 = abs2}))
                   | _ => fail (off2, "invalid row range after '!'")
                 end
             | _ => fail (off2, "expected reference after '!'"))
        | (TErr e, off2, _) => (bumpNode off2; EErr e)
        | (_, off2, _) => fail (off2, "expected reference after '!'")

      and parseRefOrName (sheetOpt : string option, endSheetOpt : string option, raw : string, off : int, d : int) : expr =
        case #1 (peek ()) of
          TLParen =>
            let
              val () = ignore (bump ())
              val () = enterDepth (d + 1, off)
              val args = parseArgList (d + 1)
              val up = Ascii.toUpper raw
            in
              bumpNode off;
              if dl = OpenFormula andalso up = "TRUE" andalso List.null args then EBool true
              else if dl = OpenFormula andalso up = "FALSE" andalso List.null args then EBool false
              else ECall (if dl = OpenFormula then up else raw, args)
            end
        | TStruct spec =>
            (ignore (bump ()); bumpNode off; ERef (StructRef {table = SOME raw, spec = spec}))
        | _ =>
            let val up = Ascii.toUpper raw
            in
              if sheetOpt = NONE andalso up = "TRUE" then (bumpNode off; EBool true)
              else if sheetOpt = NONE andalso up = "FALSE" then (bumpNode off; EBool false)
              else
                case parseA1 raw of
                  SOME c => (bumpNode off; ERef (SingleCell {sheet = sheetOpt, sheetAbs = false, endSheet = endSheetOpt, cell = c}))
                | NONE =>
                    (case #1 (peek ()) of
                       TOp ":" =>
                         (case parseColPart raw of
                            SOME (c1, abs1) =>
                              (case #1 (peekAt 1) of
                                 TIdent r2 =>
                                   (case parseColPart r2 of
                                      SOME (c2, abs2) =>
                                        (ignore (bump ()); ignore (bump ()); bumpNode off;
                                         ERef (ColRange {sheet = sheetOpt, col1 = c1, abs1 = abs1, col2 = c2, abs2 = abs2}))
                                    | NONE => (bumpNode off; EName {sheet = sheetOpt, name = raw}))
                               | _ => (bumpNode off; EName {sheet = sheetOpt, name = raw}))
                          | NONE =>
                              (case parseRowPart raw of
                                 SOME (r1, abs1) =>
                                   let
                                     val p2 =
                                       case #1 (peekAt 1) of
                                         TIdent r2 => parseRowPart r2
                                       | TNum r2 => rowNumFromExpr (ENum r2)
                                       | _ => NONE
                                   in
                                     case p2 of
                                       SOME (r2, abs2) =>
                                         (ignore (bump ()); ignore (bump ()); bumpNode off;
                                          ERef (RowRange {sheet = sheetOpt, row1 = r1, abs1 = abs1, row2 = r2, abs2 = abs2}))
                                     | NONE => (bumpNode off; EName {sheet = sheetOpt, name = raw})
                                   end
                               | NONE => (bumpNode off; EName {sheet = sheetOpt, name = raw})))
                     | _ => (bumpNode off; EName {sheet = sheetOpt, name = raw}))
            end

      and parseArgList (d : int) : expr list =
        case #1 (peek ()) of
          TRParen => (ignore (bump ()); [])
        | _ =>
            let
              fun lp acc =
                let
                  val t0 = #1 (peek ())
                  val arg =
                    if isArgSep t0 orelse (case t0 of TRParen => true | _ => false) then EMissingArg
                    else parseExpr d
                in
                  case peek () of
                    (TRParen, _, _) => (ignore (bump ()); List.rev (arg :: acc))
                  | (t, off, _) =>
                      if isArgSep t then (ignore (bump ()); lp (arg :: acc))
                      else fail (off, "expected argument separator or ')' in argument list")
                end
            in lp [] end

      and parsePrimary (d : int) : expr =
        case bump () of
          (TNum r, off, _) => (bumpNode off; ENum r)
        | (TStr s, off, _) => (bumpNode off; EStr s)
        | (TErr e, off, _) => (bumpNode off; EErr e)
        | (TOdfRef ar, off, _) => (bumpNode off; ERef ar)
        | (TStruct spec, off, _) => (bumpNode off; ERef (StructRef {table = NONE, spec = spec}))
        | (TLParen, off, _) =>
            let
              val () = enterDepth (d + 1, off)
              val e = parseExpr (d + 1)
              val () = case bump () of (TRParen, _, _) => () | (_, off2, _) => fail (off2, "missing closing ')'")
            in e end
        | (TLBrace, off, _) =>
            let
              val () = enterDepth (d + 1, off)
              val () = bumpNode off
              fun checkRect rows =
                case rows of
                  [] => fail (off, "empty array constant")
                | r0 :: rest =>
                    let val w = List.length r0
                    in
                      if w = 0 orelse not (List.all (fn r => List.length r = w) rest) then
                        fail (off, "jagged array constant")
                      else EArray rows
                    end
            in
              case dl of
                ExcelA1 =>
                  let
                    fun parseRows rowsAcc =
                      let
                        fun parseCols colsAcc =
                          let val e = parseExpr (d + 1)
                          in
                            case #1 (peek ()) of
                              TOp "," => (ignore (bump ()); parseCols (e :: colsAcc))
                            | _ => List.rev (e :: colsAcc)
                          end
                        val row = parseCols []
                      in
                        case peek () of
                          (TOp ";", _, _) => (ignore (bump ()); parseRows (row :: rowsAcc))
                        | (TRBrace, _, _) => (ignore (bump ()); checkRect (List.rev (row :: rowsAcc)))
                        | (_, off2, _) => fail (off2, "expected ',' ';' or '}' in array constant")
                      end
                  in parseRows [] end
              | OpenFormula =>
                  let
                    fun parseCols colsAcc =
                      let val e = parseExpr (d + 1)
                      in
                        case #1 (peek ()) of
                          TOp ";" => (ignore (bump ()); parseCols (e :: colsAcc))
                        | TOp "," => (ignore (bump ()); parseCols (e :: colsAcc))
                        | _ => List.rev (e :: colsAcc)
                      end
                    fun parseRows rowsAcc =
                      let val row = parseCols []
                      in
                        case peek () of
                          (TPipe, _, _) => (ignore (bump ()); parseRows (row :: rowsAcc))
                        | (TRBrace, _, _) => (ignore (bump ()); checkRect (List.rev (row :: rowsAcc)))
                        | (_, off2, _) => fail (off2, "expected '|' or '}' in OpenFormula array constant")
                      end
                  in parseRows [] end
            end
        | (TQuoted sh, off, _) =>
            (case #1 (peek ()) of
               TOp "!" =>
                 (ignore (bump ()); parseAfterBang (SOME sh, NONE, d))
             | TOp ":" =>
                 (ignore (bump ());
                  case bump () of
                    (TQuoted sh2, _, _) =>
                      (case bump () of
                         (TOp "!", _, _) => parseAfterBang (SOME sh, SOME sh2, d)
                       | (_, off2, _) => fail (off2, "expected '!' after 3D sheet range"))
                  | (TIdent sh2, _, _) =>
                      (case bump () of
                         (TOp "!", _, _) => parseAfterBang (SOME sh, SOME sh2, d)
                       | (_, off2, _) => fail (off2, "expected '!' after 3D sheet range"))
                  | (_, off2, _) => fail (off2, "expected end sheet name after ':'"))
             | _ => fail (off, "expected '!' after quoted sheet name '" ^ sh ^ "'"))
        | (TIdent id, off, _) =>
            (case #1 (peek ()) of
               TOp "!" =>
                 (ignore (bump ()); parseAfterBang (SOME id, NONE, d))
             | TOp ":" =>
                 (case (#1 (peekAt 1), #1 (peekAt 2)) of
                    (TIdent sh2, TOp "!") =>
                      (ignore (bump ()); ignore (bump ()); ignore (bump ());
                       parseAfterBang (SOME id, SOME sh2, d))
                  | (TQuoted sh2, TOp "!") =>
                      (ignore (bump ()); ignore (bump ()); ignore (bump ());
                       parseAfterBang (SOME id, SOME sh2, d))
                  | _ => parseRefOrName (NONE, NONE, id, off, d))
             | _ => parseRefOrName (NONE, NONE, id, off, d))
        | (_, off, _) => fail (off, "unexpected token in formula")

      val e = parseExpr 0
      val () = case peek () of (TEof, _, _) => () | (_, off, _) => fail (off, "unexpected trailing token in formula")
    in e end

  (* ---- Serialization, shifting & reference extraction ---- *)

  fun quoteSheetName (s : string) : string =
    let
      val n = String.size s
      val up = Ascii.toUpper s
      val simple =
        n > 0
        andalso not (Char.isDigit (String.sub (s, 0)))
        andalso not (CharVector.exists (fn c => not (Char.isAlphaNum c orelse c = #"_")) s)
        andalso not (isSome (parseA1 s))
        andalso up <> "TRUE"
        andalso up <> "FALSE"
    in
      if simple then s
      else "'" ^ String.translate (fn #"'" => "''" | c => String.str c) s ^ "'"
    end

  fun fmtSheetPrefixExcel (shOpt, endOpt) =
    case (shOpt, endOpt) of
      (NONE, _) => ""
    | (SOME s, NONE) => quoteSheetName s ^ "!"
    | (SOME s1, SOME s2) => quoteSheetName s1 ^ ":" ^ quoteSheetName s2 ^ "!"

  fun fmtCellOdf (shOpt : string option, sheetAbs : bool, c : cell_ref) : string =
    let
      val sh =
        case shOpt of
          NONE => "."
        | SOME nm => (if sheetAbs then "$" else "") ^ quoteSheetName nm ^ "."
    in
      sh ^ formatA1 c
    end

  fun fmtArea (dl : dialect) (ar : area_ref) : string =
    case dl of
      ExcelA1 =>
        (case ar of
           SingleCell {sheet, endSheet, cell, ...} => fmtSheetPrefixExcel (sheet, endSheet) ^ formatA1 cell
         | CellRange {sheet, endSheet, topLeft, bottomRight, ...} => fmtSheetPrefixExcel (sheet, endSheet) ^ formatA1 topLeft ^ ":" ^ formatA1 bottomRight
         | ColRange {sheet, col1, abs1, col2, abs2} =>
             fmtSheetPrefixExcel (sheet, NONE) ^ (if abs1 then "$" else "") ^ colToLetters col1 ^ ":" ^ (if abs2 then "$" else "") ^ colToLetters col2
         | RowRange {sheet, row1, abs1, row2, abs2} =>
             fmtSheetPrefixExcel (sheet, NONE) ^ (if abs1 then "$" else "") ^ Int.toString (row1 + 1) ^ ":" ^ (if abs2 then "$" else "") ^ Int.toString (row2 + 1)
         | StructRef {table, spec} => Option.getOpt (table, "") ^ spec)
    | OpenFormula =>
        (case ar of
           SingleCell {sheet, sheetAbs, cell, ...} => "[" ^ fmtCellOdf (sheet, sheetAbs, cell) ^ "]"
         | CellRange {sheet, sheetAbs, endSheet, topLeft, bottomRight} =>
             let val sh2 = case endSheet of SOME s => SOME s | NONE => NONE
             in "[" ^ fmtCellOdf (sheet, sheetAbs, topLeft) ^ ":" ^ fmtCellOdf (sh2, false, bottomRight) ^ "]" end
         | ColRange {sheet, col1, abs1, col2, abs2} =>
             let val sh = case sheet of NONE => "." | SOME nm => quoteSheetName nm ^ "."
             in "[" ^ sh ^ (if abs1 then "$" else "") ^ colToLetters col1 ^ ":." ^ (if abs2 then "$" else "") ^ colToLetters col2 ^ "]" end
         | RowRange {sheet, row1, abs1, row2, abs2} =>
             let val sh = case sheet of NONE => "." | SOME nm => quoteSheetName nm ^ "."
             in "[" ^ sh ^ (if abs1 then "$" else "") ^ Int.toString (row1 + 1) ^ ":." ^ (if abs2 then "$" else "") ^ Int.toString (row2 + 1) ^ "]" end
         | StructRef {table, spec} => Option.getOpt (table, "") ^ spec)

  fun fmtNum r =
    let val r0 = if Real.isFinite r andalso Real.== (r, 0.0) then 0.0 else r
    in String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 15)) r0) end

  fun toStringBody (dl : dialect) (e : expr) : string =
    let
      val argSep = case dl of ExcelA1 => "," | OpenFormula => ";"
      fun go (ENum r) = fmtNum r
        | go (EStr s) = "\"" ^ String.translate (fn #"\"" => "\"\"" | c => String.str c) s ^ "\""
        | go (EBool true) = (case dl of ExcelA1 => "TRUE" | OpenFormula => "TRUE()")
        | go (EBool false) = (case dl of ExcelA1 => "FALSE" | OpenFormula => "FALSE()")
        | go (EErr err) = errorToString err
        | go (ERef ar) = fmtArea dl ar
        | go (EName {sheet, name}) =
            (case dl of
               ExcelA1 => fmtSheetPrefixExcel (sheet, NONE) ^ name
             | OpenFormula => (case sheet of NONE => name | SOME s => quoteSheetName s ^ "." ^ name))
        | go (EArray rows) =
            let
              val rSep = case dl of ExcelA1 => ";" | OpenFormula => "|"
              val cSep = case dl of ExcelA1 => "," | OpenFormula => ";"
            in "{" ^ String.concatWith rSep (List.map (fn r => String.concatWith cSep (List.map go r)) rows) ^ "}" end
        | go (EUnary (opS, a)) = opS ^ wrapChild a
        | go (EBinary (opS, a, b)) =
            let
              val emittedOp =
                if opS = " " andalso dl = OpenFormula then "!"
                else opS
            in wrapChild a ^ emittedOp ^ wrapChild b end
        | go (EPostfix (opS, a)) = wrapPostfixChild a ^ opS
        | go (ECall (fnName, args)) = fnName ^ "(" ^ String.concatWith argSep (List.map go args) ^ ")"
        | go EMissingArg = ""
      and wrapChild (x as EBinary _) = "(" ^ go x ^ ")"
        | wrapChild x = go x
      and wrapPostfixChild (x as EBinary _) = "(" ^ go x ^ ")"
        | wrapPostfixChild (x as EUnary _) = "(" ^ go x ^ ")"
        | wrapPostfixChild x = go x
    in go e end

  fun toString (dl : dialect) (e : expr) : string =
    case dl of
      ExcelA1 => toStringBody ExcelA1 e
    | OpenFormula => "of:=" ^ toStringBody OpenFormula e

  fun shiftCoord (v : int, delta : int, maxVal : int) : int =
    let
      val s = IntInf.+ (IntInf.fromInt v, IntInf.fromInt delta)
      val lo = IntInf.fromInt 0
      val hi = IntInf.fromInt maxVal
    in
      if IntInf.< (s, lo) then 0
      else if IntInf.> (s, hi) then maxVal
      else IntInf.toInt s
    end

  fun shiftCell ({dRow, dCol} : {dRow : int, dCol : int}) ({col, row, colAbs, rowAbs} : cell_ref) : cell_ref = {
    col = if colAbs then col else shiftCoord (col, dCol, maxExcelCol - 1),
    row = if rowAbs then row else shiftCoord (row, dRow, maxExcelRow - 1),
    colAbs = colAbs,
    rowAbs = rowAbs
  }

  fun shift d (e : expr) : expr =
    case e of
      ERef (SingleCell {sheet, sheetAbs, endSheet, cell}) =>
        ERef (SingleCell {sheet = sheet, sheetAbs = sheetAbs, endSheet = endSheet, cell = shiftCell d cell})
    | ERef (CellRange {sheet, sheetAbs, endSheet, topLeft, bottomRight}) =>
        ERef (CellRange {sheet = sheet, sheetAbs = sheetAbs, endSheet = endSheet, topLeft = shiftCell d topLeft, bottomRight = shiftCell d bottomRight})
    | ERef (ColRange {sheet, col1, abs1, col2, abs2}) =>
        ERef (ColRange {sheet = sheet,
                        col1 = if abs1 then col1 else shiftCoord (col1, #dCol d, maxExcelCol - 1),
                        abs1 = abs1,
                        col2 = if abs2 then col2 else shiftCoord (col2, #dCol d, maxExcelCol - 1),
                        abs2 = abs2})
    | ERef (RowRange {sheet, row1, abs1, row2, abs2}) =>
        ERef (RowRange {sheet = sheet,
                        row1 = if abs1 then row1 else shiftCoord (row1, #dRow d, maxExcelRow - 1),
                        abs1 = abs1,
                        row2 = if abs2 then row2 else shiftCoord (row2, #dRow d, maxExcelRow - 1),
                        abs2 = abs2})
    | EUnary (opS, a) => EUnary (opS, shift d a)
    | EBinary (opS, a, b) => EBinary (opS, shift d a, shift d b)
    | EPostfix (opS, a) => EPostfix (opS, shift d a)
    | ECall (f, args) => ECall (f, List.map (shift d) args)
    | EArray rows => EArray (List.map (List.map (shift d)) rows)
    | other => other

  fun referencedAreas (e : expr) : area_ref list =
    let
      val acc = ref ([] : area_ref list)
      fun walk x =
        case x of
          ERef ar => acc := ar :: !acc
        | EUnary (_, a) => walk a
        | EBinary (_, a, b) => (walk a; walk b)
        | EPostfix (_, a) => walk a
        | ECall (_, args) => List.app walk args
        | EArray rows => List.app (List.app walk) rows
        | _ => ()
      val () = walk e
    in List.rev (!acc) end

  (* ---- Date Serial Conversion over lib/calendar ---- *)

  val epoch1899Dec30 = CivilDate.fromYmd {year = 1899, month = 12, day = 30}
  val epoch1899Dec31 = CivilDate.fromYmd {year = 1899, month = 12, day = 31}
  val epoch1900Mar01 = CivilDate.fromYmd {year = 1900, month = 3, day = 1}
  val epoch1904Jan01 = CivilDate.fromYmd {year = 1904, month = 1, day = 1}

  fun dateToSerial (ep : date_epoch) (d : CivilDate.t) : real =
    case ep of
      EpochExcel1900 =>
        if CivilDate.compare (d, epoch1900Mar01) = LESS then
          Real.fromInt (CivilDate.diffDays (epoch1899Dec31, d))
        else
          Real.fromInt (CivilDate.diffDays (epoch1899Dec30, d))
    | EpochExcel1904 => Real.fromInt (CivilDate.diffDays (epoch1904Jan01, d))
    | EpochNullDate nullD => Real.fromInt (CivilDate.toRataDie d - CivilDate.toRataDie nullD)

  fun serialToDate (ep : date_epoch) (serial : real) : CivilDate.t =
    let val days = Real.floor serial
    in
      case ep of
        EpochExcel1900 =>
          if days < 60 then CivilDate.addDays (epoch1899Dec31, days)
          else if days = 60 then CivilDate.fromYmd {year = 1900, month = 2, day = 28}
          else CivilDate.addDays (epoch1899Dec30, days)
      | EpochExcel1904 => CivilDate.addDays (epoch1904Jan01, days)
      | EpochNullDate nullD => CivilDate.fromRataDie (CivilDate.toRataDie nullD + days)
    end

  fun isLotusBugSerial (ep : date_epoch, serial : real) : bool =
    ep = EpochExcel1900 andalso Real.isFinite serial
    andalso Real.>= (serial, 60.0) andalso Real.< (serial, 61.0)

  fun safeTrunc (r : real) : int option =
    if not (Real.isFinite r) then NONE
    else (SOME (Real.trunc r) handle Overflow => NONE)

  fun safeFloor (r : real) : int option =
    if not (Real.isFinite r) then NONE
    else (SOME (Real.floor r) handle Overflow => NONE)

  (* ---- Linear-time O(n + m) Excel Wildcard Matcher: star, question, tilde ---- *)

  datatype wtok = WAny | WChar of char

  fun hasWildcardSyntax (pat : string) : bool =
    CharVector.exists (fn c => c = #"*" orelse c = #"?" orelse c = #"~") pat

  fun compileWildcardSegments (pat : string) : wtok vector list =
    let
      val n = String.size pat
      fun lp (i, curRev, segsRev) =
        if i >= n then List.rev (Vector.fromList (List.rev curRev) :: segsRev)
        else
          let val c = String.sub (pat, i)
          in
            if c = #"~" then
              if i + 1 < n then lp (i + 2, WChar (Char.toLower (String.sub (pat, i + 1))) :: curRev, segsRev)
              else lp (i + 1, WChar #"~" :: curRev, segsRev)
            else if c = #"*" then
              lp (i + 1, [], Vector.fromList (List.rev curRev) :: segsRev)
            else if c = #"?" then
              lp (i + 1, WAny :: curRev, segsRev)
            else
              lp (i + 1, WChar (Char.toLower c) :: curRev, segsRev)
          end
    in lp (0, [], []) end

  fun segMatchesAt (seg : wtok vector, s : string, pos : int) : bool =
    let
      val m = Vector.length seg
      fun lp j =
        if j >= m then true
        else
          case Vector.sub (seg, j) of
            WAny => lp (j + 1)
          | WChar pc =>
              if Char.toLower (String.sub (s, pos + j)) = pc then lp (j + 1)
              else false
    in lp 0 end

  fun segHasWildAny (seg : wtok vector) : bool =
    Vector.exists (fn WAny => true | WChar _ => false) seg

  (* KMP search for WAny-free segments: strictly O(n + m). *)
  fun findSegKmp (seg : wtok vector, s : string, startPos : int, endLimit : int) : int option =
    let
      val m = Vector.length seg
    in
      if m = 0 then SOME startPos
      else if startPos + m > endLimit then NONE
      else
        let
          val pChars = CharVector.tabulate (m, fn i => case Vector.sub (seg, i) of WChar c => c | WAny => #"\000")
          val lps = Array.array (m, 0)
          fun buildLps (i, len) =
            if i >= m then ()
            else if String.sub (pChars, i) = String.sub (pChars, len) then
              (Array.update (lps, i, len + 1); buildLps (i + 1, len + 1))
            else if len > 0 then buildLps (i, Array.sub (lps, len - 1))
            else (Array.update (lps, i, 0); buildLps (i + 1, 0))
          val () = buildLps (1, 0)
          fun search (si, pi) =
            if pi >= m then SOME (si - m)
            else if si >= endLimit then NONE
            else if Char.toLower (String.sub (s, si)) = String.sub (pChars, pi) then
              search (si + 1, pi + 1)
            else if pi > 0 then
              search (si, Array.sub (lps, pi - 1))
            else search (si + 1, 0)
        in search (startPos, 0) end
    end

  fun findSeg (seg : wtok vector, s : string, startPos : int, endLimit : int) : int option =
    let val m = Vector.length seg
    in
      if m = 0 then SOME startPos
      else if startPos + m > endLimit then NONE
      else if not (segHasWildAny seg) then findSegKmp (seg, s, startPos, endLimit)
      else
        let
          val lastStart = endLimit - m
          fun lp p =
            if p > lastStart then NONE
            else if segMatchesAt (seg, s, p) then SOME p
            else lp (p + 1)
        in lp startPos end
    end

  fun wildcardMatch (pat : string, s : string) : bool =
    if not (hasWildcardSyntax pat) then
      Ascii.toLower pat = Ascii.toLower s
    else
      let
        val sn = String.size s
      in
        case compileWildcardSegments pat of
          [] => sn = 0
        | [only] => Vector.length only = sn andalso segMatchesAt (only, s, 0)
        | firstSeg :: restSegs =>
            let
              val revRest = List.rev restSegs
              val lastSeg = hd revRest
              val midSegs = List.filter (fn v => Vector.length v > 0) (List.rev (tl revRest))
              val firstLen = Vector.length firstSeg
              val lastLen = Vector.length lastSeg
            in
              if firstLen + lastLen > sn then false
              else if not (segMatchesAt (firstSeg, s, 0)) then false
              else if not (segMatchesAt (lastSeg, s, sn - lastLen)) then false
              else
                let
                  val endLimit = sn - lastLen
                  fun matchMids ([], _) = true
                    | matchMids (seg :: ms, pos) =
                        (case findSeg (seg, s, pos, endLimit) of
                           SOME idx => matchMids (ms, idx + Vector.length seg)
                         | NONE => false)
                in matchMids (midSegs, firstLen) end
            end
      end

  (* ---- Pure-SML Evaluator ---- *)

  datatype 'a res = Ok of 'a | Err of formula_error

  fun numResult (r : real) : value =
    if Real.isFinite r then VNum (if Real.== (r, 0.0) then 0.0 else r)
    else VErr ErrNum

  fun strResult (s : string) : value =
    if String.size s > maxStringLen then VErr ErrValue else VStr s

  fun coerceNum (v : value) : real res =
    case v of
      VNum r => if Real.isFinite r then Ok r else Err ErrNum
    | VEmpty => Ok 0.0
    | VBool true => Ok 1.0
    | VBool false => Ok 0.0
    | VStr s =>
        (case parseExcelNumber s of
           SOME r => Ok r
         | NONE => Err ErrValue)
    | VErr e => Err e
    | VArray ((x :: _) :: _) => coerceNum x
    | VArray _ => Err ErrValue

  fun coerceStr (v : value) : string res =
    case v of
      VStr s => Ok s
    | VEmpty => Ok ""
    | VNum r => if Real.isFinite r then Ok (fmtNum r) else Err ErrNum
    | VBool true => Ok "TRUE"
    | VBool false => Ok "FALSE"
    | VErr e => Err e
    | VArray ((x :: _) :: _) => coerceStr x
    | VArray _ => Err ErrValue

  fun coerceBool (v : value) : bool res =
    case v of
      VBool b => Ok b
    | VEmpty => Ok false
    | VNum r => if Real.isFinite r then Ok (not (Real.== (r, 0.0))) else Err ErrNum
    | VStr s =>
        let val u = Ascii.toUpper (Ascii.trim s)
        in if u = "TRUE" then Ok true else if u = "FALSE" then Ok false else Err ErrValue end
    | VErr e => Err e
    | VArray ((x :: _) :: _) => coerceBool x
    | VArray _ => Err ErrValue

  fun flattenValues (vs : value list) : value list =
    List.concat (List.map (fn VArray rows => List.concat rows | v => [v]) vs)

  fun safeRealCompare (x : real, y : real) : order res =
    if Real.isFinite x andalso Real.isFinite y then Ok (Real.compare (x, y))
    else Err ErrNum

  fun compareVals (a : value, b : value) : order res =
    case (a, b) of
      (VErr e, _) => Err e
    | (_, VErr e) => Err e
    | (VEmpty, VEmpty) => Ok EQUAL
    | (VEmpty, VNum r) => safeRealCompare (0.0, r)
    | (VNum r, VEmpty) => safeRealCompare (r, 0.0)
    | (VEmpty, VStr s) => Ok (String.compare ("", s))
    | (VStr s, VEmpty) => Ok (String.compare (s, ""))
    | (VEmpty, VBool f) => Ok (if f then LESS else EQUAL)
    | (VBool f, VEmpty) => Ok (if f then GREATER else EQUAL)
    | (VNum x, VNum y) => safeRealCompare (x, y)
    | (VStr x, VStr y) => Ok (String.compare (Ascii.toLower x, Ascii.toLower y))
    | (VBool x, VBool y) => Ok (if x = y then EQUAL else if x then GREATER else LESS)
    | (VNum _, VStr _) => Ok LESS
    | (VStr _, VNum _) => Ok GREATER
    | (VBool _, _) => Ok GREATER
    | (_, VBool _) => Ok LESS
    | (VArray ((x :: _) :: _), y) => compareVals (x, y)
    | (x, VArray ((y :: _) :: _)) => compareVals (x, y)
    | _ => Err ErrValue

  fun sameTypeCompare (a : value, b : value) : order option =
    case (a, b) of
      (VNum x, VNum y) => if Real.isFinite x andalso Real.isFinite y then SOME (Real.compare (x, y)) else NONE
    | (VStr x, VStr y) => SOME (String.compare (Ascii.toLower x, Ascii.toLower y))
    | (VBool x, VBool y) => SOME (if x = y then EQUAL else if x then GREATER else LESS)
    | _ => NONE

  fun exactLookupMatch (lookupVal : value, candidate : value) : bool =
    case (lookupVal, candidate) of
      (VStr pat, VStr s) => wildcardMatch (pat, s)
    | _ => (case sameTypeCompare (lookupVal, candidate) of SOME EQUAL => true | _ => false)

  fun roundAwayFromZero (scaled : real) : real =
    if scaled >= 0.0 then
      let val f = Real.realFloor scaled
      in if scaled - f >= 0.5 then f + 1.0 else f end
    else
      let val p = ~scaled
          val f = Real.realFloor p
      in ~(if p - f >= 0.5 then f + 1.0 else f) end

  datatype round_mode = RoundNearest | RoundUp | RoundDown

  fun excelRoundMode (mode : round_mode, x : real, digits : int) : value =
    if not (Real.isFinite x) then VErr ErrNum
    else if Real.== (x, 0.0) then VNum 0.0
    else
      let
        fun applyMode s =
          case mode of
            RoundNearest => roundAwayFromZero s
          | RoundUp => if s >= 0.0 then Real.realCeil s else ~(Real.realCeil (~s))
          | RoundDown => Real.realTrunc s
      in
        if digits = 0 then numResult (applyMode x)
        else if digits > 0 then
          (* Any binary64 with |x| >= 2^52 is already an exact integer. *)
          if Real.abs x >= 4.503599627370496e15 orelse digits > 325 then VNum x
          else if digits <= 308 then
            let
              val factor = Math.pow (10.0, Real.fromInt digits)
              val scaled = x * factor
            in
              if Real.isFinite scaled then numResult (applyMode scaled / factor)
              else VNum x
            end
          else
            let
              val f1 = 1.0e200
              val f2 = Math.pow (10.0, Real.fromInt (digits - 200))
              val scaled = (x * f1) * f2
            in
              if Real.isFinite scaled then numResult ((applyMode scaled / f2) / f1)
              else VNum x
            end
        else
          let val negD = ~digits
          in
            if negD > 308 then
              (case mode of
                 RoundUp => VErr ErrNum
               | _ => VNum 0.0)
            else
              let
                val inv = Math.pow (10.0, Real.fromInt negD)
                val scaled = x / inv
              in
                numResult (applyMode scaled * inv)
              end
          end
      end

  fun evalPower (x : real, y : real) : value =
    if not (Real.isFinite x) orelse not (Real.isFinite y) then VErr ErrNum
    else if Real.== (x, 0.0) then
      if y < 0.0 then VErr ErrDiv0
      else if Real.== (y, 0.0) then VErr ErrNum
      else VNum 0.0
    else if x < 0.0 andalso not (Real.== (y, Real.realFloor y)) then VErr ErrNum
    else numResult (Math.pow (x, y))

  fun varianceAndSd (ns : real list, isSample : bool, wantSd : bool) : value =
    case ns of
      [] => VErr ErrDiv0
    | [_] => if isSample then VErr ErrDiv0 else VNum 0.0
    | x0 :: _ =>
        let
          val maxAbs = List.foldl (fn (x, m) => Real.max (m, Real.abs x)) (Real.abs x0) ns
        in
          if not (Real.isFinite maxAbs) then VErr ErrNum
          else if Real.== (maxAbs, 0.0) then VNum 0.0
          else
            let
              val inv = 1.0 / maxAbs
              fun step (x, (k, mean, m2)) =
                let
                  val xs = x * inv
                  val k' = k + 1
                  val delta = xs - mean
                  val mean' = mean + delta / Real.fromInt k'
                  val delta2 = xs - mean'
                in (k', mean', m2 + delta * delta2) end
              val (cnt, _, m2) = List.foldl step (0, 0.0, 0.0) ns
              val denom = Real.fromInt (if isSample then cnt - 1 else cnt)
              val scaledVar = Real.max (0.0, m2 / denom)
            in
              if wantSd then numResult (Math.sqrt scaledVar * maxAbs)
              else numResult ((scaledVar * maxAbs) * maxAbs)
            end
        end

  fun matchCriteria (crit : value, cell : value) : bool =
    case crit of
      VStr cs =>
        let
          fun parseTarget (s : string) : value =
            if String.size s = 0 then VEmpty
            else
              let val u = Ascii.toUpper (Ascii.trim s)
              in
                if u = "TRUE" then VBool true
                else if u = "FALSE" then VBool false
                else
                  case parseExcelNumber s of
                    SOME r => VNum r
                  | NONE =>
                      (case parseError s of
                         SOME e => VErr e
                       | NONE => VStr s)
              end

          fun matchEq (rawRest : string) : bool =
            if String.size rawRest = 0 then
              (case cell of VEmpty => true | VStr "" => true | _ => false)
            else
              case cell of
                VStr s => wildcardMatch (rawRest, s)
              | VNum r =>
                  (case parseExcelNumber rawRest of
                     SOME x => Real.isFinite r andalso Real.== (r, x)
                   | NONE => false)
              | VBool b =>
                  let val u = Ascii.toUpper (Ascii.trim rawRest)
                  in (b andalso u = "TRUE") orelse (not b andalso u = "FALSE") end
              | VErr e => (parseError rawRest = SOME e)
              | VEmpty => false
              | VArray _ => false

          fun matchOrd (opK : string, rawRest : string) : bool =
            let val target = parseTarget rawRest
            in
              case (cell, target) of
                (VNum lhs, VNum rhs) =>
                  Real.isFinite lhs andalso Real.isFinite rhs andalso
                  (case opK of
                     "<=" => lhs <= rhs | ">=" => lhs >= rhs
                   | "<" => lhs < rhs | ">" => lhs > rhs | _ => false)
              | (VStr lhs, VStr rhs) =>
                  let val ord = String.compare (Ascii.toLower lhs, Ascii.toLower rhs)
                  in
                    case opK of
                      "<=" => ord <> GREATER | ">=" => ord <> LESS
                    | "<" => ord = LESS | ">" => ord = GREATER | _ => false
                  end
              | (VBool lhs, VBool rhs) =>
                  let val ord = if lhs = rhs then EQUAL else if lhs then GREATER else LESS
                  in
                    case opK of
                      "<=" => ord <> GREATER | ">=" => ord <> LESS
                    | "<" => ord = LESS | ">" => ord = GREATER | _ => false
                  end
              | _ => false
            end
        in
          if String.isPrefix "<=" cs then matchOrd ("<=", String.extract (cs, 2, NONE))
          else if String.isPrefix ">=" cs then matchOrd (">=", String.extract (cs, 2, NONE))
          else if String.isPrefix "<>" cs then not (matchEq (String.extract (cs, 2, NONE)))
          else if String.isPrefix "<" cs then matchOrd ("<", String.extract (cs, 1, NONE))
          else if String.isPrefix ">" cs then matchOrd (">", String.extract (cs, 1, NONE))
          else if String.isPrefix "=" cs then matchEq (String.extract (cs, 1, NONE))
          else matchEq cs
        end
    | VErr ce => (case cell of VErr e => e = ce | _ => false)
    | VEmpty => (case cell of VEmpty => true | VNum r => Real.== (r, 0.0) | _ => false)
    | _ => (case sameTypeCompare (cell, crit) of SOME EQUAL => true | _ => false)

  fun stripFnPrefix (name : string) : string =
    let val u = Ascii.toUpper name
    in
      if String.isPrefix "_XLFN._XLWS." u then String.extract (u, 12, NONE)
      else if String.isPrefix "_XLFN." u then String.extract (u, 6, NONE)
      else if String.isPrefix "_XLWS." u then String.extract (u, 6, NONE)
      else if String.isPrefix "ORG.OPENOFFICE." u then String.extract (u, 15, NONE)
      else if String.isPrefix "COM.MICROSOFT." u then String.extract (u, 14, NONE)
      else u
    end

  fun formatViaNumFmt (ep : date_epoch, v : value, fmt : string) : value =
    let
      val compiled = FormulaNumFmt.compile fmt
      val isDt = FormulaNumFmt.isDateFormat fmt
      val dateSys =
        case ep of
          EpochExcel1904 => FormulaNumFmt.Date1904
        | _ => FormulaNumFmt.Date1900
      fun fmtNumVal r =
        if not (Real.isFinite r) then VErr ErrNum
        else
          let
            val serialForFmt =
              case (ep, isDt) of
                (EpochNullDate _, true) =>
                  let
                    val d = serialToDate ep r
                    val frac = r - Real.realFloor r
                  in dateToSerial EpochExcel1900 d + frac end
              | _ => r
          in
            strResult (FormulaNumFmt.formatReal {dateSystem = dateSys} compiled serialForFmt)
          end
    in
      case v of
        VErr e => VErr e
      | VNum r => fmtNumVal r
      | VEmpty => fmtNumVal 0.0
      | VBool true => fmtNumVal 1.0
      | VBool false => fmtNumVal 0.0
      | VStr s =>
          (case parseExcelNumber s of
             SOME r => fmtNumVal r
           | NONE => strResult (FormulaNumFmt.formatText compiled s))
      | VArray ((x :: _) :: _) => formatViaNumFmt (ep, x, fmt)
      | VArray _ => VErr ErrValue
    end

  fun evalFactorial (r : real) : value =
    if not (Real.isFinite r) orelse r < 0.0 then VErr ErrNum
    else if r > 170.0 then VErr ErrNum
    else
      let
        val n = Real.trunc r
        fun lp (i, acc) = if i > n then acc else lp (i + 1, acc * Real.fromInt i)
      in numResult (lp (2, 1.0)) end

  fun evalCombin (nR : real, kR : real) : value =
    if not (Real.isFinite nR) orelse not (Real.isFinite kR) then VErr ErrNum
    else
      let
        val n = Real.realTrunc nR
        val k = Real.realTrunc kR
      in
        if n < 0.0 orelse k < 0.0 orelse k > n then VErr ErrNum
        else
          let val k' = Real.min (k, n - k)
          in
            if Real.== (k', 0.0) then VNum 1.0
            else if Real.== (k', 1.0) then numResult n
            (* For k' >= 515, C(n, k') >= C(2*k', k') >= C(1030, 515) > DBL_MAX. *)
            else if k' >= 515.0 then VErr ErrNum
            else
              let
                val ki = Real.trunc k'
              in
                if n <= 1.0e9 then
                  let
                    val ni = IntInf.fromInt (Real.trunc n)
                    val kInf = IntInf.fromInt ki
                    fun lp (i, acc) =
                      if i > ki then acc
                      else
                        let
                          val iInf = IntInf.fromInt i
                          val num = IntInf.* (acc, IntInf.+ (IntInf.- (ni, kInf), iInf))
                        in lp (i + 1, IntInf.quot (num, iInf)) end
                    val exact = lp (1, IntInf.fromInt 1)
                    val rVal = Option.getOpt (Real.fromString (IntInf.toString exact), Real.posInf)
                  in numResult rVal end
                else
                  let
                    fun lp (i, acc) =
                      if i > ki then numResult acc
                      else if not (Real.isFinite acc) then VErr ErrNum
                      else lp (i + 1, acc * ((n - Real.fromInt ki + Real.fromInt i) / Real.fromInt i))
                  in lp (1, 1.0) end
              end
          end
      end

  fun findSubstr (needle : string, hay : string, start0 : int, caseInsensitive : bool) : int option =
    let
      val nl = String.size needle
      val hl = String.size hay
    in
      if start0 < 0 orelse start0 > hl then NONE
      else if nl = 0 then SOME start0
      else if start0 + nl > hl then NONE
      else
        let
          val nMatch = if caseInsensitive then Ascii.toLower needle else needle
          val hMatch = if caseInsensitive then Ascii.toLower hay else hay
          fun matchesAt p =
            let fun lp j = if j >= nl then true else if String.sub (hMatch, p + j) = String.sub (nMatch, j) then lp (j + 1) else false
            in lp 0 end
          val limit = hl - nl
          fun scan p =
            if p > limit then NONE
            else if matchesAt p then SOME p
            else scan (p + 1)
        in scan start0 end
    end

  fun searchWildcardPos (pat : string, hay : string, start0 : int) : int option =
    let val hl = String.size hay
    in
      if start0 < 0 orelse start0 > hl then NONE
      else if not (hasWildcardSyntax pat) then findSubstr (pat, hay, start0, true)
      else
        case compileWildcardSegments pat of
          [] => SOME start0
        | firstSeg :: rest =>
            let
              val fl = Vector.length firstSeg
              val nonEmptyRest = List.filter (fn v => Vector.length v > 0) rest
              fun matchRest ([], _) = true
                | matchRest (seg :: ms, cur) =
                    (case findSeg (seg, hay, cur, hl) of
                       SOME idx => matchRest (ms, idx + Vector.length seg)
                     | NONE => false)
            in
              case findSeg (firstSeg, hay, start0, hl) of
                NONE => NONE
              | SOME p =>
                  if matchRest (nonEmptyRest, p + fl) then SOME p
                  else NONE
            end
    end

  fun substituteText (src : string, oldS : string, newS : string, instanceOpt : int option) : value =
    let
      val ol = String.size oldS
      val sl = String.size src
    in
      if ol = 0 then strResult src
      else
        let
          val buf = CharBuf.new (Int.min (sl, 1024))
          fun pushChecked s =
            if CharBuf.length buf + String.size s > maxStringLen then false
            else (CharBuf.pushString (buf, s); true)
          fun lp (pos, occ) =
            if pos >= sl then Ok (CharBuf.toString buf)
            else
              case findSubstr (oldS, src, pos, false) of
                NONE =>
                  if pushChecked (String.extract (src, pos, NONE)) then Ok (CharBuf.toString buf)
                  else Err ErrValue
              | SOME idx =>
                  if not (pushChecked (String.substring (src, pos, idx - pos))) then Err ErrValue
                  else
                    let val occ' = occ + 1
                        val doReplace = case instanceOpt of NONE => true | SOME k => occ' = k
                    in
                      if doReplace then
                        if not (pushChecked newS) then Err ErrValue
                        else
                          (case instanceOpt of
                             SOME _ =>
                               if pushChecked (String.extract (src, idx + ol, NONE)) then Ok (CharBuf.toString buf)
                               else Err ErrValue
                           | NONE => lp (idx + ol, occ'))
                      else
                        if not (pushChecked oldS) then Err ErrValue
                        else lp (idx + ol, occ')
                    end
        in
          case lp (0, 0) of
            Ok s => VStr s
          | Err e => VErr e
        end
    end

  (* ---- Rectangle Representation for Range Intersection ---- *)

  type rect = {sheet : string, r0 : int, r1 : int, c0 : int, c1 : int}

  fun areaToRect (curSheet : string, ar : area_ref) : rect option =
    case ar of
      SingleCell {sheet, endSheet = NONE, cell, ...} =>
        SOME {sheet = Option.getOpt (sheet, curSheet),
              r0 = #row cell, r1 = #row cell, c0 = #col cell, c1 = #col cell}
    | CellRange {sheet, endSheet = NONE, topLeft, bottomRight, ...} =>
        SOME {sheet = Option.getOpt (sheet, curSheet),
              r0 = Int.min (#row topLeft, #row bottomRight),
              r1 = Int.max (#row topLeft, #row bottomRight),
              c0 = Int.min (#col topLeft, #col bottomRight),
              c1 = Int.max (#col topLeft, #col bottomRight)}
    | ColRange {sheet, col1, col2, ...} =>
        SOME {sheet = Option.getOpt (sheet, curSheet),
              r0 = 0, r1 = maxExcelRow - 1,
              c0 = Int.min (col1, col2), c1 = Int.max (col1, col2)}
    | RowRange {sheet, row1, row2, ...} =>
        SOME {sheet = Option.getOpt (sheet, curSheet),
              r0 = Int.min (row1, row2), r1 = Int.max (row1, row2),
              c0 = 0, c1 = maxExcelCol - 1}
    | _ => NONE

  fun intersectRects (a : rect, b : rect) : rect option =
    if Ascii.toLower (#sheet a) <> Ascii.toLower (#sheet b) then NONE
    else
      let
        val r0 = Int.max (#r0 a, #r0 b)
        val r1 = Int.min (#r1 a, #r1 b)
        val c0 = Int.max (#c0 a, #c0 b)
        val c1 = Int.min (#c1 a, #c1 b)
      in
        if r0 <= r1 andalso c0 <= c1 then SOME {sheet = #sheet a, r0 = r0, r1 = r1, c0 = c0, c1 = c1}
        else NONE
      end

  fun eval (env : eval_env) (root : expr) : value =
    let
      val nameMemo = ref (StringMap.empty : value StringMap.map)
      val cellMemo = ref (StringMap.empty : value StringMap.map)
      val cellMemoCount = ref 0
      val steps = ref 0
      val cycleFlag = ref false

      fun resolveCellMemo (sh : string, r : int, c : int) : value =
        let val k = sh ^ "\000" ^ Int.toString r ^ "\000" ^ Int.toString c
        in
          case StringMap.find (!cellMemo, k) of
            SOME v => v
          | NONE =>
              let val v = #resolveCell env (sh, r, c)
              in
                if !cellMemoCount < maxCellMemo then
                  (cellMemo := StringMap.insert (!cellMemo, k, v);
                   cellMemoCount := !cellMemoCount + 1)
                else ();
                v
              end
        end

      fun evalRect ({sheet, r0, r1, c0, c1} : rect) : value =
        if r0 = r1 andalso c0 = c1 then
          resolveCellMemo (sheet, r0, c0)
        else
          let
            val z1 = IntInf.fromInt 1
            val rowsInf = IntInf.+ (IntInf.- (IntInf.fromInt r1, IntInf.fromInt r0), z1)
            val colsInf = IntInf.+ (IntInf.- (IntInf.fromInt c1, IntInf.fromInt c0), z1)
          in
            if r0 < 0 orelse c0 < 0 orelse IntInf.> (IntInf.* (rowsInf, colsInf), maxCells) then VErr ErrNum
            else
              VArray (List.tabulate (r1 - r0 + 1, fn dr =>
                List.tabulate (c1 - c0 + 1, fn dc => #resolveCell env (sheet, r0 + dr, c0 + dc))))
          end

      fun resolveRectExpr (visiting : StringSet.set, depth : int, e : expr) : rect res =
        if depth > maxEvalDepth then Err ErrRef
        else
          case e of
            ERef ar =>
              (case areaToRect (#currentSheet env, ar) of
                 SOME r => Ok r
               | NONE => Err ErrRef)
          | EBinary (" ", a, b) =>
              (case (resolveRectExpr (visiting, depth + 1, a), resolveRectExpr (visiting, depth + 1, b)) of
                 (Ok ra, Ok rb) =>
                   (case intersectRects (ra, rb) of
                      SOME ri => Ok ri
                    | NONE => Err ErrNull)
               | (Err err, _) => Err err
               | (_, Err err) => Err err)
          | EName {sheet, name} =>
              let val key = Ascii.toUpper (Option.getOpt (sheet, "") ^ "!" ^ name)
              in
                if StringSet.member (visiting, key) then (cycleFlag := true; Err ErrRef)
                else
                  case #resolveName env (sheet, name) of
                    SOME defE => resolveRectExpr (StringSet.add (visiting, key), depth + 1, defE)
                  | NONE => Err ErrName
              end
          | _ => Err ErrValue

      fun evalRec (visiting : StringSet.set, depth : int) (e : expr) : value =
        let
          val () = steps := !steps + 1
          fun ev x = evalRec (visiting, depth + 1) x

          fun evArea ar =
            case ar of
              SingleCell {sheet, cell, ...} =>
                resolveCellMemo (Option.getOpt (sheet, #currentSheet env), #row cell, #col cell)
            | CellRange {sheet, topLeft, bottomRight, ...} =>
                let
                  val sh = Option.getOpt (sheet, #currentSheet env)
                  val r0 = Int.min (#row topLeft, #row bottomRight)
                  val r1 = Int.max (#row topLeft, #row bottomRight)
                  val c0 = Int.min (#col topLeft, #col bottomRight)
                  val c1 = Int.max (#col topLeft, #col bottomRight)
                in
                  evalRect {sheet = sh, r0 = r0, r1 = r1, c0 = c0, c1 = c1}
                end
            | ColRange _ => VErr ErrNum
            | RowRange _ => VErr ErrNum
            | StructRef {table, spec} => Option.getOpt (#resolveStructRef env (table, spec), VErr ErrRef)

          fun isReferenceLikeExpr x =
            case x of
              ERef _ => true
            | EBinary (" ", _, _) => true
            | EBinary (":", _, _) => true
            | _ => false

          fun numNumsFromArgs (args : expr list) : real list res =
            let
              fun collect ([], acc) = Ok (List.rev acc)
                | collect (arg :: rest, acc) =
                    (case ev arg of
                       VErr err => Err err
                     | VArray rows =>
                         let
                           fun scanCells ([], a) = Ok a
                             | scanCells (VErr err :: _, _) = Err err
                             | scanCells (VNum r :: cs, a) =
                                 if Real.isFinite r then scanCells (cs, r :: a) else Err ErrNum
                             | scanCells (_ :: cs, a) = scanCells (cs, a)
                         in
                           case scanCells (List.concat rows, acc) of
                             Ok a' => collect (rest, a')
                           | Err err => Err err
                         end
                     | VEmpty => collect (rest, acc)
                     | other =>
                         if isReferenceLikeExpr arg then
                           (case other of
                              VNum r => if Real.isFinite r then collect (rest, r :: acc) else Err ErrNum
                            | _ => collect (rest, acc))
                         else
                           (case coerceNum other of
                              Ok r => collect (rest, r :: acc)
                            | Err err => Err err))
            in collect (args, []) end

          fun countNumsFromArgs (args : expr list) : int res =
            let
              fun collect ([], acc) = Ok acc
                | collect (arg :: rest, acc) =
                    let val v = ev arg
                    in
                      case v of
                        VArray rows =>
                          let
                            val cnt = List.foldl (fn (VNum _, k) => k + 1 | (_, k) => k) acc (List.concat rows)
                          in collect (rest, cnt) end
                      | VNum _ => collect (rest, acc + 1)
                      | VErr e =>
                          if isReferenceLikeExpr arg then
                            (case arg of
                               ERef (SingleCell _) => collect (rest, acc)
                             | _ => Err e)
                          else collect (rest, acc)
                      | VEmpty => collect (rest, acc)
                      | VBool _ => collect (rest, if isReferenceLikeExpr arg then acc else acc + 1)
                      | VStr s =>
                          if isReferenceLikeExpr arg then collect (rest, acc)
                          else
                            (case parseExcelNumber s of
                               SOME _ => collect (rest, acc + 1)
                             | NONE => collect (rest, acc))
                    end
            in collect (args, 0) end

          fun evalLogicalFold (args : expr list, init : bool, combine : bool * bool -> bool) : value =
            let
              fun step ([], saw, acc) = if not saw then VErr ErrValue else VBool acc
                | step (arg :: rest, saw, acc) =
                    (case ev arg of
                       VErr e => VErr e
                     | VArray rows =>
                         let
                           fun scan ([], s, a) = Ok (s, a)
                             | scan (VErr e :: _, _, _) = Err e
                             | scan (VBool b :: cs, _, a) = scan (cs, true, combine (a, b))
                             | scan (VNum r :: cs, _, a) =
                                 if Real.isFinite r then scan (cs, true, combine (a, not (Real.== (r, 0.0))))
                                 else Err ErrNum
                             | scan (_ :: cs, s, a) = scan (cs, s, a)
                         in
                           case scan (List.concat rows, saw, acc) of
                             Ok (s', a') => step (rest, s', a')
                           | Err e => VErr e
                         end
                     | other =>
                         if isReferenceLikeExpr arg then
                           (case other of
                              VBool b => step (rest, true, combine (acc, b))
                            | VNum r =>
                                if Real.isFinite r then step (rest, true, combine (acc, not (Real.== (r, 0.0))))
                                else VErr ErrNum
                            | _ => step (rest, saw, acc))
                         else
                           (case coerceBool other of
                              Ok b => step (rest, true, combine (acc, b))
                            | Err e => VErr e))
            in step (args, false, init) end

          fun optNumArg (argsRest : expr list, defaultVal : real) : real res =
            case argsRest of
              [] => Ok defaultVal
            | EMissingArg :: _ => Ok defaultVal
            | eArg :: _ => coerceNum (ev eArg)

          fun evalCall (rawName : string, args : expr list) : value =
            let val fnName = stripFnPrefix rawName
            in
              case fnName of
                (* Short-circuiting logic *)
                "IF" =>
                  (case args of
                     [condE, thenE] =>
                       (case coerceBool (ev condE) of
                          Ok true => (case thenE of EMissingArg => VNum 0.0 | _ => ev thenE)
                        | Ok false => VBool false
                        | Err e => VErr e)
                   | [condE, thenE, elseE] =>
                       (case coerceBool (ev condE) of
                          Ok true => (case thenE of EMissingArg => VNum 0.0 | _ => ev thenE)
                        | Ok false => (case elseE of EMissingArg => VNum 0.0 | _ => ev elseE)
                        | Err e => VErr e)
                   | _ => VErr ErrValue)
              | "IFERROR" =>
                  (case args of
                     [a, b] => (case ev a of VErr _ => ev b | v => v)
                   | _ => VErr ErrValue)
              | "IFNA" =>
                  (case args of
                     [a, b] => (case ev a of VErr ErrNA => ev b | v => v)
                   | _ => VErr ErrValue)
              | "IFS" =>
                  let
                    fun step [] = VErr ErrNA
                      | step [_] = VErr ErrValue
                      | step (c :: v :: rest) =
                          (case coerceBool (ev c) of Ok true => ev v | Ok false => step rest | Err e => VErr e)
                  in if List.null args then VErr ErrValue else step args end
              | "SWITCH" =>
                  (case args of
                     targetE :: (rest as _ :: _ :: _) =>
                       (case ev targetE of
                          VErr e => VErr e
                        | tv =>
                            let
                              fun step [] = VErr ErrNA
                                | step [defE] = ev defE
                                | step (candE :: resE :: rs) =
                                    (case ev candE of
                                       VErr e => VErr e
                                     | cv =>
                                         (case compareVals (tv, cv) of
                                            Ok EQUAL => ev resE
                                          | Ok _ => step rs
                                          | Err e => VErr e))
                            in step rest end)
                   | _ => VErr ErrValue)
              | "TRUE" => (case args of [] => VBool true | _ => VErr ErrValue)
              | "FALSE" => (case args of [] => VBool false | _ => VErr ErrValue)
              | "NA" => (case args of [] => VErr ErrNA | _ => VErr ErrValue)
              | "NOT" => (case args of [a] => (case coerceBool (ev a) of Ok b => VBool (not b) | Err e => VErr e) | _ => VErr ErrValue)
              | "AND" => evalLogicalFold (args, true, fn (a, b) => a andalso b)
              | "OR" => evalLogicalFold (args, false, fn (a, b) => a orelse b)
              | "XOR" => evalLogicalFold (args, false, fn (a, b) => a <> b)
              | "CHOOSE" =>
                  (case args of
                     idxE :: choices =>
                       (case coerceNum (ev idxE) of
                          Err e => VErr e
                        | Ok r =>
                            (case safeTrunc r of
                               SOME i => if i >= 1 andalso i <= length choices then ev (List.nth (choices, i - 1)) else VErr ErrValue
                             | NONE => VErr ErrNum))
                   | [] => VErr ErrValue)
              (* Aggregates *)
              | "SUM" => (case numNumsFromArgs args of Ok ns => numResult (List.foldl op+ 0.0 ns) | Err e => VErr e)
              | "PRODUCT" => (case numNumsFromArgs args of Ok [] => VNum 0.0 | Ok ns => numResult (List.foldl op* 1.0 ns) | Err e => VErr e)
              | "AVERAGE" =>
                  (case numNumsFromArgs args of
                     Ok [] => VErr ErrDiv0
                   | Ok ns => numResult (List.foldl op+ 0.0 ns / Real.fromInt (length ns))
                   | Err e => VErr e)
              | "COUNT" =>
                  (case countNumsFromArgs args of
                     Ok cnt => VNum (Real.fromInt cnt)
                   | Err e => VErr e)
              | "COUNTA" =>
                  let
                    fun lp ([], acc) = VNum (Real.fromInt acc)
                      | lp (arg :: rest, acc) =
                          (case ev arg of
                             VArray rows =>
                               let val c = List.foldl (fn (VEmpty, k) => k | (_, k) => k + 1) acc (List.concat rows)
                               in lp (rest, c) end
                           | VErr e =>
                               (case arg of
                                  ERef (SingleCell _) => lp (rest, acc + 1)
                                | ERef _ => VErr e
                                | _ => lp (rest, acc + 1))
                           | VEmpty => lp (rest, acc)
                           | _ => lp (rest, acc + 1))
                  in lp (args, 0) end
              | "COUNTBLANK" =>
                  let
                    fun lp ([], acc) = VNum (Real.fromInt acc)
                      | lp (arg :: rest, acc) =
                          (case ev arg of
                             VArray rows =>
                               let val c = List.foldl (fn (VEmpty, k) => k + 1 | (VStr "", k) => k + 1 | (_, k) => k) acc (List.concat rows)
                               in lp (rest, c) end
                           | VErr e =>
                               (case arg of
                                  ERef (SingleCell _) => lp (rest, acc)
                                | ERef _ => VErr e
                                | _ => lp (rest, acc))
                           | VEmpty => lp (rest, acc + 1)
                           | VStr "" => lp (rest, acc + 1)
                           | _ => lp (rest, acc))
                  in lp (args, 0) end
              | "MIN" =>
                  (case numNumsFromArgs args of
                     Ok [] => VNum 0.0
                   | Ok (x :: xs) => VNum (List.foldl Real.min x xs)
                   | Err e => VErr e)
              | "MAX" =>
                  (case numNumsFromArgs args of
                     Ok [] => VNum 0.0
                   | Ok (x :: xs) => VNum (List.foldl Real.max x xs)
                   | Err e => VErr e)
              | "MEDIAN" =>
                  (case numNumsFromArgs args of
                     Ok [] => VErr ErrNum
                   | Ok ns =>
                       let val sorted = Vector.fromList (ListSort.sort Real.compare ns)
                           val n = Vector.length sorted
                       in if n mod 2 = 1 then VNum (Vector.sub (sorted, n div 2))
                          else numResult ((Vector.sub (sorted, n div 2 - 1) + Vector.sub (sorted, n div 2)) / 2.0) end
                   | Err e => VErr e)
              | "STDEV" => (case numNumsFromArgs args of Ok ns => varianceAndSd (ns, true, true) | Err e => VErr e)
              | "STDEV.S" => evalCall ("STDEV", args)
              | "STDEVP" => (case numNumsFromArgs args of Ok ns => varianceAndSd (ns, false, true) | Err e => VErr e)
              | "STDEV.P" => evalCall ("STDEVP", args)
              | "VAR" => (case numNumsFromArgs args of Ok ns => varianceAndSd (ns, true, false) | Err e => VErr e)
              | "VAR.S" => evalCall ("VAR", args)
              | "VARP" => (case numNumsFromArgs args of Ok ns => varianceAndSd (ns, false, false) | Err e => VErr e)
              | "VAR.P" => evalCall ("VARP", args)
              | "SUMIF" =>
                  (case args of
                     rangeE :: critE :: rest =>
                       (case ev rangeE of
                          VErr e => VErr e
                        | rv =>
                            let
                              val rng = flattenValues [rv]
                              val crit = ev critE
                              val sumRes =
                                case rest of
                                  [] => Ok rng
                                | [sr] => (case ev sr of VErr e => Err e | sv => Ok (flattenValues [sv]))
                                | _ => Err ErrValue
                            in
                              case sumRes of
                                Err e => VErr e
                              | Ok sumRng =>
                                  let
                                    fun lp ([], _, acc) = numResult acc
                                      | lp (_, [], acc) = numResult acc
                                      | lp (r :: rs, s :: ss, acc) =
                                          if matchCriteria (crit, r) then
                                            case s of
                                              VNum x => if Real.isFinite x then lp (rs, ss, acc + x) else VErr ErrNum
                                            | VErr e => VErr e
                                            | _ => lp (rs, ss, acc)
                                          else lp (rs, ss, acc)
                                  in lp (rng, sumRng, 0.0) end
                            end)
                   | _ => VErr ErrValue)
              | "COUNTIF" =>
                  (case args of
                     [rangeE, critE] =>
                       (case ev rangeE of
                          VErr e => VErr e
                        | rv =>
                            let val rng = flattenValues [rv]
                                val crit = ev critE
                            in VNum (Real.fromInt (length (List.filter (fn c => matchCriteria (crit, c)) rng))) end)
                   | _ => VErr ErrValue)
              | "SUMPRODUCT" =>
                  let
                    fun evalVecs ([], acc) = Ok (List.rev acc)
                      | evalVecs (a :: rs, acc) =
                          (case ev a of
                             VErr e => Err e
                           | v => evalVecs (rs, Vector.fromList (flattenValues [v]) :: acc))
                  in
                    case evalVecs (args, []) of
                      Err e => VErr e
                    | Ok [] => VErr ErrValue
                    | Ok (v0 :: rest) =>
                        let val n = Vector.length v0
                            val vecs = v0 :: rest
                        in
                          if not (List.all (fn v => Vector.length v = n) rest) then VErr ErrValue
                          else
                            let
                              fun at i =
                                List.foldl (fn (v, acc) =>
                                  case (acc, Vector.sub (v, i)) of
                                    (Err e, _) => Err e
                                  | (_, VErr e) => Err e
                                  | (Ok p, VNum r) => if Real.isFinite r then Ok (p * r) else Err ErrNum
                                  | (Ok _, _) => Ok 0.0) (Ok 1.0) vecs
                              fun sumLoop (i, acc) =
                                if i >= n then numResult acc
                                else case at i of Ok p => sumLoop (i + 1, acc + p) | Err e => VErr e
                            in sumLoop (0, 0.0) end
                        end
                  end
              (* Math & Trig *)
              | "ABS" => (case args of [a] => (case coerceNum (ev a) of Ok r => numResult (Real.abs r) | Err e => VErr e) | _ => VErr ErrValue)
              | "SIGN" => (case args of [a] => (case coerceNum (ev a) of Ok r => VNum (if r > 0.0 then 1.0 else if r < 0.0 then ~1.0 else 0.0) | Err e => VErr e) | _ => VErr ErrValue)
              | "INT" => (case args of [a] => (case coerceNum (ev a) of Ok r => numResult (Real.realFloor r) | Err e => VErr e) | _ => VErr ErrValue)
              | "TRUNC" =>
                  (case args of
                     [a] => (case coerceNum (ev a) of Ok r => numResult (Real.realTrunc r) | Err e => VErr e)
                   | [a, d] =>
                       (case (coerceNum (ev a), coerceNum (ev d)) of
                          (Ok r, Ok n) =>
                            (case safeTrunc n of
                               SOME di => excelRoundMode (RoundDown, r, di)
                             | NONE => VErr ErrNum)
                        | (Err e, _) => VErr e | (_, Err e) => VErr e)
                   | _ => VErr ErrValue)
              | "ROUND" =>
                  (case args of
                     [a] => (case coerceNum (ev a) of Ok r => excelRoundMode (RoundNearest, r, 0) | Err e => VErr e)
                   | [a, d] =>
                       (case (coerceNum (ev a), coerceNum (ev d)) of
                          (Ok r, Ok n) =>
                            (case safeTrunc n of
                               SOME di => excelRoundMode (RoundNearest, r, di)
                             | NONE => VErr ErrNum)
                        | (Err e, _) => VErr e | (_, Err e) => VErr e)
                   | _ => VErr ErrValue)
              | "ROUNDUP" =>
                  (case args of
                     [a, d] =>
                       (case (coerceNum (ev a), coerceNum (ev d)) of
                          (Ok r, Ok n) =>
                            (case safeTrunc n of
                               SOME di => excelRoundMode (RoundUp, r, di)
                             | NONE => VErr ErrNum)
                        | (Err e, _) => VErr e | (_, Err e) => VErr e)
                   | _ => VErr ErrValue)
              | "ROUNDDOWN" => evalCall ("TRUNC", args)
              | "MOD" =>
                  (case args of
                     [a, b] =>
                       (case (coerceNum (ev a), coerceNum (ev b)) of
                          (Ok x, Ok y) =>
                            if Real.== (y, 0.0) then VErr ErrDiv0
                            else
                              let val q = x / y
                              in if not (Real.isFinite q) then VErr ErrNum else numResult (x - y * Real.realFloor q) end
                        | (Err e, _) => VErr e | (_, Err e) => VErr e)
                   | _ => VErr ErrValue)
              | "POWER" =>
                  (case args of
                     [a, b] =>
                       (case (coerceNum (ev a), coerceNum (ev b)) of
                          (Ok x, Ok y) => evalPower (x, y)
                        | (Err e, _) => VErr e | (_, Err e) => VErr e)
                   | _ => VErr ErrValue)
              | "FACT" =>
                  (case args of
                     [a] => (case coerceNum (ev a) of Ok r => evalFactorial r | Err e => VErr e)
                   | _ => VErr ErrValue)
              | "COMBIN" =>
                  (case args of
                     [a, b] =>
                       (case (coerceNum (ev a), coerceNum (ev b)) of
                          (Ok nR, Ok kR) => evalCombin (nR, kR)
                        | (Err e, _) => VErr e | (_, Err e) => VErr e)
                   | _ => VErr ErrValue)
              | "SQRT" => (case args of [a] => (case coerceNum (ev a) of Ok r => if r < 0.0 then VErr ErrNum else numResult (Math.sqrt r) | Err e => VErr e) | _ => VErr ErrValue)
              | "EXP" => (case args of [a] => (case coerceNum (ev a) of Ok r => numResult (Math.exp r) | Err e => VErr e) | _ => VErr ErrValue)
              | "LN" => (case args of [a] => (case coerceNum (ev a) of Ok r => if r <= 0.0 then VErr ErrNum else numResult (Math.ln r) | Err e => VErr e) | _ => VErr ErrValue)
              | "LOG10" => (case args of [a] => (case coerceNum (ev a) of Ok r => if r <= 0.0 then VErr ErrNum else numResult (Math.log10 r) | Err e => VErr e) | _ => VErr ErrValue)
              | "LOG" =>
                  (case args of
                     [a] => evalCall ("LOG10", [a])
                   | [a, b] =>
                       (case (coerceNum (ev a), coerceNum (ev b)) of
                          (Ok x, Ok y) =>
                            if x <= 0.0 orelse y <= 0.0 then VErr ErrNum
                            else if Real.== (y, 1.0) then VErr ErrDiv0
                            else numResult (Math.ln x / Math.ln y)
                        | (Err e, _) => VErr e | (_, Err e) => VErr e)
                   | _ => VErr ErrValue)
              | "PI" => (case args of [] => VNum Math.pi | _ => VErr ErrValue)
              | "SIN" => (case args of [a] => (case coerceNum (ev a) of Ok r => numResult (Math.sin r) | Err e => VErr e) | _ => VErr ErrValue)
              | "COS" => (case args of [a] => (case coerceNum (ev a) of Ok r => numResult (Math.cos r) | Err e => VErr e) | _ => VErr ErrValue)
              | "TAN" => (case args of [a] => (case coerceNum (ev a) of Ok r => numResult (Math.tan r) | Err e => VErr e) | _ => VErr ErrValue)
              | "DEGREES" => (case args of [a] => (case coerceNum (ev a) of Ok r => numResult (r * 180.0 / Math.pi) | Err e => VErr e) | _ => VErr ErrValue)
              | "RADIANS" => (case args of [a] => (case coerceNum (ev a) of Ok r => numResult (r * Math.pi / 180.0) | Err e => VErr e) | _ => VErr ErrValue)
              | "NORM.S.DIST" =>
                  (case args of
                     [zE, cumE] =>
                       (case (coerceNum (ev zE), coerceBool (ev cumE)) of
                          (Ok z, Ok true) => numResult (Dist.cdf (Dist.Normal {mu = 0.0, sigma = 1.0}) z)
                        | (Ok z, Ok false) => numResult (Dist.pdf (Dist.Normal {mu = 0.0, sigma = 1.0}) z)
                        | (Err e, _) => VErr e | (_, Err e) => VErr e)
                   | _ => VErr ErrValue)
              | "NORM.DIST" =>
                  (case args of
                     [xE, muE, sdE, cumE] =>
                       (case coerceNum (ev xE) of
                          Err e => VErr e
                        | Ok x =>
                            (case coerceNum (ev muE) of
                               Err e => VErr e
                             | Ok mu =>
                                 (case coerceNum (ev sdE) of
                                    Err e => VErr e
                                  | Ok sd =>
                                      (case coerceBool (ev cumE) of
                                         Err e => VErr e
                                       | Ok cum =>
                                           if sd <= 0.0 then VErr ErrNum
                                           else numResult (if cum then Dist.cdf (Dist.Normal {mu = mu, sigma = sd}) x else Dist.pdf (Dist.Normal {mu = mu, sigma = sd}) x)))))
                   | _ => VErr ErrValue)
              (* Lookup *)
              | "VLOOKUP" =>
                  (case args of
                     lookupE :: tableE :: colIdxE :: rest =>
                       (case ev lookupE of
                          VErr e => VErr e
                        | lv =>
                            (case ev tableE of
                               VErr e => VErr e
                             | tv =>
                                 let
                                   val rows = case tv of VArray rs => rs | single => [[single]]
                                 in
                                   case coerceNum (ev colIdxE) of
                                     Err e => VErr e
                                   | Ok ciR =>
                                       let
                                         val exactRes =
                                           case rest of
                                             [] => Ok false
                                           | [EMissingArg] => Ok false
                                           | [mE] => (case coerceBool (ev mE) of Ok b => Ok (not b) | Err e => Err e)
                                           | _ => Err ErrValue
                                       in
                                         case (safeTrunc ciR, exactRes) of
                                           (_, Err e) => VErr e
                                         | (NONE, _) => VErr ErrNum
                                         | (SOME ci1, Ok exact) =>
                                             if ci1 < 1 then VErr ErrValue
                                             else
                                               let
                                                 val ci = ci1 - 1
                                                 fun search [] = VErr ErrNA
                                                   | search (row :: rs) =
                                                       (case row of
                                                          k :: _ =>
                                                            if exactLookupMatch (lv, k) then
                                                              if ci < length row then List.nth (row, ci) else VErr ErrRef
                                                            else search rs
                                                        | [] => search rs)
                                                 fun approx ([], best) =
                                                       (case best of
                                                          SOME row => if ci < length row then List.nth (row, ci) else VErr ErrRef
                                                        | NONE => VErr ErrNA)
                                                   | approx (row :: rs, best) =
                                                       (case row of
                                                          k :: _ =>
                                                            (case sameTypeCompare (k, lv) of
                                                               SOME LESS => approx (rs, SOME row)
                                                             | SOME EQUAL => approx (rs, SOME row)
                                                             | _ => approx (rs, best))
                                                        | [] => approx (rs, best))
                                               in if exact then search rows else approx (rows, NONE) end
                                       end
                                 end))
                   | _ => VErr ErrValue)
              | "HLOOKUP" =>
                  (case args of
                     lookupE :: tableE :: rowIdxE :: rest =>
                       (case ev lookupE of
                          VErr e => VErr e
                        | lv =>
                            (case ev tableE of
                               VErr e => VErr e
                             | tv =>
                                 let
                                   val rows = Vector.fromList (case tv of VArray rs => rs | single => [[single]])
                                   val nRows = Vector.length rows
                                 in
                                   case coerceNum (ev rowIdxE) of
                                     Err e => VErr e
                                   | Ok riR =>
                                       let
                                         val exactRes =
                                           case rest of
                                             [] => Ok false
                                           | [EMissingArg] => Ok false
                                           | [mE] => (case coerceBool (ev mE) of Ok b => Ok (not b) | Err e => Err e)
                                           | _ => Err ErrValue
                                       in
                                         case (safeTrunc riR, exactRes) of
                                           (_, Err e) => VErr e
                                         | (NONE, _) => VErr ErrNum
                                         | (SOME ri1, Ok exact) =>
                                             if ri1 < 1 then VErr ErrValue
                                             else if ri1 > nRows then VErr ErrRef
                                             else if nRows = 0 then VErr ErrNA
                                             else
                                               let
                                                 val header = Vector.sub (rows, 0)
                                                 val targetRow = Vector.sub (rows, ri1 - 1)
                                                 fun search ([], _) = VErr ErrNA
                                                   | search (k :: ks, ci) =
                                                       if exactLookupMatch (lv, k) then
                                                         if ci < length targetRow then List.nth (targetRow, ci) else VErr ErrRef
                                                       else search (ks, ci + 1)
                                                 fun approx ([], _, best) =
                                                       (case best of
                                                          SOME ci => if ci < length targetRow then List.nth (targetRow, ci) else VErr ErrRef
                                                        | NONE => VErr ErrNA)
                                                   | approx (k :: ks, ci, best) =
                                                       (case sameTypeCompare (k, lv) of
                                                          SOME LESS => approx (ks, ci + 1, SOME ci)
                                                        | SOME EQUAL => approx (ks, ci + 1, SOME ci)
                                                        | _ => approx (ks, ci + 1, best))
                                               in if exact then search (header, 0) else approx (header, 0, NONE) end
                                       end
                                 end))
                   | _ => VErr ErrValue)
              | "INDEX" =>
                  (case args of
                     arrE :: rowE :: rest =>
                       (case ev arrE of
                          VErr e => VErr e
                        | av =>
                            let
                              val rows = case av of VArray rs => rs | single => [[single]]
                              val nRows = length rows
                              val nCols = case rows of r0 :: _ => length r0 | [] => 0
                              val rRes = case rowE of EMissingArg => Ok 0.0 | _ => coerceNum (ev rowE)
                              val cRes =
                                case rest of
                                  [] => Ok NONE
                                | [EMissingArg] => Ok (SOME 0.0)
                                | [cE] => (case coerceNum (ev cE) of Ok cR => Ok (SOME cR) | Err e => Err e)
                                | _ => Err ErrValue
                            in
                              case (rRes, cRes) of
                                (Err e, _) => VErr e
                              | (_, Err e) => VErr e
                              | (Ok rR, Ok cROpt) =>
                                  (case (safeTrunc rR, case cROpt of NONE => SOME (~1) | SOME cR => safeTrunc cR) of
                                     (SOME r1, SOME c1Raw) =>
                                       let
                                         (* 2-arg INDEX on a 1-row array indexes columns *)
                                         val (effR, effC) =
                                           if c1Raw = ~1 then
                                             if nRows = 1 andalso nCols > 1 then (1, r1) else (r1, 1)
                                           else (r1, c1Raw)
                                       in
                                         if effR < 0 orelse effC < 0 then VErr ErrValue
                                         else if effR = 0 andalso effC = 0 then VArray rows
                                         else if effR = 0 then
                                           if effC > nCols then VErr ErrRef
                                           else VArray (List.map (fn row => [List.nth (row, effC - 1)]) rows)
                                         else if effC = 0 then
                                           if effR > nRows then VErr ErrRef
                                           else VArray [List.nth (rows, effR - 1)]
                                         else if effR <= nRows andalso effC <= nCols then
                                           List.nth (List.nth (rows, effR - 1), effC - 1)
                                         else VErr ErrRef
                                       end
                                   | _ => VErr ErrNum)
                            end)
                   | _ => VErr ErrValue)
              | "MATCH" =>
                  (case args of
                     lookupE :: arrE :: rest =>
                       (case ev lookupE of
                          VErr e => VErr e
                        | lv =>
                            (case ev arrE of
                               VErr e => VErr e
                             | av =>
                                 let
                                   val mRes =
                                     case rest of
                                       [] => Ok 1.0
                                     | [EMissingArg] => Ok 1.0
                                     | [mE] => coerceNum (ev mE)
                                     | _ => Err ErrValue
                                 in
                                   case mRes of
                                     Err e => VErr e
                                   | Ok mR =>
                                       (case safeTrunc mR of
                                          NONE => VErr ErrNum
                                        | SOME mType =>
                                            let
                                              val items = flattenValues [av]
                                              fun findExact ([], _) = VErr ErrNA
                                                | findExact (x :: xs, i) =
                                                    if exactLookupMatch (lv, x) then VNum (Real.fromInt i)
                                                    else findExact (xs, i + 1)
                                              fun findApprox ([], _, best) = (case best of SOME i => VNum (Real.fromInt i) | NONE => VErr ErrNA)
                                                | findApprox (x :: xs, i, best) =
                                                    (case sameTypeCompare (x, lv) of
                                                       SOME LESS => findApprox (xs, i + 1, if mType > 0 then SOME i else best)
                                                     | SOME EQUAL => findApprox (xs, i + 1, SOME i)
                                                     | SOME GREATER => findApprox (xs, i + 1, if mType < 0 then SOME i else best)
                                                     | NONE => findApprox (xs, i + 1, best))
                                            in if mType = 0 then findExact (items, 1) else findApprox (items, 1, NONE) end)
                                 end))
                   | _ => VErr ErrValue)
              | "XLOOKUP" =>
                  (case args of
                     lookupE :: lArrE :: rArrE :: rest =>
                       (case ev lookupE of
                          VErr e => VErr e
                        | lv =>
                            (case (ev lArrE, ev rArrE) of
                               (VErr e, _) => VErr e
                             | (_, VErr e) => VErr e
                             | (lav, rav) =>
                                 let
                                   val ls = flattenValues [lav]
                                   val rs = flattenValues [rav]
                                 in
                                   if length ls <> length rs then VErr ErrValue
                                   else
                                     let
                                       fun lp ([], _) =
                                             (case rest of
                                                EMissingArg :: _ => VErr ErrNA
                                              | notFoundE :: _ => ev notFoundE
                                              | [] => VErr ErrNA)
                                         | lp (_, []) = VErr ErrValue
                                         | lp (k :: ks, v :: vs) =
                                             if exactLookupMatch (lv, k) then v else lp (ks, vs)
                                     in lp (ls, rs) end
                                 end))
                   | _ => VErr ErrValue)
              | "ROW" =>
                  (case args of
                     [] => VNum (Real.fromInt (#row (#currentCell env) + 1))
                   | [arg] =>
                       (case resolveRectExpr (visiting, depth + 1, arg) of
                          Ok rect => VNum (Real.fromInt (#r0 rect + 1))
                        | Err e => VErr e)
                   | _ => VErr ErrValue)
              | "COLUMN" =>
                  (case args of
                     [] => VNum (Real.fromInt (#col (#currentCell env) + 1))
                   | [arg] =>
                       (case resolveRectExpr (visiting, depth + 1, arg) of
                          Ok rect => VNum (Real.fromInt (#c0 rect + 1))
                        | Err e => VErr e)
                   | _ => VErr ErrValue)
              | "ROWS" =>
                  (case args of
                     [arg] =>
                       (case resolveRectExpr (visiting, depth + 1, arg) of
                          Ok rect => VNum (Real.fromInt (#r1 rect - #r0 rect + 1))
                        | Err _ =>
                            (case ev arg of
                               VErr e => VErr e
                             | VArray rows => VNum (Real.fromInt (length rows))
                             | _ => VNum 1.0))
                   | _ => VErr ErrValue)
              | "COLUMNS" =>
                  (case args of
                     [arg] =>
                       (case resolveRectExpr (visiting, depth + 1, arg) of
                          Ok rect => VNum (Real.fromInt (#c1 rect - #c0 rect + 1))
                        | Err _ =>
                            (case ev arg of
                               VErr e => VErr e
                             | VArray (r0 :: _) => VNum (Real.fromInt (length r0))
                             | VArray [] => VNum 0.0
                             | _ => VNum 1.0))
                   | _ => VErr ErrValue)
              (* Text *)
              | "LEN" => (case args of [a] => (case coerceStr (ev a) of Ok s => VNum (Real.fromInt (String.size s)) | Err e => VErr e) | _ => VErr ErrValue)
              | "UPPER" => (case args of [a] => (case coerceStr (ev a) of Ok s => VStr (Ascii.toUpper s) | Err e => VErr e) | _ => VErr ErrValue)
              | "LOWER" => (case args of [a] => (case coerceStr (ev a) of Ok s => VStr (Ascii.toLower s) | Err e => VErr e) | _ => VErr ErrValue)
              | "TRIM" => (case args of [a] => (case coerceStr (ev a) of Ok s => VStr (String.concatWith " " (String.tokens (fn c => c = #" ") s)) | Err e => VErr e) | _ => VErr ErrValue)
              | "LEFT" =>
                  (case args of
                     [a] =>
                       (case coerceStr (ev a) of
                          Err e => VErr e
                        | Ok s => VStr (String.substring (s, 0, Int.min (1, String.size s))))
                   | [a, nE] =>
                       (case coerceStr (ev a) of
                          Err e => VErr e
                        | Ok s =>
                            (case coerceNum (ev nE) of
                               Err e => VErr e
                             | Ok r =>
                                 (case safeTrunc r of
                                    NONE => VErr ErrNum
                                  | SOME n => if n < 0 then VErr ErrValue else VStr (String.substring (s, 0, Int.min (n, String.size s))))))
                   | _ => VErr ErrValue)
              | "RIGHT" =>
                  (case args of
                     [a] =>
                       (case coerceStr (ev a) of
                          Err e => VErr e
                        | Ok s =>
                            let val k = Int.min (1, String.size s)
                            in VStr (String.substring (s, String.size s - k, k)) end)
                   | [a, nE] =>
                       (case coerceStr (ev a) of
                          Err e => VErr e
                        | Ok s =>
                            (case coerceNum (ev nE) of
                               Err e => VErr e
                             | Ok r =>
                                 (case safeTrunc r of
                                    NONE => VErr ErrNum
                                  | SOME n =>
                                      if n < 0 then VErr ErrValue
                                      else let val k = Int.min (n, String.size s) in VStr (String.substring (s, String.size s - k, k)) end)))
                   | _ => VErr ErrValue)
              | "MID" =>
                  (case args of
                     [a, startE, lenE] =>
                       (case coerceStr (ev a) of
                          Err e => VErr e
                        | Ok s =>
                            (case coerceNum (ev startE) of
                               Err e => VErr e
                             | Ok stR =>
                                 (case coerceNum (ev lenE) of
                                    Err e => VErr e
                                  | Ok lnR =>
                                      (case (safeTrunc stR, safeTrunc lnR) of
                                         (SOME st1, SOME ln) =>
                                           if st1 < 1 orelse ln < 0 then VErr ErrValue
                                           else let val st = st1 - 1
                                                in if st >= String.size s then VStr ""
                                                   else VStr (String.substring (s, st, Int.min (ln, String.size s - st)))
                                                end
                                       | _ => VErr ErrNum))))
                   | _ => VErr ErrValue)
              | "REPT" =>
                  (case args of
                     [textE, countE] =>
                       (case coerceStr (ev textE) of
                          Err e => VErr e
                        | Ok s =>
                            (case coerceNum (ev countE) of
                               Err e => VErr e
                             | Ok cntR =>
                                 if cntR < 0.0 then VErr ErrValue
                                 else
                                   let
                                     val sl = String.size s
                                   in
                                     if sl = 0 orelse cntR < 1.0 then VStr ""
                                     else if cntR > Real.fromInt maxStringLen then VErr ErrValue
                                     else
                                       case safeTrunc cntR of
                                         NONE => VErr ErrValue
                                       | SOME n =>
                                           if IntInf.> (IntInf.* (IntInf.fromInt sl, IntInf.fromInt n), IntInf.fromInt maxStringLen) then
                                             VErr ErrValue
                                           else
                                             let
                                               val buf = CharBuf.new (sl * n)
                                               fun lp 0 = CharBuf.toString buf
                                                 | lp k = (CharBuf.pushString (buf, s); lp (k - 1))
                                             in VStr (lp n) end
                                   end))
                   | _ => VErr ErrValue)
              | "FIND" =>
                  (case args of
                     needleE :: hayE :: rest =>
                       (case coerceStr (ev needleE) of
                          Err e => VErr e
                        | Ok needle =>
                            (case coerceStr (ev hayE) of
                               Err e => VErr e
                             | Ok hay =>
                                 (case optNumArg (rest, 1.0) of
                                    Err e => VErr e
                                  | Ok stR =>
                                      (case safeTrunc stR of
                                         NONE => VErr ErrValue
                                       | SOME st1 =>
                                           if st1 < 1 orelse st1 > String.size hay + 1 then VErr ErrValue
                                           else
                                             case findSubstr (needle, hay, st1 - 1, false) of
                                               SOME idx => VNum (Real.fromInt (idx + 1))
                                             | NONE => VErr ErrValue))))
                   | _ => VErr ErrValue)
              | "SEARCH" =>
                  (case args of
                     patE :: hayE :: rest =>
                       (case coerceStr (ev patE) of
                          Err e => VErr e
                        | Ok pat =>
                            (case coerceStr (ev hayE) of
                               Err e => VErr e
                             | Ok hay =>
                                 (case optNumArg (rest, 1.0) of
                                    Err e => VErr e
                                  | Ok stR =>
                                      (case safeTrunc stR of
                                         NONE => VErr ErrValue
                                       | SOME st1 =>
                                           if st1 < 1 orelse st1 > String.size hay + 1 then VErr ErrValue
                                           else
                                             case searchWildcardPos (pat, hay, st1 - 1) of
                                               SOME idx => VNum (Real.fromInt (idx + 1))
                                             | NONE => VErr ErrValue))))
                   | _ => VErr ErrValue)
              | "SUBSTITUTE" =>
                  (case args of
                     [srcE, oldE, newE] =>
                       (case coerceStr (ev srcE) of
                          Err e => VErr e
                        | Ok src =>
                            (case coerceStr (ev oldE) of
                               Err e => VErr e
                             | Ok oldS =>
                                 (case coerceStr (ev newE) of
                                    Err e => VErr e
                                  | Ok newS => substituteText (src, oldS, newS, NONE))))
                   | [srcE, oldE, newE, instE] =>
                       (case coerceStr (ev srcE) of
                          Err e => VErr e
                        | Ok src =>
                            (case coerceStr (ev oldE) of
                               Err e => VErr e
                             | Ok oldS =>
                                 (case coerceStr (ev newE) of
                                    Err e => VErr e
                                  | Ok newS =>
                                      (case coerceNum (ev instE) of
                                         Err e => VErr e
                                       | Ok instR =>
                                           (case safeTrunc instR of
                                              SOME k => if k < 1 then VErr ErrValue else substituteText (src, oldS, newS, SOME k)
                                            | NONE => VErr ErrValue)))))
                   | _ => VErr ErrValue)
              | "EXACT" =>
                  (case args of
                     [a, b] =>
                       (case (coerceStr (ev a), coerceStr (ev b)) of
                          (Ok sa, Ok sb) => VBool (sa = sb)
                        | (Err e, _) => VErr e | (_, Err e) => VErr e)
                   | _ => VErr ErrValue)
              | "CONCAT" =>
                  let
                    val buf = CharBuf.new 32
                    fun pushVals [] = Ok ()
                      | pushVals (v :: rs) =
                          (case coerceStr v of
                             Err e => Err e
                           | Ok s =>
                               if CharBuf.length buf + String.size s > maxStringLen then Err ErrValue
                               else (CharBuf.pushString (buf, s); pushVals rs))
                    fun lp [] = VStr (CharBuf.toString buf)
                      | lp (a :: rest) =
                          (case ev a of
                             VErr e => VErr e
                           | v =>
                               (case pushVals (flattenValues [v]) of
                                  Ok () => lp rest
                                | Err e => VErr e))
                  in lp args end
              | "CONCATENATE" => evalCall ("CONCAT", args)
              | "TEXTJOIN" =>
                  (case args of
                     delimE :: ignoreEmptyE :: rest =>
                       (case coerceStr (ev delimE) of
                          Err e => VErr e
                        | Ok delim =>
                            (case coerceBool (ev ignoreEmptyE) of
                               Err e => VErr e
                             | Ok ign =>
                                 let
                                   val buf = CharBuf.new 32
                                   val dl = String.size delim
                                   fun pushItems ([], first) = Ok first
                                     | pushItems (v :: rs, first) =
                                         (case coerceStr v of
                                            Err e => Err e
                                          | Ok s =>
                                              if ign andalso String.size s = 0 then pushItems (rs, first)
                                              else
                                                let val addLen = (if first then 0 else dl) + String.size s
                                                in
                                                  if CharBuf.length buf + addLen > maxStringLen then Err ErrValue
                                                  else
                                                    (if not first then CharBuf.pushString (buf, delim) else ();
                                                     CharBuf.pushString (buf, s);
                                                     pushItems (rs, false))
                                                end)
                                   fun lp ([], _) = VStr (CharBuf.toString buf)
                                     | lp (a :: xs, first) =
                                         (case ev a of
                                            VErr e => VErr e
                                          | v =>
                                              (case pushItems (flattenValues [v], first) of
                                                 Ok first' => lp (xs, first')
                                               | Err e => VErr e))
                                 in lp (rest, true) end))
                   | _ => VErr ErrValue)
              | "TEXT" =>
                  (case args of
                     [valE, fmtE] =>
                       (case ev valE of
                          VErr e => VErr e
                        | v =>
                            (case coerceStr (ev fmtE) of
                               Err e => VErr e
                             | Ok f => formatViaNumFmt (#dateEpoch env, v, f)))
                   | _ => VErr ErrValue)
              | "VALUE" => (case args of [a] => (case coerceNum (ev a) of Ok r => numResult r | Err e => VErr e) | _ => VErr ErrValue)
              (* Dates via lib/calendar *)
              | "DATE" =>
                  (case args of
                     [yE, mE, dE] =>
                       (case coerceNum (ev yE) of
                          Err e => VErr e
                        | Ok yR =>
                            (case coerceNum (ev mE) of
                               Err e => VErr e
                             | Ok mR =>
                                 (case coerceNum (ev dE) of
                                    Err e => VErr e
                                  | Ok dR =>
                                      (case (safeTrunc yR, safeTrunc mR, safeTrunc dR) of
                                         (SOME y0, SOME m, SOME d) =>
                                           let
                                             val isExcelEp =
                                               case #dateEpoch env of
                                                 EpochNullDate _ => false
                                               | _ => true
                                           in
                                             if isExcelEp andalso (y0 < 0 orelse y0 >= 10000) then VErr ErrNum
                                             else
                                               (let
                                                  val y = if isExcelEp andalso y0 >= 0 andalso y0 < 1900 then 1900 + y0 else y0
                                                  val totalM = IntInf.+ (IntInf.* (IntInf.fromInt y, IntInf.fromInt 12), IntInf.fromInt (m - 1))
                                                  val z12 = IntInf.fromInt 12
                                                  val effY = IntInf.toInt (IntInf.div (totalM, z12))
                                                  val effM = IntInf.toInt (IntInf.mod (totalM, z12)) + 1
                                                  (* Excel Lotus 1900 leap-day compatibility: Jan 1 = 1, Feb 29 = 60, Mar 1 = 61 *)
                                                in
                                                  if #dateEpoch env = EpochExcel1900 andalso effY = 1900 andalso effM = 1 then
                                                    if d < 0 then VErr ErrNum else numResult (Real.fromInt d)
                                                  else if #dateEpoch env = EpochExcel1900 andalso effY = 1900 andalso effM = 2 then
                                                    if 31 + d < 0 then VErr ErrNum else numResult (Real.fromInt (31 + d))
                                                  else if #dateEpoch env = EpochExcel1900 andalso effY = 1900 andalso effM = 3 andalso d <= 0 then
                                                    if 60 + d < 0 then VErr ErrNum else numResult (Real.fromInt (60 + d))
                                                  else
                                                    let
                                                      val base = CivilDate.fromYmd {year = effY, month = effM, day = 1}
                                                      val finalD = CivilDate.addDays (base, d - 1)
                                                      val ser = dateToSerial (#dateEpoch env) finalD
                                                    in
                                                      if isExcelEp andalso ser < 0.0 then VErr ErrNum
                                                      else numResult ser
                                                    end
                                                end
                                                handle _ => VErr ErrNum)
                                           end
                                       | _ => VErr ErrNum))))
                   | _ => VErr ErrValue)
              | "YEAR" =>
                  (case args of
                     [a] =>
                       (case coerceNum (ev a) of
                          Err e => VErr e
                        | Ok r =>
                            if isLotusBugSerial (#dateEpoch env, r) then VNum 1900.0
                            else if #dateEpoch env = EpochExcel1900 andalso Real.>= (r, 0.0) andalso Real.< (r, 1.0) then VNum 1900.0
                            else if (case #dateEpoch env of EpochNullDate _ => false | _ => r < 0.0) then VErr ErrNum
                            else (VNum (Real.fromInt (#year (CivilDate.toYmd (serialToDate (#dateEpoch env) r)))) handle _ => VErr ErrNum))
                   | _ => VErr ErrValue)
              | "MONTH" =>
                  (case args of
                     [a] =>
                       (case coerceNum (ev a) of
                          Err e => VErr e
                        | Ok r =>
                            if isLotusBugSerial (#dateEpoch env, r) then VNum 2.0
                            else if #dateEpoch env = EpochExcel1900 andalso Real.>= (r, 0.0) andalso Real.< (r, 1.0) then VNum 1.0
                            else if (case #dateEpoch env of EpochNullDate _ => false | _ => r < 0.0) then VErr ErrNum
                            else (VNum (Real.fromInt (#month (CivilDate.toYmd (serialToDate (#dateEpoch env) r)))) handle _ => VErr ErrNum))
                   | _ => VErr ErrValue)
              | "DAY" =>
                  (case args of
                     [a] =>
                       (case coerceNum (ev a) of
                          Err e => VErr e
                        | Ok r =>
                            if isLotusBugSerial (#dateEpoch env, r) then VNum 29.0
                            else if #dateEpoch env = EpochExcel1900 andalso Real.>= (r, 0.0) andalso Real.< (r, 1.0) then VNum 0.0
                            else if (case #dateEpoch env of EpochNullDate _ => false | _ => r < 0.0) then VErr ErrNum
                            else (VNum (Real.fromInt (#day (CivilDate.toYmd (serialToDate (#dateEpoch env) r)))) handle _ => VErr ErrNum))
                   | _ => VErr ErrValue)
              | "DAYS" =>
                  (case args of
                     [endE, startE] =>
                       (case coerceNum (ev endE) of
                          Err e => VErr e
                        | Ok a =>
                            (case coerceNum (ev startE) of
                               Err e => VErr e
                             | Ok b =>
                                 (case (safeFloor a, safeFloor b) of
                                    (SOME da, SOME db) => numResult (Real.fromInt da - Real.fromInt db)
                                  | _ => VErr ErrNum)))
                   | _ => VErr ErrValue)
              (* Finance TVM *)
              | "PV" =>
                  (case args of
                     rateE :: nperE :: pmtE :: rest =>
                       if length rest > 2 then VErr ErrValue
                       else
                         (case coerceNum (ev rateE) of
                            Err e => VErr e
                          | Ok r =>
                              (case coerceNum (ev nperE) of
                                 Err e => VErr e
                               | Ok nper =>
                                   (case coerceNum (ev pmtE) of
                                      Err e => VErr e
                                    | Ok pmt =>
                                        (case optNumArg (rest, 0.0) of
                                           Err e => VErr e
                                         | Ok fv =>
                                             (case optNumArg (case rest of _ :: t => t | [] => [], 0.0) of
                                                Err e => VErr e
                                              | Ok typRaw =>
                                                  let val typ = if Real.== (typRaw, 0.0) then 0.0 else 1.0
                                                  in
                                                    if Real.== (r, 0.0) then numResult (~(fv + pmt * nper))
                                                    else
                                                      case evalPower (1.0 + r, nper) of
                                                        VErr e => VErr e
                                                      | VNum pvif =>
                                                          if Real.== (pvif, 0.0) then VErr ErrDiv0
                                                          else numResult (~(fv + pmt * (1.0 + r * typ) * (pvif - 1.0) / r) / pvif)
                                                      | _ => VErr ErrNum
                                                  end)))))
                   | _ => VErr ErrValue)
              | "FV" =>
                  (case args of
                     rateE :: nperE :: pmtE :: rest =>
                       if length rest > 2 then VErr ErrValue
                       else
                         (case coerceNum (ev rateE) of
                            Err e => VErr e
                          | Ok r =>
                              (case coerceNum (ev nperE) of
                                 Err e => VErr e
                               | Ok nper =>
                                   (case coerceNum (ev pmtE) of
                                      Err e => VErr e
                                    | Ok pmt =>
                                        (case optNumArg (rest, 0.0) of
                                           Err e => VErr e
                                         | Ok pv =>
                                             (case optNumArg (case rest of _ :: t => t | [] => [], 0.0) of
                                                Err e => VErr e
                                              | Ok typRaw =>
                                                  let val typ = if Real.== (typRaw, 0.0) then 0.0 else 1.0
                                                  in
                                                    if Real.== (r, 0.0) then numResult (~(pv + pmt * nper))
                                                    else
                                                      case evalPower (1.0 + r, nper) of
                                                        VErr e => VErr e
                                                      | VNum pvif =>
                                                          numResult (~(pv * pvif + pmt * (1.0 + r * typ) * (pvif - 1.0) / r))
                                                      | _ => VErr ErrNum
                                                  end)))))
                   | _ => VErr ErrValue)
              | "PMT" =>
                  (case args of
                     rateE :: nperE :: pvE :: rest =>
                       if length rest > 2 then VErr ErrValue
                       else
                         (case coerceNum (ev rateE) of
                            Err e => VErr e
                          | Ok r =>
                              (case coerceNum (ev nperE) of
                                 Err e => VErr e
                               | Ok nper =>
                                   (case coerceNum (ev pvE) of
                                      Err e => VErr e
                                    | Ok pv =>
                                        (case optNumArg (rest, 0.0) of
                                           Err e => VErr e
                                         | Ok fv =>
                                             (case optNumArg (case rest of _ :: t => t | [] => [], 0.0) of
                                                Err e => VErr e
                                              | Ok typRaw =>
                                                  let val typ = if Real.== (typRaw, 0.0) then 0.0 else 1.0
                                                  in
                                                    if Real.== (r, 0.0) then
                                                      if Real.== (nper, 0.0) then VErr ErrDiv0
                                                      else numResult (~(pv + fv) / nper)
                                                    else
                                                      case evalPower (1.0 + r, nper) of
                                                        VErr e => VErr e
                                                      | VNum pvif =>
                                                          let val denom = (1.0 + r * typ) * (pvif - 1.0)
                                                          in
                                                            if Real.== (denom, 0.0) then VErr ErrDiv0
                                                            else numResult (~(r * (fv + pv * pvif)) / denom)
                                                          end
                                                      | _ => VErr ErrNum
                                                  end)))))
                   | _ => VErr ErrValue)
              | "NPV" =>
                  (case args of
                     rateE :: (cfs as _ :: _) =>
                       (case coerceNum (ev rateE) of
                          Err e => VErr e
                        | Ok r =>
                            (case numNumsFromArgs cfs of
                               Err e => VErr e
                             | Ok xs =>
                                 if Real.== (r, ~1.0) then VErr ErrDiv0
                                 else
                                   let
                                     val base = 1.0 + r
                                     fun lp ([], _, acc) = numResult acc
                                       | lp (c :: cs, powAcc, acc) =
                                           let val d = powAcc * base
                                           in
                                             if not (Real.isFinite d) orelse Real.== (d, 0.0) then VErr ErrNum
                                             else lp (cs, d, acc + c / d)
                                           end
                                   in lp (xs, 1.0, 0.0) end))
                   | _ => VErr ErrValue)
              (* Info *)
              | "ISBLANK" => (case args of [a] => (case ev a of VEmpty => VBool true | _ => VBool false) | _ => VErr ErrValue)
              | "ISERROR" => (case args of [a] => (case ev a of VErr _ => VBool true | _ => VBool false) | _ => VErr ErrValue)
              | "ISERR" => (case args of [a] => (case ev a of VErr ErrNA => VBool false | VErr _ => VBool true | _ => VBool false) | _ => VErr ErrValue)
              | "ISNA" => (case args of [a] => (case ev a of VErr ErrNA => VBool true | _ => VBool false) | _ => VErr ErrValue)
              | "ERROR.TYPE" =>
                  (case args of
                     [a] =>
                       (case ev a of
                          VErr ErrNull => VNum 1.0
                        | VErr ErrDiv0 => VNum 2.0
                        | VErr ErrValue => VNum 3.0
                        | VErr ErrRef => VNum 4.0
                        | VErr ErrName => VNum 5.0
                        | VErr ErrNum => VNum 6.0
                        | VErr ErrNA => VNum 7.0
                        | VErr ErrGettingData => VNum 8.0
                        | _ => VErr ErrNA)
                   | _ => VErr ErrValue)
              | "ISNUMBER" => (case args of [a] => (case ev a of VNum _ => VBool true | _ => VBool false) | _ => VErr ErrValue)
              | "ISTEXT" => (case args of [a] => (case ev a of VStr _ => VBool true | _ => VBool false) | _ => VErr ErrValue)
              | "ISLOGICAL" => (case args of [a] => (case ev a of VBool _ => VBool true | _ => VBool false) | _ => VErr ErrValue)
              | "N" => (case args of [a] => (case ev a of VNum r => numResult r | VBool true => VNum 1.0 | VErr e => VErr e | _ => VNum 0.0) | _ => VErr ErrValue)
              | _ => VErr ErrName
            end
        in
          if depth > maxEvalDepth then VErr ErrRef
          else if !steps > maxEvalSteps then VErr ErrCalc
          else
          case e of
            ENum r => numResult r
          | EStr s => VStr s
          | EBool b => VBool b
          | EErr err => VErr err
          | EMissingArg => VEmpty
          | ERef ar => evArea ar
          | EName {sheet, name} =>
              let
                val key = Ascii.toUpper (Option.getOpt (sheet, "") ^ "!" ^ name)
              in
                if StringSet.member (visiting, key) then (cycleFlag := true; VErr ErrRef)
                else
                  case StringMap.find (!nameMemo, key) of
                    SOME v => v
                  | NONE =>
                      (case #resolveName env (sheet, name) of
                         SOME defE =>
                           let
                             val savedCycle = !cycleFlag
                             val () = cycleFlag := false
                             val res = evalRec (StringSet.add (visiting, key), depth + 1) defE
                             val wasCycle = !cycleFlag
                             val () = cycleFlag := (savedCycle orelse wasCycle)
                             val () = if not wasCycle then nameMemo := StringMap.insert (!nameMemo, key, res) else ()
                           in res end
                       | NONE => VErr ErrName)
              end
          | EArray rows => VArray (List.map (List.map ev) rows)
          | EUnary ("+", a) => (case coerceNum (ev a) of Ok r => numResult r | Err err => VErr err)
          | EUnary ("-", a) => (case coerceNum (ev a) of Ok r => numResult (~r) | Err err => VErr err)
          | EUnary ("@", a) =>
              (case ev a of
                 VArray ((x :: _) :: _) => x
               | other => other)
          | EUnary (_, a) => ev a
          | EPostfix ("%", a) => (case coerceNum (ev a) of Ok r => numResult (r / 100.0) | Err err => VErr err)
          | EPostfix (_, a) => ev a
          | EBinary (" ", _, _) =>
              (case resolveRectExpr (visiting, depth, e) of
                 Ok rect => evalRect rect
               | Err err => VErr err)
          | EBinary ("~", a, b) =>
              (case (ev a, ev b) of
                 (VErr e1, _) => VErr e1
               | (_, VErr e2) => VErr e2
               | (va, vb) => VArray [flattenValues [va, vb]])
          | EBinary ("&", a, b) =>
              (case (coerceStr (ev a), coerceStr (ev b)) of
                 (Ok sa, Ok sb) =>
                   if String.size sa + String.size sb > maxStringLen then VErr ErrValue
                   else VStr (sa ^ sb)
               | (Err e1, _) => VErr e1
               | (_, Err e2) => VErr e2)
          | EBinary (opS, a, b) =>
              if opS = "=" orelse opS = "<>" orelse opS = "<" orelse opS = "<=" orelse opS = ">" orelse opS = ">=" then
                (case compareVals (ev a, ev b) of
                   Err err => VErr err
                 | Ok ord =>
                     VBool (case opS of
                       "=" => ord = EQUAL
                     | "<>" => ord <> EQUAL
                     | "<" => ord = LESS
                     | "<=" => ord <> GREATER
                     | ">" => ord = GREATER
                     | ">=" => ord <> LESS
                     | _ => false))
              else
                (case (coerceNum (ev a), coerceNum (ev b)) of
                   (Ok x, Ok y) =>
                     (case opS of
                        "+" => numResult (x + y)
                      | "-" => numResult (x - y)
                      | "*" => numResult (x * y)
                      | "/" => if Real.== (y, 0.0) then VErr ErrDiv0 else numResult (x / y)
                      | "^" => evalPower (x, y)
                      | _ => VErr ErrValue)
                 | (Err e1, _) => VErr e1
                 | (_, Err e2) => VErr e2)
          | ECall (fnName, args) => evalCall (fnName, args)
        end
    in
      evalRec (StringSet.empty, 0) root
    end
end
