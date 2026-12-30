(* Pure-value XMLA 1.1 (`Discover` `MDSCHEMA_*` / `Execute` SOAP / `MDDataSet`
   multi-axis `CellSet` XML / `RowSet` tabular XML) codec and request-response
   dispatcher over `lib/xml` with zero socket or network dependencies.

   Implements: CUBE_XMLA *)
structure CubeXmla :> CUBE_XMLA =
struct
  (* ---- Types & Exceptions ---- *)

  datatype discover_type =
      MdSchemaCubes
    | MdSchemaDimensions
    | MdSchemaHierarchies
    | MdSchemaLevels
    | MdSchemaMembers
    | MdSchemaMeasures
    | MdSchemaProperties
    | DbSchemaCatalogs
    | DiscoverDatasources
    | DiscoverLiterals
    | DiscoverKeywords

  datatype xmla_request =
      DiscoverReq of {
        reqType : discover_type,
        restrictions : (string * string) list,
        properties : (string * string) list
      }
    | ExecuteReq of {
        statement : string,
        properties : (string * string) list
      }

  datatype xmla_response =
      RowSetResp of Rel.t
    | MdDataSetResp of CellSet.t
    | EmptyResp
    | FaultResp of {faultCode : string, faultString : string}

  exception XmlaError of string

  (* ---- Namespace Constants ---- *)

  val nsSoap11 = "http://schemas.xmlsoap.org/soap/envelope/"
  val nsXmla = "urn:schemas-microsoft-com:xml-analysis"
  val nsRowset = "urn:schemas-microsoft-com:xml-analysis:rowset"
  val nsMdDataSet = "urn:schemas-microsoft-com:xml-analysis:mddataset"
  val nsEmpty = "urn:schemas-microsoft-com:xml-analysis:empty"
  val nsXsi = "http://www.w3.org/2001/XMLSchema-instance"
  val nsXsd = "http://www.w3.org/2001/XMLSchema"
  val nsSql = "urn:schemas-microsoft-com:xml-sql"
  val nsRune = "urn:rune:cube:xmla"

  val soapNs = XmlBuild.ns {prefix = SOME "soap", uri = nsSoap11}
  val xsiNs = XmlBuild.ns {prefix = SOME "xsi", uri = nsXsi}
  val xsdNs = XmlBuild.ns {prefix = SOME "xsd", uri = nsXsd}
  val sqlNs = XmlBuild.ns {prefix = SOME "sql", uri = nsSql}
  val runeNs = XmlBuild.ns {prefix = SOME "rune", uri = nsRune}

  (* ---- String, Numeric & XML Tree Helpers ---- *)

  val lowerAscii = CubeUtil.lowerAscii
  val upperAscii = CubeUtil.upperAscii
  val trimAscii = CubeUtil.trimAscii
  val tildeToMinus = CubeUtil.tildeToMinus
  val intStr = CubeUtil.intStr
  val int64Str = CubeUtil.int64Str
  val stripBrackets = CubeUtil.stripBrackets
  val eqCi = CubeUtil.eqCi
  val parseBoolStr = CubeUtil.parseXmlBoolStr
  val formatRealXml = CubeXmlUtil.formatRealXml
  val elLocalName = CubeXmlUtil.elLocalName
  val elLocalLower = CubeXmlUtil.elLocalLower
  val childElements = CubeXmlUtil.childElements
  val childElementsNamed = CubeXmlUtil.childElementsNamed
  val firstChildNamed = CubeXmlUtil.firstChildNamed
  val elementText = CubeXmlUtil.elementText
  val findAttr = CubeXmlUtil.findAttr
  val findAttrUri = CubeXmlUtil.findAttrUri
  val rejectUnexpandedEntities = CubeXmlUtil.rejectUnexpandedEntities XmlaError

  fun bracket (s : string) : string =
    let
      val n = String.size s
      fun hasR i =
        if i >= n then false
        else if String.sub (s, i) = #"]" then true
        else hasR (i + 1)
    in
      if not (hasR 0) then "[" ^ s ^ "]"
      else "[" ^ String.translate (fn #"]" => "]]" | c => String.str c) s ^ "]"
    end

  fun parseXmlSignedDigits (s : string) : string option =
    let
      val t = trimAscii s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          val (neg, startIdx) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
        in
          if startIdx >= n then NONE
          else
            let
              fun allDigits i =
                if i >= n then true
                else Char.isDigit (String.sub (t, i)) andalso allDigits (i + 1)
            in
              if not (allDigits startIdx) then NONE
              else
                let val mag = String.substring (t, startIdx, n - startIdx)
                in SOME (if neg then "~" ^ mag else mag) end
            end
        end
    end

  fun parseSignedInt (s : string) : int option =
    case parseXmlSignedDigits s of
      NONE => NONE
    | SOME smlStr => (Int.fromString smlStr handle General.Overflow => NONE)

  fun parseSignedInt64 (s : string) : Int64.int option =
    case parseXmlSignedDigits s of
      NONE => NONE
    | SOME smlStr => (Int64.fromString smlStr handle General.Overflow => NONE)

  fun parseRealXml (s : string) : real option =
    let
      val t = trimAscii s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        case lowerAscii t of
          "nan" => SOME (0.0 / 0.0)
        | "inf" => SOME (1.0 / 0.0)
        | "+inf" => SOME (1.0 / 0.0)
        | "-inf" => SOME (~1.0 / 0.0)
        | _ =>
            let
              val (neg, i0) =
                case String.sub (t, 0) of
                  #"-" => (true, 1)
                | #"+" => (false, 1)
                | _ => (false, 0)
              fun scanDigs i =
                if i < n andalso Char.isDigit (String.sub (t, i)) then scanDigs (i + 1)
                else i
              val i1 = scanDigs i0
              val intCount = i1 - i0
              val (hasDot, i2, fracCount) =
                if i1 < n andalso String.sub (t, i1) = #"." then
                  let val ia = scanDigs (i1 + 1)
                  in (true, ia, ia - (i1 + 1)) end
                else (false, i1, 0)
            in
              if intCount = 0 andalso fracCount = 0 then NONE
              else
                let
                  val (expOk, i3) =
                    if i2 < n andalso (String.sub (t, i2) = #"e" orelse String.sub (t, i2) = #"E") then
                      let
                        val ie0 = i2 + 1
                        val ie1 =
                          if ie0 < n andalso (String.sub (t, ie0) = #"+" orelse String.sub (t, ie0) = #"-") then
                            ie0 + 1
                          else ie0
                        val ie2 = scanDigs ie1
                      in
                        (ie2 > ie1, ie2)
                      end
                    else (true, i2)
                in
                  if not expOk orelse i3 <> n then NONE
                  else
                    let
                      val intPart = if intCount = 0 then "0" else String.substring (t, i0, intCount)
                      val fracPart =
                        if not hasDot then ""
                        else if fracCount = 0 then ".0"
                        else String.substring (t, i1, fracCount + 1)
                      val expPart =
                        if i2 < n then String.substring (t, i2, n - i2)
                        else ""
                      val norm = (if neg then "-" else "") ^ intPart ^ fracPart ^ expPart
                    in
                      Real.fromString norm
                    end
                end
            end
    end

  fun sanitizeXmlText (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if b < 0x80 then
              (if XmlName.isChar (XmlName.V1_0, b) then CharBuf.pushChar (buf, String.sub (s, i))
               else CharBuf.pushChar (buf, #"?");
               loop (i + 1))
            else
              case Utf8.decode (s, i) of
                NONE => (CharBuf.pushChar (buf, #"?"); loop (i + 1))
              | SOME (cp, w) =>
                  (if XmlName.isChar (XmlName.V1_0, cp) then
                     CharBuf.pushString (buf, String.substring (s, i, w))
                   else CharBuf.pushChar (buf, #"?");
                   loop (i + w))
          end
    in
      loop 0
    end

  fun rejectDoctype (doc : Xml.document) : unit =
    case #doctype doc of
      SOME _ => raise XmlaError "DTD declarations are forbidden in SOAP/XMLA messages"
    | NONE => ()

  fun parseXmlStrict (limits : CubeVal.limits) (xml : string) : Xml.document =
    let
      val doc = CubeXmlUtil.parseXmlWithLimits XmlaError limits "XMLA" xml
      val () = rejectDoctype doc
    in
      doc
    end

  (* ---- SOAP Request Parsing ---- *)

  fun parseDiscoverType (s : string) : discover_type =
    case upperAscii (trimAscii s) of
      "MDSCHEMA_CUBES" => MdSchemaCubes
    | "MDSCHEMA_DIMENSIONS" => MdSchemaDimensions
    | "MDSCHEMA_HIERARCHIES" => MdSchemaHierarchies
    | "MDSCHEMA_LEVELS" => MdSchemaLevels
    | "MDSCHEMA_MEMBERS" => MdSchemaMembers
    | "MDSCHEMA_MEASURES" => MdSchemaMeasures
    | "MDSCHEMA_PROPERTIES" => MdSchemaProperties
    | "DBSCHEMA_CATALOGS" => DbSchemaCatalogs
    | "DISCOVER_DATASOURCES" => DiscoverDatasources
    | "DISCOVER_LITERALS" => DiscoverLiterals
    | "DISCOVER_KEYWORDS" => DiscoverKeywords
    | other => raise XmlaError ("Unsupported XMLA Discover RequestType '" ^ other ^ "'")

  fun extractKvList (parentOpt : Xml.element option, innerNameLower : string) : (string * string) list =
    case parentOpt of
      NONE => []
    | SOME outer =>
        let
          val target =
            case firstChildNamed (outer, innerNameLower) of
              SOME inner => inner
            | NONE => outer
        in
          List.map (fn ch => (elLocalName ch, trimAscii (elementText ch))) (childElements target)
        end

  fun checkOptionalUri (ctx : string, expectedUri : string, e : Xml.element) : unit =
    case #uri (#name e) of
      NONE => ()
    | SOME u =>
        if u = "" orelse u = expectedUri then ()
        else raise XmlaError ("Unexpected namespace '" ^ u ^ "' on <" ^ elLocalName e ^ "> in " ^ ctx)

  fun parseSoapRequestWith (limits : CubeVal.limits) (xml : string) : xmla_request =
    let
      val doc = parseXmlStrict limits xml
      val env = #root doc
      val () =
        if elLocalLower env <> "envelope" then
          raise XmlaError ("Expected SOAP <Envelope>, got <" ^ elLocalName env ^ ">")
        else checkOptionalUri ("SOAP Envelope", nsSoap11, env)
      val body =
        case firstChildNamed (env, "body") of
          SOME b => (checkOptionalUri ("SOAP Body", nsSoap11, b); b)
        | NONE => raise XmlaError "SOAP <Envelope> missing required <Body>"
      val bodyChildren = childElements body
      val opEl =
        case bodyChildren of
          [single] => single
        | [] => raise XmlaError "SOAP <Body> is empty"
        | _ => raise XmlaError "SOAP <Body> must contain exactly one XMLA operation (<Discover> or <Execute>)"
    in
      case elLocalLower opEl of
        "discover" =>
          let
            val () = checkOptionalUri ("XMLA Discover", nsXmla, opEl)
            val reqTypeEl =
              case firstChildNamed (opEl, "requesttype") of
                SOME e => e
              | NONE => raise XmlaError "<Discover> missing required <RequestType>"
            val reqType = parseDiscoverType (elementText reqTypeEl)
            val restrictions = extractKvList (firstChildNamed (opEl, "restrictions"), "restrictionlist")
            val properties = extractKvList (firstChildNamed (opEl, "properties"), "propertylist")
          in
            DiscoverReq {
              reqType = reqType,
              restrictions = restrictions,
              properties = properties
            }
          end
      | "execute" =>
          let
            val () = checkOptionalUri ("XMLA Execute", nsXmla, opEl)
            val cmdEl =
              case firstChildNamed (opEl, "command") of
                SOME e => e
              | NONE => raise XmlaError "<Execute> missing required <Command>"
            val stmtEl =
              case firstChildNamed (cmdEl, "statement") of
                SOME e => e
              | NONE => raise XmlaError "<Execute>/<Command> missing required <Statement>"
            val properties = extractKvList (firstChildNamed (opEl, "properties"), "propertylist")
          in
            ExecuteReq {
              statement = elementText stmtEl,
              properties = properties
            }
          end
      | other =>
          raise XmlaError ("Expected <Discover> or <Execute> inside SOAP <Body>, got <" ^ other ^ ">")
    end

  fun parseSoapRequest (xml : string) : xmla_request =
    parseSoapRequestWith CubeVal.defaultLimits xml

  (* ---- XML Name Escaping (_xHHHH_) for RowSet Columns ---- *)

  fun isAsciiAlpha (c : char) : bool =
    (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z")

  fun isAsciiDigit (c : char) : bool =
    c >= #"0" andalso c <= #"9"

  fun isHexDigit (c : char) : bool =
    isAsciiDigit c orelse (c >= #"a" andalso c <= #"f") orelse (c >= #"A" andalso c <= #"F")

  fun hexVal (c : char) : int =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then 10 + Char.ord c - Char.ord #"a"
    else 10 + Char.ord c - Char.ord #"A"

  fun hex4 (code : int) : string =
    let
      val digits = "0123456789ABCDEF"
      fun d shift = String.sub (digits, IntInf.toInt (IntInf.andb (IntInf.~>> (IntInf.fromInt code, Word.fromInt shift), IntInf.fromInt 15)))
    in
      "_x" ^ String.implode [d 12, d 8, d 4, d 0] ^ "_"
    end

  fun isSimpleNameStart (cp : int) : bool =
    (cp >= 0x41 andalso cp <= 0x5A) orelse (cp >= 0x61 andalso cp <= 0x7A)
    orelse cp = 0x5F (* '_' *)
    orelse (cp >= 0xC0 andalso XmlName.isNameStartChar cp)

  fun isSimpleNameChar (cp : int) : bool =
    isSimpleNameStart cp orelse (cp >= 0x30 andalso cp <= 0x39)
    orelse cp = 0x2D (* '-' *) orelse cp = 0x2E (* '.' *)
    orelse (cp >= 0xB7 andalso XmlName.isNameChar cp)

  fun encodeXmlColName (s : string) : string =
    let
      val n = String.size s
    in
      if n = 0 then "_x0000_"
      else
        let
          val buf = CharBuf.new (n + 16)
          fun isEscapedSeqAt i =
            i + 6 < n
            andalso String.sub (s, i) = #"_"
            andalso String.sub (s, i + 1) = #"x"
            andalso isHexDigit (String.sub (s, i + 2))
            andalso isHexDigit (String.sub (s, i + 3))
            andalso isHexDigit (String.sub (s, i + 4))
            andalso isHexDigit (String.sub (s, i + 5))
            andalso String.sub (s, i + 6) = #"_"
          fun loop (i, first) =
            if i >= n then ()
            else
              case Utf8.decode (s, i) of
                NONE =>
                  let val b = Char.ord (String.sub (s, i))
                  in
                    CharBuf.pushString (buf, hex4 b);
                    loop (i + 1, false)
                  end
              | SOME (cp, width) =>
                  let val nextI = i + width
                  in
                    if cp = 0x5F andalso isEscapedSeqAt i then
                      (CharBuf.pushString (buf, "_x005F_");
                       loop (nextI, false))
                    else if (if first then isSimpleNameStart cp else isSimpleNameChar cp) then
                      (CharBuf.pushString (buf, String.substring (s, i, width));
                       loop (nextI, false))
                    else if cp <= 0xFFFF then
                      (CharBuf.pushString (buf, hex4 cp);
                       loop (nextI, false))
                    else
                      let
                        val u = cp - 0x10000
                        val hi = 0xD800 + (u div 1024)
                        val lo = 0xDC00 + (u mod 1024)
                      in
                        CharBuf.pushString (buf, hex4 hi);
                        CharBuf.pushString (buf, hex4 lo);
                        loop (nextI, false)
                      end
                  end
          val () = loop (0, true)
          val res = CharBuf.toString buf
        in
          if XmlName.isNCName res then res else "_x005F_" ^ res
        end
    end

  fun decodeXmlColName (s : string) : string =
    if s = "_x0000_" then ""
    else
      let
        val n = String.size s
        val buf = CharBuf.new n
        fun hexAt i =
          if i + 6 < n
             andalso String.sub (s, i) = #"_"
             andalso (String.sub (s, i + 1) = #"x" orelse String.sub (s, i + 1) = #"X")
             andalso isHexDigit (String.sub (s, i + 2))
             andalso isHexDigit (String.sub (s, i + 3))
             andalso isHexDigit (String.sub (s, i + 4))
             andalso isHexDigit (String.sub (s, i + 5))
             andalso String.sub (s, i + 6) = #"_"
          then
            SOME (hexVal (String.sub (s, i + 2)) * 4096
                  + hexVal (String.sub (s, i + 3)) * 256
                  + hexVal (String.sub (s, i + 4)) * 16
                  + hexVal (String.sub (s, i + 5)))
          else NONE
        fun loop i =
          if i >= n then CharBuf.toString buf
          else
            case hexAt i of
              SOME code =>
                if code = 0 then loop (i + 7)
                else if code >= 0xD800 andalso code <= 0xDBFF then
                  (case hexAt (i + 7) of
                     SOME lo =>
                       if lo >= 0xDC00 andalso lo <= 0xDFFF then
                         let val cp = 0x10000 + (code - 0xD800) * 1024 + (lo - 0xDC00)
                         in
                           CharBuf.pushString (buf, Utf8.encode cp);
                           loop (i + 14)
                         end
                       else
                         (CharBuf.pushString (buf, String.substring (s, i, 7));
                          loop (i + 7))
                   | NONE =>
                       (CharBuf.pushString (buf, String.substring (s, i, 7));
                        loop (i + 7)))
                else if code >= 0xDC00 andalso code <= 0xDFFF then
                  (CharBuf.pushString (buf, String.substring (s, i, 7));
                   loop (i + 7))
                else
                  (CharBuf.pushString (buf, Utf8.encode code);
                   loop (i + 7))
            | NONE =>
                (CharBuf.pushChar (buf, String.sub (s, i));
                 loop (i + 1))
      in
        loop 0
      end

  (* ---- Rel.t <-> XMLA RowSet Codec ---- *)

  fun colKindToXsdAndRune (k : RelCol.col_kind) : string * string =
    case k of
      RelCol.KInt => ("xsd:int", "int")
    | RelCol.KInt64 => ("xsd:long", "int64")
    | RelCol.KReal => ("xsd:double", "real")
    | RelCol.KBool => ("xsd:boolean", "bool")
    | RelCol.KString => ("xsd:string", "string")
    | RelCol.KDate => ("xsd:date", "date")
    | RelCol.KInstant => ("xsd:dateTime", "instant")
    | RelCol.KRational => ("xsd:decimal", "rational")
    | RelCol.KList _ => ("xsd:string", "string")
    | RelCol.KCustom _ => ("xsd:string", "string")

  fun kindFromTags (runeKindOpt : string option, xsdTypeOpt : string option) : RelCol.col_kind =
    case Option.map (lowerAscii o trimAscii) runeKindOpt of
      SOME "int" => RelCol.KInt
    | SOME "int64" => RelCol.KInt64
    | SOME "real" => RelCol.KReal
    | SOME "bool" => RelCol.KBool
    | SOME "string" => RelCol.KString
    | SOME "date" => RelCol.KDate
    | SOME "instant" => RelCol.KInstant
    | SOME "rational" => RelCol.KRational
    | _ =>
        (case Option.map (lowerAscii o trimAscii) xsdTypeOpt of
           SOME "xsd:int" => RelCol.KInt
         | SOME "xsd:integer" => RelCol.KInt
         | SOME "xsd:long" => RelCol.KInt64
         | SOME "xsd:double" => RelCol.KReal
         | SOME "xsd:float" => RelCol.KReal
         | SOME "xsd:boolean" => RelCol.KBool
         | SOME "xsd:date" => RelCol.KDate
         | SOME "xsd:datetime" => RelCol.KInstant
         | SOME "xsd:decimal" => RelCol.KRational
         | _ => RelCol.KString)

  fun makeUniqueXmlColNames (cols : RelCol.col_data list) : (RelCol.col_data * string) list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (cd :: rest, used, acc) =
            let
              val base = encodeXmlColName (RelCol.dataName cd)
              fun pick cand k =
                if not (StringSet.member (used, cand)) then cand
                else pick (base ^ "_" ^ Int.toString k) (k + 1)
              val xmlName = pick base 1
            in
              go (rest, StringSet.add (used, xmlName), (cd, xmlName) :: acc)
            end
    in
      go (cols, StringSet.empty, [])
    end

  fun formatColCell (cd : RelCol.col_data, rowIdx : int) : string option =
    if RelCol.isNullAt (cd, rowIdx) then NONE
    else
      let val nm = RelCol.dataName cd
      in
        case RelCol.dataKind cd of
          RelCol.KInt => SOME (intStr (RelCol.get (RelCol.int nm) (cd, rowIdx)))
        | RelCol.KInt64 => SOME (int64Str (RelCol.get (RelCol.int64 nm) (cd, rowIdx)))
        | RelCol.KReal => SOME (formatRealXml (RelCol.get (RelCol.real nm) (cd, rowIdx)))
        | RelCol.KBool => SOME (if RelCol.get (RelCol.bool nm) (cd, rowIdx) then "true" else "false")
        | RelCol.KString => SOME (RelCol.get (RelCol.string nm) (cd, rowIdx))
        | RelCol.KDate => SOME (CalendarFormat.toIsoDate (RelCol.get (RelCol.date nm) (cd, rowIdx)))
        | RelCol.KInstant => SOME (CalendarFormat.toRfc3339Utc (RelCol.get (RelCol.instant nm) (cd, rowIdx)))
        | RelCol.KRational => SOME (Rational.toString (RelCol.get (RelCol.rational nm) (cd, rowIdx)))
        | _ => RelCol.showOptAt (cd, rowIdx)
      end

  fun relToRowSet (rel : Rel.t) : Xml.document =
    let
      val mat = Rel.materialize rel
      val nr = Rel.nrows mat
      val colPairs = makeUniqueXmlColNames (Rel.columns mat)
      val rowsetNs = XmlBuild.ns {prefix = NONE, uri = nsRowset}

      val schemaFieldEls =
        List.map (fn (cd, xmlNm) =>
          let
            val origName = RelCol.dataName cd
            val (xsdTy, runeTy) = colKindToXsdAndRune (RelCol.dataKind cd)
          in
            #node xsdNs "element"
              [XmlBuild.attr ("name", xmlNm),
               XmlBuild.attr ("type", xsdTy),
               XmlBuild.attr ("minOccurs", "0"),
               #attr sqlNs ("field", sanitizeXmlText origName),
               #attr runeNs ("kind", runeTy)]
              []
          end) colPairs

      val xsdSchemaNode =
        #node xsdNs "schema"
          [XmlBuild.attr ("targetNamespace", nsRowset),
           XmlBuild.attr ("elementFormDefault", "qualified")]
          [#node xsdNs "element" [XmlBuild.attr ("name", "root")]
             [#node xsdNs "complexType" []
                [#node xsdNs "sequence" []
                   [#node xsdNs "element"
                      [XmlBuild.attr ("name", "row"),
                       XmlBuild.attr ("type", "row"),
                       XmlBuild.attr ("minOccurs", "0"),
                       XmlBuild.attr ("maxOccurs", "unbounded")]
                      []]]],
           #node xsdNs "complexType" [XmlBuild.attr ("name", "row")]
             [#node xsdNs "sequence" [] schemaFieldEls]]

      fun buildRow i =
        let
          val fieldNodes =
            List.mapPartial (fn (cd, xmlNm) =>
              case formatColCell (cd, i) of
                NONE => NONE
              | SOME s => SOME (#node rowsetNs xmlNm [] [XmlBuild.txt (sanitizeXmlText s)])) colPairs
        in
          #node rowsetNs "row" [] fieldNodes
        end

      fun collectRows (i, acc) =
        if i >= nr then List.rev acc
        else collectRows (i + 1, buildRow i :: acc)

      val rootEl =
        #el rowsetNs "root"
          [#decl rowsetNs, #decl xsiNs, #decl xsdNs, #decl sqlNs, #decl runeNs]
          (xsdSchemaNode :: collectRows (0, []))
    in
      XmlBuild.doc rootEl
    end

  fun rowSetToRel (doc : Xml.document) : Rel.t =
    let
      val () = rejectDoctype doc
      val root = #root doc
      val () = rejectUnexpandedEntities root
      val () =
        if elLocalLower root <> "root" then
          raise XmlaError ("Expected RowSet <root>, got <" ^ elLocalName root ^ ">")
        else ()

      val children = childElements root

      (* Extract schema columns from <xsd:schema>/<xsd:complexType name="row"> if present *)
      val schemaCols : (string * string * RelCol.col_kind) list =
        case List.find (fn c => elLocalLower c = "schema") children of
          NONE => []
        | SOME schEl =>
            let
              val rowTypeOpt =
                List.find (fn c =>
                  elLocalLower c = "complextype"
                  andalso (case findAttr (c, "name") of
                             SOME nm => lowerAscii (trimAscii nm) = "row"
                           | NONE => false)) (childElements schEl)
            in
              case rowTypeOpt of
                NONE => []
              | SOME ctEl =>
                  let
                    val seqOpt = firstChildNamed (ctEl, "sequence")
                    val fieldEls =
                      case seqOpt of
                        SOME s => childElementsNamed (s, "element")
                      | NONE => childElementsNamed (ctEl, "element")
                  in
                    List.map (fn fEl =>
                      let
                        val xmlNm = Option.getOpt (findAttr (fEl, "name"), "")
                        val origNm =
                          case findAttrUri (fEl, nsSql, "field") of
                            SOME fnm => fnm
                          | NONE =>
                              (case findAttr (fEl, "field") of
                                 SOME fnm => fnm
                               | NONE => decodeXmlColName xmlNm)
                        val runeKind = findAttrUri (fEl, nsRune, "kind")
                        val xsdTy = findAttr (fEl, "type")
                        val kind = kindFromTags (runeKind, xsdTy)
                      in
                        (xmlNm, origNm, kind)
                      end) fieldEls
                  end
            end

      val rowEls = List.filter (fn c => elLocalLower c = "row") children

      val colSpecs : (string * string * RelCol.col_kind) list =
        if not (List.null schemaCols) then schemaCols
        else
          let
            fun addField (fEl : Xml.element, (seen, acc)) =
              let val xmlNm = elLocalName fEl
              in
                if StringSet.member (seen, xmlNm) then (seen, acc)
                else (StringSet.add (seen, xmlNm), (xmlNm, decodeXmlColName xmlNm, RelCol.KString) :: acc)
              end
            val (_, revSpecs) =
              List.foldl (fn (rEl, st) =>
                List.foldl addField st (childElements rEl))
                (StringSet.empty, []) rowEls
          in
            List.rev revSpecs
          end

      fun rowLookupMap (rEl : Xml.element) : string option StringMap.map =
        List.foldl (fn (ch, mp) =>
          let
            val nm = elLocalName ch
            val isNil =
              case findAttrUri (ch, nsXsi, "nil") of
                SOME v => parseBoolStr v = SOME true
              | NONE =>
                  (case findAttr (ch, "nil") of
                     SOME v => parseBoolStr v = SOME true
                   | NONE => false)
            val vOpt = if isNil then NONE else SOME (elementText ch)
          in
            StringMap.insert (mp, nm, vOpt)
          end) StringMap.empty (childElements rEl)

      val rowMaps = List.map rowLookupMap rowEls

      fun getCellStrOpt (mp : string option StringMap.map, xmlNm : string, origNm : string) : string option =
        case StringMap.find (mp, xmlNm) of
          SOME vOpt => vOpt
        | NONE =>
            (case StringMap.find (mp, origNm) of
               SOME vOpt => vOpt
             | NONE => NONE)

      fun buildColData (xmlNm : string, origNm : string, kind : RelCol.col_kind) : RelCol.col_data =
        let
          fun mapRows parseFn =
            List.map (fn mp =>
              case getCellStrOpt (mp, xmlNm, origNm) of
                NONE => NONE
              | SOME s => SOME (parseFn s)) rowMaps
        in
          case kind of
            RelCol.KInt =>
              RelCol.fromOptList (RelCol.int origNm)
                (mapRows (fn s =>
                   case parseSignedInt s of
                     SOME v => v
                   | NONE => raise XmlaError ("Invalid int '" ^ s ^ "' in RowSet column '" ^ origNm ^ "'")))
          | RelCol.KInt64 =>
              RelCol.fromOptList (RelCol.int64 origNm)
                (mapRows (fn s =>
                   case parseSignedInt64 s of
                     SOME v => v
                   | NONE => raise XmlaError ("Invalid int64 '" ^ s ^ "' in RowSet column '" ^ origNm ^ "'")))
          | RelCol.KReal =>
              RelCol.fromOptList (RelCol.real origNm)
                (mapRows (fn s =>
                   case parseRealXml s of
                     SOME v => v
                   | NONE => raise XmlaError ("Invalid real '" ^ s ^ "' in RowSet column '" ^ origNm ^ "'")))
          | RelCol.KBool =>
              RelCol.fromOptList (RelCol.bool origNm)
                (mapRows (fn s =>
                   case parseBoolStr s of
                     SOME v => v
                   | NONE => raise XmlaError ("Invalid bool '" ^ s ^ "' in RowSet column '" ^ origNm ^ "'")))
          | RelCol.KDate =>
              RelCol.fromOptList (RelCol.date origNm)
                (mapRows (fn s =>
                   CalendarFormat.fromIsoDate (trimAscii s)
                   handle CivilDate.CalendarError msg =>
                     raise XmlaError ("Invalid date '" ^ s ^ "' in RowSet column '" ^ origNm ^ "': " ^ msg)))
          | RelCol.KInstant =>
              RelCol.fromOptList (RelCol.instant origNm)
                (mapRows (fn s =>
                   CalendarFormat.fromRfc3339
                     {leapMode = DateTime.ClampTo59_999999999,
                      leapTable = DateTime.defaultIersLeapTable}
                     (trimAscii s)
                   handle CivilDate.CalendarError msg =>
                     raise XmlaError ("Invalid instant '" ^ s ^ "' in RowSet column '" ^ origNm ^ "': " ^ msg)))
          | RelCol.KRational =>
              RelCol.fromOptList (RelCol.rational origNm)
                (mapRows (fn s =>
                   case Rational.fromString (trimAscii s) of
                     SOME q => q
                   | NONE => raise XmlaError ("Invalid rational '" ^ s ^ "' in RowSet column '" ^ origNm ^ "'")))
          | _ =>
              RelCol.fromOptList (RelCol.string origNm)
                (mapRows (fn s => s))
        end
      val () =
        ignore (List.foldl (fn ((_, origNm, _), seen) =>
          if StringSet.member (seen, origNm) then
            raise XmlaError ("Duplicate RowSet column name '" ^ origNm ^ "'")
          else StringSet.add (seen, origNm)) StringSet.empty colSpecs)
    in
      Rel.fromColumns (List.map buildColData colSpecs)
    end

  (* ---- CellSet.t <-> XMLA MDDataSet Codec ---- *)

  fun axisXmlName (axId : MdxAst.axis_id) : string =
    "Axis" ^ Int.toString (MdxAst.axisOrdinal axId)

  fun parseAxisXmlName (s : string) : MdxAst.axis_id option =
    let val low = lowerAscii (trimAscii s)
    in
      if low = "sliceraxis" then NONE
      else if String.size low > 4 andalso String.substring (low, 0, 4) = "axis" then
        case parseSignedInt (String.substring (low, 4, String.size low - 4)) of
          SOME n => if n >= 0 then SOME (MdxAst.axisFromOrdinal n) else NONE
        | NONE => NONE
      else
        case low of
          "columns" => SOME MdxAst.AxisColumns
        | "rows" => SOME MdxAst.AxisRows
        | "pages" => SOME MdxAst.AxisPages
        | "chapters" => SOME MdxAst.AxisChapters
        | "sections" => SOME MdxAst.AxisSections
        | _ => NONE
    end

  fun memberKeyTypeTag (k : CubeDim.member_key) : string =
    case k of
      CubeDim.KInt _ => "int"
    | CubeDim.KInt64 _ => "int64"
    | CubeDim.KReal _ => "real"
    | CubeDim.KString _ => "string"
    | CubeDim.KDate _ => "date"
    | CubeDim.KBool _ => "bool"

  fun parseMemberKey (tyOpt : string option, rawOpt : string option, fallback : string) : CubeDim.member_key =
    case (tyOpt, rawOpt) of
      (SOME ty, SOME v) =>
        (case lowerAscii (trimAscii ty) of
           "int" =>
             (case parseSignedInt v of SOME i => CubeDim.KInt i | NONE => CubeDim.KString v)
         | "int64" =>
             (case parseSignedInt64 v of SOME i => CubeDim.KInt64 i | NONE => CubeDim.KString v)
         | "real" =>
             (case parseRealXml v of SOME r => CubeDim.KReal r | NONE => CubeDim.KString v)
         | "date" =>
             (CubeDim.KDate (CalendarFormat.fromIsoDate (trimAscii v))
              handle CivilDate.CalendarError _ => CubeDim.KString v)
         | "bool" =>
             (case parseBoolStr v of SOME b => CubeDim.KBool b | NONE => CubeDim.KString v)
         | _ => CubeDim.KString v)
    | (_, SOME v) => CubeDim.KString v
    | _ => CubeDim.KString fallback

  fun cellErrorKindAndDetail (e : CubeVal.cell_error) : string * string =
    case e of
      CubeVal.DivByZero => ("divByZero", "")
    | CubeVal.Cycle s => ("cycle", s)
    | CubeVal.TypeError s => ("typeError", s)
    | CubeVal.Overflow => ("overflow", "")
    | CubeVal.SecurityDenied => ("securityDenied", "")
    | CubeVal.LimitExceeded s => ("limitExceeded", s)
    | CubeVal.EvalError s => ("evalError", s)

  fun parseCellError (kindOpt : string option, detail : string, text : string) : CubeVal.cell_error =
    case Option.map (lowerAscii o trimAscii) kindOpt of
      SOME "divbyzero" => CubeVal.DivByZero
    | SOME "cycle" => CubeVal.Cycle detail
    | SOME "typeerror" => CubeVal.TypeError detail
    | SOME "overflow" => CubeVal.Overflow
    | SOME "securitydenied" => CubeVal.SecurityDenied
    | SOME "limitexceeded" => CubeVal.LimitExceeded detail
    | SOME "evalerror" => CubeVal.EvalError detail
    | _ =>
        (case trimAscii text of
           "#DIV/0!" => CubeVal.DivByZero
         | "#CYCLE!" => CubeVal.Cycle detail
         | "#VALUE!" => CubeVal.TypeError detail
         | "#NUM!" => CubeVal.Overflow
         | "#N/A" => CubeVal.SecurityDenied
         | "#LIMIT!" => CubeVal.LimitExceeded detail
         | _ => CubeVal.EvalError (if detail <> "" then detail else text))

  fun cellSetToMdDataSet (cs : CellSet.t) : Xml.document =
    let
      val mdNs = XmlBuild.ns {prefix = NONE, uri = nsMdDataSet}
      val axs = CellSet.axes cs
      val slicerMembers = CellSet.slicer cs
      val cells = Vector.tabulate (CellSet.cellCount cs, fn i => CellSet.cellByOrdinal (cs, i))

      fun buildHierInfo (hName : string) : Xml.node =
        #node mdNs "HierarchyInfo" [XmlBuild.attr ("name", hName)]
          [#node mdNs "UName" [XmlBuild.attr ("name", hName ^ ".[MEMBER_UNIQUE_NAME]"), XmlBuild.attr ("type", "xsd:string")] [],
           #node mdNs "Caption" [XmlBuild.attr ("name", hName ^ ".[MEMBER_CAPTION]"), XmlBuild.attr ("type", "xsd:string")] [],
           #node mdNs "LName" [XmlBuild.attr ("name", hName ^ ".[LEVEL_UNIQUE_NAME]"), XmlBuild.attr ("type", "xsd:string")] [],
           #node mdNs "LNum" [XmlBuild.attr ("name", hName ^ ".[LEVEL_NUMBER]"), XmlBuild.attr ("type", "xsd:int")] [],
           #node mdNs "DisplayInfo" [XmlBuild.attr ("name", hName ^ ".[DISPLAY_INFO]"), XmlBuild.attr ("type", "xsd:unsignedInt")] []]

      fun buildAxisInfo (ax : CellSet.axis) : Xml.node =
        #node mdNs "AxisInfo" [XmlBuild.attr ("name", axisXmlName (#axisId ax))]
          (List.map buildHierInfo (#hierarchies ax))

      val slicerHierNames =
        List.map (fn (m : CubeDim.member_info) => bracket (#dimName m) ^ "." ^ bracket (#hierName m)) slicerMembers

      val slicerAxisInfoNode =
        #node mdNs "AxisInfo" [XmlBuild.attr ("name", "SlicerAxis")]
          (List.map buildHierInfo slicerHierNames)

      val axisInfoNodes =
        Vector.foldr (fn (ax, acc) => buildAxisInfo ax :: acc) [slicerAxisInfoNode] axs

      val olapInfoNode =
        #node mdNs "OlapInfo" []
          [#node mdNs "CubeInfo" []
             [#node mdNs "Cube" []
                [#node mdNs "CubeName" [] [XmlBuild.txt (sanitizeXmlText (CellSet.cubeName cs))]]],
           #node mdNs "AxesInfo" [] axisInfoNodes,
           #node mdNs "CellInfo" []
             [#node mdNs "Value" [XmlBuild.attr ("name", "VALUE")] [],
              #node mdNs "FmtValue" [XmlBuild.attr ("name", "FORMATTED_VALUE")] [],
              #node mdNs "FormatString" [XmlBuild.attr ("name", "FORMAT_STRING"), XmlBuild.attr ("type", "xsd:string")] [],
              #node mdNs "SolveOrder" [XmlBuild.attr ("name", "SOLVE_ORDER"), XmlBuild.attr ("type", "xsd:int")] []]]

      fun buildMemberNode (m : CubeDim.member_info) : Xml.node =
        let
          val hier = sanitizeXmlText (bracket (#dimName m) ^ "." ^ bracket (#hierName m))
          val lvl = sanitizeXmlText (hier ^ "." ^ bracket (#levelName m))
          val disp = if #isLeaf m then 0 else 65536
          val attrs =
            [XmlBuild.attr ("Hierarchy", hier),
             #attr runeNs ("id", intStr (#id m)),
             #attr runeNs ("dimName", sanitizeXmlText (#dimName m)),
             #attr runeNs ("hierName", sanitizeXmlText (#hierName m)),
             #attr runeNs ("levelName", sanitizeXmlText (#levelName m)),
             #attr runeNs ("keyType", memberKeyTypeTag (#key m)),
             #attr runeNs ("keyVal", sanitizeXmlText (CubeDim.memberKeyToString (#key m))),
             #attr runeNs ("isAll", if #isAll m then "true" else "false"),
             #attr runeNs ("isLeaf", if #isLeaf m then "true" else "false")]
        in
          #node mdNs "Member" attrs
            [#node mdNs "UName" [] [XmlBuild.txt (sanitizeXmlText (#uniqueName m))],
             #node mdNs "Caption" [] [XmlBuild.txt (sanitizeXmlText (#name m))],
             #node mdNs "LName" [] [XmlBuild.txt lvl],
             #node mdNs "LNum" [] [XmlBuild.txt (intStr (#levelDepth m))],
             #node mdNs "DisplayInfo" [] [XmlBuild.txt (intStr disp)]]
        end

      fun buildTupleNode (ms : CubeDim.member_info list) : Xml.node =
        #node mdNs "Tuple" [] (List.map buildMemberNode ms)

      fun buildAxisNode (ax : CellSet.axis) : Xml.node =
        let
          val tupleNodes =
            Vector.foldr (fn (pos : CellSet.axis_pos, acc) => buildTupleNode (#members pos) :: acc)
              [] (#positions ax)
        in
          #node mdNs "Axis" [XmlBuild.attr ("name", axisXmlName (#axisId ax))]
            [#node mdNs "Tuples" [] tupleNodes]
        end

      val slicerAxisNodes =
        if List.null slicerMembers then []
        else
          [#node mdNs "Axis" [XmlBuild.attr ("name", "SlicerAxis")]
             [#node mdNs "Tuples" [] [buildTupleNode slicerMembers]]]

      val axisNodes =
        Vector.foldr (fn (ax, acc) => buildAxisNode ax :: acc) slicerAxisNodes axs

      fun buildCellNode (c : CellSet.cell) : Xml.node option =
        let
          val isDefaultEmpty =
            CubeVal.isEmpty (#value c)
            andalso #formatted c = ""
            andalso not (Option.isSome (#formatString c))
            andalso #solveOrder c = 0
        in
          if isDefaultEmpty then NONE
          else
            let
              val valNodes =
                case #value c of
                  CubeVal.Empty => []
                | CubeVal.VReal r =>
                    [#node mdNs "Value" [#attr xsiNs ("type", "xsd:double")] [XmlBuild.txt (formatRealXml r)]]
                | CubeVal.VRational q =>
                    [#node mdNs "Value" [#attr xsiNs ("type", "rune:rational")] [XmlBuild.txt (Rational.toString q)]]
                | CubeVal.VInt64 i =>
                    [#node mdNs "Value" [#attr xsiNs ("type", "xsd:long")] [XmlBuild.txt (int64Str i)]]
                | CubeVal.VBool b =>
                    [#node mdNs "Value" [#attr xsiNs ("type", "xsd:boolean")] [XmlBuild.txt (if b then "true" else "false")]]
                | CubeVal.VString s =>
                    [#node mdNs "Value" [#attr xsiNs ("type", "xsd:string")] [XmlBuild.txt (sanitizeXmlText s)]]
                | CubeVal.VDate d =>
                    [#node mdNs "Value" [#attr xsiNs ("type", "xsd:date")] [XmlBuild.txt (CalendarFormat.toIsoDate d)]]
                | CubeVal.VError e =>
                    let val (ek, ed) = cellErrorKindAndDetail e
                    in
                      [#node mdNs "Value"
                         [#attr xsiNs ("type", "rune:error"),
                          #attr runeNs ("errorKind", ek),
                          #attr runeNs ("errorDetail", sanitizeXmlText ed)]
                         [XmlBuild.txt (sanitizeXmlText (CubeVal.errorTag e))]]
                    end
              val fmtNode = [#node mdNs "FmtValue" [] [XmlBuild.txt (sanitizeXmlText (#formatted c))]]
              val fsNodes =
                case #formatString c of
                  NONE => []
                | SOME fs => [#node mdNs "FormatString" [] [XmlBuild.txt (sanitizeXmlText fs)]]
              val soNodes =
                if #solveOrder c = 0 then []
                else [#node mdNs "SolveOrder" [] [XmlBuild.txt (intStr (#solveOrder c))]]
            in
              SOME (#node mdNs "Cell" [XmlBuild.attr ("CellOrdinal", intStr (#ordinal c))]
                      (valNodes @ fmtNode @ fsNodes @ soNodes))
            end
        end

      val cellNodes =
        Vector.foldr (fn (c, acc) =>
          case buildCellNode c of
            SOME n => n :: acc
          | NONE => acc) [] cells

      val rootEl =
        #el mdNs "root"
          [#decl mdNs, #decl xsiNs, #decl xsdNs, #decl runeNs]
          [olapInfoNode,
           #node mdNs "Axes" [] axisNodes,
           #node mdNs "CellData" [] cellNodes]
    in
      XmlBuild.doc rootEl
    end

  fun parseMunSegNames (s : string) : string list =
    let
      val segs = MdxParse.parseMun s
    in
      List.mapPartial (fn MdxAst.SegName nm => SOME nm
                        | MdxAst.SegKey ks => SOME ("&" ^ String.concatWith "&" ks)) segs
    end
    handle MdxParse.SyntaxError _ => []

  fun mdDataSetToCellSet (doc : Xml.document) : CellSet.t =
    let
      val () = rejectDoctype doc
      val root = #root doc
      val () = rejectUnexpandedEntities root
      val () =
        if elLocalLower root <> "root" then
          raise XmlaError ("Expected MDDataSet <root>, got <" ^ elLocalName root ^ ">")
        else ()

      val olapInfoOpt = firstChildNamed (root, "olapinfo")
      val cubeName =
        case olapInfoOpt of
          NONE => ""
        | SOME oi =>
            (case firstChildNamed (oi, "cubeinfo") of
               NONE => ""
             | SOME ci =>
                 (case firstChildNamed (ci, "cube") of
                    NONE => ""
                  | SOME c =>
                      (case firstChildNamed (c, "cubename") of
                         SOME cn => trimAscii (elementText cn)
                       | NONE => "")))

      (* Collect AxisInfo hierarchy names keyed by lowercase axis name *)
      val axisInfoHiersRef = ref (StringMap.empty : string list StringMap.map)
      val () =
        case olapInfoOpt of
          NONE => ()
        | SOME oi =>
            (case firstChildNamed (oi, "axesinfo") of
               NONE => ()
             | SOME ai =>
                 List.app (fn axInfoEl =>
                   if elLocalLower axInfoEl = "axisinfo" then
                     let
                       val axNm = lowerAscii (trimAscii (Option.getOpt (findAttr (axInfoEl, "name"), "")))
                       val hNames =
                         List.mapPartial (fn hEl =>
                           if elLocalLower hEl = "hierarchyinfo" then findAttr (hEl, "name")
                           else NONE) (childElements axInfoEl)
                     in
                       axisInfoHiersRef := StringMap.insert (!axisInfoHiersRef, axNm, hNames)
                     end
                   else ()) (childElements ai))

      fun parseMemberEl (mEl : Xml.element) : CubeDim.member_info =
        let
          fun childText nm =
            Option.map elementText (firstChildNamed (mEl, nm))
          val uname = Option.getOpt (childText "uname", "")
          val caption = Option.getOpt (childText "caption", uname)
          val lname = Option.getOpt (childText "lname", "")
          val lnum =
            case childText "lnum" of
              SOME s => Option.getOpt (parseSignedInt s, 0)
            | NONE => 0
          val disp =
            case childText "displayinfo" of
              SOME s => Option.getOpt (parseSignedInt s, 0)
            | NONE => 0
          val hierAttr = Option.getOpt (findAttr (mEl, "Hierarchy"), "")
          val hierSegs = parseMunSegNames hierAttr
          val lvlSegs = parseMunSegNames lname
          val uSegs = parseMunSegNames uname

          val dimName =
            case findAttrUri (mEl, nsRune, "dimName") of
              SOME d => d
            | NONE =>
                (case hierSegs of
                   d :: _ => d
                 | [] =>
                     (case lvlSegs of
                        d :: _ => d
                      | [] =>
                          (case uSegs of
                             d :: _ => d
                           | [] => "")))

          val hierName =
            case findAttrUri (mEl, nsRune, "hierName") of
              SOME h => h
            | NONE =>
                (case hierSegs of
                   _ :: h :: _ => h
                 | [h] => h
                 | [] =>
                     (case lvlSegs of
                        _ :: h :: _ => h
                      | _ => dimName))

          val levelName =
            case findAttrUri (mEl, nsRune, "levelName") of
              SOME l => l
            | NONE =>
                (case List.rev lvlSegs of
                   l :: _ => l
                 | [] => "(All)")

          val id =
            case findAttrUri (mEl, nsRune, "id") of
              SOME s => Option.getOpt (parseSignedInt s, 0)
            | NONE => 0

          val isAll =
            case findAttrUri (mEl, nsRune, "isAll") of
              SOME s => parseBoolStr s = SOME true
            | NONE => (lnum = 0 andalso lowerAscii caption = "all")

          val isLeaf =
            case findAttrUri (mEl, nsRune, "isLeaf") of
              SOME s => parseBoolStr s = SOME true
            | NONE => (disp = 0)

          val key =
            parseMemberKey
              (findAttrUri (mEl, nsRune, "keyType"),
               findAttrUri (mEl, nsRune, "keyVal"),
               caption)
        in
          {
            id = id,
            dimName = dimName,
            hierName = hierName,
            levelName = levelName,
            levelDepth = lnum,
            name = caption,
            uniqueName = if uname <> "" then uname else "[" ^ dimName ^ "].[" ^ hierName ^ "].[" ^ caption ^ "]",
            key = key,
            parent = NONE,
            unaryOp = CubeDim.OpPlus,
            isAll = isAll,
            isLeaf = isLeaf,
            properties = []
          }
        end

      fun parseTuplesOfAxis (axEl : Xml.element) : CellSet.axis_pos vector =
        let
          val tupleEls =
            case firstChildNamed (axEl, "tuples") of
              SOME tsEl => childElementsNamed (tsEl, "tuple")
            | NONE => childElementsNamed (axEl, "tuple")
          fun mapiList _ [] = []
            | mapiList i (x :: xs) =
                let
                  val members = List.map parseMemberEl (childElementsNamed (x, "member"))
                in
                  {ordinal = i, members = members} :: mapiList (i + 1) xs
                end
          val posList = mapiList 0 tupleEls
        in
          Vector.fromList posList
        end

      val axesEls =
        case firstChildNamed (root, "axes") of
          SOME axsEl => childElementsNamed (axsEl, "axis")
        | NONE => []

      val slicerRef = ref ([] : CubeDim.member_info list)
      val parsedAxesRev = ref ([] : CellSet.axis list)
      val seenAxisOrdsRef = ref IntSet.empty
      val maxAxisTuplesLim = #maxAxisTuples CubeVal.defaultLimits

      val () =
        List.app (fn axEl =>
          let
            val axName = trimAscii (Option.getOpt (findAttr (axEl, "name"), ""))
            val axLow = lowerAscii axName
            val positions = parseTuplesOfAxis axEl
          in
            if axLow = "sliceraxis" then
              (if Vector.length positions > 0 then
                 slicerRef := #members (Vector.sub (positions, 0))
               else ())
            else
              let
                val () =
                  if Vector.length positions > maxAxisTuplesLim then
                    raise XmlaError ("MDDataSet axis '" ^ axName ^ "' tuple count ("
                                     ^ Int.toString (Vector.length positions)
                                     ^ ") exceeds maxAxisTuples (" ^ Int.toString maxAxisTuplesLim ^ ")")
                  else ()
                val axId =
                  case parseAxisXmlName axName of
                    SOME id => id
                  | NONE => MdxAst.axisFromOrdinal (List.length (!parsedAxesRev))
                val ord = MdxAst.axisOrdinal axId
                val () =
                  if IntSet.member (!seenAxisOrdsRef, ord) then
                    raise XmlaError ("Duplicate MDDataSet axis ordinal " ^ Int.toString ord)
                  else
                    seenAxisOrdsRef := IntSet.add (!seenAxisOrdsRef, ord)
                val hiers =
                  case StringMap.find (!axisInfoHiersRef, axLow) of
                    SOME hs => hs
                  | NONE =>
                      if Vector.length positions > 0 then
                        List.map (fn (m : CubeDim.member_info) =>
                          bracket (#dimName m) ^ "." ^ bracket (#hierName m))
                          (#members (Vector.sub (positions, 0)))
                      else []
                val ax : CellSet.axis = {
                  axisId = axId,
                  hierarchies = hiers,
                  positions = positions
                }
              in
                parsedAxesRev := ax :: (!parsedAxesRev)
              end
          end) axesEls

      (* Sort parsed axes by axisOrdinal in case order differs *)
      val axesSorted =
        ListSort.sort (fn (a : CellSet.axis, b : CellSet.axis) =>
          Int.compare (MdxAst.axisOrdinal (#axisId a), MdxAst.axisOrdinal (#axisId b)))
          (List.rev (!parsedAxesRev))
      val axesVec = Vector.fromList axesSorted
      val nAxes = Vector.length axesVec
      val axisLens = Vector.map (fn (ax : CellSet.axis) => Vector.length (#positions ax)) axesVec

      val expectedInf =
        Vector.foldl (fn (len, acc) => IntInf.* (acc, IntInf.fromInt len)) (IntInf.fromInt 1) axisLens
      val maxCellsLim = #maxCells CubeVal.defaultLimits
      val () =
        if nAxes > 0 andalso IntInf.> (expectedInf, IntInf.fromInt maxCellsLim) then
          raise XmlaError ("MDDataSet cell count " ^ IntInf.toString expectedInf
                           ^ " exceeds maxCells (" ^ Int.toString maxCellsLim ^ ")")
        else ()
      val expectedCount =
        (if nAxes = 0 then 1 else IntInf.toInt expectedInf)
        handle General.Overflow => raise XmlaError "MDDataSet cell count overflows int"

      val stridesArr = Array.array (nAxes, 1)
      val () =
        let
          fun fill (i, acc) =
            if i >= nAxes then ()
            else
              let
                val len = Vector.sub (axisLens, i)
                val () = Array.update (stridesArr, i, acc)
                val nextAcc = if expectedCount = 0 orelse len = 0 then 0 else acc * len
              in
                fill (i + 1, nextAcc)
              end
        in
          fill (0, 1)
        end
      val stridesVec = Array.vector stridesArr

      fun coordsForOrd (ord : int) : int list =
        let
          fun go i =
            if i >= nAxes then []
            else
              let
                val len = Vector.sub (axisLens, i)
                val stride = Vector.sub (stridesVec, i)
                val c = if len = 0 orelse stride = 0 then 0 else (ord div stride) mod len
              in
                c :: go (i + 1)
              end
        in
          go 0
        end

      val cellsArr =
        Array.tabulate (expectedCount, fn ord =>
          {
            ordinal = ord,
            coords = coordsForOrd ord,
            value = CubeVal.Empty,
            formatted = "",
            formatString = NONE,
            solveOrder = 0
          } : CellSet.cell)

      fun parseCellValEl (cEl : Xml.element) : CubeVal.cell_val =
        case firstChildNamed (cEl, "error") of
          SOME errEl =>
            let
              val desc = Option.getOpt (Option.map elementText (firstChildNamed (errEl, "description")), "")
              val code = Option.getOpt (Option.map elementText (firstChildNamed (errEl, "errorcode")), "")
            in
              CubeVal.VError (parseCellError (NONE, desc, code))
            end
        | NONE =>
            (case firstChildNamed (cEl, "value") of
               NONE => CubeVal.Empty
             | SOME vEl =>
                 (case firstChildNamed (vEl, "error") of
                    SOME errEl =>
                      let
                        val desc = Option.getOpt (Option.map elementText (firstChildNamed (errEl, "description")), "")
                        val code = Option.getOpt (Option.map elementText (firstChildNamed (errEl, "errorcode")), "")
                      in
                        CubeVal.VError (parseCellError (NONE, desc, code))
                      end
                  | NONE =>
                      let
                        val xsiTy =
                          case findAttrUri (vEl, nsXsi, "type") of
                            SOME t => SOME t
                          | NONE => findAttr (vEl, "type")
                        val txt = elementText vEl
                      in
                        case Option.map (lowerAscii o trimAscii) xsiTy of
                          SOME "xsd:double" =>
                            (case parseRealXml txt of
                               SOME r => CubeVal.VReal r
                             | NONE => raise XmlaError ("Invalid xsd:double cell value '" ^ txt ^ "'"))
                        | SOME "xsd:float" =>
                            (case parseRealXml txt of
                               SOME r => CubeVal.VReal r
                             | NONE => raise XmlaError ("Invalid xsd:float cell value '" ^ txt ^ "'"))
                        | SOME "rune:rational" =>
                            (case Rational.fromString (trimAscii txt) of
                               SOME q => CubeVal.VRational q
                             | NONE => raise XmlaError ("Invalid rune:rational cell value '" ^ txt ^ "'"))
                        | SOME "xsd:decimal" =>
                            (case Rational.fromString (trimAscii txt) of
                               SOME q => CubeVal.VRational q
                             | NONE =>
                                 (case parseRealXml txt of
                                    SOME r => CubeVal.VReal r
                                  | NONE => raise XmlaError ("Invalid xsd:decimal cell value '" ^ txt ^ "'")))
                        | SOME "xsd:long" =>
                            (case parseSignedInt64 txt of
                               SOME i => CubeVal.VInt64 i
                             | NONE => raise XmlaError ("Invalid xsd:long cell value '" ^ txt ^ "'"))
                        | SOME "xsd:int" =>
                            (case parseSignedInt64 txt of
                               SOME i => CubeVal.VInt64 i
                             | NONE => raise XmlaError ("Invalid xsd:int cell value '" ^ txt ^ "'"))
                        | SOME "xsd:integer" =>
                            (case parseSignedInt64 txt of
                               SOME i => CubeVal.VInt64 i
                             | NONE => raise XmlaError ("Invalid xsd:integer cell value '" ^ txt ^ "'"))
                        | SOME "xsd:boolean" =>
                            (case parseBoolStr txt of
                               SOME b => CubeVal.VBool b
                             | NONE => raise XmlaError ("Invalid xsd:boolean cell value '" ^ txt ^ "'"))
                        | SOME "xsd:date" =>
                            (CubeVal.VDate (CalendarFormat.fromIsoDate (trimAscii txt))
                             handle CivilDate.CalendarError msg =>
                               raise XmlaError ("Invalid xsd:date cell value '" ^ txt ^ "': " ^ msg))
                        | SOME "rune:error" =>
                            let
                              val ek = findAttrUri (vEl, nsRune, "errorKind")
                              val ed = Option.getOpt (findAttrUri (vEl, nsRune, "errorDetail"), "")
                            in
                              CubeVal.VError (parseCellError (ek, ed, txt))
                            end
                        | SOME "xsd:string" => CubeVal.VString txt
                        | _ =>
                            if txt = "" then CubeVal.Empty
                            else
                              case parseSignedInt64 txt of
                                SOME i => CubeVal.VInt64 i
                              | NONE =>
                                  (case parseRealXml txt of
                                     SOME r => CubeVal.VReal r
                                   | NONE => CubeVal.VString txt)
                      end))

      val cellEls =
        case firstChildNamed (root, "celldata") of
          SOME cdEl => childElementsNamed (cdEl, "cell")
        | NONE => []

      val () =
        List.app (fn cEl =>
          let
            val ordStr =
              case findAttr (cEl, "CellOrdinal") of
                SOME s => s
              | NONE => raise XmlaError "<Cell> missing required CellOrdinal attribute"
            val ord =
              case parseSignedInt ordStr of
                SOME n =>
                  if n >= 0 andalso n < expectedCount then n
                  else raise XmlaError ("CellOrdinal " ^ Int.toString n ^ " out of bounds [0, " ^ Int.toString expectedCount ^ ")")
              | NONE => raise XmlaError ("Invalid CellOrdinal '" ^ ordStr ^ "'")
            val cellVal = parseCellValEl cEl
            val fmtVal =
              case firstChildNamed (cEl, "fmtvalue") of
                SOME fvEl => elementText fvEl
              | NONE => CubeVal.toString cellVal
            val fsOpt = Option.map elementText (firstChildNamed (cEl, "formatstring"))
            val so =
              case firstChildNamed (cEl, "solveorder") of
                SOME soEl => Option.getOpt (parseSignedInt (elementText soEl), 0)
              | NONE => 0
            val cellRec : CellSet.cell = {
              ordinal = ord,
              coords = coordsForOrd ord,
              value = cellVal,
              formatted = fmtVal,
              formatString = fsOpt,
              solveOrder = so
            }
          in
            Array.update (cellsArr, ord, cellRec)
          end) cellEls

      val cellsVec = Array.vector cellsArr
      val nonEmpty =
        Vector.foldl (fn (c : CellSet.cell, acc) =>
          if CubeVal.isEmpty (#value c) then acc else acc + 1) 0 cellsVec

      val stats : CellSet.exec_stats = {
        molapHits = 0,
        rolapRelBatches = 0,
        rolapSqliteBatches = 0,
        sqliteRowsFetched = 0,
        calcPasses = 0,
        cellsEvaluated = expectedCount,
        cellsNonEmpty = nonEmpty,
        pushedSqls = []
      }
    in
      CellSet.make {
        cubeName = cubeName,
        slicer = !slicerRef,
        axes = axesVec,
        cells = cellsVec,
        stats = stats
      }
      handle CellSet.CellBounds msg => raise XmlaError msg
    end

  (* ---- Discover Schema Rowsets (11 XMLA 1.1 Rowsets) ---- *)

  fun measureAggrCode (k : CubeSchema.agg_kind) : int =
    case k of
      CubeSchema.AggSum => 1
    | CubeSchema.AggCount => 2
    | CubeSchema.AggMin => 3
    | CubeSchema.AggMax => 4
    | CubeSchema.AggAvg => 5
    | CubeSchema.AggDistinctCount => 8
    | _ => 0

  fun precisionDataTypeCode (p : CubeSchema.precision_mode) : int =
    case p of
      CubeSchema.PrecReal => 5      (* DBTYPE_R8 *)
    | CubeSchema.PrecInt64 => 20    (* DBTYPE_I8 *)
    | CubeSchema.PrecRational => 131 (* DBTYPE_NUMERIC *)

  fun cellValDataTypeCode (v : CubeVal.cell_val) : int =
    case v of
      CubeVal.VReal _ => 5
    | CubeVal.VInt64 _ => 20
    | CubeVal.VRational _ => 131
    | CubeVal.VBool _ => 11
    | CubeVal.VDate _ => 7
    | _ => 130 (* DBTYPE_WSTR *)

  fun timeRoleLevelTypeCode (r : CubeDim.time_level_role, isAll : bool) : int =
    if isAll then 1 (* MDLEVEL_TYPE_ALL *)
    else
      case r of
        CubeDim.TimeNone => 0
      | CubeDim.TimeYears => 20      (* MDLEVEL_TYPE_TIME_YEARS *)
      | CubeDim.TimeHalfYears => 36  (* MDLEVEL_TYPE_TIME_HALF_YEARS *)
      | CubeDim.TimeQuarters => 68   (* MDLEVEL_TYPE_TIME_QUARTERS *)
      | CubeDim.TimeMonths => 132    (* MDLEVEL_TYPE_TIME_MONTHS *)
      | CubeDim.TimeWeeks => 260     (* MDLEVEL_TYPE_TIME_WEEKS *)
      | CubeDim.TimeDays => 516      (* MDLEVEL_TYPE_TIME_DAYS *)

  fun dimTypeCode (c : Cube.t, dim : CubeDim.dimension) : int =
    let
      val hs = CubeDim.hierarchies dim
      val hasTime =
        List.exists (fn h =>
          List.exists (fn (l : CubeDim.level_info) => #timeRole l <> CubeDim.TimeNone) (CubeDim.levels h)) hs
    in
      if hasTime then 1 (* MD_DIMTYPE_TIME *)
      else
        let
          val dLow = lowerAscii (CubeDim.dimName dim)
          val isAcct =
            List.exists (fn (m : CubeSchema.measure_def) =>
              case #accountDim m of
                SOME ad => lowerAscii ad = dLow
              | NONE => false) (CubeSchema.allMeasures (Cube.schema c))
        in
          if isAcct then 6 (* MD_DIMTYPE_ACCOUNTS *) else 3 (* MD_DIMTYPE_OTHER *)
        end
    end

  fun hierStructureCode (k : CubeDim.hierarchy_kind) : int =
    case k of
      CubeDim.Balanced => 0
    | CubeDim.Ragged => 1
    | CubeDim.ParentChild => 2

  fun effectiveRole (c : Cube.t, roleOpt : CubeSecurity.role option) : CubeSecurity.role option =
    case roleOpt of
      SOME _ => roleOpt
    | NONE => Cube.activeRole c

  fun canAccessCubeOpt (roleOpt : CubeSecurity.role option, cName : string) : bool =
    case roleOpt of
      NONE => true
    | SOME r => CubeSecurity.canAccessCube (r, cName)

  fun canAccessMeasOpt (roleOpt : CubeSecurity.role option, mName : string) : bool =
    case roleOpt of
      NONE => true
    | SOME r => CubeSecurity.canAccessMeasure (r, mName)

  fun accessibleCubes (cat : Cube.catalog, roleOpt : CubeSecurity.role option) : Cube.t list =
    List.filter (fn c => canAccessCubeOpt (effectiveRole (c, roleOpt), Cube.name c)) (Cube.catalogCubes cat)

  fun accessibleMeasures (c : Cube.t, roleOpt : CubeSecurity.role option) : CubeSchema.measure_def list =
    let val rOpt = effectiveRole (c, roleOpt)
    in
      List.filter (fn (m : CubeSchema.measure_def) =>
        canAccessMeasOpt (rOpt, #name m)) (CubeSchema.allMeasures (Cube.schema c))
    end

  fun isMeasureCalcMember (cm : CubeSchema.calc_member_def) : bool =
    let
      val segs = parseMunSegNames (#uniqueName cm)
    in
      case segs of
        [d, _] => lowerAscii d = "measures"
      | [_] => true
      | [] => false
      | _ => false
    end

  fun calcMemberLeafName (u : string) : string =
    case List.rev (parseMunSegNames u) of
      nm :: _ => nm
    | [] => stripBrackets u

  fun accessibleCalcMeasures (c : Cube.t, roleOpt : CubeSecurity.role option) : CubeSchema.calc_member_def list =
    let val rOpt = effectiveRole (c, roleOpt)
    in
      List.filter (fn (cm : CubeSchema.calc_member_def) =>
        isMeasureCalcMember cm
        andalso canAccessMeasOpt (rOpt, calcMemberLeafName (#uniqueName cm)))
        (#calcMembers (Cube.schema c))
    end

  fun visibleHierMembers (roleOpt : CubeSecurity.role option, h : CubeDim.hierarchy) : CubeDim.member_info vector =
    let val allM = CubeDim.allMembers h
    in
      case roleOpt of
        NONE => allM
      | SOME r =>
          let
            val visIds = CubeSecurity.visibleMembers (r, h, Vector.map #id allM)
          in
            Vector.map (fn id => CubeDim.memberById (h, id)) visIds
          end
    end

  fun effectiveDefaultMemberMun (roleOpt : CubeSecurity.role option, dimName : string, h : CubeDim.hierarchy) : string =
    let val baseDef = CubeDim.defaultMember h
    in
      case roleOpt of
        NONE => #uniqueName baseDef
      | SOME r =>
          let
            val roleCandidate =
              case CubeSecurity.grantForHierarchy (r, dimName, CubeDim.hierName h) of
                NONE => baseDef
              | SOME g =>
                  (case #defaultMember g of
                     NONE => baseDef
                   | SOME mun =>
                       Option.getOpt (CubeDim.memberByUniqueName (h, mun), baseDef))
          in
            if CubeSecurity.isMemberAllowed (r, h, #id roleCandidate) then #uniqueName roleCandidate
            else
              let val vis = visibleHierMembers (roleOpt, h)
              in
                if Vector.length vis > 0 then #uniqueName (Vector.sub (vis, 0))
                else ""
              end
          end
    end

  fun findRestriction (restrictions : (string * string) list, key : string) : string option =
    let val kLow = lowerAscii (trimAscii key)
    in
      case List.find (fn (k, _) => lowerAscii (trimAscii k) = kLow) restrictions of
        SOME (_, v) => SOME (trimAscii v)
      | NONE => NONE
    end

  fun filterRelByRestrictions (rel : Rel.t, restrictions : (string * string) list) : Rel.t =
    if List.null restrictions then rel
    else
      let
        val cols = Rel.columns rel
        val nr = Rel.nrows rel
        fun colMatch (kLow : string) : RelCol.col_data option =
          List.find (fn cd => lowerAscii (RelCol.dataName cd) = kLow) cols
        val activeFilters : (RelCol.col_data * string * bool) list =
          List.mapPartial (fn (k, v) =>
            let val kLow = lowerAscii (trimAscii k)
            in
              case colMatch kLow of
                SOME cd => SOME (cd, lowerAscii (trimAscii v), kLow = "cube_name")
              | NONE =>
                  if kLow = "measure_unique_name" then
                    (case colMatch "measure_unique_name" of
                       SOME cd => SOME (cd, lowerAscii (trimAscii v), false)
                     | NONE => NONE)
                  else NONE
            end) restrictions
      in
        if List.null activeFilters then rel
        else
          let
            val keep = DynArray.new (nr, 0)
            fun rowMatches (r : int) : bool =
              List.all (fn (cd, targetLow, isCube) =>
                case RelCol.showOptAt (cd, r) of
                  NONE => false
                | SOME s =>
                    let val sLow = lowerAscii (trimAscii s)
                    in
                      if isCube then
                        sLow = targetLow orelse sLow = lowerAscii (stripBrackets targetLow)
                      else
                        sLow = targetLow
                    end) activeFilters
            fun scan i =
              if i >= nr then ()
              else (if rowMatches i then DynArray.push (keep, i) else (); scan (i + 1))
            val () = scan 0
            val idxVec = DynArray.toVector keep
            val nk = Vector.length idxVec
            val filteredCols =
              List.map (fn cd =>
                let val nm = RelCol.dataName cd
                in
                  case RelCol.dataKind cd of
                    RelCol.KInt =>
                      let val c = RelCol.int nm
                      in RelCol.tabulateOpt c nk (fn i => RelCol.getOpt c (cd, Vector.sub (idxVec, i))) end
                  | RelCol.KInt64 =>
                      let val c = RelCol.int64 nm
                      in RelCol.tabulateOpt c nk (fn i => RelCol.getOpt c (cd, Vector.sub (idxVec, i))) end
                  | RelCol.KReal =>
                      let val c = RelCol.real nm
                      in RelCol.tabulateOpt c nk (fn i => RelCol.getOpt c (cd, Vector.sub (idxVec, i))) end
                  | RelCol.KBool =>
                      let val c = RelCol.bool nm
                      in RelCol.tabulateOpt c nk (fn i => RelCol.getOpt c (cd, Vector.sub (idxVec, i))) end
                  | _ =>
                      let val c = RelCol.string nm
                      in RelCol.tabulateOpt c nk (fn i => RelCol.getOpt c (cd, Vector.sub (idxVec, i))) end
                end) cols
          in
            Rel.fromColumns filteredCols
          end
      end

  fun strColFromList (nm : string, xs : string list) : RelCol.col_data =
    RelCol.fromList (RelCol.string nm) xs

  fun intColFromList (nm : string, xs : int list) : RelCol.col_data =
    RelCol.fromList (RelCol.int nm) xs

  fun boolColFromList (nm : string, xs : bool list) : RelCol.col_data =
    RelCol.fromList (RelCol.bool nm) xs

  fun cubeMatchesRestriction (restrictions : (string * string) list, cName : string) : bool =
    case findRestriction (restrictions, "CUBE_NAME") of
      NONE => true
    | SOME target => eqCi (cName, stripBrackets target)

  fun catalogMatchesRestriction (restrictions : (string * string) list, catName : string) : bool =
    case findRestriction (restrictions, "CATALOG_NAME") of
      NONE => true
    | SOME target => eqCi (catName, target)

  fun discoverMdSchemaCubes (cat : Cube.catalog, roleOpt : CubeSecurity.role option) : Rel.t =
    let
      val catName = Cube.catalogName cat
      val cubes = accessibleCubes (cat, roleOpt)
      fun drillEnOf c =
        case effectiveRole (c, roleOpt) of NONE => true | SOME r => #drillthroughAllowed r
      fun writeEnOf c =
        case effectiveRole (c, roleOpt) of NONE => true | SOME r => #writebackAllowed r
    in
      Rel.fromColumns [
        strColFromList ("CATALOG_NAME", List.map (fn _ => catName) cubes),
        strColFromList ("SCHEMA_NAME", List.map (fn _ => catName) cubes),
        strColFromList ("CUBE_NAME", List.map Cube.name cubes),
        strColFromList ("CUBE_TYPE", List.map (fn _ => "CUBE") cubes),
        boolColFromList ("IS_DRILLTHROUGH_ENABLED", List.map drillEnOf cubes),
        boolColFromList ("IS_WRITE_ENABLED", List.map writeEnOf cubes),
        boolColFromList ("IS_LINKABLE", List.map (fn _ => true) cubes),
        strColFromList ("DESCRIPTION", List.map (fn c => #description (Cube.schema c)) cubes),
        strColFromList ("LAST_SCHEMA_UPDATE", List.map (fn _ => "2026-01-01T00:00:00Z") cubes),
        strColFromList ("LAST_DATA_UPDATE", List.map (fn _ => "2026-01-01T00:00:00Z") cubes)
      ]
    end

  fun discoverMdSchemaDimensions (cat : Cube.catalog, roleOpt : CubeSecurity.role option, restrictions : (string * string) list) : Rel.t =
    let
      val catName = Cube.catalogName cat
      val cubes =
        if not (catalogMatchesRestriction (restrictions, catName)) then []
        else List.filter (fn c => cubeMatchesRestriction (restrictions, Cube.name c)) (accessibleCubes (cat, roleOpt))
      val rCat = ref ([] : string list)
      val rSch = ref ([] : string list)
      val rCube = ref ([] : string list)
      val rName = ref ([] : string list)
      val rUName = ref ([] : string list)
      val rCap = ref ([] : string list)
      val rOrd = ref ([] : int list)
      val rType = ref ([] : int list)
      val rCard = ref ([] : int list)
      val rDefH = ref ([] : string list)
      val rDesc = ref ([] : string list)
      val rVirt = ref ([] : bool list)
      val rRw = ref ([] : bool list)
      val rVis = ref ([] : bool list)
      fun emit (cn, dn, un, cap, ord, dty, card, defH, desc) =
        (rCat := catName :: (!rCat);
         rSch := catName :: (!rSch);
         rCube := cn :: (!rCube);
         rName := dn :: (!rName);
         rUName := un :: (!rUName);
         rCap := cap :: (!rCap);
         rOrd := ord :: (!rOrd);
         rType := dty :: (!rType);
         rCard := card :: (!rCard);
         rDefH := defH :: (!rDefH);
         rDesc := desc :: (!rDesc);
         rVirt := false :: (!rVirt);
         rRw := false :: (!rRw);
         rVis := true :: (!rVis))
      val () =
        List.app (fn c =>
          let
            val cn = Cube.name c
            val rEff = effectiveRole (c, roleOpt)
            val measCnt = List.length (accessibleMeasures (c, rEff)) + List.length (accessibleCalcMeasures (c, rEff))
            val () = emit (cn, "Measures", "[Measures]", "Measures", 0, 2, measCnt, "[Measures].[Measures]", "Cube measures")
            val dims = Cube.dimensions c
            fun emitDims (_, []) = ()
              | emitDims (idx, d :: rest) =
                  let
                    val dn = CubeDim.dimName d
                    val h = CubeDim.defaultHierarchy d
                    val card = Vector.length (visibleHierMembers (rEff, h))
                    val defH = bracket dn ^ "." ^ bracket (CubeDim.hierName h)
                  in
                    emit (cn, dn, bracket dn, dn, idx + 1, dimTypeCode (c, d), card, defH, "");
                    emitDims (idx + 1, rest)
                  end
            val () = emitDims (0, dims)
          in () end) cubes
    in
      Rel.fromColumns [
        strColFromList ("CATALOG_NAME", List.rev (!rCat)),
        strColFromList ("SCHEMA_NAME", List.rev (!rSch)),
        strColFromList ("CUBE_NAME", List.rev (!rCube)),
        strColFromList ("DIMENSION_NAME", List.rev (!rName)),
        strColFromList ("DIMENSION_UNIQUE_NAME", List.rev (!rUName)),
        strColFromList ("DIMENSION_CAPTION", List.rev (!rCap)),
        intColFromList ("DIMENSION_ORDINAL", List.rev (!rOrd)),
        intColFromList ("DIMENSION_TYPE", List.rev (!rType)),
        intColFromList ("DIMENSION_CARDINALITY", List.rev (!rCard)),
        strColFromList ("DEFAULT_HIERARCHY", List.rev (!rDefH)),
        strColFromList ("DESCRIPTION", List.rev (!rDesc)),
        boolColFromList ("IS_VIRTUAL", List.rev (!rVirt)),
        boolColFromList ("IS_READWRITE", List.rev (!rRw)),
        boolColFromList ("DIMENSION_IS_VISIBLE", List.rev (!rVis))
      ]
    end

  fun discoverMdSchemaHierarchies (cat : Cube.catalog, roleOpt : CubeSecurity.role option, restrictions : (string * string) list) : Rel.t =
    let
      val catName = Cube.catalogName cat
      val cubes =
        if not (catalogMatchesRestriction (restrictions, catName)) then []
        else List.filter (fn c => cubeMatchesRestriction (restrictions, Cube.name c)) (accessibleCubes (cat, roleOpt))
      val rCat = ref ([] : string list)
      val rSch = ref ([] : string list)
      val rCube = ref ([] : string list)
      val rDimU = ref ([] : string list)
      val rName = ref ([] : string list)
      val rUName = ref ([] : string list)
      val rCap = ref ([] : string list)
      val rDType = ref ([] : int list)
      val rCard = ref ([] : int list)
      val rDefM = ref ([] : string list)
      val rAllM = ref ([] : string list)
      val rDesc = ref ([] : string list)
      val rStruct = ref ([] : int list)
      val rVirt = ref ([] : bool list)
      val rRw = ref ([] : bool list)
      val rVis = ref ([] : bool list)
      val rOrd = ref ([] : int list)
      fun emit (cn, dimU, hn, hU, cap, dty, card, defM, allM, structCode, ord) =
        (rCat := catName :: (!rCat);
         rSch := catName :: (!rSch);
         rCube := cn :: (!rCube);
         rDimU := dimU :: (!rDimU);
         rName := hn :: (!rName);
         rUName := hU :: (!rUName);
         rCap := cap :: (!rCap);
         rDType := dty :: (!rDType);
         rCard := card :: (!rCard);
         rDefM := defM :: (!rDefM);
         rAllM := allM :: (!rAllM);
         rDesc := "" :: (!rDesc);
         rStruct := structCode :: (!rStruct);
         rVirt := false :: (!rVirt);
         rRw := false :: (!rRw);
         rVis := true :: (!rVis);
         rOrd := ord :: (!rOrd))
      val () =
        List.app (fn c =>
          let
            val cn = Cube.name c
            val rEff = effectiveRole (c, roleOpt)
            val accM = accessibleMeasures (c, rEff)
            val accCalcM = accessibleCalcMeasures (c, rEff)
            val measCnt = List.length accM + List.length accCalcM
            val defMeasMun =
              case #defaultMeasure (Cube.schema c) of
                SOME dm =>
                  if canAccessMeasOpt (rEff, dm) then "[Measures]." ^ bracket dm
                  else (case accM of m :: _ => "[Measures]." ^ bracket (#name m) | [] => "")
              | NONE =>
                  (case accM of
                     m :: _ => "[Measures]." ^ bracket (#name m)
                   | [] => (case accCalcM of cm :: _ => #uniqueName cm | [] => ""))
            val () = emit (cn, "[Measures]", "Measures", "[Measures].[Measures]", "Measures", 2, measCnt, defMeasMun, "", 0, 0)
            val ordRef = ref 1
            val () =
              List.app (fn d =>
                let
                  val dn = CubeDim.dimName d
                  val dty = dimTypeCode (c, d)
                in
                  List.app (fn h =>
                    let
                      val hn = CubeDim.hierName h
                      val card = Vector.length (visibleHierMembers (rEff, h))
                      val defM = effectiveDefaultMemberMun (rEff, dn, h)
                      val allM =
                        case CubeDim.allMember h of
                          SOME a =>
                            (case rEff of
                               NONE => #uniqueName a
                             | SOME r =>
                                 if CubeSecurity.isMemberAllowed (r, h, #id a) then #uniqueName a
                                 else "")
                        | NONE => ""
                      val ord = !ordRef
                    in
                      ordRef := ord + 1;
                      emit (cn, bracket dn, hn, bracket dn ^ "." ^ bracket hn, hn, dty, card, defM, allM,
                            hierStructureCode (CubeDim.hierKind h), ord)
                    end) (CubeDim.hierarchies d)
                end) (Cube.dimensions c)
          in () end) cubes
    in
      Rel.fromColumns [
        strColFromList ("CATALOG_NAME", List.rev (!rCat)),
        strColFromList ("SCHEMA_NAME", List.rev (!rSch)),
        strColFromList ("CUBE_NAME", List.rev (!rCube)),
        strColFromList ("DIMENSION_UNIQUE_NAME", List.rev (!rDimU)),
        strColFromList ("HIERARCHY_NAME", List.rev (!rName)),
        strColFromList ("HIERARCHY_UNIQUE_NAME", List.rev (!rUName)),
        strColFromList ("HIERARCHY_CAPTION", List.rev (!rCap)),
        intColFromList ("DIMENSION_TYPE", List.rev (!rDType)),
        intColFromList ("HIERARCHY_CARDINALITY", List.rev (!rCard)),
        strColFromList ("DEFAULT_MEMBER", List.rev (!rDefM)),
        strColFromList ("ALL_MEMBER", List.rev (!rAllM)),
        strColFromList ("DESCRIPTION", List.rev (!rDesc)),
        intColFromList ("STRUCTURE", List.rev (!rStruct)),
        boolColFromList ("IS_VIRTUAL", List.rev (!rVirt)),
        boolColFromList ("IS_READWRITE", List.rev (!rRw)),
        boolColFromList ("HIERARCHY_IS_VISIBLE", List.rev (!rVis)),
        intColFromList ("HIERARCHY_ORDINAL", List.rev (!rOrd))
      ]
    end

  fun discoverMdSchemaLevels (cat : Cube.catalog, roleOpt : CubeSecurity.role option, restrictions : (string * string) list) : Rel.t =
    let
      val catName = Cube.catalogName cat
      val cubes =
        if not (catalogMatchesRestriction (restrictions, catName)) then []
        else List.filter (fn c => cubeMatchesRestriction (restrictions, Cube.name c)) (accessibleCubes (cat, roleOpt))
      val rCat = ref ([] : string list)
      val rSch = ref ([] : string list)
      val rCube = ref ([] : string list)
      val rDimU = ref ([] : string list)
      val rHierU = ref ([] : string list)
      val rName = ref ([] : string list)
      val rUName = ref ([] : string list)
      val rCap = ref ([] : string list)
      val rNum = ref ([] : int list)
      val rCard = ref ([] : int list)
      val rType = ref ([] : int list)
      val rDesc = ref ([] : string list)
      val rVis = ref ([] : bool list)
      fun emit (cn, dimU, hierU, ln, lU, num, card, lType) =
        (rCat := catName :: (!rCat);
         rSch := catName :: (!rSch);
         rCube := cn :: (!rCube);
         rDimU := dimU :: (!rDimU);
         rHierU := hierU :: (!rHierU);
         rName := ln :: (!rName);
         rUName := lU :: (!rUName);
         rCap := ln :: (!rCap);
         rNum := num :: (!rNum);
         rCard := card :: (!rCard);
         rType := lType :: (!rType);
         rDesc := "" :: (!rDesc);
         rVis := true :: (!rVis))
      val () =
        List.app (fn c =>
          let
            val cn = Cube.name c
            val rEff = effectiveRole (c, roleOpt)
            val measCnt = List.length (accessibleMeasures (c, rEff)) + List.length (accessibleCalcMeasures (c, rEff))
            val () = emit (cn, "[Measures]", "[Measures].[Measures]", "MeasuresLevel", "[Measures].[Measures].[MeasuresLevel]", 0, measCnt, 0)
            val () =
              List.app (fn d =>
                let val dn = CubeDim.dimName d
                in
                  List.app (fn h =>
                    let
                      val hn = CubeDim.hierName h
                      val hasAll = Option.isSome (CubeDim.allMember h)
                    in
                      List.app (fn (li : CubeDim.level_info) =>
                        let
                          val isAllLvl = hasAll andalso #depth li = 0
                          val card =
                            case rEff of
                              NONE => #memberCount li
                            | SOME r =>
                                let val ms = CubeDim.levelMembers (h, #depth li)
                                in
                                  Vector.length (CubeSecurity.visibleMembers (r, h, Vector.map #id ms))
                                end
                        in
                          emit (cn, bracket dn, bracket dn ^ "." ^ bracket hn,
                                #name li, #uniqueName li, #depth li, card,
                                timeRoleLevelTypeCode (#timeRole li, isAllLvl))
                        end) (CubeDim.levels h)
                    end) (CubeDim.hierarchies d)
                end) (Cube.dimensions c)
          in () end) cubes
    in
      Rel.fromColumns [
        strColFromList ("CATALOG_NAME", List.rev (!rCat)),
        strColFromList ("SCHEMA_NAME", List.rev (!rSch)),
        strColFromList ("CUBE_NAME", List.rev (!rCube)),
        strColFromList ("DIMENSION_UNIQUE_NAME", List.rev (!rDimU)),
        strColFromList ("HIERARCHY_UNIQUE_NAME", List.rev (!rHierU)),
        strColFromList ("LEVEL_NAME", List.rev (!rName)),
        strColFromList ("LEVEL_UNIQUE_NAME", List.rev (!rUName)),
        strColFromList ("LEVEL_CAPTION", List.rev (!rCap)),
        intColFromList ("LEVEL_NUMBER", List.rev (!rNum)),
        intColFromList ("LEVEL_CARDINALITY", List.rev (!rCard)),
        intColFromList ("LEVEL_TYPE", List.rev (!rType)),
        strColFromList ("DESCRIPTION", List.rev (!rDesc)),
        boolColFromList ("LEVEL_IS_VISIBLE", List.rev (!rVis))
      ]
    end

  fun discoverMdSchemaMembers (cat : Cube.catalog, roleOpt : CubeSecurity.role option, restrictions : (string * string) list) : Rel.t =
    let
      val catName = Cube.catalogName cat
      val cubes =
        if not (catalogMatchesRestriction (restrictions, catName)) then []
        else List.filter (fn c => cubeMatchesRestriction (restrictions, Cube.name c)) (accessibleCubes (cat, roleOpt))
      val dimFilter = findRestriction (restrictions, "DIMENSION_UNIQUE_NAME")
      val hierFilter = findRestriction (restrictions, "HIERARCHY_UNIQUE_NAME")
      val rCat = ref ([] : string list)
      val rSch = ref ([] : string list)
      val rCube = ref ([] : string list)
      val rDimU = ref ([] : string list)
      val rHierU = ref ([] : string list)
      val rLvlU = ref ([] : string list)
      val rLvlNum = ref ([] : int list)
      val rOrd = ref ([] : int list)
      val rName = ref ([] : string list)
      val rUName = ref ([] : string list)
      val rType = ref ([] : int list)
      val rCap = ref ([] : string list)
      val rChildCard = ref ([] : int list)
      val rParentLvl = ref ([] : int list)
      val rParentU = ref ([] : string list)
      val rParentCnt = ref ([] : int list)
      val rDepth = ref ([] : int list)
      val rKey = ref ([] : string list)
      val rPlace = ref ([] : bool list)
      val rDataM = ref ([] : bool list)

      fun emit (cn, dimU, hierU, lvlU, lvlNum, ord, mName, mUName, mType, cap, cCard, pLvl, pU, pCnt, depth, keyStr) =
        (rCat := catName :: (!rCat);
         rSch := catName :: (!rSch);
         rCube := cn :: (!rCube);
         rDimU := dimU :: (!rDimU);
         rHierU := hierU :: (!rHierU);
         rLvlU := lvlU :: (!rLvlU);
         rLvlNum := lvlNum :: (!rLvlNum);
         rOrd := ord :: (!rOrd);
         rName := mName :: (!rName);
         rUName := mUName :: (!rUName);
         rType := mType :: (!rType);
         rCap := cap :: (!rCap);
         rChildCard := cCard :: (!rChildCard);
         rParentLvl := pLvl :: (!rParentLvl);
         rParentU := pU :: (!rParentU);
         rParentCnt := pCnt :: (!rParentCnt);
         rDepth := depth :: (!rDepth);
         rKey := keyStr :: (!rKey);
         rPlace := false :: (!rPlace);
         rDataM := false :: (!rDataM))

      fun matchOpt (NONE, _) = true
        | matchOpt (SOME f, s) = eqCi (f, s)

      val () =
        List.app (fn c =>
          let
            val cn = Cube.name c
            val rEff = effectiveRole (c, roleOpt)
            val () =
              if matchOpt (dimFilter, "[Measures]") andalso matchOpt (hierFilter, "[Measures].[Measures]") then
                let
                  val accM = accessibleMeasures (c, rEff)
                  val accCalcM = accessibleCalcMeasures (c, rEff)
                  val ordRef = ref 0
                  val () =
                    List.app (fn (m : CubeSchema.measure_def) =>
                      let val ord = !ordRef
                      in
                        ordRef := ord + 1;
                        emit (cn, "[Measures]", "[Measures].[Measures]", "[Measures].[Measures].[MeasuresLevel]",
                              0, ord, #name m, "[Measures]." ^ bracket (#name m), 3, #name m, 0, 0, "", 0, 0, #name m)
                      end) accM
                  val () =
                    List.app (fn (cm : CubeSchema.calc_member_def) =>
                      let
                        val ord = !ordRef
                        val leaf = calcMemberLeafName (#uniqueName cm)
                      in
                        ordRef := ord + 1;
                        emit (cn, "[Measures]", "[Measures].[Measures]", "[Measures].[Measures].[MeasuresLevel]",
                              0, ord, leaf, #uniqueName cm, 4, leaf, 0, 0, "", 0, 0, leaf)
                      end) accCalcM
                in () end
              else ()

            val () =
              List.app (fn d =>
                let
                  val dn = CubeDim.dimName d
                  val dimU = bracket dn
                in
                  if not (matchOpt (dimFilter, dimU)) then ()
                  else
                    List.app (fn h =>
                      let
                        val hn = CubeDim.hierName h
                        val hierU = dimU ^ "." ^ bracket hn
                      in
                        if not (matchOpt (hierFilter, hierU)) then ()
                        else
                          let
                            val members = visibleHierMembers (rEff, h)
                          in
                            Vector.appi (fn (idx, mi : CubeDim.member_info) =>
                              let
                                val lvlU = hierU ^ "." ^ bracket (#levelName mi)
                                val mType = if #isAll mi then 2 else 1
                                val chIds = CubeDim.children (h, #id mi)
                                val visChCnt =
                                  case rEff of
                                    NONE => Vector.length chIds
                                  | SOME r => Vector.length (CubeSecurity.visibleMembers (r, h, chIds))
                                val (pLvl, pU, pCnt) =
                                  case #parent mi of
                                    NONE => (0, "", 0)
                                  | SOME pid =>
                                      let
                                        val parentVis =
                                          case rEff of
                                            NONE => true
                                          | SOME r => CubeSecurity.isMemberAllowed (r, h, pid)
                                      in
                                        if not parentVis then (0, "", 0)
                                        else
                                          let val pmi = CubeDim.memberById (h, pid)
                                          in (#levelDepth pmi, #uniqueName pmi, 1) end
                                      end
                              in
                                emit (cn, dimU, hierU, lvlU, #levelDepth mi, idx, #name mi, #uniqueName mi,
                                      mType, #name mi, visChCnt, pLvl, pU, pCnt, #levelDepth mi,
                                      CubeDim.memberKeyToString (#key mi))
                              end) members
                          end
                      end) (CubeDim.hierarchies d)
                end) (Cube.dimensions c)
          in () end) cubes
    in
      Rel.fromColumns [
        strColFromList ("CATALOG_NAME", List.rev (!rCat)),
        strColFromList ("SCHEMA_NAME", List.rev (!rSch)),
        strColFromList ("CUBE_NAME", List.rev (!rCube)),
        strColFromList ("DIMENSION_UNIQUE_NAME", List.rev (!rDimU)),
        strColFromList ("HIERARCHY_UNIQUE_NAME", List.rev (!rHierU)),
        strColFromList ("LEVEL_UNIQUE_NAME", List.rev (!rLvlU)),
        intColFromList ("LEVEL_NUMBER", List.rev (!rLvlNum)),
        intColFromList ("MEMBER_ORDINAL", List.rev (!rOrd)),
        strColFromList ("MEMBER_NAME", List.rev (!rName)),
        strColFromList ("MEMBER_UNIQUE_NAME", List.rev (!rUName)),
        intColFromList ("MEMBER_TYPE", List.rev (!rType)),
        strColFromList ("MEMBER_CAPTION", List.rev (!rCap)),
        intColFromList ("CHILDREN_CARDINALITY", List.rev (!rChildCard)),
        intColFromList ("PARENT_LEVEL", List.rev (!rParentLvl)),
        strColFromList ("PARENT_UNIQUE_NAME", List.rev (!rParentU)),
        intColFromList ("PARENT_COUNT", List.rev (!rParentCnt)),
        intColFromList ("DEPTH", List.rev (!rDepth)),
        strColFromList ("MEMBER_KEY", List.rev (!rKey)),
        boolColFromList ("IS_PLACEHOLDERMEMBER", List.rev (!rPlace)),
        boolColFromList ("IS_DATAMEMBER", List.rev (!rDataM))
      ]
    end

  fun discoverMdSchemaMeasures (cat : Cube.catalog, roleOpt : CubeSecurity.role option, restrictions : (string * string) list) : Rel.t =
    let
      val catName = Cube.catalogName cat
      val cubes =
        if not (catalogMatchesRestriction (restrictions, catName)) then []
        else List.filter (fn c => cubeMatchesRestriction (restrictions, Cube.name c)) (accessibleCubes (cat, roleOpt))
      val rCat = ref ([] : string list)
      val rSch = ref ([] : string list)
      val rCube = ref ([] : string list)
      val rName = ref ([] : string list)
      val rUName = ref ([] : string list)
      val rCap = ref ([] : string list)
      val rAggr = ref ([] : int list)
      val rDType = ref ([] : int list)
      val rVis = ref ([] : bool list)
      val rFmt = ref ([] : string list)
      val rMg = ref ([] : string list)
      val rDesc = ref ([] : string list)
      fun emit (cn, mn, mun, aggr, dty, vis, fmt, mgName, desc) =
        (rCat := catName :: (!rCat);
         rSch := catName :: (!rSch);
         rCube := cn :: (!rCube);
         rName := mn :: (!rName);
         rUName := mun :: (!rUName);
         rCap := mn :: (!rCap);
         rAggr := aggr :: (!rAggr);
         rDType := dty :: (!rDType);
         rVis := vis :: (!rVis);
         rFmt := fmt :: (!rFmt);
         rMg := mgName :: (!rMg);
         rDesc := desc :: (!rDesc))
      val () =
        List.app (fn c =>
          let
            val cn = Cube.name c
            val rEff = effectiveRole (c, roleOpt)
            val sch = Cube.schema c
            val () =
              List.app (fn (mg : CubeSchema.measure_group) =>
                List.app (fn (m : CubeSchema.measure_def) =>
                  if canAccessMeasOpt (rEff, #name m) then
                    emit (cn, #name m, "[Measures]." ^ bracket (#name m),
                          measureAggrCode (#aggKind m), precisionDataTypeCode (#precision m),
                          #visible m, Option.getOpt (#formatString m, ""), #name mg, #description m)
                  else ()) (#measures mg)) (#measureGroups sch)
            val () =
              List.app (fn (cm : CubeSchema.calc_member_def) =>
                if isMeasureCalcMember cm then
                  let val nm = calcMemberLeafName (#uniqueName cm)
                  in
                    if canAccessMeasOpt (rEff, nm) then
                      emit (cn, nm, #uniqueName cm, 127 (* MDMEASURE_AGGR_CALCULATED *),
                            5, #visible cm, Option.getOpt (#formatString cm, ""), "", "Calculated member")
                    else ()
                  end
                else ()) (#calcMembers sch)
          in () end) cubes
    in
      Rel.fromColumns [
        strColFromList ("CATALOG_NAME", List.rev (!rCat)),
        strColFromList ("SCHEMA_NAME", List.rev (!rSch)),
        strColFromList ("CUBE_NAME", List.rev (!rCube)),
        strColFromList ("MEASURE_NAME", List.rev (!rName)),
        strColFromList ("MEASURE_UNIQUE_NAME", List.rev (!rUName)),
        strColFromList ("MEASURE_CAPTION", List.rev (!rCap)),
        intColFromList ("MEASURE_AGGREGATOR", List.rev (!rAggr)),
        intColFromList ("DATA_TYPE", List.rev (!rDType)),
        boolColFromList ("MEASURE_IS_VISIBLE", List.rev (!rVis)),
        strColFromList ("DEFAULT_FORMAT_STRING", List.rev (!rFmt)),
        strColFromList ("MEASUREGROUP_NAME", List.rev (!rMg)),
        strColFromList ("DESCRIPTION", List.rev (!rDesc))
      ]
    end

  fun discoverMdSchemaProperties (cat : Cube.catalog, roleOpt : CubeSecurity.role option, restrictions : (string * string) list) : Rel.t =
    let
      val catName = Cube.catalogName cat
      val cubes =
        if not (catalogMatchesRestriction (restrictions, catName)) then []
        else List.filter (fn c => cubeMatchesRestriction (restrictions, Cube.name c)) (accessibleCubes (cat, roleOpt))
      val rCat = ref ([] : string list)
      val rSch = ref ([] : string list)
      val rCube = ref ([] : string list)
      val rDimU = ref ([] : string list)
      val rHierU = ref ([] : string list)
      val rLvlU = ref ([] : string list)
      val rName = ref ([] : string list)
      val rCap = ref ([] : string list)
      val rPType = ref ([] : int list)
      val rDType = ref ([] : int list)
      val rDesc = ref ([] : string list)
      fun emit (cn, dimU, hierU, lvlU, pName, pType, dType, desc) =
        (rCat := catName :: (!rCat);
         rSch := catName :: (!rSch);
         rCube := cn :: (!rCube);
         rDimU := dimU :: (!rDimU);
         rHierU := hierU :: (!rHierU);
         rLvlU := lvlU :: (!rLvlU);
         rName := pName :: (!rName);
         rCap := pName :: (!rCap);
         rPType := pType :: (!rPType);
         rDType := dType :: (!rDType);
         rDesc := desc :: (!rDesc))
      val cellProps = [
        ("VALUE", 5, "Unformatted cell value"),
        ("FORMATTED_VALUE", 130, "Formatted cell value string"),
        ("FORMAT_STRING", 130, "Excel/SSAS FORMAT_STRING"),
        ("SOLVE_ORDER", 20, "Calculated cell solve order")
      ]
      val () =
        List.app (fn c =>
          let
            val cn = Cube.name c
            val rEff = effectiveRole (c, roleOpt)
            val () =
              List.app (fn (pn, dt, desc) =>
                emit (cn, "", "", "", pn, 2 (* MDPROP_CELL *), dt, desc)) cellProps
            val () =
              List.app (fn d =>
                let
                  val dn = CubeDim.dimName d
                  val dimU = bracket dn
                in
                  List.app (fn h =>
                    let
                      val hn = CubeDim.hierName h
                      val hierU = dimU ^ "." ^ bracket hn
                      val seenRef = ref StringSet.empty
                      val members = visibleHierMembers (rEff, h)
                    in
                      Vector.app (fn (mi : CubeDim.member_info) =>
                        let val lvlU = hierU ^ "." ^ bracket (#levelName mi)
                        in
                          List.app (fn (pNm, pVal) =>
                            let val key = lowerAscii lvlU ^ "\000" ^ lowerAscii pNm
                            in
                              if StringSet.member (!seenRef, key) then ()
                              else
                                (seenRef := StringSet.add (!seenRef, key);
                                 emit (cn, dimU, hierU, lvlU, pNm, 1 (* MDPROP_MEMBER *),
                                       cellValDataTypeCode pVal, "Member property"))
                            end) (#properties mi)
                        end) members
                    end) (CubeDim.hierarchies d)
                end) (Cube.dimensions c)
          in () end) cubes
    in
      Rel.fromColumns [
        strColFromList ("CATALOG_NAME", List.rev (!rCat)),
        strColFromList ("SCHEMA_NAME", List.rev (!rSch)),
        strColFromList ("CUBE_NAME", List.rev (!rCube)),
        strColFromList ("DIMENSION_UNIQUE_NAME", List.rev (!rDimU)),
        strColFromList ("HIERARCHY_UNIQUE_NAME", List.rev (!rHierU)),
        strColFromList ("LEVEL_UNIQUE_NAME", List.rev (!rLvlU)),
        strColFromList ("PROPERTY_NAME", List.rev (!rName)),
        strColFromList ("PROPERTY_CAPTION", List.rev (!rCap)),
        intColFromList ("PROPERTY_TYPE", List.rev (!rPType)),
        intColFromList ("DATA_TYPE", List.rev (!rDType)),
        strColFromList ("DESCRIPTION", List.rev (!rDesc))
      ]
    end

  fun discoverDbSchemaCatalogs (cat : Cube.catalog, roleOpt : CubeSecurity.role option) : Rel.t =
    let
      val catName = Cube.catalogName cat
      val nCubes = List.length (accessibleCubes (cat, roleOpt))
      val roleName = case roleOpt of NONE => "allowAll" | SOME r => #name r
      val desc = "Rune Cube OLAP catalog (" ^ Int.toString nCubes ^ " accessible cubes)"
    in
      Rel.fromColumns [
        strColFromList ("CATALOG_NAME", [catName]),
        strColFromList ("DESCRIPTION", [desc]),
        strColFromList ("ROLES", [roleName]),
        strColFromList ("DATE_MODIFIED", ["2026-01-01T00:00:00Z"])
      ]
    end

  fun discoverDatasources (cat : Cube.catalog) : Rel.t =
    let val catName = Cube.catalogName cat
    in
      Rel.fromColumns [
        strColFromList ("DataSourceName", [catName]),
        strColFromList ("DataSourceDescription", ["Rune pure-SML '97 OLAP & MDX Engine"]),
        strColFromList ("URL", ["urn:rune:cube:" ^ catName]),
        strColFromList ("DataSourceInfo", ["Provider=RuneOLAP;Data Source=" ^ catName]),
        strColFromList ("ProviderName", ["Rune OLAP XMLA Provider"]),
        strColFromList ("ProviderType", ["MDP"]),
        strColFromList ("AuthenticationMode", ["Unauthenticated"])
      ]
    end

  val standardLiterals : (string * string * string * string * int) list = [
    ("DBLITERAL_CATALOG_NAME", ".", "", "0123456789", 128),
    ("DBLITERAL_CUBE_NAME", "", "", "", 128),
    ("DBLITERAL_DIMENSION_NAME", "", "", "", 128),
    ("DBLITERAL_HIERARCHY_NAME", "", "", "", 128),
    ("DBLITERAL_LEVEL_NAME", "", "", "", 128),
    ("DBLITERAL_MEMBER_NAME", "", "", "", 256),
    ("DBLITERAL_PROPERTY_NAME", "", "", "", 128),
    ("DBLITERAL_QUOTE", "[", "", "", 1),
    ("DBLITERAL_QUOTE_SUFFIX", "]", "", "", 1),
    ("DBLITERAL_STRING_LITERAL", "'", "", "", 0),
    ("DBLITERAL_CHAR_LITERAL", "'", "", "", 0),
    ("DBLITERAL_LIKE_PERCENT", "%", "", "", 1),
    ("DBLITERAL_ESCAPE_PERCENT_PREFIX", "\\", "", "", 1)
  ]

  fun discoverLiterals () : Rel.t =
    Rel.fromColumns [
      strColFromList ("LiteralName", List.map #1 standardLiterals),
      strColFromList ("LiteralValue", List.map #2 standardLiterals),
      strColFromList ("LiteralInvalidChars", List.map #3 standardLiterals),
      strColFromList ("LiteralInvalidStartingChars", List.map #4 standardLiterals),
      intColFromList ("LiteralMaxLength", List.map #5 standardLiterals)
    ]

  val standardKeywords : string list = [
    "AND", "AS", "AXIS", "BY", "CALCULATE", "CALCULATION", "CASE", "CELL",
    "CHAPTERS", "COLUMNS", "CREATE", "CROSSJOIN", "CUBE", "DIMENSION",
    "DRILLTHROUGH", "ELSE", "EMPTY", "END", "FALSE", "FIRSTROWSET", "FOR",
    "FREEZE", "FROM", "HAVING", "IS", "MAXROWS", "MEMBER", "NON", "NOT",
    "NULL", "ON", "OR", "PAGES", "PROPERTIES", "RETURN", "ROWS", "SCOPE",
    "SECTIONS", "SELECT", "SET", "THEN", "THIS", "TRUE", "UPDATE",
    "USE_EQUAL_ALLOCATION", "USE_EQUAL_INCREMENT",
    "USE_WEIGHTED_ALLOCATION", "USE_WEIGHTED_INCREMENT",
    "WHEN", "WHERE", "WITH", "XOR"
  ]

  fun discoverKeywords () : Rel.t =
    Rel.fromColumns [strColFromList ("Keyword", standardKeywords)]

  (* ---- Request Dispatch ---- *)

  fun findProp (props : (string * string) list, key : string) : string option =
    let val kLow = lowerAscii (trimAscii key)
    in
      case List.find (fn (k, _) => lowerAscii (trimAscii k) = kLow) props of
        SOME (_, v) =>
          let val t = trimAscii v
          in if t = "" then NONE else SOME t end
      | NONE => NONE
    end

  fun resolveSourceCubeName (MdxAst.SelectQuery sq) : string =
    case #from sq of
      MdxAst.FromCube nm => nm
    | MdxAst.FromSubselect sub => resolveSourceCubeName sub

  fun resolveCubeForExecute (cat : Cube.catalog, props : (string * string) list, stmtCube : string) : Cube.t =
    let
      val () =
        case findProp (props, "Catalog") of
          NONE => ()
        | SOME reqCat =>
            if not (eqCi (reqCat, Cube.catalogName cat)) then
              raise XmlaError ("Catalog '" ^ reqCat ^ "' not found (active catalog is '" ^ Cube.catalogName cat ^ "')")
            else ()
      val targetName =
        if trimAscii stmtCube <> "" then stmtCube
        else
          case findProp (props, "Cube") of
            SOME cProp => cProp
          | NONE =>
              (case Cube.catalogCubes cat of
                 [single] => Cube.name single
               | _ => "")
    in
      if trimAscii targetName = "" then
        raise XmlaError "Could not determine target cube from MDX statement or XMLA Properties"
      else
        case Cube.findCube (cat, targetName) of
          SOME c => c
        | NONE => raise XmlaError ("Cube '" ^ targetName ^ "' not found in catalog '" ^ Cube.catalogName cat ^ "'")
    end

  fun dispatch (cat : Cube.catalog, roleOpt : CubeSecurity.role option) (req : xmla_request) : xmla_response =
    (case req of
       DiscoverReq {reqType, restrictions, ...} =>
         let
           val rawRel =
             case reqType of
               MdSchemaCubes => discoverMdSchemaCubes (cat, roleOpt)
             | MdSchemaDimensions => discoverMdSchemaDimensions (cat, roleOpt, restrictions)
             | MdSchemaHierarchies => discoverMdSchemaHierarchies (cat, roleOpt, restrictions)
             | MdSchemaLevels => discoverMdSchemaLevels (cat, roleOpt, restrictions)
             | MdSchemaMembers => discoverMdSchemaMembers (cat, roleOpt, restrictions)
             | MdSchemaMeasures => discoverMdSchemaMeasures (cat, roleOpt, restrictions)
             | MdSchemaProperties => discoverMdSchemaProperties (cat, roleOpt, restrictions)
             | DbSchemaCatalogs => discoverDbSchemaCatalogs (cat, roleOpt)
             | DiscoverDatasources => discoverDatasources cat
             | DiscoverLiterals => discoverLiterals ()
             | DiscoverKeywords => discoverKeywords ()
         in
           RowSetResp (filterRelByRestrictions (rawRel, restrictions))
         end
     | ExecuteReq {statement, properties} =>
         let
           val stmt = MdxParse.parseWith CubeVal.defaultLimits statement
           val stmtCube =
             case stmt of
               MdxAst.SelectStmt q => resolveSourceCubeName q
             | MdxAst.DrillthroughStmt {query, ...} => resolveSourceCubeName query
             | MdxAst.UpdateCubeStmt {cubeName, ...} => cubeName
           val cube0 = resolveCubeForExecute (cat, properties, stmtCube)
           val cube =
             case roleOpt of
               SOME _ => Cube.withRole roleOpt cube0
             | NONE => cube0
           val () =
             case Cube.activeRole cube of
               NONE => ()
             | SOME r =>
                 if CubeSecurity.canAccessCube (r, Cube.name cube) then ()
                 else raise XmlaError ("Role '" ^ #name r ^ "' denies access to cube '" ^ Cube.name cube ^ "'")
           (* Re-parse under cube-specific limits if tighter than defaultLimits *)
           val stmtChecked = MdxParse.parseWith (Cube.limits cube) statement
         in
           case stmtChecked of
             MdxAst.SelectStmt q => MdDataSetResp (Cube.executeSelect cube q)
           | MdxAst.DrillthroughStmt _ => RowSetResp (Cube.drillthroughMdx cube statement)
           | MdxAst.UpdateCubeStmt _ =>
               let val _ = Cube.updateCubeMdx cube statement
               in EmptyResp end
         end)
    handle XmlaError msg => FaultResp {faultCode = "XMLA.XmlaError", faultString = msg}
         | MdxParse.SyntaxError {message, ...} => FaultResp {faultCode = "XMLA.SyntaxError", faultString = message}
         | Cube.CubeError msg => FaultResp {faultCode = "XMLA.CubeError", faultString = msg}
         | CubeWriteback.WritebackError msg => FaultResp {faultCode = "XMLA.WritebackError", faultString = msg}
         | CubeSchema.SchemaError msg => FaultResp {faultCode = "XMLA.SchemaError", faultString = msg}
         | CubeDim.DimError msg => FaultResp {faultCode = "XMLA.DimError", faultString = msg}
         | CubeStore.StoreError msg => FaultResp {faultCode = "XMLA.StoreError", faultString = msg}
         | CellSet.CellBounds msg => FaultResp {faultCode = "XMLA.CellBounds", faultString = msg}
         | XmlPos.XmlError e => FaultResp {faultCode = "XMLA.XmlError", faultString = XmlPos.formatError e}

  (* ---- SOAP Response Serialization & End-to-End Handler ---- *)

  fun encodeSoapResponseFor (isDiscover : bool) (resp : xmla_response) : Xml.document =
    let
      val xmlaNs = XmlBuild.ns {prefix = NONE, uri = nsXmla}
      val bodyContent =
        case resp of
          RowSetResp rel =>
            let
              val rsDoc = relToRowSet rel
              val respTag = if isDiscover then "DiscoverResponse" else "ExecuteResponse"
            in
              #node xmlaNs respTag [#decl xmlaNs]
                [#node xmlaNs "return" [] [XmlBuild.node (#root rsDoc)]]
            end
        | MdDataSetResp cs =>
            let val mdDoc = cellSetToMdDataSet cs
            in
              #node xmlaNs "ExecuteResponse" [#decl xmlaNs]
                [#node xmlaNs "return" [] [XmlBuild.node (#root mdDoc)]]
            end
        | EmptyResp =>
            let
              val emptyNs = XmlBuild.ns {prefix = NONE, uri = nsEmpty}
            in
              #node xmlaNs "ExecuteResponse" [#decl xmlaNs]
                [#node xmlaNs "return" [] [#node emptyNs "root" [#decl emptyNs] []]]
            end
        | FaultResp {faultCode, faultString} =>
            #node soapNs "Fault" []
              [XmlBuild.node (XmlBuild.el "faultcode" [] [XmlBuild.txt (sanitizeXmlText faultCode)]),
               XmlBuild.node (XmlBuild.el "faultstring" [] [XmlBuild.txt (sanitizeXmlText faultString)])]
      val envEl =
        #el soapNs "Envelope" [#decl soapNs]
          [#node soapNs "Body" [] [bodyContent]]
    in
      XmlBuild.doc envEl
    end

  fun encodeSoapResponse (resp : xmla_response) : Xml.document =
    encodeSoapResponseFor true resp

  fun encodeSoapResponseString (resp : xmla_response) : string =
    Xml.toString (encodeSoapResponse resp)

  fun dispatchSoap (cat : Cube.catalog, roleOpt : CubeSecurity.role option) (xmlReq : string) : string =
    let
      val req = parseSoapRequest xmlReq
      val isDiscover =
        case req of
          DiscoverReq _ => true
        | ExecuteReq _ => false
      val resp = dispatch (cat, roleOpt) req
    in
      Xml.toString (encodeSoapResponseFor isDiscover resp)
    end
    handle XmlaError msg =>
             encodeSoapResponseString (FaultResp {faultCode = "SOAP-ENV:Client", faultString = msg})
         | XmlPos.XmlError e =>
             encodeSoapResponseString (FaultResp {faultCode = "SOAP-ENV:Server", faultString = XmlPos.formatError e})
end
