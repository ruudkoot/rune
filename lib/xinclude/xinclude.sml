(* W3C XML Inclusions (XInclude) Version 1.1 and W3C XPointer Framework
   implementation (docs/plans/lib/xml-part2.md, M3). *)

(* Implements: XINCLUDE *)
structure XInclude :> XINCLUDE =
struct
  val xincludeNamespace = "http://www.w3.org/2001/XInclude"
  val localAttrNamespace = "http://www.w3.org/2001/XInclude/local-attributes"

  type resource_request = {
    uri : Uri.t,
    accept : string option,
    acceptLanguage : string option
  }

  datatype resource_content =
      XmlBytes of {bytes : Word8Vector.vector, encoding : Encoding.scheme option, baseUri : Uri.t option}
    | TextBytes of {bytes : Word8Vector.vector, encoding : Encoding.scheme option}

  type scheme_handler = {
    scheme : string,
    select : Xml.document * (string * string) list * string -> Xml.node list
  }

  type config = {
    resolver : resource_request -> resource_content option,
    xmlConfig : XmlConfig.config,
    schemeHandlers : scheme_handler list,
    fixupBase : bool,
    fixupLang : bool,
    maxDepth : int option,
    maxNodes : int option,
    maxExpandedBytes : int option
  }

  val default : config = {
    resolver = fn _ => NONE,
    xmlConfig = XmlConfig.default,
    schemeHandlers = [],
    fixupBase = true,
    fixupLang = true,
    maxDepth = SOME 64,
    maxNodes = SOME 100000,
    maxExpandedBytes = SOME 33554432
  }

  fun withResolver r (c : config) : config = {
    resolver = r,
    xmlConfig = #xmlConfig c,
    schemeHandlers = #schemeHandlers c,
    fixupBase = #fixupBase c,
    fixupLang = #fixupLang c,
    maxDepth = #maxDepth c,
    maxNodes = #maxNodes c,
    maxExpandedBytes = #maxExpandedBytes c
  }

  fun withXmlConfig xc (c : config) : config = {
    resolver = #resolver c,
    xmlConfig = xc,
    schemeHandlers = #schemeHandlers c,
    fixupBase = #fixupBase c,
    fixupLang = #fixupLang c,
    maxDepth = #maxDepth c,
    maxNodes = #maxNodes c,
    maxExpandedBytes = #maxExpandedBytes c
  }

  fun withSchemeHandlers hs (c : config) : config = {
    resolver = #resolver c,
    xmlConfig = #xmlConfig c,
    schemeHandlers = hs,
    fixupBase = #fixupBase c,
    fixupLang = #fixupLang c,
    maxDepth = #maxDepth c,
    maxNodes = #maxNodes c,
    maxExpandedBytes = #maxExpandedBytes c
  }

  fun withBaseFixup b (c : config) : config = {
    resolver = #resolver c,
    xmlConfig = #xmlConfig c,
    schemeHandlers = #schemeHandlers c,
    fixupBase = b,
    fixupLang = #fixupLang c,
    maxDepth = #maxDepth c,
    maxNodes = #maxNodes c,
    maxExpandedBytes = #maxExpandedBytes c
  }

  fun withLangFixup b (c : config) : config = {
    resolver = #resolver c,
    xmlConfig = #xmlConfig c,
    schemeHandlers = #schemeHandlers c,
    fixupBase = #fixupBase c,
    fixupLang = b,
    maxDepth = #maxDepth c,
    maxNodes = #maxNodes c,
    maxExpandedBytes = #maxExpandedBytes c
  }

  fun withMaxDepth d (c : config) : config = {
    resolver = #resolver c,
    xmlConfig = #xmlConfig c,
    schemeHandlers = #schemeHandlers c,
    fixupBase = #fixupBase c,
    fixupLang = #fixupLang c,
    maxDepth = d,
    maxNodes = #maxNodes c,
    maxExpandedBytes = #maxExpandedBytes c
  }

  fun withMaxNodes n (c : config) : config = {
    resolver = #resolver c,
    xmlConfig = #xmlConfig c,
    schemeHandlers = #schemeHandlers c,
    fixupBase = #fixupBase c,
    fixupLang = #fixupLang c,
    maxDepth = #maxDepth c,
    maxNodes = n,
    maxExpandedBytes = #maxExpandedBytes c
  }

  fun withMaxExpandedBytes n (c : config) : config = {
    resolver = #resolver c,
    xmlConfig = #xmlConfig c,
    schemeHandlers = #schemeHandlers c,
    fixupBase = #fixupBase c,
    fixupLang = #fixupLang c,
    maxDepth = #maxDepth c,
    maxNodes = #maxNodes c,
    maxExpandedBytes = n
  }

  exception XIncludeError of {code : string, message : string, uri : string option}

  fun fail (code : string, message : string, uri : string option) =
    raise XIncludeError {code = code, message = message, uri = uri}

  (* ---- String and UTF-8 helpers ---- *)

  val lowerAscii = Ascii.toLower

  fun isXmlSpaceChar (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun trimXmlSpace (s : string) : string =
    Ascii.trimWith isXmlSpaceChar s

  fun containsChar (s : string, target : char) : bool =
    let
      val n = size s
      fun loop i =
        if i >= n then false
        else if String.sub (s, i) = target then true
        else loop (i + 1)
    in
      loop 0
    end

  fun isPrintableAscii (s : string) : bool =
    let
      val n = size s
      fun loop i =
        if i >= n then true
        else
          let val b = Char.ord (String.sub (s, i))
          in b >= 0x20 andalso b <= 0x7E andalso loop (i + 1) end
    in
      loop 0
    end

  fun validateXmlChars (ver : XmlName.version, s : string, uriOpt : string option) : unit =
    let
      val n = size s
      fun loop i =
        if i >= n then ()
        else
          case Utf8.decode (s, i) of
            NONE =>
              fail ("XI-INVALID-XML-CHAR", "invalid UTF-8 byte sequence in included text", uriOpt)
          | SOME (cp, len) =>
              if XmlName.isChar (ver, cp) then loop (i + len)
              else
                fail ("XI-INVALID-XML-CHAR",
                      "included text contains illegal XML character U+" ^ Int.fmt StringCvt.HEX cp,
                      uriOpt)
    in
      loop 0
    end

  (* ---- URI / xml:base resolution and relativization ---- *)

  fun resolveUri (base : Uri.t, refUri : Uri.t) : Uri.t =
    Uri.resolveSchemeless {base = base, reference = refUri}

  fun stripFragment (u : Uri.t) : Uri.t =
    let val c = Uri.components u
    in
      case #fragment c of
        NONE => u
      | SOME _ =>
          let
            val raw =
              String.concat
                ((case #scheme c of SOME s => [s, ":"] | NONE => [])
                 @ (case #authority c of SOME a => ["//", a] | NONE => [])
                 @ [#path c]
                 @ (case #query c of SOME q => ["?", q] | NONE => []))
          in
            Uri.parse (Uri.Rfc3987, raw)
          end
    end

  fun sameBaseUri (a : Uri.t option, b : Uri.t option) : bool =
    case (a, b) of
      (NONE, NONE) => true
    | (SOME u1, SOME u2) => Uri.toString (stripFragment u1) = Uri.toString (stripFragment u2)
    | _ => false

  fun splitDirFile (path : string) : bool * string list * string =
    let
      val isRooted = size path > 0 andalso String.sub (path, 0) = #"/"
      val trimmed = if isRooted then String.extract (path, 1, NONE) else path
      val parts = String.fields (fn c => c = #"/") trimmed
      fun splitLast [] = ([], "")
        | splitLast [x] = ([], x)
        | splitLast (x :: xs) =
            let val (ds, f) = splitLast xs
            in (x :: ds, f) end
      val (dirs, file) = splitLast parts
    in
      (isRooted, dirs, file)
    end

  fun relativizeUri (fromBase : Uri.t, target0 : Uri.t) : string =
    let
      val target = stripFragment target0
      val fc = Uri.components (stripFragment fromBase)
      val tc = Uri.components target
      val fullTarget = Uri.toString target
    in
      if #scheme fc <> #scheme tc orelse #authority fc <> #authority tc then
        fullTarget
      else
        let
          val (fRoot, fDirs, _) = splitDirFile (#path fc)
          val (tRoot, tDirs, tFile) = splitDirFile (#path tc)
        in
          if fRoot <> tRoot then fullTarget
          else
            let
              fun dropCommon (x :: xs, y :: ys) =
                    if x = y then dropCommon (xs, ys) else (x :: xs, y :: ys)
                | dropCommon pair = pair
              val (fRem, tRem) = dropCommon (fDirs, tDirs)
              val ups = List.tabulate (List.length fRem, fn _ => "..")
              val relParts = ups @ tRem @ [tFile]
              val relPath0 = String.concatWith "/" relParts
              val firstSegHasColon =
                case relParts of
                  first :: _ => containsChar (first, #":")
                | [] => false
              val relPath =
                if relPath0 = "" then "./"
                else if firstSegHasColon orelse String.isPrefix "/" relPath0 then
                  "./" ^ relPath0
                else relPath0
              val candidate =
                case #query tc of
                  NONE => relPath
                | SOME q => relPath ^ "?" ^ q
              val verifies =
                (let val r = Uri.parse (Uri.Rfc3987, candidate)
                 in Uri.toString (stripFragment (resolveUri (fromBase, r))) = fullTarget end)
                handle Uri.InvalidUri _ => false
            in
              if verifies then candidate else fullTarget
            end
        end
    end

  fun parseUriOpt (sOpt : string option) : Uri.t option =
    case sOpt of
      NONE => NONE
    | SOME s => (SOME (stripFragment (Uri.parse (Uri.Rfc3987, s))) handle Uri.InvalidUri _ => NONE)

  (* ---- Namespace and XML attribute helpers ---- *)

  type ns_map = (string option * string) list

  val emptyNsMap : ns_map = []

  fun lookupNs (ns : ns_map, prefOpt : string option) : string option =
    case List.find (fn (p, _) => p = prefOpt) ns of
      SOME (_, u) => SOME u
    | NONE => NONE

  fun bindNs (ns : ns_map, prefOpt : string option, uri : string) : ns_map =
    let val filtered = List.filter (fn (p, _) => p <> prefOpt) ns
    in
      if size uri = 0 then filtered
      else (prefOpt, uri) :: filtered
    end

  fun applyNsDecls (ns : ns_map, decls : XmlStream.ns_decl list) : ns_map =
    List.foldl (fn ({prefix, uri}, acc) => bindNs (acc, prefix, uri)) ns decls

  fun findXmlAttr (attrs : Xml.attribute list, loc : string) : string option =
    case List.find
           (fn {name, ...} =>
             (#uri name = SOME XmlName.xmlNamespace andalso #localName name = loc)
             orelse (#prefix name = NONE andalso #localName name = ("xml:" ^ loc)))
           attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun findPlainAttr (attrs : Xml.attribute list, loc : string) : string option =
    case List.find
           (fn {name, ...} => #uri name = NONE andalso #localName name = loc)
           attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun stepBase (parentBase : Uri.t option, attrs : Xml.attribute list) : Uri.t option =
    case findXmlAttr (attrs, "base") of
      NONE => parentBase
    | SOME raw =>
        (let val r = Uri.parse (Uri.Rfc3987, raw)
         in
           case parentBase of
             NONE => SOME (stripFragment r)
           | SOME b => SOME (stripFragment (resolveUri (b, r)))
         end
         handle Uri.InvalidUri _ => parentBase)

  fun stepLang (parentLang : string option, attrs : Xml.attribute list) : string option =
    case findXmlAttr (attrs, "lang") of
      NONE => parentLang
    | SOME "" => NONE
    | SOME v => SOME v

  fun setAttr (attrs : Xml.attribute list, newAttr : Xml.attribute) : Xml.attribute list =
    let
      fun replace ([], found, accRev) =
            if found then List.rev accRev else List.rev (newAttr :: accRev)
        | replace (a :: rest, found, accRev) =
            if XmlName.equalExpanded (#name a, #name newAttr) then
              replace (rest, true, newAttr :: accRev)
            else
              replace (rest, found, a :: accRev)
    in
      replace (attrs, false, [])
    end

  fun removeAttr (attrs : Xml.attribute list, uriOpt : string option, loc : string) : Xml.attribute list =
    List.filter
      (fn a => not (#uri (#name a) = uriOpt andalso #localName (#name a) = loc))
      attrs

  fun addNsDeclIfMissing (decls : XmlStream.ns_decl list, prefOpt : string option, uri : string) : XmlStream.ns_decl list =
    if List.exists (fn d => #prefix d = prefOpt) decls then decls
    else decls @ [{prefix = prefOpt, uri = uri}]

  fun upsertNsDecl (decls : XmlStream.ns_decl list, prefOpt : string option, uri : string) : XmlStream.ns_decl list =
    let
      fun replace ([], found, accRev) =
            if found then List.rev accRev
            else List.rev ({prefix = prefOpt, uri = uri} :: accRev)
        | replace (d :: rest, found, accRev) =
            if #prefix d = prefOpt then replace (rest, true, {prefix = prefOpt, uri = uri} :: accRev)
            else replace (rest, found, d :: accRev)
    in
      replace (decls, false, [])
    end

  fun coalesceNodes (nodes : Xml.node list) : Xml.node list =
    let
      fun flushText ([], outRev) = outRev
        | flushText (partsRev, outRev) =
            let val s = String.concat (List.rev partsRev)
            in if size s = 0 then outRev else Xml.Text s :: outRev end
      fun loop ([], textRev, outRev) = List.rev (flushText (textRev, outRev))
        | loop (Xml.Text t :: rest, textRev, outRev) =
            if size t = 0 then loop (rest, textRev, outRev)
            else loop (rest, t :: textRev, outRev)
        | loop (n :: rest, textRev, outRev) =
            loop (rest, [], n :: flushText (textRev, outRev))
    in
      loop (nodes, [], [])
    end

  (* ---- W3C XPointer Framework (shorthand, element(), xmlns(), custom schemes) ---- *)

  type located_node = {
    node : Xml.node,
    ancBase : Uri.t option,
    ancLang : string option,
    ancNs : ns_map
  }

  fun hasMatchingId (elem : Xml.element, target : string) : bool =
    List.exists
      (fn {name, value, attrType, ...} =>
        value = target
        andalso (attrType = XmlDtd.Id
                 orelse (#uri name = SOME XmlName.xmlNamespace andalso #localName name = "id")
                 orelse (#prefix name = NONE andalso #localName name = "xml:id")))
      (#attributes elem)

  fun findElemByPredWithCtx (doc : Xml.document, pred : Xml.element -> bool) : located_node option =
    let
      val docBase = parseUriOpt (#baseUri doc)
      fun pushChildren (children, curBase, curLang, curNs, work) =
        List.foldl
          (fn (Xml.Element ch, acc) => (ch, curBase, curLang, curNs) :: acc
            | (_, acc) => acc)
          work (List.rev children)
      fun loop [] = NONE
        | loop ((el, ancBase, ancLang, ancNs) :: rest) =
            if pred el then
              SOME {node = Xml.Element el, ancBase = ancBase, ancLang = ancLang, ancNs = ancNs}
            else
              let
                val curBase = stepBase (ancBase, #attributes el)
                val curLang = stepLang (ancLang, #attributes el)
                val curNs = applyNsDecls (ancNs, #namespaces el)
              in
                loop (pushChildren (#children el, curBase, curLang, curNs, rest))
              end
    in
      loop [(#root doc, docBase, NONE, emptyNsMap)]
    end

  fun findElemByIdWithCtx (doc : Xml.document, target : string) : located_node option =
    findElemByPredWithCtx (doc, fn el => hasMatchingId (el, target))

  fun nthChildElement (el : Xml.element, idx1 : int) : Xml.element option =
    let
      fun loop ([], _) = NONE
        | loop (Xml.Element ch :: rest, k) =
            if k = idx1 then SOME ch else loop (rest, k + 1)
        | loop (_ :: rest, k) = loop (rest, k)
    in
      loop (#children el, 1)
    end

  fun parsePositiveInt (s : string) : int option =
    let val n = size s
    in
      if n = 0 then NONE
      else
        let val c0 = String.sub (s, 0)
        in
          if c0 < #"1" orelse c0 > #"9" then NONE
          else
            let
              fun loop (i, acc) =
                if i >= n then SOME acc
                else
                  let val c = String.sub (s, i)
                  in
                    if c >= #"0" andalso c <= #"9" then
                      let val d = Char.ord c - Char.ord #"0"
                      in loop (i + 1, acc * 10 + d) end
                    else NONE
                  end
            in
              loop (0, 0) handle Overflow => NONE
            end
        end
    end

  fun parseChildSeq (s : string) : int list option =
    if size s = 0 then SOME []
    else if String.sub (s, 0) <> #"/" then NONE
    else
      let
        val segs = String.fields (fn c => c = #"/") (String.extract (s, 1, NONE))
        fun parseAll ([], accRev) = SOME (List.rev accRev)
          | parseAll (seg :: rest, accRev) =
              case parsePositiveInt seg of
                SOME k => parseAll (rest, k :: accRev)
              | NONE => NONE
      in
        parseAll (segs, [])
      end

  fun evalElementScheme (doc : Xml.document, data : string) : located_node option =
    let
      val n = size data
      fun findSlash i =
        if i >= n then NONE
        else if String.sub (data, i) = #"/" then SOME i
        else findSlash (i + 1)
      fun walkSteps (loc : located_node, []) = SOME loc
        | walkSteps (loc : located_node, step :: rest) =
            (case #node loc of
               Xml.Element el =>
                 let
                   val curBase = stepBase (#ancBase loc, #attributes el)
                   val curLang = stepLang (#ancLang loc, #attributes el)
                   val curNs = applyNsDecls (#ancNs loc, #namespaces el)
                 in
                   case nthChildElement (el, step) of
                     NONE => NONE
                   | SOME ch =>
                       walkSteps ({node = Xml.Element ch, ancBase = curBase, ancLang = curLang, ancNs = curNs}, rest)
                 end
             | _ => NONE)
    in
      if n = 0 then NONE
      else if String.sub (data, 0) = #"/" then
        case parseChildSeq data of
          SOME (1 :: rest) =>
            walkSteps ({node = Xml.Element (#root doc), ancBase = parseUriOpt (#baseUri doc), ancLang = NONE, ancNs = emptyNsMap}, rest)
        | _ => NONE
      else
        let
          val (idPart, seqPart) =
            case findSlash 0 of
              NONE => (data, "")
            | SOME idx => (String.substring (data, 0, idx), String.extract (data, idx, NONE))
        in
          if not (XmlName.isNCName idPart) then NONE
          else
            case (findElemByIdWithCtx (doc, idPart), parseChildSeq seqPart) of
              (SOME startLoc, SOME steps) => walkSteps (startLoc, steps)
            | _ => NONE
        end
    end

  fun trimRightXmlSpace (s : string) : string =
    let
      fun go j =
        if j > 0 andalso isXmlSpaceChar (String.sub (s, j - 1)) then go (j - 1) else j
    in
      String.substring (s, 0, go (size s))
    end

  fun trimLeftXmlSpace (s : string) : string =
    let
      val n = size s
      fun go i =
        if i < n andalso isXmlSpaceChar (String.sub (s, i)) then go (i + 1) else i
      val lo = go 0
    in
      String.extract (s, lo, NONE)
    end

  fun parseXmlnsSchemeData (data : string) : (string * string) option =
    let
      val n = size data
      fun findEq i =
        if i >= n then NONE
        else if String.sub (data, i) = #"=" then SOME i
        else findEq (i + 1)
    in
      case findEq 0 of
        NONE => NONE
      | SOME idx =>
          let
            val prefix = trimRightXmlSpace (String.substring (data, 0, idx))
            val nsUri = trimLeftXmlSpace (String.extract (data, idx + 1, NONE))
          in
            if not (XmlName.isNCName prefix) then NONE
            else if prefix = "xml" orelse prefix = "xmlns" then NONE
            else if nsUri = XmlName.xmlNamespace orelse nsUri = XmlName.xmlnsNamespace then NONE
            else if size nsUri = 0 then NONE
            else SOME (prefix, nsUri)
          end
    end

  type pointer_part = {
    prefix : string option,
    localName : string,
    data : string
  }

  (* Parse W3C XPointer Framework SchemeBased ::= PointerPart (S? PointerPart)* *)
  fun parseSchemeParts (ptr : string) : pointer_part list =
    let
      val n = size ptr
      fun skipSpace i =
        if i < n andalso isXmlSpaceChar (String.sub (ptr, i)) then skipSpace (i + 1) else i

      fun readSchemeName i =
        let
          fun findParen j =
            if j >= n then fail ("XPTR-SYNTAX", "expected '(' after XPointer scheme name", NONE)
            else if String.sub (ptr, j) = #"(" then j
            else findParen (j + 1)
          val j = findParen i
          val rawName = String.substring (ptr, i, j - i)
        in
          case XmlName.splitQName rawName of
            NONE => fail ("XPTR-SYNTAX", "invalid XPointer scheme name \"" ^ rawName ^ "\"", NONE)
          | SOME (pOpt, loc) => (pOpt, loc, j + 1)
        end

      fun readSchemeData (i, depth, accRev) =
        if i >= n then
          fail ("XPTR-SYNTAX", "unterminated '(' in XPointer scheme data", NONE)
        else
          let val c = String.sub (ptr, i)
          in
            if c = #"^" then
              if i + 1 >= n then
                fail ("XPTR-SYNTAX", "dangling '^' escape in XPointer scheme data", NONE)
              else
                let val nxt = String.sub (ptr, i + 1)
                in
                  if nxt = #"(" orelse nxt = #")" orelse nxt = #"^" then
                    readSchemeData (i + 2, depth, nxt :: accRev)
                  else
                    fail ("XPTR-SYNTAX", "invalid '^" ^ String.str nxt ^ "' escape in XPointer scheme data", NONE)
                end
            else if c = #"(" then
              readSchemeData (i + 1, depth + 1, c :: accRev)
            else if c = #")" then
              if depth = 1 then
                (String.implode (List.rev accRev), i + 1)
              else
                readSchemeData (i + 1, depth - 1, c :: accRev)
            else
              readSchemeData (i + 1, depth, c :: accRev)
          end

      fun loop (i, accRev) =
        if i >= n then
          if null accRev then
            fail ("XPTR-SYNTAX", "empty XPointer expression", NONE)
          else List.rev accRev
        else
          let
            val (pOpt, loc, afterParen) = readSchemeName i
            val (data, nextI) = readSchemeData (afterParen, 1, [])
            val part : pointer_part = {prefix = pOpt, localName = loc, data = data}
            val afterSp = skipSpace nextI
          in
            if afterSp >= n then
              if nextI < n then
                fail ("XPTR-SYNTAX", "trailing whitespace after XPointer pointer part", NONE)
              else List.rev (part :: accRev)
            else
              loop (afterSp, part :: accRev)
          end
    in
      if n = 0 then fail ("XPTR-SYNTAX", "empty XPointer expression", NONE)
      else loop (0, [])
    end

  fun lookupBinding (bindings : (string * string) list, p : string) : string option =
    case List.find (fn (k, _) => k = p) bindings of
      SOME (_, u) => SOME u
    | NONE => NONE

  fun updateBinding (bindings : (string * string) list, p : string, u : string) : (string * string) list =
    (p, u) :: List.filter (fn (k, _) => k <> p) bindings

  fun findSchemeHandler (handlers : scheme_handler list, nsBindings : (string * string) list, part : pointer_part) : scheme_handler option =
    case #prefix part of
      NONE =>
        List.find (fn h => #scheme h = #localName part) handlers
    | SOME p =>
        (case lookupBinding (nsBindings, p) of
           NONE => NONE
         | SOME nsUri =>
             let
               val clark = "{" ^ nsUri ^ "}" ^ #localName part
               val hashKey = nsUri ^ "#" ^ #localName part
               val qn = p ^ ":" ^ #localName part
             in
               List.find
                 (fn h => #scheme h = clark orelse #scheme h = hashKey orelse #scheme h = qn)
                 handlers
             end)

  fun evaluateXPointerLocated (handlers : scheme_handler list, doc : Xml.document, ptr : string) : located_node list =
    if XmlName.isNCName ptr then
      case findElemByIdWithCtx (doc, ptr) of
        SOME loc => [loc]
      | NONE => []
    else
      let
        val parts = parseSchemeParts ptr
        val docBase = parseUriOpt (#baseUri doc)
        fun evalParts ([], _) = []
          | evalParts (part :: rest, nsBindings) =
              if #prefix part = NONE andalso #localName part = "xmlns" then
                let
                  val ns' =
                    case parseXmlnsSchemeData (#data part) of
                      SOME (p, u) => updateBinding (nsBindings, p, u)
                    | NONE => nsBindings
                in
                  evalParts (rest, ns')
                end
              else
                (case findSchemeHandler (handlers, nsBindings, part) of
                   SOME h =>
                     let val nodes = (#select h) (doc, nsBindings, #data part)
                     in
                       if null nodes then evalParts (rest, nsBindings)
                       else
                         List.map
                           (fn nd =>
                             case nd of
                               Xml.Element targetEl =>
                                 (case findElemByPredWithCtx (doc, fn e => e = targetEl) of
                                    SOME loc => loc
                                  | NONE => {node = nd, ancBase = docBase, ancLang = NONE, ancNs = emptyNsMap})
                             | _ => {node = nd, ancBase = docBase, ancLang = NONE, ancNs = emptyNsMap})
                           nodes
                     end
                 | NONE =>
                     if #prefix part = NONE andalso #localName part = "element" then
                       (case evalElementScheme (doc, #data part) of
                          SOME loc => [loc]
                        | NONE => evalParts (rest, nsBindings))
                     else
                       evalParts (rest, nsBindings))
      in
        evalParts (parts, [("xml", XmlName.xmlNamespace)])
      end

  fun evaluateXPointer (handlers : scheme_handler list) (doc : Xml.document, ptr : string) : Xml.node list =
    List.map #node (evaluateXPointerLocated (handlers, doc, ptr))

  (* ---- RFC 5147 text/plain fragment identifier support (XInclude 1.1) ---- *)

  fun parseNonNegInt (s : string) : int option =
    let val n = size s
    in
      if n = 0 then NONE
      else
        let
          fun loop (i, acc) =
            if i >= n then SOME acc
            else
              let val c = String.sub (s, i)
              in
                if c >= #"0" andalso c <= #"9" then
                  loop (i + 1, acc * 10 + (Char.ord c - Char.ord #"0"))
                else NONE
              end
        in
          loop (0, 0) handle Overflow => NONE
        end
    end

  fun parseRfc5147Range (spec : string) : (int option * int option) option =
    let
      val n = size spec
      fun findComma i =
        if i >= n then NONE
        else if String.sub (spec, i) = #"," then SOME i
        else findComma (i + 1)
    in
      case findComma 0 of
        NONE =>
          (case parseNonNegInt spec of
             SOME a => SOME (SOME a, SOME a)
           | NONE => NONE)
      | SOME idx =>
          let
            val loStr = String.substring (spec, 0, idx)
            val hiStr = String.extract (spec, idx + 1, NONE)
            val loOpt = if loStr = "" then SOME NONE else Option.map SOME (parseNonNegInt loStr)
            val hiOpt = if hiStr = "" then SOME NONE else Option.map SOME (parseNonNegInt hiStr)
          in
            case (loOpt, hiOpt) of
              (SOME lo, SOME hi) =>
                if lo = NONE andalso hi = NONE then NONE
                else
                  (case (lo, hi) of
                     (SOME a, SOME b) => if a <= b then SOME (lo, hi) else NONE
                   | _ => SOME (lo, hi))
            | _ => NONE
          end
    end

  fun splitLinesKeepingEndings (s : string) : string list =
    let
      val n = size s
      fun loop (i, start, accRev) =
        if i >= n then
          let val tail = if start < n then String.substring (s, start, n - start) :: accRev else accRev
          in List.rev tail end
        else
          let val c = String.sub (s, i)
          in
            if c = #"\n" then
              loop (i + 1, i + 1, String.substring (s, start, i - start + 1) :: accRev)
            else if c = #"\r" then
              if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then
                loop (i + 2, i + 2, String.substring (s, start, i - start + 2) :: accRev)
              else
                loop (i + 1, i + 1, String.substring (s, start, i - start + 1) :: accRev)
            else
              loop (i + 1, start, accRev)
          end
    in
      loop (0, 0, [])
    end

  fun sliceUtf8Chars (s : string, loOpt : int option, hiOpt : int option) : string =
    let
      val n = size s
      val lo = case loOpt of SOME a => a | NONE => 0
      fun findBytePos (byteI, charI, target) =
        if charI >= target orelse byteI >= n then byteI
        else
          case Utf8.decode (s, byteI) of
            NONE => byteI
          | SOME (_, len) => findBytePos (byteI + len, charI + 1, target)
      val startB = findBytePos (0, 0, lo)
      val endB =
        case hiOpt of
          NONE => n
        | SOME b => findBytePos (startB, lo, b)
    in
      if startB >= endB then "" else String.substring (s, startB, endB - startB)
    end

  fun applyTextFragid (text : string, fragid : string) : string =
    let
      val mainPart =
        case String.fields (fn c => c = #";") fragid of
          p :: _ => p
        | [] => fragid
    in
      if String.isPrefix "char=" mainPart then
        (case parseRfc5147Range (String.extract (mainPart, 5, NONE)) of
           SOME (lo, hi) => sliceUtf8Chars (text, lo, hi)
         | NONE => text)
      else if String.isPrefix "line=" mainPart then
        (case parseRfc5147Range (String.extract (mainPart, 5, NONE)) of
           SOME (loOpt, hiOpt) =>
             let
               val lines = splitLinesKeepingEndings text
               val lo = case loOpt of SOME a => a | NONE => 0
               val hi = case hiOpt of SOME b => b | NONE => List.length lines
               fun collect (_, [], accRev) = String.concat (List.rev accRev)
                 | collect (idx, l :: ls, accRev) =
                     if idx >= hi then String.concat (List.rev accRev)
                     else if idx >= lo then collect (idx + 1, ls, l :: accRev)
                     else collect (idx + 1, ls, accRev)
             in
               collect (0, lines, [])
             end
         | NONE => text)
      else
        text
    end

  (* ---- XInclude parse mode and media type classification ---- *)

  datatype parse_mode = ParseXml | ParseText of string option

  fun extractCharsetParam (params : string list) : string option =
    let
      fun check [] = NONE
        | check (p :: rest) =
            let val t = trimXmlSpace p
            in
              if String.isPrefix "charset=" (lowerAscii t) then
                let
                  val raw = trimXmlSpace (String.extract (t, 8, NONE))
                  val unq =
                    if size raw >= 2 andalso String.sub (raw, 0) = #"\""
                       andalso String.sub (raw, size raw - 1) = #"\""
                    then String.substring (raw, 1, size raw - 2)
                    else raw
                in
                  if size unq > 0 then SOME unq else check rest
                end
              else check rest
            end
    in
      check params
    end

  fun isMimeTokenChar (c : char) : bool =
    let val b = Char.ord c
    in
      b > 0x20 andalso b <= 0x7E
      andalso c <> #"(" andalso c <> #")" andalso c <> #"<" andalso c <> #">"
      andalso c <> #"@" andalso c <> #"," andalso c <> #";" andalso c <> #":"
      andalso c <> #"\\" andalso c <> #"\"" andalso c <> #"/" andalso c <> #"["
      andalso c <> #"]" andalso c <> #"?" andalso c <> #"="
    end

  fun isValidMimeToken (s : string) : bool =
    let
      val n = size s
      fun loop i =
        if i >= n then true
        else isMimeTokenChar (String.sub (s, i)) andalso loop (i + 1)
    in
      n > 0 andalso loop 0
    end

  fun classifyParseAttr (parseOpt : string option, uriOpt : string option) : parse_mode =
    case parseOpt of
      NONE => ParseXml
    | SOME raw =>
        if raw = "xml" then ParseXml
        else if raw = "text" then ParseText NONE
        else
          let
            val parts = String.fields (fn c => c = #";") raw
            val media =
              case parts of
                m :: _ => lowerAscii (trimXmlSpace m)
              | [] => ""
            val params =
              case parts of
                _ :: ps => ps
              | [] => []
            val slashParts = String.fields (fn c => c = #"/") media
          in
            case slashParts of
              [typ, sub] =>
                if not (isValidMimeToken typ andalso isValidMimeToken sub) then
                  fail ("XI-BAD-PARSE", "unsupported xi:include parse value \"" ^ raw ^ "\"", uriOpt)
                else if (typ = "application" andalso sub = "xml")
                        orelse (typ = "text" andalso sub = "xml")
                        orelse (size sub > 4 andalso String.isSuffix "+xml" sub) then
                  ParseXml
                else if typ = "text" then
                  ParseText (extractCharsetParam params)
                else
                  fail ("XI-BAD-PARSE", "unsupported xi:include parse value \"" ^ raw ^ "\"", uriOpt)
            | _ =>
                fail ("XI-BAD-PARSE", "unsupported xi:include parse value \"" ^ raw ^ "\"", uriOpt)
          end

  (* ---- XInclude element predicates and static syntax validation ---- *)

  fun isXiElem (el : Xml.element, loc : string) : bool =
    #uri (#name el) = SOME xincludeNamespace andalso #localName (#name el) = loc

  fun isAnyXiElem (el : Xml.element) : bool =
    #uri (#name el) = SOME xincludeNamespace

  type parsed_include = {
    href : string option,
    parse : parse_mode,
    fragid : string option,
    xpointer : string option,
    encoding : string option,
    accept : string option,
    acceptLang : string option,
    setXmlId : string option,
    fallback : Xml.element option
  }

  fun validateNoMisplacedFallback (rootEl : Xml.element) : unit =
    let
      fun pushChs (chs, work) =
        List.foldl
          (fn (Xml.Element ch, acc) => ch :: acc
            | (_, acc) => acc)
          work (List.rev chs)
      fun loop [] = ()
        | loop (el :: rest) =
            if isXiElem (el, "fallback") then
              fail ("XI-MISPLACED-FALLBACK", "xi:fallback must be a direct child of xi:include", NONE)
            else
              loop (pushChs (#children el, rest))
    in
      loop [rootEl]
    end

  fun validateIncludeSingle (el : Xml.element) : parsed_include =
    let
      val attrs = #attributes el
      val hrefOpt = findPlainAttr (attrs, "href")
      val parseOpt = findPlainAttr (attrs, "parse")
      val xptrOpt = findPlainAttr (attrs, "xpointer")
      val fragOpt = findPlainAttr (attrs, "fragid")
      val encOpt = findPlainAttr (attrs, "encoding")
      val accOpt = findPlainAttr (attrs, "accept")
      val accLangOpt = findPlainAttr (attrs, "accept-language")
      val setIdOpt = findPlainAttr (attrs, "set-xml-id")

      val () =
        case hrefOpt of
          SOME h =>
            if containsChar (h, #"#") then
              fail ("XI-HREF-FRAGMENT", "xi:include href must not contain a fragment identifier '#'", SOME h)
            else ()
        | NONE => ()

      val mode = classifyParseAttr (parseOpt, hrefOpt)

      val () =
        case mode of
          ParseText _ =>
            (if isSome xptrOpt then
               fail ("XI-XPOINTER-ON-TEXT", "xpointer attribute is forbidden when parse is text", hrefOpt)
             else ();
             if not (isSome hrefOpt) then
               fail ("XI-MISSING-HREF", "href attribute is required when parse is text", NONE)
             else ())
        | ParseXml =>
            if not (isSome hrefOpt) andalso not (isSome xptrOpt) andalso not (isSome fragOpt) then
              fail ("XI-MISSING-HREF", "xi:include requires href, xpointer, or fragid", NONE)
            else ()

      val () =
        case accOpt of
          SOME a =>
            if isPrintableAscii a then ()
            else fail ("XI-BAD-ACCEPT", "xi:include accept contains invalid characters outside #x20-#x7E", hrefOpt)
        | NONE => ()
      val () =
        case accLangOpt of
          SOME a =>
            if isPrintableAscii a then ()
            else fail ("XI-BAD-ACCEPT", "xi:include accept-language contains invalid characters outside #x20-#x7E", hrefOpt)
        | NONE => ()

      val fbRef = ref (NONE : Xml.element option)
      fun checkChild (Xml.Element ch) =
            if isXiElem (ch, "fallback") then
              (case !fbRef of
                 NONE => fbRef := SOME ch
               | SOME _ =>
                   fail ("XI-MULTIPLE-FALLBACK", "xi:include may contain at most one xi:fallback child", hrefOpt))
            else if isAnyXiElem ch then
              fail ("XI-BAD-CHILD",
                    "xi:include cannot contain xi:" ^ #localName (#name ch) ^ " as a direct child",
                    hrefOpt)
            else
              validateNoMisplacedFallback ch
        | checkChild _ = ()

      val () = List.app checkChild (#children el)
    in
      {href = hrefOpt, parse = mode, fragid = fragOpt, xpointer = xptrOpt,
       encoding = encOpt, accept = accOpt, acceptLang = accLangOpt,
       setXmlId = setIdOpt, fallback = !fbRef}
    end

  fun validateIncludeAttrsAndChildren (rootInc : Xml.element) : parsed_include =
    let
      val parsed = validateIncludeSingle rootInc
      fun pushChs (chs, work) =
        List.foldl
          (fn (Xml.Element ch, acc) => ch :: acc
            | (_, acc) => acc)
          work (List.rev chs)
      fun validateSubtreeWork [] = ()
        | validateSubtreeWork (el :: rest) =
            if isXiElem (el, "include") then
              let val subParsed = validateIncludeSingle el
              in
                case #fallback subParsed of
                  SOME fb => validateSubtreeWork (pushChs (#children fb, rest))
                | NONE => validateSubtreeWork rest
              end
            else if isXiElem (el, "fallback") then
              fail ("XI-MISPLACED-FALLBACK", "xi:fallback must be a direct child of xi:include", NONE)
            else
              validateSubtreeWork (pushChs (#children el, rest))
      val () =
        case #fallback parsed of
          SOME fb => validateSubtreeWork (pushChs (#children fb, []))
        | NONE => ()
    in
      parsed
    end

  (* ---- Text decoding with BOM sniffing & encoding fallback ---- *)

  datatype 'a res_outcome = ResOk of 'a | ResErr of string

  fun decodeTextBytes (bytes : Word8Vector.vector,
                       transportEnc : Encoding.scheme option,
                       attrEncName : string option,
                       mediaCharset : string option) : string res_outcome =
    let
      val fullSlice = Word8VectorSlice.full bytes
      fun dropLeading (k : int) : Word8Vector.vector =
        Word8VectorSlice.vector (Word8VectorSlice.subslice (fullSlice, k, NONE))
      val chosen : (Encoding.scheme * Word8Vector.vector) res_outcome =
        case transportEnc of
          SOME Encoding.Utf8 =>
            (case Encoding.sniffBom fullSlice of
               SOME (Encoding.BomUtf8, 3) => ResOk (Encoding.Utf8, dropLeading 3)
             | _ => ResOk (Encoding.Utf8, bytes))
        | SOME enc => ResOk (enc, bytes)
        | NONE =>
            (case Encoding.sniffBom fullSlice of
               SOME (Encoding.BomUtf8, 3) => ResOk (Encoding.Utf8, dropLeading 3)
             | SOME (Encoding.BomUtf16BE, 2) => ResOk (Encoding.Utf16BE, dropLeading 2)
             | SOME (Encoding.BomUtf16LE, 2) => ResOk (Encoding.Utf16LE, dropLeading 2)
             | SOME (Encoding.BomUtf32BE, 4) => ResOk (Encoding.Utf32BE, dropLeading 4)
             | SOME (Encoding.BomUtf32LE, 4) => ResOk (Encoding.Utf32LE, dropLeading 4)
             | _ =>
                 let
                   val nameOpt =
                     case attrEncName of
                       SOME s => SOME s
                     | NONE => mediaCharset
                 in
                   case nameOpt of
                     NONE => ResOk (Encoding.Utf8, bytes)
                   | SOME nm =>
                       (case Encoding.fromName nm of
                          SOME enc => ResOk (enc, bytes)
                        | NONE => ResErr ("unsupported text encoding \"" ^ nm ^ "\""))
                 end)
    in
      case chosen of
        ResErr m => ResErr m
      | ResOk (enc, payload) =>
          (ResOk (Encoding.decodeBytes (enc, payload))
           handle Encoding.EncodingError e => ResErr (#message e))
    end

  (* ---- Infoset fixups on top-level included elements ---- *)

  fun applyNamespaceFixup (el : Xml.element, ancNs : ns_map, parentNs : ns_map) : Xml.element =
    let
      val effNs = applyNsDecls (ancNs, #namespaces el)
      val decls0 = #namespaces el
      (* Ensure every in-scope binding from ancNs/el that differs from parentNs is declared on el *)
      val decls1 =
        List.foldl
          (fn ((prefOpt, uri), acc) =>
            if lookupNs (parentNs, prefOpt) = SOME uri then acc
            else addNsDeclIfMissing (acc, prefOpt, uri))
          decls0 effNs
      (* If parentNs has a default namespace, but el has NO default namespace, undeclare xmlns="" *)
      val decls2 =
        case (lookupNs (parentNs, NONE), lookupNs (effNs, NONE)) of
          (SOME _, NONE) => addNsDeclIfMissing (decls1, NONE, "")
        | _ => decls1
    in
      {name = #name el, namespaces = decls2, attributes = #attributes el, children = #children el}
    end

  fun freshPrefix (ns : ns_map, basePref : string) : string =
    let
      fun tryN k =
        let val cand = basePref ^ "_" ^ Int.toString k
        in
          case lookupNs (ns, SOME cand) of
            NONE => cand
          | SOME _ => tryN (k + 1)
        end
    in
      tryN 1
    end

  fun applyXInclude11AttrCopying (el : Xml.element, incAttrs : Xml.attribute list, setXmlIdOpt : string option, parentNs : ns_map) : Xml.element =
    let
      (* 1. Apply set-xml-id (XInclude 1.1 section 4.5) *)
      val attrs1 =
        case setXmlIdOpt of
          NONE => #attributes el
        | SOME "" =>
            removeAttr (#attributes el, SOME XmlName.xmlNamespace, "id")
        | SOME newId =>
            setAttr (#attributes el, {
              name = {uri = SOME XmlName.xmlNamespace, localName = "id", prefix = SOME "xml"},
              value = newId,
              attrType = XmlDtd.Id,
              specified = true
            })

      (* 2. Copy local-attributes and non-XI/non-XML/non-XMLNS qualified attributes (XInclude 1.1 section 4.3) *)
      val curNsRef = ref (applyNsDecls (parentNs, #namespaces el))
      val declsRef = ref (#namespaces el)

      fun copyOne (a : Xml.attribute, accAttrs : Xml.attribute list) : Xml.attribute list =
        case #uri (#name a) of
          NONE => accAttrs
        | SOME u =>
            if u = xincludeNamespace orelse u = XmlName.xmlNamespace orelse u = XmlName.xmlnsNamespace then
              accAttrs
            else if u = localAttrNamespace then
              setAttr (accAttrs, {
                name = {uri = NONE, localName = #localName (#name a), prefix = NONE},
                value = #value a,
                attrType = #attrType a,
                specified = true
              })
            else
              let
                val wantPref =
                  case #prefix (#name a) of
                    SOME p => p
                  | NONE => "ns"
                val usePref =
                  case lookupNs (!curNsRef, SOME wantPref) of
                    SOME existing =>
                      if existing = u then wantPref
                      else
                        let val fp = freshPrefix (!curNsRef, wantPref)
                        in
                          curNsRef := bindNs (!curNsRef, SOME fp, u);
                          declsRef := upsertNsDecl (!declsRef, SOME fp, u);
                          fp
                        end
                  | NONE =>
                      (curNsRef := bindNs (!curNsRef, SOME wantPref, u);
                       declsRef := upsertNsDecl (!declsRef, SOME wantPref, u);
                       wantPref)
              in
                setAttr (accAttrs, {
                  name = {uri = SOME u, localName = #localName (#name a), prefix = SOME usePref},
                  value = #value a,
                  attrType = #attrType a,
                  specified = true
                })
              end

      val attrs2 = List.foldl copyOne attrs1 incAttrs
    in
      {name = #name el, namespaces = !declsRef, attributes = attrs2, children = #children el}
    end

  fun applyBaseFixup (el : Xml.element, ancBase : Uri.t option, parentBase : Uri.t option) : Xml.element =
    let
      val rawAttrOpt = findXmlAttr (#attributes el, "base")
      val elemBase = stepBase (ancBase, #attributes el)
      val xmlBaseQName : XmlName.qname = {
        uri = SOME XmlName.xmlNamespace,
        localName = "base",
        prefix = SOME "xml"
      }
      fun setXmlBase v =
        {name = #name el,
         namespaces = #namespaces el,
         attributes = setAttr (#attributes el, {
           name = xmlBaseQName,
           value = v,
           attrType = XmlDtd.CData,
           specified = true
         }),
         children = #children el}
      fun removeXmlBase () =
        {name = #name el,
         namespaces = #namespaces el,
         attributes = removeAttr (#attributes el, SOME XmlName.xmlNamespace, "base"),
         children = #children el}
    in
      case elemBase of
        NONE => el
      | SOME eb =>
          if sameBaseUri (parentBase, SOME eb) then
            case rawAttrOpt of
              NONE => el
            | SOME raw =>
                (* Keep explicit xml:base if it still resolves to eb under parentBase; else remove stale relative base *)
                let
                  val stillValid =
                    (let val r = Uri.parse (Uri.Rfc3987, raw)
                     in
                       case parentBase of
                         NONE => Uri.toString (stripFragment r) = Uri.toString (stripFragment eb)
                       | SOME pb => sameBaseUri (SOME (resolveUri (pb, r)), SOME eb)
                     end)
                    handle Uri.InvalidUri _ => false
                in
                  if stillValid then el else removeXmlBase ()
                end
          else
            let
              val keepRaw =
                case rawAttrOpt of
                  NONE => false
                | SOME raw =>
                    (let val r = Uri.parse (Uri.Rfc3987, raw)
                     in
                       case parentBase of
                         NONE => Uri.toString (stripFragment r) = Uri.toString (stripFragment eb)
                       | SOME pb => sameBaseUri (SOME (resolveUri (pb, r)), SOME eb)
                     end)
                    handle Uri.InvalidUri _ => false
            in
              if keepRaw then el
              else
                let
                  val newVal =
                    case parentBase of
                      NONE => Uri.toString (stripFragment eb)
                    | SOME pb => relativizeUri (pb, eb)
                in
                  setXmlBase newVal
                end
            end
    end

  fun applyLangFixup (el : Xml.element, ancLang : string option, parentLang : string option) : Xml.element =
    let
      val rawLangOpt = findXmlAttr (#attributes el, "lang")
      val elemLang = stepLang (ancLang, #attributes el)
    in
      case rawLangOpt of
        SOME _ => el
      | NONE =>
          if Option.map lowerAscii elemLang = Option.map lowerAscii parentLang then el
          else
            let
              val v = case elemLang of SOME l => l | NONE => ""
              val attr : Xml.attribute = {
                name = {uri = SOME XmlName.xmlNamespace, localName = "lang", prefix = SOME "xml"},
                value = v,
                attrType = XmlDtd.CData,
                specified = true
              }
            in
              {name = #name el,
               namespaces = #namespaces el,
               attributes = setAttr (#attributes el, attr),
               children = #children el}
            end
    end

  (* ---- XInclude processor with cumulative expansion budgets ---- *)

  type proc_budget = {
    nodesUsed : int ref,
    bytesUsed : int ref
  }

  type proc_ctx = {
    cfg : config,
    rootVersion : XmlName.version,
    curDoc : Xml.document,
    curDocKey : string,
    activeStack : (string * string option) list,
    depth : int,
    budget : proc_budget
  }

  fun checkDepth (cfg : config, nextDepth : int, uriOpt : string option) : unit =
    case #maxDepth cfg of
      NONE => ()
    | SOME cap =>
        if cap < 0 orelse nextDepth > cap then
          fail ("XI-MAX-DEPTH",
                "maximum XInclude nesting depth (" ^ Int.toString cap ^ ") exceeded",
                uriOpt)
        else ()

  fun chargeNodes (ctx : proc_ctx, delta : int, uriOpt : string option) : unit =
    case #maxNodes (#cfg ctx) of
      NONE => ()
    | SOME cap =>
        let
          val usedRef = #nodesUsed (#budget ctx)
          val used = !usedRef
        in
          if cap < 0 orelse delta > cap - used then
            fail ("XI-LIMIT-EXCEEDED",
                  "maximum XInclude expanded node budget (" ^ Int.toString cap ^ ") exceeded",
                  uriOpt)
          else
            usedRef := used + delta
        end

  fun chargeBytes (ctx : proc_ctx, delta : int, uriOpt : string option) : unit =
    if delta <= 0 then ()
    else
      case #maxExpandedBytes (#cfg ctx) of
        NONE => ()
      | SOME cap =>
          let
            val usedRef = #bytesUsed (#budget ctx)
            val used = !usedRef
          in
            if cap < 0 orelse delta > cap - used then
              fail ("XI-LIMIT-EXCEEDED",
                    "maximum XInclude expanded byte budget (" ^ Int.toString cap ^ ") exceeded",
                    uriOpt)
            else
              usedRef := used + delta
          end

  fun elemHeaderBytes (el : Xml.element) : int =
    let
      val nameBytes = size (#localName (#name el))
      val attrBytes =
        List.foldl
          (fn (a, acc) => acc + size (#localName (#name a)) + size (#value a))
          0 (#attributes el)
    in
      nameBytes + attrBytes
    end

  fun leafNodeBytes (nd : Xml.node) : int =
    case nd of
      Xml.Text t => size t
    | Xml.Comment c => size c
    | Xml.PI {target, data} => size target + size data
    | Xml.UnexpandedEntity s => size s
    | Xml.Element _ => 0

  fun isLoopActive (stack : (string * string option) list, targetKey : string, ptrOpt : string option) : bool =
    case ptrOpt of
      NONE => List.exists (fn (u, _) => u = targetKey) stack
    | SOME _ => List.exists (fn e => e = (targetKey, ptrOpt)) stack

  fun prologItemToNode (p : Xml.prolog_item) : Xml.node =
    case p of
      Xml.PrologComment s => Xml.Comment s
    | Xml.PrologPI pi => Xml.PI pi

  type elem_frame = {
    elem : Xml.element,
    parentBase : Uri.t option,
    parentLang : string option,
    parentNs : ns_map,
    remaining : Xml.node list,
    doneRev : Xml.node list
  }

  fun processNodes (ctx : proc_ctx,
                    initNodes : Xml.node list,
                    topBase : Uri.t option,
                    topLang : string option,
                    topNs : ns_map) : Xml.node list =
    let
      fun step (stack : elem_frame list,
                curBase : Uri.t option,
                curLang : string option,
                curNs : ns_map,
                remaining : Xml.node list,
                doneRev : Xml.node list) : Xml.node list =
        case remaining of
          [] =>
            (case stack of
               [] => coalesceNodes (List.rev doneRev)
             | f :: parentStack =>
                 let
                   val rebuilt = Xml.Element {
                     name = #name (#elem f),
                     namespaces = #namespaces (#elem f),
                     attributes = #attributes (#elem f),
                     children = coalesceNodes (List.rev doneRev)
                   }
                 in
                   step (parentStack, #parentBase f, #parentLang f, #parentNs f,
                         #remaining f, rebuilt :: (#doneRev f))
                 end)
        | nd :: more =>
            (case nd of
               Xml.Element ch =>
                 if isXiElem (ch, "fallback") then
                   fail ("XI-MISPLACED-FALLBACK", "xi:fallback must be a direct child of xi:include", NONE)
                 else if isXiElem (ch, "include") then
                   let
                     val expanded = processInclude (ctx, ch, curBase, curLang, curNs)
                   in
                     step (stack, curBase, curLang, curNs, more, List.revAppend (expanded, doneRev))
                   end
                 else
                   let
                     val () = chargeNodes (ctx, 1, NONE)
                     val () = chargeBytes (ctx, elemHeaderBytes ch, NONE)
                     val chBase = stepBase (curBase, #attributes ch)
                     val chLang = stepLang (curLang, #attributes ch)
                     val chNs = applyNsDecls (curNs, #namespaces ch)
                     val frame : elem_frame = {
                       elem = ch,
                       parentBase = curBase,
                       parentLang = curLang,
                       parentNs = curNs,
                       remaining = more,
                       doneRev = doneRev
                     }
                   in
                     step (frame :: stack, chBase, chLang, chNs, #children ch, [])
                   end
             | other =>
                 let
                   val () = chargeNodes (ctx, 1, NONE)
                   val () = chargeBytes (ctx, leafNodeBytes other, NONE)
                 in
                   step (stack, curBase, curLang, curNs, more, other :: doneRev)
                 end)
    in
      step ([], topBase, topLang, topNs, initNodes, [])
    end

  and processElement (ctx : proc_ctx,
                      el : Xml.element,
                      parentBase : Uri.t option,
                      parentLang : string option,
                      parentNs : ns_map) : Xml.node list =
    processNodes (ctx, [Xml.Element el], parentBase, parentLang, parentNs)

  and runFallback (ctx : proc_ctx,
                   fbOpt : Xml.element option,
                   errCode : string,
                   errMsg : string,
                   uriOpt : string option,
                   parentBase : Uri.t option,
                   parentLang : string option,
                   parentNs : ns_map,
                   incBase : Uri.t option,
                   incLang : string option,
                   incNs : ns_map) : Xml.node list =
    case fbOpt of
      NONE => fail (errCode, errMsg, uriOpt)
    | SOME fb =>
        let
          val fbBase = stepBase (incBase, #attributes fb)
          val fbLang = stepLang (incLang, #attributes fb)
          val fbNs = applyNsDecls (incNs, #namespaces fb)
          val nodes = processNodes (ctx, #children fb, fbBase, fbLang, fbNs)
          fun fixFallbackNode (Xml.Element ch) =
                let
                  val ch1 = applyNamespaceFixup (ch, fbNs, parentNs)
                  val ch2 = if #fixupBase (#cfg ctx) then applyBaseFixup (ch1, fbBase, parentBase) else ch1
                  val ch3 = if #fixupLang (#cfg ctx) then applyLangFixup (ch2, fbLang, parentLang) else ch2
                in
                  Xml.Element ch3
                end
            | fixFallbackNode other = other
        in
          coalesceNodes (List.map fixFallbackNode nodes)
        end

  and processInclude (ctx : proc_ctx,
                      el : Xml.element,
                      parentBase : Uri.t option,
                      parentLang : string option,
                      parentNs : ns_map) : Xml.node list =
    let
      val parsed = validateIncludeAttrsAndChildren el
      val cfg = #cfg ctx
      val incBase = stepBase (parentBase, #attributes el)
      val incLang = stepLang (parentLang, #attributes el)
      val incNs = applyNsDecls (parentNs, #namespaces el)
      val ptrOpt =
        case #fragid parsed of
          SOME f => SOME f
        | NONE => #xpointer parsed

      fun applyAllFixups (node : Xml.node, ancBase : Uri.t option, ancLang : string option, ancNs : ns_map) : Xml.node =
        case node of
          Xml.Element e =>
            let
              val e1 = applyNamespaceFixup (e, ancNs, parentNs)
              val e2 = applyXInclude11AttrCopying (e1, #attributes el, #setXmlId parsed, parentNs)
              val e3 = if #fixupBase cfg then applyBaseFixup (e2, ancBase, parentBase) else e2
              val e4 = if #fixupLang cfg then applyLangFixup (e3, ancLang, parentLang) else e3
            in
              Xml.Element e4
            end
        | other => other

      fun processSelectedItems (subCtx : proc_ctx, items : located_node list) : Xml.node list =
        let
          fun handleOne (loc : located_node) : Xml.node list =
            case #node loc of
              Xml.Element e =>
                let
                  val expanded = processElement (subCtx, e, #ancBase loc, #ancLang loc, #ancNs loc)
                in
                  List.map (fn nd => applyAllFixups (nd, #ancBase loc, #ancLang loc, #ancNs loc)) expanded
                end
            | other =>
                (chargeNodes (subCtx, 1, NONE);
                 chargeBytes (subCtx, leafNodeBytes other, NONE);
                 [other])
        in
          coalesceNodes (List.concat (List.map handleOne items))
        end

      fun resolveHref (href : string) : Uri.t =
        let
          val refUri =
            Uri.parse (Uri.Rfc3987, href)
            handle Uri.InvalidUri (_, msg) =>
              fail ("XI-INVALID-URI", "invalid xi:include href \"" ^ href ^ "\": " ^ msg, SOME href)
        in
          case incBase of
            NONE => refUri
          | SOME b =>
              resolveUri (b, refUri)
              handle Uri.InvalidUri (_, msg) =>
                fail ("XI-INVALID-URI", "failed to resolve xi:include href \"" ^ href ^ "\": " ^ msg, SOME href)
        end
    in
      case #parse parsed of
        ParseText mediaCharset =>
          let
            val href = case #href parsed of SOME h => h | NONE => ""
            val resolvedOpt =
              if href = "" then Option.map stripFragment incBase
              else SOME (resolveHref href)
          in
            case resolvedOpt of
              NONE =>
                runFallback (ctx, #fallback parsed, "XI-RESOURCE-ERROR",
                             "cannot resolve empty href without base URI", SOME href,
                             parentBase, parentLang, parentNs, incBase, incLang, incNs)
            | SOME targetUri =>
                let
                  val uriStr = Uri.toString targetUri
                  val () = checkDepth (cfg, #depth ctx + 1, SOME uriStr)
                  val req : resource_request = {
                    uri = targetUri,
                    accept = #accept parsed,
                    acceptLanguage = #acceptLang parsed
                  }
                  val fetched =
                    ((#resolver cfg) req)
                    handle IO.Io _ => NONE
                         | OS.SysErr _ => NONE
                in
                  case fetched of
                    NONE =>
                      runFallback (ctx, #fallback parsed, "XI-RESOURCE-ERROR",
                                   "failed to acquire text resource \"" ^ uriStr ^ "\"", SOME uriStr,
                                   parentBase, parentLang, parentNs, incBase, incLang, incNs)
                  | SOME content =>
                      let
                        val (bytes, transEnc) =
                          case content of
                            TextBytes {bytes, encoding} => (bytes, encoding)
                          | XmlBytes {bytes, encoding, ...} => (bytes, encoding)
                        val () =
                          case #maxExpandedBytes cfg of
                            NONE => ()
                          | SOME cap =>
                              if cap < 0 orelse Word8Vector.length bytes div 4 > cap - !(#bytesUsed (#budget ctx)) then
                                fail ("XI-LIMIT-EXCEEDED",
                                      "text resource size exceeds XInclude expanded byte budget",
                                      SOME uriStr)
                              else ()
                      in
                        case decodeTextBytes (bytes, transEnc, #encoding parsed, mediaCharset) of
                          ResErr msg =>
                            runFallback (ctx, #fallback parsed, "XI-DECODE-ERROR", msg, SOME uriStr,
                                         parentBase, parentLang, parentNs, incBase, incLang, incNs)
                        | ResOk decoded =>
                            let
                              (* Illegal XML Char inside text resource is a FATAL error, never fallback *)
                              val () = validateXmlChars (#rootVersion ctx, decoded, SOME uriStr)
                              val () = chargeNodes (ctx, 1, SOME uriStr)
                              val () = chargeBytes (ctx, size decoded, SOME uriStr)
                              val finalTxt =
                                case #fragid parsed of
                                  NONE => decoded
                                | SOME fid => applyTextFragid (decoded, fid)
                            in
                              if size finalTxt = 0 then [] else [Xml.Text finalTxt]
                            end
                      end
                end
          end
      | ParseXml =>
          (case #href parsed of
             NONE =>
               (* Intra-document inclusion *)
               let
                 val ptr = case ptrOpt of SOME p => p | NONE => ""
                 val key = (#curDocKey ctx, SOME ptr)
                 val () =
                   if isLoopActive (#activeStack ctx, #curDocKey ctx, SOME ptr) then
                     fail ("XI-LOOP", "circular intra-document XInclude detected for pointer \"" ^ ptr ^ "\"", NONE)
                   else ()
                 val () = checkDepth (cfg, #depth ctx + 1, NONE)
                 val subCtx : proc_ctx = {
                   cfg = cfg,
                   rootVersion = #rootVersion ctx,
                   curDoc = #curDoc ctx,
                   curDocKey = #curDocKey ctx,
                   activeStack = key :: #activeStack ctx,
                   depth = #depth ctx + 1,
                   budget = #budget ctx
                 }
                 val selRes =
                   ResOk (evaluateXPointerLocated (#schemeHandlers cfg, #curDoc ctx, ptr))
                   handle XIncludeError {code = "XPTR-SYNTAX", message, ...} => ResErr message
               in
                 case selRes of
                   ResErr msg =>
                     runFallback (ctx, #fallback parsed, "XPTR-SYNTAX", msg, NONE,
                                  parentBase, parentLang, parentNs, incBase, incLang, incNs)
                 | ResOk [] =>
                     runFallback (ctx, #fallback parsed, "XI-RESOURCE-ERROR",
                                  "XPointer \"" ^ ptr ^ "\" identified no subresource", NONE,
                                  parentBase, parentLang, parentNs, incBase, incLang, incNs)
                 | ResOk items =>
                     processSelectedItems (subCtx, items)
               end
           | SOME "" =>
               (* Intra-document inclusion with href="" *)
               (case ptrOpt of
                  NONE =>
                    fail ("XI-LOOP", "circular self-inclusion via empty href without xpointer/fragid", NONE)
                | SOME ptr =>
                    let
                      val key = (#curDocKey ctx, SOME ptr)
                      val () =
                        if isLoopActive (#activeStack ctx, #curDocKey ctx, SOME ptr) then
                          fail ("XI-LOOP", "circular intra-document XInclude detected for pointer \"" ^ ptr ^ "\"", NONE)
                        else ()
                      val () = checkDepth (cfg, #depth ctx + 1, NONE)
                      val subCtx : proc_ctx = {
                        cfg = cfg,
                        rootVersion = #rootVersion ctx,
                        curDoc = #curDoc ctx,
                        curDocKey = #curDocKey ctx,
                        activeStack = key :: #activeStack ctx,
                        depth = #depth ctx + 1,
                        budget = #budget ctx
                      }
                      val selRes =
                        ResOk (evaluateXPointerLocated (#schemeHandlers cfg, #curDoc ctx, ptr))
                        handle XIncludeError {code = "XPTR-SYNTAX", message, ...} => ResErr message
                    in
                      case selRes of
                        ResErr msg =>
                          runFallback (ctx, #fallback parsed, "XPTR-SYNTAX", msg, NONE,
                                       parentBase, parentLang, parentNs, incBase, incLang, incNs)
                      | ResOk [] =>
                          runFallback (ctx, #fallback parsed, "XI-RESOURCE-ERROR",
                                       "XPointer \"" ^ ptr ^ "\" identified no subresource", NONE,
                                       parentBase, parentLang, parentNs, incBase, incLang, incNs)
                      | ResOk items =>
                          processSelectedItems (subCtx, items)
                    end)
           | SOME href =>
               (* External XML inclusion *)
               let
                 val targetUri = resolveHref href
                 val targetKey = Uri.toString (stripFragment targetUri)
                 val stackKey = (targetKey, ptrOpt)
                 val () =
                   if isLoopActive (#activeStack ctx, targetKey, ptrOpt) then
                     fail ("XI-LOOP", "circular XInclude loop detected for \"" ^ targetKey ^ "\"", SOME targetKey)
                   else ()
                 val () = checkDepth (cfg, #depth ctx + 1, SOME targetKey)
                 val req : resource_request = {
                   uri = targetUri,
                   accept = #accept parsed,
                   acceptLanguage = #acceptLang parsed
                 }
                 val fetched =
                   ((#resolver cfg) req)
                   handle IO.Io _ => NONE
                        | OS.SysErr _ => NONE
               in
                 case fetched of
                   NONE =>
                     runFallback (ctx, #fallback parsed, "XI-RESOURCE-ERROR",
                                  "failed to acquire XML resource \"" ^ targetKey ^ "\"", SOME targetKey,
                                  parentBase, parentLang, parentNs, incBase, incLang, incNs)
                 | SOME content =>
                     let
                       val (bytes, transEnc, respBaseOpt) =
                         case content of
                           XmlBytes {bytes, encoding, baseUri} => (bytes, encoding, baseUri)
                         | TextBytes {bytes, encoding} => (bytes, encoding, NONE)
                       val incDocUri = stripFragment (case respBaseOpt of SOME u => u | NONE => targetUri)
                       val incDocUriStr = Uri.toString incDocUri
                       val () =
                         if incDocUriStr <> targetKey andalso isLoopActive (#activeStack ctx, incDocUriStr, ptrOpt) then
                           fail ("XI-LOOP", "circular XInclude loop detected via redirected URI \"" ^ incDocUriStr ^ "\"", SOME incDocUriStr)
                         else ()
                       val xmlCfg =
                         XmlConfig.withEncoding transEnc
                           (XmlConfig.withBaseUri (SOME incDocUriStr) (#xmlConfig cfg))
                       (* Fatal XML well-formedness error: MUST NOT fall back to xi:fallback *)
                       val incDoc =
                         Xml.parseBytes xmlCfg bytes
                         handle XmlPos.XmlError e =>
                           fail ("XI-XML-PARSE",
                                 "XML syntax error in included resource \"" ^ incDocUriStr ^ "\": " ^ XmlPos.formatError e,
                                 SOME incDocUriStr)
                       val nextStack =
                         if incDocUriStr = targetKey then stackKey :: #activeStack ctx
                         else (incDocUriStr, ptrOpt) :: stackKey :: #activeStack ctx
                       val subCtx : proc_ctx = {
                         cfg = cfg,
                         rootVersion = #rootVersion ctx,
                         curDoc = incDoc,
                         curDocKey = incDocUriStr,
                         activeStack = nextStack,
                         depth = #depth ctx + 1,
                         budget = #budget ctx
                       }
                     in
                       case ptrOpt of
                         NONE =>
                           let
                             val prologLocs =
                               List.map
                                 (fn p => {node = prologItemToNode p, ancBase = SOME incDocUri, ancLang = NONE, ancNs = emptyNsMap})
                                 (#prolog incDoc)
                             val rootLoc : located_node = {
                               node = Xml.Element (#root incDoc),
                               ancBase = SOME incDocUri,
                               ancLang = NONE,
                               ancNs = emptyNsMap
                             }
                             val epilogLocs =
                               List.map
                                 (fn p => {node = prologItemToNode p, ancBase = SOME incDocUri, ancLang = NONE, ancNs = emptyNsMap})
                                 (#epilog incDoc)
                           in
                             processSelectedItems (subCtx, prologLocs @ [rootLoc] @ epilogLocs)
                           end
                       | SOME ptr =>
                           let
                             val selRes =
                               ResOk (evaluateXPointerLocated (#schemeHandlers cfg, incDoc, ptr))
                               handle XIncludeError {code = "XPTR-SYNTAX", message, ...} => ResErr message
                           in
                             case selRes of
                               ResErr msg =>
                                 runFallback (ctx, #fallback parsed, "XPTR-SYNTAX", msg, SOME incDocUriStr,
                                              parentBase, parentLang, parentNs, incBase, incLang, incNs)
                             | ResOk [] =>
                                 runFallback (ctx, #fallback parsed, "XI-RESOURCE-ERROR",
                                              "XPointer \"" ^ ptr ^ "\" identified no subresource in \"" ^ incDocUriStr ^ "\"",
                                              SOME incDocUriStr,
                                              parentBase, parentLang, parentNs, incBase, incLang, incNs)
                             | ResOk items =>
                                 processSelectedItems (subCtx, items)
                           end
                     end
               end)
    end

  fun splitDocumentRootReplacement (nodes : Xml.node list) : Xml.prolog_item list * Xml.element * Xml.prolog_item list =
    let
      fun loop ([], preRev, NONE, _) =
            fail ("XI-ROOT-REPLACEMENT", "document root xi:include must produce exactly one element (got 0)", NONE)
        | loop ([], preRev, SOME r, postRev) =
            (List.rev preRev, r, List.rev postRev)
        | loop (Xml.Element e :: rest, preRev, NONE, postRev) =
            loop (rest, preRev, SOME e, postRev)
        | loop (Xml.Element _ :: _, _, SOME _, _) =
            fail ("XI-ROOT-REPLACEMENT", "document root xi:include produced more than one element", NONE)
        | loop (Xml.Comment c :: rest, preRev, NONE, postRev) =
            loop (rest, Xml.PrologComment c :: preRev, NONE, postRev)
        | loop (Xml.Comment c :: rest, preRev, SOME r, postRev) =
            loop (rest, preRev, SOME r, Xml.PrologComment c :: postRev)
        | loop (Xml.PI p :: rest, preRev, NONE, postRev) =
            loop (rest, Xml.PrologPI p :: preRev, NONE, postRev)
        | loop (Xml.PI p :: rest, preRev, SOME r, postRev) =
            loop (rest, preRev, SOME r, Xml.PrologPI p :: postRev)
        | loop (Xml.Text _ :: _, _, _, _) =
            fail ("XI-ROOT-REPLACEMENT", "document root xi:include cannot produce top-level text", NONE)
        | loop (Xml.UnexpandedEntity _ :: _, _, _, _) =
            fail ("XI-ROOT-REPLACEMENT", "document root xi:include cannot produce top-level unexpanded entity", NONE)
    in
      loop (nodes, [], NONE, [])
    end

  fun process (cfg : config) (doc : Xml.document) : Xml.document =
    let
      val docBase = parseUriOpt (#baseUri doc)
      val docKey =
        case docBase of
          SOME u => Uri.toString (stripFragment u)
        | NONE => "<document>"
      val ctx : proc_ctx = {
        cfg = cfg,
        rootVersion = #version doc,
        curDoc = doc,
        curDocKey = docKey,
        activeStack = [(docKey, NONE)],
        depth = 0,
        budget = {nodesUsed = ref 0, bytesUsed = ref 0}
      }
      val rootNodes = processElement (ctx, #root doc, docBase, NONE, emptyNsMap)
      val (extraProlog, newRoot, extraEpilog) = splitDocumentRootReplacement rootNodes
    in
      {version = #version doc,
       encoding = #encoding doc,
       standalone = #standalone doc,
       baseUri = #baseUri doc,
       prolog = #prolog doc @ extraProlog,
       doctype = #doctype doc,
       root = newRoot,
       epilog = extraEpilog @ #epilog doc}
    end
end
