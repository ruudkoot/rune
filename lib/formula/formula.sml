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

  val odfDefaultEpoch : date_epoch =
    EpochNullDate (CivilDate.fromYmd {year = 1899, month = 12, day = 30})

  fun fail (off, msg) = raise FormulaError {offset = off, message = msg}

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
            Option.map ErrCode (Int.fromString (String.extract (u, 4, NONE)))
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
          if acc >= 1 andalso acc <= 16384 then SOME (acc - 1) else NONE
        else
          let val c = Char.toUpper (String.sub (s, i))
          in
            if c >= #"A" andalso c <= #"Z" then
              lp (i + 1, acc * 26 + (Char.ord c - Char.ord #"A" + 1))
            else NONE
          end
    in if n = 0 orelse n > 3 then NONE else lp (0, 0) end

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
              Int.fromString (String.substring (s, i2, i3 - i2))) of
          (SOME c, SOME r) =>
            if r >= 1 andalso r <= 1048576 then SOME {col = c, row = r - 1, colAbs = colAbs, rowAbs = rowAbs}
            else NONE
        | _ => NONE
    end

  fun formatA1 ({col, row, colAbs, rowAbs} : cell_ref) : string =
    (if colAbs then "$" else "") ^ colToLetters col ^ (if rowAbs then "$" else "") ^ Int.toString (row + 1)

  fun parseR1C1 {baseRow : int, baseCol : int} (raw : string) : cell_ref option =
    let
      val s = Ascii.toUpper (Ascii.trim raw)
      val n = String.size s
      fun parsePart (i, base) =
        if i >= n then SOME (base, false, i)
        else if String.sub (s, i) = #"[" then
          let
            fun fEnd j = if j >= n then ~1 else if String.sub (s, j) = #"]" then j else fEnd (j + 1)
            val e = fEnd (i + 1)
          in
            if e < 0 then NONE
            else
              let val numStr = String.map (fn #"-" => #"~" | c => c) (String.substring (s, i + 1, e - i - 1))
              in Option.map (fn d => (base + d, false, e + 1)) (Int.fromString numStr) end
          end
        else
          let
            fun fDig j = if j < n andalso Char.isDigit (String.sub (s, j)) then fDig (j + 1) else j
            val e = fDig i
          in
            if e = i then SOME (base, false, i)
            else Option.map (fn v => (v - 1, true, e)) (Int.fromString (String.substring (s, i, e - i)))
          end
    in
      if n >= 2 andalso String.sub (s, 0) = #"R" then
        case parsePart (1, baseRow) of
          SOME (r, rAbs, i1) =>
            if i1 < n andalso String.sub (s, i1) = #"C" then
              (case parsePart (i1 + 1, baseCol) of
                 SOME (c, cAbs, i2) =>
                   if i2 = n andalso r >= 0 andalso c >= 0 then SOME {row = r, col = c, rowAbs = rAbs, colAbs = cAbs}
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
          let val d = v - base
          in if d = 0 then "" else if d < 0 then "[-" ^ Int.toString (~d) ^ "]" else "[" ^ Int.toString d ^ "]" end
    in "R" ^ fmt (rowAbs, row, baseRow) ^ "C" ^ fmt (colAbs, col, baseCol) end

  (* ---- OpenFormula bracketed reference parser ---- *)

  fun parseOdfCoord (s : string, off : int) : string option * bool * cell_ref =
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
                val afterDot = if afterQ < n andalso (String.sub (s, afterQ) = #"." orelse String.sub (s, afterQ) = #"!") then afterQ + 1 else afterQ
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
      val a1Str = String.extract (s, colStart, NONE)
    in
      case parseA1 a1Str of
        SOME c => (sheetOpt, sheetAbs, c)
      | NONE => fail (off, "invalid OpenFormula cell reference '" ^ s ^ "'")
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
          let val (sh, sAbs, c) = parseOdfCoord (inner, off)
          in SingleCell {sheet = sh, sheetAbs = sAbs, endSheet = NONE, cell = c} end
      | SOME ci =>
          let
            val p1 = String.substring (inner, 0, ci)
            val p2 = String.extract (inner, ci + 1, NONE)
            val (sh1, sAbs1, c1) = parseOdfCoord (p1, off)
            val (sh2, _, c2) = parseOdfCoord (p2, off + ci + 1)
            val endSh = case sh2 of SOME s => if SOME s = sh1 then NONE else SOME s | NONE => NONE
          in CellRange {sheet = sh1, sheetAbs = sAbs1, endSheet = endSh, topLeft = c1, bottomRight = c2} end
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

  fun lexFormula (dl : dialect, rawSrc : string) : (tok * int) list =
    let
      val src =
        case dl of
          OpenFormula =>
            let
              val s0 = Ascii.trim rawSrc
              val s1 = if String.isPrefix "of:" s0 then String.extract (s0, 3, NONE) else s0
            in if String.size s1 > 0 andalso String.sub (s1, 0) = #"=" then String.extract (s1, 1, NONE) else s1 end
        | ExcelA1 =>
            let val s0 = Ascii.trim rawSrc
            in if String.size s0 > 0 andalso String.sub (s0, 0) = #"=" then String.extract (s0, 1, NONE) else s0 end
      val n = String.size src
      val toksRev = ref ([] : (tok * int) list)
      fun push t off = toksRev := (t, off) :: !toksRev

      fun isIdentChar c = Char.isAlphaNum c orelse c = #"_" orelse c = #"." orelse c = #"$"

      fun lp i =
        if i >= n then push TEof n
        else
          let val c = String.sub (src, i)
          in
            if Char.isSpace c then lp (i + 1)
            else if c = #"\"" then
              let
                val buf = CharBuf.new 32
                fun rd j =
                  if j >= n then fail (i, "unterminated string literal in formula")
                  else if String.sub (src, j) = #"\"" then
                    if j + 1 < n andalso String.sub (src, j + 1) = #"\"" then
                      (CharBuf.pushChar (buf, #"\""); rd (j + 2))
                    else (push (TStr (CharBuf.toString buf)) i; lp (j + 1))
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
                    else (push (TQuoted (CharBuf.toString buf)) i; lp (j + 1))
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
                   in push (TOdfRef (parseOdfBracketRef (inner, i))) i; lp (jEnd + 1) end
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
                   in push (TStruct (String.substring (src, i, e - i))) i; lp e end)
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
                  SOME err => (push (TErr err) i; lp e)
                | NONE => (push (TOp "#") i; lp (i + 1))
              end
            else if Char.isDigit c orelse (c = #"." andalso i + 1 < n andalso Char.isDigit (String.sub (src, i + 1))) then
              let
                fun rdInt j = if j < n andalso Char.isDigit (String.sub (src, j)) then rdInt (j + 1) else j
                val j1 = rdInt i
                val j2 = if j1 < n andalso String.sub (src, j1) = #"." then rdInt (j1 + 1) else j1
                val j3 =
                  if j2 < n andalso (String.sub (src, j2) = #"e" orelse String.sub (src, j2) = #"E") then
                    let val k = if j2 + 1 < n andalso (String.sub (src, j2 + 1) = #"+" orelse String.sub (src, j2 + 1) = #"-") then j2 + 2 else j2 + 1
                    in rdInt k end
                  else j2
                val numStr = String.map (fn #"-" => #"~" | ch => ch) (String.substring (src, i, j3 - i))
              in
                case Real.fromString numStr of
                  SOME r => (push (TNum r) i; lp j3)
                | NONE => fail (i, "invalid numeric literal '" ^ numStr ^ "'")
              end
            else if c = #"(" then (push TLParen i; lp (i + 1))
            else if c = #")" then (push TRParen i; lp (i + 1))
            else if c = #"{" then (push TLBrace i; lp (i + 1))
            else if c = #"}" then (push TRBrace i; lp (i + 1))
            else if c = #"|" then (push TPipe i; lp (i + 1))
            else if i + 1 < n andalso (String.substring (src, i, 2) = "<>" orelse String.substring (src, i, 2) = "<=" orelse String.substring (src, i, 2) = ">=") then
              (push (TOp (String.substring (src, i, 2))) i; lp (i + 2))
            else if c = #"+" orelse c = #"-" orelse c = #"*" orelse c = #"/" orelse c = #"^"
                    orelse c = #"&" orelse c = #"=" orelse c = #"<" orelse c = #">"
                    orelse c = #":" orelse c = #"," orelse c = #";" orelse c = #"!"
                    orelse c = #"%" orelse c = #"@" orelse c = #"~" then
              (push (TOp (String.str c)) i; lp (i + 1))
            else if isIdentChar c then
              let
                fun rd j = if j < n andalso isIdentChar (String.sub (src, j)) then rd (j + 1) else j
                val e = rd (i + 1)
              in push (TIdent (String.substring (src, i, e - i))) i; lp e end
            else fail (i, "unexpected character '" ^ String.str c ^ "' in formula")
          end
      val () = lp 0
    in List.rev (!toksRev) end

  val maxParseDepth : int = 256
  val maxEvalDepth : int = 256

  fun parse (dl : dialect) (src : string) : expr =
    let
      val ts = Vector.fromList (lexFormula (dl, src))
      val pos = ref 0
      fun peek () = Vector.sub (ts, !pos)
      fun peekAt k = if !pos + k < Vector.length ts then Vector.sub (ts, !pos + k) else (TEof, String.size src)
      fun bump () = let val t = peek () in (case #1 t of TEof => () | _ => pos := !pos + 1); t end
      fun enterDepth (d, off) =
        if d > maxParseDepth then
          fail (off, "formula nesting depth exceeds limit (" ^ Int.toString maxParseDepth ^ ")")
        else ()

      fun isArgSep t =
        case (dl, t) of
          (ExcelA1, TOp ",") => true
        | (OpenFormula, TOp ";") => true
        | _ => false

      fun parseExpr d = parseCompare d

      and parseCompare d =
        let
          fun lp lhs =
            case #1 (peek ()) of
              TOp opStr =>
                if opStr = "=" orelse opStr = "<>" orelse opStr = "<" orelse opStr = "<=" orelse opStr = ">" orelse opStr = ">=" then
                  (ignore (bump ()); lp (EBinary (opStr, lhs, parseConcat d)))
                else lhs
            | _ => lhs
        in lp (parseConcat d) end

      and parseConcat d =
        let
          fun lp lhs =
            case #1 (peek ()) of
              TOp "&" => (ignore (bump ()); lp (EBinary ("&", lhs, parseAdd d)))
            | _ => lhs
        in lp (parseAdd d) end

      and parseAdd d =
        let
          fun lp lhs =
            case #1 (peek ()) of
              TOp "+" => (ignore (bump ()); lp (EBinary ("+", lhs, parseMul d)))
            | TOp "-" => (ignore (bump ()); lp (EBinary ("-", lhs, parseMul d)))
            | _ => lhs
        in lp (parseMul d) end

      and parseMul d =
        let
          fun lp lhs =
            case #1 (peek ()) of
              TOp "*" => (ignore (bump ()); lp (EBinary ("*", lhs, parsePow d)))
            | TOp "/" => (ignore (bump ()); lp (EBinary ("/", lhs, parsePow d)))
            | _ => lhs
        in lp (parsePow d) end

      and parsePow d =
        let
          val lhs = parseUnary d
        in
          case peek () of
            (TOp "^", off) => (ignore (bump ()); enterDepth (d + 1, off); EBinary ("^", lhs, parsePow (d + 1)))
          | _ => lhs
        end

      and parseUnary d =
        case peek () of
          (TOp "+", off) => (ignore (bump ()); enterDepth (d + 1, off); EUnary ("+", parseUnary (d + 1)))
        | (TOp "-", off) => (ignore (bump ()); enterDepth (d + 1, off); EUnary ("-", parseUnary (d + 1)))
        | (TOp "@", off) => (ignore (bump ()); enterDepth (d + 1, off); EUnary ("@", parseUnary (d + 1)))
        | _ => parsePostfix d

      and parsePostfix d =
        let
          fun lp e =
            case #1 (peek ()) of
              TOp "%" => (ignore (bump ()); lp (EPostfix ("%", e)))
            | TOp "#" => (ignore (bump ()); lp (EPostfix ("#", e)))
            | _ => e
        in lp (parseRange d) end

      and parseRange d =
        let
          val lhs = parsePrimary d
        in
          case #1 (peek ()) of
            TOp ":" =>
              let
                val () = ignore (bump ())
                val rhs = parsePrimary d
              in
                case (lhs, rhs) of
                  (ERef (SingleCell {sheet, sheetAbs, endSheet, cell = c1}), ERef (SingleCell {cell = c2, ...})) =>
                    ERef (CellRange {sheet = sheet, sheetAbs = sheetAbs, endSheet = endSheet, topLeft = c1, bottomRight = c2})
                | _ => EBinary (":", lhs, rhs)
              end
          | _ => lhs
        end

      and parseRefOrName (sheetOpt : string option, endSheetOpt : string option, raw : string, off : int, d : int) : expr =
        case #1 (peek ()) of
          TLParen =>
            let
              val () = ignore (bump ())
              val () = enterDepth (d + 1, off)
              val args = parseArgList (d + 1)
              val up = Ascii.toUpper raw
            in
              if dl = OpenFormula andalso up = "TRUE" andalso List.null args then EBool true
              else if dl = OpenFormula andalso up = "FALSE" andalso List.null args then EBool false
              else ECall (if dl = OpenFormula then up else raw, args)
            end
        | TStruct spec =>
            (ignore (bump ()); ERef (StructRef {table = SOME raw, spec = spec}))
        | _ =>
            let val up = Ascii.toUpper raw
            in
              if sheetOpt = NONE andalso up = "TRUE" then EBool true
              else if sheetOpt = NONE andalso up = "FALSE" then EBool false
              else
                case parseA1 raw of
                  SOME c => ERef (SingleCell {sheet = sheetOpt, sheetAbs = false, endSheet = endSheetOpt, cell = c})
                | NONE =>
                    (case #1 (peek ()) of
                       TOp ":" =>
                         let
                           val (abs1, colS1) = if String.size raw > 0 andalso String.sub (raw, 0) = #"$" then (true, String.extract (raw, 1, NONE)) else (false, raw)
                         in
                           case lettersToCol colS1 of
                             SOME c1 =>
                               (case #1 (peekAt 1) of
                                  TIdent r2 =>
                                    let val (abs2, colS2) = if String.size r2 > 0 andalso String.sub (r2, 0) = #"$" then (true, String.extract (r2, 1, NONE)) else (false, r2)
                                    in
                                      case lettersToCol colS2 of
                                        SOME c2 => (ignore (bump ()); ignore (bump ()); ERef (ColRange {sheet = sheetOpt, col1 = c1, abs1 = abs1, col2 = c2, abs2 = abs2}))
                                      | NONE => EName {sheet = sheetOpt, name = raw}
                                    end
                                | _ => EName {sheet = sheetOpt, name = raw})
                           | NONE => EName {sheet = sheetOpt, name = raw}
                         end
                     | _ => EName {sheet = sheetOpt, name = raw})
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
                    (TRParen, _) => (ignore (bump ()); List.rev (arg :: acc))
                  | (t, off) =>
                      if isArgSep t then (ignore (bump ()); lp (arg :: acc))
                      else fail (off, "expected argument separator or ')' in argument list")
                end
            in lp [] end

      and parsePrimary (d : int) : expr =
        case bump () of
          (TNum r, _) => ENum r
        | (TStr s, _) => EStr s
        | (TErr e, _) => EErr e
        | (TOdfRef ar, _) => ERef ar
        | (TStruct spec, _) => ERef (StructRef {table = NONE, spec = spec})
        | (TLParen, off) =>
            let
              val () = enterDepth (d + 1, off)
              val e = parseExpr (d + 1)
              val () = case bump () of (TRParen, _) => () | (_, off2) => fail (off2, "missing closing ')'")
            in e end
        | (TLBrace, off) =>
            let val () = enterDepth (d + 1, off)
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
                          (TOp ";", _) => (ignore (bump ()); parseRows (row :: rowsAcc))
                        | (TRBrace, _) => (ignore (bump ()); EArray (List.rev (row :: rowsAcc)))
                        | (_, off2) => fail (off2, "expected ',' ';' or '}' in array constant")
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
                          (TPipe, _) => (ignore (bump ()); parseRows (row :: rowsAcc))
                        | (TRBrace, _) => (ignore (bump ()); EArray (List.rev (row :: rowsAcc)))
                        | (_, off2) => fail (off2, "expected '|' or '}' in OpenFormula array constant")
                      end
                  in parseRows [] end
            end
        | (TQuoted sh, off) =>
            (case #1 (peek ()) of
               TOp "!" =>
                 (ignore (bump ());
                  case bump () of
                    (TIdent id, off2) => parseRefOrName (SOME sh, NONE, id, off2, d)
                  | (TErr e, _) => EErr e
                  | (_, off2) => fail (off2, "expected reference after '!'"))
             | TOp ":" =>
                 (ignore (bump ());
                  case bump () of
                    (TQuoted sh2, _) =>
                      (case bump () of
                         (TOp "!", _) =>
                           (case bump () of
                              (TIdent id, off2) => parseRefOrName (SOME sh, SOME sh2, id, off2, d)
                            | (_, off2) => fail (off2, "expected reference after 3D sheet range"))
                       | (_, off2) => fail (off2, "expected '!' after 3D sheet range"))
                  | (TIdent sh2, _) =>
                      (case bump () of
                         (TOp "!", _) =>
                           (case bump () of
                              (TIdent id, off2) => parseRefOrName (SOME sh, SOME sh2, id, off2, d)
                            | (_, off2) => fail (off2, "expected reference after 3D sheet range"))
                       | (_, off2) => fail (off2, "expected '!' after 3D sheet range"))
                  | (_, off2) => fail (off2, "expected end sheet name after ':'"))
             | _ => fail (off, "expected '!' after quoted sheet name '" ^ sh ^ "'"))
        | (TIdent id, off) =>
            (case #1 (peek ()) of
               TOp "!" =>
                 (ignore (bump ());
                  case bump () of
                    (TIdent id2, off2) => parseRefOrName (SOME id, NONE, id2, off2, d)
                  | (TErr e, _) => EErr e
                  | (_, off2) => fail (off2, "expected reference after '" ^ id ^ "!'"))
             | TOp ":" =>
                 (case (#1 (peekAt 1), #1 (peekAt 2)) of
                    (TIdent sh2, TOp "!") =>
                      (ignore (bump ()); ignore (bump ()); ignore (bump ());
                       case bump () of
                         (TIdent id2, off2) => parseRefOrName (SOME id, SOME sh2, id2, off2, d)
                       | (_, off2) => fail (off2, "expected cell after 3D sheet range"))
                  | _ => parseRefOrName (NONE, NONE, id, off, d))
             | _ => parseRefOrName (NONE, NONE, id, off, d))
        | (_, off) => fail (off, "unexpected token in formula")

      val e = parseExpr 0
      val () = case peek () of (TEof, _) => () | (_, off) => fail (off, "unexpected trailing token in formula")
    in e end

  (* ---- Serialization, shifting & reference extraction ---- *)

  fun quoteSheetName (s : string) : string =
    if String.size s > 0 andalso not (CharVector.exists (fn c => not (Char.isAlphaNum c orelse c = #"_")) s) then s
    else "'" ^ String.translate (fn #"'" => "''" | c => String.str c) s ^ "'"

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

  fun fmtNum r = String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 15)) r)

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
        | go (EBinary (opS, a, b)) = wrapChild a ^ opS ^ wrapChild b
        | go (EPostfix (opS, a)) = wrapChild a ^ opS
        | go (ECall (fnName, args)) = fnName ^ "(" ^ String.concatWith argSep (List.map go args) ^ ")"
        | go EMissingArg = ""
      and wrapChild (x as EBinary _) = "(" ^ go x ^ ")"
        | wrapChild x = go x
    in go e end

  fun toString (dl : dialect) (e : expr) : string =
    case dl of
      ExcelA1 => toStringBody ExcelA1 e
    | OpenFormula => "of:=" ^ toStringBody OpenFormula e

  fun shiftCell ({dRow, dCol} : {dRow : int, dCol : int}) ({col, row, colAbs, rowAbs} : cell_ref) : cell_ref = {
    col = if colAbs then col else Int.max (0, col + dCol),
    row = if rowAbs then row else Int.max (0, row + dRow),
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
        ERef (ColRange {sheet = sheet, col1 = if abs1 then col1 else Int.max (0, col1 + #dCol d), abs1 = abs1,
                        col2 = if abs2 then col2 else Int.max (0, col2 + #dCol d), abs2 = abs2})
    | ERef (RowRange {sheet, row1, abs1, row2, abs2}) =>
        ERef (RowRange {sheet = sheet, row1 = if abs1 then row1 else Int.max (0, row1 + #dRow d), abs1 = abs1,
                        row2 = if abs2 then row2 else Int.max (0, row2 + #dRow d), abs2 = abs2})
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

  (* ---- Pure-SML Evaluator ---- *)

  datatype 'a res = Ok of 'a | Err of formula_error

  fun coerceNum (v : value) : real res =
    case v of
      VNum r => Ok r
    | VEmpty => Ok 0.0
    | VBool true => Ok 1.0
    | VBool false => Ok 0.0
    | VStr s =>
        (case Real.fromString (String.map (fn #"-" => #"~" | c => c) (Ascii.trim s)) of
           SOME r => Ok r
         | NONE => Err ErrValue)
    | VErr e => Err e
    | VArray ((x :: _) :: _) => coerceNum x
    | VArray _ => Err ErrValue

  fun coerceStr (v : value) : string res =
    case v of
      VStr s => Ok s
    | VEmpty => Ok ""
    | VNum r => Ok (fmtNum r)
    | VBool true => Ok "TRUE"
    | VBool false => Ok "FALSE"
    | VErr e => Err e
    | VArray ((x :: _) :: _) => coerceStr x
    | VArray _ => Err ErrValue

  fun coerceBool (v : value) : bool res =
    case v of
      VBool b => Ok b
    | VEmpty => Ok false
    | VNum r => Ok (not (Real.== (r, 0.0)))
    | VStr s =>
        let val u = Ascii.toUpper (Ascii.trim s)
        in if u = "TRUE" then Ok true else if u = "FALSE" then Ok false else Err ErrValue end
    | VErr e => Err e
    | VArray ((x :: _) :: _) => coerceBool x
    | VArray _ => Err ErrValue

  fun flattenValues (vs : value list) : value list =
    List.concat (List.map (fn VArray rows => List.concat rows | v => [v]) vs)

  fun compareVals (a : value, b : value) : order res =
    case (a, b) of
      (VErr e, _) => Err e
    | (_, VErr e) => Err e
    | (VEmpty, VEmpty) => Ok EQUAL
    | (VEmpty, VNum r) => Ok (Real.compare (0.0, r))
    | (VNum r, VEmpty) => Ok (Real.compare (r, 0.0))
    | (VEmpty, VStr s) => Ok (String.compare ("", s))
    | (VStr s, VEmpty) => Ok (String.compare (s, ""))
    | (VEmpty, VBool f) => Ok (if f then LESS else EQUAL)
    | (VBool f, VEmpty) => Ok (if f then GREATER else EQUAL)
    | (VNum x, VNum y) => Ok (Real.compare (x, y))
    | (VStr x, VStr y) => Ok (String.compare (Ascii.toLower x, Ascii.toLower y))
    | (VBool x, VBool y) => Ok (if x = y then EQUAL else if x then GREATER else LESS)
    | (VNum _, VStr _) => Ok LESS
    | (VStr _, VNum _) => Ok GREATER
    | (VBool _, _) => Ok GREATER
    | (_, VBool _) => Ok LESS
    | (VArray ((x :: _) :: _), y) => compareVals (x, y)
    | (x, VArray ((y :: _) :: _)) => compareVals (x, y)
    | _ => Err ErrValue

  fun excelRound (x : real, digits : int) : real =
    let
      val factor = Math.pow (10.0, Real.fromInt digits)
      val scaled = x * factor
      val r =
        if scaled >= 0.0 then Real.realFloor (scaled + 0.5)
        else ~(Real.realFloor (~scaled + 0.5))
    in r / factor end

  fun matchCriteria (crit : value, cell : value) : bool =
    case crit of
      VStr cs =>
        let
          fun cmpNum (opK, numS) =
            case (Real.fromString (String.map (fn #"-" => #"~" | c => c) (Ascii.trim numS)), cell) of
              (SOME rhs, VNum lhs) =>
                (case opK of "<=" => lhs <= rhs | ">=" => lhs >= rhs | "<>" => not (Real.== (lhs, rhs))
                           | "<" => lhs < rhs | ">" => lhs > rhs | "=" => Real.== (lhs, rhs) | _ => false)
            | _ => false
        in
          if String.isPrefix "<=" cs then cmpNum ("<=", String.extract (cs, 2, NONE))
          else if String.isPrefix ">=" cs then cmpNum (">=", String.extract (cs, 2, NONE))
          else if String.isPrefix "<>" cs then cmpNum ("<>", String.extract (cs, 2, NONE))
          else if String.isPrefix "<" cs then cmpNum ("<", String.extract (cs, 1, NONE))
          else if String.isPrefix ">" cs then cmpNum (">", String.extract (cs, 1, NONE))
          else if String.isPrefix "=" cs then
            let val rest = String.extract (cs, 1, NONE)
            in
              case cell of
                VStr s => Ascii.toLower s = Ascii.toLower rest
              | VNum r => (case Real.fromString (String.map (fn #"-" => #"~" | c => c) rest) of SOME x => Real.== (r, x) | NONE => false)
              | VEmpty => size rest = 0
              | _ => false
            end
          else
            case cell of
              VStr s => Ascii.toLower s = Ascii.toLower cs
            | VNum r => (case Real.fromString (String.map (fn #"-" => #"~" | c => c) cs) of SOME x => Real.== (r, x) | NONE => false)
            | _ => false
        end
    | _ => (case compareVals (cell, crit) of Ok EQUAL => true | _ => false)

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

  fun formatTextBasic (r : real, fmt : string) : string =
    let
      val f = Ascii.trim fmt
      val isPct = String.isSuffix "%" f
      val v = if isPct then r * 100.0 else r
      val core = if isPct then String.substring (f, 0, String.size f - 1) else f
      fun countDecimals s =
        let val n = String.size s
            fun findDot i = if i >= n then ~1 else if String.sub (s, i) = #"." then i else findDot (i + 1)
            val d = findDot 0
        in if d < 0 then NONE else SOME (n - d - 1) end
      val sOut =
        case countDecimals core of
          SOME decs =>
            if decs >= 0 andalso decs <= 12 then
              String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.FIX (SOME decs)) v)
            else fmtNum v
        | NONE =>
            if core = "0" orelse core = "#,##0" then
              String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.FIX (SOME 0)) v)
            else fmtNum v
    in if isPct then sOut ^ "%" else sOut end

  fun evalRec (visiting : string list, depth : int) (env : eval_env) (e : expr) : value =
    let
      fun ev x = evalRec (visiting, depth + 1) env x

      fun evArea ar =
        case ar of
          SingleCell {sheet, cell, ...} =>
            #resolveCell env (Option.getOpt (sheet, #currentSheet env), #row cell, #col cell)
        | CellRange {sheet, topLeft, bottomRight, ...} =>
            let
              val sh = Option.getOpt (sheet, #currentSheet env)
              val r0 = Int.min (#row topLeft, #row bottomRight)
              val r1 = Int.max (#row topLeft, #row bottomRight)
              val c0 = Int.min (#col topLeft, #col bottomRight)
              val c1 = Int.max (#col topLeft, #col bottomRight)
              val z1 = IntInf.fromInt 1
              val rowsInf = IntInf.+ (IntInf.- (IntInf.fromInt r1, IntInf.fromInt r0), z1)
              val colsInf = IntInf.+ (IntInf.- (IntInf.fromInt c1, IntInf.fromInt c0), z1)
              val maxCells = IntInf.fromInt 200000
            in
              if r0 < 0 orelse c0 < 0 orelse IntInf.> (IntInf.* (rowsInf, colsInf), maxCells) then VErr ErrNum
              else
                VArray (List.tabulate (r1 - r0 + 1, fn dr =>
                  List.tabulate (c1 - c0 + 1, fn dc => #resolveCell env (sh, r0 + dr, c0 + dc))))
            end
        | StructRef {table, spec} => Option.getOpt (#resolveStructRef env (table, spec), VErr ErrRef)
        | _ => VErr ErrRef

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
                         | scanCells (VNum r :: cs, a) = scanCells (cs, r :: a)
                         | scanCells (_ :: cs, a) = scanCells (cs, a)
                     in
                       case scanCells (List.concat rows, acc) of
                         Ok a' => collect (rest, a')
                       | Err err => Err err
                     end
                 | VEmpty => collect (rest, acc)
                 | other =>
                     (case coerceNum other of
                        Ok r => collect (rest, r :: acc)
                      | Err err => Err err))
        in collect (args, []) end

      fun evalCall (rawName : string, args : expr list) : value =
        let val fnName = stripFnPrefix rawName
        in
          case fnName of
            (* Short-circuiting logic *)
            "IF" =>
              (case args of
                 [condE, thenE] =>
                   (case coerceBool (ev condE) of Ok true => ev thenE | Ok false => VBool false | Err e => VErr e)
               | [condE, thenE, elseE] =>
                   (case coerceBool (ev condE) of Ok true => ev thenE | Ok false => ev elseE | Err e => VErr e)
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
              in step args end
          | "SWITCH" =>
              (case args of
                 targetE :: rest =>
                   let
                     val tv = ev targetE
                     fun step [] = VErr ErrNA
                       | step [defE] = ev defE
                       | step (candE :: resE :: rs) =
                           (case compareVals (tv, ev candE) of
                              Ok EQUAL => ev resE
                            | Ok _ => step rs
                            | Err e => VErr e)
                   in step rest end
               | [] => VErr ErrValue)
          | "TRUE" => VBool true
          | "FALSE" => VBool false
          | "NA" => VErr ErrNA
          | "NOT" => (case args of [a] => (case coerceBool (ev a) of Ok b => VBool (not b) | Err e => VErr e) | _ => VErr ErrValue)
          | "AND" =>
              let
                val vs = flattenValues (List.map ev args)
                fun lp ([], saw, acc) = if not saw then VErr ErrValue else VBool acc
                  | lp (VErr e :: _, _, _) = VErr e
                  | lp (VBool b :: rs, _, acc) = lp (rs, true, acc andalso b)
                  | lp (VNum r :: rs, _, acc) = lp (rs, true, acc andalso not (Real.== (r, 0.0)))
                  | lp (_ :: rs, saw, acc) = lp (rs, saw, acc)
              in lp (vs, false, true) end
          | "OR" =>
              let
                val vs = flattenValues (List.map ev args)
                fun lp ([], saw, acc) = if not saw then VErr ErrValue else VBool acc
                  | lp (VErr e :: _, _, _) = VErr e
                  | lp (VBool b :: rs, _, acc) = lp (rs, true, acc orelse b)
                  | lp (VNum r :: rs, _, acc) = lp (rs, true, acc orelse not (Real.== (r, 0.0)))
                  | lp (_ :: rs, saw, acc) = lp (rs, saw, acc)
              in lp (vs, false, false) end
          | "XOR" =>
              let
                val vs = flattenValues (List.map ev args)
                fun lp ([], saw, acc) = if not saw then VErr ErrValue else VBool acc
                  | lp (VErr e :: _, _, _) = VErr e
                  | lp (VBool b :: rs, _, acc) = lp (rs, true, acc <> b)
                  | lp (VNum r :: rs, _, acc) = lp (rs, true, acc <> (not (Real.== (r, 0.0))))
                  | lp (_ :: rs, saw, acc) = lp (rs, saw, acc)
              in lp (vs, false, false) end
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
          | "SUM" => (case numNumsFromArgs args of Ok ns => VNum (List.foldl op+ 0.0 ns) | Err e => VErr e)
          | "PRODUCT" => (case numNumsFromArgs args of Ok [] => VNum 0.0 | Ok ns => VNum (List.foldl op* 1.0 ns) | Err e => VErr e)
          | "AVERAGE" =>
              (case numNumsFromArgs args of
                 Ok [] => VErr ErrDiv0
               | Ok ns => VNum (List.foldl op+ 0.0 ns / Real.fromInt (length ns))
               | Err e => VErr e)
          | "COUNT" => (case numNumsFromArgs args of Ok ns => VNum (Real.fromInt (length ns)) | Err e => VErr e)
          | "COUNTA" =>
              let val vs = flattenValues (List.map ev args)
              in VNum (Real.fromInt (length (List.filter (fn VEmpty => false | _ => true) vs))) end
          | "COUNTBLANK" =>
              let val vs = flattenValues (List.map ev args)
              in VNum (Real.fromInt (length (List.filter (fn VEmpty => true | VStr "" => true | _ => false) vs))) end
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
                      else VNum ((Vector.sub (sorted, n div 2 - 1) + Vector.sub (sorted, n div 2)) / 2.0) end
               | Err e => VErr e)
          | "STDEV" =>
              (case numNumsFromArgs args of
                 Ok ns => if length ns < 2 then VErr ErrDiv0 else VNum (#sd (Stats.summarize (Vector.fromList ns)))
               | Err e => VErr e)
          | "STDEV.S" => evalCall ("STDEV", args)
          | "STDEVP" =>
              (case numNumsFromArgs args of
                 Ok [] => VErr ErrDiv0
               | Ok ns =>
                   let val n = Real.fromInt (length ns)
                       val m = List.foldl op+ 0.0 ns / n
                       val ss = List.foldl (fn (x, a) => a + (x - m) * (x - m)) 0.0 ns
                   in VNum (Math.sqrt (ss / n)) end
               | Err e => VErr e)
          | "STDEV.P" => evalCall ("STDEVP", args)
          | "VAR" =>
              (case numNumsFromArgs args of
                 Ok ns => if length ns < 2 then VErr ErrDiv0 else VNum (#variance (Stats.summarize (Vector.fromList ns)))
               | Err e => VErr e)
          | "VAR.S" => evalCall ("VAR", args)
          | "SUMIF" =>
              (case args of
                 rangeE :: critE :: rest =>
                   let
                     val rng = flattenValues [ev rangeE]
                     val crit = ev critE
                     val sumRng = case rest of sr :: _ => flattenValues [ev sr] | [] => rng
                     fun lp ([], _, acc) = VNum acc
                       | lp (_, [], acc) = VNum acc
                       | lp (r :: rs, s :: ss, acc) =
                           if matchCriteria (crit, r) then
                             case s of VNum x => lp (rs, ss, acc + x) | _ => lp (rs, ss, acc)
                           else lp (rs, ss, acc)
                   in lp (rng, sumRng, 0.0) end
               | _ => VErr ErrValue)
          | "COUNTIF" =>
              (case args of
                 [rangeE, critE] =>
                   let val rng = flattenValues [ev rangeE]
                       val crit = ev critE
                   in VNum (Real.fromInt (length (List.filter (fn c => matchCriteria (crit, c)) rng))) end
               | _ => VErr ErrValue)
          | "SUMPRODUCT" =>
              let val vecs = List.map (fn a => flattenValues [ev a]) args
              in
                case vecs of
                  [] => VErr ErrValue
                | v0 :: rest =>
                    let val n = length v0
                    in
                      if not (List.all (fn v => length v = n) rest) then VErr ErrValue
                      else
                        let
                          fun at i =
                            List.foldl (fn (v, acc) =>
                              case (acc, List.nth (v, i)) of
                                (Err e, _) => Err e
                              | (_, VErr e) => Err e
                              | (Ok p, VNum r) => Ok (p * r)
                              | (Ok _, _) => Ok 0.0) (Ok 1.0) vecs
                          fun sumLoop (i, acc) =
                            if i >= n then VNum acc
                            else case at i of Ok p => sumLoop (i + 1, acc + p) | Err e => VErr e
                        in sumLoop (0, 0.0) end
                    end
              end
          (* Math & Trig *)
          | "ABS" => (case args of [a] => (case coerceNum (ev a) of Ok r => VNum (Real.abs r) | Err e => VErr e) | _ => VErr ErrValue)
          | "SIGN" => (case args of [a] => (case coerceNum (ev a) of Ok r => VNum (if r > 0.0 then 1.0 else if r < 0.0 then ~1.0 else 0.0) | Err e => VErr e) | _ => VErr ErrValue)
          | "INT" => (case args of [a] => (case coerceNum (ev a) of Ok r => VNum (Real.realFloor r) | Err e => VErr e) | _ => VErr ErrValue)
          | "TRUNC" =>
              (case args of
                 [a] => (case coerceNum (ev a) of Ok r => VNum (Real.realTrunc r) | Err e => VErr e)
               | [a, d] =>
                   (case (coerceNum (ev a), coerceNum (ev d)) of
                      (Ok r, Ok n) =>
                        (case safeTrunc n of
                           SOME di => let val f = Math.pow (10.0, Real.fromInt di) in VNum (Real.realTrunc (r * f) / f) end
                         | NONE => VErr ErrNum)
                    | (Err e, _) => VErr e | (_, Err e) => VErr e)
               | _ => VErr ErrValue)
          | "ROUND" =>
              (case args of
                 [a] => (case coerceNum (ev a) of Ok r => VNum (excelRound (r, 0)) | Err e => VErr e)
               | [a, d] =>
                   (case (coerceNum (ev a), coerceNum (ev d)) of
                      (Ok r, Ok n) =>
                        (case safeTrunc n of
                           SOME di => VNum (excelRound (r, di))
                         | NONE => VErr ErrNum)
                    | (Err e, _) => VErr e | (_, Err e) => VErr e)
               | _ => VErr ErrValue)
          | "ROUNDUP" =>
              (case args of
                 [a, d] =>
                   (case (coerceNum (ev a), coerceNum (ev d)) of
                      (Ok r, Ok n) =>
                        (case safeTrunc n of
                           SOME di =>
                             let val f = Math.pow (10.0, Real.fromInt di)
                                 val s = r * f
                                 val u = if s >= 0.0 then Real.realCeil s else ~(Real.realCeil (~s))
                             in VNum (u / f) end
                         | NONE => VErr ErrNum)
                    | (Err e, _) => VErr e | (_, Err e) => VErr e)
               | _ => VErr ErrValue)
          | "ROUNDDOWN" => evalCall ("TRUNC", args)
          | "MOD" =>
              (case args of
                 [a, b] =>
                   (case (coerceNum (ev a), coerceNum (ev b)) of
                      (Ok x, Ok y) => if Real.== (y, 0.0) then VErr ErrDiv0 else VNum (x - y * Real.realFloor (x / y))
                    | (Err e, _) => VErr e | (_, Err e) => VErr e)
               | _ => VErr ErrValue)
          | "POWER" =>
              (case args of
                 [a, b] => (case (coerceNum (ev a), coerceNum (ev b)) of (Ok x, Ok y) => VNum (Math.pow (x, y)) | (Err e, _) => VErr e | (_, Err e) => VErr e)
               | _ => VErr ErrValue)
          | "SQRT" => (case args of [a] => (case coerceNum (ev a) of Ok r => if r < 0.0 then VErr ErrNum else VNum (Math.sqrt r) | Err e => VErr e) | _ => VErr ErrValue)
          | "EXP" => (case args of [a] => (case coerceNum (ev a) of Ok r => VNum (Math.exp r) | Err e => VErr e) | _ => VErr ErrValue)
          | "LN" => (case args of [a] => (case coerceNum (ev a) of Ok r => if r <= 0.0 then VErr ErrNum else VNum (Math.ln r) | Err e => VErr e) | _ => VErr ErrValue)
          | "LOG10" => (case args of [a] => (case coerceNum (ev a) of Ok r => if r <= 0.0 then VErr ErrNum else VNum (Math.log10 r) | Err e => VErr e) | _ => VErr ErrValue)
          | "LOG" =>
              (case args of
                 [a] => evalCall ("LOG10", [a])
               | [a, b] => (case (coerceNum (ev a), coerceNum (ev b)) of (Ok x, Ok y) => if x <= 0.0 orelse y <= 0.0 orelse Real.== (y, 1.0) then VErr ErrNum else VNum (Math.ln x / Math.ln y) | (Err e, _) => VErr e | (_, Err e) => VErr e)
               | _ => VErr ErrValue)
          | "PI" => VNum Math.pi
          | "SIN" => (case args of [a] => (case coerceNum (ev a) of Ok r => VNum (Math.sin r) | Err e => VErr e) | _ => VErr ErrValue)
          | "COS" => (case args of [a] => (case coerceNum (ev a) of Ok r => VNum (Math.cos r) | Err e => VErr e) | _ => VErr ErrValue)
          | "TAN" => (case args of [a] => (case coerceNum (ev a) of Ok r => VNum (Math.tan r) | Err e => VErr e) | _ => VErr ErrValue)
          | "DEGREES" => (case args of [a] => (case coerceNum (ev a) of Ok r => VNum (r * 180.0 / Math.pi) | Err e => VErr e) | _ => VErr ErrValue)
          | "RADIANS" => (case args of [a] => (case coerceNum (ev a) of Ok r => VNum (r * Math.pi / 180.0) | Err e => VErr e) | _ => VErr ErrValue)
          | "NORM.S.DIST" =>
              (case args of
                 [zE, cumE] =>
                   (case (coerceNum (ev zE), coerceBool (ev cumE)) of
                      (Ok z, Ok true) => VNum (Dist.cdf (Dist.Normal {mu = 0.0, sigma = 1.0}) z)
                    | (Ok z, Ok false) => VNum (Dist.pdf (Dist.Normal {mu = 0.0, sigma = 1.0}) z)
                    | (Err e, _) => VErr e | (_, Err e) => VErr e)
               | _ => VErr ErrValue)
          | "NORM.DIST" =>
              (case args of
                 [xE, muE, sdE, cumE] =>
                   (case (coerceNum (ev xE), coerceNum (ev muE), coerceNum (ev sdE), coerceBool (ev cumE)) of
                      (Ok x, Ok mu, Ok sd, Ok cum) =>
                        if sd <= 0.0 then VErr ErrNum
                        else VNum (if cum then Dist.cdf (Dist.Normal {mu = mu, sigma = sd}) x else Dist.pdf (Dist.Normal {mu = mu, sigma = sd}) x)
                    | _ => VErr ErrValue)
               | _ => VErr ErrValue)
          (* Lookup *)
          | "VLOOKUP" =>
              (case args of
                 lookupE :: tableE :: colIdxE :: rest =>
                   let
                     val lv = ev lookupE
                     val exact = case rest of [mE] => (case coerceBool (ev mE) of Ok b => not b | Err _ => false) | _ => false
                   in
                     case (ev tableE, coerceNum (ev colIdxE)) of
                       (VArray rows, Ok ciR) =>
                         (case safeTrunc ciR of
                            NONE => VErr ErrNum
                          | SOME ci1 =>
                              if ci1 < 1 then VErr ErrRef
                              else
                                let val ci = ci1 - 1
                                    fun search [] = VErr ErrNA
                                      | search (row :: rs) =
                                          (case row of
                                             k :: _ =>
                                               (case compareVals (lv, k) of
                                                  Ok EQUAL => if ci < length row then List.nth (row, ci) else VErr ErrRef
                                                | _ => search rs)
                                           | [] => search rs)
                                    fun approx ([], best) =
                                          (case best of
                                             SOME row => if ci < length row then List.nth (row, ci) else VErr ErrRef
                                           | NONE => VErr ErrNA)
                                      | approx (row :: rs, best) =
                                          (case row of
                                             k :: _ =>
                                               (case compareVals (k, lv) of
                                                  Ok LESS => approx (rs, SOME row)
                                                | Ok EQUAL => approx (rs, SOME row)
                                                | _ => approx (rs, best))
                                           | [] => approx (rs, best))
                                in if exact then search rows else approx (rows, NONE) end)
                     | _ => VErr ErrValue
                   end
               | _ => VErr ErrValue)
          | "INDEX" =>
              (case args of
                 arrE :: rowE :: rest =>
                   (case (ev arrE, coerceNum (ev rowE)) of
                      (VArray rows, Ok rR) =>
                        let
                          val cOpt = case rest of [cE] => (case coerceNum (ev cE) of Ok cR => safeTrunc cR | Err _ => SOME 1) | _ => SOME 1
                        in
                          case (safeTrunc rR, cOpt) of
                            (SOME r1, SOME c1) =>
                              if r1 < 1 orelse c1 < 1 then VErr ErrRef
                              else
                                let val rIdx = r1 - 1 val cIdx = c1 - 1
                                in
                                  if rIdx < length rows then
                                    let val row = List.nth (rows, rIdx)
                                    in if cIdx < length row then List.nth (row, cIdx) else VErr ErrRef end
                                  else VErr ErrRef
                                end
                          | _ => VErr ErrNum
                        end
                    | _ => VErr ErrValue)
               | _ => VErr ErrValue)
          | "MATCH" =>
              (case args of
                 lookupE :: arrE :: rest =>
                   let
                     val lv = ev lookupE
                     val mOpt = case rest of [mE] => (case coerceNum (ev mE) of Ok r => safeTrunc r | Err _ => SOME 1) | _ => SOME 1
                   in
                     case mOpt of
                       NONE => VErr ErrNum
                     | SOME mType =>
                         let
                           val items = flattenValues [ev arrE]
                           fun findExact ([], _) = VErr ErrNA
                             | findExact (x :: xs, i) =
                                 case compareVals (lv, x) of Ok EQUAL => VNum (Real.fromInt i) | _ => findExact (xs, i + 1)
                           fun findApprox ([], _, best) = (case best of SOME i => VNum (Real.fromInt i) | NONE => VErr ErrNA)
                             | findApprox (x :: xs, i, best) =
                                 case compareVals (x, lv) of
                                   Ok LESS => findApprox (xs, i + 1, if mType > 0 then SOME i else best)
                                 | Ok EQUAL => VNum (Real.fromInt i)
                                 | Ok GREATER => findApprox (xs, i + 1, if mType < 0 then SOME i else best)
                                 | Err _ => findApprox (xs, i + 1, best)
                         in if mType = 0 then findExact (items, 1) else findApprox (items, 1, NONE) end
                   end
               | _ => VErr ErrValue)
          | "XLOOKUP" =>
              (case args of
                 lookupE :: lArrE :: rArrE :: rest =>
                   let
                     val lv = ev lookupE
                     val ls = flattenValues [ev lArrE]
                     val rs = flattenValues [ev rArrE]
                     fun lp ([], _) = (case rest of notFoundE :: _ => ev notFoundE | [] => VErr ErrNA)
                       | lp (_, []) = VErr ErrNA
                       | lp (k :: ks, v :: vs) =
                           case compareVals (lv, k) of Ok EQUAL => v | _ => lp (ks, vs)
                   in lp (ls, rs) end
               | _ => VErr ErrValue)
          | "ROW" =>
              (case args of
                 [] => VNum (Real.fromInt (#row (#currentCell env) + 1))
               | [ERef (SingleCell {cell, ...})] => VNum (Real.fromInt (#row cell + 1))
               | [ERef (CellRange {topLeft, ...})] => VNum (Real.fromInt (#row topLeft + 1))
               | _ => VErr ErrValue)
          | "COLUMN" =>
              (case args of
                 [] => VNum (Real.fromInt (#col (#currentCell env) + 1))
               | [ERef (SingleCell {cell, ...})] => VNum (Real.fromInt (#col cell + 1))
               | [ERef (CellRange {topLeft, ...})] => VNum (Real.fromInt (#col topLeft + 1))
               | _ => VErr ErrValue)
          (* Text *)
          | "LEN" => (case args of [a] => (case coerceStr (ev a) of Ok s => VNum (Real.fromInt (String.size s)) | Err e => VErr e) | _ => VErr ErrValue)
          | "UPPER" => (case args of [a] => (case coerceStr (ev a) of Ok s => VStr (Ascii.toUpper s) | Err e => VErr e) | _ => VErr ErrValue)
          | "LOWER" => (case args of [a] => (case coerceStr (ev a) of Ok s => VStr (Ascii.toLower s) | Err e => VErr e) | _ => VErr ErrValue)
          | "TRIM" => (case args of [a] => (case coerceStr (ev a) of Ok s => VStr (String.concatWith " " (String.tokens (fn c => c = #" ") s)) | Err e => VErr e) | _ => VErr ErrValue)
          | "LEFT" =>
              (case args of
                 a :: rest =>
                   let
                     val nOpt = case rest of [nE] => (case coerceNum (ev nE) of Ok r => safeTrunc r | Err _ => SOME ~1) | _ => SOME 1
                   in
                     case (coerceStr (ev a), nOpt) of
                       (Err e, _) => VErr e
                     | (_, NONE) => VErr ErrNum
                     | (Ok s, SOME n) => if n < 0 then VErr ErrValue else VStr (String.substring (s, 0, Int.min (n, String.size s)))
                   end
               | [] => VErr ErrValue)
          | "RIGHT" =>
              (case args of
                 a :: rest =>
                   let
                     val nOpt = case rest of [nE] => (case coerceNum (ev nE) of Ok r => safeTrunc r | Err _ => SOME ~1) | _ => SOME 1
                   in
                     case (coerceStr (ev a), nOpt) of
                       (Err e, _) => VErr e
                     | (_, NONE) => VErr ErrNum
                     | (Ok s, SOME n) =>
                         if n < 0 then VErr ErrValue
                         else let val k = Int.min (n, String.size s) in VStr (String.substring (s, String.size s - k, k)) end
                   end
               | [] => VErr ErrValue)
          | "MID" =>
              (case args of
                 [a, startE, lenE] =>
                   (case (coerceStr (ev a), coerceNum (ev startE), coerceNum (ev lenE)) of
                      (Ok s, Ok stR, Ok lnR) =>
                        (case (safeTrunc stR, safeTrunc lnR) of
                           (SOME st1, SOME ln) =>
                             if st1 < 1 orelse ln < 0 then VErr ErrValue
                             else let val st = st1 - 1
                                  in if st >= String.size s then VStr ""
                                     else VStr (String.substring (s, st, Int.min (ln, String.size s - st)))
                                  end
                         | _ => VErr ErrNum)
                    | _ => VErr ErrValue)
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
                val vs = flattenValues (List.map ev args)
                fun lp ([], acc) = VStr (String.concat (List.rev acc))
                  | lp (v :: rs, acc) = case coerceStr v of Ok s => lp (rs, s :: acc) | Err e => VErr e
              in lp (vs, []) end
          | "CONCATENATE" => evalCall ("CONCAT", args)
          | "TEXTJOIN" =>
              (case args of
                 delimE :: ignoreEmptyE :: rest =>
                   (case (coerceStr (ev delimE), coerceBool (ev ignoreEmptyE)) of
                      (Ok delim, Ok ign) =>
                        let
                          val vs = flattenValues (List.map ev rest)
                          fun lp ([], acc) = VStr (String.concatWith delim (List.rev acc))
                            | lp (v :: rs, acc) =
                                case coerceStr v of
                                  Ok s => if ign andalso size s = 0 then lp (rs, acc) else lp (rs, s :: acc)
                                | Err e => VErr e
                        in lp (vs, []) end
                    | _ => VErr ErrValue)
               | _ => VErr ErrValue)
          | "TEXT" =>
              (case args of
                 [valE, fmtE] =>
                   (case (coerceNum (ev valE), coerceStr (ev fmtE)) of
                      (Ok r, Ok f) => VStr (formatTextBasic (r, f))
                    | _ => VErr ErrValue)
               | _ => VErr ErrValue)
          | "VALUE" => (case args of [a] => (case coerceNum (ev a) of Ok r => VNum r | Err e => VErr e) | _ => VErr ErrValue)
          (* Dates via lib/calendar *)
          | "DATE" =>
              (case args of
                 [yE, mE, dE] =>
                   (case (coerceNum (ev yE), coerceNum (ev mE), coerceNum (ev dE)) of
                      (Ok yR, Ok mR, Ok dR) =>
                        (let
                           val y0 = Real.trunc yR
                           val y = if y0 >= 0 andalso y0 < 1900 then 1900 + y0 else y0
                           val m = Real.trunc mR
                           val d = Real.trunc dR
                           val totalM = y * 12 + (m - 1)
                           val effY = totalM div 12
                           val effM = ((totalM mod 12) + 12) mod 12 + 1
                           val base = CivilDate.fromYmd {year = effY, month = effM, day = 1}
                           val finalD = CivilDate.addDays (base, d - 1)
                         in VNum (dateToSerial (#dateEpoch env) finalD) end
                         handle _ => VErr ErrNum)
                    | _ => VErr ErrValue)
               | _ => VErr ErrValue)
          | "YEAR" =>
              (case args of
                 [a] => (case coerceNum (ev a) of Ok r =>
                   if isLotusBugSerial (#dateEpoch env, r) then VNum 1900.0
                   else (VNum (Real.fromInt (#year (CivilDate.toYmd (serialToDate (#dateEpoch env) r)))) handle _ => VErr ErrNum)
                   | Err e => VErr e)
               | _ => VErr ErrValue)
          | "MONTH" =>
              (case args of
                 [a] => (case coerceNum (ev a) of Ok r =>
                   if isLotusBugSerial (#dateEpoch env, r) then VNum 2.0
                   else (VNum (Real.fromInt (#month (CivilDate.toYmd (serialToDate (#dateEpoch env) r)))) handle _ => VErr ErrNum)
                   | Err e => VErr e)
               | _ => VErr ErrValue)
          | "DAY" =>
              (case args of
                 [a] => (case coerceNum (ev a) of Ok r =>
                   if isLotusBugSerial (#dateEpoch env, r) then VNum 29.0
                   else (VNum (Real.fromInt (#day (CivilDate.toYmd (serialToDate (#dateEpoch env) r)))) handle _ => VErr ErrNum)
                   | Err e => VErr e)
               | _ => VErr ErrValue)
          | "DAYS" =>
              (case args of
                 [endE, startE] =>
                   (case (coerceNum (ev endE), coerceNum (ev startE)) of
                      (Ok a, Ok b) =>
                        (case (safeFloor a, safeFloor b) of
                           (SOME da, SOME db) => VNum (Real.fromInt da - Real.fromInt db)
                         | _ => VErr ErrNum)
                    | _ => VErr ErrValue)
               | _ => VErr ErrValue)
          (* Finance TVM *)
          | "PV" =>
              (case args of
                 rateE :: nperE :: pmtE :: rest =>
                   (case (coerceNum (ev rateE), coerceNum (ev nperE), coerceNum (ev pmtE)) of
                      (Ok r, Ok nper, Ok pmt) =>
                        let
                          val fv = case rest of f :: _ => (case coerceNum (ev f) of Ok x => x | _ => 0.0) | [] => 0.0
                          val typ = case rest of _ :: t :: _ => (case coerceNum (ev t) of Ok x => if Real.== (x, 0.0) then 0.0 else 1.0 | _ => 0.0) | _ => 0.0
                        in
                          if Real.== (r, 0.0) then VNum (~(fv + pmt * nper))
                          else
                            let val pvif = Math.pow (1.0 + r, nper)
                            in VNum (~(fv + pmt * (1.0 + r * typ) * (pvif - 1.0) / r) / pvif) end
                        end
                    | _ => VErr ErrValue)
               | _ => VErr ErrValue)
          | "FV" =>
              (case args of
                 rateE :: nperE :: pmtE :: rest =>
                   (case (coerceNum (ev rateE), coerceNum (ev nperE), coerceNum (ev pmtE)) of
                      (Ok r, Ok nper, Ok pmt) =>
                        let
                          val pv = case rest of p :: _ => (case coerceNum (ev p) of Ok x => x | _ => 0.0) | [] => 0.0
                          val typ = case rest of _ :: t :: _ => (case coerceNum (ev t) of Ok x => if Real.== (x, 0.0) then 0.0 else 1.0 | _ => 0.0) | _ => 0.0
                        in
                          if Real.== (r, 0.0) then VNum (~(pv + pmt * nper))
                          else
                            let val pvif = Math.pow (1.0 + r, nper)
                            in VNum (~(pv * pvif + pmt * (1.0 + r * typ) * (pvif - 1.0) / r)) end
                        end
                    | _ => VErr ErrValue)
               | _ => VErr ErrValue)
          | "PMT" =>
              (case args of
                 rateE :: nperE :: pvE :: rest =>
                   (case (coerceNum (ev rateE), coerceNum (ev nperE), coerceNum (ev pvE)) of
                      (Ok r, Ok nper, Ok pv) =>
                        let
                          val fv = case rest of f :: _ => (case coerceNum (ev f) of Ok x => x | _ => 0.0) | [] => 0.0
                          val typ = case rest of _ :: t :: _ => (case coerceNum (ev t) of Ok x => if Real.== (x, 0.0) then 0.0 else 1.0 | _ => 0.0) | _ => 0.0
                        in
                          if Real.== (r, 0.0) then if Real.== (nper, 0.0) then VErr ErrDiv0 else VNum (~(pv + fv) / nper)
                          else
                            let val pvif = Math.pow (1.0 + r, nper)
                            in VNum (~(r * (fv + pv * pvif)) / ((1.0 + r * typ) * (pvif - 1.0))) end
                        end
                    | _ => VErr ErrValue)
               | _ => VErr ErrValue)
          | "NPV" =>
              (case args of
                 rateE :: cfs =>
                   (case (coerceNum (ev rateE), numNumsFromArgs cfs) of
                      (Ok r, Ok xs) =>
                        let
                          fun lp ([], _, acc) = VNum acc
                            | lp (c :: cs, t, acc) = lp (cs, t + 1, acc + c / Math.pow (1.0 + r, Real.fromInt t))
                        in lp (xs, 1, 0.0) end
                    | _ => VErr ErrValue)
               | [] => VErr ErrValue)
          (* Info *)
          | "ISBLANK" => (case args of [a] => (case ev a of VEmpty => VBool true | _ => VBool false) | _ => VErr ErrValue)
          | "ISERROR" => (case args of [a] => (case ev a of VErr _ => VBool true | _ => VBool false) | _ => VErr ErrValue)
          | "ISERR" => (case args of [a] => (case ev a of VErr ErrNA => VBool false | VErr _ => VBool true | _ => VBool false) | _ => VErr ErrValue)
          | "ISNA" => (case args of [a] => (case ev a of VErr ErrNA => VBool true | _ => VBool false) | _ => VErr ErrValue)
          | "ISNUMBER" => (case args of [a] => (case ev a of VNum _ => VBool true | _ => VBool false) | _ => VErr ErrValue)
          | "ISTEXT" => (case args of [a] => (case ev a of VStr _ => VBool true | _ => VBool false) | _ => VErr ErrValue)
          | "ISLOGICAL" => (case args of [a] => (case ev a of VBool _ => VBool true | _ => VBool false) | _ => VErr ErrValue)
          | "N" => (case args of [a] => (case ev a of VNum r => VNum r | VBool true => VNum 1.0 | VErr e => VErr e | _ => VNum 0.0) | _ => VErr ErrValue)
          | _ => VErr ErrName
        end
    in
      if depth > maxEvalDepth then VErr ErrRef
      else
      case e of
        ENum r => VNum r
      | EStr s => VStr s
      | EBool b => VBool b
      | EErr err => VErr err
      | EMissingArg => VEmpty
      | ERef ar => evArea ar
      | EName {sheet, name} =>
          let
            val key = Ascii.toUpper (Option.getOpt (sheet, "") ^ "!" ^ name)
          in
            if List.exists (fn k => k = key) visiting then VErr ErrRef
            else
              case #resolveName env (sheet, name) of
                SOME defE => evalRec (key :: visiting, depth + 1) env defE
              | NONE => VErr ErrName
          end
      | EArray rows => VArray (List.map (List.map ev) rows)
      | EUnary ("+", a) => (case coerceNum (ev a) of Ok r => VNum r | Err err => VErr err)
      | EUnary ("-", a) => (case coerceNum (ev a) of Ok r => VNum (~r) | Err err => VErr err)
      | EUnary ("@", a) =>
          (case ev a of
             VArray ((x :: _) :: _) => x
           | other => other)
      | EUnary (_, a) => ev a
      | EPostfix ("%", a) => (case coerceNum (ev a) of Ok r => VNum (r / 100.0) | Err err => VErr err)
      | EPostfix (_, a) => ev a
      | EBinary ("&", a, b) =>
          (case (coerceStr (ev a), coerceStr (ev b)) of
             (Ok sa, Ok sb) => VStr (sa ^ sb)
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
                    "+" => VNum (x + y)
                  | "-" => VNum (x - y)
                  | "*" => VNum (x * y)
                  | "/" => if Real.== (y, 0.0) then VErr ErrDiv0 else VNum (x / y)
                  | "^" => VNum (Math.pow (x, y))
                  | _ => VErr ErrValue)
             | (Err e1, _) => VErr e1
             | (_, Err e2) => VErr e2)
      | ECall (fnName, args) => evalCall (fnName, args)
    end

  fun eval (env : eval_env) (e : expr) : value = evalRec ([], 0) env e
end
