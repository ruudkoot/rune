(* Context-sensitive XPath 3.1 lexer and recursive-descent parser
   (docs/plans/lib/xml-part2.md, M6).

   Zero reserved keywords: every unprefixed identifier is lexed as TWord and
   disambiguated purely by syntactic position and lookahead per the W3C
   XPath 3.1 grammar (including leading-lone-slash, occurrence-indicators,
   reserved-function-names, EQNames Q{uri}local, and nested (: ... :) comments). *)

structure XPathParser =
struct
  datatype tok_kind =
      TWord of string
    | TQName of string * string
    | TPrefixWild of string
    | TLocalWild of string
    | TEQName of string * string
    | TEQWild of string
    | TInt of IntInf.int
    | TDec of XdmDecimal.decimal
    | TDbl of real
    | TStr of string
    | TLParen | TRParen
    | TLBrack | TRBrack
    | TLBrace | TRBrace
    | TComma | TColon | TColonColon | TColonEq
    | TSlash | TSlashSlash
    | TDot | TDotDot | TAt | TDollar
    | TStar | TPlus | TMinus
    | TBar | TBarBar | TBang | TQuestion | THash | TArrow
    | TEq | TNe | TLt | TLe | TGt | TGe | TLtLt | TGtGt
    | TEof

  type token = {
    kind : tok_kind,
    span : XmlPos.span
  }

  (* ---- Lexer ---- *)

  fun isXmlSpaceByte b =
    b = #" " orelse b = #"\t" orelse b = #"\r" orelse b = #"\n"

  val isDigit = Ascii.isDigit

  fun isNCNameStart cp =
    cp <> 0x3A andalso XmlName.isNameStartChar cp

  fun isNCNameChar cp =
    cp <> 0x3A andalso XmlName.isNameChar cp

  fun mkSpan (p1 : XmlPos.pos, p2 : XmlPos.pos) : XmlPos.span =
    {source = NONE, startPos = p1, endPos = p2}

  fun advancePos (p : XmlPos.pos, cp : int, nBytes : int) : XmlPos.pos =
    if cp = 0x0A then
      {byteOffset = #byteOffset p + IntInf.fromInt nBytes, bitOffset = 0, line = #line p + 1, column = 1}
    else
      {byteOffset = #byteOffset p + IntInf.fromInt nBytes, bitOffset = 0, line = #line p, column = #column p + 1}

  fun normalizeUriWs (s : string) : string =
    let
      val n = size s
      fun loop (i, inWs, started, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            if isXmlSpaceByte c then
              loop (i + 1, true, started, acc)
            else if inWs andalso started then
              loop (i + 1, false, true, c :: #" " :: acc)
            else
              loop (i + 1, false, true, c :: acc)
          end
    in
      loop (0, false, false, [])
    end

  fun parseDoubleLex (s : string, sp : XmlPos.span) : real =
    let
      val a = XdmAtomic.parseLexical (XdmAtomic.Double, s)
        handle XdmAtomic.CastError {message, ...} =>
          XPathAst.fail ("XPST0003", "Invalid double literal '" ^ s ^ "': " ^ message, SOME sp)
    in
      case #value a of
        XdmAtomic.ADouble r => r
      | _ => XPathAst.fail ("XPST0003", "Invalid double literal '" ^ s ^ "'", SOME sp)
    end

  fun tokenize (input : string) : token vector =
    let
      val n = size input

      fun peekByte i = if i < n then SOME (String.sub (input, i)) else NONE

      fun peekCp (i, p) =
        if i >= n then NONE
        else
          case Utf8.decode (input, i) of
            SOME (cp, len) => SOME (cp, len)
          | NONE => XPathAst.fail ("XPST0003", "Invalid UTF-8 byte sequence in XPath expression", SOME (mkSpan (p, p)))

      fun skipWsAndComments (i, p) =
        if i >= n then (i, p)
        else
          let val c = String.sub (input, i)
          in
            if isXmlSpaceByte c then
              let
                val (i', p') =
                  if c = #"\r" andalso i + 1 < n andalso String.sub (input, i + 1) = #"\n" then
                    (i + 2, {byteOffset = #byteOffset p + 2, bitOffset = 0, line = #line p + 1, column = 1})
                  else if c = #"\r" orelse c = #"\n" then
                    (i + 1, {byteOffset = #byteOffset p + 1, bitOffset = 0, line = #line p + 1, column = 1})
                  else
                    (i + 1, {byteOffset = #byteOffset p + 1, bitOffset = 0, line = #line p, column = #column p + 1})
              in
                skipWsAndComments (i', p')
              end
            else if c = #"(" andalso i + 1 < n andalso String.sub (input, i + 1) = #":" then
              let
                val startP = p
                val p2 = {byteOffset = #byteOffset p + 2, bitOffset = 0, line = #line p, column = #column p + 2}
                fun skipComment (j, q, depth) =
                  if j >= n then
                    XPathAst.fail ("XPST0003", "Unterminated XPath comment '(: ... :)'", SOME (mkSpan (startP, q)))
                  else
                    let val cj = String.sub (input, j)
                    in
                      if cj = #"(" andalso j + 1 < n andalso String.sub (input, j + 1) = #":" then
                        skipComment (j + 2, {byteOffset = #byteOffset q + 2, bitOffset = 0, line = #line q, column = #column q + 2}, depth + 1)
                      else if cj = #":" andalso j + 1 < n andalso String.sub (input, j + 1) = #")" then
                        let val q' = {byteOffset = #byteOffset q + 2, bitOffset = 0, line = #line q, column = #column q + 2}
                        in
                          if depth = 1 then (j + 2, q')
                          else skipComment (j + 2, q', depth - 1)
                        end
                      else
                        case peekCp (j, q) of
                          SOME (cp, len) => skipComment (j + len, advancePos (q, cp, len), depth)
                        | NONE => XPathAst.fail ("XPST0003", "Unterminated XPath comment", SOME (mkSpan (startP, q)))
                    end
                val (i', p') = skipComment (i + 2, p2, 1)
              in
                skipWsAndComments (i', p')
              end
            else (i, p)
          end

      fun scanNCName (i, p) =
        case peekCp (i, p) of
          SOME (cp, len) =>
            if isNCNameStart cp then
              let
                fun more (j, q) =
                  case peekCp (j, q) of
                    SOME (cp2, len2) =>
                      if isNCNameChar cp2 then more (j + len2, advancePos (q, cp2, len2))
                      else (String.substring (input, i, j - i), j, q)
                  | NONE => (String.substring (input, i, j - i), j, q)
              in
                SOME (more (i + len, advancePos (p, cp, len)))
              end
            else NONE
        | NONE => NONE

      fun scanString (quote : char, i, startP) =
        let
          val p1 = {byteOffset = #byteOffset startP + 1, bitOffset = 0, line = #line startP, column = #column startP + 1}
          fun flushChunk (chunkStart, j, acc) =
            if j > chunkStart then String.substring (input, chunkStart, j - chunkStart) :: acc
            else acc
          fun loop (j, chunkStart, q, acc) =
            if j >= n then
              XPathAst.fail ("XPST0003", "Unterminated string literal", SOME (mkSpan (startP, q)))
            else
              let val c = String.sub (input, j)
              in
                if c = quote then
                  let val q1 = {byteOffset = #byteOffset q + 1, bitOffset = 0, line = #line q, column = #column q + 1}
                  in
                    if j + 1 < n andalso String.sub (input, j + 1) = quote then
                      let
                        val acc1 = str quote :: flushChunk (chunkStart, j, acc)
                        val q2 = {byteOffset = #byteOffset q1 + 1, bitOffset = 0, line = #line q1, column = #column q1 + 1}
                      in
                        loop (j + 2, j + 2, q2, acc1)
                      end
                    else
                      let val acc1 = flushChunk (chunkStart, j, acc)
                      in ({kind = TStr (String.concat (List.rev acc1)), span = mkSpan (startP, q1)}, j + 1, q1) end
                  end
                else
                  case peekCp (j, q) of
                    SOME (cp, len) =>
                      loop (j + len, chunkStart, advancePos (q, cp, len), acc)
                  | NONE =>
                      XPathAst.fail ("XPST0003", "Unterminated string literal", SOME (mkSpan (startP, q)))
              end
        in
          loop (i + 1, i + 1, p1, [])
        end

      fun scanNumber (i, startP) =
        let
          fun adv (j, q) = (j + 1, {byteOffset = #byteOffset q + 1, bitOffset = 0, line = #line q, column = #column q + 1})
          fun scanDigits (j, q) =
            if j < n andalso isDigit (String.sub (input, j)) then scanDigits (adv (j, q))
            else (j, q)
          val (isDec0, j1, q1) =
            if String.sub (input, i) = #"." then
              let val (ja, qa) = adv (i, startP)
                  val (jb, qb) = scanDigits (ja, qa)
              in (true, jb, qb) end
            else
              let val (ja, qa) = scanDigits (i, startP)
              in
                if ja < n andalso String.sub (input, ja) = #"." then
                  let val (jb, qb) = adv (ja, qa)
                      val (jc, qc) = scanDigits (jb, qb)
                  in (true, jc, qc) end
                else (false, ja, qa)
              end
          val (isDbl, j2, q2) =
            if j1 < n andalso (String.sub (input, j1) = #"e" orelse String.sub (input, j1) = #"E") then
              let
                val (ja, qa) = adv (j1, q1)
                val (jb, qb) =
                  if ja < n andalso (String.sub (input, ja) = #"+" orelse String.sub (input, ja) = #"-") then
                    adv (ja, qa)
                  else (ja, qa)
                val (jc, qc) = scanDigits (jb, qb)
              in
                if jc = jb then
                  XPathAst.fail ("XPST0003", "Missing exponent digits in numeric literal", SOME (mkSpan (startP, qc)))
                else (true, jc, qc)
              end
            else (false, j1, q1)
          val sp = mkSpan (startP, q2)
          (* XPath 3.1 A.2.2: numeric literal cannot immediately precede an NCNameStartChar *)
          val () =
            case peekCp (j2, q2) of
              SOME (cp, _) =>
                if isNCNameStart cp then
                  XPathAst.fail ("XPST0003", "Whitespace required between numeric literal and name", SOME sp)
                else ()
            | NONE => ()
          val lex = String.substring (input, i, j2 - i)
          val kind =
            if isDbl then TDbl (parseDoubleLex (lex, sp))
            else if isDec0 then
              (case XdmDecimal.fromString lex of
                 SOME d => TDec d
               | NONE => XPathAst.fail ("XPST0003", "Invalid decimal literal '" ^ lex ^ "'", SOME sp))
              handle XdmDecimal.DecimalOverflow =>
                XPathAst.fail ("FOAR0002", "Decimal literal overflow", SOME sp)
            else
              case IntInf.fromString lex of
                SOME iv => TInt iv
              | NONE => XPathAst.fail ("XPST0003", "Invalid integer literal '" ^ lex ^ "'", SOME sp)
        in
          ({kind = kind, span = sp}, j2, q2)
        end

      fun scanEQName (i, startP) =
        (* input[i] = #"Q", input[i+1] = #"{" *)
        let
          val p2 = {byteOffset = #byteOffset startP + 2, bitOffset = 0, line = #line startP, column = #column startP + 2}
          fun scanUri (j, q) =
            if j >= n then
              XPathAst.fail ("XPST0003", "Unterminated BracedURILiteral 'Q{...}'", SOME (mkSpan (startP, q)))
            else
              let val c = String.sub (input, j)
              in
                if c = #"{" then
                  XPathAst.fail ("XPST0003", "Unescaped '{' inside BracedURILiteral", SOME (mkSpan (startP, q)))
                else if c = #"}" then
                  let
                    val uri = normalizeUriWs (String.substring (input, i + 2, j - (i + 2)))
                    val qEndBrace = {byteOffset = #byteOffset q + 1, bitOffset = 0, line = #line q, column = #column q + 1}
                    val () =
                      if uri = "http://www.w3.org/2000/xmlns/" then
                        XPathAst.fail ("XQST0070", "Forbidden xmlns namespace URI in BracedURILiteral", SOME (mkSpan (startP, qEndBrace)))
                      else ()
                    val k = j + 1
                  in
                    if k < n andalso String.sub (input, k) = #"*" then
                      let val qStar = {byteOffset = #byteOffset qEndBrace + 1, bitOffset = 0, line = #line qEndBrace, column = #column qEndBrace + 1}
                      in ({kind = TEQWild uri, span = mkSpan (startP, qStar)}, k + 1, qStar) end
                    else
                      case scanNCName (k, qEndBrace) of
                        SOME (loc, k2, q2) =>
                          ({kind = TEQName (uri, loc), span = mkSpan (startP, q2)}, k2, q2)
                      | NONE =>
                          XPathAst.fail ("XPST0003", "Expected NCName or '*' immediately after BracedURILiteral", SOME (mkSpan (startP, qEndBrace)))
                  end
                else
                  case peekCp (j, q) of
                    SOME (cp, len) => scanUri (j + len, advancePos (q, cp, len))
                  | NONE => XPathAst.fail ("XPST0003", "Unterminated BracedURILiteral", SOME (mkSpan (startP, q)))
              end
        in
          scanUri (i + 2, p2)
        end

      fun nextToken (i, p) =
        let
          val (i, p) = skipWsAndComments (i, p)
        in
          if i >= n then ({kind = TEof, span = mkSpan (p, p)}, i, p)
          else
            let
              val c = String.sub (input, i)
              fun adv1 k =
                let val p' = {byteOffset = #byteOffset p + 1, bitOffset = 0, line = #line p, column = #column p + 1}
                in ({kind = k, span = mkSpan (p, p')}, i + 1, p') end
              fun adv2 k =
                let val p' = {byteOffset = #byteOffset p + 2, bitOffset = 0, line = #line p, column = #column p + 2}
                in ({kind = k, span = mkSpan (p, p')}, i + 2, p') end
              val nextC = peekByte (i + 1)
            in
              case c of
                #"'" => scanString (#"'", i, p)
              | #"\"" => scanString (#"\"", i, p)
              | #"(" => adv1 TLParen
              | #")" => adv1 TRParen
              | #"[" => adv1 TLBrack
              | #"]" => adv1 TRBrack
              | #"{" => adv1 TLBrace
              | #"}" => adv1 TRBrace
              | #"," => adv1 TComma
              | #"@" => adv1 TAt
              | #"$" => adv1 TDollar
              | #"+" => adv1 TPlus
              | #"-" => adv1 TMinus
              | #"?" => adv1 TQuestion
              | #"#" => adv1 THash
              | #":" =>
                  (case nextC of
                     SOME #":" => adv2 TColonColon
                   | SOME #"=" => adv2 TColonEq
                   | _ => adv1 TColon)
              | #"/" =>
                  (case nextC of
                     SOME #"/" => adv2 TSlashSlash
                   | _ => adv1 TSlash)
              | #"." =>
                  (case nextC of
                     SOME #"." => adv2 TDotDot
                   | SOME d => if isDigit d then scanNumber (i, p) else adv1 TDot
                   | NONE => adv1 TDot)
              | #"|" =>
                  (case nextC of
                     SOME #"|" => adv2 TBarBar
                   | _ => adv1 TBar)
              | #"!" =>
                  (case nextC of
                     SOME #"=" => adv2 TNe
                   | _ => adv1 TBang)
              | #"=" =>
                  (case nextC of
                     SOME #">" => adv2 TArrow
                   | _ => adv1 TEq)
              | #"<" =>
                  (case nextC of
                     SOME #"=" => adv2 TLe
                   | SOME #"<" => adv2 TLtLt
                   | _ => adv1 TLt)
              | #">" =>
                  (case nextC of
                     SOME #"=" => adv2 TGe
                   | SOME #">" => adv2 TGtGt
                   | _ => adv1 TGt)
              | #"*" =>
                  if i + 2 < n andalso String.sub (input, i + 1) = #":" then
                    let
                      val p2 = {byteOffset = #byteOffset p + 2, bitOffset = 0, line = #line p, column = #column p + 2}
                    in
                      case scanNCName (i + 2, p2) of
                        SOME (loc, j2, q2) => ({kind = TLocalWild loc, span = mkSpan (p, q2)}, j2, q2)
                      | NONE => adv1 TStar
                    end
                  else adv1 TStar
              | _ =>
                  if isDigit c then scanNumber (i, p)
                  else if c = #"Q" andalso nextC = SOME #"{" then scanEQName (i, p)
                  else
                    case scanNCName (i, p) of
                      SOME (name, j, q) =>
                        if j < n andalso String.sub (input, j) = #":" then
                          let
                            val qColon = {byteOffset = #byteOffset q + 1, bitOffset = 0, line = #line q, column = #column q + 1}
                          in
                            if j + 1 < n andalso String.sub (input, j + 1) = #"*" then
                              let val qStar = {byteOffset = #byteOffset qColon + 1, bitOffset = 0, line = #line qColon, column = #column qColon + 1}
                              in ({kind = TPrefixWild name, span = mkSpan (p, qStar)}, j + 2, qStar) end
                            else
                              case scanNCName (j + 1, qColon) of
                                SOME (loc, j2, q2) =>
                                  ({kind = TQName (name, loc), span = mkSpan (p, q2)}, j2, q2)
                              | NONE =>
                                  ({kind = TWord name, span = mkSpan (p, q)}, j, q)
                          end
                        else
                          ({kind = TWord name, span = mkSpan (p, q)}, j, q)
                    | NONE =>
                        XPathAst.fail ("XPST0003", "Unexpected character '" ^ str c ^ "' in XPath expression", SOME (mkSpan (p, p)))
            end
        end

      fun lexAll (i, p, acc) =
        let val (tok, i', p') = nextToken (i, p)
        in
          case #kind tok of
            TEof => Vector.fromList (List.rev (tok :: acc))
          | _ => lexAll (i', p', tok :: acc)
        end
    in
      lexAll (0, XmlPos.start, [])
    end

  (* ---- Parser helpers ---- *)

  fun isReservedFuncName s =
    case s of
      "array" => true
    | "attribute" => true
    | "comment" => true
    | "document-node" => true
    | "element" => true
    | "empty-sequence" => true
    | "function" => true
    | "if" => true
    | "item" => true
    | "map" => true
    | "namespace-node" => true
    | "node" => true
    | "processing-instruction" => true
    | "schema-attribute" => true
    | "schema-element" => true
    | "switch" => true
    | "text" => true
    | "typeswitch" => true
    | _ => false

  fun isKindTestName s =
    case s of
      "node" => true
    | "text" => true
    | "comment" => true
    | "namespace-node" => true
    | "processing-instruction" => true
    | "document-node" => true
    | "element" => true
    | "attribute" => true
    | "schema-element" => true
    | "schema-attribute" => true
    | _ => false

  fun canStartRelativePath k =
    case k of
      TWord _ => true
    | TQName _ => true
    | TPrefixWild _ => true
    | TLocalWild _ => true
    | TEQName _ => true
    | TEQWild _ => true
    | TStar => true
    | TAt => true
    | TDot => true
    | TDotDot => true
    | TDollar => true
    | TLParen => true
    | TLBrack => true
    | TQuestion => true
    | TInt _ => true
    | TDec _ => true
    | TDbl _ => true
    | TStr _ => true
    | _ => false

  datatype name_role =
      RoleElem
    | RoleAttr
    | RoleFunc
    | RoleVar
    | RoleType

  val maxParseDepth = 256

  type parser_env = {
    resolveNs : string -> string option,
    defaultElemNs : string option,
    defaultFuncNs : string,
    toks : token vector,
    pos : int ref,
    depth : int ref
  }

  fun cur (env : parser_env) : token =
    let val i = !(#pos env)
        val len = Vector.length (#toks env)
    in Vector.sub (#toks env, if i < len then i else len - 1) end

  fun peekAt (env : parser_env, offset : int) : token =
    let val i = !(#pos env) + offset
        val len = Vector.length (#toks env)
    in Vector.sub (#toks env, if i < len then i else len - 1) end

  fun isTok (a : tok_kind, b : tok_kind) : bool =
    case (a, b) of
      (TLParen, TLParen) => true | (TRParen, TRParen) => true
    | (TLBrack, TLBrack) => true | (TRBrack, TRBrack) => true
    | (TLBrace, TLBrace) => true | (TRBrace, TRBrace) => true
    | (TComma, TComma) => true | (TColon, TColon) => true
    | (TColonColon, TColonColon) => true | (TColonEq, TColonEq) => true
    | (TSlash, TSlash) => true | (TSlashSlash, TSlashSlash) => true
    | (TDot, TDot) => true | (TDotDot, TDotDot) => true
    | (TAt, TAt) => true | (TDollar, TDollar) => true
    | (TStar, TStar) => true | (TPlus, TPlus) => true | (TMinus, TMinus) => true
    | (TBar, TBar) => true | (TBarBar, TBarBar) => true
    | (TBang, TBang) => true | (TQuestion, TQuestion) => true
    | (THash, THash) => true | (TArrow, TArrow) => true
    | (TEq, TEq) => true | (TNe, TNe) => true
    | (TLt, TLt) => true | (TLe, TLe) => true | (TGt, TGt) => true | (TGe, TGe) => true
    | (TLtLt, TLtLt) => true | (TGtGt, TGtGt) => true
    | (TEof, TEof) => true
    | _ => false

  fun bump (env : parser_env) : token =
    let val t = cur env
    in
      if not (isTok (#kind t, TEof)) then (#pos env) := !(#pos env) + 1 else ();
      t
    end

  fun syntaxErr (env : parser_env, msg : string) : 'a =
    XPathAst.fail ("XPST0003", msg, SOME (#span (cur env)))

  fun withDepth (env : parser_env, f : unit -> 'a) : 'a =
    let
      val d = #depth env
      val curD = !d
      val () =
        if curD >= maxParseDepth then
          syntaxErr (env, "XPath expression exceeds maximum nesting depth (" ^ Int.toString maxParseDepth ^ ")")
        else ()
      val () = d := curD + 1
      val res = (f ()) handle ex => (d := curD; raise ex)
      val () = d := curD
    in
      res
    end

  fun canFollowSeqType (k : tok_kind) : bool =
    case k of
      TEof => true
    | TRParen => true
    | TRBrack => true
    | TRBrace => true
    | TComma => true
    | TColon => true
    | TLBrace => true
    | TPlus => true
    | TMinus => true
    | TStar => true
    | TBar => true
    | TBarBar => true
    | TEq => true
    | TNe => true
    | TLt => true
    | TLe => true
    | TGt => true
    | TGe => true
    | TLtLt => true
    | TGtGt => true
    | TWord w =>
        w = "and" orelse w = "or" orelse
        w = "eq" orelse w = "ne" orelse w = "lt" orelse w = "le" orelse w = "gt" orelse w = "ge" orelse
        w = "is" orelse w = "to" orelse
        w = "div" orelse w = "idiv" orelse w = "mod" orelse
        w = "union" orelse w = "intersect" orelse w = "except" orelse
        w = "instance" orelse w = "then" orelse w = "else" orelse
        w = "return" orelse w = "satisfies"
    | _ => false

  fun expect (env : parser_env, expected : tok_kind, desc : string) : token =
    let val t = cur env
    in
      if isTok (#kind t, expected) then bump env
      else syntaxErr (env, "Expected " ^ desc)
    end

  fun expectWord (env : parser_env, w : string) : unit =
    case #kind (cur env) of
      TWord s => if s = w then ignore (bump env) else syntaxErr (env, "Expected '" ^ w ^ "'")
    | _ => syntaxErr (env, "Expected '" ^ w ^ "'")

  fun matchWord (env : parser_env, w : string) : bool =
    case #kind (cur env) of
      TWord s => if s = w then (ignore (bump env); true) else false
    | _ => false

  fun resolvePrefix (env : parser_env, prefix : string, sp : XmlPos.span) : string =
    case (#resolveNs env) prefix of
      SOME u => u
    | NONE => XPathAst.fail ("XPST0081", "Unbound namespace prefix '" ^ prefix ^ "'", SOME sp)

  fun resolveEQName (env : parser_env, role : name_role) : XmlName.qname =
    let val t = bump env
    in
      case #kind t of
        TWord loc =>
          let
            val uri =
              case role of
                RoleElem => #defaultElemNs env
              | RoleType => #defaultElemNs env
              | RoleFunc => if #defaultFuncNs env = "" then NONE else SOME (#defaultFuncNs env)
              | RoleAttr => NONE
              | RoleVar => NONE
          in
            {uri = uri, localName = loc, prefix = NONE}
          end
      | TQName (p, loc) =>
          let val u = resolvePrefix (env, p, #span t)
          in {uri = SOME u, localName = loc, prefix = SOME p} end
      | TEQName (u, loc) =>
          {uri = if u = "" then NONE else SOME u, localName = loc, prefix = NONE}
      | _ => XPathAst.fail ("XPST0003", "Expected QName or EQName", SOME (#span t))
    end

  fun parseVarName (env : parser_env) : XmlName.qname =
    (ignore (expect (env, TDollar, "'$'")); resolveEQName (env, RoleVar))

  (* ---- KindTest & SequenceType ---- *)

  fun parseKindTest (env : parser_env) : XPathAst.kind_test =
    withDepth (env, fn () =>
    let
      val t = bump env
      val name =
        case #kind t of
          TWord s => s
        | _ => XPathAst.fail ("XPST0003", "Expected kind test name", SOME (#span t))
      val _ = expect (env, TLParen, "'('")
    in
      case name of
        "node" => (ignore (expect (env, TRParen, "')'")); XPathAst.AnyKind)
      | "text" => (ignore (expect (env, TRParen, "')'")); XPathAst.TextKind)
      | "comment" => (ignore (expect (env, TRParen, "')'")); XPathAst.CommentKind)
      | "namespace-node" => (ignore (expect (env, TRParen, "')'")); XPathAst.NamespaceKind)
      | "processing-instruction" =>
          let
            val targetOpt =
              case #kind (cur env) of
                TRParen => NONE
              | TWord w => (ignore (bump env); SOME w)
              | TStr s => (ignore (bump env); SOME (Ascii.trimWith isXmlSpaceByte s))
              | _ => syntaxErr (env, "Expected NCName or string literal in processing-instruction()")
            val _ = expect (env, TRParen, "')'")
          in
            XPathAst.PIKind targetOpt
          end
      | "document-node" =>
          let
            val innerOpt =
              case #kind (cur env) of
                TRParen => NONE
              | TWord w =>
                  if w = "element" orelse w = "schema-element" then
                    SOME (parseKindTest env)
                  else
                    syntaxErr (env, "Expected element() or schema-element() inside document-node()")
              | _ => syntaxErr (env, "Expected element() or ')' inside document-node()")
            val _ = expect (env, TRParen, "')'")
          in
            XPathAst.DocumentKind innerOpt
          end
      | "element" =>
          (case #kind (cur env) of
             TRParen =>
               (ignore (bump env);
                XPathAst.ElementKind {name = NONE, typeName = NONE, nillable = false})
           | _ =>
               let
                 val nameOpt =
                   case #kind (cur env) of
                     TStar => (ignore (bump env); NONE)
                   | _ => SOME (resolveEQName (env, RoleElem))
                 val (typeOpt, nillable) =
                   case #kind (cur env) of
                     TComma =>
                       let
                         val _ = bump env
                         val ty = resolveEQName (env, RoleType)
                         val nilFlag =
                           if isTok (#kind (cur env), TQuestion) then (ignore (bump env); true)
                           else false
                       in (SOME ty, nilFlag) end
                   | _ => (NONE, false)
                 val _ = expect (env, TRParen, "')'")
               in
                 XPathAst.ElementKind {name = nameOpt, typeName = typeOpt, nillable = nillable}
               end)
      | "attribute" =>
          (case #kind (cur env) of
             TRParen =>
               (ignore (bump env);
                XPathAst.AttributeKind {name = NONE, typeName = NONE})
           | _ =>
               let
                 val nameOpt =
                   case #kind (cur env) of
                     TStar => (ignore (bump env); NONE)
                   | _ => SOME (resolveEQName (env, RoleAttr))
                 val typeOpt =
                   case #kind (cur env) of
                     TComma => (ignore (bump env); SOME (resolveEQName (env, RoleType)))
                   | _ => NONE
                 val _ = expect (env, TRParen, "')'")
               in
                 XPathAst.AttributeKind {name = nameOpt, typeName = typeOpt}
               end)
      | "schema-element" =>
          let
            val q = resolveEQName (env, RoleElem)
            val _ = expect (env, TRParen, "')'")
          in
            XPathAst.SchemaElementKind q
          end
      | "schema-attribute" =>
          let
            val q = resolveEQName (env, RoleAttr)
            val _ = expect (env, TRParen, "')'")
          in
            XPathAst.SchemaAttributeKind q
          end
      | _ => XPathAst.fail ("XPST0003", "Unknown kind test '" ^ name ^ "'", SOME (#span t))
    end)

  fun parseItemType (env : parser_env) : XPathAst.item_type =
    withDepth (env, fn () =>
    case (#kind (cur env), #kind (peekAt (env, 1))) of
      (TLParen, _) =>
        let
          val _ = bump env
          val it = parseItemType env
          val _ = expect (env, TRParen, "')'")
        in it end
    | (TWord "item", TLParen) =>
        (ignore (bump env); ignore (bump env); ignore (expect (env, TRParen, "')'")); XPathAst.ItemAny)
    | (TWord "function", TLParen) =>
        let
          val _ = bump env
          val _ = bump env
        in
          case #kind (cur env) of
            TStar =>
              (ignore (bump env); ignore (expect (env, TRParen, "')'")); XPathAst.ItemFunctionAny)
          | _ =>
              let
                fun parseParams () =
                  case #kind (cur env) of
                    TRParen => (ignore (bump env); [])
                  | _ =>
                      let
                        fun more acc =
                          let val st = parseSequenceTypeEnv env
                          in
                            case #kind (cur env) of
                              TComma => (ignore (bump env); more (st :: acc))
                            | TRParen => (ignore (bump env); List.rev (st :: acc))
                            | _ => syntaxErr (env, "Expected ',' or ')' in function type test")
                          end
                      in more [] end
                val ps = parseParams ()
                val _ = expectWord (env, "as")
                val ret = parseSequenceTypeEnv env
              in
                XPathAst.ItemFunction {params = ps, ret = ret}
              end
        end
    | (TWord "map", TLParen) =>
        let
          val _ = bump env
          val _ = bump env
        in
          case #kind (cur env) of
            TStar =>
              (ignore (bump env); ignore (expect (env, TRParen, "')'")); XPathAst.ItemMapAny)
          | _ =>
              let
                val k = resolveEQName (env, RoleType)
                val _ = expect (env, TComma, "','")
                val v = parseSequenceTypeEnv env
                val _ = expect (env, TRParen, "')'")
              in
                XPathAst.ItemMap {key = k, value = v}
              end
        end
    | (TWord "array", TLParen) =>
        let
          val _ = bump env
          val _ = bump env
        in
          case #kind (cur env) of
            TStar =>
              (ignore (bump env); ignore (expect (env, TRParen, "')'")); XPathAst.ItemArrayAny)
          | _ =>
              let
                val v = parseSequenceTypeEnv env
                val _ = expect (env, TRParen, "')'")
              in
                XPathAst.ItemArray v
              end
        end
    | (TWord w, TLParen) =>
        if isKindTestName w then XPathAst.ItemKind (parseKindTest env)
        else syntaxErr (env, "Unexpected '(' in ItemType after '" ^ w ^ "'")
    | _ =>
        XPathAst.ItemAtomic (resolveEQName (env, RoleType)))

  and parseSequenceTypeEnv (env : parser_env) : XPathAst.sequence_type =
    case (#kind (cur env), #kind (peekAt (env, 1))) of
      (TWord "empty-sequence", TLParen) =>
        (ignore (bump env); ignore (bump env); ignore (expect (env, TRParen, "')'"));
         (XPathAst.ItemAny, XPathAst.OccZero))
    | _ =>
        let
          val it = parseItemType env
          val occ =
            case #kind (cur env) of
              TQuestion => (ignore (bump env); XPathAst.OccOpt)
            | TStar =>
                if canFollowSeqType (#kind (peekAt (env, 1))) then (ignore (bump env); XPathAst.OccStar)
                else XPathAst.OccOne
            | TPlus =>
                if canFollowSeqType (#kind (peekAt (env, 1))) then (ignore (bump env); XPathAst.OccPlus)
                else XPathAst.OccOne
            | _ => XPathAst.OccOne
        in
          (it, occ)
        end

  fun parseSingleType (env : parser_env) : XPathAst.single_type =
    let
      val q = resolveEQName (env, RoleType)
      val opt =
        if isTok (#kind (cur env), TQuestion) then (ignore (bump env); true)
        else false
    in
      {typeName = q, optional = opt}
    end

  (* ---- Expression Grammar ---- *)

  fun parseExpr (env : parser_env) : XPathAst.expr =
    let
      val e1 = parseExprSingle env
      fun more acc =
        case #kind (cur env) of
          TComma => (ignore (bump env); more (parseExprSingle env :: acc))
        | _ =>
            (case acc of
               [x] => x
             | _ => XPathAst.ESeq (List.rev acc))
    in
      more [e1]
    end

  and parseExprSingle (env : parser_env) : XPathAst.expr =
    withDepth (env, fn () =>
      case (#kind (cur env), #kind (peekAt (env, 1))) of
        (TWord "for", TDollar) => parseForExpr env
      | (TWord "let", TDollar) => parseLetExpr env
      | (TWord "some", TDollar) => parseQuantExpr (env, false)
      | (TWord "every", TDollar) => parseQuantExpr (env, true)
      | (TWord "if", TLParen) => parseIfExpr env
      | _ => parseOrExpr env)

  and parseForExpr (env : parser_env) : XPathAst.expr =
    let
      val _ = bump env
      fun parseBindings acc =
        let
          val v = parseVarName env
          val _ = expectWord (env, "in")
          val e = parseExprSingle env
        in
          case #kind (cur env) of
            TComma => (ignore (bump env); parseBindings ((v, e) :: acc))
          | _ => List.rev ((v, e) :: acc)
        end
      val bs = parseBindings []
      val _ = expectWord (env, "return")
      val body = parseExprSingle env
    in
      XPathAst.EFor (bs, body)
    end

  and parseLetExpr (env : parser_env) : XPathAst.expr =
    let
      val _ = bump env
      fun parseBindings acc =
        let
          val v = parseVarName env
          val _ = expect (env, TColonEq, "':='")
          val e = parseExprSingle env
        in
          case #kind (cur env) of
            TComma => (ignore (bump env); parseBindings ((v, e) :: acc))
          | _ => List.rev ((v, e) :: acc)
        end
      val bs = parseBindings []
      val _ = expectWord (env, "return")
      val body = parseExprSingle env
    in
      XPathAst.ELet (bs, body)
    end

  and parseQuantExpr (env : parser_env, isEvery : bool) : XPathAst.expr =
    let
      val _ = bump env
      fun parseBindings acc =
        let
          val v = parseVarName env
          val _ = expectWord (env, "in")
          val e = parseExprSingle env
        in
          case #kind (cur env) of
            TComma => (ignore (bump env); parseBindings ((v, e) :: acc))
          | _ => List.rev ((v, e) :: acc)
        end
      val bs = parseBindings []
      val _ = expectWord (env, "satisfies")
      val body = parseExprSingle env
    in
      XPathAst.EQuant (isEvery, bs, body)
    end

  and parseIfExpr (env : parser_env) : XPathAst.expr =
    let
      val _ = bump env
      val _ = expect (env, TLParen, "'('")
      val cond = parseExpr env
      val _ = expect (env, TRParen, "')'")
      val _ = expectWord (env, "then")
      val tBranch = parseExprSingle env
      val _ = expectWord (env, "else")
      val eBranch = parseExprSingle env
    in
      XPathAst.EIf (cond, tBranch, eBranch)
    end

  and parseOrExpr (env : parser_env) : XPathAst.expr =
    let
      fun loop lhs =
        if matchWord (env, "or") then loop (XPathAst.EOr (lhs, parseAndExpr env))
        else lhs
    in
      loop (parseAndExpr env)
    end

  and parseAndExpr (env : parser_env) : XPathAst.expr =
    let
      fun loop lhs =
        if matchWord (env, "and") then loop (XPathAst.EAnd (lhs, parseComparisonExpr env))
        else lhs
    in
      loop (parseComparisonExpr env)
    end

  and parseComparisonExpr (env : parser_env) : XPathAst.expr =
    let
      val lhs = parseStringConcatExpr env
    in
      case #kind (cur env) of
        TEq => (ignore (bump env); XPathAst.EGenCmp (XPathAst.GEq, lhs, parseStringConcatExpr env))
      | TNe => (ignore (bump env); XPathAst.EGenCmp (XPathAst.GNe, lhs, parseStringConcatExpr env))
      | TLt => (ignore (bump env); XPathAst.EGenCmp (XPathAst.GLt, lhs, parseStringConcatExpr env))
      | TLe => (ignore (bump env); XPathAst.EGenCmp (XPathAst.GLe, lhs, parseStringConcatExpr env))
      | TGt => (ignore (bump env); XPathAst.EGenCmp (XPathAst.GGt, lhs, parseStringConcatExpr env))
      | TGe => (ignore (bump env); XPathAst.EGenCmp (XPathAst.GGe, lhs, parseStringConcatExpr env))
      | TLtLt => (ignore (bump env); XPathAst.ENodeCmp (XPathAst.NodeBefore, lhs, parseStringConcatExpr env))
      | TGtGt => (ignore (bump env); XPathAst.ENodeCmp (XPathAst.NodeAfter, lhs, parseStringConcatExpr env))
      | TWord "eq" => (ignore (bump env); XPathAst.EValueCmp (XPathAst.VEq, lhs, parseStringConcatExpr env))
      | TWord "ne" => (ignore (bump env); XPathAst.EValueCmp (XPathAst.VNe, lhs, parseStringConcatExpr env))
      | TWord "lt" => (ignore (bump env); XPathAst.EValueCmp (XPathAst.VLt, lhs, parseStringConcatExpr env))
      | TWord "le" => (ignore (bump env); XPathAst.EValueCmp (XPathAst.VLe, lhs, parseStringConcatExpr env))
      | TWord "gt" => (ignore (bump env); XPathAst.EValueCmp (XPathAst.VGt, lhs, parseStringConcatExpr env))
      | TWord "ge" => (ignore (bump env); XPathAst.EValueCmp (XPathAst.VGe, lhs, parseStringConcatExpr env))
      | TWord "is" => (ignore (bump env); XPathAst.ENodeCmp (XPathAst.NodeIs, lhs, parseStringConcatExpr env))
      | _ => lhs
    end

  and parseStringConcatExpr (env : parser_env) : XPathAst.expr =
    let
      fun loop lhs =
        if isTok (#kind (cur env), TBarBar) then
          (ignore (bump env); loop (XPathAst.EStrConcat (lhs, parseRangeExpr env)))
        else lhs
    in
      loop (parseRangeExpr env)
    end

  and parseRangeExpr (env : parser_env) : XPathAst.expr =
    let
      val lhs = parseAdditiveExpr env
    in
      if matchWord (env, "to") then
        XPathAst.ERange (lhs, parseAdditiveExpr env)
      else lhs
    end

  and parseAdditiveExpr (env : parser_env) : XPathAst.expr =
    let
      fun loop lhs =
        case #kind (cur env) of
          TPlus => (ignore (bump env); loop (XPathAst.EArith (XPathAst.OpAdd, lhs, parseMultiplicativeExpr env)))
        | TMinus => (ignore (bump env); loop (XPathAst.EArith (XPathAst.OpSub, lhs, parseMultiplicativeExpr env)))
        | _ => lhs
    in
      loop (parseMultiplicativeExpr env)
    end

  and parseMultiplicativeExpr (env : parser_env) : XPathAst.expr =
    let
      fun loop lhs =
        case #kind (cur env) of
          TStar => (ignore (bump env); loop (XPathAst.EArith (XPathAst.OpMul, lhs, parseUnionExpr env)))
        | TWord "div" => (ignore (bump env); loop (XPathAst.EArith (XPathAst.OpDiv, lhs, parseUnionExpr env)))
        | TWord "idiv" => (ignore (bump env); loop (XPathAst.EArith (XPathAst.OpIdiv, lhs, parseUnionExpr env)))
        | TWord "mod" => (ignore (bump env); loop (XPathAst.EArith (XPathAst.OpMod, lhs, parseUnionExpr env)))
        | _ => lhs
    in
      loop (parseUnionExpr env)
    end

  and parseUnionExpr (env : parser_env) : XPathAst.expr =
    let
      fun loop lhs =
        case #kind (cur env) of
          TBar => (ignore (bump env); loop (XPathAst.ECombine (XPathAst.CombUnion, lhs, parseIntersectExceptExpr env)))
        | TWord "union" => (ignore (bump env); loop (XPathAst.ECombine (XPathAst.CombUnion, lhs, parseIntersectExceptExpr env)))
        | _ => lhs
    in
      loop (parseIntersectExceptExpr env)
    end

  and parseIntersectExceptExpr (env : parser_env) : XPathAst.expr =
    let
      fun loop lhs =
        case #kind (cur env) of
          TWord "intersect" => (ignore (bump env); loop (XPathAst.ECombine (XPathAst.CombIntersect, lhs, parseInstanceofExpr env)))
        | TWord "except" => (ignore (bump env); loop (XPathAst.ECombine (XPathAst.CombExcept, lhs, parseInstanceofExpr env)))
        | _ => lhs
    in
      loop (parseInstanceofExpr env)
    end

  and parseInstanceofExpr (env : parser_env) : XPathAst.expr =
    let
      val e = parseTreatExpr env
    in
      case (#kind (cur env), #kind (peekAt (env, 1))) of
        (TWord "instance", TWord "of") =>
          (ignore (bump env); ignore (bump env);
           XPathAst.EInstanceOf (e, parseSequenceTypeEnv env))
      | _ => e
    end

  and parseTreatExpr (env : parser_env) : XPathAst.expr =
    let
      val e = parseCastableExpr env
    in
      case (#kind (cur env), #kind (peekAt (env, 1))) of
        (TWord "treat", TWord "as") =>
          (ignore (bump env); ignore (bump env);
           XPathAst.ETreatAs (e, parseSequenceTypeEnv env))
      | _ => e
    end

  and parseCastableExpr (env : parser_env) : XPathAst.expr =
    let
      val e = parseCastExpr env
    in
      case (#kind (cur env), #kind (peekAt (env, 1))) of
        (TWord "castable", TWord "as") =>
          (ignore (bump env); ignore (bump env);
           XPathAst.ECastableAs (e, parseSingleType env))
      | _ => e
    end

  and parseCastExpr (env : parser_env) : XPathAst.expr =
    let
      val e = parseArrowExpr env
    in
      case (#kind (cur env), #kind (peekAt (env, 1))) of
        (TWord "cast", TWord "as") =>
          (ignore (bump env); ignore (bump env);
           XPathAst.ECastAs (e, parseSingleType env))
      | _ => e
    end

  and parseArgumentList (env : parser_env) : XPathAst.arg list =
    let
      val _ = expect (env, TLParen, "'('")
    in
      case #kind (cur env) of
        TRParen => (ignore (bump env); [])
      | _ =>
          let
            fun more acc =
              let
                val a =
                  if isTok (#kind (cur env), TQuestion) then
                    (ignore (bump env); XPathAst.ArgPlaceholder)
                  else
                    XPathAst.ArgExpr (parseExprSingle env)
              in
                case #kind (cur env) of
                  TComma => (ignore (bump env); more (a :: acc))
                | TRParen => (ignore (bump env); List.rev (a :: acc))
                | _ => syntaxErr (env, "Expected ',' or ')' in argument list")
              end
          in more [] end
    end

  and parseArrowExpr (env : parser_env) : XPathAst.expr =
    let
      fun loop lhs =
        if isTok (#kind (cur env), TArrow) then
          let
            val _ = bump env
            val target =
              case #kind (cur env) of
                TDollar => XPathAst.ArrowVar (parseVarName env)
              | TLParen =>
                  let
                    val _ = bump env
                    val te =
                      if isTok (#kind (cur env), TRParen) then XPathAst.ESeq []
                      else parseExpr env
                    val _ = expect (env, TRParen, "')'")
                  in XPathAst.ArrowExprTarget te end
              | TWord w =>
                  if isReservedFuncName w then
                    syntaxErr (env, "Reserved function name '" ^ w ^ "' cannot be used after '=>'")
                  else
                    XPathAst.ArrowQName (resolveEQName (env, RoleFunc))
              | TQName _ => XPathAst.ArrowQName (resolveEQName (env, RoleFunc))
              | TEQName _ => XPathAst.ArrowQName (resolveEQName (env, RoleFunc))
              | _ => syntaxErr (env, "Expected function name, variable or parenthesized expression after '=>'")
            val args = parseArgumentList env
          in
            loop (XPathAst.EArrow (lhs, target, args))
          end
        else lhs
    in
      loop (parseUnaryExpr env)
    end

  and parseUnaryExpr (env : parser_env) : XPathAst.expr =
    let
      fun collect (cnt, acc) =
        case #kind (cur env) of
          TPlus =>
            if cnt >= maxParseDepth then
              syntaxErr (env, "XPath expression exceeds maximum nesting depth (" ^ Int.toString maxParseDepth ^ ")")
            else (ignore (bump env); collect (cnt + 1, true :: acc))
        | TMinus =>
            if cnt >= maxParseDepth then
              syntaxErr (env, "XPath expression exceeds maximum nesting depth (" ^ Int.toString maxParseDepth ^ ")")
            else (ignore (bump env); collect (cnt + 1, false :: acc))
        | _ => List.foldl (fn (isPlus, e) => XPathAst.EUnary (isPlus, e)) (parseSimpleMapExpr env) acc
    in
      collect (0, [])
    end

  and parseSimpleMapExpr (env : parser_env) : XPathAst.expr =
    let
      fun loop lhs =
        if isTok (#kind (cur env), TBang) then
          (ignore (bump env); loop (XPathAst.ESimpleMap (lhs, parsePathExpr env)))
        else lhs
    in
      loop (parsePathExpr env)
    end

  and parsePathExpr (env : parser_env) : XPathAst.expr =
    let
      val descOrSelfStep =
        XPathAst.EStep {
          axis = XPathAst.AxisDescendantOrSelf,
          test = XPathAst.KindTest XPathAst.AnyKind,
          preds = []
        }
      fun parseRest acc =
        case #kind (cur env) of
          TSlash =>
            (ignore (bump env);
             parseRest (parseStepExpr env :: acc))
        | TSlashSlash =>
            (ignore (bump env);
             parseRest (parseStepExpr env :: descOrSelfStep :: acc))
        | _ =>
            (case acc of
               [single] => single
             | _ => XPathAst.EPath (List.rev acc))
    in
      case #kind (cur env) of
        TSlash =>
          (ignore (bump env);
           if canStartRelativePath (#kind (cur env)) then
             parseRest [parseStepExpr env, XPathAst.ERoot]
           else
             XPathAst.ERoot)
      | TSlashSlash =>
          (ignore (bump env);
           parseRest [parseStepExpr env, descOrSelfStep, XPathAst.ERoot])
      | _ =>
          parseRest [parseStepExpr env]
    end

  and parsePredicates (env : parser_env) : XPathAst.expr list =
    let
      fun loop acc =
        if isTok (#kind (cur env), TLBrack) then
          let
            val _ = bump env
            val p = parseExpr env
            val _ = expect (env, TRBrack, "']'")
          in
            loop (p :: acc)
          end
        else List.rev acc
    in
      loop []
    end

  and parseNodeTest (env : parser_env, axis : XPathAst.axis) : XPathAst.node_test =
    case (#kind (cur env), #kind (peekAt (env, 1))) of
      (TWord w, TLParen) =>
        if isKindTestName w then XPathAst.KindTest (parseKindTest env)
        else syntaxErr (env, "Unexpected '(' after '" ^ w ^ "' in node test")
    | (TStar, _) => (ignore (bump env); XPathAst.NameTest XPathAst.WildAny)
    | (TLocalWild loc, _) => (ignore (bump env); XPathAst.NameTest (XPathAst.WildLocal loc))
    | (TPrefixWild pref, _) =>
        let val t = bump env
            val u = resolvePrefix (env, pref, #span t)
        in XPathAst.NameTest (XPathAst.WildUri (SOME u)) end
    | (TEQWild u, _) =>
        (ignore (bump env);
         XPathAst.NameTest (XPathAst.WildUri (if u = "" then NONE else SOME u)))
    | (TWord _, _) =>
        let
          val role =
            case axis of
              XPathAst.AxisAttribute => RoleAttr
            | XPathAst.AxisNamespace => RoleAttr
            | _ => RoleElem
        in
          XPathAst.NameTest (XPathAst.ExactQName (resolveEQName (env, role)))
        end
    | (TQName _, _) =>
        XPathAst.NameTest (XPathAst.ExactQName (resolveEQName (env, RoleElem)))
    | (TEQName _, _) =>
        XPathAst.NameTest (XPathAst.ExactQName (resolveEQName (env, RoleElem)))
    | _ => syntaxErr (env, "Expected node test")

  and parseKeySpecifier (env : parser_env) : XPathAst.lookup_key =
    case #kind (cur env) of
      TWord w => (ignore (bump env); XPathAst.LKNCName w)
    | TInt iv => (ignore (bump env); XPathAst.LKInt iv)
    | TStar => (ignore (bump env); XPathAst.LKWild)
    | TLParen =>
        let
          val _ = bump env
          val e =
            if isTok (#kind (cur env), TRParen) then XPathAst.ESeq []
            else parseExpr env
          val _ = expect (env, TRParen, "')'")
        in XPathAst.LKExpr e end
    | _ => syntaxErr (env, "Expected NCName, integer, '*', or '(expr)' after '?'")

  and parsePostfixes (env : parser_env, base : XPathAst.expr) : XPathAst.expr =
    let
      fun loop acc =
        case #kind (cur env) of
          TLBrack =>
            let
              val _ = bump env
              val p = parseExpr env
              val _ = expect (env, TRBrack, "']'")
            in loop (XPathAst.PPred p :: acc) end
        | TLParen =>
            let val args = parseArgumentList env
            in loop (XPathAst.PCall args :: acc) end
        | TQuestion =>
            (ignore (bump env); loop (XPathAst.PLookup (parseKeySpecifier env) :: acc))
        | _ =>
            (case acc of
               [] => base
             | _ => XPathAst.EPostfix (base, List.rev acc))
    in
      loop []
    end

  and parseStepExpr (env : parser_env) : XPathAst.expr =
    let
      val t0 = cur env
      val t1 = peekAt (env, 1)
    in
      case (#kind t0, #kind t1) of
        (* Explicit axis: axis::NodeTest *)
        (TWord axName, TColonColon) =>
          (case XPathAst.axisFromName axName of
             SOME ax =>
               let
                 val _ = bump env
                 val _ = bump env
                 val nt = parseNodeTest (env, ax)
                 val preds = parsePredicates env
               in
                 XPathAst.EStep {axis = ax, test = nt, preds = preds}
               end
           | NONE => XPathAst.fail ("XPST0003", "Unknown XPath axis '" ^ axName ^ "'", SOME (#span t0)))
      (* Abbreviated attribute axis: @NodeTest *)
      | (TAt, _) =>
          let
            val _ = bump env
            val nt = parseNodeTest (env, XPathAst.AxisAttribute)
            val preds = parsePredicates env
          in
            XPathAst.EStep {axis = XPathAst.AxisAttribute, test = nt, preds = preds}
          end
      (* Abbreviated reverse step: .. *)
      | (TDotDot, _) =>
          let
            val _ = bump env
            val preds = parsePredicates env
          in
            XPathAst.EStep {
              axis = XPathAst.AxisParent,
              test = XPathAst.KindTest XPathAst.AnyKind,
              preds = preds
            }
          end
      (* Map constructor: map { ... } *)
      | (TWord "map", TLBrace) =>
          parsePostfixes (env, parseMapConstructor env)
      (* Curly array constructor: array { ... } *)
      | (TWord "array", TLBrace) =>
          parsePostfixes (env, parseCurlyArrayConstructor env)
      (* Inline function: function(...) ... { ... } *)
      | (TWord "function", TLParen) =>
          parsePostfixes (env, parseInlineFunction env)
      (* Named function reference: name#arity *)
      | (TWord w, THash) =>
          if isReservedFuncName w then
            XPathAst.fail ("XPST0003", "Reserved function name '" ^ w ^ "' cannot be referenced with '#'", SOME (#span t0))
          else
            parsePostfixes (env, parseNamedFuncRef env)
      | (TQName _, THash) => parsePostfixes (env, parseNamedFuncRef env)
      | (TEQName _, THash) => parsePostfixes (env, parseNamedFuncRef env)
      (* KindTest or FunctionCall with unprefixed name *)
      | (TWord w, TLParen) =>
          if isKindTestName w then
            let
              val kt = parseKindTest env
              val ax =
                case kt of
                  XPathAst.AttributeKind _ => XPathAst.AxisAttribute
                | XPathAst.SchemaAttributeKind _ => XPathAst.AxisAttribute
                | _ => XPathAst.AxisChild
              val preds = parsePredicates env
            in
              XPathAst.EStep {axis = ax, test = XPathAst.KindTest kt, preds = preds}
            end
          else if isReservedFuncName w then
            XPathAst.fail ("XPST0003", "Reserved function name '" ^ w ^ "' cannot be called unprefixed", SOME (#span t0))
          else
            parsePostfixes (env, parseFuncCall env)
      | (TQName _, TLParen) => parsePostfixes (env, parseFuncCall env)
      | (TEQName _, TLParen) => parsePostfixes (env, parseFuncCall env)
      (* Abbreviated child axis NameTest: foo, p:foo, Q{u}foo, *, *:foo, p:*, Q{u}* *)
      | (TWord _, _) =>
          let
            val nt = parseNodeTest (env, XPathAst.AxisChild)
            val preds = parsePredicates env
          in XPathAst.EStep {axis = XPathAst.AxisChild, test = nt, preds = preds} end
      | (TQName _, _) =>
          let
            val nt = parseNodeTest (env, XPathAst.AxisChild)
            val preds = parsePredicates env
          in XPathAst.EStep {axis = XPathAst.AxisChild, test = nt, preds = preds} end
      | (TEQName _, _) =>
          let
            val nt = parseNodeTest (env, XPathAst.AxisChild)
            val preds = parsePredicates env
          in XPathAst.EStep {axis = XPathAst.AxisChild, test = nt, preds = preds} end
      | (TStar, _) =>
          let
            val nt = parseNodeTest (env, XPathAst.AxisChild)
            val preds = parsePredicates env
          in XPathAst.EStep {axis = XPathAst.AxisChild, test = nt, preds = preds} end
      | (TLocalWild _, _) =>
          let
            val nt = parseNodeTest (env, XPathAst.AxisChild)
            val preds = parsePredicates env
          in XPathAst.EStep {axis = XPathAst.AxisChild, test = nt, preds = preds} end
      | (TPrefixWild _, _) =>
          let
            val nt = parseNodeTest (env, XPathAst.AxisChild)
            val preds = parsePredicates env
          in XPathAst.EStep {axis = XPathAst.AxisChild, test = nt, preds = preds} end
      | (TEQWild _, _) =>
          let
            val nt = parseNodeTest (env, XPathAst.AxisChild)
            val preds = parsePredicates env
          in XPathAst.EStep {axis = XPathAst.AxisChild, test = nt, preds = preds} end
      (* PrimaryExpr + Postfixes *)
      | _ =>
          parsePostfixes (env, parsePrimaryExpr env)
    end

  and parsePrimaryExpr (env : parser_env) : XPathAst.expr =
    let val t = cur env
    in
      case #kind t of
        TInt iv => (ignore (bump env); XPathAst.ELitInt iv)
      | TDec dv => (ignore (bump env); XPathAst.ELitDec dv)
      | TDbl rv => (ignore (bump env); XPathAst.ELitDbl rv)
      | TStr sv => (ignore (bump env); XPathAst.ELitStr sv)
      | TDollar => XPathAst.EVar (parseVarName env)
      | TDot => (ignore (bump env); XPathAst.EContextItem)
      | TQuestion => (ignore (bump env); XPathAst.EUnaryLookup (parseKeySpecifier env))
      | TLParen =>
          let
            val _ = bump env
          in
            if isTok (#kind (cur env), TRParen) then
              (ignore (bump env); XPathAst.ESeq [])
            else
              let
                val e = parseExpr env
                val _ = expect (env, TRParen, "')'")
              in e end
          end
      | TLBrack => parseSquareArrayConstructor env
      | _ => syntaxErr (env, "Expected XPath expression")
    end

  and parseFuncCall (env : parser_env) : XPathAst.expr =
    let
      val sp = #span (cur env)
      val q = resolveEQName (env, RoleFunc)
      val args = parseArgumentList env
    in
      XPathAst.ESpanned (XPathAst.ECall (q, args), sp)
    end

  and parseNamedFuncRef (env : parser_env) : XPathAst.expr =
    let
      val sp = #span (cur env)
      val q = resolveEQName (env, RoleFunc)
      val _ = expect (env, THash, "'#'")
      val t = cur env
      val arity =
        case #kind t of
          TInt iv =>
            (ignore (bump env);
             IntInf.toInt iv handle Overflow => syntaxErr (env, "Function arity overflow"))
        | _ => syntaxErr (env, "Expected integer arity after '#'")
    in
      XPathAst.ESpanned (XPathAst.EFuncRef (q, arity), sp)
    end

  and parseInlineFunction (env : parser_env) : XPathAst.expr =
    let
      val sp = #span (cur env)
      val _ = bump env (* function *)
      val _ = expect (env, TLParen, "'('")
      fun parseParams () =
        case #kind (cur env) of
          TRParen => (ignore (bump env); [])
        | _ =>
            let
              fun more acc =
                let
                  val v = parseVarName env
                  val tyOpt =
                    if matchWord (env, "as") then SOME (parseSequenceTypeEnv env)
                    else NONE
                  val () =
                    if List.exists (fn (v', _) => XmlName.equalExpanded (v', v)) acc then
                      XPathAst.fail ("XQST0039", "Duplicate parameter name '$" ^ #localName v ^ "' in inline function", SOME sp)
                    else ()
                in
                  case #kind (cur env) of
                    TComma => (ignore (bump env); more ((v, tyOpt) :: acc))
                  | TRParen => (ignore (bump env); List.rev ((v, tyOpt) :: acc))
                  | _ => syntaxErr (env, "Expected ',' or ')' in inline function parameter list")
                end
            in more [] end
      val params = parseParams ()
      val retOpt =
        if matchWord (env, "as") then SOME (parseSequenceTypeEnv env)
        else NONE
      val _ = expect (env, TLBrace, "'{'")
      val body =
        if isTok (#kind (cur env), TRBrace) then XPathAst.ESeq []
        else parseExpr env
      val _ = expect (env, TRBrace, "'}'")
    in
      XPathAst.ESpanned (XPathAst.EInlineFunc {params = params, ret = retOpt, body = body}, sp)
    end

  and parseMapConstructor (env : parser_env) : XPathAst.expr =
    let
      val sp = #span (cur env)
      val _ = bump env (* map *)
      val _ = expect (env, TLBrace, "'{'")
      val entries =
        case #kind (cur env) of
          TRBrace => (ignore (bump env); [])
        | _ =>
            let
              fun more acc =
                let
                  val k = parseExprSingle env
                  val _ = expect (env, TColon, "':'")
                  val v = parseExprSingle env
                in
                  case #kind (cur env) of
                    TComma => (ignore (bump env); more ((k, v) :: acc))
                  | TRBrace => (ignore (bump env); List.rev ((k, v) :: acc))
                  | _ => syntaxErr (env, "Expected ',' or '}' in map constructor")
                end
            in more [] end
    in
      XPathAst.ESpanned (XPathAst.EMapCtor entries, sp)
    end

  and parseSquareArrayConstructor (env : parser_env) : XPathAst.expr =
    let
      val sp = #span (cur env)
      val _ = bump env (* [ *)
      val elems =
        case #kind (cur env) of
          TRBrack => (ignore (bump env); [])
        | _ =>
            let
              fun more acc =
                let val e = parseExprSingle env
                in
                  case #kind (cur env) of
                    TComma => (ignore (bump env); more (e :: acc))
                  | TRBrack => (ignore (bump env); List.rev (e :: acc))
                  | _ => syntaxErr (env, "Expected ',' or ']' in array constructor")
                end
            in more [] end
    in
      XPathAst.ESpanned (XPathAst.EArraySquare elems, sp)
    end

  and parseCurlyArrayConstructor (env : parser_env) : XPathAst.expr =
    let
      val sp = #span (cur env)
      val _ = bump env (* array *)
      val _ = expect (env, TLBrace, "'{'")
      val inner =
        if isTok (#kind (cur env), TRBrace) then NONE
        else SOME (parseExpr env)
      val _ = expect (env, TRBrace, "'}'")
    in
      XPathAst.ESpanned (XPathAst.EArrayCurly inner, sp)
    end

  (* ---- Entry points ---- *)

  fun parseExprWith (XPathContext.Stat sc, src : string) : XPathAst.expr =
    let
      val toks = tokenize src
      val env : parser_env = {
        resolveNs = fn p => XPathContext.lookupNs (XPathContext.Stat sc, p),
        defaultElemNs = #defaultElementNs sc,
        defaultFuncNs = #defaultFunctionNs sc,
        toks = toks,
        pos = ref 0,
        depth = ref 0
      }
      val e = parseExpr env
      val () =
        case #kind (cur env) of
          TEof => ()
        | _ => syntaxErr (env, "Unexpected trailing token in XPath expression")
    in
      e
    end

  fun parseSequenceType (resolveNs : string -> string option, src : string) : XPathAst.sequence_type =
    let
      val toks = tokenize src
      fun fullResolve p =
        case resolveNs p of
          SOME u => SOME u
        | NONE =>
            (case List.find (fn (p', _) => p' = p) XPathContext.defaultNamespaces of
               SOME (_, u) => SOME u
             | NONE => NONE)
      val env : parser_env = {
        resolveNs = fullResolve,
        defaultElemNs = NONE,
        defaultFuncNs = XPathAst.fnNs,
        toks = toks,
        pos = ref 0,
        depth = ref 0
      }
      val st = parseSequenceTypeEnv env
      val () =
        case #kind (cur env) of
          TEof => ()
        | _ => syntaxErr (env, "Unexpected trailing token in SequenceType")
    in
      st
    end
end
