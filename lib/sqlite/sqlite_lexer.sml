(* file: lib/sqlite/sqlite_lexer.sml *)
(* Internal SQLite 3.45 SQL lexer with byte offset and 1-based line/column
   tracking, identifier quoting, hex blobs, numeric literals, comments,
   and sequential/numbered/named bind parameters. *)
structure SqliteLexer =
struct
  exception LexError of {pos : SourcePos.pos, message : string}

  datatype param_tok =
      TokParamAnon of int
    | TokParamNumbered of int
    | TokParamNamed of string

  datatype tok_kind =
      TokIdent of string
    | TokQuotedIdent of string
    | TokString of string
    | TokBlob of Word8Vector.vector
    | TokInt of string
    | TokReal of string
    | TokParam of param_tok
    | TokLParen
    | TokRParen
    | TokComma
    | TokSemi
    | TokDot
    | TokPlus
    | TokMinus
    | TokStar
    | TokSlash
    | TokPercent
    | TokAmp
    | TokPipe
    | TokTilde
    | TokLShift
    | TokRShift
    | TokConcat
    | TokEq
    | TokNe
    | TokLt
    | TokLe
    | TokGt
    | TokGe
    | TokArrow
    | TokArrow2
    | TokEof

  type token =
    {kind : tok_kind,
     span : SourcePos.span}

  val keywords : StringSet.set =
    StringSet.fromList
      ["ABORT", "ACTION", "ADD", "AFTER", "ALL", "ALTER", "ALWAYS", "ANALYZE",
       "AND", "AS", "ASC", "ATTACH", "AUTOINCREMENT", "BEFORE", "BEGIN",
       "BETWEEN", "BY", "CASCADE", "CASE", "CAST", "CHECK", "COLLATE",
       "COLUMN", "COMMIT", "CONFLICT", "CONSTRAINT", "CREATE", "CROSS",
       "CURRENT", "CURRENT_DATE", "CURRENT_TIME", "CURRENT_TIMESTAMP",
       "DATABASE", "DEFAULT", "DEFERRABLE", "DEFERRED", "DELETE", "DESC",
       "DETACH", "DISTINCT", "DO", "DROP", "EACH", "ELSE", "END", "ESCAPE",
       "EXCEPT", "EXCLUDE", "EXCLUSIVE", "EXISTS", "EXPLAIN", "FAIL", "FALSE",
       "FILTER", "FIRST", "FOLLOWING", "FOR", "FOREIGN", "FROM", "FULL",
       "GENERATED", "GLOB", "GROUP", "GROUPS", "HAVING", "IF", "IGNORE",
       "IMMEDIATE", "IN", "INDEX", "INDEXED", "INITIALLY", "INNER", "INSERT",
       "INSTEAD", "INTERSECT", "INTO", "IS", "ISNULL", "JOIN", "KEY", "LAST",
       "LEFT", "LIKE", "LIMIT", "MATCH", "MATERIALIZED", "NATURAL", "NO",
       "NOT", "NOTHING", "NOTNULL", "NULL", "NULLS", "OF", "OFFSET", "ON",
       "OR", "ORDER", "OTHERS", "OUTER", "OVER", "PARTITION", "PLAN", "PRAGMA",
       "PRECEDING", "PRIMARY", "QUERY", "RAISE", "RANGE", "RECURSIVE",
       "REFERENCES", "REGEXP", "REINDEX", "RELEASE", "RENAME", "REPLACE",
       "RESTRICT", "RETURNING", "RIGHT", "ROLLBACK", "ROW", "ROWS",
       "SAVEPOINT", "SELECT", "SET", "STORED", "STRICT", "TABLE", "TEMP",
       "TEMPORARY", "THEN", "TIES", "TO", "TRANSACTION", "TRIGGER", "TRUE",
       "UNBOUNDED", "UNION", "UNIQUE", "UPDATE", "USING", "VACUUM", "VALUES",
       "VIEW", "VIRTUAL", "WHEN", "WHERE", "WINDOW", "WITH", "WITHOUT"]

  fun isKeyword (s : string) : bool =
    StringSet.member (keywords, Ascii.toUpper s)

  fun isIdentStart (c : char) : bool =
    Ascii.isAlpha c orelse c = #"_" orelse Char.ord c >= 128

  fun isIdentCont (c : char) : bool =
    Ascii.isAlphaNum c orelse c = #"_" orelse c = #"$" orelse Char.ord c >= 128

  fun isParamCont (allowColon : bool) (c : char) : bool =
    isIdentCont c orelse (allowColon andalso c = #":")

  fun mkPos (off : int, line : int, col : int) : SourcePos.pos =
    {byteOffset = IntInf.fromInt off, bitOffset = 0, line = line, column = col}

  fun advanceChar (c : char, off : int, line : int, col : int) : int * int * int =
    if c = #"\n" then (off + 1, line + 1, 1)
    else (off + 1, line, col + 1)

  fun lexError (off : int, line : int, col : int, msg : string) : 'a =
    raise LexError {pos = mkPos (off, line, col), message = msg}

  fun tokenize (src : string) : token list =
    let
      val n = String.size src
      val maxParam = ref 0

      fun charAt i = String.sub (src, i)

      fun skipLineComment (i, ln, cl) =
        if i >= n then (i, ln, cl)
        else
          let val c = charAt i
          in
            if c = #"\n" then (i, ln, cl)
            else skipLineComment (i + 1, ln, cl + 1)
          end

      fun skipBlockComment (i, ln, cl) =
        if i >= n then (i, ln, cl)
        else if i + 1 < n andalso charAt i = #"*" andalso charAt (i + 1) = #"/" then
          (i + 2, ln, cl + 2)
        else
          let val (ni, nln, ncl) = advanceChar (charAt i, i, ln, cl)
          in skipBlockComment (ni, nln, ncl)
          end

      fun skipWsAndComments (i, ln, cl) =
        if i >= n then (i, ln, cl)
        else
          let val c = charAt i
          in
            if Ascii.isSpace c then
              skipWsAndComments (advanceChar (c, i, ln, cl))
            else if c = #"-" andalso i + 1 < n andalso charAt (i + 1) = #"-" then
              skipWsAndComments (skipLineComment (i + 2, ln, cl + 2))
            else if c = #"/" andalso i + 1 < n andalso charAt (i + 1) = #"*" then
              skipWsAndComments (skipBlockComment (i + 2, ln, cl + 2))
            else (i, ln, cl)
          end

      fun readQuoted (startOff, startLine, startCol, quote : char, what : string, i, ln, cl) =
        let
          val buf = CharBuf.new 16
          fun loop (j, jln, jcl) =
            if j >= n then
              lexError (startOff, startLine, startCol, "unterminated " ^ what)
            else
              let val c = charAt j
              in
                if c = quote then
                  if j + 1 < n andalso charAt (j + 1) = quote then
                    (CharBuf.pushChar (buf, quote);
                     loop (j + 2, jln, jcl + 2))
                  else
                    (CharBuf.toString buf, j + 1, jln, jcl + 1)
                else
                  let val (nj, njln, njcl) = advanceChar (c, j, jln, jcl)
                  in
                    CharBuf.pushChar (buf, c);
                    loop (nj, njln, njcl)
                  end
              end
        in
          loop (i, ln, cl)
        end

      fun readBracketIdent (startOff, startLine, startCol, i, ln, cl) =
        let
          val buf = CharBuf.new 16
          fun loop (j, jln, jcl) =
            if j >= n then
              lexError (startOff, startLine, startCol, "unterminated bracketed identifier")
            else
              let val c = charAt j
              in
                if c = #"]" then
                  (CharBuf.toString buf, j + 1, jln, jcl + 1)
                else
                  let val (nj, njln, njcl) = advanceChar (c, j, jln, jcl)
                  in
                    CharBuf.pushChar (buf, c);
                    loop (nj, njln, njcl)
                  end
              end
        in
          loop (i, ln, cl)
        end

      fun readHexBlob (startOff, startLine, startCol, i, ln, cl) =
        let
          val buf = CharBuf.new 16
          fun loop (j, jln, jcl) =
            if j >= n then
              lexError (startOff, startLine, startCol, "unterminated hex blob literal")
            else
              let val c = charAt j
              in
                if c = #"'" then
                  let val s = CharBuf.toString buf
                  in
                    case Hex.decode s of
                      SOME v => (v, j + 1, jln, jcl + 1)
                    | NONE =>
                        lexError (startOff, startLine, startCol,
                          "blob literal must have an even number of hex digits")
                  end
                else if Ascii.isHexDigit c then
                  (CharBuf.pushChar (buf, c);
                   loop (j + 1, jln, jcl + 1))
                else
                  lexError (j, jln, jcl, "invalid character in hex blob literal")
              end
        in
          loop (i, ln, cl)
        end

      fun takeDigits (j, jln, jcl) =
        if j < n andalso Ascii.isDigit (charAt j) then
          takeDigits (j + 1, jln, jcl + 1)
        else (j, jln, jcl)

      fun takeHexDigits (j, jln, jcl) =
        if j < n andalso Ascii.isHexDigit (charAt j) then
          takeHexDigits (j + 1, jln, jcl + 1)
        else (j, jln, jcl)

      fun checkNoNumTrailer (j, jln, jcl) =
        if j < n andalso isIdentCont (charAt j) then
          lexError (j, jln, jcl, "invalid numeric literal")
        else ()

      fun readExponent (startOff, startLine, startCol, j, jln, jcl) =
        if j < n andalso (charAt j = #"e" orelse charAt j = #"E") then
          let
            val (j1, ln1, cl1) = (j + 1, jln, jcl + 1)
            val (j2, ln2, cl2) =
              if j1 < n andalso (charAt j1 = #"+" orelse charAt j1 = #"-") then
                (j1 + 1, ln1, cl1 + 1)
              else (j1, ln1, cl1)
            val (j3, ln3, cl3) = takeDigits (j2, ln2, cl2)
          in
            if j3 = j2 then
              lexError (startOff, startLine, startCol, "malformed exponent in numeric literal")
            else
              (true, j3, ln3, cl3)
          end
        else (false, j, jln, jcl)

      fun readNumber (startOff, startLine, startCol) =
        if charAt startOff = #"0"
           andalso startOff + 1 < n
           andalso (charAt (startOff + 1) = #"x" orelse charAt (startOff + 1) = #"X") then
          let
            val (endOff, endLn, endCl) = takeHexDigits (startOff + 2, startLine, startCol + 2)
          in
            if endOff = startOff + 2 then
              lexError (startOff, startLine, startCol, "invalid hexadecimal literal")
            else
              (checkNoNumTrailer (endOff, endLn, endCl);
               (TokInt (String.substring (src, startOff, endOff - startOff)),
                endOff, endLn, endCl))
          end
        else
          let
            val (afterInt, ln1, cl1) = takeDigits (startOff, startLine, startCol)
            val (hasDot, afterFrac, ln2, cl2) =
              if afterInt < n andalso charAt afterInt = #"." then
                let val (e, eln, ecl) = takeDigits (afterInt + 1, ln1, cl1 + 1)
                in (true, e, eln, ecl)
                end
              else (false, afterInt, ln1, cl1)
            val (hasExp, endOff, endLn, endCl) =
              readExponent (startOff, startLine, startCol, afterFrac, ln2, cl2)
          in
            checkNoNumTrailer (endOff, endLn, endCl);
            let
              val lexeme = String.substring (src, startOff, endOff - startOff)
              val kind = if hasDot orelse hasExp then TokReal lexeme else TokInt lexeme
            in
              (kind, endOff, endLn, endCl)
            end
          end

      fun readDotNumber (startOff, startLine, startCol) =
        let
          val (afterFrac, ln1, cl1) = takeDigits (startOff + 1, startLine, startCol + 1)
          val (_, endOff, endLn, endCl) =
            readExponent (startOff, startLine, startCol, afterFrac, ln1, cl1)
        in
          checkNoNumTrailer (endOff, endLn, endCl);
          (TokReal (String.substring (src, startOff, endOff - startOff)),
           endOff, endLn, endCl)
        end

      fun takeIdentChars (allowColon : bool) (j, jln, jcl) =
        if j < n andalso isParamCont allowColon (charAt j) then
          takeIdentChars allowColon (j + 1, jln, jcl + 1)
        else (j, jln, jcl)

      fun scanTokens (i, ln, cl, acc) =
        let
          val (sOff, sLn, sCl) = skipWsAndComments (i, ln, cl)
        in
          if sOff >= n then
            let
              val eofPos = mkPos (n, sLn, sCl)
              val eofTok : token =
                {kind = TokEof,
                 span = SourcePos.spanAt (NONE, eofPos)}
            in
              List.rev (eofTok :: acc)
            end
          else
            let
              val c = charAt sOff
              val startPos = mkPos (sOff, sLn, sCl)
              fun emit (k, eOff, eLn, eCl) =
                let
                  val tok : token =
                    {kind = k,
                     span = {source = NONE,
                             startPos = startPos,
                             endPos = mkPos (eOff, eLn, eCl)}}
                in
                  scanTokens (eOff, eLn, eCl, tok :: acc)
                end
            in
              if (c = #"X" orelse c = #"x") andalso sOff + 1 < n andalso charAt (sOff + 1) = #"'" then
                let val (blob, eOff, eLn, eCl) = readHexBlob (sOff, sLn, sCl, sOff + 2, sLn, sCl + 2)
                in emit (TokBlob blob, eOff, eLn, eCl)
                end
              else if isIdentStart c then
                let val (eOff, eLn, eCl) = takeIdentChars false (sOff + 1, sLn, sCl + 1)
                in emit (TokIdent (String.substring (src, sOff, eOff - sOff)), eOff, eLn, eCl)
                end
              else if Ascii.isDigit c then
                emit (readNumber (sOff, sLn, sCl))
              else if c = #"." andalso sOff + 1 < n andalso Ascii.isDigit (charAt (sOff + 1)) then
                emit (readDotNumber (sOff, sLn, sCl))
              else if c = #"'" then
                let val (s, eOff, eLn, eCl) = readQuoted (sOff, sLn, sCl, #"'", "string literal", sOff + 1, sLn, sCl + 1)
                in emit (TokString s, eOff, eLn, eCl)
                end
              else if c = #"\"" then
                let val (s, eOff, eLn, eCl) = readQuoted (sOff, sLn, sCl, #"\"", "quoted identifier", sOff + 1, sLn, sCl + 1)
                in emit (TokQuotedIdent s, eOff, eLn, eCl)
                end
              else if c = #"`" then
                let val (s, eOff, eLn, eCl) = readQuoted (sOff, sLn, sCl, #"`", "quoted identifier", sOff + 1, sLn, sCl + 1)
                in emit (TokQuotedIdent s, eOff, eLn, eCl)
                end
              else if c = #"[" then
                let val (s, eOff, eLn, eCl) = readBracketIdent (sOff, sLn, sCl, sOff + 1, sLn, sCl + 1)
                in emit (TokQuotedIdent s, eOff, eLn, eCl)
                end
              else if c = #"?" then
                let
                  val (eOff, eLn, eCl) = takeDigits (sOff + 1, sLn, sCl + 1)
                in
                  if eOff = sOff + 1 then
                    let
                      val idx = !maxParam + 1
                      val () =
                        if idx > 32766 then
                          lexError (sOff, sLn, sCl, "parameter index out of range")
                        else ()
                      val () = maxParam := idx
                    in
                      emit (TokParam (TokParamAnon idx), eOff, eLn, eCl)
                    end
                  else
                    let
                      val digits = String.substring (src, sOff + 1, eOff - (sOff + 1))
                      val parsedOpt = Int.fromString digits handle Overflow => NONE
                      val num =
                        case parsedOpt of
                          SOME v =>
                            if v <= 0 orelse v > 32766 then
                              lexError (sOff, sLn, sCl, "parameter index out of range")
                            else v
                        | NONE => lexError (sOff, sLn, sCl, "parameter index out of range")
                      val () = if num > !maxParam then maxParam := num else ()
                    in
                      emit (TokParam (TokParamNumbered num), eOff, eLn, eCl)
                    end
                end
              else if c = #":" orelse c = #"@" orelse c = #"$" then
                let
                  val allowColon = (c = #"$")
                  val (eOff, eLn, eCl) = takeIdentChars allowColon (sOff + 1, sLn, sCl + 1)
                in
                  if eOff = sOff + 1 then
                    lexError (sOff, sLn, sCl, "empty named bind parameter")
                  else
                    emit (TokParam (TokParamNamed (String.substring (src, sOff, eOff - sOff))),
                          eOff, eLn, eCl)
                end
              else
                case c of
                  #"(" => emit (TokLParen, sOff + 1, sLn, sCl + 1)
                | #")" => emit (TokRParen, sOff + 1, sLn, sCl + 1)
                | #"," => emit (TokComma, sOff + 1, sLn, sCl + 1)
                | #";" => emit (TokSemi, sOff + 1, sLn, sCl + 1)
                | #"." => emit (TokDot, sOff + 1, sLn, sCl + 1)
                | #"+" => emit (TokPlus, sOff + 1, sLn, sCl + 1)
                | #"*" => emit (TokStar, sOff + 1, sLn, sCl + 1)
                | #"/" => emit (TokSlash, sOff + 1, sLn, sCl + 1)
                | #"%" => emit (TokPercent, sOff + 1, sLn, sCl + 1)
                | #"&" => emit (TokAmp, sOff + 1, sLn, sCl + 1)
                | #"~" => emit (TokTilde, sOff + 1, sLn, sCl + 1)
                | #"-" =>
                    if sOff + 1 < n andalso charAt (sOff + 1) = #">" then
                      if sOff + 2 < n andalso charAt (sOff + 2) = #">" then
                        emit (TokArrow2, sOff + 3, sLn, sCl + 3)
                      else
                        emit (TokArrow, sOff + 2, sLn, sCl + 2)
                    else
                      emit (TokMinus, sOff + 1, sLn, sCl + 1)
                | #"|" =>
                    if sOff + 1 < n andalso charAt (sOff + 1) = #"|" then
                      emit (TokConcat, sOff + 2, sLn, sCl + 2)
                    else
                      emit (TokPipe, sOff + 1, sLn, sCl + 1)
                | #"=" =>
                    if sOff + 1 < n andalso charAt (sOff + 1) = #"=" then
                      emit (TokEq, sOff + 2, sLn, sCl + 2)
                    else
                      emit (TokEq, sOff + 1, sLn, sCl + 1)
                | #"!" =>
                    if sOff + 1 < n andalso charAt (sOff + 1) = #"=" then
                      emit (TokNe, sOff + 2, sLn, sCl + 2)
                    else
                      lexError (sOff, sLn, sCl, "unexpected character '!'")
                | #"<" =>
                    if sOff + 1 < n andalso charAt (sOff + 1) = #"<" then
                      emit (TokLShift, sOff + 2, sLn, sCl + 2)
                    else if sOff + 1 < n andalso charAt (sOff + 1) = #"=" then
                      emit (TokLe, sOff + 2, sLn, sCl + 2)
                    else if sOff + 1 < n andalso charAt (sOff + 1) = #">" then
                      emit (TokNe, sOff + 2, sLn, sCl + 2)
                    else
                      emit (TokLt, sOff + 1, sLn, sCl + 1)
                | #">" =>
                    if sOff + 1 < n andalso charAt (sOff + 1) = #">" then
                      emit (TokRShift, sOff + 2, sLn, sCl + 2)
                    else if sOff + 1 < n andalso charAt (sOff + 1) = #"=" then
                      emit (TokGe, sOff + 2, sLn, sCl + 2)
                    else
                      emit (TokGt, sOff + 1, sLn, sCl + 1)
                | _ => lexError (sOff, sLn, sCl, "unrecognized token")
            end
        end
    in
      scanTokens (0, 1, 1, [])
    end
end
