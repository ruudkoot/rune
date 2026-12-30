(* Lexer for the Graphviz DOT language.

   Implements: DOT_LEX *)
structure DotLex :> DOT_LEX =
struct
  datatype token_kind =
      KwStrict
    | KwGraph
    | KwDigraph
    | KwNode
    | KwEdge
    | KwSubgraph
    | IdentTok of string
    | NumeralTok of string
    | QuotedTok of string
    | HtmlTok of string
    | DirectedOp
    | UndirectedOp
    | LBrace
    | RBrace
    | LBracket
    | RBracket
    | Colon
    | Semi
    | Comma
    | Equal
    | Plus
    | Eof

  type token = {
    kind : token_kind,
    span : SourcePos.span,
    startByte : int,
    endByte : int
  }

  fun tokenToString KwStrict = "strict"
    | tokenToString KwGraph = "graph"
    | tokenToString KwDigraph = "digraph"
    | tokenToString KwNode = "node"
    | tokenToString KwEdge = "edge"
    | tokenToString KwSubgraph = "subgraph"
    | tokenToString (IdentTok s) = "ident(" ^ s ^ ")"
    | tokenToString (NumeralTok s) = "numeral(" ^ s ^ ")"
    | tokenToString (QuotedTok s) = "string(\"" ^ s ^ "\")"
    | tokenToString (HtmlTok s) = "html(<" ^ s ^ ">)"
    | tokenToString DirectedOp = "->"
    | tokenToString UndirectedOp = "--"
    | tokenToString LBrace = "{"
    | tokenToString RBrace = "}"
    | tokenToString LBracket = "["
    | tokenToString RBracket = "]"
    | tokenToString Colon = ":"
    | tokenToString Semi = ";"
    | tokenToString Comma = ","
    | tokenToString Equal = "="
    | tokenToString Plus = "+"
    | tokenToString Eof = "<eof>"

  fun isIdentStart (c : char) : bool =
    Ascii.isAlpha c orelse c = #"_" orelse Char.ord c >= 128

  fun isIdentCont (c : char) : bool =
    Ascii.isAlphaNum c orelse c = #"_" orelse Char.ord c >= 128

  fun mkPos (byteOff : int, line : int, col : int) : SourcePos.pos =
    {byteOffset = IntInf.fromInt byteOff, bitOffset = 0, line = line, column = col}

  fun mkSpan (p1, p2) : SourcePos.span =
    {source = NONE, startPos = p1, endPos = p2}

  fun classifyIdent (s : string) : token_kind =
    case Ascii.toLower s of
      "strict" => KwStrict
    | "graph" => KwGraph
    | "digraph" => KwDigraph
    | "node" => KwNode
    | "edge" => KwEdge
    | "subgraph" => KwSubgraph
    | _ => IdentTok s

  fun lexWithLimits (lim : DotLimits.limits) (src : string) : token list =
    let
      val n = String.size src
      val () = DotLimits.checkInputBytes (lim, n)

      fun sub i = String.sub (src, i)

      (* Advance position across ASCII or UTF-8 byte `i` *)
      fun stepPos (i, line, col) =
        let
          val c = sub i
        in
          if c = #"\n" then (i + 1, line + 1, 1)
          else if Char.ord c < 128 then (i + 1, line, col + 1)
          else
            case Utf8.decode (src, i) of
              SOME (_, w) => (i + w, line, col + 1)
            | NONE => (i + 1, line, col + 1)
        end

      fun skipLineComment (i, line, col) =
        if i >= n then (i, line, col)
        else if sub i = #"\n" then (i + 1, line + 1, 1)
        else
          let val (i', l', c') = stepPos (i, line, col)
          in skipLineComment (i', l', c') end

      fun skipBlockComment (startPos, i, line, col) =
        if i >= n then
          DotError.failAt (DotError.LexError, "unterminated block comment", mkSpan (startPos, mkPos (i, line, col)))
        else if sub i = #"*" andalso i + 1 < n andalso sub (i + 1) = #"/" then
          (i + 2, line, col + 2)
        else
          let val (i', l', c') = stepPos (i, line, col)
          in skipBlockComment (startPos, i', l', c') end

      fun lexQuoted (startByte, startPos, i, line, col, buf : CharBuf.t) =
        if i >= n then
          DotError.failAt (DotError.LexError, "unterminated quoted string", mkSpan (startPos, mkPos (i, line, col)))
        else
          let
            val c = sub i
          in
            if c = #"\"" then
              let
                val s = CharBuf.toString buf
                val () = DotLimits.checkAttrBytes (lim, String.size s)
                val endByte = i + 1
                val endPos = mkPos (endByte, line, col + 1)
              in
                ({kind = QuotedTok s, span = mkSpan (startPos, endPos), startByte = startByte, endByte = endByte},
                 endByte, line, col + 1)
              end
            else if c = #"\\" then
              if i + 1 >= n then
                DotError.failAt (DotError.LexError, "unterminated escape in string", mkSpan (startPos, mkPos (i + 1, line, col + 1)))
              else
                let
                  val nextC = sub (i + 1)
                in
                  if nextC = #"\n" then
                    lexQuoted (startByte, startPos, i + 2, line + 1, 1, buf)
                  else if nextC = #"\r" andalso i + 2 < n andalso sub (i + 2) = #"\n" then
                    lexQuoted (startByte, startPos, i + 3, line + 1, 1, buf)
                  else if nextC = #"\"" then
                    (CharBuf.pushChar (buf, #"\"");
                     if CharBuf.length buf > #maxAttrBytes lim then
                       DotError.failAt (DotError.LimitExceeded, "quoted string exceeds maxAttrBytes", mkSpan (startPos, mkPos (i + 2, line, col + 2)))
                     else lexQuoted (startByte, startPos, i + 2, line, col + 2, buf))
                  else
                    let
                      val () = CharBuf.pushChar (buf, #"\\")
                      val (i', l', c') = stepPos (i + 1, line, col + 1)
                      val () = CharBuf.pushSubstring (buf, Substring.substring (src, i + 1, i' - (i + 1)))
                    in
                      if CharBuf.length buf > #maxAttrBytes lim then
                        DotError.failAt (DotError.LimitExceeded, "quoted string exceeds maxAttrBytes", mkSpan (startPos, mkPos (i', l', c')))
                      else lexQuoted (startByte, startPos, i', l', c', buf)
                    end
                end
            else
              let
                val (i', l', c') = stepPos (i, line, col)
                val () = CharBuf.pushSubstring (buf, Substring.substring (src, i, i' - i))
              in
                if CharBuf.length buf > #maxAttrBytes lim then
                  DotError.failAt (DotError.LimitExceeded, "quoted string exceeds maxAttrBytes", mkSpan (startPos, mkPos (i', l', c')))
                else lexQuoted (startByte, startPos, i', l', c', buf)
              end
          end

      fun lexHtml (startByte, startPos, i, line, col, depth, buf : CharBuf.t) =
        if i >= n then
          DotError.failAt (DotError.LexError, "unterminated HTML-like string", mkSpan (startPos, mkPos (i, line, col)))
        else
          let
            val c = sub i
            fun scanHtmlComment (j, l, cl) =
              if j >= n then
                DotError.failAt (DotError.LexError, "unterminated HTML comment", mkSpan (startPos, mkPos (j, l, cl)))
              else if j + 2 < n andalso sub j = #"-" andalso sub (j + 1) = #"-" andalso sub (j + 2) = #">" then
                (CharBuf.pushString (buf, "-->");
                 if CharBuf.length buf > #maxAttrBytes lim then
                   DotError.failAt (DotError.LimitExceeded, "HTML string exceeds maxAttrBytes", mkSpan (startPos, mkPos (j + 3, l, cl + 3)))
                 else lexHtml (startByte, startPos, j + 3, l, cl + 3, depth, buf))
              else
                let
                  val (j', l', cl') = stepPos (j, l, cl)
                  val () = CharBuf.pushSubstring (buf, Substring.substring (src, j, j' - j))
                in
                  if CharBuf.length buf > #maxAttrBytes lim then
                    DotError.failAt (DotError.LimitExceeded, "HTML string exceeds maxAttrBytes", mkSpan (startPos, mkPos (j', l', cl')))
                  else scanHtmlComment (j', l', cl')
                end
          in
            if c = #"<" andalso i + 3 < n andalso sub (i + 1) = #"!"
               andalso sub (i + 2) = #"-" andalso sub (i + 3) = #"-" then
              (CharBuf.pushString (buf, "<!--");
               if CharBuf.length buf > #maxAttrBytes lim then
                 DotError.failAt (DotError.LimitExceeded, "HTML string exceeds maxAttrBytes", mkSpan (startPos, mkPos (i + 4, line, col + 4)))
               else scanHtmlComment (i + 4, line, col + 4))
            else if c = #"<" then
              let
                val d' = depth + 1
                val () = DotLimits.checkHtmlDepth (lim, d')
                val () = CharBuf.pushChar (buf, #"<")
              in
                if CharBuf.length buf > #maxAttrBytes lim then
                  DotError.failAt (DotError.LimitExceeded, "HTML string exceeds maxAttrBytes", mkSpan (startPos, mkPos (i + 1, line, col + 1)))
                else lexHtml (startByte, startPos, i + 1, line, col + 1, d', buf)
              end
            else if c = #">" then
              let
                val d' = depth - 1
              in
                if d' = 0 then
                  let
                    val s = CharBuf.toString buf
                    val () = DotLimits.checkAttrBytes (lim, String.size s)
                    val endByte = i + 1
                    val endPos = mkPos (endByte, line, col + 1)
                  in
                    ({kind = HtmlTok s, span = mkSpan (startPos, endPos), startByte = startByte, endByte = endByte},
                     endByte, line, col + 1)
                  end
                else
                  (CharBuf.pushChar (buf, #">");
                   if CharBuf.length buf > #maxAttrBytes lim then
                     DotError.failAt (DotError.LimitExceeded, "HTML string exceeds maxAttrBytes", mkSpan (startPos, mkPos (i + 1, line, col + 1)))
                   else lexHtml (startByte, startPos, i + 1, line, col + 1, d', buf))
              end
            else
              let
                val (i', l', c') = stepPos (i, line, col)
                val () = CharBuf.pushSubstring (buf, Substring.substring (src, i, i' - i))
              in
                if CharBuf.length buf > #maxAttrBytes lim then
                  DotError.failAt (DotError.LimitExceeded, "HTML string exceeds maxAttrBytes", mkSpan (startPos, mkPos (i', l', c')))
                else lexHtml (startByte, startPos, i', l', c', depth, buf)
              end
          end

      fun scanDigits (i, line, col) =
        if i < n andalso Ascii.isDigit (sub i) then scanDigits (i + 1, line, col + 1)
        else (i, line, col)

      fun lexNumeral (startByte, startPos, i, line, col) =
        let
          val (i1, l1, c1) = if i < n andalso sub i = #"-" then (i + 1, line, col + 1) else (i, line, col)
          val (i2, l2, c2) =
            if i1 < n andalso sub i1 = #"." then
              let
                val (i3, l3, c3) = scanDigits (i1 + 1, l1, c1 + 1)
              in
                if i3 = i1 + 1 then
                  DotError.failAt (DotError.LexError, "invalid numeral", mkSpan (startPos, mkPos (i3, l3, c3)))
                else (i3, l3, c3)
              end
            else
              let
                val (i3, l3, c3) = scanDigits (i1, l1, c1)
              in
                if i3 = i1 then
                  DotError.failAt (DotError.LexError, "invalid numeral", mkSpan (startPos, mkPos (i3, l3, c3)))
                else if i3 < n andalso sub i3 = #"." then
                  scanDigits (i3 + 1, l3, c3 + 1)
                else (i3, l3, c3)
              end
          val lexeme = String.substring (src, startByte, i2 - startByte)
          val () = DotLimits.checkAttrBytes (lim, String.size lexeme)
          val endPos = mkPos (i2, l2, c2)
        in
          ({kind = NumeralTok lexeme, span = mkSpan (startPos, endPos), startByte = startByte, endByte = i2},
           i2, l2, c2)
        end

      fun lexIdent (startByte, startPos, i, line, col) =
        let
          fun scan (j, l, c) =
            if j < n andalso isIdentCont (sub j) then
              let val (j', l', c') = stepPos (j, l, c)
              in scan (j', l', c') end
            else (j, l, c)
          val (endByte, endLine, endCol) = scan (i, line, col)
          val lexeme = String.substring (src, startByte, endByte - startByte)
          val () = DotLimits.checkAttrBytes (lim, String.size lexeme)
          val endPos = mkPos (endByte, endLine, endCol)
        in
          ({kind = classifyIdent lexeme, span = mkSpan (startPos, endPos), startByte = startByte, endByte = endByte},
           endByte, endLine, endCol)
        end

      fun loop (i, line, col, acc) =
        if i >= n then
          let
            val p = mkPos (n, line, col)
            val eofTok = {kind = Eof, span = mkSpan (p, p), startByte = n, endByte = n}
          in
            List.rev (eofTok :: acc)
          end
        else
          let
            val c = sub i
          in
            if Ascii.isSpace c then
              let val (i', l', c') = stepPos (i, line, col)
              in loop (i', l', c', acc) end
            else if c = #"#" then
              let val (i', l', c') = skipLineComment (i + 1, line, col + 1)
              in loop (i', l', c', acc) end
            else if c = #"/" andalso i + 1 < n andalso sub (i + 1) = #"/" then
              let val (i', l', c') = skipLineComment (i + 2, line, col + 2)
              in loop (i', l', c', acc) end
            else if c = #"/" andalso i + 1 < n andalso sub (i + 1) = #"*" then
              let
                val sp = mkPos (i, line, col)
                val (i', l', c') = skipBlockComment (sp, i + 2, line, col + 2)
              in
                loop (i', l', c', acc)
              end
            else
              let
                val p = mkPos (i, line, col)
                fun single (k, w) =
                  let
                    val p2 = mkPos (i + w, line, col + w)
                    val tok = {kind = k, span = mkSpan (p, p2), startByte = i, endByte = i + w}
                  in
                    loop (i + w, line, col + w, tok :: acc)
                  end
              in
                case c of
                  #"{" => single (LBrace, 1)
                | #"}" => single (RBrace, 1)
                | #"[" => single (LBracket, 1)
                | #"]" => single (RBracket, 1)
                | #":" => single (Colon, 1)
                | #";" => single (Semi, 1)
                | #"," => single (Comma, 1)
                | #"=" => single (Equal, 1)
                | #"+" => single (Plus, 1)
                | #"\"" =>
                    let
                      val buf = CharBuf.new 32
                      val (tok, i', l', c') = lexQuoted (i, p, i + 1, line, col + 1, buf)
                    in
                      loop (i', l', c', tok :: acc)
                    end
                | #"<" =>
                    let
                      val buf = CharBuf.new 64
                      val () = DotLimits.checkHtmlDepth (lim, 1)
                      val (tok, i', l', c') = lexHtml (i, p, i + 1, line, col + 1, 1, buf)
                    in
                      loop (i', l', c', tok :: acc)
                    end
                | #"-" =>
                    if i + 1 < n andalso sub (i + 1) = #">" then single (DirectedOp, 2)
                    else if i + 1 < n andalso sub (i + 1) = #"-" then single (UndirectedOp, 2)
                    else if i + 1 < n andalso (Ascii.isDigit (sub (i + 1))
                            orelse (sub (i + 1) = #"." andalso i + 2 < n andalso Ascii.isDigit (sub (i + 2))))
                    then
                      let val (tok, i', l', c') = lexNumeral (i, p, i, line, col)
                      in loop (i', l', c', tok :: acc) end
                    else
                      DotError.failAt (DotError.LexError, "unexpected '-'", mkSpan (p, mkPos (i + 1, line, col + 1)))
                | #"." =>
                    if i + 1 < n andalso Ascii.isDigit (sub (i + 1)) then
                      let val (tok, i', l', c') = lexNumeral (i, p, i, line, col)
                      in loop (i', l', c', tok :: acc) end
                    else
                      DotError.failAt (DotError.LexError, "unexpected '.'", mkSpan (p, mkPos (i + 1, line, col + 1)))
                | _ =>
                    if Ascii.isDigit c then
                      let val (tok, i', l', c') = lexNumeral (i, p, i, line, col)
                      in loop (i', l', c', tok :: acc) end
                    else if isIdentStart c then
                      let val (tok, i', l', c') = lexIdent (i, p, i, line, col)
                      in loop (i', l', c', tok :: acc) end
                    else
                      DotError.failAt (DotError.LexError,
                        "unexpected character '" ^ Char.toString c ^ "'",
                        mkSpan (p, mkPos (i + 1, line, col + 1)))
              end
          end
    in
      loop (0, 1, 1, [])
    end

  fun lex src = lexWithLimits DotLimits.defaultLimits src
end
