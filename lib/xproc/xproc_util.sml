(* Utility helpers for XProc 3.0: content-type handling, port_doc constructors,
   JSON/XDM codecs, Base64, QName parsing, XPath evaluation, match patterns,
   and XDM tree utilities (docs/plans/lib/xml-part2.md, M12). *)

structure XProcUtil =
struct
  open XProcAst

  (* ---- String and ASCII helpers ---- *)

  val trim = Ascii.trim
  val toLowerAscii = Ascii.toLower

  fun splitTokens (s : string) : string list =
    String.tokens Ascii.isSpace s

  fun isBlank (s : string) : bool =
    trim s = ""

  fun splitLines (s : string) : string list =
    let
      val n = size s
      fun loop (i : int, start : int, acc : string list) : string list =
        if i >= n then
          if start = n then List.rev acc
          else List.rev (String.substring (s, start, n - start) :: acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #"\r" then
              let
                val line = String.substring (s, start, i - start)
                val next = if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then i + 2 else i + 1
              in
                loop (next, next, line :: acc)
              end
            else if c = #"\n" then
              let val line = String.substring (s, start, i - start)
              in loop (i + 1, i + 1, line :: acc) end
            else
              loop (i + 1, start, acc)
          end
    in
      if n = 0 then [] else loop (0, 0, [])
    end

  fun joinLines (lines : string list) : string =
    case lines of
      [] => ""
    | _ => String.concatWith "\n" lines

  fun stringToBytes (s : string) : Word8Vector.vector =
    Word8Vector.tabulate (size s, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))

  fun bytesToString (v : Word8Vector.vector) : string =
    CharVector.tabulate (Word8Vector.length v, fn i => Char.chr (Word8.toInt (Word8Vector.sub (v, i))))

  (* ---- Content-Type classification and matching ---- *)

  fun baseMediaType (ct : string) : string =
    case MediaType.parse ct of
      SOME mt => MediaType.essence mt
    | NONE => ""

  fun charsetParam (ct : string) : Encoding.scheme option =
    case MediaType.parse ct of
      SOME mt =>
        (case MediaType.param (mt, "charset") of
           SOME cs => Encoding.fromName cs
         | NONE => NONE)
    | NONE => NONE

  fun isXmlContentType (ct : string) : bool =
    let val b = baseMediaType ct
    in
      b = "application/xml" orelse b = "text/xml" orelse
      (String.isSuffix "+xml" b andalso b <> "application/xhtml+xml")
    end

  fun isXhtmlContentType (ct : string) : bool =
    baseMediaType ct = "application/xhtml+xml"

  fun isHtmlContentType (ct : string) : bool =
    let val b = baseMediaType ct
    in b = "text/html" orelse b = "application/xhtml+xml" end

  fun isJsonContentType (ct : string) : bool =
    let val b = baseMediaType ct
    in b = "application/json" orelse String.isSuffix "+json" b end

  fun isTextContentType (ct : string) : bool =
    let val b = baseMediaType ct
    in
      String.isPrefix "text/" b andalso b <> "text/xml" andalso b <> "text/html"
    end

  fun isXmlLikeContentType (ct : string) : bool =
    isXmlContentType ct orelse isXhtmlContentType ct

  fun matchSingleContentType (pat : string, ct : string) : bool =
    let
      val p = toLowerAscii (trim pat)
      val b = baseMediaType ct
      fun splitSlash s =
        let
          val n = size s
          fun f i = if i >= n then NONE else if String.sub (s, i) = #"/" then SOME i else f (i + 1)
        in
          case f 0 of
            SOME i => SOME (String.substring (s, 0, i), String.extract (s, i + 1, NONE))
          | NONE => NONE
        end
    in
      case p of
        "any" => true
      | "*/*" => true
      | "xml" => isXmlLikeContentType ct
      | "html" => isHtmlContentType ct
      | "json" => isJsonContentType ct
      | "text" => isTextContentType ct orelse b = "text/xml" orelse b = "text/html"
      | _ =>
          if p = b then true
          else
            (case (splitSlash p, splitSlash b) of
               (SOME (pt, ps), SOME (bt, bs)) =>
                 (pt = "*" orelse pt = bt) andalso
                 (ps = "*" orelse ps = bs orelse
                  (String.isPrefix "*+" ps andalso String.isSuffix (String.extract (ps, 1, NONE)) bs))
             | _ => false)
    end

  fun contentTypeMatches (specs : string list, ct : string) : bool =
    case specs of
      [] => true
    | _ =>
        let
          val (excls, incls) =
            List.partition (fn s => size s > 0 andalso String.sub (s, 0) = #"-") specs
          val excluded =
            List.exists (fn s => matchSingleContentType (String.extract (s, 1, NONE), ct)) excls
          val included =
            if null incls then true
            else List.exists (fn s => matchSingleContentType (s, ct)) incls
        in
          included andalso not excluded
        end

  (* ---- Atomic and Map helpers ---- *)

  fun mkStringAtomic (s : string) : XdmAtomic.atomic =
    XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString s)

  fun mkBoolAtomic (b : bool) : XdmAtomic.atomic =
    XdmAtomic.mkAtomic (XdmAtomic.Boolean, XdmAtomic.ABool b)

  fun mkIntAtomic (i : int) : XdmAtomic.atomic =
    XdmAtomic.mkAtomic (XdmAtomic.Integer, XdmAtomic.AInteger (IntInf.fromInt i))

  fun mkDoubleAtomic (r : real) : XdmAtomic.atomic =
    XdmAtomic.mkAtomic (XdmAtomic.Double, XdmAtomic.ADouble r)

  fun mkQNameAtomic (q : XmlName.qname) : XdmAtomic.atomic =
    XdmAtomic.mkAtomic (XdmAtomic.QName, XdmAtomic.AQName q)

  fun mkAnyUriAtomic (s : string) : XdmAtomic.atomic =
    XdmAtomic.mkAtomic (XdmAtomic.AnyURI, XdmAtomic.AAnyURI s)

  fun seqString (s : string) : Xdm.seq = Xdm.singleton (Xdm.Atomic (mkStringAtomic s))
  fun seqBool (b : bool) : Xdm.seq = Xdm.singleton (Xdm.Atomic (mkBoolAtomic b))
  fun seqInt (i : int) : Xdm.seq = Xdm.singleton (Xdm.Atomic (mkIntAtomic i))
  fun seqQName (q : XmlName.qname) : Xdm.seq = Xdm.singleton (Xdm.Atomic (mkQNameAtomic q))

  fun putProp (m : Xdm.xdm_map, key : string, v : Xdm.seq) : Xdm.xdm_map =
    Xdm.mapPut (m, mkQNameAtomic (plainQName key), v)

  fun putStringProp (m : Xdm.xdm_map, key : string, s : string) : Xdm.xdm_map =
    putProp (m, key, seqString s)

  fun getProp (m : Xdm.xdm_map, key : string) : Xdm.seq option =
    case Xdm.mapGet (m, mkQNameAtomic (plainQName key)) of
      SOME v => SOME v
    | NONE => Xdm.mapGet (m, mkStringAtomic key)

  fun getPropQName (m : Xdm.xdm_map, q : XmlName.qname) : Xdm.seq option =
    case Xdm.mapGet (m, mkQNameAtomic q) of
      SOME v => SOME v
    | NONE =>
        if #uri q = NONE then Xdm.mapGet (m, mkStringAtomic (#localName q))
        else NONE

  fun getPropString (m : Xdm.xdm_map, key : string) : string option =
    case getProp (m, key) of
      NONE => NONE
    | SOME s =>
        (case Xdm.head s of
           NONE => NONE
         | SOME it => SOME (XPathEval.stringValueOfItem it handle _ => ""))

  fun mkDefaultProps (ct : string, baseUriOpt : string option) : Xdm.xdm_map =
    let
      val m0 = putStringProp (Xdm.mapEmpty, "content-type", ct)
    in
      case baseUriOpt of
        SOME u => putProp (m0, "base-uri", Xdm.singleton (Xdm.Atomic (mkAnyUriAtomic u)))
      | NONE => m0
    end

  fun ensureDocNode (n : Xdm.node) : Xdm.node =
    case Xdm.nodeKind n of
      Xdm.DocumentNode => n
    | Xdm.AttributeNode =>
        fail ("XD0016", "Cannot construct document from attribute node")
    | Xdm.NamespaceNode =>
        fail ("XD0016", "Cannot construct document from namespace node")
    | _ =>
        Xdm.makeDocument {baseUri = Xdm.baseUri n, children = [n]}

  (* Distinguished sentinel item representing standalone JSON null in JsonPayload *)
  val jsonNullItem : Xdm.item =
    Xdm.Node (Xdm.makePI {target = "xproc-json-null", data = ""})

  fun isJsonNullItem (it : Xdm.item) : bool =
    case it of
      Xdm.Node n =>
        Xdm.nodeKind n = Xdm.PINode andalso Xdm.piTarget n = SOME "xproc-json-null"
    | _ => false

  fun xmlDocWith (ct : string, props : Xdm.xdm_map, n : Xdm.node) : port_doc =
    let
      val dn = ensureDocNode n
      val p1 = putStringProp (props, "content-type", ct)
      val p2 =
        case getPropString (p1, "base-uri") of
          SOME _ => p1
        | NONE =>
            (case Xdm.baseUri dn of
               SOME u => putProp (p1, "base-uri", Xdm.singleton (Xdm.Atomic (mkAnyUriAtomic (Uri.toString u))))
             | NONE => p1)
    in
      {contentType = ct, properties = p2, payload = XmlPayload dn}
    end

  fun xmlDoc (n : Xdm.node) : port_doc =
    let
      val dn = ensureDocNode n
      val bu = Option.map Uri.toString (Xdm.baseUri dn)
    in
      {contentType = "application/xml",
       properties = mkDefaultProps ("application/xml", bu),
       payload = XmlPayload dn}
    end

  fun jsonDocWith (ct : string, props : Xdm.xdm_map, it : Xdm.item) : port_doc =
    {contentType = ct,
     properties = putStringProp (props, "content-type", ct),
     payload = JsonPayload it}

  fun jsonDoc (it : Xdm.item) : port_doc =
    {contentType = "application/json",
     properties = mkDefaultProps ("application/json", NONE),
     payload = JsonPayload it}

  fun textDocWith (ct : string, props : Xdm.xdm_map, s : string) : port_doc =
    {contentType = ct,
     properties = putStringProp (props, "content-type", ct),
     payload = TextPayload s}

  fun textDoc (s : string) : port_doc =
    {contentType = "text/plain",
     properties = mkDefaultProps ("text/plain", NONE),
     payload = TextPayload s}

  fun binaryDocWith (ct : string, props : Xdm.xdm_map, bv : Word8Vector.vector) : port_doc =
    {contentType = ct,
     properties = putStringProp (props, "content-type", ct),
     payload = BinaryPayload bv}

  fun binaryDoc (bv : Word8Vector.vector) : port_doc =
    {contentType = "application/octet-stream",
     properties = mkDefaultProps ("application/octet-stream", NONE),
     payload = BinaryPayload bv}

  fun cResultDoc (text : string) : port_doc =
    let
      val el = Xdm.makeElement {
        name = cQName "result",
        attributes = [],
        namespaces = [(SOME "c", cNs)],
        children = if text = "" then [] else [Xdm.makeText text],
        baseUri = NONE
      }
    in
      xmlDoc (Xdm.makeDocument {baseUri = NONE, children = [el]})
    end

  fun docToXdmSeq (d : port_doc) : Xdm.seq =
    case #payload d of
      XmlPayload n => Xdm.singleton (Xdm.Node n)
    | JsonPayload it =>
        if isJsonNullItem it then Xdm.empty else Xdm.singleton it
    | TextPayload s =>
        let
          val bu =
            case getPropString (#properties d, "base-uri") of
              SOME u => (SOME (Uri.parse (Uri.Rfc3987, u)) handle _ => NONE)
            | NONE => NONE
          val dn = Xdm.makeDocument {baseUri = bu, children = if s = "" then [] else [Xdm.makeText s]}
        in
          Xdm.singleton (Xdm.Node dn)
        end
    | BinaryPayload bv =>
        Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Base64Binary, XdmAtomic.ABase64Binary bv)))

  fun docToXdmItem (d : port_doc) : Xdm.item =
    case #payload d of
      XmlPayload n => Xdm.Node n
    | JsonPayload it => it
    | TextPayload s =>
        let
          val bu =
            case getPropString (#properties d, "base-uri") of
              SOME u => (SOME (Uri.parse (Uri.Rfc3987, u)) handle _ => NONE)
            | NONE => NONE
        in
          Xdm.Node (Xdm.makeDocument {baseUri = bu, children = if s = "" then [] else [Xdm.makeText s]})
        end
    | BinaryPayload bv =>
        Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Base64Binary, XdmAtomic.ABase64Binary bv))

  fun requireXmlNode (stepName : string, d : port_doc) : Xdm.node =
    case #payload d of
      XmlPayload n => ensureDocNode n
    | _ => fail ("XC0030", stepName ^ " requires an XML document, got " ^ #contentType d)

  fun requireText (stepName : string, d : port_doc) : string =
    case #payload d of
      TextPayload s => s
    | XmlPayload n => Xdm.stringValue n
    | _ => fail ("XC0030", stepName ^ " requires a text document, got " ^ #contentType d)

  (* ---- Base64 (RFC 4648 via lib/binary) ---- *)

  val base64Encode = Base64.encode

  fun base64Decode (src : string) : Word8Vector.vector =
    case Base64.decode src of
      SOME bv => bv
    | NONE => fail ("XC0071", "Invalid Base64 data")

  (* ---- JSON <-> XDM conversions ---- *)

  fun parseJsonToDoc (ct : string, props : Xdm.xdm_map, src : string) : port_doc =
    let
      val jv =
        Json.decode src
        handle JsonPos.JsonError e =>
          fail ("XD0057", "Invalid JSON at offset " ^ IntInf.toString (#byteOffset (#startPos (#span e))) ^ ": " ^ #message e)
      val it =
        case jv of
          Json.Null => jsonNullItem
        | _ =>
            (case Xdm.head (XPathEval.jsonToXdm jv) of
               SOME x => x
             | NONE => jsonNullItem)
    in
      jsonDocWith (ct, props, it)
    end

  fun xdmJsonToString (d : port_doc) : string =
    let
      val seq = docToXdmSeq d
      val p = XdmSerialize.withMethod XdmSerialize.Json XdmSerialize.default
    in
      XdmSerialize.serializeString p seq
      handle XdmSerialize.SerializationError {code, message} =>
        fail (code, message)
    end

  (* ---- Namespace and QName helpers ---- *)

  fun collectNsCtx (parentNs : (string * string) list, elem : Xml.element) : (string * string) list =
    let
      fun update ((pref, uri), acc) =
        let val rest = List.filter (fn (p, _) => p <> pref) acc
        in
          if uri = "" then rest
          else (pref, uri) :: rest
        end
      fun step (d : XmlStream.ns_decl, acc) =
        let val pref = Option.getOpt (#prefix d, "")
        in update ((pref, #uri d), acc) end
    in
      List.foldl step parentNs (#namespaces elem)
    end

  fun resolveNsPrefix (nsCtx : (string * string) list, pref : string) : string option =
    if pref = "xml" then SOME XmlName.xmlNamespace
    else if pref = "xmlns" then SOME XmlName.xmlnsNamespace
    else
      case List.find (fn (p, _) => p = pref) nsCtx of
        SOME (_, u) => SOME u
      | NONE => NONE

  fun parseQNameWithDefault (useDefault : bool, nsCtx : (string * string) list, raw : string) : XmlName.qname =
    let val s = trim raw
    in
      if size s >= 3 andalso String.sub (s, 0) = #"Q" andalso String.sub (s, 1) = #"{" then
        let
          val n = size s
          fun findClose i =
            if i >= n then fail ("XS0044", "Unterminated EQName: " ^ s)
            else if String.sub (s, i) = #"}" then i
            else findClose (i + 1)
          val ci = findClose 2
          val u = trim (String.substring (s, 2, ci - 2))
          val loc = String.extract (s, ci + 1, NONE)
          val () =
            if XmlName.isNCName loc then ()
            else fail ("XD0061", "Invalid EQName local part: " ^ s)
        in
          {uri = if u = "" then NONE else SOME u, localName = loc, prefix = NONE}
        end
      else
        case XmlName.splitQName s of
          NONE => fail ("XD0061", "Invalid QName: " ^ s)
        | SOME (NONE, loc) =>
            let val uOpt = if useDefault then resolveNsPrefix (nsCtx, "") else NONE
            in {uri = uOpt, localName = loc, prefix = NONE} end
        | SOME (SOME pref, loc) =>
            (case resolveNsPrefix (nsCtx, pref) of
               SOME u => {uri = SOME u, localName = loc, prefix = SOME pref}
             | NONE =>
                 if pref = "p" then {uri = SOME pNs, localName = loc, prefix = SOME "p"}
                 else if pref = "c" then {uri = SOME cNs, localName = loc, prefix = SOME "c"}
                 else if pref = "err" then {uri = SOME errNs, localName = loc, prefix = SOME "err"}
                 else fail ("XD0061", "Unbound namespace prefix '" ^ pref ^ "' in QName: " ^ s))
    end

  fun parseQName (nsCtx, raw) = parseQNameWithDefault (true, nsCtx, raw)
  fun parseQNameNoDefault (nsCtx, raw) = parseQNameWithDefault (false, nsCtx, raw)

  (* ---- XML element inspection helpers ---- *)

  fun attrOf (el : Xml.element, loc : string) : string option =
    case List.find (fn a => #uri (#name a) = NONE andalso #localName (#name a) = loc) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun attrOfNs (el : Xml.element, ns : string, loc : string) : string option =
    case List.find (fn a => #uri (#name a) = SOME ns andalso #localName (#name a) = loc) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun childElems (el : Xml.element) : Xml.element list =
    List.mapPartial (fn Xml.Element c => SOME c | _ => NONE) (#children el)

  fun isPElem (el : Xml.element, loc : string) : bool =
    #uri (#name el) = SOME pNs andalso #localName (#name el) = loc

  fun parseBoolAttr (name : string, s : string) : bool =
    case trim s of
      "true" => true
    | "1" => true
    | "yes" => true
    | "false" => false
    | "0" => false
    | "no" => false
    | other => fail ("XS0044", "Invalid boolean value '" ^ other ^ "' for " ^ name)

  fun resolveUriStr (baseOpt : string option, href : string) : Uri.t =
    let
      val refUri =
        Uri.parse (Uri.Rfc3987, href)
        handle Uri.InvalidUri (_, msg) => fail ("XD0064", "Invalid URI '" ^ href ^ "': " ^ msg)
    in
      if Uri.hasScheme refUri then refUri
      else
        case baseOpt of
          NONE => refUri
        | SOME bStr =>
            (let val bUri = Uri.parse (Uri.Rfc3987, bStr)
             in
               if Uri.hasScheme bUri then
                 Uri.resolve {base = bUri, reference = refUri}
               else
                 Uri.resolveSchemeless {base = bUri, reference = refUri}
             end
             handle Uri.InvalidUri _ => refUri)
    end

  fun parseAsciiIntInf (raw : string) : IntInf.int option =
    let
      val s = trim raw
      val n = size s
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun lp (i, acc) =
            if i >= n then SOME (if neg then IntInf.~ acc else acc)
            else
              let val c = String.sub (s, i)
              in
                if Char.isDigit c then
                  lp (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (Char.ord c - Char.ord #"0")))
                else NONE
              end
        in
          if start >= n then NONE else lp (start, IntInf.fromInt 0)
        end
    end

  fun parseStrictInt (errLabel : string, raw : string) : int =
    case parseAsciiIntInf raw of
      NONE => fail ("XD0036", errLabel ^ " expects integer, got '" ^ raw ^ "'")
    | SOME v =>
        let
          val minOk = case Int.minInt of SOME lo => IntInf.>= (v, IntInf.fromInt lo) | NONE => true
          val maxOk = case Int.maxInt of SOME hi => IntInf.<= (v, IntInf.fromInt hi) | NONE => true
        in
          if minOk andalso maxOk then IntInf.toInt v
          else fail ("XD0036", errLabel ^ " integer out of range: '" ^ raw ^ "'")
        end

  fun safeToXmlDocument (errCode : string, msg : string, n : Xdm.node) : Xml.document =
    Xdm.toXmlDocument (ensureDocNode n)
    handle Domain => fail (errCode, msg)

  (* ---- XPath context and evaluation helpers ---- *)

  fun buildStaticContext (nsCtx : (string * string) list, baseUriOpt : string option) : XPath.static_context =
    let
      val sc0 =
        XPath.withNamespace ("p", pNs)
          (XPath.withNamespace ("c", cNs)
            (XPath.withNamespace ("err", errNs) XPath.defaultStatic))
      val sc1 =
        List.foldl (fn ((pref, u), sc) =>
          if pref = "" then sc (* XPath default element ns stays empty unless explicitly needed *)
          else XPath.withNamespace (pref, u) sc
        ) sc0 nsCtx
    in
      case baseUriOpt of
        NONE => sc1
      | SOME b =>
          (XPath.withBaseUri (Uri.parse (Uri.Rfc3987, b)) sc1 handle _ => sc1)
    end

  fun buildXProcDynamicContext
      {baseCtx : XPath.dynamic_context,
       vars : (XmlName.qname * Xdm.seq) list,
       contextDoc : port_doc option,
       iterPos : int,
       iterSize : int,
       resolver : XPath.resource_resolver option,
       isStepAvailable : XmlName.qname -> bool,
       nsCtx : (string * string) list} : XPath.dynamic_context =
    let
      val dc0 =
        case resolver of
          SOME r => XPath.withResolver r baseCtx
        | NONE => baseCtx
      val dc1 =
        case contextDoc of
          SOME d => XPath.withContextItem (docToXdmItem d) dc0
        | NONE => dc0
      val dc2 =
        List.foldl (fn (kv, dc) => XPath.withVariable kv dc) dc1 vars

      fun fnIterPos (_, _) = seqInt iterPos
      fun fnIterSize (_, _) = seqInt iterSize

      fun lookupDocProps (argSeq : Xdm.seq) : Xdm.xdm_map =
        case contextDoc of
          SOME d =>
            (case Xdm.head argSeq of
               NONE => #properties d
             | SOME it =>
                 (case (#payload d, it) of
                    (XmlPayload n1, Xdm.Node n2) =>
                      if Xdm.sameNode (Xdm.root n1, Xdm.root n2) then #properties d
                      else mkDefaultProps ("application/xml", Option.map Uri.toString (Xdm.baseUri (Xdm.root n2)))
                  | _ => #properties d))
        | NONE => Xdm.mapEmpty

      fun fnDocProperties (_, args) =
        case args of
          [s] => Xdm.singleton (Xdm.Map (lookupDocProps s))
        | _ => Xdm.singleton (Xdm.Map Xdm.mapEmpty)

      fun fnDocProperty (_, args) =
        case args of
          [docS, propS] =>
            let
              val m = lookupDocProps docS
            in
              case Xdm.head propS of
                SOME (Xdm.Atomic a) =>
                  (case #value a of
                     XdmAtomic.AQName q => Option.getOpt (getPropQName (m, q), Xdm.empty)
                   | _ =>
                       let
                         val keyStr = XdmAtomic.canonicalString a
                         val q = parseQNameNoDefault (nsCtx, keyStr) handle _ => plainQName keyStr
                       in Option.getOpt (getPropQName (m, q), Xdm.empty) end)
              | SOME it =>
                  let val keyStr = XPathEval.stringValueOfItem it
                  in Option.getOpt (getProp (m, keyStr), Xdm.empty) end
              | NONE => Xdm.empty
            end
        | _ => Xdm.empty

      fun fnSysProp (_, args) =
        let
          val qOpt : XmlName.qname option =
            case args of
              [s] =>
                (case Xdm.head s of
                   SOME (Xdm.Atomic a) =>
                     (case #value a of
                        XdmAtomic.AQName q => SOME q
                      | _ =>
                          let val raw = XdmAtomic.canonicalString a
                          in SOME (parseQNameNoDefault (nsCtx, raw) handle _ => plainQName raw) end)
                 | SOME it =>
                     let val raw = XPathEval.stringValueOfItem it
                     in SOME (parseQNameNoDefault (nsCtx, raw) handle _ => plainQName raw) end
                 | NONE => NONE)
            | _ => NONE
        in
          case qOpt of
            NONE => seqString ""
          | SOME q =>
              if #uri q <> SOME pNs andalso #uri q <> NONE then seqString ""
              else
                case #localName q of
                  "version" => seqString "3.0"
                | "product-name" => seqString "Rune XProc"
                | "product-version" => seqString "1.0"
                | "vendor" => seqString "Rune"
                | "vendor-uri" => seqString "https://rune.example/"
                | "xpath-version" => seqString "3.1"
                | "psvi-supported" => seqString "true"
                | "episode" => seqString "rune-xproc-episode-1"
                | "locale" => seqString "en"
                | _ => seqString ""
        end

      fun fnStepAvail (_, args) =
        let
          val avail =
            case args of
              [s] =>
                (case Xdm.head s of
                   SOME (Xdm.Atomic a) =>
                     (case #value a of
                        XdmAtomic.AQName q => isStepAvailable q
                      | _ =>
                          let val q = parseQName (nsCtx, XdmAtomic.canonicalString a)
                          in isStepAvailable q end)
                 | _ => false)
            | _ => false
        in
          seqBool avail
        end
        handle _ => seqBool false

      val dc3 =
        XPath.withCustomFunction (pQName "iteration-position", 0, fnIterPos)
          (XPath.withCustomFunction (pQName "iteration-size", 0, fnIterSize)
            (XPath.withCustomFunction (pQName "document-property", 2, fnDocProperty)
              (XPath.withCustomFunction (pQName "document-properties", 1, fnDocProperties)
                (XPath.withCustomFunction (pQName "system-property", 1, fnSysProp)
                  (XPath.withCustomFunction (pQName "step-available", 1, fnStepAvail) dc2)))))
    in
      dc3
    end

  fun evalXPath (sc : XPath.static_context, dc : XPath.dynamic_context, expr : string) : Xdm.seq =
    let
      val c = XPath.compile sc expr
        handle XPath.XPathError {code, message, span} =>
          raise XProcError {code = code, message = "XPath error in '" ^ expr ^ "': " ^ message, span = span}
    in
      XPath.evaluate dc c
      handle XPath.XPathError {code, message, span} =>
        raise XProcError {code = code, message = "XPath eval error in '" ^ expr ^ "': " ^ message, span = span}
    end

  fun evalXPathBool (sc : XPath.static_context, dc : XPath.dynamic_context, expr : string) : bool =
    let val seq = evalXPath (sc, dc, expr)
    in
      XPathEval.ebv seq
      handle XPath.XPathError {code, message, span} =>
        raise XProcError {code = code, message = message, span = span}
    end

  fun seqToSimpleString (s : Xdm.seq) : string =
    let
      val atomics =
        XPathEval.atomize s
        handle XPath.XPathError {code, message, span} =>
          raise XProcError {code = code, message = message, span = span}
    in
      String.concatWith " " (List.map XdmAtomic.canonicalString atomics)
    end

  (* ---- XSLT 3.0 selection pattern matching (delegated to lib/xslt) ---- *)

  fun matchNodes (nsCtx : (string * string) list, dc : XPath.dynamic_context, docNode : Xdm.node, pattern : string) : Xdm.node list =
    let
      val rootN = ensureDocNode docNode
      fun resolveForPat p =
        case resolveNsPrefix (nsCtx, p) of
          SOME u => SOME u
        | NONE =>
            if p = "p" then SOME pNs
            else if p = "c" then SOME cNs
            else if p = "err" then SOME errNs
            else NONE
      val compiled =
        Xslt.compilePattern (resolveForPat, pattern)
        handle Xslt.XsltError {code, message, span} =>
          raise XProcError {code = code, message = "Pattern error in '" ^ pattern ^ "': " ^ message, span = span}
    in
      Xslt.selectMatchingNodes (dc, compiled, rootN)
      handle Xslt.XsltError {code, message, span} =>
        raise XProcError {code = code, message = "Pattern match error in '" ^ pattern ^ "': " ^ message, span = span}
           | XPath.XPathError {code, message, span} =>
        raise XProcError {code = code, message = "Pattern eval error in '" ^ pattern ^ "': " ^ message, span = span}
    end

  type node_set = Xdm.node vector

  fun makeNodeSet (nodes : Xdm.node list) : node_set =
    Vector.fromList (XPathEval.sortDocumentOrder nodes)

  fun inNodeSet (n : Xdm.node, set : node_set) : bool =
    Option.isSome (BinarySearch.find Xdm.compareOrder (set, n))

  fun nodeInSet (n : Xdm.node, set : Xdm.node list) : bool =
    List.exists (fn x => Xdm.sameNode (x, n)) set

  (* ---- XDM node copying and namespace helpers ---- *)

  fun elemNamespacesNoXml (n : Xdm.node) : (string option * string) list =
    List.filter (fn (SOME "xml", _) => false | _ => true) (Xdm.namespaces n)

  fun rebuildElement (n : Xdm.node, newName : XmlName.qname, newAttrs : Xdm.node list,
                      newNs : (string option * string) list, newChildren : Xdm.node list) : Xdm.node =
    Xdm.makeElement {
      name = newName,
      attributes = newAttrs,
      namespaces = newNs,
      children = newChildren,
      baseUri = Xdm.baseUri n
    }

  (* ---- Option lookup helpers ---- *)

  fun lookupOpt (opts : (XmlName.qname * Xdm.seq) list, loc : string) : Xdm.seq option =
    case List.find (fn (q, _) => #uri q = NONE andalso #localName q = loc) opts of
      SOME (_, s) => SOME s
    | NONE => NONE

  fun optString (opts : (XmlName.qname * Xdm.seq) list, loc : string) : string option =
    case lookupOpt (opts, loc) of
      NONE => NONE
    | SOME s =>
        if Xdm.isEmpty s then NONE
        else SOME (seqToSimpleString s)

  fun reqOptString (step : string, opts : (XmlName.qname * Xdm.seq) list, loc : string) : string =
    case optString (opts, loc) of
      SOME s => s
    | NONE => fail ("XS0018", step ^ ": required option '" ^ loc ^ "' not supplied")

  fun optBool (opts : (XmlName.qname * Xdm.seq) list, loc : string, defaultVal : bool) : bool =
    case lookupOpt (opts, loc) of
      NONE => defaultVal
    | SOME s =>
        (case Xdm.head s of
           NONE => defaultVal
         | SOME (Xdm.Atomic a) =>
             (case #value a of
                XdmAtomic.ABool b => b
              | XdmAtomic.AString str => parseBoolAttr (loc, str)
              | XdmAtomic.AUntyped str => parseBoolAttr (loc, str)
              | _ => XPathEval.ebv s)
         | SOME _ => XPathEval.ebv s)

  fun optInt (opts : (XmlName.qname * Xdm.seq) list, loc : string, defaultVal : int) : int =
    case lookupOpt (opts, loc) of
      NONE => defaultVal
    | SOME s =>
        let val str = trim (seqToSimpleString s)
        in
          if str = "" then defaultVal
          else parseStrictInt ("Option '" ^ loc ^ "'", str)
        end

  fun optQName (nsCtx : (string * string) list, opts : (XmlName.qname * Xdm.seq) list, loc : string) : XmlName.qname option =
    case lookupOpt (opts, loc) of
      NONE => NONE
    | SOME s =>
        (case Xdm.head s of
           NONE => NONE
         | SOME (Xdm.Atomic a) =>
             (case #value a of
                XdmAtomic.AQName q => SOME q
              | _ => SOME (parseQName (nsCtx, XdmAtomic.canonicalString a)))
         | SOME it => SOME (parseQName (nsCtx, XPathEval.stringValueOfItem it)))

  fun optQNameNoDefault (nsCtx : (string * string) list, opts : (XmlName.qname * Xdm.seq) list, loc : string) : XmlName.qname option =
    case lookupOpt (opts, loc) of
      NONE => NONE
    | SOME s =>
        (case Xdm.head s of
           NONE => NONE
         | SOME (Xdm.Atomic a) =>
             (case #value a of
                XdmAtomic.AQName q => SOME q
              | _ => SOME (parseQNameNoDefault (nsCtx, XdmAtomic.canonicalString a)))
         | SOME it => SOME (parseQNameNoDefault (nsCtx, XPathEval.stringValueOfItem it)))

  fun optMap (opts : (XmlName.qname * Xdm.seq) list, loc : string) : Xdm.xdm_map option =
    case lookupOpt (opts, loc) of
      NONE => NONE
    | SOME s =>
        (case Xdm.head s of
           NONE => NONE
         | SOME (Xdm.Map m) => SOME m
         | SOME _ => fail ("XD0036", "Option '" ^ loc ^ "' expects a map"))

  fun getPortDocs (inputs : (string * port_doc list) list, port : string) : port_doc list =
    case List.find (fn (p, _) => p = port) inputs of
      SOME (_, docs) => docs
    | NONE => []

  fun reqSingleDoc (step : string, inputs : (string * port_doc list) list, port : string) : port_doc =
    case getPortDocs (inputs, port) of
      [d] => d
    | [] => fail ("XD0006", step ^ ": expected 1 document on port '" ^ port ^ "', got 0")
    | ds => fail ("XD0006", step ^ ": expected 1 document on port '" ^ port ^ "', got " ^ Int.toString (List.length ds))

  (* ---- Error XML builder for p:catch ---- *)

  fun makeErrorsDoc (code : XmlName.qname, message : string, stepNameOpt : string option) : port_doc =
    let
      val codePrefix =
        case #prefix code of
          SOME p => p
        | NONE =>
            if #uri code = SOME errNs then "err"
            else if #uri code = SOME xqtErrNs then "err"
            else ""
      val codeLex =
        if codePrefix <> "" then codePrefix ^ ":" ^ #localName code
        else #localName code
      val errAttrs =
        [Xdm.makeAttribute {name = plainQName "code", value = codeLex}] @
        (case stepNameOpt of
           SOME sn => [Xdm.makeAttribute {name = plainQName "name", value = sn}]
         | NONE => [])
      val errNsDecls =
        [(SOME "c", cNs)] @
        (case #uri code of
           SOME u => if codePrefix <> "" then [(SOME codePrefix, u)] else []
         | NONE => [])
      val errEl = Xdm.makeElement {
        name = cQName "error",
        attributes = errAttrs,
        namespaces = errNsDecls,
        children = if message = "" then [] else [Xdm.makeText message],
        baseUri = NONE
      }
      val errorsEl = Xdm.makeElement {
        name = cQName "errors",
        attributes = [],
        namespaces = errNsDecls,
        children = [errEl],
        baseUri = NONE
      }
    in
      xmlDoc (Xdm.makeDocument {baseUri = NONE, children = [errorsEl]})
    end
end
