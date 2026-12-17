(* OASIS ODF Part 4 OpenFormula (of:=...) lexer, parser, AST, serializer,
   relative shifter, Excel A1 bridge, and pure-SML evaluator
   (docs/plans/lib/odf.md, M7).

   Implements: ODF_FORMULA *)
structure OdfFormula :> ODF_FORMULA =
struct
  type cell_ref = {
    sheet : string option,
    sheetAbs : bool,
    col : int,
    row : int,
    colAbs : bool,
    rowAbs : bool
  }

  datatype area_ref =
      SingleCell of cell_ref
    | CellRange of {topLeft : cell_ref, bottomRight : cell_ref}

  datatype formula_error =
      ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA | ErrNull | ErrCode of int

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
    | EName of string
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
    nullDate : CivilDate.t,
    resolveCell : string * int * int -> value,
    resolveName : string -> expr option
  }

  val defaultNullDate : CivilDate.t = CivilDate.fromYmd {year = 1899, month = 12, day = 30}

  fun fail (off, msg) = raise FormulaError {offset = off, message = msg}

  fun toUpperAscii (s : string) : string =
    CharVector.map Char.toUpper s

  fun colToLetters (col : int) : string =
    if col <= 0 then "A"
    else
      let
        fun loop (n, acc) =
          if n <= 0 then String.implode acc
          else
            let val m = (n - 1) mod 26
            in loop ((n - 1) div 26, Char.chr (Char.ord #"A" + m) :: acc) end
      in loop (col, []) end

  fun lettersToCol (s : string) : int option =
    let
      val n = size s
      fun loop (i, acc) =
        if i >= n then if acc > 0 then SOME acc else NONE
        else
          let val c = Char.toUpper (String.sub (s, i))
          in
            if c >= #"A" andalso c <= #"Z" then
              loop (i + 1, acc * 26 + (Char.ord c - Char.ord #"A" + 1))
            else NONE
          end
    in if n = 0 then NONE else loop (0, 0) end

  fun errorToString e =
    case e of
      ErrDiv0 => "#DIV/0!"
    | ErrValue => "#VALUE!"
    | ErrRef => "#REF!"
    | ErrName => "#NAME?"
    | ErrNum => "#NUM!"
    | ErrNA => "#N/A"
    | ErrNull => "#NULL!"
    | ErrCode c => "Err:" ^ Int.toString c

  fun parseErrorLit s =
    case toUpperAscii s of
      "#DIV/0!" => SOME ErrDiv0
    | "#VALUE!" => SOME ErrValue
    | "#REF!" => SOME ErrRef
    | "#NAME?" => SOME ErrName
    | "#NUM!" => SOME ErrNum
    | "#N/A" => SOME ErrNA
    | "#NULL!" => SOME ErrNull
    | _ => NONE

  (* ---- Parse Single Cell Coordinate (e.g. $A$1, Sheet1.A1, 'My Sheet'.B2) ---- *)

  fun parseCoord (s : string, off : int) : cell_ref =
    let
      val n = size s
      fun skipDollar i = if i < n andalso String.sub (s, i) = #"$" then (true, i + 1) else (false, i)
      (* Split sheet part before '.' if present *)
      val (sheetOpt, sheetAbs, colStart) =
        if n > 0 andalso String.sub (s, 0) = #"." then (NONE, false, 1)
        else
          let
            val (sAbs, i0) = skipDollar 0
          in
            if i0 < n andalso String.sub (s, i0) = #"'" then
              let
                val buf = CharBuf.new 16
                fun readQ i =
                  if i >= n then fail (off, "unterminated quoted sheet name")
                  else if String.sub (s, i) = #"'" then
                    if i + 1 < n andalso String.sub (s, i + 1) = #"'" then
                      (CharBuf.pushChar (buf, #"'"); readQ (i + 2))
                    else (CharBuf.contents buf, i + 1)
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
      val (colAbs, i1) = skipDollar colStart
      fun readLetters i = if i < n andalso Char.isAlpha (String.sub (s, i)) then readLetters (i + 1) else i
      val i2 = readLetters i1
      val colStr = String.substring (s, i1, i2 - i1)
      val (rowAbs, i3) = skipDollar i2
      val rowStr = String.extract (s, i3, NONE)
    in
      case (lettersToCol colStr, Int.fromString rowStr) of
        (SOME c, SOME r) =>
          {sheet = sheetOpt, sheetAbs = sheetAbs, col = c, row = r, colAbs = colAbs, rowAbs = rowAbs}
      | _ => fail (off, "invalid cell reference '" ^ s ^ "'")
    end

  fun parseBracketRef (inner : string, off : int) : area_ref =
    let
      (* Find ':' outside single quotes *)
      val n = size inner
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
        NONE => SingleCell (parseCoord (inner, off))
      | SOME ci =>
          let
            val p1 = String.substring (inner, 0, ci)
            val p2 = String.extract (inner, ci + 1, NONE)
            val c1 = parseCoord (p1, off)
            val c2raw = parseCoord (p2, off + ci + 1)
            val c2 = {
              sheet = case #sheet c2raw of SOME s => SOME s | NONE => #sheet c1,
              sheetAbs = #sheetAbs c2raw, col = #col c2raw, row = #row c2raw,
              colAbs = #colAbs c2raw, rowAbs = #rowAbs c2raw
            }
          in CellRange {topLeft = c1, bottomRight = c2} end
    end

  (* ---- Lexer (shared by OpenFormula and Excel A1 mode) ---- *)

  datatype tok =
      TNum of real
    | TStr of string
    | TIdent of string
    | TRef of area_ref
    | TErr of formula_error
    | TOp of string
    | TLParen | TRParen | TLBrace | TRBrace
    | TSemi | TComma | TPipe
    | TEof

  fun lex (excelMode : bool, src0 : string) : (tok * int) list =
    let
      val s0 = Ascii.trim src0
      val s1 =
        if not excelMode andalso String.isPrefix "of:" s0 then String.extract (s0, 3, NONE)
        else s0
      val s = if size s1 > 0 andalso String.sub (s1, 0) = #"=" then String.extract (s1, 1, NONE) else s1
      val n = size s

      fun scan (i : int, acc : (tok * int) list) : (tok * int) list =
        if i >= n then List.rev ((TEof, i) :: acc)
        else
          let val c = String.sub (s, i)
          in
            if Char.isSpace c then scan (i + 1, acc)
            else if c = #"(" then scan (i + 1, (TLParen, i) :: acc)
            else if c = #")" then scan (i + 1, (TRParen, i) :: acc)
            else if c = #"{" then scan (i + 1, (TLBrace, i) :: acc)
            else if c = #"}" then scan (i + 1, (TRBrace, i) :: acc)
            else if c = #";" then scan (i + 1, (TSemi, i) :: acc)
            else if c = #"," then scan (i + 1, (TComma, i) :: acc)
            else if c = #"|" then scan (i + 1, (TPipe, i) :: acc)
            else if c = #"\"" then
              let
                val buf = CharBuf.new 32
                fun rd j =
                  if j >= n then fail (i, "unterminated string literal")
                  else if String.sub (s, j) = #"\"" then
                    if j + 1 < n andalso String.sub (s, j + 1) = #"\"" then
                      (CharBuf.pushChar (buf, #"\""); rd (j + 2))
                    else (CharBuf.contents buf, j + 1)
                  else (CharBuf.pushChar (buf, String.sub (s, j)); rd (j + 1))
                val (str, j') = rd (i + 1)
              in scan (j', (TStr str, i) :: acc) end
            else if not excelMode andalso c = #"[" then
              let
                fun findClose (j, inQ) =
                  if j >= n then fail (i, "unterminated '[' cell reference")
                  else
                    let val ch = String.sub (s, j)
                    in
                      if ch = #"'" then findClose (j + 1, not inQ)
                      else if ch = #"]" andalso not inQ then j
                      else findClose (j + 1, inQ)
                    end
                val jEnd = findClose (i + 1, false)
                val inner = String.substring (s, i + 1, jEnd - (i + 1))
                val ar = parseBracketRef (inner, i)
              in scan (jEnd + 1, (TRef ar, i) :: acc) end
            else if c = #"#" then
              let
                fun rd j =
                  if j < n then
                    let val ch = String.sub (s, j)
                    in if Char.isAlphaNum ch orelse ch = #"/" orelse ch = #"!" orelse ch = #"?" then rd (j + 1) else j end
                  else j
                val jEnd = rd (i + 1)
                val raw = String.substring (s, i, jEnd - i)
              in
                case parseErrorLit raw of
                  SOME e => scan (jEnd, (TErr e, i) :: acc)
                | NONE => fail (i, "unknown error literal '" ^ raw ^ "'")
              end
            else if Char.isDigit c orelse (c = #"." andalso i + 1 < n andalso Char.isDigit (String.sub (s, i + 1))) then
              let
                fun rdDigits j = if j < n andalso Char.isDigit (String.sub (s, j)) then rdDigits (j + 1) else j
                val j1 = rdDigits i
                val j2 = if j1 < n andalso String.sub (s, j1) = #"." then rdDigits (j1 + 1) else j1
                val j3 =
                  if j2 < n andalso (String.sub (s, j2) = #"e" orelse String.sub (s, j2) = #"E") then
                    let val jSign = if j2 + 1 < n andalso (String.sub (s, j2 + 1) = #"+" orelse String.sub (s, j2 + 1) = #"-") then j2 + 2 else j2 + 1
                    in rdDigits jSign end
                  else j2
                val raw = String.substring (s, i, j3 - i)
                val smlR = String.translate (fn #"-" => "~" | ch => String.str ch) raw
              in
                case Real.fromString smlR of
                  SOME r => scan (j3, (TNum r, i) :: acc)
                | NONE => fail (i, "invalid number '" ^ raw ^ "'")
              end
            else if c = #"<" then
              if i + 1 < n andalso String.sub (s, i + 1) = #"=" then scan (i + 2, (TOp "<=", i) :: acc)
              else if i + 1 < n andalso String.sub (s, i + 1) = #">" then scan (i + 2, (TOp "<>", i) :: acc)
              else scan (i + 1, (TOp "<", i) :: acc)
            else if c = #">" then
              if i + 1 < n andalso String.sub (s, i + 1) = #"=" then scan (i + 2, (TOp ">=", i) :: acc)
              else scan (i + 1, (TOp ">", i) :: acc)
            else if c = #"=" orelse c = #"+" orelse c = #"-" orelse c = #"*" orelse c = #"/"
                    orelse c = #"^" orelse c = #"&" orelse c = #"%" orelse c = #"~" orelse c = #"!" then
              scan (i + 1, (TOp (String.str c), i) :: acc)
            else if excelMode andalso (c = #"'" orelse c = #"$" orelse Char.isAlpha c orelse c = #"_") then
              (* In Excel A1 mode, read A1 cell/range or function/name *)
              let
                fun rdRefOrId (j, inQ) =
                  if j >= n then j
                  else
                    let val ch = String.sub (s, j)
                    in
                      if inQ then rdRefOrId (j + 1, ch <> #"'")
                      else if ch = #"'" then rdRefOrId (j + 1, true)
                      else if Char.isAlphaNum ch orelse ch = #"_" orelse ch = #"." orelse ch = #"$" orelse ch = #"!" orelse ch = #":" then
                        rdRefOrId (j + 1, false)
                      else j
                    end
                val jEnd = rdRefOrId (i, false)
                val raw = String.substring (s, i, jEnd - i)
                (* If followed by '(', it's a function name! *)
                fun skipWs k = if k < n andalso Char.isSpace (String.sub (s, k)) then skipWs (k + 1) else k
                val isCall = skipWs jEnd < n andalso String.sub (s, skipWs jEnd) = #"("
              in
                if isCall then scan (jEnd, (TIdent raw, i) :: acc)
                else
                  let
                    val asRef =
                      (SOME (parseBracketRef (raw, i)))
                      handle FormulaError _ => NONE
                  in
                    case asRef of
                      SOME ar => scan (jEnd, (TRef ar, i) :: acc)
                    | NONE => scan (jEnd, (TIdent raw, i) :: acc)
                  end
              end
            else if Char.isAlpha c orelse c = #"_" then
              let
                fun rd j =
                  if j < n then
                    let val ch = String.sub (s, j)
                    in if Char.isAlphaNum ch orelse ch = #"_" orelse ch = #"." then rd (j + 1) else j end
                  else j
                val jEnd = rd (i + 1)
                val id = String.substring (s, i, jEnd - i)
              in scan (jEnd, (TIdent id, i) :: acc) end
            else
              fail (i, "unexpected character '" ^ Char.toString c ^ "' in formula")
          end
    in scan (0, []) end

  (* ---- Recursive-Descent Parser ---- *)

  fun parseTokens (excelMode : bool, toks : (tok * int) list) : expr =
    let
      val cur = ref toks
      fun isArgSep t =
        case t of
          TComma => excelMode
        | TSemi => not excelMode
        | _ => false
      fun isRParen TRParen = true | isRParen _ = false
      fun peek () = case !cur of p :: _ => p | [] => (TEof, 0)
      fun bump () = case !cur of p :: r => (cur := r; p) | [] => (TEof, 0)

      fun parseExpr () = parseCompare ()

      and parseCompare () =
        let
          fun lp lhs =
            case #1 (peek ()) of
              TOp opS =>
                if opS = "=" orelse opS = "<>" orelse opS = "<" orelse opS = "<=" orelse opS = ">" orelse opS = ">=" then
                  (ignore (bump ()); lp (EBinary (opS, lhs, parseConcat ())))
                else lhs
            | _ => lhs
        in lp (parseConcat ()) end

      and parseConcat () =
        let
          fun lp lhs =
            case #1 (peek ()) of
              TOp "&" => (ignore (bump ()); lp (EBinary ("&", lhs, parseAdd ())))
            | _ => lhs
        in lp (parseAdd ()) end

      and parseAdd () =
        let
          fun lp lhs =
            case #1 (peek ()) of
              TOp "+" => (ignore (bump ()); lp (EBinary ("+", lhs, parseMul ())))
            | TOp "-" => (ignore (bump ()); lp (EBinary ("-", lhs, parseMul ())))
            | _ => lhs
        in lp (parseMul ()) end

      and parseMul () =
        let
          fun lp lhs =
            case #1 (peek ()) of
              TOp "*" => (ignore (bump ()); lp (EBinary ("*", lhs, parsePow ())))
            | TOp "/" => (ignore (bump ()); lp (EBinary ("/", lhs, parsePow ())))
            | _ => lhs
        in lp (parsePow ()) end

      and parsePow () =
        let
          fun lp lhs =
            case #1 (peek ()) of
              TOp "^" => (ignore (bump ()); lp (EBinary ("^", lhs, parseUnary ())))
            | _ => lhs
        in lp (parseUnary ()) end

      and parseUnary () =
        case #1 (peek ()) of
          TOp "+" => (ignore (bump ()); EUnary ("+", parseUnary ()))
        | TOp "-" => (ignore (bump ()); EUnary ("-", parseUnary ()))
        | _ => parsePostfix ()

      and parsePostfix () =
        let
          fun lp lhs =
            case #1 (peek ()) of
              TOp "%" => (ignore (bump ()); lp (EPostfix ("%", lhs)))
            | _ => lhs
        in lp (parsePrimary ()) end

      and parseArgs () : expr list =
        case #1 (peek ()) of
          TRParen => (ignore (bump ()); [])
        | _ =>
            let
              fun lp acc =
                let
                  val p0 = #1 (peek ())
                  val arg =
                    if isArgSep p0 orelse isRParen p0 then EMissingArg
                    else parseExpr ()
                in
                  case #1 (peek ()) of
                    TRParen => (ignore (bump ()); List.rev (arg :: acc))
                  | t =>
                      if isArgSep t then (ignore (bump ()); lp (arg :: acc))
                      else fail (#2 (peek ()), "expected argument separator or ')'")
                end
            in lp [] end

      and parseArray () : expr =
        let
          fun parseRow acc =
            let val e = parseExpr ()
            in
              case #1 (peek ()) of
                TSemi => (ignore (bump ()); parseRow (e :: acc))
              | TComma => (ignore (bump ()); parseRow (e :: acc))
              | _ => List.rev (e :: acc)
            end
          fun parseRows acc =
            let val r = parseRow []
            in
              case #1 (peek ()) of
                TPipe => (ignore (bump ()); parseRows (r :: acc))
              | TRBrace => (ignore (bump ()); EArray (List.rev (r :: acc)))
              | _ => fail (#2 (peek ()), "expected '|' or '}' in inline array")
            end
        in parseRows [] end

      and parsePrimary () =
        case bump () of
          (TNum r, _) => ENum r
        | (TStr s, _) => EStr s
        | (TErr e, _) => EErr e
        | (TRef ar, _) => ERef ar
        | (TLParen, _) =>
            let
              val e = parseExpr ()
              val (tEnd, off) = bump ()
            in if isRParen tEnd then e else fail (off, "expected ')'") end
        | (TLBrace, _) => parseArray ()
        | (TIdent id, _) =>
            (case #1 (peek ()) of
               TLParen => (ignore (bump ()); ECall (toUpperAscii id, parseArgs ()))
             | _ =>
                 let val up = toUpperAscii id
                 in
                   if up = "TRUE" then EBool true
                   else if up = "FALSE" then EBool false
                   else EName id
                 end)
        | (_, off) => fail (off, "unexpected token in formula")

      val e = parseExpr ()
    in
      case peek () of
        (TEof, _) => e
      | (_, off) => fail (off, "unexpected trailing token in formula")
    end

  fun parse (src : string) : expr = parseTokens (false, lex (false, src))
  fun fromExcelA1 (src : string) : expr = parseTokens (true, lex (true, src))

  (* ---- Serializers (OpenFormula of:=... and Excel A1) ---- *)

  fun quoteSheetName (s : string) : string =
    let
      val simple = size s > 0 andalso CharVector.all (fn c => Char.isAlphaNum c orelse c = #"_") s
    in
      if simple then s
      else "'" ^ String.translate (fn #"'" => "''" | c => String.str c) s ^ "'"
    end

  fun fmtCellOdf ({sheet, sheetAbs, col, row, colAbs, rowAbs} : cell_ref) : string =
    let
      val sh =
        case sheet of
          NONE => "."
        | SOME nm => (if sheetAbs then "$" else "") ^ quoteSheetName nm ^ "."
      val cs = (if colAbs then "$" else "") ^ colToLetters col
      val rs = (if rowAbs then "$" else "") ^ Int.toString row
    in sh ^ cs ^ rs end

  fun fmtAreaOdf (SingleCell c) = "[" ^ fmtCellOdf c ^ "]"
    | fmtAreaOdf (CellRange {topLeft, bottomRight}) =
        let
          val c2 =
            if #sheet topLeft = #sheet bottomRight andalso not (#sheetAbs bottomRight) then
              {sheet = NONE, sheetAbs = false, col = #col bottomRight, row = #row bottomRight,
               colAbs = #colAbs bottomRight, rowAbs = #rowAbs bottomRight}
            else bottomRight
        in "[" ^ fmtCellOdf topLeft ^ ":" ^ fmtCellOdf c2 ^ "]" end

  fun fmtCellExcel ({sheet, col, row, colAbs, rowAbs, ...} : cell_ref) : string =
    let
      val sh = case sheet of NONE => "" | SOME nm => quoteSheetName nm ^ "!"
      val cs = (if colAbs then "$" else "") ^ colToLetters col
      val rs = (if rowAbs then "$" else "") ^ Int.toString row
    in sh ^ cs ^ rs end

  fun fmtAreaExcel (SingleCell c) = fmtCellExcel c
    | fmtAreaExcel (CellRange {topLeft, bottomRight}) =
        let
          val c2 =
            if #sheet topLeft = #sheet bottomRight then
              {sheet = NONE, sheetAbs = false, col = #col bottomRight, row = #row bottomRight,
               colAbs = #colAbs bottomRight, rowAbs = #rowAbs bottomRight}
            else bottomRight
        in fmtCellExcel topLeft ^ ":" ^ fmtCellExcel c2 end

  fun escapeFormulaStr (s : string) : string =
    "\"" ^ String.translate (fn #"\"" => "\"\"" | c => String.str c) s ^ "\""

  fun fmtExpr (excel : bool, e : expr) : string =
    let
      val sep = if excel then "," else ";"
      fun go (ENum r) = OdfUnit.formatReal r
        | go (EStr s) = escapeFormulaStr s
        | go (EBool true) = if excel then "TRUE" else "TRUE()"
        | go (EBool false) = if excel then "FALSE" else "FALSE()"
        | go (EErr err) = errorToString err
        | go (ERef ar) = if excel then fmtAreaExcel ar else fmtAreaOdf ar
        | go (EName nm) = nm
        | go (EArray rows) =
            let
              val rSep = if excel then ";" else "|"
              val cSep = if excel then "," else ";"
            in "{" ^ String.concatWith rSep (List.map (fn r => String.concatWith cSep (List.map go r)) rows) ^ "}" end
        | go (EUnary (opS, a)) = opS ^ goAtom a
        | go (EPostfix (opS, a)) = goAtom a ^ opS
        | go (EBinary (opS, a, b)) = goAtom a ^ opS ^ goAtom b
        | go (ECall (fnName, args)) = fnName ^ "(" ^ String.concatWith sep (List.map go args) ^ ")"
        | go EMissingArg = ""
      and goAtom (x as EBinary _) = "(" ^ go x ^ ")"
        | goAtom x = go x
    in go e end

  fun toString (e : expr) : string = "of:=" ^ fmtExpr (false, e)
  fun toExcelA1 (e : expr) : string = fmtExpr (true, e)

  (* ---- Relative Reference Shifting ---- *)

  fun shiftCell ({dRow, dCol} : {dRow : int, dCol : int}) (c : cell_ref) : cell_ref =
    {
      sheet = #sheet c, sheetAbs = #sheetAbs c,
      col = if #colAbs c then #col c else Int.max (1, #col c + dCol),
      row = if #rowAbs c then #row c else Int.max (1, #row c + dRow),
      colAbs = #colAbs c, rowAbs = #rowAbs c
    }

  fun shift (delta : {dRow : int, dCol : int}) (e : expr) : expr =
    case e of
      ERef (SingleCell c) => ERef (SingleCell (shiftCell delta c))
    | ERef (CellRange {topLeft, bottomRight}) =>
        ERef (CellRange {topLeft = shiftCell delta topLeft, bottomRight = shiftCell delta bottomRight})
    | EArray rows => EArray (List.map (List.map (shift delta)) rows)
    | EUnary (opS, a) => EUnary (opS, shift delta a)
    | EBinary (opS, a, b) => EBinary (opS, shift delta a, shift delta b)
    | EPostfix (opS, a) => EPostfix (opS, shift delta a)
    | ECall (nm, args) => ECall (nm, List.map (shift delta) args)
    | other => other

  (* ---- Date Serial Conversion over lib/calendar (No Lotus Bug!) ---- *)

  fun dateToSerial (nullDate : CivilDate.t) (d : CivilDate.t) : real =
    Real.fromInt (CivilDate.toRataDie d - CivilDate.toRataDie nullDate)

  fun serialToDate (nullDate : CivilDate.t) (serial : real) : CivilDate.t =
    CivilDate.fromRataDie (CivilDate.toRataDie nullDate + Real.floor serial)

  (* ---- Pure-SML OpenFormula Evaluator ---- *)

  datatype ('a, 'b) res = Ok of 'a | Bad of 'b

  fun toNum (v : value) : (real, formula_error) res =
    case v of
      VNum r => Ok r
    | VEmpty => Ok 0.0
    | VBool true => Ok 1.0
    | VBool false => Ok 0.0
    | VStr s =>
        (case Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (Ascii.trim s)) of
           SOME r => Ok r
         | NONE => Bad ErrValue)
    | VErr e => Bad e
    | VArray ((x :: _) :: _) => toNum x
    | VArray _ => Bad ErrValue

  fun toStr (v : value) : (string, formula_error) res =
    case v of
      VStr s => Ok s
    | VEmpty => Ok ""
    | VNum r => Ok (OdfUnit.formatReal r)
    | VBool true => Ok "TRUE"
    | VBool false => Ok "FALSE"
    | VErr e => Bad e
    | VArray ((x :: _) :: _) => toStr x
    | VArray _ => Bad ErrValue

  fun toBool (v : value) : (bool, formula_error) res =
    case v of
      VBool b => Ok b
    | VEmpty => Ok false
    | VNum r => Ok (not (Real.== (r, 0.0)))
    | VStr s =>
        let val u = toUpperAscii (Ascii.trim s)
        in if u = "TRUE" then Ok true else if u = "FALSE" then Ok false else Bad ErrValue end
    | VErr e => Bad e
    | VArray ((x :: _) :: _) => toBool x
    | VArray _ => Bad ErrValue

  fun flattenValues (vs : value list) : value list =
    List.concat (List.map (fn VArray rows => List.concat rows | v => [v]) vs)

  fun extractNums (vs : value list) : (real list, formula_error) res =
    let
      fun lp ([], acc) = Ok (List.rev acc)
        | lp (VErr e :: _, _) = Bad e
        | lp (VNum r :: rest, acc) = lp (rest, r :: acc)
        | lp (_ :: rest, acc) = lp (rest, acc)
    in lp (flattenValues vs, []) end

  fun compareVals (a : value, b : value) : int =
    case (a, b) of
      (VNum x, VNum y) => if x < y then ~1 else if x > y then 1 else 0
    | (VStr x, VStr y) =>
        (case String.compare (toUpperAscii x, toUpperAscii y) of LESS => ~1 | EQUAL => 0 | GREATER => 1)
    | (VBool x, VBool y) => if x = y then 0 else if not x then ~1 else 1
    | (VEmpty, VEmpty) => 0
    | (VEmpty, VNum y) => if 0.0 < y then ~1 else if 0.0 > y then 1 else 0
    | (VNum x, VEmpty) => if x < 0.0 then ~1 else if x > 0.0 then 1 else 0
    | (VEmpty, VStr y) => if "" = y then 0 else ~1
    | (VStr x, VEmpty) => if x = "" then 0 else 1
    | _ =>
        let
          fun rank VEmpty = 0 | rank (VNum _) = 1 | rank (VStr _) = 2 | rank (VBool _) = 3 | rank _ = 4
        in
          case Int.compare (rank a, rank b) of LESS => ~1 | EQUAL => 0 | GREATER => 1
        end

  fun matchesCriteria (crit : value, v : value) : bool =
    case crit of
      VStr s =>
        if String.isPrefix ">=" s then
          (case (toNum v, Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (String.extract (s, 2, NONE)))) of
             (Ok x, SOME y) => x >= y | _ => false)
        else if String.isPrefix "<=" s then
          (case (toNum v, Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (String.extract (s, 2, NONE)))) of
             (Ok x, SOME y) => x <= y | _ => false)
        else if String.isPrefix "<>" s then
          not (matchesCriteria (VStr (String.extract (s, 2, NONE)), v))
        else if String.isPrefix ">" s then
          (case (toNum v, Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (String.extract (s, 1, NONE)))) of
             (Ok x, SOME y) => x > y | _ => false)
        else if String.isPrefix "<" s then
          (case (toNum v, Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (String.extract (s, 1, NONE)))) of
             (Ok x, SOME y) => x < y | _ => false)
        else if String.isPrefix "=" s then
          matchesCriteria (VStr (String.extract (s, 1, NONE)), v)
        else
          (case v of
             VStr vs => toUpperAscii vs = toUpperAscii s
           | VNum r =>
               (case Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) s) of
                  SOME y => Real.abs (r - y) < 1.0e~12 | NONE => false)
           | _ => false)
    | _ => compareVals (crit, v) = 0

  fun eval (env : eval_env) (e : expr) : value =
    let
      fun ev x = eval env x
      fun evRef (SingleCell c) =
            let val sh = Option.getOpt (#sheet c, #currentSheet env)
            in #resolveCell env (sh, #row c, #col c) end
        | evRef (CellRange {topLeft, bottomRight}) =
            let
              val sh = Option.getOpt (#sheet topLeft, #currentSheet env)
              val r1 = Int.min (#row topLeft, #row bottomRight)
              val r2 = Int.max (#row topLeft, #row bottomRight)
              val c1 = Int.min (#col topLeft, #col bottomRight)
              val c2 = Int.max (#col topLeft, #col bottomRight)
              val rows = Int.min (r2 - r1 + 1, 10000)
              val cols = Int.min (c2 - c1 + 1, 1000)
            in
              VArray (List.tabulate (rows, fn dr =>
                List.tabulate (cols, fn dc => #resolveCell env (sh, r1 + dr, c1 + dc))))
            end

      fun evalNum1 f a =
        case toNum (ev a) of Bad err => VErr err | Ok x => f x

      fun evalNum2 f (a, b) =
        case (toNum (ev a), toNum (ev b)) of
          (Bad err, _) => VErr err
        | (_, Bad err) => VErr err
        | (Ok x, Ok y) => f (x, y)

      fun evalCall (fnName : string, args : expr list) : value =
        case (fnName, args) of
          ("TRUE", []) => VBool true
        | ("FALSE", []) => VBool false
        | ("NA", []) => VErr ErrNA
        | ("PI", []) => VNum Math.pi
        | ("IF", [condE, thenE]) =>
            (case toBool (ev condE) of
               Bad err => VErr err
             | Ok true => ev thenE
             | Ok false => VBool false)
        | ("IF", [condE, thenE, elseE]) =>
            (case toBool (ev condE) of
               Bad err => VErr err
             | Ok true => ev thenE
             | Ok false => ev elseE)
        | ("IFERROR", [a, fb]) =>
            (case ev a of VErr _ => ev fb | v => v)
        | ("IFNA", [a, fb]) =>
            (case ev a of VErr ErrNA => ev fb | v => v)
        | ("AND", _) =>
            let
              fun lp [] = VBool true
                | lp (v :: rest) =
                    (case v of
                       VEmpty => lp rest
                     | VErr e => VErr e
                     | _ => (case toBool v of Bad e => VErr e | Ok false => VBool false | Ok true => lp rest))
            in lp (flattenValues (List.map ev args)) end
        | ("OR", _) =>
            let
              fun lp [] = VBool false
                | lp (v :: rest) =
                    (case v of
                       VEmpty => lp rest
                     | VErr e => VErr e
                     | _ => (case toBool v of Bad e => VErr e | Ok true => VBool true | Ok false => lp rest))
            in lp (flattenValues (List.map ev args)) end
        | ("NOT", [a]) =>
            (case toBool (ev a) of Bad e => VErr e | Ok b => VBool (not b))
        | ("XOR", _) =>
            let
              fun lp ([], acc) = VBool acc
                | lp (VEmpty :: rest, acc) = lp (rest, acc)
                | lp (VErr e :: _, _) = VErr e
                | lp (v :: rest, acc) =
                    (case toBool v of Bad e => VErr e | Ok b => lp (rest, acc <> b))
            in lp (flattenValues (List.map ev args), false) end
        | ("SUM", _) =>
            (case extractNums (List.map ev args) of
               Bad e => VErr e
             | Ok ns => VNum (List.foldl (op +) 0.0 ns))
        | ("PRODUCT", _) =>
            (case extractNums (List.map ev args) of
               Bad e => VErr e
             | Ok [] => VNum 0.0
             | Ok ns => VNum (List.foldl (op * ) 1.0 ns))
        | ("AVERAGE", _) =>
            (case extractNums (List.map ev args) of
               Bad e => VErr e
             | Ok [] => VErr ErrDiv0
             | Ok ns => VNum (List.foldl (op +) 0.0 ns / Real.fromInt (length ns)))
        | ("COUNT", _) =>
            (case extractNums (List.map ev args) of
               Bad e => VErr e
             | Ok ns => VNum (Real.fromInt (length ns)))
        | ("COUNTA", _) =>
            let val vs = List.filter (fn VEmpty => false | _ => true) (flattenValues (List.map ev args))
            in VNum (Real.fromInt (length vs)) end
        | ("COUNTBLANK", [r]) =>
            let val vs = List.filter (fn VEmpty => true | VStr "" => true | _ => false) (flattenValues [ev r])
            in VNum (Real.fromInt (length vs)) end
        | ("COUNTIF", [rngE, critE]) =>
            let val crit = ev critE
                val cnt = List.length (List.filter (fn v => matchesCriteria (crit, v)) (flattenValues [ev rngE]))
            in VNum (Real.fromInt cnt) end
        | ("SUMIF", [rngE, critE]) =>
            let val crit = ev critE
                val matched = List.filter (fn v => matchesCriteria (crit, v)) (flattenValues [ev rngE])
            in case extractNums matched of Bad e => VErr e | Ok ns => VNum (List.foldl (op +) 0.0 ns) end
        | ("SUMIF", [rngE, critE, sumE]) =>
            let
              val crit = ev critE
              val rvs = flattenValues [ev rngE]
              val svs = flattenValues [ev sumE]
              fun lp ([], _, acc) = VNum acc
                | lp (_, [], acc) = VNum acc
                | lp (rv :: rs, sv :: ss, acc) =
                    if matchesCriteria (crit, rv) then
                      case sv of VNum x => lp (rs, ss, acc + x) | _ => lp (rs, ss, acc)
                    else lp (rs, ss, acc)
            in lp (rvs, svs, 0.0) end
        | ("SUMPRODUCT", a :: rest) =>
            let
              val arrs = List.map (fn x => flattenValues [ev x]) (a :: rest)
              val len = length (hd arrs)
            in
              if not (List.all (fn xs => length xs = len) arrs) then VErr ErrValue
              else
                let
                  fun at i =
                    List.foldl (fn (xs, prod) =>
                      case List.nth (xs, i) of VNum x => prod * x | _ => 0.0) 1.0 arrs
                  fun sumI (i, acc) = if i >= len then VNum acc else sumI (i + 1, acc + at i)
                in sumI (0, 0.0) end
            end
        | ("MIN", _) =>
            (case extractNums (List.map ev args) of
               Bad e => VErr e
             | Ok [] => VNum 0.0
             | Ok (x :: xs) => VNum (List.foldl Real.min x xs))
        | ("MAX", _) =>
            (case extractNums (List.map ev args) of
               Bad e => VErr e
             | Ok [] => VNum 0.0
             | Ok (x :: xs) => VNum (List.foldl Real.max x xs))
        | ("MEDIAN", _) =>
            (case extractNums (List.map ev args) of
               Bad e => VErr e
             | Ok [] => VErr ErrNum
             | Ok ns =>
                 let
                   val sorted = ListSort.sort Real.compare ns
                   val k = length sorted
                 in
                   if k mod 2 = 1 then VNum (List.nth (sorted, k div 2))
                   else VNum ((List.nth (sorted, k div 2 - 1) + List.nth (sorted, k div 2)) / 2.0)
                 end)
        | ("STDEV", _) =>
            (case extractNums (List.map ev args) of
               Bad e => VErr e
             | Ok ns =>
                 if length ns < 2 then VErr ErrDiv0
                 else
                   let
                     val n = Real.fromInt (length ns)
                     val mean = List.foldl (op +) 0.0 ns / n
                     val ss = List.foldl (fn (x, a) => a + (x - mean) * (x - mean)) 0.0 ns
                   in VNum (Math.sqrt (ss / (n - 1.0))) end)
        | ("ABS", [a]) => evalNum1 (VNum o Real.abs) a
        | ("SIGN", [a]) => evalNum1 (fn x => VNum (if x > 0.0 then 1.0 else if x < 0.0 then ~1.0 else 0.0)) a
        | ("INT", [a]) => evalNum1 (fn x => VNum (Real.fromInt (Real.floor x))) a
        | ("TRUNC", [a]) => evalNum1 (fn x => VNum (Real.realTrunc x)) a
        | ("ROUND", [a, d]) =>
            evalNum2 (fn (x, p) =>
              let val f = Math.pow (10.0, Real.realTrunc p)
              in VNum (Real.fromInt (Real.round (x * f)) / f) end) (a, d)
        | ("SQRT", [a]) => evalNum1 (fn x => if x < 0.0 then VErr ErrNum else VNum (Math.sqrt x)) a
        | ("POWER", [a, b]) => evalNum2 (fn (x, y) => VNum (Math.pow (x, y))) (a, b)
        | ("MOD", [a, b]) => evalNum2 (fn (x, y) => if Real.== (y, 0.0) then VErr ErrDiv0 else VNum (x - y * Real.fromInt (Real.floor (x / y)))) (a, b)
        | ("EXP", [a]) => evalNum1 (VNum o Math.exp) a
        | ("LN", [a]) => evalNum1 (fn x => if x <= 0.0 then VErr ErrNum else VNum (Math.ln x)) a
        | ("LOG10", [a]) => evalNum1 (fn x => if x <= 0.0 then VErr ErrNum else VNum (Math.log10 x)) a
        | ("LOG", [a]) => evalNum1 (fn x => if x <= 0.0 then VErr ErrNum else VNum (Math.log10 x)) a
        | ("LOG", [a, b]) => evalNum2 (fn (x, y) => if x <= 0.0 orelse y <= 0.0 orelse Real.== (y, 1.0) then VErr ErrNum else VNum (Math.ln x / Math.ln y)) (a, b)
        | ("SIN", [a]) => evalNum1 (VNum o Math.sin) a
        | ("COS", [a]) => evalNum1 (VNum o Math.cos) a
        | ("TAN", [a]) => evalNum1 (VNum o Math.tan) a
        | ("DEGREES", [a]) => evalNum1 (fn x => VNum (x * 180.0 / Math.pi)) a
        | ("RADIANS", [a]) => evalNum1 (fn x => VNum (x * Math.pi / 180.0)) a
        | ("ISBLANK", [a]) => (case ev a of VEmpty => VBool true | _ => VBool false)
        | ("ISNUMBER", [a]) => (case ev a of VNum _ => VBool true | _ => VBool false)
        | ("ISTEXT", [a]) => (case ev a of VStr _ => VBool true | _ => VBool false)
        | ("ISLOGICAL", [a]) => (case ev a of VBool _ => VBool true | _ => VBool false)
        | ("ISERROR", [a]) => (case ev a of VErr _ => VBool true | _ => VBool false)
        | ("ISNA", [a]) => (case ev a of VErr ErrNA => VBool true | _ => VBool false)
        | ("CONCATENATE", _) =>
            let
              fun lp ([], acc) = VStr (String.concat (List.rev acc))
                | lp (v :: rest, acc) =
                    case toStr v of Bad e => VErr e | Ok s => lp (rest, s :: acc)
            in lp (flattenValues (List.map ev args), []) end
        | ("CONCAT", _) => evalCall ("CONCATENATE", args)
        | ("LEN", [a]) => (case toStr (ev a) of Bad e => VErr e | Ok s => VNum (Real.fromInt (size s)))
        | ("LOWER", [a]) => (case toStr (ev a) of Bad e => VErr e | Ok s => VStr (CharVector.map Char.toLower s))
        | ("UPPER", [a]) => (case toStr (ev a) of Bad e => VErr e | Ok s => VStr (toUpperAscii s))
        | ("TRIM", [a]) => (case toStr (ev a) of Bad e => VErr e | Ok s => VStr (Ascii.trim s))
        | ("LEFT", [a, nE]) =>
            (case (toStr (ev a), toNum (ev nE)) of
               (Ok s, Ok n) =>
                 let val k = Int.min (size s, Int.max (0, Real.floor n))
                 in VStr (String.substring (s, 0, k)) end
             | (Bad e, _) => VErr e | (_, Bad e) => VErr e)
        | ("RIGHT", [a, nE]) =>
            (case (toStr (ev a), toNum (ev nE)) of
               (Ok s, Ok n) =>
                 let val k = Int.min (size s, Int.max (0, Real.floor n))
                 in VStr (String.substring (s, size s - k, k)) end
             | (Bad e, _) => VErr e | (_, Bad e) => VErr e)
        | ("MID", [a, sE, lE]) =>
            (case (toStr (ev a), toNum (ev sE), toNum (ev lE)) of
               (Ok s, Ok st, Ok ln) =>
                 let
                   val start0 = Real.floor st - 1
                   val want = Real.floor ln
                 in
                   if start0 < 0 orelse want < 0 then VErr ErrValue
                   else if start0 >= size s then VStr ""
                   else VStr (String.substring (s, start0, Int.min (want, size s - start0)))
                 end
             | _ => VErr ErrValue)
        | ("EXACT", [a, b]) =>
            (case (toStr (ev a), toStr (ev b)) of
               (Ok x, Ok y) => VBool (x = y)
             | (Bad e, _) => VErr e | (_, Bad e) => VErr e)
        | ("DATE", [yE, mE, dE]) =>
            (case (toNum (ev yE), toNum (ev mE), toNum (ev dE)) of
               (Ok yr, Ok mo, Ok dy) =>
                 (let
                    val y0 = Real.floor yr
                    val m0 = Real.floor mo
                    val d0 = Real.floor dy
                    val adjY = y0 + (m0 - 1) div 12
                    val adjM = ((m0 - 1) mod 12 + 12) mod 12 + 1
                    val base = CivilDate.fromYmd {year = adjY, month = adjM, day = 1}
                    val target = CivilDate.fromRataDie (CivilDate.toRataDie base + d0 - 1)
                  in VNum (dateToSerial (#nullDate env) target) end
                  handle _ => VErr ErrNum)
             | _ => VErr ErrValue)
        | ("YEAR", [a]) => evalNum1 (fn s => VNum (Real.fromInt (#year (CivilDate.toYmd (serialToDate (#nullDate env) s))))) a
        | ("MONTH", [a]) => evalNum1 (fn s => VNum (Real.fromInt (#month (CivilDate.toYmd (serialToDate (#nullDate env) s))))) a
        | ("DAY", [a]) => evalNum1 (fn s => VNum (Real.fromInt (#day (CivilDate.toYmd (serialToDate (#nullDate env) s))))) a
        | ("DAYS", [endE, startE]) => evalNum2 (fn (e, s) => VNum (Real.fromInt (Real.floor e - Real.floor s))) (endE, startE)
        | ("INDEX", [arrE, rE, cE]) =>
            (case (ev arrE, toNum (ev rE), toNum (ev cE)) of
               (VArray rows, Ok r, Ok c) =>
                 let val ri = Real.floor r - 1 val ci = Real.floor c - 1
                 in
                   if ri >= 0 andalso ri < length rows then
                     let val row = List.nth (rows, ri)
                     in if ci >= 0 andalso ci < length row then List.nth (row, ci) else VErr ErrRef end
                   else VErr ErrRef
                 end
             | _ => VErr ErrValue)
        | ("VLOOKUP", keyE :: tblE :: colE :: rest) =>
            let
              val exact =
                case rest of
                  [mE] => (case toBool (ev mE) of Ok b => not b | _ => true)
                | _ => false
              val key = ev keyE
            in
              case (ev tblE, toNum (ev colE)) of
                (VArray rows, Ok c) =>
                  let
                    val ci = Real.floor c - 1
                    fun findExact [] = VErr ErrNA
                      | findExact (r :: rs) =
                          if not (null r) andalso compareVals (hd r, key) = 0 then
                            if ci >= 0 andalso ci < length r then List.nth (r, ci) else VErr ErrRef
                          else findExact rs
                    fun findApprox ([], bestOpt) =
                          (case bestOpt of
                             NONE => VErr ErrNA
                           | SOME r => if ci >= 0 andalso ci < length r then List.nth (r, ci) else VErr ErrRef)
                      | findApprox (r :: rs, bestOpt) =
                          if not (null r) andalso compareVals (hd r, key) <= 0 then
                            findApprox (rs, SOME r)
                          else findApprox (rs, bestOpt)
                  in if exact then findExact rows else findApprox (rows, NONE) end
              | _ => VErr ErrValue
            end
        | ("MATCH", keyE :: rngE :: rest) =>
            let
              val matchType = case rest of [mE] => (case toNum (ev mE) of Ok x => Real.floor x | _ => 1) | _ => 1
              val key = ev keyE
              val vs = flattenValues [ev rngE]
              fun find0 (_, []) = VErr ErrNA
                | find0 (i, x :: xs) = if compareVals (x, key) = 0 then VNum (Real.fromInt i) else find0 (i + 1, xs)
              fun findLe (_, [], best) = (case best of SOME i => VNum (Real.fromInt i) | NONE => VErr ErrNA)
                | findLe (i, x :: xs, best) = if compareVals (x, key) <= 0 then findLe (i + 1, xs, SOME i) else findLe (i + 1, xs, best)
            in if matchType = 0 then find0 (1, vs) else findLe (1, vs, NONE) end
        | ("PMT", [rateE, nperE, pvE]) =>
            (case (toNum (ev rateE), toNum (ev nperE), toNum (ev pvE)) of
               (Ok r, Ok n, Ok pv) =>
                 if Real.== (n, 0.0) then VErr ErrDiv0
                 else if Real.== (r, 0.0) then VNum (~pv / n)
                 else
                   let val f = Math.pow (1.0 + r, n)
                   in VNum (~pv * r * f / (f - 1.0)) end
             | _ => VErr ErrValue)
        | ("NPV", rateE :: cfEs) =>
            (case (toNum (ev rateE), extractNums (List.map ev cfEs)) of
               (Ok r, Ok cfs) =>
                 let
                   fun lp (_, [], acc) = VNum acc
                     | lp (t, c :: rest, acc) = lp (t + 1, rest, acc + c / Math.pow (1.0 + r, Real.fromInt t))
                 in lp (1, cfs, 0.0) end
             | _ => VErr ErrValue)
        | ("FV", [rateE, nperE, pmtE, pvE]) =>
            (case (toNum (ev rateE), toNum (ev nperE), toNum (ev pmtE), toNum (ev pvE)) of
               (Ok r, Ok n, Ok pmt, Ok pv) =>
                 if Real.== (r, 0.0) then VNum (~(pv + pmt * n))
                 else
                   let val f = Math.pow (1.0 + r, n)
                   in VNum (~(pv * f + pmt * (f - 1.0) / r)) end
             | _ => VErr ErrValue)
        | ("PV", [rateE, nperE, pmtE]) =>
            (case (toNum (ev rateE), toNum (ev nperE), toNum (ev pmtE)) of
               (Ok r, Ok n, Ok pmt) =>
                 if Real.== (r, 0.0) then VNum (~(pmt * n))
                 else
                   let val f = Math.pow (1.0 + r, ~n)
                   in VNum (~(pmt * (1.0 - f) / r)) end
             | _ => VErr ErrValue)
        | ("CHOOSE", idxE :: choices) =>
            (case toNum (ev idxE) of
               Ok x =>
                 let val k = Real.floor x - 1
                 in if k >= 0 andalso k < length choices then ev (List.nth (choices, k)) else VErr ErrValue end
             | Bad e => VErr e)
        | ("ROW", []) => VNum (Real.fromInt (#row (#currentCell env)))
        | ("COLUMN", []) => VNum (Real.fromInt (#col (#currentCell env)))
        | _ => VErr ErrName
    in
      case e of
        ENum r => VNum r
      | EStr s => VStr s
      | EBool b => VBool b
      | EErr err => VErr err
      | ERef ar => evRef ar
      | EName nm =>
          (case #resolveName env nm of
             SOME def => ev def
           | NONE => VErr ErrName)
      | EArray rows => VArray (List.map (List.map ev) rows)
      | EMissingArg => VEmpty
      | EUnary ("+", a) => evalNum1 VNum a
      | EUnary ("-", a) => evalNum1 (fn x => VNum (~x)) a
      | EUnary (_, _) => VErr ErrValue
      | EPostfix ("%", a) => evalNum1 (fn x => VNum (x / 100.0)) a
      | EPostfix (_, _) => VErr ErrValue
      | EBinary ("+", a, b) => evalNum2 (fn (x, y) => VNum (x + y)) (a, b)
      | EBinary ("-", a, b) => evalNum2 (fn (x, y) => VNum (x - y)) (a, b)
      | EBinary ("*", a, b) => evalNum2 (fn (x, y) => VNum (x * y)) (a, b)
      | EBinary ("/", a, b) => evalNum2 (fn (x, y) => if Real.== (y, 0.0) then VErr ErrDiv0 else VNum (x / y)) (a, b)
      | EBinary ("^", a, b) => evalNum2 (fn (x, y) => VNum (Math.pow (x, y))) (a, b)
      | EBinary ("&", a, b) =>
          (case (toStr (ev a), toStr (ev b)) of
             (Ok x, Ok y) => VStr (x ^ y)
           | (Bad err, _) => VErr err
           | (_, Bad err) => VErr err)
      | EBinary (opS, a, b) =>
          let val va = ev a val vb = ev b
          in
            case (va, vb) of
              (VErr err, _) => VErr err
            | (_, VErr err) => VErr err
            | _ =>
                let val c = compareVals (va, vb)
                in
                  case opS of
                    "="  => VBool (c = 0)
                  | "<>" => VBool (c <> 0)
                  | "<"  => VBool (c < 0)
                  | "<=" => VBool (c <= 0)
                  | ">"  => VBool (c > 0)
                  | ">=" => VBool (c >= 0)
                  | _ => VErr ErrValue
                end
          end
      | ECall (nm, args) => evalCall (nm, args)
    end
end
