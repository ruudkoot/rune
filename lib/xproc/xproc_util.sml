(* Utility helpers for XProc 3.0: content-type handling, port_doc constructors,
   JSON/XDM codecs, Base64, QName parsing, XPath evaluation, match patterns,
   and XDM tree utilities (docs/plans/lib/xml-part2.md, M12). *)

structure XProcUtil =
struct
  open XProcAst

  (* ---- String and ASCII helpers ---- *)

  fun trim (s : string) : string =
    let
      val n = size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun toLowerAscii (s : string) : string =
    String.map Char.toLower s

  fun splitTokens (s : string) : string list =
    String.tokens Char.isSpace s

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
    let
      val n = size ct
      fun findSemi i =
        if i >= n then n
        else if String.sub (ct, i) = #";" then i
        else findSemi (i + 1)
      val semi = findSemi 0
    in
      toLowerAscii (trim (String.substring (ct, 0, semi)))
    end

  fun charsetParam (ct : string) : Encoding.scheme option =
    let
      val parts = String.fields (fn c => c = #";") ct
      fun findCharset [] = NONE
        | findCharset (p :: ps) =
            let
              val t = trim p
              val n = size t
              fun findEq i = if i >= n then NONE else if String.sub (t, i) = #"=" then SOME i else findEq (i + 1)
            in
              case findEq 0 of
                SOME eq =>
                  let
                    val k = toLowerAscii (trim (String.substring (t, 0, eq)))
                    val v0 = trim (String.extract (t, eq + 1, NONE))
                    val v =
                      if size v0 >= 2 andalso String.sub (v0, 0) = #"\"" andalso String.sub (v0, size v0 - 1) = #"\"" then
                        String.substring (v0, 1, size v0 - 2)
                      else v0
                  in
                    if k = "charset" then Encoding.fromName v
                    else findCharset ps
                  end
              | NONE => findCharset ps
            end
    in
      case parts of
        _ :: rest => findCharset rest
      | [] => NONE
    end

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

  (* ---- Base64 (RFC 4648) ---- *)

  val b64Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

  fun base64Encode (bv : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length bv
      fun bAt i = Word8.toInt (Word8Vector.sub (bv, i))
      fun ch idx = String.sub (b64Alphabet, idx)
      fun loop (i : int, acc : char list) : string =
        if i >= n then String.implode (List.rev acc)
        else
          let
            val b0 = bAt i
            val has1 = i + 1 < n
            val has2 = i + 2 < n
            val b1 = if has1 then bAt (i + 1) else 0
            val b2 = if has2 then bAt (i + 2) else 0
            val c0 = ch (b0 div 4)
            val c1 = ch (((b0 mod 4) * 16) + (b1 div 16))
            val c2 = if has1 then ch (((b1 mod 16) * 4) + (b2 div 64)) else #"="
            val c3 = if has2 then ch (b2 mod 64) else #"="
          in
            loop (i + 3, c3 :: c2 :: c1 :: c0 :: acc)
          end
    in
      loop (0, [])
    end

  fun base64Val (c : char) : int option =
    let val code = Char.ord c
    in
      if code >= 65 andalso code <= 90 then SOME (code - 65)
      else if code >= 97 andalso code <= 122 then SOME (code - 97 + 26)
      else if code >= 48 andalso code <= 57 then SOME (code - 48 + 52)
      else if c = #"+" then SOME 62
      else if c = #"/" then SOME 63
      else NONE
    end

  fun base64Decode (src : string) : Word8Vector.vector =
    let
      val chars = List.filter (fn c => not (Char.isSpace c)) (String.explode src)
      val len = List.length chars
      val () =
        if len mod 4 <> 0 then
          fail ("XC0071", "Invalid Base64 length (must be a multiple of 4)")
        else ()
      fun loop ([], acc) = Word8Vector.fromList (List.rev acc)
        | loop (c0 :: c1 :: c2 :: c3 :: rest, acc) =
            (case (base64Val c0, base64Val c1) of
               (SOME v0, SOME v1) =>
                 let
                   val byte0 = Word8.fromInt (v0 * 4 + (v1 div 16))
                 in
                   if c2 = #"=" then
                     if c3 = #"=" andalso null rest then
                       Word8Vector.fromList (List.rev (byte0 :: acc))
                     else
                       fail ("XC0071", "Invalid Base64 padding")
                   else
                     (case base64Val c2 of
                        NONE => fail ("XC0071", "Invalid Base64 character")
                      | SOME v2 =>
                          let val byte1 = Word8.fromInt (((v1 mod 16) * 16) + (v2 div 4))
                          in
                            if c3 = #"=" then
                              if null rest then
                                Word8Vector.fromList (List.rev (byte1 :: byte0 :: acc))
                              else
                                fail ("XC0071", "Invalid Base64 padding before end")
                            else
                              (case base64Val c3 of
                                 NONE => fail ("XC0071", "Invalid Base64 character")
                               | SOME v3 =>
                                   let val byte2 = Word8.fromInt (((v2 mod 4) * 64) + v3)
                                   in loop (rest, byte2 :: byte1 :: byte0 :: acc) end)
                          end)
                 end
             | _ => fail ("XC0071", "Invalid Base64 character"))
        | loop _ = fail ("XC0071", "Invalid Base64 data")
    in
      loop (chars, [])
    end

  (* ---- JSON <-> XDM conversions ---- *)

  fun jsonValToXdmSeq (v : Json.value) : Xdm.seq =
    case v of
      Json.Null => Xdm.empty
    | Json.Bool b => seqBool b
    | Json.Number numStr =>
        let
          val a =
            XdmAtomic.parseLexical (XdmAtomic.Double, numStr)
            handle _ => mkDoubleAtomic 0.0
        in
          Xdm.singleton (Xdm.Atomic a)
        end
    | Json.String s => seqString s
    | Json.Array elems =>
        Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.map jsonValToXdmSeq elems)))
    | Json.Object members =>
        let
          fun addMember ((k, mv), acc) =
            let val keyA = mkStringAtomic k
            in
              if Xdm.mapContains (acc, keyA) then acc
              else Xdm.mapPut (acc, keyA, jsonValToXdmSeq mv)
            end
        in
          Xdm.singleton (Xdm.Map (List.foldl addMember Xdm.mapEmpty members))
        end

  fun parseJsonToDoc (ct : string, props : Xdm.xdm_map, src : string) : port_doc =
    let
      val jv =
        Json.decode src
        handle Json.Syntax (off, msg) =>
          fail ("XD0057", "Invalid JSON at offset " ^ Int.toString off ^ ": " ^ msg)
      val it =
        case jv of
          Json.Null => jsonNullItem
        | _ =>
            (case Xdm.head (jsonValToXdmSeq jv) of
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
               else refUri
             end
             handle Uri.InvalidUri _ => refUri)
    end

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
              val keyStr =
                case Xdm.head propS of
                  SOME (Xdm.Atomic a) =>
                    (case #value a of
                       XdmAtomic.AQName q =>
                         (case getPropQName (m, q) of SOME v => "" | NONE => #localName q)
                     | _ => XdmAtomic.canonicalString a)
                | SOME it => XPathEval.stringValueOfItem it
                | NONE => ""
            in
              case Xdm.head propS of
                SOME (Xdm.Atomic a) =>
                  (case #value a of
                     XdmAtomic.AQName q => Option.getOpt (getPropQName (m, q), Xdm.empty)
                   | _ =>
                       let val q = parseQNameNoDefault (nsCtx, keyStr) handle _ => plainQName keyStr
                       in Option.getOpt (getPropQName (m, q), Xdm.empty) end)
              | _ => Option.getOpt (getProp (m, keyStr), Xdm.empty)
            end
        | _ => Xdm.empty

      fun fnSysProp (_, args) =
        let
          val raw =
            case args of
              [s] =>
                (case Xdm.head s of
                   SOME (Xdm.Atomic a) =>
                     (case #value a of
                        XdmAtomic.AQName q => #localName q
                      | _ => XdmAtomic.canonicalString a)
                 | SOME it => XPathEval.stringValueOfItem it
                 | NONE => "")
            | _ => ""
          val loc =
            let
              val q = parseQNameNoDefault (nsCtx, raw) handle _ => plainQName raw
            in #localName q end
        in
          case loc of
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

  (* ---- XSLT/XPath selection pattern matching ---- *)

  fun splitTopLevelUnion (pat : string) : string list =
    let
      val n = size pat
      fun loop (i, start, pDepth, bDepth, acc) =
        if i >= n then
          List.rev (trim (String.substring (pat, start, n - start)) :: acc)
        else
          let val c = String.sub (pat, i)
          in
            if c = #"'" orelse c = #"\"" then
              let
                fun skip j =
                  if j >= n then j
                  else if String.sub (pat, j) = c then j + 1
                  else skip (j + 1)
              in loop (skip (i + 1), start, pDepth, bDepth, acc) end
            else if c = #"(" then loop (i + 1, start, pDepth + 1, bDepth, acc)
            else if c = #")" then loop (i + 1, start, Int.max (0, pDepth - 1), bDepth, acc)
            else if c = #"[" then loop (i + 1, start, pDepth, bDepth + 1, acc)
            else if c = #"]" then loop (i + 1, start, pDepth, Int.max (0, bDepth - 1), acc)
            else if c = #"|" andalso pDepth = 0 andalso bDepth = 0 then
              let val part = trim (String.substring (pat, start, i - start))
              in loop (i + 1, i + 1, 0, 0, part :: acc) end
            else loop (i + 1, start, pDepth, bDepth, acc)
          end
    in
      List.filter (fn s => s <> "") (loop (0, 0, 0, 0, []))
    end

  fun matchNodes (sc : XPath.static_context, dc : XPath.dynamic_context, docNode : Xdm.node, pattern : string) : Xdm.node list =
    let
      val rootN = ensureDocNode docNode
      val dcRoot = XPath.withContextItem (Xdm.Node rootN) dc
      val branches = splitTopLevelUnion pattern
      fun evalBranch (b : string) : Xdm.node list =
        if b = "/" orelse b = "document-node()" then [rootN]
        else if b = "." then rootN :: Xdm.descendants rootN
        else
          let
            val expr =
              if String.isPrefix "/" b orelse String.isPrefix "id(" b orelse String.isPrefix "key(" b then
                b
              else if String.isPrefix "." b then
                "descendant-or-self::node()/self::node()" ^ String.extract (b, 1, NONE)
              else
                "descendant-or-self::node()/" ^ b
            val seq = evalXPath (sc, dcRoot, expr)
          in
            List.mapPartial (fn Xdm.Node n => SOME n | _ => NONE) (Xdm.toList seq)
          end
      val allMatched = List.concat (List.map evalBranch branches)
    in
      XPathEval.sortDocumentOrder allMatched
    end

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
          else
            case Int.fromString str of
              SOME n => n
            | NONE => fail ("XD0036", "Option '" ^ loc ^ "' expects integer, got '" ^ str ^ "'")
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
