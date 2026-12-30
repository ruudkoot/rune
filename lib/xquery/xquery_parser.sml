(* XQuery 3.1, XQuery Update Facility 3.0, and XPath/XQuery Full Text 3.0
   context-sensitive scanner and recursive-descent parser with XML direct
   constructor mode switching (docs/plans/lib/xml-part2.md, M8-M9). *)

structure XQueryParser =
struct
  open XQueryAst

  type parse_options = {
    enableUpdate : bool,
    enableFullText : bool,
    extraNamespaces : (string * string) list,
    defaultElementNs : string option,
    defaultFunctionNs : string option
  }

  val defaultOptions : parse_options = {
    enableUpdate = false,
    enableFullText = false,
    extraNamespaces = [],
    defaultElementNs = NONE,
    defaultFunctionNs = NONE
  }

  type ns_env = {
    bindings : (string * string) list,
    defaultElem : string option,
    defaultFunc : string
  }

  val baseNsBindings : (string * string) list = [
    ("xml", xmlNs),
    ("xs", xsNs),
    ("xsi", "http://www.w3.org/2001/XMLSchema-instance"),
    ("fn", fnNs),
    ("local", localNs),
    ("math", mathNs),
    ("map", mapNs),
    ("array", arrayNs),
    ("err", errNs),
    ("output", outputNs)
  ]

  fun makeInitialNsEnv (opts : parse_options) : ns_env = {
    bindings = (#extraNamespaces opts) @ baseNsBindings,
    defaultElem = #defaultElementNs opts,
    defaultFunc = Option.getOpt (#defaultFunctionNs opts, fnNs)
  }

  fun lookupNs (env : ns_env, prefix : string) : string option =
    case List.find (fn (p, _) => p = prefix) (#bindings env) of
      SOME (_, u) => SOME u
    | NONE => NONE

  fun bindNs (env : ns_env, prefix : string, uri : string) : ns_env =
    {bindings = (prefix, uri) :: #bindings env,
     defaultElem = #defaultElem env,
     defaultFunc = #defaultFunc env}

  fun setDefaultElemNs (env : ns_env, uriOpt : string option) : ns_env =
    {bindings = #bindings env,
     defaultElem = uriOpt,
     defaultFunc = #defaultFunc env}

  fun setDefaultFuncNs (env : ns_env, uri : string) : ns_env =
    {bindings = #bindings env,
     defaultElem = #defaultElem env,
     defaultFunc = uri}

  datatype raw_qname =
      RawEQ of string * string
    | RawPrefixed of string * string
    | RawLocal of string

  val isAsciiDigit = Ascii.isDigit
  val isHexDigit = Ascii.isHexDigit

  fun isXmlWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun hexVal c = Option.getOpt (Ascii.hexVal c, 0)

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

  fun parse (opts : parse_options, src : string) : query_module =
    let
      val len = size src
      val pos = ref 0
      val line = ref 1
      val col = ref 1
      val nsEnv = ref (makeInitialNsEnv opts)
      val boundarySpace = ref BoundaryStrip
      val parseDepth = ref 0
      val maxParseDepth = 256

      fun curPos () : XmlPos.pos = {
        byteOffset = IntInf.fromInt (!pos),
        bitOffset = 0,
        line = !line,
        column = !col
      }

      fun spanFrom (p0 : XmlPos.pos) : XmlPos.span = {
        source = NONE,
        startPos = p0,
        endPos = curPos ()
      }

      fun curSpan () : XmlPos.span option =
        let val p = curPos () in SOME {source = NONE, startPos = p, endPos = p} end

      fun syntaxErr msg = fail ("XPST0003", msg, curSpan ())

      fun withDepth (f : unit -> 'a) : 'a =
        let val d = !parseDepth + 1
        in
          if d > maxParseDepth then
            syntaxErr ("Expression nesting exceeds maximum parser depth (" ^ Int.toString maxParseDepth ^ ")")
          else
            (parseDepth := d;
             let val r = f () handle ex => (parseDepth := d - 1; raise ex)
             in parseDepth := d - 1; r end)
        end

      fun checkXmlChar (c : char) : unit =
        if ord c < 0x20 andalso not (isXmlWs c) then
          syntaxErr ("Forbidden XML 1.0 control character 0x" ^ Int.fmt StringCvt.HEX (ord c))
        else ()

      fun checkNsDeclValid (prefOpt : string option, u : string) : unit =
        case prefOpt of
          NONE =>
            if u = xmlNs orelse u = XmlName.xmlnsNamespace then
              fail ("XQST0070", "Cannot bind default namespace to reserved URI '" ^ u ^ "'", curSpan ())
            else ()
        | SOME p =>
            if p = "xmlns" then
              fail ("XQST0070", "Cannot bind reserved prefix 'xmlns'", curSpan ())
            else if p = "xml" andalso u <> xmlNs then
              fail ("XQST0070", "Cannot rebind reserved prefix 'xml'", curSpan ())
            else if p <> "xml" andalso u = xmlNs then
              fail ("XQST0070", "Cannot bind prefix '" ^ p ^ "' to XML namespace", curSpan ())
            else if u = XmlName.xmlnsNamespace then
              fail ("XQST0070", "Cannot bind prefix '" ^ p ^ "' to XMLNS namespace", curSpan ())
            else ()

      fun save () = (!pos, !line, !col)
      fun restore (p, l, c) = (pos := p; line := l; col := c)

      fun eof () = !pos >= len

      fun peekAt offset =
        let val i = !pos + offset
        in if i < len then SOME (String.sub (src, i)) else NONE end

      fun peek () = peekAt 0

      fun advance () =
        if !pos >= len then #"\000"
        else
          let val c = String.sub (src, !pos)
          in
            pos := !pos + 1;
            if c = #"\n" then (line := !line + 1; col := 1)
            else col := !col + 1;
            c
          end

      fun advanceN n =
        if n <= 0 then ()
        else (ignore (advance ()); advanceN (n - 1))

      fun startsWithRaw s =
        let val sl = size s
            fun loop i =
              if i >= sl then true
              else if !pos + i >= len then false
              else if String.sub (src, !pos + i) = String.sub (s, i) then loop (i + 1)
              else false
        in loop 0 end

      fun skipComment () =
        let
          val () = advanceN 2 (* (: *)
          fun loop depth =
            if eof () then syntaxErr "Unterminated XQuery comment '(: ... :)'"
            else if startsWithRaw "(:" then (advanceN 2; loop (depth + 1))
            else if startsWithRaw ":)" then
              (advanceN 2; if depth = 1 then () else loop (depth - 1))
            else (ignore (advance ()); loop depth)
        in
          loop 1
        end

      fun skipWs () =
        if eof () then ()
        else if isXmlWs (String.sub (src, !pos)) then (ignore (advance ()); skipWs ())
        else if startsWithRaw "(:" then (skipComment (); skipWs ())
        else ()

      fun startsWith s = (skipWs (); startsWithRaw s)

      fun tryExact s =
        (skipWs ();
         if startsWithRaw s then (advanceN (size s); true) else false)

      fun expectExact s =
        if tryExact s then ()
        else syntaxErr ("Expected '" ^ s ^ "'")

      fun peekCpRaw () =
        if !pos >= len then NONE
        else
          let val (cp, w) = Utf8.next (src, !pos)
          in SOME (cp, w) end

      fun isNCNameStartCp cp = cp <> 0x3A andalso XmlName.isNameStartChar cp
      fun isNCNameCharCp cp = cp <> 0x3A andalso XmlName.isNameChar cp

      fun readNCNameRaw () : string option =
        case peekCpRaw () of
          NONE => NONE
        | SOME (cp, w) =>
            if not (isNCNameStartCp cp) then NONE
            else
              let
                val startPos = !pos
                val () = advanceN w
                fun loop () =
                  case peekCpRaw () of
                    NONE => ()
                  | SOME (c2, w2) =>
                      if isNCNameCharCp c2 then (advanceN w2; loop ()) else ()
                val () = loop ()
              in
                SOME (String.substring (src, startPos, !pos - startPos))
              end

      fun readNCName () : string option = (skipWs (); readNCNameRaw ())

      fun expectNCName msg =
        case readNCName () of
          SOME s => s
        | NONE => syntaxErr msg

      fun tryKeyword (kw : string) : bool =
        let
          val () = skipWs ()
          val st = save ()
          val kl = size kw
        in
          if startsWithRaw kw then
            let
              val () = advanceN kl
              val boundary =
                case peekCpRaw () of
                  NONE => true
                | SOME (cp, _) => not (isNCNameCharCp cp)
            in
              if boundary then true
              else (restore st; false)
            end
          else false
        end

      fun peekKeyword (kw : string) : bool =
        let val st = save ()
            val ok = tryKeyword kw
        in restore st; ok end

      fun expectKeyword (kw : string) : unit =
        if tryKeyword kw then ()
        else syntaxErr ("Expected keyword '" ^ kw ^ "'")

      fun decodeEntityRefRaw () : string =
        (* assumes '&' was already consumed *)
        let
          val startPos = !pos
          fun scanSemi () =
            if eof () then syntaxErr "Unterminated character or entity reference"
            else if String.sub (src, !pos) = #";" then
              let val body = String.substring (src, startPos, !pos - startPos)
              in ignore (advance ()); body end
            else (ignore (advance ()); scanSemi ())
          val body = scanSemi ()
        in
          if size body > 0 andalso String.sub (body, 0) = #"#" then
            let
              val cpOpt =
                if size body > 1 andalso (String.sub (body, 1) = #"x" orelse String.sub (body, 1) = #"X") then
                  let
                    val hexStr = String.extract (body, 2, NONE)
                    fun parseHex i acc =
                      if i >= size hexStr then if i = 0 then NONE else SOME acc
                      else
                        let val c = String.sub (hexStr, i)
                        in
                          if isHexDigit c andalso acc <= 0x10FFFF then
                            parseHex (i + 1) (acc * 16 + hexVal c)
                          else NONE
                        end
                  in parseHex 0 0 end
                else
                  let
                    val decStr = String.extract (body, 1, NONE)
                    fun parseDec i acc =
                      if i >= size decStr then if i = 0 then NONE else SOME acc
                      else
                        let val c = String.sub (decStr, i)
                        in
                          if isAsciiDigit c andalso acc <= 0x10FFFF then
                            parseDec (i + 1) (acc * 10 + (ord c - ord #"0"))
                          else NONE
                        end
                  in parseDec 0 0 end
            in
              case cpOpt of
                SOME cp =>
                  if XmlName.isChar (XmlName.V1_0, cp) then Utf8.encode cp
                  else fail ("XQST0090", "Invalid XML character reference &#" ^ body ^ ";", curSpan ())
              | NONE => syntaxErr ("Malformed character reference '&" ^ body ^ ";'")
            end
          else
            case body of
              "lt" => "<"
            | "gt" => ">"
            | "amp" => "&"
            | "quot" => "\""
            | "apos" => "'"
            | _ => syntaxErr ("Unknown entity reference '&" ^ body ^ ";'")
        end

      fun readStringLiteral () : string =
        let
          val () = skipWs ()
          val q =
            case peek () of
              SOME #"\"" => (ignore (advance ()); #"\"")
            | SOME #"'" => (ignore (advance ()); #"'")
            | _ => syntaxErr "Expected string literal"
          fun loop acc =
            if eof () then syntaxErr "Unterminated string literal"
            else
              let val c = advance ()
              in
                if c = q then
                  if peek () = SOME q then (ignore (advance ()); loop (str q :: acc))
                  else String.concat (List.rev acc)
                else if c = #"&" then
                  loop (decodeEntityRefRaw () :: acc)
                else if c = #"\r" then
                  (if peek () = SOME #"\n" then ignore (advance ()) else ();
                   loop ("\n" :: acc))
                else
                  loop (str c :: acc)
              end
        in
          loop []
        end

      fun readURILiteral () : string =
        (* Normalize whitespace in URI literals per XQuery 3.1 section 2.4.5 *)
        Ascii.trimWith isXmlWs (readStringLiteral ())

      fun readEQNameRaw () : raw_qname option =
        let
          val st = save ()
        in
          if startsWithRaw "Q{" then
            let
              val () = advanceN 2
              fun scanUri acc =
                if eof () then syntaxErr "Unterminated BracedURILiteral 'Q{...}'"
                else
                  let val c = advance ()
                  in
                    if c = #"}" then String.concat (List.rev acc)
                    else if c = #"{" then syntaxErr "Unescaped '{' inside BracedURILiteral"
                    else if c = #"&" then scanUri (decodeEntityRefRaw () :: acc)
                    else scanUri (str c :: acc)
                  end
              val rawUri = scanUri []
              val uri =
                let
                  val toks = String.tokens isXmlWs rawUri
                in String.concatWith " " toks end
              val () = skipWs ()
            in
              case readNCNameRaw () of
                SOME loc => SOME (RawEQ (uri, loc))
              | NONE => syntaxErr "Expected NCName after BracedURILiteral"
            end
          else
            case readNCNameRaw () of
              NONE => (restore st; NONE)
            | SOME first =>
                if peek () = SOME #":" andalso peekAt 1 <> SOME #":" andalso peekAt 1 <> SOME #"=" then
                  let
                    val st2 = save ()
                    val () = ignore (advance ()) (* ':' *)
                  in
                    case readNCNameRaw () of
                      SOME loc => SOME (RawPrefixed (first, loc))
                    | NONE => (restore st2; SOME (RawLocal first))
                  end
                else SOME (RawLocal first)
        end

      fun readEQName () : raw_qname option = (skipWs (); readEQNameRaw ())

      fun expectEQName msg : raw_qname =
        case readEQName () of
          SOME r => r
        | NONE => syntaxErr msg

      fun resolvePrefix (p : string) : string =
        case lookupNs (!nsEnv, p) of
          SOME "" => fail ("XPST0081", "Unbound namespace prefix '" ^ p ^ "'", curSpan ())
        | SOME u => u
        | NONE => fail ("XPST0081", "Unbound namespace prefix '" ^ p ^ "'", curSpan ())

      fun resolveRawQName (defaultUri : string option) (raw : raw_qname) : XmlName.qname =
        case raw of
          RawEQ (u, loc) =>
            {uri = if u = "" then NONE else SOME u, localName = loc, prefix = NONE}
        | RawPrefixed (p, loc) =>
            let val u = resolvePrefix p
            in {uri = if u = "" then NONE else SOME u, localName = loc, prefix = SOME p} end
        | RawLocal loc =>
            {uri = defaultUri, localName = loc, prefix = NONE}

      fun resolveElemQName r = resolveRawQName (#defaultElem (!nsEnv)) r
      fun resolveAttrQName r = resolveRawQName NONE r
      fun resolveVarQName r = resolveRawQName NONE r
      fun resolveFuncQName r = resolveRawQName (SOME (#defaultFunc (!nsEnv))) r
      fun resolveTypeQName r = resolveRawQName (#defaultElem (!nsEnv)) r
      fun resolveAnnQName r = resolveRawQName (SOME fnNs) r

      fun readNumericLiteral () : literal =
        let
          val () = skipWs ()
          val startPos = !pos
          fun scanDigits () =
            case peek () of
              SOME c => if isAsciiDigit c then (ignore (advance ()); scanDigits ()) else ()
            | NONE => ()
          val hasLeadingDot = peek () = SOME #"."
          val () =
            if hasLeadingDot then (ignore (advance ()); scanDigits ())
            else
              (scanDigits ();
               if peek () = SOME #"." then (ignore (advance ()); scanDigits ()) else ())
          val isDouble =
            case peek () of
              SOME #"e" => true
            | SOME #"E" => true
            | _ => false
          val () =
            if isDouble then
              (ignore (advance ());
               (case peek () of SOME #"+" => ignore (advance ()) | SOME #"-" => ignore (advance ()) | _ => ());
               let val dStart = !pos
               in
                 scanDigits ();
                 if !pos = dStart then syntaxErr "Missing exponent digits in double literal" else ()
               end)
            else ()
          val tok = String.substring (src, startPos, !pos - startPos)
          (* XPath/XQuery 3.1: numeric literal cannot be immediately followed by NCNameStartChar *)
          val () =
            case peekCpRaw () of
              SOME (cp, _) =>
                if isNCNameStartCp cp then
                  syntaxErr ("Numeric literal '" ^ tok ^ "' must be delimited from following name")
                else ()
            | NONE => ()
          val hasDot = CharVector.exists (fn c => c = #".") tok
        in
          if isDouble then
            let
              val smlStr = String.translate (fn #"-" => "~" | c => str c) tok
            in
              case Real.fromString smlStr of
                SOME r => LitDbl r
              | NONE => syntaxErr ("Invalid double literal '" ^ tok ^ "'")
            end
          else if hasDot then
            (case XdmDecimal.fromString tok of
               SOME d => LitDec d
             | NONE => syntaxErr ("Invalid decimal literal '" ^ tok ^ "'"))
          else
            (case IntInf.fromString tok of
               SOME iv => LitInt iv
             | NONE => syntaxErr ("Invalid integer literal '" ^ tok ^ "'"))
        end

      fun readLiteral () : literal =
        (skipWs ();
         case peek () of
           SOME #"\"" => LitStr (readStringLiteral ())
         | SOME #"'" => LitStr (readStringLiteral ())
         | SOME #"." => readNumericLiteral ()
         | SOME c => if isAsciiDigit c then readNumericLiteral () else syntaxErr "Expected literal"
         | NONE => syntaxErr "Expected literal")

      fun readAnnotations () : annotation list =
        let
          fun loop acc =
            if tryExact "%" then
              let
                val nm = resolveAnnQName (expectEQName "Expected annotation name after '%'")
                val args =
                  if tryExact "(" then
                    if tryExact ")" then []
                    else
                      let
                        fun readArgs a =
                          let val lit = readLiteral ()
                          in
                            if tryExact "," then readArgs (lit :: a)
                            else (expectExact ")"; List.rev (lit :: a))
                          end
                      in readArgs [] end
                  else []
              in
                loop ({name = nm, args = args} :: acc)
              end
            else List.rev acc
        in
          loop []
        end

      (* ---- SequenceType / ItemType / KindTest ---- *)

      fun parseKindTest () : XPathEval.kind_test option =
        let
          val st = save ()
          val () = skipWs ()
        in
          case readNCNameRaw () of
            NONE => (restore st; NONE)
          | SOME kw =>
              let
                val () = skipWs ()
              in
                if peek () <> SOME #"(" then (restore st; NONE)
                else
                  case kw of
                    "node" => (expectExact "("; expectExact ")"; SOME XPathEval.AnyKind)
                  | "text" => (expectExact "("; expectExact ")"; SOME XPathEval.TextKind)
                  | "comment" => (expectExact "("; expectExact ")"; SOME XPathEval.CommentKind)
                  | "namespace-node" => (expectExact "("; expectExact ")"; SOME XPathEval.NamespaceKind)
                  | "processing-instruction" =>
                      (expectExact "(";
                       if tryExact ")" then SOME (XPathEval.PIKind NONE)
                       else
                         let
                           val target =
                             case peek () of
                               SOME #"\"" => readStringLiteral ()
                             | SOME #"'" => readStringLiteral ()
                             | _ => expectNCName "Expected NCName or string in processing-instruction()"
                           val () = expectExact ")"
                         in SOME (XPathEval.PIKind (SOME target)) end)
                  | "document-node" =>
                      (expectExact "(";
                       if tryExact ")" then SOME (XPathEval.DocumentKind NONE)
                       else
                         let
                           val inner =
                             case parseKindTest () of
                               SOME kt => kt
                             | NONE => syntaxErr "Expected element() or schema-element() inside document-node()"
                           val () = expectExact ")"
                         in SOME (XPathEval.DocumentKind (SOME inner)) end)
                  | "element" =>
                      (expectExact "(";
                       if tryExact ")" then
                         SOME (XPathEval.ElementKind {name = NONE, typeName = NONE, nillable = false})
                       else
                         let
                           val nameOpt =
                             if tryExact "*" then NONE
                             else SOME (resolveElemQName (expectEQName "Expected element name or '*'"))
                           val (tyOpt, nillable) =
                             if tryExact "," then
                               let
                                 val tn = resolveTypeQName (expectEQName "Expected type name in element()")
                                 val nilB = tryExact "?"
                               in (SOME tn, nilB) end
                             else (NONE, false)
                           val () = expectExact ")"
                         in SOME (XPathEval.ElementKind {name = nameOpt, typeName = tyOpt, nillable = nillable}) end)
                  | "attribute" =>
                      (expectExact "(";
                       if tryExact ")" then
                         SOME (XPathEval.AttributeKind {name = NONE, typeName = NONE})
                       else
                         let
                           val nameOpt =
                             if tryExact "*" then NONE
                             else SOME (resolveAttrQName (expectEQName "Expected attribute name or '*'"))
                           val tyOpt =
                             if tryExact "," then
                               SOME (resolveTypeQName (expectEQName "Expected type name in attribute()"))
                             else NONE
                           val () = expectExact ")"
                         in SOME (XPathEval.AttributeKind {name = nameOpt, typeName = tyOpt}) end)
                  | "schema-element" =>
                      (expectExact "(";
                       let val q = resolveElemQName (expectEQName "Expected element QName in schema-element()")
                       in expectExact ")"; SOME (XPathEval.SchemaElementKind q) end)
                  | "schema-attribute" =>
                      (expectExact "(";
                       let val q = resolveAttrQName (expectEQName "Expected attribute QName in schema-attribute()")
                       in expectExact ")"; SOME (XPathEval.SchemaAttributeKind q) end)
                  | _ => (restore st; NONE)
              end
        end

      fun parseItemType () : XPathEval.item_type =
        withDepth (fn () =>
        let
          val () = skipWs ()
          val _ = readAnnotations ()
          val () = skipWs ()
        in
          if tryExact "(" then
            let val it = parseItemType ()
            in expectExact ")"; it end
          else
            case parseKindTest () of
              SOME kt => XPathEval.ItemKind kt
            | NONE =>
                let val st = save ()
                in
                  case readNCNameRaw () of
                    SOME "item" =>
                      if tryExact "(" then (expectExact ")"; XPathEval.ItemAny)
                      else (restore st; XPathEval.ItemAtomic (resolveTypeQName (expectEQName "Expected item type")))
                  | SOME "function" =>
                      if tryExact "(" then
                        if tryExact "*" then (expectExact ")"; XPathEval.ItemFunctionAny)
                        else
                          let
                            val params =
                              if tryExact ")" then []
                              else
                                let
                                  fun loop acc =
                                    let val pt = parseSequenceType ()
                                    in
                                      if tryExact "," then loop (pt :: acc)
                                      else (expectExact ")"; List.rev (pt :: acc))
                                    end
                                in loop [] end
                            val () = expectKeyword "as"
                            val ret = parseSequenceType ()
                          in
                            XPathEval.ItemFunction {params = params, ret = ret}
                          end
                      else (restore st; XPathEval.ItemAtomic (resolveTypeQName (expectEQName "Expected item type")))
                  | SOME "map" =>
                      if tryExact "(" then
                        if tryExact "*" then (expectExact ")"; XPathEval.ItemMapAny)
                        else
                          let
                            val k = resolveTypeQName (expectEQName "Expected atomic key type in map()")
                            val () = expectExact ","
                            val v = parseSequenceType ()
                            val () = expectExact ")"
                          in
                            XPathEval.ItemMap {key = k, value = v}
                          end
                      else (restore st; XPathEval.ItemAtomic (resolveTypeQName (expectEQName "Expected item type")))
                  | SOME "array" =>
                      if tryExact "(" then
                        if tryExact "*" then (expectExact ")"; XPathEval.ItemArrayAny)
                        else
                          let
                            val v = parseSequenceType ()
                            val () = expectExact ")"
                          in
                            XPathEval.ItemArray v
                          end
                      else (restore st; XPathEval.ItemAtomic (resolveTypeQName (expectEQName "Expected item type")))
                  | _ =>
                      (restore st;
                       XPathEval.ItemAtomic (resolveTypeQName (expectEQName "Expected ItemType")))
                end
        end)

      and parseSequenceType () : XPathEval.sequence_type =
        let
          val st = save ()
        in
          if tryKeyword "empty-sequence" andalso tryExact "(" then
            (expectExact ")"; (XPathEval.ItemAny, XPathEval.OccZero))
          else
            let
              val () = restore st
              val it = parseItemType ()
              val occ =
                if tryExact "?" then XPathEval.OccOpt
                else if tryExact "*" then XPathEval.OccStar
                else if tryExact "+" then XPathEval.OccPlus
                else XPathEval.OccOne
            in
              (it, occ)
            end
        end

      fun parseNameTest (isAttr : bool) : name_test =
        let
          val () = skipWs ()
          val st = save ()
        in
          if startsWithRaw "Q{" then
            let
              val () = advanceN 2
              fun scanUri acc =
                if eof () then syntaxErr "Unterminated BracedURILiteral"
                else
                  let val c = advance ()
                  in
                    if c = #"}" then String.concat (List.rev acc)
                    else if c = #"{" then syntaxErr "Unescaped '{' in BracedURILiteral"
                    else if c = #"&" then scanUri (decodeEntityRefRaw () :: acc)
                    else scanUri (str c :: acc)
                  end
              val u = String.concatWith " " (String.tokens isXmlWs (scanUri []))
              val uriOpt = if u = "" then NONE else SOME u
            in
              if peek () = SOME #"*" then (ignore (advance ()); WildUri uriOpt)
              else
                case readNCNameRaw () of
                  SOME loc => ExactQName {uri = uriOpt, localName = loc, prefix = NONE}
                | NONE => syntaxErr "Expected NCName or '*' after BracedURILiteral"
            end
          else if startsWithRaw "*:" then
            (advanceN 2;
             case readNCNameRaw () of
               SOME loc => WildLocal loc
             | NONE => syntaxErr "Expected NCName after '*:'")
          else if peek () = SOME #"*" then
            (ignore (advance ()); WildAny)
          else
            case readNCNameRaw () of
              NONE => (restore st; syntaxErr "Expected NameTest")
            | SOME first =>
                if startsWithRaw ":*" then
                  (advanceN 2;
                   let val u = resolvePrefix first
                   in WildUri (if u = "" then NONE else SOME u) end)
                else if peek () = SOME #":" andalso peekAt 1 <> SOME #":" andalso peekAt 1 <> SOME #"=" then
                  let
                    val st2 = save ()
                    val () = ignore (advance ())
                  in
                    case readNCNameRaw () of
                      SOME loc => ExactQName (resolveRawQName NONE (RawPrefixed (first, loc)))
                    | NONE => (restore st2; ExactQName (if isAttr then resolveAttrQName (RawLocal first) else resolveElemQName (RawLocal first)))
                  end
                else
                  ExactQName (if isAttr then resolveAttrQName (RawLocal first) else resolveElemQName (RawLocal first))
        end

      (* ---- Expression parser ---- *)

      fun parseExpr () : expr =
        let
          val first = parseExprSingle ()
          fun loop acc =
            if tryExact "," then loop (parseExprSingle () :: acc)
            else
              case List.rev acc of
                [e] => e
              | es => ESeq es
        in
          loop [first]
        end

      and parseOptExpr () : expr =
        (skipWs ();
         if peek () = SOME #"}" orelse peek () = SOME #")" then ESeq []
         else parseExpr ())

      and parseExprSingle () : expr =
        withDepth (fn () =>
        let
          val () = skipWs ()
          val p0 = curPos ()
          val e =
            if isFlworStart () then parseFlwor ()
            else if isQuantStart () then parseQuant ()
            else if isKeywordFollowedBy ("switch", "(") then parseSwitch ()
            else if isKeywordFollowedBy ("typeswitch", "(") then parseTypeswitch ()
            else if isKeywordFollowedBy ("if", "(") then parseIf ()
            else if isKeywordFollowedBy ("try", "{") then parseTryCatch ()
            else if #enableUpdate opts andalso isUpdateStart () then parseUpdateExpr ()
            else parseOrExpr ()
        in
          ESpanned (e, spanFrom p0)
        end)

      and isKeywordFollowedBy (kw : string, nextTok : string) : bool =
        let
          val st = save ()
          val ok = tryKeyword kw andalso startsWith nextTok
        in
          restore st; ok
        end

      and isFlworStart () : bool =
        let
          val st = save ()
          val ok =
            if tryKeyword "for" then
              startsWith "$" orelse peekKeyword "tumbling" orelse peekKeyword "sliding"
            else if tryKeyword "let" then
              startsWith "$" orelse (#enableFullText opts andalso peekKeyword "score")
            else false
        in
          restore st; ok
        end

      and isQuantStart () : bool =
        let
          val st = save ()
          val ok = (tryKeyword "some" orelse tryKeyword "every") andalso startsWith "$"
        in
          restore st; ok
        end

      and isUpdateStart () : bool =
        let
          val st = save ()
          val ok =
            if tryKeyword "insert" then peekKeyword "node" orelse peekKeyword "nodes"
            else if tryKeyword "delete" then peekKeyword "node" orelse peekKeyword "nodes"
            else if tryKeyword "replace" then peekKeyword "node" orelse peekKeyword "value"
            else if tryKeyword "rename" then peekKeyword "node"
            else if tryKeyword "copy" then startsWith "$"
            else false
        in
          restore st; ok
        end

      and parseVarName () : XmlName.qname =
        (expectExact "$";
         resolveVarQName (expectEQName "Expected variable name after '$'"))

      and parseOptTypeDecl () : XPathEval.sequence_type option =
        if tryKeyword "as" then SOME (parseSequenceType ()) else NONE

      (* ---- FLWOR (XQuery 3.1 generalized clause order + windows + FT score) ---- *)

      and parseWindowVars () =
        let
          val curItem = if startsWith "$" then SOME (parseVarName ()) else NONE
          val posVar = if tryKeyword "at" then SOME (parseVarName ()) else NONE
          val prevItem = if tryKeyword "previous" then SOME (parseVarName ()) else NONE
          val nextItem = if tryKeyword "next" then SOME (parseVarName ()) else NONE
          val () = expectKeyword "when"
          val whenExpr = parseExprSingle ()
        in
          {curItem = curItem, posVar = posVar, prevItem = prevItem, nextItem = nextItem, whenExpr = whenExpr}
        end

      and checkWindowVarsDistinct (wVar : XmlName.qname,
                                   sc : {curItem : XmlName.qname option, posVar : XmlName.qname option, prevItem : XmlName.qname option, nextItem : XmlName.qname option, whenExpr : expr},
                                   ecOpt : {only : bool, curItem : XmlName.qname option, posVar : XmlName.qname option, prevItem : XmlName.qname option, nextItem : XmlName.qname option, whenExpr : expr} option) : unit =
        let
          fun optToList NONE = [] | optToList (SOME x) = [x]
          val all =
            wVar ::
            optToList (#curItem sc) @ optToList (#posVar sc) @ optToList (#prevItem sc) @ optToList (#nextItem sc) @
            (case ecOpt of
               NONE => []
             | SOME ec =>
                 optToList (#curItem ec) @ optToList (#posVar ec) @ optToList (#prevItem ec) @ optToList (#nextItem ec))
          fun chk [] = ()
            | chk (v :: rest) =
                if List.exists (fn u => XmlName.equalExpanded (v, u)) rest then
                  fail ("XQST0103", "Duplicate window variable '$" ^ XmlName.qualifiedName v ^ "'", curSpan ())
                else chk rest
        in
          chk all
        end

      and parseFlworClause () : flwor_clause option =
        if isFlworStart () then
          if tryKeyword "for" then
            if tryKeyword "tumbling" then
              let
                val () = expectKeyword "window"
                val v = parseVarName ()
                val vt = parseOptTypeDecl ()
                val () = expectKeyword "in"
                val e = parseExprSingle ()
                val () = expectKeyword "start"
                val sc = parseWindowVars ()
                val ec =
                  let
                    val onlyB = tryKeyword "only"
                  in
                    if onlyB then
                      (expectKeyword "end";
                       let val ev = parseWindowVars ()
                       in SOME {only = true, curItem = #curItem ev, posVar = #posVar ev, prevItem = #prevItem ev, nextItem = #nextItem ev, whenExpr = #whenExpr ev} end)
                    else if tryKeyword "end" then
                      let val ev = parseWindowVars ()
                      in SOME {only = false, curItem = #curItem ev, posVar = #posVar ev, prevItem = #prevItem ev, nextItem = #nextItem ev, whenExpr = #whenExpr ev} end
                    else NONE
                  end
                val () = checkWindowVarsDistinct (v, sc, ec)
              in
                SOME (WindowClause {tumbling = true, var = v, varType = vt, expr = e, startCond = sc, endCond = ec})
              end
            else if tryKeyword "sliding" then
              let
                val () = expectKeyword "window"
                val v = parseVarName ()
                val vt = parseOptTypeDecl ()
                val () = expectKeyword "in"
                val e = parseExprSingle ()
                val () = expectKeyword "start"
                val sc = parseWindowVars ()
                val onlyB = tryKeyword "only"
                val () = expectKeyword "end"
                val ev = parseWindowVars ()
                val ec = SOME {only = onlyB, curItem = #curItem ev, posVar = #posVar ev, prevItem = #prevItem ev, nextItem = #nextItem ev, whenExpr = #whenExpr ev}
                val () = checkWindowVarsDistinct (v, sc, ec)
              in
                SOME (WindowClause {
                  tumbling = false, var = v, varType = vt, expr = e, startCond = sc,
                  endCond = ec
                })
              end
            else
              let
                fun readBindings acc =
                  let
                    val v = parseVarName ()
                    val vt = parseOptTypeDecl ()
                    val ae = if tryKeyword "allowing" then (expectKeyword "empty"; true) else false
                    val pv = if tryKeyword "at" then SOME (parseVarName ()) else NONE
                    val sv =
                      if #enableFullText opts andalso tryKeyword "score" then SOME (parseVarName ())
                      else NONE
                    val () = expectKeyword "in"
                    val e = parseExprSingle ()
                    val b = {var = v, varType = vt, allowingEmpty = ae, posVar = pv, scoreVar = sv, expr = e}
                  in
                    if tryExact "," then readBindings (b :: acc)
                    else List.rev (b :: acc)
                  end
              in
                SOME (ForClause (readBindings []))
              end
          else
            let
              val () = expectKeyword "let"
              fun readBindings acc =
                let
                  val (vOpt, vtOpt, sOpt) =
                    if #enableFullText opts andalso tryKeyword "score" then
                      (NONE, NONE, SOME (parseVarName ()))
                    else
                      let
                        val v = parseVarName ()
                        val vt = parseOptTypeDecl ()
                        val sv =
                          if #enableFullText opts andalso tryKeyword "score" then SOME (parseVarName ())
                          else NONE
                      in (SOME v, vt, sv) end
                  val () = expectExact ":="
                  val e = parseExprSingle ()
                  val b = {var = vOpt, varType = vtOpt, scoreVar = sOpt, expr = e}
                in
                  if tryExact "," then readBindings (b :: acc)
                  else List.rev (b :: acc)
                end
            in
              SOME (LetClause (readBindings []))
            end
        else if tryKeyword "where" then
          SOME (WhereClause (parseExprSingle ()))
        else if tryKeyword "group" then
          let
            val () = expectKeyword "by"
            fun readSpecs acc =
              let
                val v = parseVarName ()
                val (vt, initE) =
                  if tryKeyword "as" then
                    let val t = parseSequenceType ()
                        val () = expectExact ":="
                    in (SOME t, SOME (parseExprSingle ())) end
                  else if tryExact ":=" then
                    (NONE, SOME (parseExprSingle ()))
                  else (NONE, NONE)
                val colOpt = if tryKeyword "collation" then SOME (readURILiteral ()) else NONE
                val sp = {var = v, varType = vt, initExpr = initE, collation = colOpt}
              in
                if tryExact "," then readSpecs (sp :: acc)
                else List.rev (sp :: acc)
              end
          in
            SOME (GroupByClause (readSpecs []))
          end
        else if peekKeyword "stable" orelse peekKeyword "order" then
          let
            val st = save ()
            val stable = tryKeyword "stable"
          in
            if tryKeyword "order" andalso tryKeyword "by" then
              let
                fun readSpecs acc =
                  let
                    val e = parseExprSingle ()
                    val asc =
                      if tryKeyword "ascending" then true
                      else if tryKeyword "descending" then false
                      else true
                    val emp =
                      if tryKeyword "empty" then
                        if tryKeyword "greatest" then SOME EmptyGreatest
                        else (expectKeyword "least"; SOME EmptyLeast)
                      else NONE
                    val colOpt = if tryKeyword "collation" then SOME (readURILiteral ()) else NONE
                    val sp = {expr = e, ascending = asc, emptyOrder = emp, collation = colOpt}
                  in
                    if tryExact "," then readSpecs (sp :: acc)
                    else List.rev (sp :: acc)
                  end
              in
                SOME (OrderByClause {stable = stable, specs = readSpecs []})
              end
            else (restore st; NONE)
          end
        else if tryKeyword "count" then
          SOME (CountClause (parseVarName ()))
        else NONE

      and parseFlwor () : expr =
        let
          fun loop acc =
            case parseFlworClause () of
              SOME cl => loop (cl :: acc)
            | NONE => List.rev acc
          val clauses = loop []
          val () = expectKeyword "return"
          val ret = parseExprSingle ()
        in
          EFlwor {clauses = clauses, ret = ret}
        end

      and parseQuant () : expr =
        let
          val isEvery =
            if tryKeyword "every" then true
            else (expectKeyword "some"; false)
          fun readBindings acc =
            let
              val v = parseVarName ()
              val vt = parseOptTypeDecl ()
              val () = expectKeyword "in"
              val e = parseExprSingle ()
            in
              if tryExact "," then readBindings ((v, vt, e) :: acc)
              else List.rev ((v, vt, e) :: acc)
            end
          val bs = readBindings []
          val () = expectKeyword "satisfies"
          val sat = parseExprSingle ()
        in
          EQuant {every = isEvery, bindings = bs, sat = sat}
        end

      and parseIf () : expr =
        let
          val () = expectKeyword "if"
          val () = expectExact "("
          val c = parseExpr ()
          val () = expectExact ")"
          val () = expectKeyword "then"
          val t = parseExprSingle ()
          val () = expectKeyword "else"
          val e = parseExprSingle ()
        in
          EIf {cond = c, thenE = t, elseE = e}
        end

      and parseSwitch () : expr =
        let
          val () = expectKeyword "switch"
          val () = expectExact "("
          val target = parseExpr ()
          val () = expectExact ")"
          fun readCases acc =
            if tryKeyword "case" then
              let
                fun readOps ops =
                  let val opE = parseExprSingle ()
                  in
                    if tryKeyword "case" then readOps (opE :: ops)
                    else List.rev (opE :: ops)
                  end
                val ops = readOps []
                val () = expectKeyword "return"
                val ret = parseExprSingle ()
              in
                readCases ((ops, ret) :: acc)
              end
            else List.rev acc
          val cases = readCases []
          val () = if null cases then syntaxErr "switch expression requires at least one case clause" else ()
          val () = expectKeyword "default"
          val () = expectKeyword "return"
          val defE = parseExprSingle ()
        in
          ESwitch {expr = target, cases = cases, default = defE}
        end

      and parseTypeswitch () : expr =
        let
          val () = expectKeyword "typeswitch"
          val () = expectExact "("
          val target = parseExpr ()
          val () = expectExact ")"
          fun readCases acc =
            if tryKeyword "case" then
              let
                val vOpt =
                  if startsWith "$" then
                    let val v = parseVarName ()
                        val () = expectKeyword "as"
                    in SOME v end
                  else NONE
                fun readTypes ts =
                  let val t = parseSequenceType ()
                  in
                    if tryExact "|" then readTypes (t :: ts)
                    else List.rev (t :: ts)
                  end
                val ts = readTypes []
                val () = expectKeyword "return"
                val body = parseExprSingle ()
              in
                readCases ({var = vOpt, types = ts, body = body} :: acc)
              end
            else List.rev acc
          val cases = readCases []
          val () = if null cases then syntaxErr "typeswitch requires at least one case clause" else ()
          val () = expectKeyword "default"
          val defVar = if startsWith "$" then SOME (parseVarName ()) else NONE
          val () = expectKeyword "return"
          val defBody = parseExprSingle ()
        in
          ETypeswitch {expr = target, cases = cases, default = {var = defVar, body = defBody}}
        end

      and parseTryCatch () : expr =
        let
          val () = expectKeyword "try"
          val () = expectExact "{"
          val body = parseExpr ()
          val () = expectExact "}"
          fun readCatches acc =
            if tryKeyword "catch" then
              let
                fun readCodes cs =
                  let val nt = parseNameTest false
                  in
                    if tryExact "|" then readCodes (nt :: cs)
                    else List.rev (nt :: cs)
                  end
                val codes = readCodes []
                val () = expectExact "{"
                val cBody = parseExpr ()
                val () = expectExact "}"
              in
                readCatches ({codes = codes, body = cBody} :: acc)
              end
            else List.rev acc
          val catches = readCatches []
          val () = if null catches then syntaxErr "try expression requires at least one catch clause" else ()
        in
          ETryCatch {body = body, catches = catches}
        end

      (* ---- Update 3.0 expressions ---- *)

      and parseUpdateExpr () : expr =
        if tryKeyword "insert" then
          let
            val _ = if tryKeyword "nodes" then () else expectKeyword "node"
            val srcE = parseExprSingle ()
            val posK =
              if tryKeyword "as" then
                if tryKeyword "first" then (expectKeyword "into"; InsertFirst)
                else (expectKeyword "last"; expectKeyword "into"; InsertLast)
              else if tryKeyword "into" then InsertInto
              else if tryKeyword "before" then InsertBefore
              else (expectKeyword "after"; InsertAfter)
            val tgtE = parseExprSingle ()
          in
            EUpdate (UpdInsert {source = srcE, pos = posK, target = tgtE})
          end
        else if tryKeyword "delete" then
          let
            val _ = if tryKeyword "nodes" then () else expectKeyword "node"
            val tgtE = parseExprSingle ()
          in
            EUpdate (UpdDelete tgtE)
          end
        else if tryKeyword "replace" then
          if tryKeyword "value" then
            let
              val () = expectKeyword "of"
              val () = expectKeyword "node"
              val tgtE = parseExprSingle ()
              val () = expectKeyword "with"
              val repE = parseExprSingle ()
            in
              EUpdate (UpdReplaceValue {target = tgtE, replacement = repE})
            end
          else
            let
              val () = expectKeyword "node"
              val tgtE = parseExprSingle ()
              val () = expectKeyword "with"
              val repE = parseExprSingle ()
            in
              EUpdate (UpdReplaceNode {target = tgtE, replacement = repE})
            end
        else if tryKeyword "rename" then
          let
            val () = expectKeyword "node"
            val tgtE = parseExprSingle ()
            val () = expectKeyword "as"
            val nameE = parseExprSingle ()
          in
            EUpdate (UpdRename {target = tgtE, newName = nameE})
          end
        else
          let
            val () = expectKeyword "copy"
            fun readCopies acc =
              let
                val v = parseVarName ()
                val () = expectExact ":="
                val e = parseExprSingle ()
              in
                if tryExact "," then readCopies ((v, e) :: acc)
                else List.rev ((v, e) :: acc)
              end
            val copies = readCopies []
            val () = expectKeyword "modify"
            val modE = parseExprSingle ()
            val () = expectKeyword "return"
            val retE = parseExprSingle ()
          in
            EUpdate (UpdTransform {copies = copies, modify = modE, ret = retE})
          end

      (* ---- Boolean / Comparison / Full Text / TransformWith ---- *)

      and parseOrExpr () : expr =
        let
          fun loop lhs =
            if tryKeyword "or" then loop (EBinOp (OpOr, lhs, parseAndExpr ()))
            else lhs
        in
          loop (parseAndExpr ())
        end

      and parseAndExpr () : expr =
        let
          fun loop lhs =
            if tryKeyword "and" then loop (EBinOp (OpAnd, lhs, parseComparisonExpr ()))
            else lhs
        in
          loop (parseComparisonExpr ())
        end

      and parseComparisonExpr () : expr =
        let
          val lhs = parseFTContainsExpr ()
          val opOpt =
            if tryKeyword "eq" then SOME OpValEq
            else if tryKeyword "ne" then SOME OpValNe
            else if tryKeyword "lt" then SOME OpValLt
            else if tryKeyword "le" then SOME OpValLe
            else if tryKeyword "gt" then SOME OpValGt
            else if tryKeyword "ge" then SOME OpValGe
            else if tryKeyword "is" then SOME OpNodeIs
            else if tryExact "!=" then SOME OpGenNe
            else if tryExact "<=" then SOME OpGenLe
            else if tryExact ">=" then SOME OpGenGe
            else if tryExact "<<" then SOME OpNodeBefore
            else if tryExact ">>" then SOME OpNodeAfter
            else if tryExact "=" then SOME OpGenEq
            else if tryExact "<" then SOME OpGenLt
            else if tryExact ">" then SOME OpGenGt
            else NONE
        in
          case opOpt of
            NONE => lhs
          | SOME oper => EBinOp (oper, lhs, parseFTContainsExpr ())
        end

      (* ---- Full Text 3.0 grammar ---- *)

      and parseFTContainsExpr () : expr =
        let
          val lhs = parseTransformWithExpr ()
        in
          if #enableFullText opts then
            let
              val st = save ()
            in
              if tryKeyword "contains" andalso tryKeyword "text" then
                let
                  val sel = parseFTSelection ()
                  val ignOpt =
                    let val st2 = save ()
                    in
                      if tryKeyword "without" andalso tryKeyword "content" then
                        SOME (parseUnionExpr ())
                      else (restore st2; NONE)
                    end
                in
                  EFTContains {source = lhs, selection = sel, ignore = ignOpt}
                end
              else (restore st; lhs)
            end
          else lhs
        end

      and parseFTUnit () : ft_unit =
        if tryKeyword "words" orelse tryKeyword "word" then FTWordsUnit
        else if tryKeyword "sentences" orelse tryKeyword "sentence" then FTSentencesUnit
        else if tryKeyword "paragraphs" orelse tryKeyword "paragraph" then FTParagraphsUnit
        else syntaxErr "Expected Full Text unit (words, sentences, or paragraphs)"

      and parseFTRange () : ft_range =
        if tryKeyword "exactly" then FTExactly (parseAdditiveExpr ())
        else if tryKeyword "at" then
          if tryKeyword "least" then FTAtLeast (parseAdditiveExpr ())
          else (expectKeyword "most"; FTAtMost (parseAdditiveExpr ()))
        else if tryKeyword "from" then
          let
            val lo = parseAdditiveExpr ()
            val () = expectKeyword "to"
            val hi = parseAdditiveExpr ()
          in FTFromTo (lo, hi) end
        else syntaxErr "Expected Full Text range (exactly, at least, at most, from ... to)"

      and parseFTSelection () : ft_selection =
        withDepth (fn () =>
        let
          val base = parseFTOr ()
          val filters = parseFTPosFilters []
          val sel1 =
            if null filters then base
            else FTPosFilter {inner = base, filters = filters}
          val trailingOpts = parseFTMatchOptions []
        in
          if null trailingOpts then sel1
          else FTPrimary {body = FTGroup sel1, weight = NONE, options = trailingOpts}
        end)

      and parseFTPosFilters (acc : ft_pos_filter list) : ft_pos_filter list =
        if tryKeyword "ordered" then parseFTPosFilters (FTOrdered :: acc)
        else if tryKeyword "window" then
          let
            val sz = parseAdditiveExpr ()
            val u = parseFTUnit ()
          in parseFTPosFilters (FTWindow {size = sz, unit = u} :: acc) end
        else if tryKeyword "distance" then
          let
            val r = parseFTRange ()
            val u = parseFTUnit ()
          in parseFTPosFilters (FTDistance {range = r, unit = u} :: acc) end
        else if tryKeyword "same" then
          let
            val u =
              if tryKeyword "sentence" then FTSentencesUnit
              else (expectKeyword "paragraph"; FTParagraphsUnit)
          in parseFTPosFilters (FTSameScope u :: acc) end
        else if tryKeyword "different" then
          let
            val u =
              if tryKeyword "sentence" then FTSentencesUnit
              else (expectKeyword "paragraph"; FTParagraphsUnit)
          in parseFTPosFilters (FTDiffScope u :: acc) end
        else if tryKeyword "at" then
          if tryKeyword "start" then parseFTPosFilters (FTAtStart :: acc)
          else (expectKeyword "end"; parseFTPosFilters (FTAtEnd :: acc))
        else if tryKeyword "entire" then
          (expectKeyword "content"; parseFTPosFilters (FTEntireContent :: acc))
        else List.rev acc

      and parseFTOr () : ft_selection =
        let
          val first = parseFTAnd ()
          fun loop acc =
            if tryKeyword "ftor" then loop (parseFTAnd () :: acc)
            else
              case List.rev acc of
                [s] => s
              | ss => FTOr ss
        in
          loop [first]
        end

      and parseFTAnd () : ft_selection =
        let
          val first = parseFTMildNot ()
          fun loop acc =
            if tryKeyword "ftand" then loop (parseFTMildNot () :: acc)
            else
              case List.rev acc of
                [s] => s
              | ss => FTAnd ss
        in
          loop [first]
        end

      and parseFTMildNot () : ft_selection =
        let
          val first = parseFTUnaryNot ()
          fun loop lhs =
            let val st = save ()
            in
              if tryKeyword "not" andalso tryKeyword "in" then
                loop (FTMildNot (lhs, parseFTUnaryNot ()))
              else (restore st; lhs)
            end
        in
          loop first
        end

      and parseFTUnaryNot () : ft_selection =
        if tryKeyword "ftnot" then FTNot (parseFTPrimaryWithOptions ())
        else parseFTPrimaryWithOptions ()

      and parseFTMatchOptions (acc : ft_match_opt list) : ft_match_opt list =
        if not (tryKeyword "using") then List.rev acc
        else
          let
            val opt =
              if tryKeyword "case" then
                if tryKeyword "insensitive" then FTCase FTCaseInsensitive
                else (expectKeyword "sensitive"; FTCase FTCaseSensitive)
              else if tryKeyword "lowercase" then FTCase FTLowercase
              else if tryKeyword "uppercase" then FTCase FTUppercase
              else if tryKeyword "diacritics" then
                if tryKeyword "sensitive" then FTDiacritics true
                else (expectKeyword "insensitive"; FTDiacritics false)
              else if tryKeyword "stemming" then FTStemming true
              else if tryKeyword "wildcards" then FTWildcards true
              else if tryKeyword "language" then FTLanguage (readStringLiteral ())
              else if tryKeyword "no" then
                if tryKeyword "stemming" then FTStemming false
                else if tryKeyword "wildcards" then FTWildcards false
                else if tryKeyword "stop" then (expectKeyword "words"; FTStopWords FTStopNone)
                else if tryKeyword "thesaurus" then FTThesaurus FTThesaurusNone
                else syntaxErr "Expected stemming, wildcards, stop words, or thesaurus after 'using no'"
              else if tryKeyword "stop" then
                (expectKeyword "words"; FTStopWords (parseFTStopWords ()))
              else if tryKeyword "thesaurus" then
                FTThesaurus (parseFTThesaurus ())
              else syntaxErr "Unknown Full Text match option after 'using'"
          in
            parseFTMatchOptions (opt :: acc)
          end

      and parseFTStringList () : string list =
        let
          val () = expectExact "("
          fun loop acc =
            let val s = readStringLiteral ()
            in
              if tryExact "," then loop (s :: acc)
              else (expectExact ")"; List.rev (s :: acc))
            end
        in loop [] end

      and parseFTStopWords () : ft_stop_spec =
        let
          val base =
            if tryKeyword "default" then FTStopDefault
            else if tryKeyword "at" then FTStopAt (readURILiteral ())
            else FTStopWordsList (parseFTStringList ())
          fun ext cur =
            if tryKeyword "union" then ext (FTStopUnion (cur, parseFTStringList ()))
            else if tryKeyword "except" then ext (FTStopExcept (cur, parseFTStringList ()))
            else cur
        in
          ext base
        end

      and parseFTThesaurus () : ft_thesaurus_spec =
        let
          fun parseOne () =
            if tryKeyword "default" then FTThesaurusDefault
            else
              let
                val () = expectKeyword "at"
                val uri = readURILiteral ()
                val rel = if tryKeyword "relationship" then SOME (readStringLiteral ()) else NONE
                val lvls =
                  if peekKeyword "exactly" orelse peekKeyword "at" orelse peekKeyword "from" then
                    let val r = parseFTRange ()
                        val () = expectKeyword "levels"
                    in SOME r end
                  else NONE
              in
                FTThesaurusUri {uri = uri, relationship = rel, levels = lvls}
              end
        in
          if tryExact "(" then
            let
              val first = parseOne ()
              fun skipMore () =
                if tryExact "," then (ignore (parseOne ()); skipMore ())
                else expectExact ")"
              val () = skipMore ()
            in first end
          else parseOne ()
        end

      and parseFTPrimaryWithOptions () : ft_selection =
        let
          fun parseFTWordsRest (e : expr) : ft_primary_body =
            let
              val anyAll =
                if tryKeyword "any" then
                  if tryKeyword "word" then FTAnyWord else FTAny
                else if tryKeyword "all" then
                  if tryKeyword "words" then FTAllWords else FTAll
                else if tryKeyword "phrase" then FTPhrase
                else FTAny
              val timesOpt =
                if tryKeyword "occurs" then
                  let val r = parseFTRange ()
                      val () = expectKeyword "times"
                  in SOME r end
                else NONE
            in
              FTWords {expr = e, anyAll = anyAll, times = timesOpt}
            end

          val body =
            if startsWith "(" then
              let
                val stParen = save ()
                val () = expectExact "("
                (* Detect parenthesized comma-separated string list ('a', 'b') for FTWords *)
                val isStrSeq =
                  let
                    val stCheck = save ()
                    val ok =
                      (case peek () of
                         SOME #"\"" => (ignore (readStringLiteral ()); tryExact ",")
                       | SOME #"'" => (ignore (readStringLiteral ()); tryExact ",")
                       | _ => false)
                      handle _ => false
                  in restore stCheck; ok end
              in
                if isStrSeq then
                  let
                    val seqE = parseExpr ()
                    val () = expectExact ")"
                  in parseFTWordsRest seqE end
                else
                  let
                    val inner = parseFTSelection ()
                    val () = expectExact ")"
                    val _ = stParen
                  in FTGroup inner end
              end
            else
              let
                val e =
                  if tryExact "{" then
                    let val x = parseExpr ()
                        val () = expectExact "}"
                    in x end
                  else ELit (LitStr (readStringLiteral ()))
              in
                parseFTWordsRest e
              end
          val opts1 = parseFTMatchOptions []
          val weightOpt =
            if tryKeyword "weight" then
              (expectExact "{";
               let val w = parseExpr ()
                   val () = expectExact "}"
               in SOME w end)
            else NONE
          val opts2 = parseFTMatchOptions []
        in
          FTPrimary {body = body, weight = weightOpt, options = opts1 @ opts2}
        end

      and parseTransformWithExpr () : expr =
        let
          val base = parseStringConcatExpr ()
        in
          if #enableUpdate opts then
            let val st = save ()
            in
              if tryKeyword "transform" andalso tryKeyword "with" then
                let
                  val () = expectExact "{"
                  val modE = parseOptExpr ()
                  val () = expectExact "}"
                in
                  EUpdate (UpdTransformWith {source = base, modify = modE})
                end
              else (restore st; base)
            end
          else base
        end

      (* ---- StringConcat / Range / Arithmetic / Set / Type / Arrow ---- *)

      and parseStringConcatExpr () : expr =
        let
          fun loop lhs =
            if tryExact "||" then loop (EBinOp (OpConcat, lhs, parseRangeExpr ()))
            else lhs
        in
          loop (parseRangeExpr ())
        end

      and parseRangeExpr () : expr =
        let
          val lhs = parseAdditiveExpr ()
        in
          if tryKeyword "to" then EBinOp (OpRange, lhs, parseAdditiveExpr ())
          else lhs
        end

      and parseAdditiveExpr () : expr =
        let
          fun loop lhs =
            if tryExact "+" then loop (EBinOp (OpAdd, lhs, parseMultiplicativeExpr ()))
            else if tryExact "-" then loop (EBinOp (OpSub, lhs, parseMultiplicativeExpr ()))
            else lhs
        in
          loop (parseMultiplicativeExpr ())
        end

      and parseMultiplicativeExpr () : expr =
        let
          fun loop lhs =
            if tryExact "*" then loop (EBinOp (OpMul, lhs, parseUnionExpr ()))
            else if tryKeyword "div" then loop (EBinOp (OpDiv, lhs, parseUnionExpr ()))
            else if tryKeyword "idiv" then loop (EBinOp (OpIDiv, lhs, parseUnionExpr ()))
            else if tryKeyword "mod" then loop (EBinOp (OpMod, lhs, parseUnionExpr ()))
            else lhs
        in
          loop (parseUnionExpr ())
        end

      and parseUnionExpr () : expr =
        let
          fun loop lhs =
            if startsWith "||" then lhs
            else if tryExact "|" orelse tryKeyword "union" then
              loop (EBinOp (OpUnion, lhs, parseIntersectExceptExpr ()))
            else lhs
        in
          loop (parseIntersectExceptExpr ())
        end

      and parseIntersectExceptExpr () : expr =
        let
          fun loop lhs =
            if tryKeyword "intersect" then
              loop (EBinOp (OpIntersect, lhs, parseInstanceofExpr ()))
            else if tryKeyword "except" then
              loop (EBinOp (OpExcept, lhs, parseInstanceofExpr ()))
            else lhs
        in
          loop (parseInstanceofExpr ())
        end

      and parseInstanceofExpr () : expr =
        let
          val lhs = parseTreatExpr ()
          val st = save ()
        in
          if tryKeyword "instance" andalso tryKeyword "of" then
            EInstanceOf (lhs, parseSequenceType ())
          else (restore st; lhs)
        end

      and parseTreatExpr () : expr =
        let
          val lhs = parseCastableExpr ()
          val st = save ()
        in
          if tryKeyword "treat" andalso tryKeyword "as" then
            ETreatAs (lhs, parseSequenceType ())
          else (restore st; lhs)
        end

      and parseCastableExpr () : expr =
        let
          val lhs = parseCastExpr ()
          val st = save ()
        in
          if tryKeyword "castable" andalso tryKeyword "as" then
            let
              val tn = resolveTypeQName (expectEQName "Expected atomic type after 'castable as'")
              val allowEmpty = tryExact "?"
            in ECastableAs (lhs, tn, allowEmpty) end
          else (restore st; lhs)
        end

      and parseCastExpr () : expr =
        let
          val lhs = parseArrowExpr ()
          val st = save ()
        in
          if tryKeyword "cast" andalso tryKeyword "as" then
            let
              val tn = resolveTypeQName (expectEQName "Expected atomic type after 'cast as'")
              val allowEmpty = tryExact "?"
            in ECastAs (lhs, tn, allowEmpty) end
          else (restore st; lhs)
        end

      and parseArrowExpr () : expr =
        let
          fun loop lhs =
            if tryExact "=>" then
              let
                val tgt =
                  if startsWith "$" then ArrowVar (parseVarName ())
                  else if tryExact "(" then
                    let val e = parseExpr ()
                        val () = expectExact ")"
                    in ArrowExpr e end
                  else ArrowQName (resolveFuncQName (expectEQName "Expected function specifier after '=>'"))
                val args = parseArgumentList ()
              in
                loop (EArrow {base = lhs, target = tgt, args = args})
              end
            else lhs
        in
          loop (parseUnaryExpr ())
        end

      and parseUnaryExpr () : expr =
        withDepth (fn () =>
        if tryExact "-" then EUnary (UMinus, parseUnaryExpr ())
        else if tryExact "+" then EUnary (UPlus, parseUnaryExpr ())
        else parseValueExpr ())

      and parseValueExpr () : expr =
        if isValidateStart () then parseValidateExpr ()
        else parseSimpleMapExpr ()

      and isValidateStart () : bool =
        let
          val st = save ()
          val ok =
            if tryKeyword "validate" then
              if startsWith "{" then true
              else if tryKeyword "strict" orelse tryKeyword "lax" then startsWith "{"
              else if tryKeyword "type" then
                (case readEQName () of SOME _ => startsWith "{" | NONE => false)
              else false
            else false
        in
          restore st; ok
        end

      and parseValidateExpr () : expr =
        let
          val () = expectKeyword "validate"
          val mode =
            if tryKeyword "strict" then ValStrict
            else if tryKeyword "lax" then ValLax
            else if tryKeyword "type" then ValType (resolveTypeQName (expectEQName "Expected type name after 'validate type'"))
            else ValStrict
          val () = expectExact "{"
          val e = parseExpr ()
          val () = expectExact "}"
        in
          EValidate {mode = mode, expr = e}
        end

      and parseSimpleMapExpr () : expr =
        let
          fun loop lhs =
            if startsWith "!=" then lhs
            else if tryExact "!" then loop (ESimpleMap (lhs, parsePathExpr ()))
            else lhs
        in
          loop (parsePathExpr ())
        end

      (* ---- PathExpr & StepExpr ---- *)

      and canStartRelativePath () : bool =
        let
          val () = skipWs ()
        in
          case peek () of
            NONE => false
          | SOME #"$" => true
          | SOME #"(" => true
          | SOME #"." => true
          | SOME #"@" => true
          | SOME #"*" => true
          | SOME #"\"" => true
          | SOME #"'" => true
          | SOME #"[" => true
          | SOME #"?" => true
          | SOME #"<" => true
          | SOME #"`" => startsWithRaw "``["
          | SOME #"%" => true
          | SOME c =>
              if isAsciiDigit c then true
              else
                (case peekCpRaw () of
                   SOME (cp, _) => isNCNameStartCp cp
                 | NONE => false)
        end

      and parsePathExpr () : expr =
        if tryExact "//" then
          let
            val descStep = EStep {axis = AxisDescendantOrSelf, test = KindTest XPathEval.AnyKind, preds = []}
            val rest = parseRelativePathSteps ()
          in
            EPath (ERoot :: descStep :: rest)
          end
        else if tryExact "/" then
          (* Leading-lone-slash rule per XPath/XQuery 3.1 *)
          if canStartRelativePath () then
            let
              val st = save ()
              val startsWithNonStepKw =
                (tryKeyword "union" orelse tryKeyword "intersect" orelse tryKeyword "except" orelse
                 tryKeyword "div" orelse tryKeyword "idiv" orelse tryKeyword "mod" orelse
                 tryKeyword "and" orelse tryKeyword "or" orelse tryKeyword "to" orelse
                 tryKeyword "eq" orelse tryKeyword "ne" orelse tryKeyword "lt" orelse
                 tryKeyword "le" orelse tryKeyword "gt" orelse tryKeyword "ge" orelse
                 tryKeyword "is" orelse tryKeyword "then" orelse tryKeyword "else" orelse
                 tryKeyword "return" orelse tryKeyword "where" orelse tryKeyword "order" orelse
                 tryKeyword "group" orelse tryKeyword "count" orelse tryKeyword "for" orelse
                 tryKeyword "let" orelse tryKeyword "satisfies" orelse tryKeyword "in" orelse
                 tryKeyword "case" orelse tryKeyword "default" orelse tryKeyword "catch" orelse
                 tryKeyword "modify" orelse tryKeyword "with" orelse tryKeyword "as" orelse
                 tryKeyword "into" orelse tryKeyword "before" orelse tryKeyword "after" orelse
                 tryKeyword "contains" orelse tryKeyword "ftor" orelse tryKeyword "ftand" orelse
                 tryKeyword "window" orelse tryKeyword "distance" orelse tryKeyword "ordered" orelse
                 tryKeyword "start" orelse tryKeyword "end" orelse tryKeyword "only" orelse
                 tryKeyword "when" orelse tryKeyword "previous" orelse tryKeyword "next")
                andalso not (startsWith "::" orelse startsWith "/" orelse startsWith "[")
              val () = restore st
            in
              if startsWithNonStepKw then ERoot
              else EPath (ERoot :: parseRelativePathSteps ())
            end
          else ERoot
        else
          let val steps = parseRelativePathSteps ()
          in
            case steps of
              [s] => s
            | _ => EPath steps
          end

      and parseRelativePathSteps () : expr list =
        let
          val first = parseStepExpr ()
          fun loop acc =
            if tryExact "//" then
              let val desc = EStep {axis = AxisDescendantOrSelf, test = KindTest XPathEval.AnyKind, preds = []}
              in loop (parseStepExpr () :: desc :: acc) end
            else if tryExact "/" then
              loop (parseStepExpr () :: acc)
            else List.rev acc
        in
          loop [first]
        end

      and parseStepExpr () : expr =
        let
          val () = skipWs ()
        in
          if tryExact ".." then
            let val preds = parsePredicates []
            in EStep {axis = AxisParent, test = KindTest XPathEval.AnyKind, preds = preds} end
          else if tryExact "@" then
            let
              val nt = parseNodeTest true
              val preds = parsePredicates []
            in EStep {axis = AxisAttribute, test = nt, preds = preds} end
          else if isAxisStep () then
            let
              val axName = expectNCName "Expected axis name"
              val () = expectExact "::"
              val ax =
                case axisFromName axName of
                  SOME a => a
                | NONE => syntaxErr ("Unknown XPath axis '" ^ axName ^ "'")
              val nt = parseNodeTest (ax = AxisAttribute)
              val preds = parsePredicates []
            in EStep {axis = ax, test = nt, preds = preds} end
          else if isPrimaryStart () then
            parsePostfixExpr ()
          else
            let
              val nt = parseNodeTest false
              val preds = parsePredicates []
            in
              EStep {axis = AxisChild, test = nt, preds = preds}
            end
        end

      and isAxisStep () : bool =
        let
          val st = save ()
          val ok =
            case readNCName () of
              SOME nm => Option.isSome (axisFromName nm) andalso tryExact "::"
            | NONE => false
        in
          restore st; ok
        end

      and parseNodeTest (isAttr : bool) : node_test =
        case parseKindTest () of
          SOME kt => KindTest kt
        | NONE => NameTest (parseNameTest isAttr)

      and parsePredicates acc : expr list =
        if tryExact "[" then
          let val p = parseExpr ()
              val () = expectExact "]"
          in parsePredicates (p :: acc) end
        else List.rev acc

      and isPrimaryStart () : bool =
        let
          val () = skipWs ()
        in
          case peek () of
            NONE => false
          | SOME #"$" => true
          | SOME #"(" => true
          | SOME #"\"" => true
          | SOME #"'" => true
          | SOME #"[" => true
          | SOME #"?" => true
          | SOME #"<" => true
          | SOME #"%" => true
          | SOME #"`" => startsWithRaw "``["
          | SOME #"." =>
              (case peekAt 1 of
                 SOME c => isAsciiDigit c orelse c <> #"."
               | NONE => true)
          | SOME c =>
              if isAsciiDigit c then true
              else
                let val st = save ()
                in
                  (* Check for: map{, array{, ordered{, unordered{, computed ctors,
                     function(, EQName(, EQName# *)
                  let
                    val res =
                      if isComputedCtorStart () then true
                      else if isKeywordFollowedBy ("map", "{") then true
                      else if isKeywordFollowedBy ("array", "{") then true
                      else if isKeywordFollowedBy ("ordered", "{") then true
                      else if isKeywordFollowedBy ("unordered", "{") then true
                      else if isKeywordFollowedBy ("function", "(") then true
                      else
                        (case readEQName () of
                           NONE => false
                         | SOME raw =>
                             let
                               val () = skipWs ()
                             in
                               if peek () = SOME #"#" then true
                               else if peek () = SOME #"(" then
                                 (case raw of
                                    RawLocal s => not (isReservedFuncName s)
                                  | _ => true)
                               else false
                             end)
                  in restore st; res end
                end
        end

      and isComputedCtorStart () : bool =
        let
          val st = save ()
          val ok =
            if tryKeyword "document" orelse tryKeyword "text" orelse tryKeyword "comment" then
              startsWith "{"
            else if tryKeyword "element" orelse tryKeyword "attribute" then
              startsWith "{" orelse
              (case readEQName () of SOME _ => startsWith "{" | NONE => false)
            else if tryKeyword "namespace" orelse tryKeyword "processing-instruction" then
              startsWith "{" orelse
              (case readNCName () of SOME _ => startsWith "{" | NONE => false)
            else false
        in
          restore st; ok
        end

      and parsePostfixExpr () : expr =
        let
          val base = parsePrimaryExpr ()
          fun loop ops =
            if tryExact "[" then
              let val p = parseExpr ()
                  val () = expectExact "]"
              in loop (PPred p :: ops) end
            else if startsWith "(" then
              let val args = parseArgumentList ()
              in loop (PCall args :: ops) end
            else if tryExact "?" then
              let val k = parseLookupKey ()
              in loop (PLookup k :: ops) end
            else
              case List.rev ops of
                [] => base
              | ps => EPostfix (base, ps)
        in
          loop []
        end

      and parseLookupKey () : lookup_key =
        (skipWs ();
         if tryExact "*" then LKWild
         else if tryExact "(" then
           let val e = parseExpr ()
               val () = expectExact ")"
           in LKExpr e end
         else
           case peek () of
             SOME c =>
               if isAsciiDigit c then
                 (case readNumericLiteral () of
                    LitInt iv => LKInt iv
                  | _ => syntaxErr "Expected integer key after '?'")
               else LKNCName (expectNCName "Expected NCName, integer, '(', or '*' after '?'")
           | NONE => syntaxErr "Unexpected end of input after '?'")

      and parseArgumentList () : call_arg list =
        let
          val () = expectExact "("
        in
          if tryExact ")" then []
          else
            let
              fun loop acc =
                let
                  val arg =
                    if tryExact "?" then ArgPlaceholder
                    else ArgExpr (parseExprSingle ())
                in
                  if tryExact "," then loop (arg :: acc)
                  else (expectExact ")"; List.rev (arg :: acc))
                end
            in loop [] end
        end

      and parsePrimaryExpr () : expr =
        withDepth (fn () =>
        let
          val () = skipWs ()
        in
          case peek () of
            SOME #"\"" => ELit (LitStr (readStringLiteral ()))
          | SOME #"'" => ELit (LitStr (readStringLiteral ()))
          | SOME #"$" => EVar (parseVarName ())
          | SOME #"(" =>
              (expectExact "(";
               if tryExact ")" then ESeq []
               else let val e = parseExpr () in expectExact ")"; e end)
          | SOME #"." =>
              (case peekAt 1 of
                 SOME c =>
                   if isAsciiDigit c then ELit (readNumericLiteral ())
                   else (ignore (advance ()); EContextItem)
               | NONE => (ignore (advance ()); EContextItem))
          | SOME #"[" => parseSquareArray ()
          | SOME #"?" => (ignore (advance ()); EUnaryLookup (parseLookupKey ()))
          | SOME #"<" => parseDirectCtor ()
          | SOME #"`" => parseStringCtor ()
          | SOME #"%" =>
              let val anns = readAnnotations ()
              in parseInlineFunction anns end
          | SOME c =>
              if isAsciiDigit c then ELit (readNumericLiteral ())
              else if isComputedCtorStart () then parseComputedCtor ()
              else if isKeywordFollowedBy ("map", "{") then parseMapCtor ()
              else if isKeywordFollowedBy ("array", "{") then parseCurlyArray ()
              else if isKeywordFollowedBy ("ordered", "{") then
                (expectKeyword "ordered"; expectExact "{";
                 let val e = parseExpr () in expectExact "}"; EOrdered e end)
              else if isKeywordFollowedBy ("unordered", "{") then
                (expectKeyword "unordered"; expectExact "{";
                 let val e = parseExpr () in expectExact "}"; EUnordered e end)
              else if isKeywordFollowedBy ("function", "(") then parseInlineFunction []
              else
                let
                  val raw = expectEQName "Expected primary expression"
                  val () = skipWs ()
                in
                  if tryExact "#" then
                    (case readNumericLiteral () of
                       LitInt iv =>
                         let val ar = IntInf.toInt iv handle Overflow => ~1
                         in ENamedFuncRef {name = resolveFuncQName raw, arity = ar} end
                     | _ => syntaxErr "Expected integer arity after '#'")
                  else if startsWith "(" then
                    let
                      val () =
                        case raw of
                          RawLocal s =>
                            if isReservedFuncName s then
                              syntaxErr ("Reserved name '" ^ s ^ "' cannot be called as unprefixed function")
                            else ()
                        | _ => ()
                      val args = parseArgumentList ()
                    in
                      ECall {name = resolveFuncQName raw, args = args}
                    end
                  else syntaxErr "Unexpected name in primary expression"
                end
          | NONE => syntaxErr "Unexpected end of query"
        end)

      and parseInlineFunction (anns : annotation list) : expr =
        let
          val () = expectKeyword "function"
          val () = expectExact "("
          val params =
            if tryExact ")" then []
            else
              let
                fun loop acc =
                  let
                    val v = parseVarName ()
                    val vt = parseOptTypeDecl ()
                  in
                    if tryExact "," then loop ((v, vt) :: acc)
                    else (expectExact ")"; List.rev ((v, vt) :: acc))
                  end
              in loop [] end
          (* Check duplicate parameter names XQST0039 *)
          val () =
            let
              fun chk [] = ()
                | chk ((p, _) :: rest) =
                    if List.exists (fn (q, _) => XmlName.equalExpanded (p, q)) rest then
                      fail ("XQST0039", "Duplicate parameter name '$" ^ XmlName.qualifiedName p ^ "'", curSpan ())
                    else chk rest
            in chk params end
          val retType = parseOptTypeDecl ()
          val () = expectExact "{"
          val body = parseOptExpr ()
          val () = expectExact "}"
        in
          EInlineFunc {annotations = anns, params = params, retType = retType, body = body}
        end

      and parseMapCtor () : expr =
        let
          val () = expectKeyword "map"
          val () = expectExact "{"
        in
          if tryExact "}" then EMapCtor []
          else
            let
              fun loop acc =
                let
                  val k = parseExprSingle ()
                  val () = expectExact ":"
                  val v = parseExprSingle ()
                in
                  if tryExact "," then loop ((k, v) :: acc)
                  else (expectExact "}"; EMapCtor (List.rev ((k, v) :: acc)))
                end
            in loop [] end
        end

      and parseSquareArray () : expr =
        let
          val () = expectExact "["
        in
          if tryExact "]" then EArraySquare []
          else
            let
              fun loop acc =
                let val e = parseExprSingle ()
                in
                  if tryExact "," then loop (e :: acc)
                  else (expectExact "]"; EArraySquare (List.rev (e :: acc)))
                end
            in loop [] end
        end

      and parseCurlyArray () : expr =
        let
          val () = expectKeyword "array"
          val () = expectExact "{"
          val e = parseOptExpr ()
          val () = expectExact "}"
        in
          EArrayCurly e
        end

      (* ---- String Constructor ``[ ... `{expr}` ... ]`` ---- *)

      and parseStringCtor () : expr =
        withDepth (fn () =>
        let
          val () =
            if startsWithRaw "``[" then advanceN 3
            else syntaxErr "Expected string constructor '``['"
          fun loop (textBuf : string list, parts : str_ctor_part list) =
            let
              fun flush () =
                if null textBuf then parts
                else StrCtorChars (String.concat (List.rev textBuf)) :: parts
            in
              if eof () then syntaxErr "Unterminated string constructor '``[ ... ]``'"
              else if startsWithRaw "]``" then
                (advanceN 3; EStringCtor (List.rev (flush ())))
              else if startsWithRaw "`{" then
                let
                  val parts1 = flush ()
                  val () = advanceN 2
                  val () = skipWs ()
                  val eOpt =
                    if startsWithRaw "}`" then NONE
                    else SOME (parseExpr ())
                  val () = skipWs ()
                  val () =
                    if startsWithRaw "}`" then advanceN 2
                    else syntaxErr "Expected '}`' closing string constructor interpolation"
                in
                  loop ([], StrCtorInterp eOpt :: parts1)
                end
              else
                let val c = advance ()
                in
                  if c = #"\r" then
                    (if peek () = SOME #"\n" then ignore (advance ()) else ();
                     loop ("\n" :: textBuf, parts))
                  else loop (str c :: textBuf, parts)
                end
            end
        in
          loop ([], [])
        end)

      (* ---- Computed Constructors ---- *)

      and parseComputedCtor () : expr =
        if tryKeyword "document" then
          (expectExact "{"; let val e = parseOptExpr () in expectExact "}"; ECompCtor (CompDoc e) end)
        else if tryKeyword "text" then
          (expectExact "{"; let val e = parseOptExpr () in expectExact "}"; ECompCtor (CompText e) end)
        else if tryKeyword "comment" then
          (expectExact "{"; let val e = parseOptExpr () in expectExact "}"; ECompCtor (CompComment e) end)
        else if tryKeyword "element" then
          let
            val nm =
              if tryExact "{" then
                let val e = parseExpr () in expectExact "}"; CompNameExpr e end
              else CompNameStatic (resolveElemQName (expectEQName "Expected element name"))
            val () = expectExact "{"
            val contentOpt =
              (skipWs ();
               if peek () = SOME #"}" then NONE else SOME (parseExpr ()))
            val () = expectExact "}"
          in
            ECompCtor (CompElem {name = nm, content = contentOpt})
          end
        else if tryKeyword "attribute" then
          let
            val nm =
              if tryExact "{" then
                let val e = parseExpr () in expectExact "}"; CompNameExpr e end
              else CompNameStatic (resolveAttrQName (expectEQName "Expected attribute name"))
            val () = expectExact "{"
            val contentOpt =
              (skipWs ();
               if peek () = SOME #"}" then NONE else SOME (parseExpr ()))
            val () = expectExact "}"
          in
            ECompCtor (CompAttr {name = nm, content = contentOpt})
          end
        else if tryKeyword "namespace" then
          let
            val pref =
              if tryExact "{" then
                let val e = parseExpr () in expectExact "}"; CompNameExpr e end
              else CompNameStatic {uri = NONE, localName = expectNCName "Expected namespace prefix", prefix = NONE}
            val () = expectExact "{"
            val uriE = parseOptExpr ()
            val () = expectExact "}"
          in
            ECompCtor (CompNs {prefix = pref, uri = uriE})
          end
        else
          let
            val () = expectKeyword "processing-instruction"
            val tgt =
              if tryExact "{" then
                let val e = parseExpr () in expectExact "}"; CompNameExpr e end
              else CompNameStatic {uri = NONE, localName = expectNCName "Expected PI target", prefix = NONE}
            val () = expectExact "{"
            val contentOpt =
              (skipWs ();
               if peek () = SOME #"}" then NONE else SOME (parseExpr ()))
            val () = expectExact "}"
          in
            ECompCtor (CompPI {target = tgt, content = contentOpt})
          end

      (* ---- Direct XML Constructors (lexer mode switching!) ---- *)

      and parseDirectCommentRaw () : string =
        (* assumes "<!--" already consumed *)
        let
          fun loop acc =
            if eof () then syntaxErr "Unterminated direct comment constructor"
            else if startsWithRaw "-->" then
              (advanceN 3; String.concat (List.rev acc))
            else if startsWithRaw "--" then
              syntaxErr "Direct comment constructor cannot contain '--'"
            else
              let val c = advance ()
                  val () = checkXmlChar c
              in
                if c = #"\r" then
                  (if peek () = SOME #"\n" then ignore (advance ()) else ();
                   loop ("\n" :: acc))
                else loop (str c :: acc)
              end
          val s = loop []
          val () =
            if size s > 0 andalso String.sub (s, size s - 1) = #"-" then
              syntaxErr "Direct comment constructor cannot end with '-'"
            else ()
        in s end

      and parseDirectPIRaw () : {target : string, data : string} =
        (* assumes "<?" already consumed *)
        let
          val target =
            case readNCNameRaw () of
              SOME t => t
            | NONE => syntaxErr "Expected target NCName in direct PI constructor"
          val () =
            if Ascii.eqIgnoreCase (target, "xml") then
              syntaxErr "Processing instruction target cannot be 'xml'"
            else ()
          fun skipXmlWsRaw () =
            case peek () of
              SOME c => if isXmlWs c then (ignore (advance ()); skipXmlWsRaw ()) else ()
            | NONE => ()
          val hadWs =
            case peek () of
              SOME c => isXmlWs c
            | NONE => false
          val () = skipXmlWsRaw ()
          val data =
            if startsWithRaw "?>" then (advanceN 2; "")
            else if not hadWs then syntaxErr "Whitespace required after PI target"
            else
              let
                fun loop acc =
                  if eof () then syntaxErr "Unterminated direct PI constructor"
                  else if startsWithRaw "?>" then (advanceN 2; String.concat (List.rev acc))
                  else
                    let val c = advance ()
                        val () = checkXmlChar c
                    in
                      if c = #"\r" then
                        (if peek () = SOME #"\n" then ignore (advance ()) else ();
                         loop ("\n" :: acc))
                      else loop (str c :: acc)
                    end
              in loop [] end
        in
          {target = target, data = data}
        end

      and parseDirectCtor () : expr =
        (skipWs ();
         if startsWithRaw "<!--" then (advanceN 4; EDirComment (parseDirectCommentRaw ()))
         else if startsWithRaw "<?" then (advanceN 2; EDirPI (parseDirectPIRaw ()))
         else EDirElem (parseDirectElemRaw ()))

      and parseXmlQNameRaw () : raw_qname =
        case readNCNameRaw () of
          NONE => syntaxErr "Expected XML QName in direct constructor"
        | SOME first =>
            if peek () = SOME #":" then
              (ignore (advance ());
               case readNCNameRaw () of
                 SOME loc => RawPrefixed (first, loc)
               | NONE => syntaxErr "Expected local name after ':' in XML QName")
            else RawLocal first

      and skipRawXmlWs () =
        case peek () of
          SOME c => if isXmlWs c then (ignore (advance ()); skipRawXmlWs ()) else ()
        | NONE => ()

      (* Pre-scan a start tag's attribute list to find xmlns / xmlns:prefix
         declarations so the static namespace scope is active for the element's
         own QName, attribute QNames, and attribute enclosed expressions. *)
      and prescanStartTagNs () : (string option * string) list =
        let
          val st = save ()
          fun skipBalancedBraces () =
            let
              fun skipStrCtor () =
                if eof () then ()
                else if startsWithRaw "]``" then advanceN 3
                else if startsWithRaw "`{" then (advanceN 2; loop 1; skipStrCtor ())
                else (ignore (advance ()); skipStrCtor ())
              and loop depth =
                if eof () then ()
                else if startsWithRaw "(:" then (skipComment (); loop depth)
                else if startsWithRaw "``[" then
                  if depth > maxParseDepth then syntaxErr "Excessive nesting in direct attribute expression"
                  else (advanceN 3; skipStrCtor (); loop depth)
                else
                  let val c = advance ()
                  in
                    if c = #"{" then
                      if depth >= maxParseDepth then syntaxErr "Excessive brace nesting in direct attribute expression"
                      else loop (depth + 1)
                    else if c = #"}" then if depth <= 1 then () else loop (depth - 1)
                    else if c = #"\"" orelse c = #"'" then
                      let
                        fun skipStr () =
                          if eof () then ()
                          else
                            let val ch = advance ()
                            in
                              if ch = c then
                                if peek () = SOME c then (ignore (advance ()); skipStr ())
                                else ()
                              else skipStr ()
                            end
                      in skipStr (); loop depth end
                    else loop depth
                  end
            in loop 1 end

          fun readRawAttrValLiteral (q : char) : string * bool =
            let
              fun loop (acc, hasExpr) =
                if eof () then (String.concat (List.rev acc), hasExpr)
                else
                  let val c = advance ()
                  in
                    if c = q then
                      if peek () = SOME q then (ignore (advance ()); loop (str q :: acc, hasExpr))
                      else (String.concat (List.rev acc), hasExpr)
                    else if c = #"{" then
                      if peek () = SOME #"{" then (ignore (advance ()); loop ("{" :: acc, hasExpr))
                      else (skipBalancedBraces (); loop (acc, true))
                    else if c = #"}" then
                      if peek () = SOME #"}" then (ignore (advance ()); loop ("}" :: acc, hasExpr))
                      else loop (acc, hasExpr)
                    else if c = #"&" then loop (decodeEntityRefRaw () :: acc, hasExpr)
                    else if c = #"\r" orelse c = #"\n" orelse c = #"\t" then loop (" " :: acc, hasExpr)
                    else loop (str c :: acc, hasExpr)
                  end
            in loop ([], false) end

          fun scanAttrs acc =
            let
              val () = skipRawXmlWs ()
            in
              if eof () orelse startsWithRaw ">" orelse startsWithRaw "/>" then List.rev acc
              else
                let
                  val rawNm = parseXmlQNameRaw ()
                  val () = skipRawXmlWs ()
                  val () = if peek () = SOME #"=" then ignore (advance ()) else syntaxErr "Expected '=' after attribute name"
                  val () = skipRawXmlWs ()
                  val q =
                    case peek () of
                      SOME #"\"" => (ignore (advance ()); #"\"")
                    | SOME #"'" => (ignore (advance ()); #"'")
                    | _ => syntaxErr "Expected quoted attribute value"
                  val (valStr, hasExpr) = readRawAttrValLiteral q
                in
                  case rawNm of
                    RawLocal "xmlns" =>
                      (if hasExpr then fail ("XQST0022", "Namespace declaration value must be a constant", curSpan ()) else ();
                       checkNsDeclValid (NONE, valStr);
                       scanAttrs ((NONE, valStr) :: acc))
                  | RawPrefixed ("xmlns", p) =>
                      (if hasExpr then fail ("XQST0022", "Namespace declaration value must be a constant", curSpan ()) else ();
                       checkNsDeclValid (SOME p, valStr);
                       scanAttrs ((SOME p, valStr) :: acc))
                  | _ => scanAttrs acc
                end
            end
          val decls = scanAttrs []
          val () = restore st
        in
          decls
        end

      and parseDirAttrParts (q : char) : dir_attr_part list =
        let
          fun loop (textAcc : string list, parts : dir_attr_part list) =
            let
              fun flush () =
                if null textAcc then parts
                else DirAttrText (String.concat (List.rev textAcc)) :: parts
            in
              if eof () then syntaxErr "Unterminated direct attribute value"
              else
                let val c = advance ()
                in
                  if c = q then
                    if peek () = SOME q then (ignore (advance ()); loop (str q :: textAcc, parts))
                    else List.rev (flush ())
                  else if c = #"<" then
                    syntaxErr "Unescaped '<' is not permitted in direct attribute value"
                  else if c = #"{" then
                    if peek () = SOME #"{" then (ignore (advance ()); loop ("{" :: textAcc, parts))
                    else
                      let
                        val parts1 = flush ()
                        val e = parseOptExpr ()
                        val () = expectExact "}"
                      in loop ([], DirAttrExpr e :: parts1) end
                  else if c = #"}" then
                    if peek () = SOME #"}" then (ignore (advance ()); loop ("}" :: textAcc, parts))
                    else syntaxErr "Unescaped '}' in direct attribute value"
                  else if c = #"&" then
                    loop (decodeEntityRefRaw () :: textAcc, parts)
                  else if c = #"\r" then
                    (if peek () = SOME #"\n" then ignore (advance ()) else ();
                     loop (" " :: textAcc, parts))
                  else if c = #"\n" orelse c = #"\t" then
                    loop (" " :: textAcc, parts)
                  else
                    (checkXmlChar c;
                     loop (str c :: textAcc, parts))
                end
            end
        in
          loop ([], [])
        end

      and parseDirectElemRaw () : dir_elem =
        withDepth (fn () =>
        let
          val () = if peek () = SOME #"<" then ignore (advance ()) else syntaxErr "Expected '<'"
          val rawTag = parseXmlQNameRaw ()
          val nsDecls = prescanStartTagNs ()
          (* Check duplicate namespace declarations XQST0071 *)
          val () =
            let
              fun chk [] = ()
                | chk ((p, _) :: rest) =
                    if List.exists (fn (q, _) => p = q) rest then
                      fail ("XQST0071", "Duplicate namespace declaration on direct element", curSpan ())
                    else chk rest
            in chk nsDecls end
          (* Push static namespace scope *)
          val savedNs = !nsEnv
          val () =
            List.app (fn (pOpt, uri) =>
              case pOpt of
                NONE => nsEnv := setDefaultElemNs (!nsEnv, if uri = "" then NONE else SOME uri)
              | SOME p => nsEnv := bindNs (!nsEnv, p, uri)) nsDecls
          val res =
            let
              val elemName = resolveElemQName rawTag
              (* Parse attributes *)
              fun readAttrs acc =
                let
                  val hadWs = case peek () of SOME c => isXmlWs c | NONE => false
                  val () = skipRawXmlWs ()
                in
                  if startsWithRaw "/>" then (advanceN 2; (List.rev acc, true))
                  else if startsWithRaw ">" then (ignore (advance ()); (List.rev acc, false))
                  else
                    let
                      val () = if not hadWs then syntaxErr "Whitespace required before attribute" else ()
                      val rawAttr = parseXmlQNameRaw ()
                      val () = skipRawXmlWs ()
                      val () = if peek () = SOME #"=" then ignore (advance ()) else syntaxErr "Expected '=' in attribute"
                      val () = skipRawXmlWs ()
                      val q =
                        case peek () of
                          SOME #"\"" => (ignore (advance ()); #"\"")
                        | SOME #"'" => (ignore (advance ()); #"'")
                        | _ => syntaxErr "Expected quote starting attribute value"
                      val parts = parseDirAttrParts q
                    in
                      case rawAttr of
                        RawLocal "xmlns" => readAttrs acc
                      | RawPrefixed ("xmlns", _) => readAttrs acc
                      | _ =>
                          let val an = resolveAttrQName rawAttr
                          in readAttrs ({name = an, parts = parts} :: acc) end
                    end
                end
              val (attrs, isEmptyTag) = readAttrs []
              (* Check duplicate attribute expanded names XQST0040 *)
              val () =
                let
                  fun chk [] = ()
                    | chk (a :: rest) =
                        if List.exists (fn b => XmlName.equalExpanded (#name a, #name b)) rest then
                          fail ("XQST0040", "Duplicate attribute '" ^ XmlName.qualifiedName (#name a) ^ "'", curSpan ())
                        else chk rest
                in chk attrs end

              (* Parse content until </rawTag> *)
              val content =
                if isEmptyTag then []
                else
                  let
                    datatype raw_piece =
                        RPText of string * bool (* bool = hasCharRef *)
                      | RPCData of string
                      | RPOther of dir_content

                    fun isOnlyWs s = CharVector.all isXmlWs s

                    fun readContent (txtAcc : string list, hasRef : bool, acc : raw_piece list) =
                      let
                        fun flush () =
                          if null txtAcc then acc
                          else RPText (String.concat (List.rev txtAcc), hasRef) :: acc
                      in
                        if eof () then syntaxErr ("Unterminated element '<" ^ XmlName.qualifiedName elemName ^ ">'")
                        else if startsWithRaw "</" then
                          let
                            val () = advanceN 2
                            val closeRaw = parseXmlQNameRaw ()
                            val () = skipRawXmlWs ()
                            val () = if peek () = SOME #">" then ignore (advance ()) else syntaxErr "Expected '>' in end tag"
                            val closeMatches =
                              case (rawTag, closeRaw) of
                                (RawLocal a, RawLocal b) => a = b
                              | (RawPrefixed (p1, a), RawPrefixed (p2, b)) => p1 = p2 andalso a = b
                              | _ => false
                            val () =
                              if not closeMatches then
                                fail ("XQST0118", "Mismatched end tag for '<" ^ XmlName.qualifiedName elemName ^ ">'", curSpan ())
                              else ()
                          in
                            List.rev (flush ())
                          end
                        else if startsWithRaw "<!--" then
                          let
                            val acc1 = flush ()
                            val () = advanceN 4
                            val c = parseDirectCommentRaw ()
                          in readContent ([], false, RPOther (DirComment c) :: acc1) end
                        else if startsWithRaw "<?" then
                          let
                            val acc1 = flush ()
                            val () = advanceN 2
                            val pi = parseDirectPIRaw ()
                          in readContent ([], false, RPOther (DirPI pi) :: acc1) end
                        else if startsWithRaw "<![CDATA[" then
                          let
                            val acc1 = flush ()
                            val () = advanceN 9
                            fun scanCdata buf =
                              if eof () then syntaxErr "Unterminated CDATA section"
                              else if startsWithRaw "]]>" then
                                (advanceN 3; String.concat (List.rev buf))
                              else
                                let val ch = advance ()
                                    val () = checkXmlChar ch
                                in
                                  if ch = #"\r" then
                                    (if peek () = SOME #"\n" then ignore (advance ()) else ();
                                     scanCdata ("\n" :: buf))
                                  else scanCdata (str ch :: buf)
                                end
                            val cd = scanCdata []
                          in readContent ([], false, RPCData cd :: acc1) end
                        else if startsWithRaw "<" then
                          let
                            val acc1 = flush ()
                            val child = parseDirectElemRaw ()
                          in readContent ([], false, RPOther (DirElem child) :: acc1) end
                        else if startsWithRaw "{{" then
                          (advanceN 2; readContent ("{" :: txtAcc, true, acc))
                        else if startsWithRaw "}}" then
                          (advanceN 2; readContent ("}" :: txtAcc, true, acc))
                        else if startsWithRaw "{" then
                          let
                            val acc1 = flush ()
                            val () = ignore (advance ())
                            val e = parseOptExpr ()
                            val () = expectExact "}"
                          in readContent ([], false, RPOther (DirEnclosed e) :: acc1) end
                        else if startsWithRaw "}" then
                          syntaxErr "Unescaped '}' in direct element content"
                        else if startsWithRaw "&" then
                          (ignore (advance ());
                           readContent (decodeEntityRefRaw () :: txtAcc, true, acc))
                        else
                          let val ch = advance ()
                              val () = checkXmlChar ch
                          in
                            if ch = #"\r" then
                              (if peek () = SOME #"\n" then ignore (advance ()) else ();
                               readContent ("\n" :: txtAcc, hasRef, acc))
                            else readContent (str ch :: txtAcc, hasRef, acc)
                          end
                      end

                    val rawPieces = readContent ([], false, [])
                    (* Apply XQuery 3.1 section 3.9.1.4 boundary-space strip policy;
                       whitespace adjacent to CDATA is NOT boundary whitespace. *)
                    fun toDirContent (RPText (s, _)) = DirText s
                      | toDirContent (RPCData cd) = DirCData cd
                      | toDirContent (RPOther c) = c
                    fun filterPieces ps =
                      case !boundarySpace of
                        BoundaryPreserve => List.map toDirContent ps
                      | BoundaryStrip =>
                          let
                            fun isCdata (RPCData _) = true | isCdata _ = false
                            fun walk (_, [], acc) = List.rev acc
                              | walk (prevCdata, p :: rest, acc) =
                                  let
                                    val nextCdata = case rest of q :: _ => isCdata q | [] => false
                                    val drop =
                                      case p of
                                        RPText (s, false) => (not prevCdata) andalso (not nextCdata) andalso isOnlyWs s
                                      | _ => false
                                  in
                                    walk (isCdata p, rest, if drop then acc else toDirContent p :: acc)
                                  end
                          in
                            walk (false, ps, [])
                          end
                  in
                    filterPieces rawPieces
                  end
            in
              {name = elemName, nsDecls = nsDecls, attrs = attrs, content = content}
            end
            handle ex => (nsEnv := savedNs; raise ex)
          val () = nsEnv := savedNs
        in
          res
        end)

      (* ---- Prolog & Module Parsing ---- *)

      fun parseVersionDecl () : version_decl option =
        let val st = save ()
        in
          if tryKeyword "xquery" then
            let
              val verOpt =
                if tryKeyword "version" then
                  let val v = readStringLiteral ()
                  in
                    if v = "3.1" orelse v = "3.0" orelse v = "1.0" then SOME v
                    else fail ("XQST0031", "Unsupported XQuery version '" ^ v ^ "'", curSpan ())
                  end
                else NONE
              val encOpt =
                if tryKeyword "encoding" then SOME (readStringLiteral ()) else NONE
              val () = expectExact ";"
            in
              SOME {version = verOpt, encoding = encOpt}
            end
          else (restore st; NONE)
        end

      fun parseDecimalFormatProps acc =
        let
          val st = save ()
        in
          case readNCName () of
            NONE => (restore st; List.rev acc)
          | SOME prop =>
              if prop = "decimal-separator" orelse prop = "grouping-separator" orelse
                 prop = "infinity" orelse prop = "minus-sign" orelse prop = "NaN" orelse
                 prop = "percent" orelse prop = "per-mille" orelse prop = "zero-digit" orelse
                 prop = "digit" orelse prop = "pattern-separator" orelse prop = "exponent-separator"
              then
                let
                  val () = expectExact "="
                  val v = readStringLiteral ()
                in parseDecimalFormatProps ((prop, v) :: acc) end
              else (restore st; List.rev acc)
        end

      fun parseLocations () : string list =
        if tryKeyword "at" then
          let
            fun loop acc =
              let val u = readURILiteral ()
              in if tryExact "," then loop (u :: acc) else List.rev (u :: acc) end
          in loop [] end
        else []

      fun parsePrologDecls (acc : prolog_decl list) : prolog_decl list =
        let
          val st = save ()
        in
          if tryKeyword "declare" then
            let
              val decl =
                if tryKeyword "default" then
                  if tryKeyword "element" then
                    (expectKeyword "namespace";
                     let val u = readURILiteral ()
                     in
                       checkNsDeclValid (NONE, u);
                       nsEnv := setDefaultElemNs (!nsEnv, if u = "" then NONE else SOME u);
                       DeclDefaultElementNs u
                     end)
                  else if tryKeyword "function" then
                    (expectKeyword "namespace";
                     let val u = readURILiteral ()
                     in
                       checkNsDeclValid (NONE, u);
                       nsEnv := setDefaultFuncNs (!nsEnv, u);
                       DeclDefaultFunctionNs u
                     end)
                  else if tryKeyword "collation" then
                    DeclDefaultCollation (readURILiteral ())
                  else if tryKeyword "order" then
                    (expectKeyword "empty";
                     if tryKeyword "greatest" then DeclEmptyOrder EmptyGreatest
                     else (expectKeyword "least"; DeclEmptyOrder EmptyLeast))
                  else if tryKeyword "decimal-format" then
                    DeclDecimalFormat {name = NONE, props = parseDecimalFormatProps []}
                  else syntaxErr "Unexpected declaration after 'declare default'"
                else if tryKeyword "namespace" then
                  let
                    val p = expectNCName "Expected prefix after 'declare namespace'"
                    val () = expectExact "="
                    val u = readURILiteral ()
                    val () =
                      if p = "xml" orelse p = "xmlns" then
                        fail ("XQST0070", "Cannot redeclare reserved prefix '" ^ p ^ "'", curSpan ())
                      else checkNsDeclValid (SOME p, u)
                    val () = nsEnv := bindNs (!nsEnv, p, u)
                  in
                    DeclNamespace (p, u)
                  end
                else if tryKeyword "boundary-space" then
                  let
                    val m =
                      if tryKeyword "preserve" then BoundaryPreserve
                      else (expectKeyword "strip"; BoundaryStrip)
                  in
                    boundarySpace := m;
                    DeclBoundarySpace m
                  end
                else if tryKeyword "base-uri" then
                  DeclBaseUri (readURILiteral ())
                else if tryKeyword "construction" then
                  if tryKeyword "preserve" then DeclConstruction ConstPreserve
                  else (expectKeyword "strip"; DeclConstruction ConstStrip)
                else if tryKeyword "ordering" then
                  if tryKeyword "ordered" then DeclOrdering ModeOrdered
                  else (expectKeyword "unordered"; DeclOrdering ModeUnordered)
                else if tryKeyword "copy-namespaces" then
                  let
                    val pres =
                      if tryKeyword "preserve" then true
                      else (expectKeyword "no-preserve"; false)
                    val () = expectExact ","
                    val inh =
                      if tryKeyword "inherit" then true
                      else (expectKeyword "no-inherit"; false)
                  in
                    DeclCopyNamespaces {preserve = pres, inherit = inh}
                  end
                else if tryKeyword "decimal-format" then
                  let
                    val nm = resolveElemQName (expectEQName "Expected decimal-format QName")
                    val ps = parseDecimalFormatProps []
                  in DeclDecimalFormat {name = SOME nm, props = ps} end
                else if tryKeyword "context" then
                  let
                    val () = expectKeyword "item"
                    val itOpt = if tryKeyword "as" then SOME (parseItemType ()) else NONE
                  in
                    if tryKeyword "external" then
                      let val defOpt = if tryExact ":=" then SOME (parseExprSingle ()) else NONE
                      in DeclContextItem {itemType = itOpt, value = defOpt, external = true} end
                    else
                      (expectExact ":=";
                       DeclContextItem {itemType = itOpt, value = SOME (parseExprSingle ()), external = false})
                  end
                else if tryKeyword "option" then
                  let
                    val nm = resolveRawQName (SOME fnNs) (expectEQName "Expected option QName")
                    val v = readStringLiteral ()
                  in DeclOption {name = nm, value = v} end
                else
                  let
                    val anns = readAnnotations ()
                    (* Also support XQuery Update 1.0/3.0 legacy "declare updating function" *)
                    val anns =
                      if #enableUpdate opts andalso tryKeyword "updating" then
                        {name = {uri = SOME fnNs, localName = "updating", prefix = NONE}, args = []} :: anns
                      else anns
                  in
                    if tryKeyword "variable" then
                      let
                        val v = parseVarName ()
                        val vt = parseOptTypeDecl ()
                      in
                        if tryKeyword "external" then
                          let val defOpt = if tryExact ":=" then SOME (parseExprSingle ()) else NONE
                          in DeclVar {annotations = anns, name = v, varType = vt, value = defOpt, external = true} end
                        else
                          (expectExact ":=";
                           DeclVar {annotations = anns, name = v, varType = vt, value = SOME (parseExprSingle ()), external = false})
                      end
                    else if tryKeyword "function" then
                      let
                        val fnName = resolveFuncQName (expectEQName "Expected function QName")
                        val () = expectExact "("
                        val params =
                          if tryExact ")" then []
                          else
                            let
                              fun loop pAcc =
                                let
                                  val pv = parseVarName ()
                                  val pt = parseOptTypeDecl ()
                                in
                                  if tryExact "," then loop ((pv, pt) :: pAcc)
                                  else (expectExact ")"; List.rev ((pv, pt) :: pAcc))
                                end
                            in loop [] end
                        val () =
                          let
                            fun chk [] = ()
                              | chk ((p, _) :: rest) =
                                  if List.exists (fn (q, _) => XmlName.equalExpanded (p, q)) rest then
                                    fail ("XQST0039", "Duplicate parameter '$" ^ XmlName.qualifiedName p ^ "'", curSpan ())
                                  else chk rest
                          in chk params end
                        val retType = parseOptTypeDecl ()
                      in
                        if tryKeyword "external" then
                          DeclFunc {annotations = anns, name = fnName, params = params, retType = retType, body = NONE, external = true}
                        else
                          (expectExact "{";
                           let val body = parseOptExpr ()
                           in expectExact "}";
                              DeclFunc {annotations = anns, name = fnName, params = params, retType = retType, body = SOME body, external = false}
                           end)
                      end
                    else syntaxErr "Expected variable, function, namespace, or prolog declaration after 'declare'"
                  end
              val () = expectExact ";"
            in
              parsePrologDecls (decl :: acc)
            end
          else if tryKeyword "import" then
            let
              val decl =
                if tryKeyword "module" then
                  let
                    val prefOpt =
                      if tryKeyword "namespace" then
                        let val p = expectNCName "Expected prefix after 'import module namespace'"
                            val () = expectExact "="
                        in SOME p end
                      else NONE
                    val targetNs = readURILiteral ()
                    val () =
                      if targetNs = "" then
                        fail ("XQST0088", "Imported module target namespace cannot be empty", curSpan ())
                      else ()
                    val () =
                      case prefOpt of
                        SOME p =>
                          if p = "xml" orelse p = "xmlns" then
                            fail ("XQST0070", "Cannot bind reserved prefix '" ^ p ^ "' in module import", curSpan ())
                          else checkNsDeclValid (SOME p, targetNs)
                      | NONE => checkNsDeclValid (NONE, targetNs)
                    val locs = parseLocations ()
                    val () =
                      case prefOpt of
                        SOME p => nsEnv := bindNs (!nsEnv, p, targetNs)
                      | NONE => ()
                  in
                    DeclImportModule {prefix = prefOpt, targetNs = targetNs, locations = locs}
                  end
                else if tryKeyword "schema" then
                  let
                    val (prefOpt, defElem) =
                      if tryKeyword "namespace" then
                        let val p = expectNCName "Expected prefix after 'import schema namespace'"
                            val () = expectExact "="
                        in (SOME p, false) end
                      else if tryKeyword "default" then
                        (expectKeyword "element"; expectKeyword "namespace"; (NONE, true))
                      else (NONE, false)
                    val targetNs = readURILiteral ()
                    val locs = parseLocations ()
                    val () =
                      case (prefOpt, defElem) of
                        (SOME p, _) => nsEnv := bindNs (!nsEnv, p, targetNs)
                      | (NONE, true) => nsEnv := setDefaultElemNs (!nsEnv, if targetNs = "" then NONE else SOME targetNs)
                      | _ => ()
                  in
                    DeclImportSchema {prefix = prefOpt, defaultElem = defElem, targetNs = targetNs, locations = locs}
                  end
                else syntaxErr "Expected 'module' or 'schema' after 'import'"
              val () = expectExact ";"
            in
              parsePrologDecls (decl :: acc)
            end
          else (restore st; List.rev acc)
        end

      val versionDecl = parseVersionDecl ()
      val stMod = save ()
      val kind =
        if tryKeyword "module" andalso tryKeyword "namespace" then
          let
            val p = expectNCName "Expected prefix in module declaration"
            val () = expectExact "="
            val u = readURILiteral ()
            val () =
              if u = "" then fail ("XQST0088", "Module target namespace cannot be empty", curSpan ())
              else if p = "xml" orelse p = "xmlns" then
                fail ("XQST0070", "Cannot bind reserved prefix '" ^ p ^ "' in module declaration", curSpan ())
              else checkNsDeclValid (SOME p, u)
            val () = expectExact ";"
            val () = nsEnv := bindNs (!nsEnv, p, u)
            val prolog = parsePrologDecls []
            val () = skipWs ()
            val () =
              if not (eof ()) then
                syntaxErr "Unexpected trailing tokens in library module"
              else ()
          in
            LibraryModule {prefix = p, targetNs = u, prolog = prolog}
          end
        else
          let
            val () = restore stMod
            val prolog = parsePrologDecls []
            val body = parseExpr ()
            val () = skipWs ()
            val () =
              if not (eof ()) then
                syntaxErr ("Unexpected trailing input near '" ^
                  String.substring (src, !pos, Int.min (20, len - !pos)) ^ "'")
              else ()
          in
            MainModule {prolog = prolog, body = body}
          end
    in
      {version = versionDecl, kind = kind}
    end
end
