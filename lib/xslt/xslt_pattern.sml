(* XSLT 3.0 section 5.5 & 6.4 Pattern parser, default priority calculator,
   and schema-aware item/node matcher (docs/plans/lib/xml-part2.md, M10/M11). *)

structure XsltPattern =
struct
  open XsltAst

  (* ---- Pattern Lexer ---- *)

  datatype tok =
      TWord of string
    | TQName of string * string
    | TPrefixWild of string
    | TLocalWild of string
    | TEQName of string * string
    | TEQWild of string
    | TStr of string
    | TPred of string
    | TLParen | TRParen
    | TComma | TColonColon
    | TSlash | TSlashSlash
    | TDot | TAt | TDollar | TStar | TBar | TTilde | TQuestion
    | TEof

  type tok_entry = {tok : tok, pos : int}

  fun isXmlSpace c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun isNCNameStart cp = cp <> 0x3A andalso XmlName.isNameStartChar cp
  fun isNCNameChar cp = cp <> 0x3A andalso XmlName.isNameChar cp

  fun tokenize (src : string, spanOpt : XmlPos.span option) : tok_entry vector =
    let
      val n = size src

      fun skipWsAndComments i =
        if i >= n then i
        else
          let val c = String.sub (src, i)
          in
            if isXmlSpace c then skipWsAndComments (i + 1)
            else if c = #"(" andalso i + 1 < n andalso String.sub (src, i + 1) = #":" then
              let
                fun skipC (j, d) =
                  if j >= n then fail ("XTSE0340", "Unterminated comment in pattern", spanOpt)
                  else if String.sub (src, j) = #"(" andalso j + 1 < n andalso String.sub (src, j + 1) = #":" then
                    skipC (j + 2, d + 1)
                  else if String.sub (src, j) = #":" andalso j + 1 < n andalso String.sub (src, j + 1) = #")" then
                    if d = 1 then j + 2 else skipC (j + 2, d - 1)
                  else skipC (j + 1, d)
              in
                skipWsAndComments (skipC (i + 2, 1))
              end
            else i
          end

      fun scanNCName i =
        if i >= n then NONE
        else
          case Utf8.decode (src, i) of
            SOME (cp, len) =>
              if isNCNameStart cp then
                let
                  fun loop j =
                    if j >= n then j
                    else
                      case Utf8.decode (src, j) of
                        SOME (cp2, len2) =>
                          if isNCNameChar cp2 then loop (j + len2) else j
                      | NONE => j
                  val stop = loop (i + len)
                in
                  SOME (String.substring (src, i, stop - i), stop)
                end
              else NONE
          | NONE => fail ("XTSE0340", "Invalid UTF-8 in pattern", spanOpt)

      fun scanString (i, q) =
        let
          fun loop (j, acc) =
            if j >= n then fail ("XTSE0340", "Unterminated string literal in pattern", spanOpt)
            else
              let val c = String.sub (src, j)
              in
                if c = q then
                  if j + 1 < n andalso String.sub (src, j + 1) = q then
                    loop (j + 2, q :: acc)
                  else (String.implode (List.rev acc), j + 1)
                else loop (j + 1, c :: acc)
              end
        in
          loop (i + 1, [])
        end

      fun scanBracketed (startI : int) : string * int =
        let
          fun loop (j, brDepth) =
            if j >= n then fail ("XTSE0340", "Unterminated '[' predicate in pattern", spanOpt)
            else
              let val c = String.sub (src, j)
              in
                if c = #"'" orelse c = #"\"" then
                  let val (_, j') = scanString (j, c)
                  in loop (j', brDepth) end
                else if c = #"(" andalso j + 1 < n andalso String.sub (src, j + 1) = #":" then
                  let
                    fun skipC (k, d) =
                      if k >= n then fail ("XTSE0340", "Unterminated comment in pattern predicate", spanOpt)
                      else if String.sub (src, k) = #"(" andalso k + 1 < n andalso String.sub (src, k + 1) = #":" then
                        skipC (k + 2, d + 1)
                      else if String.sub (src, k) = #":" andalso k + 1 < n andalso String.sub (src, k + 1) = #")" then
                        if d = 1 then k + 2 else skipC (k + 2, d - 1)
                      else skipC (k + 1, d)
                  in
                    loop (skipC (j + 2, 1), brDepth)
                  end
                else if c = #"[" then loop (j + 1, brDepth + 1)
                else if c = #"]" then
                  if brDepth = 0 then (String.substring (src, startI, j - startI), j + 1)
                  else loop (j + 1, brDepth - 1)
                else loop (j + 1, brDepth)
              end
        in
          loop (startI, 0)
        end

      fun loop (i, acc) =
        let val i = skipWsAndComments i
        in
          if i >= n then Vector.fromList (List.rev ({tok = TEof, pos = i} :: acc))
          else
            let val c = String.sub (src, i)
            in
              if c = #"/" then
                if i + 1 < n andalso String.sub (src, i + 1) = #"/" then
                  loop (i + 2, {tok = TSlashSlash, pos = i} :: acc)
                else
                  loop (i + 1, {tok = TSlash, pos = i} :: acc)
              else if c = #"(" then loop (i + 1, {tok = TLParen, pos = i} :: acc)
              else if c = #")" then loop (i + 1, {tok = TRParen, pos = i} :: acc)
              else if c = #"," then loop (i + 1, {tok = TComma, pos = i} :: acc)
              else if c = #"." then loop (i + 1, {tok = TDot, pos = i} :: acc)
              else if c = #"@" then loop (i + 1, {tok = TAt, pos = i} :: acc)
              else if c = #"$" then loop (i + 1, {tok = TDollar, pos = i} :: acc)
              else if c = #"|" then loop (i + 1, {tok = TBar, pos = i} :: acc)
              else if c = #"~" then loop (i + 1, {tok = TTilde, pos = i} :: acc)
              else if c = #"?" then loop (i + 1, {tok = TQuestion, pos = i} :: acc)
              else if c = #":" andalso i + 1 < n andalso String.sub (src, i + 1) = #":" then
                loop (i + 2, {tok = TColonColon, pos = i} :: acc)
              else if c = #"[" then
                let val (predSrc, nextI) = scanBracketed (i + 1)
                in loop (nextI, {tok = TPred predSrc, pos = i} :: acc) end
              else if c = #"'" orelse c = #"\"" then
                let val (s, nextI) = scanString (i, c)
                in loop (nextI, {tok = TStr s, pos = i} :: acc) end
              else if c = #"*" then
                if i + 1 < n andalso String.sub (src, i + 1) = #":" then
                  case scanNCName (i + 2) of
                    SOME (loc, nextI) => loop (nextI, {tok = TLocalWild loc, pos = i} :: acc)
                  | NONE => fail ("XTSE0340", "Expected NCName after '*:' in pattern", spanOpt)
                else
                  loop (i + 1, {tok = TStar, pos = i} :: acc)
              else if c = #"Q" andalso i + 1 < n andalso String.sub (src, i + 1) = #"{" then
                let
                  fun findClose j =
                    if j >= n then fail ("XTSE0340", "Unterminated EQName 'Q{...}' in pattern", spanOpt)
                    else if String.sub (src, j) = #"}" then j
                    else findClose (j + 1)
                  val closeI = findClose (i + 2)
                  val uri = trim (String.substring (src, i + 2, closeI - (i + 2)))
                  val afterBrace = closeI + 1
                in
                  if afterBrace < n andalso String.sub (src, afterBrace) = #"*" then
                    loop (afterBrace + 1, {tok = TEQWild uri, pos = i} :: acc)
                  else
                    case scanNCName afterBrace of
                      SOME (loc, nextI) => loop (nextI, {tok = TEQName (uri, loc), pos = i} :: acc)
                    | NONE => fail ("XTSE0340", "Expected local name after Q{...} in pattern", spanOpt)
                end
              else
                case scanNCName i of
                  SOME (w, nextI) =>
                    if nextI < n andalso String.sub (src, nextI) = #":" andalso
                       not (nextI + 1 < n andalso String.sub (src, nextI + 1) = #":") then
                      if nextI + 1 < n andalso String.sub (src, nextI + 1) = #"*" then
                        loop (nextI + 2, {tok = TPrefixWild w, pos = i} :: acc)
                      else
                        case scanNCName (nextI + 1) of
                          SOME (loc, nextI2) => loop (nextI2, {tok = TQName (w, loc), pos = i} :: acc)
                        | NONE => fail ("XTSE0340", "Expected local name after '" ^ w ^ ":' in pattern", spanOpt)
                    else
                      loop (nextI, {tok = TWord w, pos = i} :: acc)
                | NONE =>
                    fail ("XTSE0340", "Unexpected character '" ^ str c ^ "' in pattern '" ^ src ^ "'", spanOpt)
            end
        end
    in
      loop (0, [])
    end

  fun extractCallArgs (src : string, lparenPos : int, spanOpt : XmlPos.span option) : string list * int =
    let
      val n = size src
      fun loop (i, parenD, brackD, braceD, startArg, acc) =
        if i >= n then fail ("XTSE0340", "Unterminated '(' in pattern function call", spanOpt)
        else
          let val c = String.sub (src, i)
          in
            if c = #"'" orelse c = #"\"" then
              let
                fun skipS j =
                  if j >= n then fail ("XTSE0340", "Unterminated string in pattern function call", spanOpt)
                  else if String.sub (src, j) = c then
                    if j + 1 < n andalso String.sub (src, j + 1) = c then skipS (j + 2) else j + 1
                  else skipS (j + 1)
              in loop (skipS (i + 1), parenD, brackD, braceD, startArg, acc) end
            else if c = #"(" andalso i + 1 < n andalso String.sub (src, i + 1) = #":" then
              let
                fun skipC (j, d) =
                  if j >= n then fail ("XTSE0340", "Unterminated comment in pattern function call", spanOpt)
                  else if String.sub (src, j) = #"(" andalso j + 1 < n andalso String.sub (src, j + 1) = #":" then skipC (j + 2, d + 1)
                  else if String.sub (src, j) = #":" andalso j + 1 < n andalso String.sub (src, j + 1) = #")" then
                    if d = 1 then j + 2 else skipC (j + 2, d - 1)
                  else skipC (j + 1, d)
              in loop (skipC (i + 2, 1), parenD, brackD, braceD, startArg, acc) end
            else if c = #"(" then loop (i + 1, parenD + 1, brackD, braceD, startArg, acc)
            else if c = #"[" then loop (i + 1, parenD, brackD + 1, braceD, startArg, acc)
            else if c = #"{" then loop (i + 1, parenD, brackD, braceD + 1, startArg, acc)
            else if c = #"]" then loop (i + 1, parenD, Int.max (0, brackD - 1), braceD, startArg, acc)
            else if c = #"}" then loop (i + 1, parenD, brackD, Int.max (0, braceD - 1), startArg, acc)
            else if c = #"," andalso parenD = 0 andalso brackD = 0 andalso braceD = 0 then
              let val arg = trim (String.substring (src, startArg, i - startArg))
              in loop (i + 1, 0, 0, 0, i + 1, arg :: acc) end
            else if c = #")" then
              if parenD = 0 then
                let val lastArg = trim (String.substring (src, startArg, i - startArg))
                    val args = if lastArg = "" andalso null acc then [] else List.rev (lastArg :: acc)
                in (args, i + 1) end
              else loop (i + 1, parenD - 1, brackD, braceD, startArg, acc)
            else loop (i + 1, parenD, brackD, braceD, startArg, acc)
          end
    in
      loop (lparenPos + 1, 0, 0, 0, lparenPos + 1, [])
    end

  (* ---- Pattern Parser ---- *)

  fun compileWithResolver (sc : XPath.static_context,
                           resolveNs : string -> string option,
                           defaultElemNs : string option,
                           src : string,
                           spanOpt : XmlPos.span option) : pattern =
    let
      val trimmed = trim src
      val () = if trimmed = "" then fail ("XTSE0340", "Empty match pattern", spanOpt) else ()
      val toks = tokenize (trimmed, spanOpt)
      val tLen = Vector.length toks

      fun peek k =
        if k < tLen then #tok (Vector.sub (toks, k)) else TEof

      fun posOf k =
        if k < tLen then #pos (Vector.sub (toks, k)) else size trimmed

      fun resolvePrefix p =
        case resolveNs p of
          SOME u => SOME u
        | NONE =>
            if p = "xml" then SOME xmlNs
            else if p = "xs" then SOME xsNs
            else if p = "fn" then SOME fnNs
            else if p = "xsl" then SOME xslNs
            else NONE

      fun reqPrefix p =
        case resolvePrefix p of
          SOME u => u
        | NONE => fail ("XTSE0340", "Undeclared namespace prefix '" ^ p ^ "' in pattern", spanOpt)

      fun compileXPath exprSrc : xp_expr =
        let
          val tr = trim exprSrc
          val compiled = XPath.compile sc tr
            handle XPath.XPathError {code, message, span} =>
              failQ (code, "In pattern '" ^ trimmed ^ "': " ^ message, case span of SOME s => SOME s | NONE => spanOpt)
        in
          {src = tr, expr = compiled}
        end

      fun parsePreds k =
        case peek k of
          TPred pSrc =>
            let
              val e = compileXPath pSrc
              val (rest, k') = parsePreds (k + 1)
            in
              (e :: rest, k')
            end
        | _ => ([], k)

      fun parseQNameTok (k, isAttr : bool) : XmlName.qname * int =
        case peek k of
          TWord loc =>
            let val u = if isAttr then NONE else defaultElemNs
            in ({uri = u, localName = loc, prefix = NONE}, k + 1) end
        | TQName (p, loc) =>
            ({uri = SOME (reqPrefix p), localName = loc, prefix = SOME p}, k + 1)
        | TEQName (u, loc) =>
            ({uri = if u = "" then NONE else SOME u, localName = loc, prefix = NONE}, k + 1)
        | _ => fail ("XTSE0340", "Expected QName in pattern '" ^ trimmed ^ "'", spanOpt)

      fun parseTypeName k : XmlName.qname * int =
        case peek k of
          TWord loc => ({uri = defaultElemNs, localName = loc, prefix = NONE}, k + 1)
        | TQName (p, loc) => ({uri = SOME (reqPrefix p), localName = loc, prefix = SOME p}, k + 1)
        | TEQName (u, loc) => ({uri = if u = "" then NONE else SOME u, localName = loc, prefix = NONE}, k + 1)
        | _ => fail ("XTSE0340", "Expected type name in pattern kind test", spanOpt)

      fun expectRParen k =
        case peek k of
          TRParen => k + 1
        | _ => fail ("XTSE0340", "Expected ')' in pattern '" ^ trimmed ^ "'", spanOpt)

      fun parseKindTest (kw : string, kAfterLParen : int) : XPathEval.kind_test * int =
        case kw of
          "node" => (XPathEval.AnyKind, expectRParen kAfterLParen)
        | "text" => (XPathEval.TextKind, expectRParen kAfterLParen)
        | "comment" => (XPathEval.CommentKind, expectRParen kAfterLParen)
        | "namespace-node" => (XPathEval.NamespaceKind, expectRParen kAfterLParen)
        | "processing-instruction" =>
            (case peek kAfterLParen of
               TRParen => (XPathEval.PIKind NONE, kAfterLParen + 1)
             | TWord t => (XPathEval.PIKind (SOME t), expectRParen (kAfterLParen + 1))
             | TStr s => (XPathEval.PIKind (SOME (trim s)), expectRParen (kAfterLParen + 1))
             | _ => fail ("XTSE0340", "Invalid processing-instruction() test in pattern", spanOpt))
        | "document-node" =>
            (case peek kAfterLParen of
               TRParen => (XPathEval.DocumentKind NONE, kAfterLParen + 1)
             | TWord innerKw =>
                 if (innerKw = "element" orelse innerKw = "schema-element") andalso peek (kAfterLParen + 1) = TLParen then
                   let val (innerKt, k1) = parseKindTest (innerKw, kAfterLParen + 2)
                   in (XPathEval.DocumentKind (SOME innerKt), expectRParen k1) end
                 else fail ("XTSE0340", "Invalid document-node() inner test in pattern", spanOpt)
             | _ => fail ("XTSE0340", "Invalid document-node() test in pattern", spanOpt))
        | "element" =>
            (case peek kAfterLParen of
               TRParen =>
                 (XPathEval.ElementKind {name = NONE, typeName = NONE, nillable = true}, kAfterLParen + 1)
             | _ =>
                 let
                   val (nmOpt, k1) =
                     case peek kAfterLParen of
                       TStar => (NONE, kAfterLParen + 1)
                     | _ =>
                         let val (q, kNext) = parseQNameTok (kAfterLParen, false)
                         in (SOME q, kNext) end
                 in
                   case peek k1 of
                     TRParen =>
                       (XPathEval.ElementKind {name = nmOpt, typeName = NONE, nillable = true}, k1 + 1)
                   | TComma =>
                       let
                         val (tq, k2) = parseTypeName (k1 + 1)
                         val (nillable, k3) =
                           case peek k2 of
                             TQuestion => (true, k2 + 1)
                           | _ => (false, k2)
                       in
                         (XPathEval.ElementKind {name = nmOpt, typeName = SOME tq, nillable = nillable}, expectRParen k3)
                       end
                   | _ => fail ("XTSE0340", "Invalid element() test in pattern", spanOpt)
                 end)
        | "attribute" =>
            (case peek kAfterLParen of
               TRParen =>
                 (XPathEval.AttributeKind {name = NONE, typeName = NONE}, kAfterLParen + 1)
             | _ =>
                 let
                   val (nmOpt, k1) =
                     case peek kAfterLParen of
                       TStar => (NONE, kAfterLParen + 1)
                     | _ =>
                         let val (q, kNext) = parseQNameTok (kAfterLParen, true)
                         in (SOME q, kNext) end
                 in
                   case peek k1 of
                     TRParen =>
                       (XPathEval.AttributeKind {name = nmOpt, typeName = NONE}, k1 + 1)
                   | TComma =>
                       let val (tq, k2) = parseTypeName (k1 + 1)
                       in (XPathEval.AttributeKind {name = nmOpt, typeName = SOME tq}, expectRParen k2) end
                   | _ => fail ("XTSE0340", "Invalid attribute() test in pattern", spanOpt)
                 end)
        | "schema-element" =>
            let val (q, k1) = parseQNameTok (kAfterLParen, false)
            in (XPathEval.SchemaElementKind q, expectRParen k1) end
        | "schema-attribute" =>
            let val (q, k1) = parseQNameTok (kAfterLParen, true)
            in (XPathEval.SchemaAttributeKind q, expectRParen k1) end
        | _ => fail ("XTSE0340", "Unknown kind test '" ^ kw ^ "()' in pattern", spanOpt)

      fun isKindTestName s =
        s = "node" orelse s = "text" orelse s = "comment" orelse
        s = "namespace-node" orelse s = "processing-instruction" orelse
        s = "document-node" orelse s = "element" orelse s = "attribute" orelse
        s = "schema-element" orelse s = "schema-attribute"

      fun parseNodeTest (k : int, isAttr : bool) : pat_node_test * int =
        case peek k of
          TWord w =>
            if isKindTestName w andalso peek (k + 1) = TLParen then
              let val (kt, k') = parseKindTest (w, k + 2)
              in (PatKindTest kt, k') end
            else
              let val u = if isAttr then NONE else defaultElemNs
              in (PatNameTest (NtQName {uri = u, localName = w, prefix = NONE}), k + 1) end
        | TQName (p, loc) =>
            (PatNameTest (NtQName {uri = SOME (reqPrefix p), localName = loc, prefix = SOME p}), k + 1)
        | TEQName (u, loc) =>
            (PatNameTest (NtQName {uri = if u = "" then NONE else SOME u, localName = loc, prefix = NONE}), k + 1)
        | TStar => (PatNameTest NtWild, k + 1)
        | TPrefixWild p => (PatNameTest (NtPrefixWild (reqPrefix p)), k + 1)
        | TLocalWild loc => (PatNameTest (NtLocalWild loc), k + 1)
        | TEQWild u => (PatNameTest (NtPrefixWild u), k + 1)
        | _ => fail ("XTSE0340", "Expected node test in pattern '" ^ trimmed ^ "'", spanOpt)

      fun defaultAxisForTest (PatKindTest (XPathEval.AttributeKind _)) = PatAttribute
        | defaultAxisForTest (PatKindTest (XPathEval.SchemaAttributeKind _)) = PatAttribute
        | defaultAxisForTest (PatKindTest XPathEval.NamespaceKind) = PatNamespace
        | defaultAxisForTest (PatKindTest (XPathEval.DocumentKind _)) = PatSelf
        | defaultAxisForTest _ = PatChild

      fun parseStep k : (bool * pat_step) * int =
        case peek k of
          TAt =>
            let
              val (nt, k1) = parseNodeTest (k + 1, true)
              val (preds, k2) = parsePreds k1
            in
              ((false, PatStep {axis = PatAttribute, test = nt, preds = preds}), k2)
            end
        | TWord ax =>
            if peek (k + 1) = TColonColon then
              let
                val (isDesc, axis, isAttr) =
                  case ax of
                    "child" => (false, PatChild, false)
                  | "attribute" => (false, PatAttribute, true)
                  | "namespace" => (false, PatNamespace, true)
                  | "self" => (false, PatSelf, false)
                  | "descendant" => (true, PatChild, false)
                  | "descendant-or-self" => (false, PatDescendantOrSelf, false)
                  | _ => fail ("XTSE0340", "Disallowed axis '" ^ ax ^ "::' in XSLT match pattern", spanOpt)
                val (nt, k1) = parseNodeTest (k + 2, isAttr)
                val (preds, k2) = parsePreds k1
              in
                ((isDesc, PatStep {axis = axis, test = nt, preds = preds}), k2)
              end
            else
              let
                val (nt, k1) = parseNodeTest (k, false)
                val (preds, k2) = parsePreds k1
              in
                ((false, PatStep {axis = defaultAxisForTest nt, test = nt, preds = preds}), k2)
              end
        | _ =>
            let
              val (nt, k1) = parseNodeTest (k, false)
              val (preds, k2) = parsePreds k1
            in
              ((false, PatStep {axis = defaultAxisForTest nt, test = nt, preds = preds}), k2)
            end

      fun parseRelSteps (firstIsDesc : bool, k : int) : (bool * pat_step) list * int =
        let
          val ((stepDesc, step1), k1) = parseStep k
          val s1 = (firstIsDesc orelse stepDesc, step1)
          fun more (kCur, acc) =
            case peek kCur of
              TSlash =>
                let val ((sd, st), kNext) = parseStep (kCur + 1)
                in more (kNext, (sd, st) :: acc) end
            | TSlashSlash =>
                let val ((_, st), kNext) = parseStep (kCur + 1)
                in more (kNext, (true, st) :: acc) end
            | _ => (List.rev acc, kCur)
        in
          more (k1, [s1])
        end

      fun advanceTokIndexToByte (k : int, targetByte : int) : int =
        if k >= tLen then k
        else if posOf k >= targetByte then k
        else advanceTokIndexToByte (k + 1, targetByte)

      val maxPatDepth = 128

      fun canStartStep tok =
        case tok of
          TAt => true
        | TWord w => w <> "union" andalso w <> "intersect" andalso w <> "except"
        | TQName _ => true
        | TEQName _ => true
        | TStar => true
        | TPrefixWild _ => true
        | TLocalWild _ => true
        | TEQWild _ => true
        | _ => false

      fun skipBalancedParens (k : int, depth : int) : int =
        if k >= tLen then fail ("XTSE0340", "Unterminated '(' in type pattern", spanOpt)
        else
          case peek k of
            TLParen => skipBalancedParens (k + 1, depth + 1)
          | TRParen => if depth = 1 then k + 1 else skipBalancedParens (k + 1, depth - 1)
          | TEof => fail ("XTSE0340", "Unterminated '(' in type pattern", spanOpt)
          | _ => skipBalancedParens (k + 1, depth)

      fun skipItemTypeTokens (k : int) : int =
        case peek k of
          TLParen => skipBalancedParens (k + 1, 1)
        | TWord _ =>
            if peek (k + 1) = TLParen then
              let val k1 = skipBalancedParens (k + 2, 1)
              in
                case peek k1 of
                  TWord "as" =>
                    let
                      val k2 = skipItemTypeTokens (k1 + 1)
                    in
                      case peek k2 of
                        TQuestion => k2 + 1
                      | TStar => k2 + 1
                      | _ => k2
                    end
                | _ => k1
              end
            else k + 1
        | TQName _ => k + 1
        | TEQName _ => k + 1
        | _ => fail ("XTSE0340", "Expected ItemType after '~' in pattern '" ^ trimmed ^ "'", spanOpt)

      fun parseUnion (depth : int, k : int) : pattern * int =
        let
          val () =
            if depth > maxPatDepth then
              fail ("XTSE0340", "Pattern nesting depth limit exceeded", spanOpt)
            else ()
          val (first, k1) = parseIntersectExcept (depth + 1, k)
          fun loop (kCur, acc) =
            case peek kCur of
              TBar =>
                let val (nxt, kNext) = parseIntersectExcept (depth + 1, kCur + 1)
                in loop (kNext, nxt :: acc) end
            | TWord "union" =>
                let val (nxt, kNext) = parseIntersectExcept (depth + 1, kCur + 1)
                in loop (kNext, nxt :: acc) end
            | _ =>
                (case acc of
                   [single] => (single, kCur)
                 | _ => (PatUnion (List.rev acc), kCur))
        in
          loop (k1, [first])
        end

      and parseIntersectExcept (depth : int, k : int) : pattern * int =
        let
          val () =
            if depth > maxPatDepth then
              fail ("XTSE0340", "Pattern nesting depth limit exceeded", spanOpt)
            else ()
          val (first, k1) = parsePath (depth + 1, k)
          fun loop (left, kCur) =
            case peek kCur of
              TWord "intersect" =>
                let val (right, kNext) = parsePath (depth + 1, kCur + 1)
                in loop (PatIntersect (left, right), kNext) end
            | TWord "except" =>
                let val (right, kNext) = parsePath (depth + 1, kCur + 1)
                in loop (PatExcept (left, right), kNext) end
            | _ => (left, kCur)
        in
          loop (first, k1)
        end

      and parsePath (depth : int, k : int) : pattern * int =
        let
          val () =
            if depth > maxPatDepth then
              fail ("XTSE0340", "Pattern nesting depth limit exceeded", spanOpt)
            else ()
        in
        case peek k of
          TDot =>
            let val (preds, k1) = parsePreds (k + 1)
            in (PatPredicate {preds = preds}, k1) end

        | TTilde =>
            let
              val startByte = posOf (k + 1)
              val kAfter = skipItemTypeTokens (k + 1)
              val endByte = posOf kAfter
              val typeSrc = trim (String.substring (trimmed, startByte, endByte - startByte))
              val predExpr = compileXPath (". instance of " ^ typeSrc)
              val (morePreds, kFinal) = parsePreds kAfter
            in
              (PatPredicate {preds = predExpr :: morePreds}, kFinal)
            end

        | TLParen =>
            let
              val (inner, k1) = parseUnion (depth + 1, k + 1)
              val k2 = expectRParen k1
              val (preds, k3) = parsePreds k2
              val basePat =
                if null preds then inner
                else PatGroup {inner = inner, preds = preds}
            in
              case peek k3 of
                TSlash =>
                  let val (steps, k4) = parseRelSteps (false, k3 + 1)
                  in (PatPath {root = PatSubRoot basePat, steps = steps}, k4) end
              | TSlashSlash =>
                  let val (steps, k4) = parseRelSteps (true, k3 + 1)
                  in (PatPath {root = PatSubRoot basePat, steps = steps}, k4) end
              | _ => (basePat, k3)
            end

        | TSlash =>
            if canStartStep (peek (k + 1)) then
              let val (steps, k1) = parseRelSteps (false, k + 1)
              in (PatPath {root = PatRootDoc, steps = steps}, k1) end
            else
              (PatPath {root = PatRootDoc, steps = []}, k + 1)

        | TSlashSlash =>
            let val (steps, k1) = parseRelSteps (true, k + 1)
            in (PatPath {root = PatRootDesc, steps = steps}, k1) end

        | TDollar =>
            let
              val (q, k1) = parseQNameTok (k + 1, true)
              val root = PatVarRoot q
            in
              case peek k1 of
                TSlash =>
                  let val (steps, k2) = parseRelSteps (false, k1 + 1)
                  in (PatPath {root = root, steps = steps}, k2) end
              | TSlashSlash =>
                  let val (steps, k2) = parseRelSteps (true, k1 + 1)
                  in (PatPath {root = root, steps = steps}, k2) end
              | _ => (PatPath {root = root, steps = []}, k1)
            end

        | TWord fnName =>
            if (fnName = "id" orelse fnName = "key") andalso peek (k + 1) = TLParen then
              let
                val (argStrs, afterCloseByte) = extractCallArgs (trimmed, posOf (k + 1), spanOpt)
                val k1 = advanceTokIndexToByte (k + 2, afterCloseByte)
                val root =
                  case (fnName, argStrs) of
                    ("id", [a1]) => PatFuncId (compileXPath a1)
                  | ("key", [a1, a2]) => PatFuncKey (compileXPath a1, compileXPath a2)
                  | _ => fail ("XTSE0340", "Invalid arguments to " ^ fnName ^ "() in pattern", spanOpt)
              in
                case peek k1 of
                  TSlash =>
                    let val (steps, k2) = parseRelSteps (false, k1 + 1)
                    in (PatPath {root = root, steps = steps}, k2) end
                | TSlashSlash =>
                    let val (steps, k2) = parseRelSteps (true, k1 + 1)
                    in (PatPath {root = root, steps = steps}, k2) end
                | _ => (PatPath {root = root, steps = []}, k1)
              end
            else
              let val (steps, k1) = parseRelSteps (false, k)
              in (PatPath {root = PatRelative, steps = steps}, k1) end

        | _ =>
            let val (steps, k1) = parseRelSteps (false, k)
            in (PatPath {root = PatRelative, steps = steps}, k1) end
        end

      val (pat, kEnd) = parseUnion (0, 0)
    in
      case peek kEnd of
        TEof => pat
      | _ => fail ("XTSE0340", "Trailing tokens in match pattern '" ^ trimmed ^ "'", spanOpt)
    end

  fun compile (sc : XPath.static_context,
               nsMap : (string * string) list,
               defaultElemNs : string option,
               src : string,
               spanOpt : XmlPos.span option) : pattern =
    let
      fun resolveNs p =
        case List.find (fn (k, _) => k = p) nsMap of
          SOME (_, u) => SOME u
        | NONE => NONE
    in
      compileWithResolver (sc, resolveNs, defaultElemNs, src, spanOpt)
    end

  fun collectPrefixHints (src : string) : string list =
    let
      val n = size src
      fun scanIdent i =
        if i >= n then i
        else
          case Utf8.decode (src, i) of
            SOME (cp, len) => if isNCNameChar cp then scanIdent (i + len) else i
          | NONE => i
      fun loop (i, acc) =
        if i >= n then acc
        else
          case Utf8.decode (src, i) of
            SOME (cp, len) =>
              if isNCNameStart cp then
                let val stop = scanIdent (i + len)
                in
                  if stop < n andalso String.sub (src, stop) = #":" andalso
                     (stop + 1 >= n orelse String.sub (src, stop + 1) <> #":") then
                    let val pref = String.substring (src, i, stop - i)
                    in loop (stop + 1, pref :: acc) end
                  else
                    loop (stop, acc)
                end
              else
                loop (i + len, acc)
          | NONE => loop (i + 1, acc)
    in
      loop (0, [])
    end

  fun compileStandalone (resolveNs : string -> string option, src : string) : pattern =
    let
      val hints = collectPrefixHints src
      val sc =
        List.foldl (fn (p, acc) =>
          case resolveNs p of
            SOME u => XPath.withNamespace (p, u) acc
          | NONE => acc) XPath.defaultStatic hints
    in
      compileWithResolver (sc, resolveNs, NONE, src, NONE)
    end

  (* ---- Splitting Top-Level Union Patterns & Default Priority (section 6.4) ---- *)

  fun splitUnion (PatUnion ps) : pattern list = List.concat (List.map splitUnion ps)
    | splitUnion p = [p]

  fun kindTestPriority (kt : XPathEval.kind_test) : real =
    case kt of
      XPathEval.AnyKind => ~0.5
    | XPathEval.TextKind => ~0.5
    | XPathEval.CommentKind => ~0.5
    | XPathEval.NamespaceKind => ~0.5
    | XPathEval.PIKind NONE => ~0.5
    | XPathEval.PIKind (SOME _) => 0.0
    | XPathEval.DocumentKind NONE => ~0.5
    | XPathEval.DocumentKind (SOME inner) => kindTestPriority inner
    | XPathEval.ElementKind {name = NONE, typeName = NONE, ...} => ~0.5
    | XPathEval.ElementKind {name = SOME _, typeName = NONE, ...} => 0.0
    | XPathEval.ElementKind {name = NONE, typeName = SOME _, ...} => 0.0
    | XPathEval.ElementKind {name = SOME _, typeName = SOME _, ...} => 0.25
    | XPathEval.AttributeKind {name = NONE, typeName = NONE} => ~0.5
    | XPathEval.AttributeKind {name = SOME _, typeName = NONE} => 0.0
    | XPathEval.AttributeKind {name = NONE, typeName = SOME _} => 0.0
    | XPathEval.AttributeKind {name = SOME _, typeName = SOME _} => 0.25
    | XPathEval.SchemaElementKind _ => 0.25
    | XPathEval.SchemaAttributeKind _ => 0.25

  fun defaultPriority (pat : pattern) : real =
    case pat of
      PatPredicate {preds = []} => ~1.0
    | PatPredicate {preds = _ :: _} => 1.0
    | PatPath {root = PatRootDoc, steps = []} => ~0.5
    | PatPath {root = PatRelative, steps = [(false, PatStep {test, preds = [], ...})]} =>
        (case test of
           PatNameTest NtWild => ~0.5
         | PatNameTest (NtPrefixWild _) => ~0.25
         | PatNameTest (NtLocalWild _) => ~0.25
         | PatNameTest (NtQName _) => 0.0
         | PatKindTest kt => kindTestPriority kt)
    | PatGroup {inner, preds = []} => defaultPriority inner
    | _ => 0.5

  (* ---- Schema-Aware Type & Kind Test Matching ---- *)

  fun isSchemaSubtype (schemas : Xsd.schema list, actual : XmlName.qname, expected : XmlName.qname) : bool =
    if XmlName.equalExpanded (actual, expected) then true
    else if #uri expected = SOME xsNs andalso (#localName expected = "anyType" orelse #localName expected = "anySimpleType") then
      true
    else if List.exists (fn s => Xsd.isSubtype (s, actual, expected)) schemas then true
    else
      case (#uri actual, #uri expected) of
        (SOME u1, SOME u2) =>
          if u1 = xsNs andalso u2 = xsNs then
            case (XdmAtomic.builtinFromName (#localName actual), XdmAtomic.builtinFromName (#localName expected)) of
              (SOME b1, SOME b2) => XdmAtomic.isSubtypeOf (b1, b2)
            | _ => false
          else false
      | _ => false

  fun matchKindTestWithSchemas (schemas : Xsd.schema list, kt : XPathEval.kind_test, n : Xdm.node) : bool =
    case kt of
      XPathEval.ElementKind {name, typeName, nillable} =>
        Xdm.nodeKind n = Xdm.ElementNode andalso
        (case name of
           NONE => true
         | SOME q => (case Xdm.nodeName n of SOME nq => XmlName.equalExpanded (nq, q) | NONE => false)) andalso
        (case typeName of
           NONE => true
         | SOME tq =>
             (nillable orelse not (Xdm.isNilled n)) andalso
             isSchemaSubtype (schemas, Xdm.typeName n, tq))
    | XPathEval.AttributeKind {name, typeName} =>
        Xdm.nodeKind n = Xdm.AttributeNode andalso
        (case name of
           NONE => true
         | SOME q => (case Xdm.nodeName n of SOME nq => XmlName.equalExpanded (nq, q) | NONE => false)) andalso
        (case typeName of
           NONE => true
         | SOME tq => isSchemaSubtype (schemas, Xdm.typeName n, tq))
    | XPathEval.SchemaElementKind headQ =>
        if Xdm.nodeKind n <> Xdm.ElementNode then false
        else
          (case Xdm.nodeName n of
             NONE => false
           | SOME nq =>
               List.exists (fn s =>
                 Xsd.hasGlobalElement (s, headQ) andalso
                 let val members = Xsd.substitutionGroupMembers (s, headQ)
                 in
                   List.exists (fn m => XmlName.equalExpanded (m, nq)) members
                 end
               ) schemas)
    | XPathEval.SchemaAttributeKind attrQ =>
        if Xdm.nodeKind n <> Xdm.AttributeNode then false
        else
          (case Xdm.nodeName n of
             NONE => false
           | SOME nq =>
               XmlName.equalExpanded (nq, attrQ) andalso
               List.exists (fn s => Xsd.hasGlobalAttribute (s, attrQ)) schemas)
    | XPathEval.DocumentKind (SOME innerKt) =>
        if Xdm.nodeKind n <> Xdm.DocumentNode then false
        else
          (case List.filter (fn c => Xdm.nodeKind c = Xdm.ElementNode) (Xdm.children n) of
             [el] => matchKindTestWithSchemas (schemas, innerKt, el)
           | _ => false)
    | _ => XPathEval.matchItemType (XPathEval.ItemKind kt, Xdm.Node n)

  (* ---- Pattern Matching Engine ---- *)

  fun nodeMatchesAxisAndTest (schemas : Xsd.schema list, axis : pat_axis, test : pat_node_test, n : Xdm.node) : bool =
    let
      val k = Xdm.nodeKind n
      val axisOk =
        case axis of
          PatChild =>
            k = Xdm.ElementNode orelse k = Xdm.TextNode orelse
            k = Xdm.CommentNode orelse k = Xdm.PINode
        | PatAttribute => k = Xdm.AttributeNode
        | PatNamespace => k = Xdm.NamespaceNode
        | PatSelf => true
        | PatDescendantOrSelf => true
    in
      if not axisOk then false
      else
        case test of
          PatKindTest kt =>
            matchKindTestWithSchemas (schemas, kt, n)
        | PatNameTest nt =>
            let
              val principalOk =
                case axis of
                  PatAttribute => k = Xdm.AttributeNode
                | PatNamespace => k = Xdm.NamespaceNode
                | _ => k = Xdm.ElementNode
            in
              if not principalOk then false
              else
                case Xdm.nodeName n of
                  SOME q => matchNameTest (nt, q)
                | NONE => false
            end
    end

  val keyCallExpr = XPath.compile XPath.defaultStatic "key($__rk_n, $__rk_v, $__rk_r)"

  fun isNumericAtomic (a : XdmAtomic.atomic) : bool =
    case #value a of
      XdmAtomic.AInteger _ => true
    | XdmAtomic.ADecimal _ => true
    | XdmAtomic.ADouble _ => true
    | XdmAtomic.AFloat _ => true
    | _ => false

  fun predMayUsePosOrLast (src : string) : bool =
    String.isSubstring "position" src orelse String.isSubstring "last" src

  fun evalPredOnItem (dc : XPath.dynamic_context, pred : xp_expr, it : Xdm.item, pos : int, sz : int) : bool =
    let
      val dc1 = XPath.withContextPosition (pos, sz) (XPath.withContextItem it dc)
      val res = XPath.evaluate dc1 (#expr pred)
    in
      case Xdm.toList res of
        [Xdm.Atomic a] =>
          if isNumericAtomic a then
            XdmAtomic.compareNumericExact (XdmAtomic.mkAtomic (XdmAtomic.Integer, XdmAtomic.AInteger (IntInf.fromInt pos)), a) = SOME EQUAL
          else XPathEval.ebv res
      | _ => XPathEval.ebv res
    end

  fun filterNodesByPred (dc : XPath.dynamic_context, pred : xp_expr, nodes : Xdm.node list) : Xdm.node list =
    let
      val sz = List.length nodes
      fun loop ([], _, acc) = List.rev acc
        | loop (n :: ns, pos, acc) =
            if evalPredOnItem (dc, pred, Xdm.Node n, pos, sz) then
              loop (ns, pos + 1, n :: acc)
            else
              loop (ns, pos + 1, acc)
    in
      loop (nodes, 1, [])
    end

  (* Fast O(1) path for non-positional predicates: returns SOME bool when all predicates
     depend solely on the candidate node itself; NONE when sibling position/size is required. *)
  fun tryFastNonPosPreds (dc : XPath.dynamic_context, preds : xp_expr list, n : Xdm.node) : bool option =
    let
      val dc1 = XPath.withContextPosition (1, 1) (XPath.withContextItem (Xdm.Node n) dc)
      fun check [] = SOME true
        | check (p :: rest) =
            if predMayUsePosOrLast (#src p) then NONE
            else
              let val res = XPath.evaluate dc1 (#expr p)
              in
                case Xdm.toList res of
                  [Xdm.Atomic a] =>
                    if isNumericAtomic a then NONE
                    else if XPathEval.ebv res then check rest
                    else SOME false
                | _ =>
                    if XPathEval.ebv res then check rest
                    else SOME false
              end
    in
      check preds
    end

  fun matchStep (schemas : Xsd.schema list, dc : XPath.dynamic_context, PatStep {axis, test, preds}, n : Xdm.node) : bool =
    if not (nodeMatchesAxisAndTest (schemas, axis, test, n)) then false
    else if null preds then true
    else
      case (axis, Xdm.parent n) of
        (PatChild, SOME par) =>
          (case tryFastNonPosPreds (dc, preds, n) of
             SOME b => b
           | NONE =>
               let
                 val siblings =
                   List.filter (fn c => nodeMatchesAxisAndTest (schemas, PatChild, test, c)) (Xdm.children par)
                 val kept = List.foldl (fn (p, ns) => filterNodesByPred (dc, p, ns)) siblings preds
               in
                 List.exists (fn m => Xdm.sameNode (m, n)) kept
               end)
      | (PatAttribute, SOME par) =>
          (case tryFastNonPosPreds (dc, preds, n) of
             SOME b => b
           | NONE =>
               let
                 val attrs =
                   List.filter (fn a => nodeMatchesAxisAndTest (schemas, PatAttribute, test, a)) (Xdm.attributes par)
                 val kept = List.foldl (fn (p, ns) => filterNodesByPred (dc, p, ns)) attrs preds
               in
                 List.exists (fn m => Xdm.sameNode (m, n)) kept
               end)
      | _ =>
          List.all (fn p => evalPredOnItem (dc, p, Xdm.Node n, 1, 1)) preds

  fun canMatchItemFast (pat : pattern, item : Xdm.item) : bool =
    case pat of
      PatPredicate _ => true
    | PatUnion ps => List.exists (fn p => canMatchItemFast (p, item)) ps
    | PatIntersect (p1, p2) => canMatchItemFast (p1, item) andalso canMatchItemFast (p2, item)
    | PatExcept (p1, _) => canMatchItemFast (p1, item)
    | PatGroup {inner, ...} => canMatchItemFast (inner, item)
    | PatPath {root, steps} =>
        (case item of
           Xdm.Node n =>
             let val k = Xdm.nodeKind n
             in
               case List.rev steps of
                 [] =>
                   (case root of
                      PatRootDoc => k = Xdm.DocumentNode
                    | _ => true)
               | (_, PatStep {axis, test, ...}) :: _ =>
                   let
                     val axisOk =
                       case axis of
                         PatChild =>
                           k = Xdm.ElementNode orelse k = Xdm.TextNode orelse
                           k = Xdm.CommentNode orelse k = Xdm.PINode
                       | PatAttribute => k = Xdm.AttributeNode
                       | PatNamespace => k = Xdm.NamespaceNode
                       | PatSelf => true
                       | PatDescendantOrSelf => true
                   in
                     if not axisOk then false
                     else
                       case test of
                         PatNameTest nt =>
                           let
                             val principalOk =
                               case axis of
                                 PatAttribute => k = Xdm.AttributeNode
                               | PatNamespace => k = Xdm.NamespaceNode
                               | _ => k = Xdm.ElementNode
                           in
                             principalOk andalso
                             (case Xdm.nodeName n of
                                SOME q => matchNameTest (nt, q)
                              | NONE => false)
                           end
                       | PatKindTest kt =>
                           (case kt of
                              XPathEval.AnyKind => true
                            | XPathEval.TextKind => k = Xdm.TextNode
                            | XPathEval.CommentKind => k = Xdm.CommentNode
                            | XPathEval.NamespaceKind => k = Xdm.NamespaceNode
                            | XPathEval.PIKind NONE => k = Xdm.PINode
                            | XPathEval.PIKind (SOME t) => k = Xdm.PINode andalso Xdm.piTarget n = SOME t
                            | XPathEval.DocumentKind _ => k = Xdm.DocumentNode
                            | XPathEval.ElementKind {name = NONE, ...} => k = Xdm.ElementNode
                            | XPathEval.ElementKind {name = SOME q, ...} =>
                                k = Xdm.ElementNode andalso
                                (case Xdm.nodeName n of SOME nq => XmlName.equalExpanded (nq, q) | NONE => false)
                            | XPathEval.AttributeKind {name = NONE, ...} => k = Xdm.AttributeNode
                            | XPathEval.AttributeKind {name = SOME q, ...} =>
                                k = Xdm.AttributeNode andalso
                                (case Xdm.nodeName n of SOME nq => XmlName.equalExpanded (nq, q) | NONE => false)
                            | XPathEval.SchemaElementKind _ => k = Xdm.ElementNode
                            | XPathEval.SchemaAttributeKind _ => k = Xdm.AttributeNode)
                   end
             end
         | _ => false)

  fun matchesWithSchemas (schemas : Xsd.schema list, dc : XPath.dynamic_context, pat : pattern, item : Xdm.item) : bool =
    let
      fun evalRootMatch (root : pat_root, n : Xdm.node) : bool =
        case root of
          PatRelative => true
        | PatRootDoc => Xdm.nodeKind n = Xdm.DocumentNode
        | PatRootDesc => Xdm.nodeKind (Xdm.root n) = Xdm.DocumentNode
        | PatFuncId idExpr =>
            let
              val r = Xdm.root n
            in
              if Xdm.nodeKind r <> Xdm.DocumentNode then false
              else
                let
                  val dcR = XPath.withContextItem (Xdm.Node r) dc
                  val idVal = XPath.evaluate dcR (#expr idExpr)
                  val idFnQ = {uri = SOME fnNs, localName = "id", prefix = SOME "fn"}
                  val found =
                    case XPathEval.callBuiltin {name = idFnQ, args = [idVal, Xdm.singleton (Xdm.Node r)], ctx = dcR} of
                      SOME s => s
                    | NONE => Xdm.empty
                in
                  List.exists (fn Xdm.Node m => Xdm.sameNode (m, n) | _ => false) (Xdm.toList found)
                end
            end
        | PatFuncKey (nameExpr, valExpr) =>
            let
              val r = Xdm.root n
              val dcR = XPath.withContextItem (Xdm.Node r) dc
              val kName = XPath.evaluate dcR (#expr nameExpr)
              val kVal = XPath.evaluate dcR (#expr valExpr)
              val dcK =
                XPath.withVariable ({uri = NONE, localName = "__rk_n", prefix = NONE}, kName)
                  (XPath.withVariable ({uri = NONE, localName = "__rk_v", prefix = NONE}, kVal)
                    (XPath.withVariable ({uri = NONE, localName = "__rk_r", prefix = NONE}, Xdm.singleton (Xdm.Node r)) dcR))
              val found = XPath.evaluate dcK keyCallExpr
            in
              List.exists (fn Xdm.Node m => Xdm.sameNode (m, n) | _ => false) (Xdm.toList found)
            end
        | PatVarRoot q =>
            (case XPath.variableOf (dc, q) of
               SOME s => List.exists (fn Xdm.Node m => Xdm.sameNode (m, n) | _ => false) (Xdm.toList s)
             | NONE => false)
        | PatSubRoot subP => matchesWithSchemas (schemas, dc, subP, Xdm.Node n)

      fun matchRevSteps (n : Xdm.node, revSteps : (bool * pat_step) list, root : pat_root) : bool =
        case revSteps of
          [] => evalRootMatch (root, n)
        | (isDesc, st as PatStep {axis, ...}) :: earlier =>
            if not (matchStep (schemas, dc, st, n)) then false
            else
              (case earlier of
                 [] =>
                   (case root of
                      PatRelative => true
                    | PatRootDesc => Xdm.nodeKind (Xdm.root n) = Xdm.DocumentNode
                    | _ =>
                        if axis = PatSelf then
                          evalRootMatch (root, n)
                        else if axis = PatDescendantOrSelf andalso not isDesc then
                          List.exists (fn a => evalRootMatch (root, a)) (n :: Xdm.ancestors n)
                        else if isDesc orelse axis = PatDescendantOrSelf then
                          List.exists (fn a => evalRootMatch (root, a)) (Xdm.ancestors n)
                        else
                          (case Xdm.parent n of
                             SOME p => evalRootMatch (root, p)
                           | NONE => false))
               | _ =>
                   if axis = PatSelf then
                     matchRevSteps (n, earlier, root)
                   else if axis = PatDescendantOrSelf andalso not isDesc then
                     List.exists (fn a => matchRevSteps (a, earlier, root)) (n :: Xdm.ancestors n)
                   else if isDesc orelse axis = PatDescendantOrSelf then
                     List.exists (fn a => matchRevSteps (a, earlier, root)) (Xdm.ancestors n)
                   else
                     (case Xdm.parent n of
                        SOME p => matchRevSteps (p, earlier, root)
                      | NONE => false))
    in
      case pat of
        PatPredicate {preds} =>
          List.all (fn p => evalPredOnItem (dc, p, item, 1, 1)) preds
      | PatUnion ps =>
          List.exists (fn p => matchesWithSchemas (schemas, dc, p, item)) ps
      | PatIntersect (p1, p2) =>
          matchesWithSchemas (schemas, dc, p1, item) andalso matchesWithSchemas (schemas, dc, p2, item)
      | PatExcept (p1, p2) =>
          matchesWithSchemas (schemas, dc, p1, item) andalso not (matchesWithSchemas (schemas, dc, p2, item))
      | PatGroup {inner, preds} =>
          matchesWithSchemas (schemas, dc, inner, item) andalso
          List.all (fn p => evalPredOnItem (dc, p, item, 1, 1)) preds
      | PatPath {root, steps} =>
          (case item of
             Xdm.Node n =>
               if null steps then evalRootMatch (root, n)
               else matchRevSteps (n, List.rev steps, root)
           | _ => false)
    end

  fun matches (dc : XPath.dynamic_context, pat : pattern, item : Xdm.item) : bool =
    matchesWithSchemas ([], dc, pat, item)

  fun mayMatchNamespace (pat : pattern) : bool =
    case pat of
      PatPredicate _ => false
    | PatUnion ps => List.exists mayMatchNamespace ps
    | PatIntersect (p1, p2) => mayMatchNamespace p1 andalso mayMatchNamespace p2
    | PatExcept (p1, _) => mayMatchNamespace p1
    | PatGroup {inner, ...} => mayMatchNamespace inner
    | PatPath {root, steps} =>
        List.exists (fn (_, PatStep {axis, ...}) => axis = PatNamespace) steps orelse
        (case root of PatSubRoot sub => mayMatchNamespace sub | _ => false)

  fun selectMatchingNodes (dc : XPath.dynamic_context, pat : pattern, root : Xdm.node) : Xdm.node list =
    let
      val checkNs = mayMatchNamespace pat
      fun testNode (n, acc) =
        if matches (dc, pat, Xdm.Node n) then n :: acc else acc
      fun walk (n : Xdm.node, acc : Xdm.node list) : Xdm.node list =
        let
          val acc1 = testNode (n, acc)
        in
          case Xdm.nodeKind n of
            Xdm.ElementNode =>
              let
                val acc2 =
                  if checkNs then List.foldl testNode acc1 (Xdm.namespaceNodes n)
                  else acc1
                val acc3 = List.foldl testNode acc2 (Xdm.attributes n)
              in
                List.foldl walk acc3 (Xdm.children n)
              end
          | Xdm.DocumentNode =>
              List.foldl walk acc1 (Xdm.children n)
          | _ => acc1
        end
    in
      List.rev (walk (root, []))
    end
end
