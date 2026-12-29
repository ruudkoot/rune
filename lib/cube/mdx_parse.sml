(* Recursive-descent and Pratt-precedence parser for SSAS 2005+ / Mondrian MDX
   statements (`SELECT`, `DRILLTHROUGH`, `UPDATE CUBE`), standalone MDX
   expressions, MUN identifiers, and pass-based `SCOPE`/`FREEZE` MDX scripts.

   Implements: MDX_PARSE *)
structure MdxParse :> MDX_PARSE =
struct
  (* ---- Errors & Spans ---- *)

  type span = SourcePos.span

  exception SyntaxError of {span : span, message : string}

  fun syntaxErr (sp : span, msg : string) : 'a =
    raise SyntaxError {span = sp, message = msg}

  (* ---- Keywords & Tokens ---- *)

  datatype kw =
      KwSelect | KwFrom | KwWhere | KwWith
    | KwMember | KwSet | KwCell | KwCalculation | KwFor | KwAs
    | KwOn | KwNon | KwEmpty | KwHaving | KwDimension | KwProperties
    | KwDrillthrough | KwMaxrows | KwFirstrowset | KwReturn
    | KwUpdate | KwCube
    | KwUseEqualAlloc | KwUseEqualIncr | KwUseWeightedAlloc | KwUseWeightedIncr | KwBy
    | KwCalculate | KwScope | KwEnd | KwFreeze | KwThis | KwCreate
    | KwCase | KwWhen | KwThen | KwElse
    | KwAnd | KwOr | KwXor | KwNot | KwIs
    | KwNull | KwTrue | KwFalse

  datatype tok_kind =
      TokKw of kw * string
    | TokIdent of string
    | TokBracketed of string
    | TokString of string
    | TokInt of Int64.int
    | TokReal of real
    | TokAmp
    | TokLParen | TokRParen | TokLBrace | TokRBrace
    | TokComma | TokDot | TokColon | TokSemi
    | TokPlus | TokMinus | TokStar | TokSlash | TokCaret | TokConcat
    | TokEq | TokNe | TokLt | TokLe | TokGt | TokGe
    | TokEof

  type token = {kind : tok_kind, span : span}

  val upperAscii = CubeUtil.upperAscii

  fun lookupKw (raw : string) : kw option =
    case upperAscii raw of
      "SELECT" => SOME KwSelect
    | "FROM" => SOME KwFrom
    | "WHERE" => SOME KwWhere
    | "WITH" => SOME KwWith
    | "MEMBER" => SOME KwMember
    | "SET" => SOME KwSet
    | "CELL" => SOME KwCell
    | "CALCULATION" => SOME KwCalculation
    | "FOR" => SOME KwFor
    | "AS" => SOME KwAs
    | "ON" => SOME KwOn
    | "NON" => SOME KwNon
    | "EMPTY" => SOME KwEmpty
    | "HAVING" => SOME KwHaving
    | "DIMENSION" => SOME KwDimension
    | "PROPERTIES" => SOME KwProperties
    | "DRILLTHROUGH" => SOME KwDrillthrough
    | "MAXROWS" => SOME KwMaxrows
    | "FIRSTROWSET" => SOME KwFirstrowset
    | "RETURN" => SOME KwReturn
    | "UPDATE" => SOME KwUpdate
    | "CUBE" => SOME KwCube
    | "USE_EQUAL_ALLOCATION" => SOME KwUseEqualAlloc
    | "USE_EQUAL_INCREMENT" => SOME KwUseEqualIncr
    | "USE_WEIGHTED_ALLOCATION" => SOME KwUseWeightedAlloc
    | "USE_WEIGHTED_INCREMENT" => SOME KwUseWeightedIncr
    | "BY" => SOME KwBy
    | "CALCULATE" => SOME KwCalculate
    | "SCOPE" => SOME KwScope
    | "END" => SOME KwEnd
    | "FREEZE" => SOME KwFreeze
    | "THIS" => SOME KwThis
    | "CREATE" => SOME KwCreate
    | "CASE" => SOME KwCase
    | "WHEN" => SOME KwWhen
    | "THEN" => SOME KwThen
    | "ELSE" => SOME KwElse
    | "AND" => SOME KwAnd
    | "OR" => SOME KwOr
    | "XOR" => SOME KwXor
    | "NOT" => SOME KwNot
    | "IS" => SOME KwIs
    | "NULL" => SOME KwNull
    | "TRUE" => SOME KwTrue
    | "FALSE" => SOME KwFalse
    | _ => NONE

  (* ---- Lexer ---- *)

  fun isDigit (c : char) : bool = c >= #"0" andalso c <= #"9"

  fun isIdentStart (c : char) : bool =
    (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z") orelse c = #"_"

  fun isIdentCont (c : char) : bool =
    isIdentStart c orelse isDigit c orelse c = #"$"

  fun tokenize (input : string) : token vector =
    let
      val n = String.size input
      val acc : token list ref = ref []

      fun charAt i = String.sub (input, i)

      fun adv (i, line, col) =
        if i >= n then (i, line, col)
        else if charAt i = #"\n" then (i + 1, line + 1, 1)
        else (i + 1, line, col + 1)

      fun skipLineComment (i, line, col) =
        if i >= n then (i, line, col)
        else if charAt i = #"\n" then adv (i, line, col)
        else skipLineComment (adv (i, line, col))

      fun skipBlockComment (startSp, i, line, col) =
        if i >= n then
          syntaxErr (startSp, "Unterminated block comment")
        else if charAt i = #"*" andalso i + 1 < n andalso charAt (i + 1) = #"/" then
          adv (adv (i, line, col))
        else
          skipBlockComment (startSp, i + 1,
            if charAt i = #"\n" then line + 1 else line,
            if charAt i = #"\n" then 1 else col + 1)

      fun scanBracketed (startSp, i, line, col, buf) =
        if i >= n then
          syntaxErr (startSp, "Unterminated bracketed identifier")
        else
          let val c = charAt i
          in
            if c = #"]" then
              if i + 1 < n andalso charAt (i + 1) = #"]" then
                (CharBuf.pushChar (buf, #"]");
                 scanBracketed (startSp, i + 2, line, col + 2, buf))
              else
                (TokBracketed (CharBuf.toString buf), i + 1, line, col + 1)
            else
              let val (i', l', c') = adv (i, line, col)
              in
                CharBuf.pushChar (buf, c);
                scanBracketed (startSp, i', l', c', buf)
              end
          end

      fun scanQuoted (quoteChar : char, startSp, i, line, col, buf) =
        if i >= n then
          syntaxErr (startSp, "Unterminated string literal")
        else
          let val c = charAt i
          in
            if c = quoteChar then
              if i + 1 < n andalso charAt (i + 1) = quoteChar then
                (CharBuf.pushChar (buf, quoteChar);
                 scanQuoted (quoteChar, startSp, i + 2, line, col + 2, buf))
              else
                (TokString (CharBuf.toString buf), i + 1, line, col + 1)
            else
              let val (i', l', c') = adv (i, line, col)
              in
                CharBuf.pushChar (buf, c);
                scanQuoted (quoteChar, startSp, i', l', c', buf)
              end
          end

      fun scanDigits (i, line, col) =
        if i < n andalso isDigit (charAt i) then
          scanDigits (i + 1, line, col + 1)
        else
          (i, line, col)

      fun normalizeDecimal (s : string) : string =
        let
          val len = String.size s
          fun findDot k =
            if k >= len then ~1
            else if String.sub (s, k) = #"." then k
            else findDot (k + 1)
          val d = findDot 0
        in
          if d < 0 then s
          else if d + 1 >= len then s ^ "0"
          else if isDigit (String.sub (s, d + 1)) then s
          else String.substring (s, 0, d + 1) ^ "0" ^ String.substring (s, d + 1, len - d - 1)
        end

      fun hasExpDigitsAt (idx : int) : bool =
        if idx >= n orelse (charAt idx <> #"e" andalso charAt idx <> #"E") then false
        else
          let
            val idx1 =
              if idx + 1 < n andalso (charAt (idx + 1) = #"+" orelse charAt (idx + 1) = #"-") then
                idx + 2
              else idx + 1
          in
            idx1 < n andalso isDigit (charAt idx1)
          end

      fun scanNumber (startSp, startIdx, i, line, col, sawDotStart) =
        let
          val (i1, l1, c1) = scanDigits (i, line, col)
          val (hasDot, i2, l2, c2) =
            if not sawDotStart andalso i1 < n andalso charAt i1 = #"." then
              if i1 + 1 < n andalso isDigit (charAt (i1 + 1)) then
                let val (ia, la, ca) = scanDigits (i1 + 1, l1, c1 + 1)
                in (true, ia, la, ca)
                end
              else if hasExpDigitsAt (i1 + 1) then
                (true, i1 + 1, l1, c1 + 1)
              else if i1 + 1 >= n orelse (not (isIdentStart (charAt (i1 + 1))) andalso charAt (i1 + 1) <> #".") then
                (true, i1 + 1, l1, c1 + 1)
              else
                (sawDotStart, i1, l1, c1)
            else
              (sawDotStart, i1, l1, c1)
          val (hasExp, i3, l3, c3) =
            if i2 < n andalso (charAt i2 = #"e" orelse charAt i2 = #"E") then
              let
                val (ie0, le0, ce0) = (i2 + 1, l2, c2 + 1)
                val (ie1, le1, ce1) =
                  if ie0 < n andalso (charAt ie0 = #"+" orelse charAt ie0 = #"-") then
                    (ie0 + 1, le0, ce0 + 1)
                  else
                    (ie0, le0, ce0)
                val (ie2, le2, ce2) = scanDigits (ie1, le1, ce1)
              in
                if ie2 = ie1 then
                  syntaxErr (startSp, "Malformed numeric exponent")
                else
                  (true, ie2, le2, ce2)
              end
            else
              (false, i2, l2, c2)
          val raw = String.substring (input, startIdx, i3 - startIdx)
          val kind =
            if hasDot orelse hasExp then
              let
                val norm = normalizeDecimal (if sawDotStart then "0" ^ raw else raw)
              in
                case Real.fromString norm of
                  SOME r =>
                    if Real.isFinite r then TokReal r
                    else syntaxErr (startSp, "Non-finite numeric literal: " ^ raw)
                | NONE => syntaxErr (startSp, "Invalid numeric literal: " ^ raw)
              end
            else
              let
                val intOpt = (Int64.fromString raw) handle General.Overflow => NONE
              in
                case intOpt of
                  SOME k => TokInt k
                | NONE =>
                    (case Real.fromString raw of
                       SOME r =>
                         if Real.isFinite r then TokReal r
                         else syntaxErr (startSp, "Numeric literal overflow: " ^ raw)
                     | NONE => syntaxErr (startSp, "Invalid integer literal: " ^ raw))
              end
        in
          (kind, i3, l3, c3)
        end

      fun scanIdent (startIdx, i, line, col) =
        if i < n andalso isIdentCont (charAt i) then
          scanIdent (startIdx, i + 1, line, col + 1)
        else
          let
            val raw = String.substring (input, startIdx, i - startIdx)
            val kind =
              case lookupKw raw of
                SOME kw => TokKw (kw, raw)
              | NONE => TokIdent raw
          in
            (kind, i, line, col)
          end

      fun emit (kind, sp) =
        acc := {kind = kind, span = sp} :: !acc

      fun mkSpan (l, c, i) : span =
        {source = NONE,
         startPos = {byteOffset = IntInf.fromInt i, bitOffset = 0, line = l, column = c},
         endPos = {byteOffset = IntInf.fromInt i, bitOffset = 0, line = l, column = c}}

      fun loop (i, line, col) =
        if i >= n then
          emit (TokEof, mkSpan (line, col, i))
        else
          let
            val c = charAt i
            val sp = mkSpan (line, col, i)
          in
            if c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n" then
              loop (adv (i, line, col))
            else if c = #"-" andalso i + 1 < n andalso charAt (i + 1) = #"-" then
              loop (skipLineComment (i + 2, line, col + 2))
            else if c = #"/" andalso i + 1 < n andalso charAt (i + 1) = #"/" then
              loop (skipLineComment (i + 2, line, col + 2))
            else if c = #"/" andalso i + 1 < n andalso charAt (i + 1) = #"*" then
              loop (skipBlockComment (sp, i + 2, line, col + 2))
            else if c = #"[" then
              let
                val buf = CharBuf.new 32
                val (kind, i', l', c') = scanBracketed (sp, i + 1, line, col + 1, buf)
              in
                emit (kind, sp);
                loop (i', l', c')
              end
            else if c = #"'" orelse c = #"\"" then
              let
                val buf = CharBuf.new 32
                val (kind, i', l', c') = scanQuoted (c, sp, i + 1, line, col + 1, buf)
              in
                emit (kind, sp);
                loop (i', l', c')
              end
            else if isDigit c then
              let val (kind, i', l', c') = scanNumber (sp, i, i, line, col, false)
              in emit (kind, sp); loop (i', l', c')
              end
            else if c = #"." andalso i + 1 < n andalso isDigit (charAt (i + 1)) then
              let val (kind, i', l', c') = scanNumber (sp, i, i + 1, line, col + 1, true)
              in emit (kind, sp); loop (i', l', c')
              end
            else if isIdentStart c then
              let val (kind, i', l', c') = scanIdent (i, i + 1, line, col + 1)
              in emit (kind, sp); loop (i', l', c')
              end
            else
              case c of
                #"&" => (emit (TokAmp, sp); loop (i + 1, line, col + 1))
              | #"(" => (emit (TokLParen, sp); loop (i + 1, line, col + 1))
              | #")" => (emit (TokRParen, sp); loop (i + 1, line, col + 1))
              | #"{" => (emit (TokLBrace, sp); loop (i + 1, line, col + 1))
              | #"}" => (emit (TokRBrace, sp); loop (i + 1, line, col + 1))
              | #"," => (emit (TokComma, sp); loop (i + 1, line, col + 1))
              | #"." => (emit (TokDot, sp); loop (i + 1, line, col + 1))
              | #":" => (emit (TokColon, sp); loop (i + 1, line, col + 1))
              | #";" => (emit (TokSemi, sp); loop (i + 1, line, col + 1))
              | #"+" => (emit (TokPlus, sp); loop (i + 1, line, col + 1))
              | #"-" => (emit (TokMinus, sp); loop (i + 1, line, col + 1))
              | #"*" => (emit (TokStar, sp); loop (i + 1, line, col + 1))
              | #"/" => (emit (TokSlash, sp); loop (i + 1, line, col + 1))
              | #"^" => (emit (TokCaret, sp); loop (i + 1, line, col + 1))
              | #"=" => (emit (TokEq, sp); loop (i + 1, line, col + 1))
              | #"|" =>
                  if i + 1 < n andalso charAt (i + 1) = #"|" then
                    (emit (TokConcat, sp); loop (i + 2, line, col + 2))
                  else
                    syntaxErr (sp, "Expected '||' after '|'")
              | #"<" =>
                  if i + 1 < n andalso charAt (i + 1) = #">" then
                    (emit (TokNe, sp); loop (i + 2, line, col + 2))
                  else if i + 1 < n andalso charAt (i + 1) = #"=" then
                    (emit (TokLe, sp); loop (i + 2, line, col + 2))
                  else
                    (emit (TokLt, sp); loop (i + 1, line, col + 1))
              | #">" =>
                  if i + 1 < n andalso charAt (i + 1) = #"=" then
                    (emit (TokGe, sp); loop (i + 2, line, col + 2))
                  else
                    (emit (TokGt, sp); loop (i + 1, line, col + 1))
              | #"!" =>
                  if i + 1 < n andalso charAt (i + 1) = #"=" then
                    (emit (TokNe, sp); loop (i + 2, line, col + 2))
                  else
                    syntaxErr (sp, "Unexpected character '!'")
              | _ =>
                  syntaxErr (sp, "Unexpected character '" ^ String.str c ^ "'")
          end
    in
      loop (0, 1, 1);
      Vector.fromList (List.rev (!acc))
    end

  (* ---- Parser State & Helpers ---- *)

  type state = {
    toks : token vector,
    pos : int ref,
    depth : int ref,
    maxDepth : int
  }

  fun makeState (limits : CubeVal.limits, input : string) : state =
    let
      val () =
        if String.size input > #maxSchemaBytes limits then
          syntaxErr (SourcePos.emptySpan, "MDX input exceeds maxSchemaBytes")
        else ()
      val toks = tokenize input
    in
      {toks = toks, pos = ref 0, depth = ref 0, maxDepth = #maxXmlDepth limits}
    end

  fun peek (st : state) : token =
    let
      val p = !(#pos st)
      val len = Vector.length (#toks st)
    in
      if p < len then Vector.sub (#toks st, p)
      else Vector.sub (#toks st, len - 1)
    end

  fun peekAt (st : state, k : int) : token =
    let
      val p = !(#pos st) + k
      val len = Vector.length (#toks st)
    in
      if p < len then Vector.sub (#toks st, p)
      else Vector.sub (#toks st, len - 1)
    end

  fun advance (st : state) : token =
    let
      val t = peek st
      val len = Vector.length (#toks st)
    in
      if !(#pos st) + 1 < len then #pos st := !(#pos st) + 1 else ();
      t
    end

  fun curSpan (st : state) : span = #span (peek st)

  fun withDepth (st : state, f : unit -> 'a) : 'a =
    let
      val d = !(#depth st) + 1
      val () =
        if d > #maxDepth st then
          syntaxErr (curSpan st, "MDX nesting depth exceeds maxXmlDepth")
        else ()
      val () = #depth st := d
    in
      (f () before (#depth st := d - 1))
      handle ex => (#depth st := d - 1; raise ex)
    end

  fun isKw (k : kw, t : token) : bool =
    case #kind t of
      TokKw (k', _) => k = k'
    | _ => false

  fun expectKw (st : state, k : kw, name : string) : unit =
    let val t = peek st
    in
      if isKw (k, t) then ignore (advance st)
      else syntaxErr (#span t, "Expected keyword " ^ name)
    end

  fun expectKind (st : state, pred : tok_kind -> bool, msg : string) : token =
    let val t = peek st
    in
      if pred (#kind t) then advance st
      else syntaxErr (#span t, msg)
    end

  fun expectLParen (st : state) : unit =
    ignore (expectKind (st, fn TokLParen => true | _ => false, "Expected '('"))

  fun expectRParen (st : state) : unit =
    ignore (expectKind (st, fn TokRParen => true | _ => false, "Expected ')'"))

  fun expectEq (st : state) : unit =
    ignore (expectKind (st, fn TokEq => true | _ => false, "Expected '='"))

  fun tokenAsName (t : token) : string option =
    case #kind t of
      TokIdent s => SOME s
    | TokKw (_, raw) => SOME raw
    | _ => NONE

  fun parseNameOrBracketed (st : state) : string =
    let val t = peek st
    in
      case #kind t of
        TokBracketed s => (ignore (advance st); s)
      | TokIdent s => (ignore (advance st); s)
      | TokKw (_, raw) => (ignore (advance st); raw)
      | _ => syntaxErr (#span t, "Expected identifier or bracketed name")
    end

  fun parseStringLit (st : state) : string =
    let val t = peek st
    in
      case #kind t of
        TokString s => (ignore (advance st); s)
      | _ => syntaxErr (#span t, "Expected string literal")
    end

  fun parseIntLit (st : state) : int =
    let
      val neg =
        case #kind (peek st) of
          TokMinus => (ignore (advance st); true)
        | TokPlus => (ignore (advance st); false)
        | _ => false
      val t = peek st
    in
      case #kind t of
        TokInt k =>
          (ignore (advance st);
           (let val v = if neg then Int64.~ k else k
            in Int64.toInt v
            end)
           handle General.Overflow => syntaxErr (#span t, "Integer out of range"))
      | _ => syntaxErr (#span t, "Expected integer literal")
    end

  (* Known MDX postfix property names (not treated as MUN continuation when unbracketed after a MUN). *)
  fun isKnownMdxProp (s : string) : bool =
    case upperAscii s of
      "MEMBERS" => true
    | "ALLMEMBERS" => true
    | "CHILDREN" => true
    | "PARENT" => true
    | "FIRSTCHILD" => true
    | "LASTCHILD" => true
    | "FIRSTSIBLING" => true
    | "LASTSIBLING" => true
    | "SIBLINGS" => true
    | "NEXTMEMBER" => true
    | "PREVMEMBER" => true
    | "DATAMEMBER" => true
    | "DEFAULTMEMBER" => true
    | "CURRENTMEMBER" => true
    | "LEVEL" => true
    | "HIERARCHY" => true
    | "DIMENSION" => true
    | "NAME" => true
    | "UNIQUENAME" => true
    | "CAPTION" => true
    | "ORDINAL" => true
    | "KEY" => true
    | "VALUE" => true
    | "COUNT" => true
    | _ => false

  (* ---- Key & MUN Segment Parsing ---- *)

  fun parseKeyPart (st : state) : string =
    let val t = peek st
    in
      case #kind t of
        TokBracketed s => (ignore (advance st); s)
      | TokIdent s => (ignore (advance st); s)
      | TokKw (_, raw) => (ignore (advance st); raw)
      | TokInt k =>
          (ignore (advance st);
           String.translate (fn #"~" => "-" | c => String.str c) (Int64.toString k))
      | _ => syntaxErr (#span t, "Expected key value after '&'")
    end

  fun parseKeySegment (st : state) : MdxAst.mun_segment =
    let
      fun loop acc =
        case #kind (peek st) of
          TokAmp =>
            (ignore (advance st);
             loop (parseKeyPart st :: acc))
        | _ => MdxAst.SegKey (List.rev acc)
    in
      loop []
    end

  fun parseOneMunSeg (st : state) : MdxAst.mun_segment =
    let val t = peek st
    in
      case #kind t of
        TokAmp => parseKeySegment st
      | TokBracketed s => (ignore (advance st); MdxAst.SegName s)
      | TokIdent s => (ignore (advance st); MdxAst.SegName s)
      | TokKw (_, raw) => (ignore (advance st); MdxAst.SegName raw)
      | _ => syntaxErr (#span t, "Expected MUN segment")
    end

  fun parseMunSegs (st : state) : MdxAst.mun_segment list =
    let
      val first = parseOneMunSeg st
      fun loop acc =
        case #kind (peek st) of
          TokDot =>
            (ignore (advance st);
             loop (parseOneMunSeg st :: acc))
        | _ => List.rev acc
    in
      loop [first]
    end

  (* ---- Expressions (Pratt Precedence) ---- *)

  fun parseExpr (st : state) : MdxAst.expr =
    parseExprPrec (st, 0)

  and parseArgList (st : state) : MdxAst.expr list =
    withDepth (st, fn () =>
      (expectLParen st;
       case #kind (peek st) of
         TokRParen => (ignore (advance st); [])
       | _ =>
           let
             fun loop acc =
               let
                 val arg =
                   case #kind (peek st) of
                     TokComma => MdxAst.LitVal CubeVal.Empty
                   | _ => parseExpr st
               in
                 case #kind (peek st) of
                   TokComma => (ignore (advance st); loop (arg :: acc))
                 | TokRParen => (ignore (advance st); List.rev (arg :: acc))
                 | _ => syntaxErr (curSpan st, "Expected ',' or ')' in argument list")
               end
           in
             loop []
           end))

  and parseCaseExpr (st : state) : MdxAst.expr =
    withDepth (st, fn () =>
      (expectKw (st, KwCase, "CASE");
       if isKw (KwWhen, peek st) then
         let
           fun loopBranches acc =
             if isKw (KwWhen, peek st) then
               let
                 val () = ignore (advance st)
                 val p = parseExpr st
                 val () = expectKw (st, KwThen, "THEN")
                 val v = parseExpr st
               in
                 loopBranches ((p, v) :: acc)
               end
             else
               List.rev acc
           val branches = loopBranches []
           val elseOpt =
             if isKw (KwElse, peek st) then (ignore (advance st); SOME (parseExpr st))
             else NONE
           val () = expectKw (st, KwEnd, "END")
         in
           MdxAst.CaseSearched (branches, elseOpt)
         end
       else
         let
           val scrut = parseExpr st
           fun loopBranches acc =
             if isKw (KwWhen, peek st) then
               let
                 val () = ignore (advance st)
                 val k = parseExpr st
                 val () = expectKw (st, KwThen, "THEN")
                 val v = parseExpr st
               in
                 loopBranches ((k, v) :: acc)
               end
             else
               List.rev acc
           val branches = loopBranches []
           val () =
             if null branches then syntaxErr (curSpan st, "Expected WHEN in CASE expression")
             else ()
           val elseOpt =
             if isKw (KwElse, peek st) then (ignore (advance st); SOME (parseExpr st))
             else NONE
           val () = expectKw (st, KwEnd, "END")
         in
           MdxAst.CaseSimple (scrut, branches, elseOpt)
         end))

  and parsePrefix (st : state) : MdxAst.expr =
    let val t = peek st
    in
      case #kind t of
        TokKw (KwNot, _) =>
          withDepth (st, fn () =>
            (ignore (advance st);
             MdxAst.UnOp (MdxAst.UnNot, parseExprPrec (st, 3))))
      | TokPlus =>
          withDepth (st, fn () =>
            (ignore (advance st);
             MdxAst.UnOp (MdxAst.UnPos, parseExprPrec (st, 8))))
      | TokMinus =>
          withDepth (st, fn () =>
            (ignore (advance st);
             MdxAst.UnOp (MdxAst.UnNeg, parseExprPrec (st, 8))))
      | TokInt k => (ignore (advance st); MdxAst.LitVal (CubeVal.VInt64 k))
      | TokReal r => (ignore (advance st); MdxAst.LitVal (CubeVal.VReal r))
      | TokString s => (ignore (advance st); MdxAst.LitVal (CubeVal.VString s))
      | TokKw (KwTrue, _) => (ignore (advance st); MdxAst.LitVal (CubeVal.VBool true))
      | TokKw (KwFalse, _) => (ignore (advance st); MdxAst.LitVal (CubeVal.VBool false))
      | TokKw (KwNull, _) => (ignore (advance st); MdxAst.LitVal CubeVal.Empty)
      | TokKw (KwEmpty, _) => (ignore (advance st); MdxAst.LitVal CubeVal.Empty)
      | TokKw (KwThis, _) => (ignore (advance st); MdxAst.ThisRef)
      | TokKw (KwCase, _) => parseCaseExpr st
      | TokBracketed s =>
          (ignore (advance st); MdxAst.MunRef [MdxAst.SegName s])
      | TokAmp =>
          MdxAst.MunRef [parseKeySegment st]
      | TokIdent name =>
          (ignore (advance st);
           case #kind (peek st) of
             TokLParen =>
               let
                 val args = parseArgList st
                 val u = upperAscii name
               in
                 if u = "IIF" then
                   case args of
                     [c, tr, fl] => MdxAst.IIfExpr (c, tr, fl)
                   | _ => syntaxErr (#span t, "IIf expects exactly 3 arguments")
                 else if u = "CROSSJOIN" then
                   case args of
                     [a, b] => MdxAst.BinOp (MdxAst.BinCrossJoin, a, b)
                   | _ => MdxAst.FuncCall (name, args)
                 else
                   MdxAst.FuncCall (name, args)
               end
           | _ => MdxAst.MunRef [MdxAst.SegName name])
      | TokKw (KwProperties, raw) =>
          (case #kind (peekAt (st, 1)) of
             TokLParen =>
               (ignore (advance st);
                MdxAst.FuncCall (raw, parseArgList st))
           | _ => syntaxErr (#span t, "Unexpected keyword '" ^ raw ^ "' in expression"))
      | TokLParen =>
          withDepth (st, fn () =>
            (ignore (advance st);
             case #kind (peek st) of
               TokRParen => (ignore (advance st); MdxAst.TupleExpr [])
             | _ =>
                 let
                   val first = parseExpr st
                 in
                   case #kind (peek st) of
                     TokRParen => (ignore (advance st); first)
                   | TokComma =>
                       let
                         fun loop acc =
                           case #kind (peek st) of
                             TokComma =>
                               (ignore (advance st);
                                loop (parseExpr st :: acc))
                           | _ =>
                               (expectRParen st; MdxAst.TupleExpr (List.rev acc))
                       in
                         loop [first]
                       end
                   | _ => syntaxErr (curSpan st, "Expected ',' or ')'")
                 end))
      | TokLBrace =>
          withDepth (st, fn () =>
            (ignore (advance st);
             case #kind (peek st) of
               TokRBrace => (ignore (advance st); MdxAst.SetExpr [])
             | _ =>
                 let
                   fun loop acc =
                     let val e = parseExpr st
                     in
                       case #kind (peek st) of
                         TokComma => (ignore (advance st); loop (e :: acc))
                       | TokRBrace => (ignore (advance st); MdxAst.SetExpr (List.rev (e :: acc)))
                       | _ => syntaxErr (curSpan st, "Expected ',' or '}'")
                     end
                 in
                   loop []
                 end))
      | _ => syntaxErr (#span t, "Unexpected token in MDX expression")
    end

  and parseDotMunChain (st : state, revSegs : MdxAst.mun_segment list) : MdxAst.expr =
    case #kind (peek st) of
      TokDot =>
        let
          val () = ignore (advance st) (* consume '.' *)
          val t = peek st
        in
          case #kind t of
            TokAmp => parseDotMunChain (st, parseKeySegment st :: revSegs)
          | TokBracketed name =>
              (ignore (advance st);
               case #kind (peek st) of
                 TokLParen => MdxAst.MethodCall (MdxAst.MunRef (List.rev revSegs), name, parseArgList st)
               | _ => parseDotMunChain (st, MdxAst.SegName name :: revSegs))
          | _ =>
              case tokenAsName t of
                SOME name =>
                  (ignore (advance st);
                   case #kind (peek st) of
                     TokLParen => MdxAst.MethodCall (MdxAst.MunRef (List.rev revSegs), name, parseArgList st)
                   | _ =>
                       if isKnownMdxProp name then
                         MdxAst.DotProp (MdxAst.MunRef (List.rev revSegs), name)
                       else
                         parseDotMunChain (st, MdxAst.SegName name :: revSegs))
              | NONE => syntaxErr (#span t, "Expected property, method, or MUN segment after '.'")
        end
    | _ => MdxAst.MunRef (List.rev revSegs)

  and parseDot (st : state, lhs : MdxAst.expr) : MdxAst.expr =
    case lhs of
      MdxAst.MunRef segs => parseDotMunChain (st, List.rev segs)
    | _ =>
        let
          val () = ignore (advance st) (* consume '.' *)
          val t = peek st
        in
          case #kind t of
            TokAmp => syntaxErr (#span t, "Key reference '.&[...]' must follow a MUN path")
          | TokBracketed name =>
              (ignore (advance st);
               case #kind (peek st) of
                 TokLParen => MdxAst.MethodCall (lhs, name, parseArgList st)
               | _ => MdxAst.DotProp (lhs, name))
          | _ =>
              case tokenAsName t of
                SOME name =>
                  (ignore (advance st);
                   case #kind (peek st) of
                     TokLParen => MdxAst.MethodCall (lhs, name, parseArgList st)
                   | _ => MdxAst.DotProp (lhs, name))
              | NONE => syntaxErr (#span t, "Expected property, method, or MUN segment after '.'")
        end

  and parseExprPrec (st : state, minPrec : int) : MdxAst.expr =
    let
      val lhs0 = parsePrefix st

      fun loop (lhs : MdxAst.expr) : MdxAst.expr =
        let val t = peek st
        in
          case #kind t of
            TokDot =>
              if 10 > minPrec then loop (parseDot (st, lhs)) else lhs
          | TokColon =>
              if 9 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 9))
                 in loop (MdxAst.BinOp (MdxAst.BinRange, lhs, rhs))
                 end)
              else lhs
          | TokCaret =>
              if 7 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 6))
                 in loop (MdxAst.BinOp (MdxAst.BinPow, lhs, rhs))
                 end)
              else lhs
          | TokStar =>
              if 6 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 6))
                 in loop (MdxAst.BinOp (MdxAst.BinMul, lhs, rhs))
                 end)
              else lhs
          | TokSlash =>
              if 6 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 6))
                 in loop (MdxAst.BinOp (MdxAst.BinDiv, lhs, rhs))
                 end)
              else lhs
          | TokPlus =>
              if 5 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 5))
                 in loop (MdxAst.BinOp (MdxAst.BinAdd, lhs, rhs))
                 end)
              else lhs
          | TokMinus =>
              if 5 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 5))
                 in loop (MdxAst.BinOp (MdxAst.BinSub, lhs, rhs))
                 end)
              else lhs
          | TokConcat =>
              if 5 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 5))
                 in loop (MdxAst.BinOp (MdxAst.BinConcat, lhs, rhs))
                 end)
              else lhs
          | TokEq =>
              if 4 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 4))
                 in loop (MdxAst.BinOp (MdxAst.BinEq, lhs, rhs))
                 end)
              else lhs
          | TokNe =>
              if 4 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 4))
                 in loop (MdxAst.BinOp (MdxAst.BinNe, lhs, rhs))
                 end)
              else lhs
          | TokLt =>
              if 4 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 4))
                 in loop (MdxAst.BinOp (MdxAst.BinLt, lhs, rhs))
                 end)
              else lhs
          | TokLe =>
              if 4 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 4))
                 in loop (MdxAst.BinOp (MdxAst.BinLe, lhs, rhs))
                 end)
              else lhs
          | TokGt =>
              if 4 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 4))
                 in loop (MdxAst.BinOp (MdxAst.BinGt, lhs, rhs))
                 end)
              else lhs
          | TokGe =>
              if 4 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 4))
                 in loop (MdxAst.BinOp (MdxAst.BinGe, lhs, rhs))
                 end)
              else lhs
          | TokKw (KwIs, _) =>
              if 4 > minPrec then
                (ignore (advance st);
                 if isKw (KwNot, peek st) then
                   (ignore (advance st);
                    let val rhs = withDepth (st, fn () => parseExprPrec (st, 4))
                    in loop (MdxAst.UnOp (MdxAst.UnNot, MdxAst.BinOp (MdxAst.BinIs, lhs, rhs)))
                    end)
                 else
                   let val rhs = withDepth (st, fn () => parseExprPrec (st, 4))
                   in loop (MdxAst.BinOp (MdxAst.BinIs, lhs, rhs))
                   end)
              else lhs
          | TokKw (KwAnd, _) =>
              if 2 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 2))
                 in loop (MdxAst.BinOp (MdxAst.BinAnd, lhs, rhs))
                 end)
              else lhs
          | TokKw (KwOr, _) =>
              if 1 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 1))
                 in loop (MdxAst.BinOp (MdxAst.BinOr, lhs, rhs))
                 end)
              else lhs
          | TokKw (KwXor, _) =>
              if 1 > minPrec then
                (ignore (advance st);
                 let val rhs = withDepth (st, fn () => parseExprPrec (st, 1))
                 in loop (MdxAst.BinOp (MdxAst.BinXor, lhs, rhs))
                 end)
              else lhs
          | _ => lhs
        end
    in
      loop lhs0
    end

  (* ---- Clauses & Statements ---- *)

  fun parseNonEmptyItem (st : state) : string =
    case #kind (peek st) of
      TokString s => (ignore (advance st); s)
    | _ =>
        (case parseMunSegs st of
           [MdxAst.SegName s] => s
         | segs => MdxAst.munToString segs)

  fun parseNonEmptyList (st : state) : string list =
    case #kind (peek st) of
      TokLBrace =>
        (ignore (advance st);
         case #kind (peek st) of
           TokRBrace => (ignore (advance st); [])
         | _ =>
             let
               fun loop acc =
                 let val item = parseNonEmptyItem st
                 in
                   case #kind (peek st) of
                     TokComma => (ignore (advance st); loop (item :: acc))
                   | TokRBrace => (ignore (advance st); List.rev (item :: acc))
                   | _ => syntaxErr (curSpan st, "Expected ',' or '}' in NON_EMPTY_BEHAVIOR")
                 end
             in
               loop []
             end)
    | _ => [parseNonEmptyItem st]

  fun parseWithMember (st : state) : MdxAst.with_item =
    let
      val () = expectKw (st, KwMember, "MEMBER")
      val mun = parseMunSegs st
      val () = expectKw (st, KwAs, "AS")
      val expr = parseExpr st
      fun loopProps (so, fs, neb, props) =
        case #kind (peek st) of
          TokComma =>
            let
              val () = ignore (advance st)
              val propName = parseNameOrBracketed st
              val () = expectEq st
              val up = upperAscii propName
            in
              if up = "SOLVE_ORDER" then
                loopProps (SOME (parseIntLit st), fs, neb, props)
              else if up = "FORMAT_STRING" then
                loopProps (so, SOME (parseStringLit st), neb, props)
              else if up = "NON_EMPTY_BEHAVIOR" then
                loopProps (so, fs, parseNonEmptyList st, props)
              else
                let val v = parseExpr st
                in loopProps (so, fs, neb, (propName, v) :: props)
                end
            end
        | _ =>
            MdxAst.WithMember {
              mun = mun,
              expr = expr,
              solveOrder = so,
              formatString = fs,
              nonEmptyBehavior = neb,
              props = List.rev props
            }
    in
      loopProps (NONE, NONE, [], [])
    end

  fun parseWithSet (st : state) : MdxAst.with_item =
    let
      val () = expectKw (st, KwSet, "SET")
      val name = parseMunSegs st
      val () = expectKw (st, KwAs, "AS")
      val expr = parseExpr st
    in
      MdxAst.WithSet {name = name, expr = expr}
    end

  fun parseWithCellCalc (st : state) : MdxAst.with_item =
    let
      val () = expectKw (st, KwCell, "CELL")
      val () = expectKw (st, KwCalculation, "CALCULATION")
      val name = parseNameOrBracketed st
      val () = expectKw (st, KwFor, "FOR")
      val subcube =
        case #kind (peek st) of
          TokLParen => parseArgList st
        | _ => [parseExpr st]
      val () = expectKw (st, KwAs, "AS")
      val expr = parseExpr st
      fun loopProps (so, cpn, cpd, cond, fs) =
        case #kind (peek st) of
          TokComma =>
            let
              val () = ignore (advance st)
              val propName = parseNameOrBracketed st
              val sp = curSpan st
              val () = expectEq st
              val up = upperAscii propName
            in
              if up = "SOLVE_ORDER" then
                loopProps (SOME (parseIntLit st), cpn, cpd, cond, fs)
              else if up = "CALCULATION_PASS_NUMBER" then
                loopProps (so, SOME (parseIntLit st), cpd, cond, fs)
              else if up = "CALCULATION_PASS_DEPTH" then
                loopProps (so, cpn, SOME (parseIntLit st), cond, fs)
              else if up = "CONDITION" then
                loopProps (so, cpn, cpd, SOME (parseExpr st), fs)
              else if up = "FORMAT_STRING" then
                loopProps (so, cpn, cpd, cond, SOME (parseStringLit st))
              else
                syntaxErr (sp, "Unknown CELL CALCULATION property: " ^ propName)
            end
        | _ =>
            MdxAst.WithCellCalc {
              name = name,
              subcube = subcube,
              expr = expr,
              solveOrder = so,
              calcPassNumber = cpn,
              calcPassDepth = cpd,
              condition = cond,
              formatString = fs
            }
    in
      loopProps (NONE, NONE, NONE, NONE, NONE)
    end

  fun parseWithItems (st : state) : MdxAst.with_item list =
    let
      val () = expectKw (st, KwWith, "WITH")
      fun loop acc =
        let val t = peek st
        in
          if isKw (KwMember, t) then loop (parseWithMember st :: acc)
          else if isKw (KwSet, t) then loop (parseWithSet st :: acc)
          else if isKw (KwCell, t) then loop (parseWithCellCalc st :: acc)
          else List.rev acc
        end
      val items = loop []
    in
      if null items then syntaxErr (curSpan st, "Expected MEMBER, SET, or CELL CALCULATION after WITH")
      else items
    end

  fun parseAxisId (st : state) : MdxAst.axis_id =
    let val t = peek st
    in
      case #kind t of
        TokInt k =>
          (ignore (advance st);
           let val n = Int64.toInt k handle General.Overflow => syntaxErr (#span t, "Axis ordinal overflow")
           in
             if n < 0 then syntaxErr (#span t, "Axis ordinal must be non-negative")
             else MdxAst.axisFromOrdinal n
           end)
      | _ =>
          case tokenAsName t of
            SOME s =>
              (ignore (advance st);
               case upperAscii s of
                 "COLUMNS" => MdxAst.AxisColumns
               | "ROWS" => MdxAst.AxisRows
               | "PAGES" => MdxAst.AxisPages
               | "CHAPTERS" => MdxAst.AxisChapters
               | "SECTIONS" => MdxAst.AxisSections
               | "AXIS" =>
                   (expectLParen st;
                    let
                      val sp = curSpan st
                      val n = parseIntLit st
                    in
                      expectRParen st;
                      if n < 0 then syntaxErr (sp, "AXIS(n) ordinal must be non-negative")
                      else MdxAst.AxisNum n
                    end)
               | _ => syntaxErr (#span t, "Expected axis identifier after ON"))
          | NONE => syntaxErr (#span t, "Expected axis identifier after ON")
    end

  fun parseCommaMuns (st : state) : MdxAst.mun_segment list list =
    let
      fun loop acc =
        let val m = parseMunSegs st
        in
          case #kind (peek st) of
            TokComma => (ignore (advance st); loop (m :: acc))
          | _ => List.rev (m :: acc)
        end
    in
      loop []
    end

  fun parseAxisSpec (st : state) : MdxAst.axis_spec =
    let
      val nonEmpty =
        if isKw (KwNon, peek st) andalso isKw (KwEmpty, peekAt (st, 1)) then
          (ignore (advance st); ignore (advance st); true)
        else
          false
      val expr = parseExpr st
      val having =
        if isKw (KwHaving, peek st) then
          (ignore (advance st); SOME (parseExpr st))
        else
          NONE
      val dimProps =
        if isKw (KwDimension, peek st) then
          (ignore (advance st);
           expectKw (st, KwProperties, "PROPERTIES");
           parseCommaMuns st)
        else if isKw (KwProperties, peek st) then
          (ignore (advance st);
           parseCommaMuns st)
        else
          []
      val () = expectKw (st, KwOn, "ON")
      val axis = parseAxisId st
    in
      {axis = axis, nonEmpty = nonEmpty, expr = expr, having = having, dimProps = dimProps}
    end

  fun parseSelectQuery (st : state) : MdxAst.select_query =
    let
      val withItems =
        if isKw (KwWith, peek st) then parseWithItems st
        else []
      val () = expectKw (st, KwSelect, "SELECT")
      val axes =
        if isKw (KwFrom, peek st) then []
        else
          let
            fun loop acc =
              let val ax = parseAxisSpec st
              in
                case #kind (peek st) of
                  TokComma => (ignore (advance st); loop (ax :: acc))
                | _ => List.rev (ax :: acc)
              end
          in
            loop []
          end
      val () = expectKw (st, KwFrom, "FROM")
      val from =
        case #kind (peek st) of
          TokLParen =>
            withDepth (st, fn () =>
              (ignore (advance st);
               let val sub = parseSelectQuery st
               in expectRParen st; MdxAst.FromSubselect sub
               end))
        | _ => MdxAst.FromCube (parseNameOrBracketed st)
      val whereSlicer =
        if isKw (KwWhere, peek st) then
          (ignore (advance st); SOME (parseExpr st))
        else
          NONE
      val cellProps =
        if isKw (KwCell, peek st) then
          (ignore (advance st);
           expectKw (st, KwProperties, "PROPERTIES");
           let
             fun loop acc =
               let val p = parseNameOrBracketed st
               in
                 case #kind (peek st) of
                   TokComma => (ignore (advance st); loop (p :: acc))
                 | _ => List.rev (p :: acc)
               end
           in
             loop []
           end)
        else
          []
    in
      MdxAst.SelectQuery {
        withItems = withItems,
        axes = axes,
        from = from,
        whereSlicer = whereSlicer,
        cellProps = cellProps
      }
    end

  fun parseDrillthrough (st : state) : MdxAst.statement =
    let
      val () = expectKw (st, KwDrillthrough, "DRILLTHROUGH")
      val maxRows =
        if isKw (KwMaxrows, peek st) then
          let
            val () = ignore (advance st)
            val sp = curSpan st
            val n = parseIntLit st
          in
            if n < 0 then syntaxErr (sp, "MAXROWS must be non-negative")
            else SOME n
          end
        else NONE
      val firstRowset =
        if isKw (KwFirstrowset, peek st) then
          let
            val () = ignore (advance st)
            val sp = curSpan st
            val n = parseIntLit st
          in
            if n < 0 then syntaxErr (sp, "FIRSTROWSET must be non-negative")
            else SOME n
          end
        else NONE
      val query = parseSelectQuery st
      val returnCols =
        if isKw (KwReturn, peek st) then (ignore (advance st); parseCommaMuns st)
        else []
    in
      MdxAst.DrillthroughStmt {
        maxRows = maxRows,
        firstRowset = firstRowset,
        query = query,
        returnCols = returnCols
      }
    end

  fun parseAllocMode (st : state) : MdxAst.alloc_mode =
    let val t = peek st
    in
      case #kind t of
        TokKw (KwUseEqualAlloc, _) => (ignore (advance st); MdxAst.UseEqualAllocation)
      | TokKw (KwUseEqualIncr, _) => (ignore (advance st); MdxAst.UseEqualIncrement)
      | TokKw (KwUseWeightedAlloc, _) => (ignore (advance st); MdxAst.UseWeightedAllocation)
      | TokKw (KwUseWeightedIncr, _) => (ignore (advance st); MdxAst.UseWeightedIncrement)
      | _ => syntaxErr (#span t, "Expected UPDATE CUBE allocation policy")
    end

  fun parseUpdateCube (st : state) : MdxAst.statement =
    let
      val () = expectKw (st, KwUpdate, "UPDATE")
      val () = expectKw (st, KwCube, "CUBE")
      val cubeName = parseNameOrBracketed st
      val () = expectKw (st, KwSet, "SET")
      fun parseAssign () : MdxAst.writeback_assign =
        let
          val tupleExpr = parseExprPrec (st, 4)
          val () = expectEq st
          val valExpr = parseExpr st
          val alloc = parseAllocMode st
          val weightExpr =
            if isKw (KwBy, peek st) then (ignore (advance st); SOME (parseExpr st))
            else NONE
        in
          {tuple = tupleExpr, value = valExpr, alloc = alloc, weightExpr = weightExpr}
        end
      fun loop acc =
        let val a = parseAssign ()
        in
          case #kind (peek st) of
            TokComma => (ignore (advance st); loop (a :: acc))
          | _ => List.rev (a :: acc)
        end
    in
      MdxAst.UpdateCubeStmt {cubeName = cubeName, assignments = loop []}
    end

  fun parseStatement (st : state) : MdxAst.statement =
    let val t = peek st
    in
      if isKw (KwDrillthrough, t) then parseDrillthrough st
      else if isKw (KwUpdate, t) then parseUpdateCube st
      else MdxAst.SelectStmt (parseSelectQuery st)
    end

  (* ---- Script Parsing ---- *)

  fun consumeOptionalSemi (st : state) : unit =
    let
      fun loop () =
        case #kind (peek st) of
          TokSemi => (ignore (advance st); loop ())
        | _ => ()
    in
      loop ()
    end

  fun parseScriptBlock (st : state, stopOnEnd : bool) : MdxAst.script_stmt list =
    let
      fun parseOne () : MdxAst.script_stmt =
        let val t = peek st
        in
          if isKw (KwCalculate, t) then
            (ignore (advance st); MdxAst.CalculateStmt)
          else if isKw (KwScope, t) then
            withDepth (st, fn () =>
              (ignore (advance st);
               let
                 val subcube = parseArgList st
                 val () = consumeOptionalSemi st
                 val body = parseScriptBlock (st, true)
                 val () = expectKw (st, KwEnd, "END")
                 val () = if isKw (KwScope, peek st) then ignore (advance st) else ()
               in
                 MdxAst.ScopeStmt {subcube = subcube, body = body}
               end))
          else if isKw (KwFreeze, t) then
            (ignore (advance st);
             MdxAst.FreezeStmt (parseArgList st))
          else if isKw (KwCreate, t) then
            (ignore (advance st);
             let val nxt = peek st
             in
               if isKw (KwMember, nxt) then
                 (ignore (advance st);
                  let
                    val mun = parseMunSegs st
                    val () = expectKw (st, KwAs, "AS")
                    val expr = parseExpr st
                    fun loopProps (so, fs) =
                      case #kind (peek st) of
                        TokComma =>
                          let
                            val () = ignore (advance st)
                            val propName = parseNameOrBracketed st
                            val sp = curSpan st
                            val () = expectEq st
                            val up = upperAscii propName
                          in
                            if up = "SOLVE_ORDER" then loopProps (SOME (parseIntLit st), fs)
                            else if up = "FORMAT_STRING" then loopProps (so, SOME (parseStringLit st))
                            else syntaxErr (sp, "Unknown CREATE MEMBER property: " ^ propName)
                          end
                      | _ =>
                          MdxAst.CreateMemberStmt {
                            mun = mun,
                            expr = expr,
                            solveOrder = so,
                            formatString = fs
                          }
                  in
                    loopProps (NONE, NONE)
                  end)
               else if isKw (KwSet, nxt) then
                 (ignore (advance st);
                  let
                    val name = parseMunSegs st
                    val () = expectKw (st, KwAs, "AS")
                    val expr = parseExpr st
                  in
                    MdxAst.CreateSetStmt {name = name, expr = expr}
                  end)
               else
                 syntaxErr (#span nxt, "Expected MEMBER or SET after CREATE")
             end)
          else if isKw (KwThis, t) andalso (case #kind (peekAt (st, 1)) of TokEq => true | _ => false) then
            (ignore (advance st);
             ignore (advance st);
             MdxAst.AssignStmt {target = NONE, expr = parseExpr st})
          else
            let
              val lhs = parseExprPrec (st, 4)
              val () = expectEq st
              val rhs = parseExpr st
            in
              MdxAst.AssignStmt {target = SOME lhs, expr = rhs}
            end
        end

      fun loop acc =
        let
          val () = consumeOptionalSemi st
          val t = peek st
        in
          case #kind t of
            TokEof =>
              if stopOnEnd then syntaxErr (#span t, "Expected END SCOPE")
              else List.rev acc
          | _ =>
              if stopOnEnd andalso isKw (KwEnd, t) then
                List.rev acc
              else
                let val s = parseOne ()
                in
                  consumeOptionalSemi st;
                  loop (s :: acc)
                end
        end
    in
      loop []
    end

  (* ---- Public Entry Points ---- *)

  fun expectEof (st : state) : unit =
    let val t = peek st
    in
      case #kind t of
        TokEof => ()
      | _ => syntaxErr (#span t, "Unexpected trailing token in MDX input")
    end

  fun parseWith (limits : CubeVal.limits) (s : string) : MdxAst.statement =
    let
      val st = makeState (limits, s)
      val stmt = parseStatement st
      val () = consumeOptionalSemi st
      val () = expectEof st
    in
      stmt
    end

  fun parse (s : string) : MdxAst.statement =
    parseWith CubeVal.defaultLimits s

  fun parseSelect (s : string) : MdxAst.select_query =
    let
      val st = makeState (CubeVal.defaultLimits, s)
      val q = parseSelectQuery st
      val () = consumeOptionalSemi st
      val () = expectEof st
    in
      q
    end

  fun parseExpr (s : string) : MdxAst.expr =
    let
      val st = makeState (CubeVal.defaultLimits, s)
      val e = parseExprPrec (st, 0)
      val () = expectEof st
    in
      e
    end

  fun parseMun (s : string) : MdxAst.mun_segment list =
    let
      val st = makeState (CubeVal.defaultLimits, s)
      val segs = parseMunSegs st
      val () = expectEof st
    in
      segs
    end

  fun parseScriptWith (limits : CubeVal.limits) (s : string) : MdxAst.script_stmt list =
    let
      val st = makeState (limits, s)
      val stmts = parseScriptBlock (st, false)
      val () = expectEof st
    in
      stmts
    end

  fun parseScript (s : string) : MdxAst.script_stmt list =
    parseScriptWith CubeVal.defaultLimits s
end
