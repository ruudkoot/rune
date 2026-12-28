(* libraries: test/unit xml xinclude xdm xpath xsd xquery xslt xproc uri encoding json digest *)
(* Unit tests for XProc 3.0 Standard Step Library: core XML manipulation,
   p:xinclude (with xpath() scheme), p:validate-with-xml-schema,
   p:validate-with-dtd, p:xslt, p:xquery, p:json-join/merge,
   p:cast-content-type, p:text-*, p:hash, p:encode/decode, and an end-to-end
   cross-library pipeline (docs/plans/lib/xml-part2.md, M12). *)

structure XProcStepsTests =
struct
  val check = Expect.that

  fun serXml (n : Xdm.node) : string =
    XdmSerialize.serializeString
      (XdmSerialize.withOmitXmlDecl true XdmSerialize.default)
      (Xdm.singleton (Xdm.Node n))

  fun serJson (it : Xdm.item) : string =
    XdmSerialize.serializeString
      (XdmSerialize.withMethod XdmSerialize.Json XdmSerialize.default)
      (Xdm.singleton it)

  fun mkXml (s : string) : XProc.port_doc =
    XProc.xmlDoc (Xdm.fromDocument (Xml.parse s))

  fun getPort (outs : (string * XProc.port_doc list) list, p : string) : XProc.port_doc list =
    case List.find (fn (k, _) => k = p) outs of
      SOME (_, ds) => ds
    | NONE => []

  fun singleXmlStr (outs, port) : string =
    case getPort (outs, port) of
      [{payload = XProc.XmlPayload n, ...}] => serXml n
    | _ => "<NOT-XML>"

  fun singleTextStr (outs, port) : string =
    case getPort (outs, port) of
      [{payload = XProc.TextPayload s, ...}] => s
    | _ => "<NOT-TEXT>"

  fun singleJsonStr (outs, port) : string =
    case getPort (outs, port) of
      [{payload = XProc.JsonPayload it, ...}] => serJson it
    | _ => "<NOT-JSON>"

  fun runPipe (cfg, xpl, inputs) =
    let val p = XProc.compile cfg (Xml.parse xpl)
    in XProc.run p {inputs = inputs, options = []} end

  fun expectErrorCode (label : string, wantCode : string, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle XProc.XProcError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (expected " ^ wantCode ^ ")", got = SOME wantCode)
    end

  fun testCoreXmlManipulationSteps () =
    let
      (* delete, insert (4 positions), rename, replace, set-attributes, string-replace, unwrap, label-elements *)
      val xpl1 =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:delete match='drop | @junk'/>" ^
        "  <p:rename match='old' new-name='new'/>" ^
        "  <p:insert match='new' position='first-child'><p:with-input port='insertion'><p:inline><first/></p:inline></p:with-input></p:insert>" ^
        "  <p:insert match='new' position='last-child'><p:with-input port='insertion'><p:inline><last/></p:inline></p:with-input></p:insert>" ^
        "  <p:insert match='new' position='before'><p:with-input port='insertion'><p:inline><pre/></p:inline></p:with-input></p:insert>" ^
        "  <p:insert match='new' position='after'><p:with-input port='insertion'><p:inline><post/></p:inline></p:with-input></p:insert>" ^
        "  <p:replace match='swap'><p:with-input port='replacement'><p:inline><replaced/></p:inline></p:with-input></p:replace>" ^
        "  <p:set-attributes match='new'><p:with-option name='attributes' select=\"map{'a': '1', 'b': '2'}\"/></p:set-attributes>" ^
        "  <p:string-replace match='txt/text()' replace='upper-case(.)'/>" ^
        "  <p:unwrap match='shell'/>" ^
        "  <p:label-elements match='item' attribute='id' label=\"concat('i', $p:index)\"/>" ^
        "</p:declare-step>"
      val out1 = runPipe (XProc.defaultConfig, xpl1,
        [("source", [mkXml "<r junk='x'><drop/><old><mid/></old><swap/><txt>abc</txt><shell><item/><item/></shell></r>"])])

      (* split-sequence, pack, wrap-sequence, filter, compare *)
      val xpl2 =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='packed' sequence='true' pipe='result@pk'/>" ^
        "  <p:output port='wrapped' pipe='result@ws'/>" ^
        "  <p:output port='cmp' primary='true' pipe='result@cm'/>" ^
        "  <p:filter name='flt' select='//n'/>" ^
        "  <p:split-sequence name='spl' test='p:iteration-position() le 2'/>" ^
        "  <p:pack name='pk' wrapper='pair'>" ^
        "    <p:with-input port='source' pipe='matched@spl'/>" ^
        "    <p:with-input port='alternate' pipe='not-matched@spl'/>" ^
        "  </p:pack>" ^
        "  <p:wrap-sequence name='ws' wrapper='all'><p:with-input pipe='result@pk'/></p:wrap-sequence>" ^
        "  <p:compare name='cm'>" ^
        "    <p:with-input port='source'><p:inline><a x='1'/></p:inline></p:with-input>" ^
        "    <p:with-input port='alternate'><p:inline><a x='1'/></p:inline></p:with-input>" ^
        "  </p:compare>" ^
        "</p:declare-step>"
      val out2 = runPipe (XProc.defaultConfig, xpl2,
        [("source", [mkXml "<r><n>1</n><n>2</n><n>3</n><n>4</n></r>"])])

      (* namespace-rename, namespace-delete, add-xml-base, make-absolute-uris *)
      val xpl3 =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc' xmlns:a='urn:a' xmlns:b='urn:b'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:namespace-rename from='urn:a' to='urn:b'/>" ^
        "  <p:namespace-delete prefixes='b'/>" ^
        "  <p:make-absolute-uris match='@href' base-uri='https://example.org/dir/doc.xml'/>" ^
        "</p:declare-step>"
      val out3 = runPipe (XProc.defaultConfig, xpl3,
        [("source", [mkXml "<a:r xmlns:a='urn:a' href='../x.html'/>"])])

      (* set-properties + p:document-property() *)
      val xpl4 =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:set-properties><p:with-option name='properties' select=\"map{'custom': 'val42'}\"/></p:set-properties>" ^
        "  <p:add-attribute match='/*' attribute-name='p' attribute-value=\"{p:document-property(., 'custom')}\"/>" ^
        "</p:declare-step>"
      val out4 = runPipe (XProc.defaultConfig, xpl4, [("source", [mkXml "<d/>"])])
    in
      check ("core XML manipulation pipeline",
        singleXmlStr (out1, "result") =
        "<r><pre/><new a=\"1\" b=\"2\"><first/><mid/><last/></new><post/><replaced/><txt>ABC</txt><item id=\"i1\"/><item id=\"i2\"/></r>");
      check ("filter + split-sequence + pack + wrap-sequence",
        singleXmlStr (out2, "wrapped") = "<all><pair><n>1</n><n>3</n></pair><pair><n>2</n><n>4</n></pair></all>");
      check ("p:compare equal returns <c:result>true</c:result>",
        singleXmlStr (out2, "cmp") = "<c:result xmlns:c=\"http://www.w3.org/ns/xproc-step\">true</c:result>");
      check ("namespace-rename + namespace-delete + make-absolute-uris",
        singleXmlStr (out3, "result") = "<r href=\"https://example.org/x.html\"/>");
      check ("set-properties + p:document-property",
        singleXmlStr (out4, "result") = "<d p=\"val42\"/>");
      expectErrorCode ("p:compare fail-if-not-equal raises XC0019", "XC0019", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:output port='result'/>" ^
          "  <p:compare fail-if-not-equal='true'>" ^
          "    <p:with-input port='source'><p:inline><a/></p:inline></p:with-input>" ^
          "    <p:with-input port='alternate'><p:inline><b/></p:inline></p:with-input>" ^
          "  </p:compare>" ^
          "</p:declare-step>", []))
    end

  fun testXIncludeWithXPathScheme () =
    let
      val extDoc = Xdm.fromDocument (Xml.parse
        "<lib xmlns:bk='urn:books'><bk:book keep='no'>Skip</bk:book><bk:book keep='yes'>Rune</bk:book></lib>")
      val res : XPath.resource_resolver = {
        loadDoc = fn u => if Uri.toString u = "urn:test:books.xml" then SOME extDoc else NONE,
        loadText = fn _ => NONE,
        loadCollection = fn _ => NONE
      }
      val cfg = XProc.withResolver res XProc.defaultConfig
      val xpl =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:xinclude/>" ^
        "</p:declare-step>"
      val srcXml =
        "<catalog xmlns:xi='http://www.w3.org/2001/XInclude'>" ^
        "  <xi:include href='urn:test:books.xml' xpointer=\"xmlns(b=urn:books) xpath(//b:book[@keep='yes'])\"/>" ^
        "  <xi:include href='urn:test:missing.xml'><xi:fallback><fb>ok</fb></xi:fallback></xi:include>" ^
        "</catalog>"
      val out = runPipe (cfg, xpl, [("source", [mkXml srcXml])])
      val s = singleXmlStr (out, "result")
    in
      check ("p:xinclude custom xpath() scheme selects matching book",
        String.isSubstring ">Rune<" s andalso not (String.isSubstring "Skip" s));
      check ("p:xinclude fallback executes for missing href",
        String.isSubstring "<fb>ok</fb>" s)
    end

  fun testXsdAndDtdValidation () =
    let
      val xsdStr =
        "<xs:schema xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
        "  <xs:element name='order'>" ^
        "    <xs:complexType><xs:sequence>" ^
        "      <xs:element name='qty' type='xs:positiveInteger'/>" ^
        "    </xs:sequence></xs:complexType>" ^
        "  </xs:element>" ^
        "</xs:schema>"
      val xplStrict =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result' primary='true'/>" ^
        "  <p:output port='report' pipe='report@v'/>" ^
        "  <p:validate-with-xml-schema name='v'>" ^
        "    <p:with-input port='schema'><p:inline>" ^ xsdStr ^ "</p:inline></p:with-input>" ^
        "  </p:validate-with-xml-schema>" ^
        "</p:declare-step>"
      val xplReport =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result' primary='true'/>" ^
        "  <p:output port='report' pipe='report@v'/>" ^
        "  <p:validate-with-xml-schema name='v' assert-valid='false'>" ^
        "    <p:with-input port='schema'><p:inline>" ^ xsdStr ^ "</p:inline></p:with-input>" ^
        "  </p:validate-with-xml-schema>" ^
        "</p:declare-step>"

      val okOut = runPipe (XProc.defaultConfig, xplStrict, [("source", [mkXml "<order><qty>5</qty></order>"])])
      val repOut = runPipe (XProc.defaultConfig, xplReport, [("source", [mkXml "<order><qty>-3</qty></order>"])])

      (* DTD validation via text document containing internal DOCTYPE *)
      val dtdXpl =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:validate-with-dtd/>" ^
        "</p:declare-step>"
      val validDtdSrc = "<!DOCTYPE note [<!ELEMENT note (to)><!ELEMENT to (#PCDATA)>]><note><to>Bob</to></note>"
      val badDtdSrc = "<!DOCTYPE note [<!ELEMENT note (to)><!ELEMENT to (#PCDATA)>]><note><wrong/></note>"
      val dtdOut = runPipe (XProc.defaultConfig, dtdXpl, [("source", [XProc.textDoc validDtdSrc])])
    in
      check ("p:validate-with-xml-schema valid doc succeeds",
        singleXmlStr (okOut, "result") = "<order><qty>5</qty></order>" andalso
        String.isSubstring "<xvrl:valid>true</xvrl:valid>" (singleXmlStr (okOut, "report")));
      expectErrorCode ("p:validate-with-xml-schema invalid doc assert-valid=true raises XC0155", "XC0155", fn () =>
        runPipe (XProc.defaultConfig, xplStrict, [("source", [mkXml "<order><qty>0</qty></order>"])]));
      check ("p:validate-with-xml-schema assert-valid=false emits XVRL detection on report port",
        String.isSubstring "<xvrl:valid>false</xvrl:valid>" (singleXmlStr (repOut, "report")) andalso
        String.isSubstring "<xvrl:detection" (singleXmlStr (repOut, "report")));
      check ("p:validate-with-dtd valid document passes",
        singleXmlStr (dtdOut, "result") = "<note><to>Bob</to></note>");
      expectErrorCode ("p:validate-with-dtd invalid document raises XC0155", "XC0155", fn () =>
        runPipe (XProc.defaultConfig, dtdXpl, [("source", [XProc.textDoc badDtdSrc])]))
    end

  fun testXsltAndXQuerySteps () =
    let
      val xslStr =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:param name='who' select=\"'World'\"/>" ^
        "  <xsl:template match='/' mode='m1'>" ^
        "    <xsl:result-document href='urn:sec:meta.xml'><meta n='{count(//v)}'/></xsl:result-document>" ^
        "    <greeting><xsl:value-of select=\"concat($who, ':', sum(//v))\"/></greeting>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val xsltPipe =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result' primary='true'/>" ^
        "  <p:output port='sec' pipe='secondary@tr'/>" ^
        "  <p:xslt name='tr' initial-mode='m1'>" ^
        "    <p:with-input port='stylesheet'><p:inline expand-text='false'>" ^ xslStr ^ "</p:inline></p:with-input>" ^
        "    <p:with-option name='parameters' select=\"map{'who': 'Rune'}\"/>" ^
        "  </p:xslt>" ^
        "</p:declare-step>"
      val xsltOut = runPipe (XProc.defaultConfig, xsltPipe, [("source", [mkXml "<r><v>10</v><v>32</v></r>"])])

      val xqPipe =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:xquery>" ^
        "    <p:with-input port='query'>" ^
        "      <p:inline content-type='text/plain' expand-text='false'>" ^
        "        declare variable $factor external;" ^
        "        &lt;out&gt;{for $x in /nums/n return &lt;d&gt;{xs:integer($x) * $factor}&lt;/d&gt;}&lt;/out&gt;" ^
        "      </p:inline>" ^
        "    </p:with-input>" ^
        "    <p:with-option name='parameters' select=\"map{'factor': 3}\"/>" ^
        "  </p:xquery>" ^
        "</p:declare-step>"
      val xqOut = runPipe (XProc.defaultConfig, xqPipe, [("source", [mkXml "<nums><n>2</n><n>4</n></nums>"])])
    in
      check ("p:xslt principal output with params and initial-mode",
        singleXmlStr (xsltOut, "result") = "<greeting>Rune:42</greeting>");
      check ("p:xslt secondary output port captures xsl:result-document",
        singleXmlStr (xsltOut, "sec") = "<meta n=\"2\"/>");
      check ("p:xquery transforms source with external parameters",
        singleXmlStr (xqOut, "result") = "<out><d>6</d><d>12</d></out>")
    end

  fun testJsonCastTextAndCryptoSteps () =
    let
      (* p:json-join and p:json-merge *)
      val jPipe =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:output port='joined' pipe='result@jj'/>" ^
        "  <p:output port='merged' pipe='result@jm'/>" ^
        "  <p:output port='combined' primary='true' pipe='result@jc'/>" ^
        "  <p:json-join name='jj' flatten-to-depth='1'>" ^
        "    <p:with-input>" ^
        "      <p:inline content-type='application/json' expand-text='false'>[1, 2]</p:inline>" ^
        "      <p:inline content-type='application/json' expand-text='false'>[3]</p:inline>" ^
        "    </p:with-input>" ^
        "  </p:json-join>" ^
        "  <p:json-merge name='jm' duplicates='use-last'>" ^
        "    <p:with-input>" ^
        "      <p:inline content-type='application/json' expand-text='false'>{\"a\": 1, \"b\": 2}</p:inline>" ^
        "      <p:inline content-type='application/json' expand-text='false'>{\"b\": 9, \"c\": 3}</p:inline>" ^
        "    </p:with-input>" ^
        "  </p:json-merge>" ^
        "  <p:json-merge name='jc' duplicates='combine'>" ^
        "    <p:with-input>" ^
        "      <p:inline content-type='application/json' expand-text='false'>{\"k\": 1}</p:inline>" ^
        "      <p:inline content-type='application/json' expand-text='false'>{\"k\": 2}</p:inline>" ^
        "    </p:with-input>" ^
        "  </p:json-merge>" ^
        "</p:declare-step>"
      val jOut = runPipe (XProc.defaultConfig, jPipe, [])

      (* p:cast-content-type roundtrips: JSON -> XML -> JSON -> Text, and XML -> Binary -> XML *)
      val castPipe =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:output port='jtxt' pipe='result@c3'/>" ^
        "  <p:output port='xrt' primary='true' pipe='result@x2'/>" ^
        "  <p:cast-content-type name='c1' content-type='application/xml'>" ^
        "    <p:with-input><p:inline content-type='application/json' expand-text='false'>{\"x\":42}</p:inline></p:with-input>" ^
        "  </p:cast-content-type>" ^
        "  <p:cast-content-type name='c2' content-type='application/json' />" ^
        "  <p:cast-content-type name='c3' content-type='text/plain' />" ^
        "  <p:cast-content-type name='x1' content-type='application/octet-stream'>" ^
        "    <p:with-input><p:inline><bin>ok</bin></p:inline></p:with-input>" ^
        "  </p:cast-content-type>" ^
        "  <p:cast-content-type name='x2' content-type='application/xml'/>" ^
        "</p:declare-step>"
      val castOut = runPipe (XProc.defaultConfig, castPipe, [])

      (* Text steps: text-count, text-head, text-tail, text-join, text-replace, text-sort *)
      val txtPipe =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc' name='tp'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='cnt' pipe='result@tc'/>" ^
        "  <p:output port='head2' pipe='result@th'/>" ^
        "  <p:output port='tail2' pipe='result@tt'/>" ^
        "  <p:output port='sorted' pipe='result@ts'/>" ^
        "  <p:output port='replaced' pipe='result@tr'/>" ^
        "  <p:output port='joined' primary='true' pipe='result@tj'/>" ^
        "  <p:text-count name='tc'><p:with-input pipe='source@tp'/></p:text-count>" ^
        "  <p:text-head name='th' count='2'><p:with-input pipe='source@tp'/></p:text-head>" ^
        "  <p:text-tail name='tt' count='2'><p:with-input pipe='source@tp'/></p:text-tail>" ^
        "  <p:text-sort name='ts' order='descending'><p:with-input pipe='source@tp'/></p:text-sort>" ^
        "  <p:text-replace name='tr' pattern='[a-z]+' replacement='X'><p:with-input pipe='result@th'/></p:text-replace>" ^
        "  <p:text-join name='tj' separator='|' prefix='[' suffix=']'>" ^
        "    <p:with-input><p:pipe step='th' port='result'/><p:pipe step='tt' port='result'/></p:with-input>" ^
        "  </p:text-join>" ^
        "</p:declare-step>"
      val txtOut = runPipe (XProc.defaultConfig, txtPipe, [("source", [XProc.textDoc "banana\napple\ncherry\ndate"])])

      (* p:hash (MD5, HMAC-MD5, SHA-256 & HMAC-SHA-256) and p:encode / p:decode *)
      val cryptoPipe =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:output port='sha' pipe='result@h1'/>" ^
        "  <p:output port='hmac' pipe='result@h2'/>" ^
        "  <p:output port='md5' pipe='result@h3'/>" ^
        "  <p:output port='mdv5' pipe='result@h3b'/>" ^
        "  <p:output port='hmacmd5' pipe='result@h4'/>" ^
        "  <p:output port='md5keyed' pipe='result@h5'/>" ^
        "  <p:output port='b64' pipe='result@enc'/>" ^
        "  <p:output port='dec' primary='true' pipe='result@dec'/>" ^
        "  <p:hash name='h1' algorithm='sha-256' value='abc' match='h/text()'>" ^
        "    <p:with-input><p:inline><h>placeholder</h></p:inline></p:with-input>" ^
        "  </p:hash>" ^
        "  <p:hash name='h2' algorithm='hmac-sha-256' value='what do ya want for nothing?' match='m/text()'>" ^
        "    <p:with-input><p:inline><m>placeholder</m></p:inline></p:with-input>" ^
        "    <p:with-option name='parameters' select=\"map{'key': 'Jefe'}\"/>" ^
        "  </p:hash>" ^
        "  <p:hash name='h3' algorithm='md5' value='abc' match='d/text()'>" ^
        "    <p:with-input><p:inline><d>placeholder</d></p:inline></p:with-input>" ^
        "  </p:hash>" ^
        "  <p:hash name='h3b' algorithm='md' value='abc' match='d/text()'>" ^
        "    <p:with-input><p:inline><d>placeholder</d></p:inline></p:with-input>" ^
        "    <p:with-option name='version' select=\"'5'\"/>" ^
        "  </p:hash>" ^
        "  <p:hash name='h4' algorithm='hmac-md5' value='what do ya want for nothing?' match='k/text()'>" ^
        "    <p:with-input><p:inline><k>placeholder</k></p:inline></p:with-input>" ^
        "    <p:with-option name='parameters' select=\"map{'key': 'Jefe'}\"/>" ^
        "  </p:hash>" ^
        "  <p:hash name='h5' algorithm='md5' value='Hi There' match='k/text()'>" ^
        "    <p:with-input><p:inline><k>placeholder</k></p:inline></p:with-input>" ^
        "    <p:with-option name='parameters' select=\"map{'key': 'Jefe'}\"/>" ^
        "  </p:hash>" ^
        "  <p:encode name='enc'>" ^
        "    <p:with-input><p:inline content-type='text/plain'>Hello, XProc!</p:inline></p:with-input>" ^
        "  </p:encode>" ^
        "  <p:decode name='dec' content-type='text/plain'/>" ^
        "</p:declare-step>"
      val cryptoOut = runPipe (XProc.defaultConfig, cryptoPipe, [])
    in
      check ("p:json-join flatten-to-depth=1", singleJsonStr (jOut, "joined") = "[1,2,3]");
      check ("p:json-merge use-last",
        String.isSubstring "\"b\":9" (singleJsonStr (jOut, "merged")) andalso
        String.isSubstring "\"a\":1" (singleJsonStr (jOut, "merged")) andalso
        String.isSubstring "\"c\":3" (singleJsonStr (jOut, "merged")));
      check ("p:json-merge combine", singleJsonStr (jOut, "combined") = "{\"k\":[1,2]}");
      expectErrorCode ("p:json-merge duplicates=reject raises XC0108", "XC0108", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:output port='result'/>" ^
          "  <p:json-merge duplicates='reject'>" ^
          "    <p:with-input>" ^
          "      <p:inline content-type='application/json' expand-text='false'>{\"a\":1}</p:inline>" ^
          "      <p:inline content-type='application/json' expand-text='false'>{\"a\":2}</p:inline>" ^
          "    </p:with-input>" ^
          "  </p:json-merge>" ^
          "</p:declare-step>", []));
      check ("p:cast-content-type JSON -> XML -> JSON -> Text", singleTextStr (castOut, "jtxt") = "{\"x\":42}");
      check ("p:cast-content-type XML -> Binary -> XML", singleXmlStr (castOut, "xrt") = "<bin>ok</bin>");
      check ("p:text-count", singleXmlStr (txtOut, "cnt") = "<c:result xmlns:c=\"http://www.w3.org/ns/xproc-step\">4</c:result>");
      check ("p:text-head", singleTextStr (txtOut, "head2") = "banana\napple");
      check ("p:text-tail", singleTextStr (txtOut, "tail2") = "cherry\ndate");
      check ("p:text-sort descending", singleTextStr (txtOut, "sorted") = "date\ncherry\nbanana\napple");
      check ("p:text-replace", singleTextStr (txtOut, "replaced") = "X\nX");
      check ("p:text-join", singleTextStr (txtOut, "joined") = "[banana\napple|cherry\ndate]");
      check ("p:hash SHA-256 matches FIPS 180-4 test vector",
        singleXmlStr (cryptoOut, "sha") = "<h>ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad</h>");
      check ("p:hash HMAC-SHA-256 matches RFC 2104 test vector",
        singleXmlStr (cryptoOut, "hmac") = "<m>5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843</m>");
      check ("p:hash MD5 matches RFC 1321 test vector",
        singleXmlStr (cryptoOut, "md5") = "<d>900150983cd24fb0d6963f7d28e17f72</d>");
      check ("p:hash MD version 5 matches RFC 1321 test vector",
        singleXmlStr (cryptoOut, "mdv5") = "<d>900150983cd24fb0d6963f7d28e17f72</d>");
      check ("p:hash HMAC-MD5 matches RFC 2202 test vector",
        singleXmlStr (cryptoOut, "hmacmd5") = "<k>750c783e6ab0b503eaa86e310a5db738</k>");
      check ("p:hash MD5 with key parameter computes HMAC-MD5",
        singleXmlStr (cryptoOut, "md5keyed") = "<k>ab1abeee55d15696750d0865dbe10e33</k>");
      expectErrorCode ("p:hash hmac-md5 without key raises XC0036", "XC0036", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:output port='result'/>" ^
          "  <p:hash algorithm='hmac-md5' value='abc' match='h/text()'>" ^
          "    <p:with-input><p:inline><h>x</h></p:inline></p:with-input>" ^
          "  </p:hash>" ^
          "</p:declare-step>", []));
      expectErrorCode ("p:hash md5 unsupported version raises XC0036", "XC0036", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:output port='result'/>" ^
          "  <p:hash algorithm='md' value='abc' match='h/text()'>" ^
          "    <p:with-input><p:inline><h>x</h></p:inline></p:with-input>" ^
          "    <p:with-option name='version' select=\"'4'\"/>" ^
          "  </p:hash>" ^
          "</p:declare-step>", []));
      check ("p:encode Base64", singleTextStr (cryptoOut, "b64") = "SGVsbG8sIFhQcm9jIQ==");
      check ("p:decode Base64 roundtrip", singleTextStr (cryptoOut, "dec") = "Hello, XProc!")
    end

  fun testEndToEndCrossLibraryPipeline () =
    let
      (* End-to-end chain: p:xinclude (with xpath()) -> p:validate-with-xml-schema -> p:xslt -> p:cast-content-type *)
      val partDoc = Xdm.fromDocument (Xml.parse
        "<items><item id='a'><qty>3</qty></item><item id='b'><qty>7</qty></item></items>")
      val res : XPath.resource_resolver = {
        loadDoc = fn u => if Uri.toString u = "urn:e2e:items.xml" then SOME partDoc else NONE,
        loadText = fn _ => NONE,
        loadCollection = fn _ => NONE
      }
      val cfg = XProc.withResolver res XProc.defaultConfig

      val xsdStr =
        "<xs:schema xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
        "  <xs:element name='invoice'>" ^
        "    <xs:complexType><xs:sequence>" ^
        "      <xs:element name='item' maxOccurs='unbounded'>" ^
        "        <xs:complexType><xs:sequence><xs:element name='qty' type='xs:integer'/></xs:sequence>" ^
        "        <xs:attribute name='id' type='xs:string' use='required'/></xs:complexType>" ^
        "      </xs:element>" ^
        "    </xs:sequence></xs:complexType>" ^
        "  </xs:element>" ^
        "</xs:schema>"

      val xslStr =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:template match='/'>" ^
        "    <map xmlns='http://www.w3.org/2005/xpath-functions'>" ^
        "      <number key='count'><xsl:value-of select='count(//item)'/></number>" ^
        "      <number key='total'><xsl:value-of select='sum(//qty)'/></number>" ^
        "    </map>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val e2ePipe =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:xinclude/>" ^
        "  <p:validate-with-xml-schema>" ^
        "    <p:with-input port='schema'><p:inline>" ^ xsdStr ^ "</p:inline></p:with-input>" ^
        "  </p:validate-with-xml-schema>" ^
        "  <p:xslt>" ^
        "    <p:with-input port='stylesheet'><p:inline expand-text='false'>" ^ xslStr ^ "</p:inline></p:with-input>" ^
        "  </p:xslt>" ^
        "  <p:cast-content-type content-type='application/json'/>" ^
        "</p:declare-step>"

      val srcXml =
        "<invoice xmlns:xi='http://www.w3.org/2001/XInclude'>" ^
        "  <xi:include href='urn:e2e:items.xml' xpointer='xpath(//item)'/>" ^
        "</invoice>"

      val out = runPipe (cfg, e2ePipe, [("source", [mkXml srcXml])])
      val jsonText = singleJsonStr (out, "result")
    in
      check ("E2E p:xinclude -> p:validate-with-xml-schema -> p:xslt -> p:cast-content-type (JSON)",
        String.isSubstring "\"count\":2" jsonText andalso String.isSubstring "\"total\":10" jsonText)
    end

  fun testSerializationParametersAndXsltPatterns () =
    let
      fun singleBinStr (outs, port) : string =
        case getPort (outs, port) of
          [{payload = XProc.BinaryPayload bv, ...}] => Byte.bytesToString bv
        | _ => "<NOT-BIN>"

      fun castWithParams (srcXml : string, targetCt : string, paramsExpr : string) : (string * XProc.port_doc list) list =
        let
          val xpl =
            "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
            "  <p:input port='source'/>" ^
            "  <p:output port='result'/>" ^
            "  <p:cast-content-type content-type='" ^ targetCt ^ "'>" ^
            "    <p:with-option name='parameters' select=\"" ^ paramsExpr ^ "\"/>" ^
            "  </p:cast-content-type>" ^
            "</p:declare-step>"
        in
          runPipe (XProc.defaultConfig, xpl, [("source", [mkXml srcXml])])
        end

      (* 1. omit-xml-declaration=false + version + standalone + doctype-public + doctype-system + media-type *)
      val rDeclDoctype =
        castWithParams ("<doc><p>hi</p></doc>", "text/plain",
          "map{'omit-xml-declaration': false(), 'version': '1.0', 'standalone': 'yes', " ^
          "'doctype-public': '-//EX//DTD//EN', 'doctype-system': 'http://example.org/doc.dtd', " ^
          "'media-type': 'application/xml'}")
      val sDeclDoctype = singleTextStr (rDeclDoctype, "result")

      (* 2. cdata-section-elements + indent + suppress-indentation *)
      val rCdataSuppress =
        castWithParams ("<doc><code>a &lt; b</code><pre><span>x</span></pre><box><k>1</k></box></doc>", "text/plain",
          "map{'indent': true(), 'cdata-section-elements': 'code', 'suppress-indentation': 'pre'}")
      val sCdataSuppress = singleTextStr (rCdataSuppress, "result")

      (* 3. encoding=us-ascii escapes non-ASCII U+00E9 as numeric char ref *)
      val rEncAscii =
        castWithParams ("<doc>caf\195\169</doc>", "text/plain",
          "map{'encoding': 'us-ascii'}")
      val sEncAscii = singleTextStr (rEncAscii, "result")

      (* 4. byte-order-mark=true on binary output prepends UTF-8 BOM EF BB BF *)
      val rBom =
        castWithParams ("<doc/>", "application/octet-stream",
          "map{'byte-order-mark': true()}")
      val sBom = singleBinStr (rBom, "result")

      (* 5. normalization-form=NFC composes e + U+0301 into U+00E9 *)
      val rNorm =
        castWithParams ("<doc>cafe\204\129</doc>", "text/plain",
          "map{'normalization-form': 'NFC'}")
      val sNorm = singleTextStr (rNorm, "result")

      (* 6. html-version=5.0 + include-content-type=false vs true *)
      val rHtml =
        castWithParams ("<html><head><title>T</title></head><body><br/></body></html>", "text/html",
          "map{'method': 'html', 'html-version': '5.0', 'include-content-type': false()}")
      val sHtml = singleTextStr (rHtml, "result")
      val rHtmlWithCt =
        castWithParams ("<html><head><title>T</title></head><body><br/></body></html>", "text/html",
          "map{'method': 'html', 'html-version': '5.0', 'include-content-type': true()}")
      val sHtmlWithCt = singleTextStr (rHtmlWithCt, "result")

      (* 7. method=text + item-separator + use-character-maps *)
      val rCharMap =
        castWithParams ("<doc>a*b</doc>", "text/plain",
          "map{'method': 'text', 'item-separator': '|', 'use-character-maps': map{'*': '[STAR]'}}")
      val sCharMap = singleTextStr (rCharMap, "result")

      (* 8. undeclare-prefixes=true with XML 1.1 *)
      val rUndec =
        castWithParams ("<a xmlns:p='urn:p'><b/></a>", "text/plain",
          "map{'version': '1.1', 'undeclare-prefixes': true(), 'omit-xml-declaration': true()}")
      val sUndec = singleTextStr (rUndec, "result")

      (* 9. JSON serialization with allow-duplicate-names and json-node-output-method *)
      val jsonPipe =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:output port='result'/>" ^
        "  <p:cast-content-type content-type='text/plain'>" ^
        "    <p:with-input><p:inline content-type='application/json' expand-text='false'>{\"a\":1}</p:inline></p:with-input>" ^
        "    <p:with-option name='parameters' select=\"map{'method': 'json', 'allow-duplicate-names': true(), 'json-node-output-method': 'text', 'indent': true()}\"/>" ^
        "  </p:cast-content-type>" ^
        "</p:declare-step>"
      val rJsonParams = runPipe (XProc.defaultConfig, jsonPipe, [])
      val sJsonParams = singleTextStr (rJsonParams, "result")

      (* 10. True XSLT 3.0 pattern matching in XProc (predicates, parenthesized unions, except, predicate patterns) *)
      val patPipe =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:add-attribute match='item[1]' attribute-name='first' attribute-value='yes'/>" ^
        "  <p:delete match='(a | b)[@drop = \"1\"]'/>" ^
        "  <p:add-attribute match='item except item[@skip = \"1\"]' attribute-name='kept' attribute-value='1'/>" ^
        "  <p:add-attribute match='.[self::note and @flag = \"on\"]' attribute-name='matched' attribute-value='yes'/>" ^
        "</p:declare-step>"
      val patSrc =
        "<root>" ^
        "  <group><item id='1'/><item id='2' skip='1'/></group>" ^
        "  <group><item id='3'/></group>" ^
        "  <a drop='1'/><a drop='0'/><b drop='1'/><b drop='0'/>" ^
        "  <note flag='on'/><note flag='off'/>" ^
        "</root>"
      val patOut = runPipe (XProc.defaultConfig, patPipe, [("source", [mkXml patSrc])])
      val patRes = singleXmlStr (patOut, "result")
    in
      check ("XProc serialization: omit-xml-declaration=false + standalone=yes",
        String.isSubstring "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>" sDeclDoctype);
      check ("XProc serialization: doctype-public + doctype-system",
        String.isSubstring "<!DOCTYPE doc PUBLIC \"-//EX//DTD//EN\" \"http://example.org/doc.dtd\">" sDeclDoctype);
      check ("XProc serialization: cdata-section-elements",
        String.isSubstring "<code><![CDATA[a < b]]></code>" sCdataSuppress);
      check ("XProc serialization: suppress-indentation keeps <pre> unindented while indenting <box>",
        String.isSubstring "<pre><span>x</span></pre>" sCdataSuppress andalso
        String.isSubstring "\n  <box>\n    <k>1</k>" sCdataSuppress);
      check ("XProc serialization: encoding=us-ascii falls back to numeric char ref",
        sEncAscii = "<doc>caf&#xE9;</doc>");
      check ("XProc serialization: byte-order-mark=true emits UTF-8 BOM",
        sBom = "\239\187\191<doc/>");
      check ("XProc serialization: normalization-form=NFC composes accent",
        sNorm = "<doc>caf\195\169</doc>");
      check ("XProc serialization: html-version=5.0 + include-content-type=false vs true",
        String.isPrefix "<!DOCTYPE html>" sHtml andalso
        not (String.isSubstring "Content-Type" sHtml) andalso
        String.isSubstring "Content-Type" sHtmlWithCt);
      check ("XProc serialization: use-character-maps + item-separator + text method",
        sCharMap = "a[STAR]b");
      check ("XProc serialization: version=1.1 + undeclare-prefixes=true accepted",
        String.isSubstring "<b" sUndec);
      check ("XProc serialization: allow-duplicate-names + json-node-output-method + indent on JSON",
        String.isSubstring "\"a\": 1" sJsonParams);
      expectErrorCode ("XProc serialization: omit-xml-declaration=true + standalone=yes raises SEPM0009", "SEPM0009", fn () =>
        castWithParams ("<doc/>", "text/plain", "map{'omit-xml-declaration': true(), 'standalone': 'yes'}"));
      expectErrorCode ("XProc serialization: invalid encoding raises SESU0007", "SESU0007", fn () =>
        castWithParams ("<doc/>", "text/plain", "map{'encoding': 'no-such-charset-xyz'}"));
      check ("XProc XSLT pattern: sibling positional predicate item[1]",
        String.isSubstring "<item id=\"1\" first=\"yes\" kept=\"1\"/>" patRes andalso
        String.isSubstring "<item id=\"3\" first=\"yes\" kept=\"1\"/>" patRes andalso
        not (String.isSubstring "id=\"2\" first=" patRes));
      check ("XProc XSLT pattern: parenthesized union (a | b)[@drop = '1']",
        not (String.isSubstring "drop=\"1\"" patRes) andalso
        String.isSubstring "<a drop=\"0\"/>" patRes andalso
        String.isSubstring "<b drop=\"0\"/>" patRes);
      check ("XProc XSLT pattern: item except item[@skip = '1']",
        String.isSubstring "<item id=\"2\" skip=\"1\"/>" patRes andalso
        not (String.isSubstring "skip=\"1\" kept=" patRes));
      check ("XProc XSLT pattern: predicate pattern .[self::note and @flag = 'on']",
        String.isSubstring "<note flag=\"on\" matched=\"yes\"/>" patRes andalso
        String.isSubstring "<note flag=\"off\"/>" patRes)
    end

  fun testStepEdgeCasesAndConformance () =
    let
      (* p:json-merge combine preserves nested array instead of flattening *)
      val jCombOut = runPipe (XProc.defaultConfig,
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:output port='result'/>" ^
        "  <p:json-merge duplicates='combine'>" ^
        "    <p:with-input>" ^
        "      <p:inline content-type='application/json' expand-text='false'>{\"k\": [1, 2]}</p:inline>" ^
        "      <p:inline content-type='application/json' expand-text='false'>{\"k\": 3}</p:inline>" ^
        "    </p:with-input>" ^
        "  </p:json-merge>" ^
        "</p:declare-step>", [])

      (* p:hash SHA-1, SHA-512, and HMAC-SHA-512 exact FIPS/RFC vectors *)
      val hashOut = runPipe (XProc.defaultConfig,
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:output port='s1' pipe='result@h1'/>" ^
        "  <p:output port='s512' pipe='result@h2'/>" ^
        "  <p:output port='hs512' primary='true' pipe='result@h3'/>" ^
        "  <p:hash name='h1' algorithm='sha-1' value='abc' match='h/text()'>" ^
        "    <p:with-input><p:inline><h>x</h></p:inline></p:with-input>" ^
        "  </p:hash>" ^
        "  <p:hash name='h2' algorithm='sha-512' value='abc' match='h/text()'>" ^
        "    <p:with-input><p:inline><h>x</h></p:inline></p:with-input>" ^
        "  </p:hash>" ^
        "  <p:hash name='h3' algorithm='hmac-sha-512' value='what do ya want for nothing?' match='h/text()'>" ^
        "    <p:with-input><p:inline><h>x</h></p:inline></p:with-input>" ^
        "    <p:with-option name='parameters' select=\"map{'key': 'Jefe'}\"/>" ^
        "  </p:hash>" ^
        "</p:declare-step>", [])

      (* p:rename attribute deduplication *)
      val renOut = runPipe (XProc.defaultConfig,
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:rename match='@x' new-name='y'/>" ^
        "</p:declare-step>", [("source", [mkXml "<a x='1' y='2'/>"])])
    in
      check ("p:json-merge combine preserves nested array [[1,2],3]",
        singleJsonStr (jCombOut, "result") = "{\"k\":[[1,2],3]}");
      check ("p:hash SHA-1 matches FIPS 180-4 test vector",
        singleXmlStr (hashOut, "s1") = "<h>a9993e364706816aba3e25717850c26c9cd0d89d</h>");
      check ("p:hash SHA-512 matches FIPS 180-4 test vector",
        singleXmlStr (hashOut, "s512") = "<h>ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f</h>");
      check ("p:hash HMAC-SHA-512 matches RFC 4231 test vector",
        singleXmlStr (hashOut, "hs512") = "<h>164b7a7bfcf819e2e395fbe73b56e0a387bd64222e831fd610270cd7ea2505549758bf75c05a994a6d034f65f8f0e6fdcaeab1a34d4a6b4b636e070a38bce737</h>");
      check ("p:rename deduplicates colliding attribute names",
        singleXmlStr (renOut, "result") = "<a y=\"1\"/>");
      expectErrorCode ("p:hash algorithm=hmac version=999 raises XC0036", "XC0036", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:output port='result'/>" ^
          "  <p:hash algorithm='hmac' version='999' value='abc' match='h/text()'>" ^
          "    <p:with-input><p:inline><h>x</h></p:inline></p:with-input>" ^
          "    <p:with-option name='parameters' select=\"map{'key': 'k'}\"/>" ^
          "  </p:hash>" ^
          "</p:declare-step>", []));
      expectErrorCode ("p:json-join negative flatten-to-depth raises XD0036", "XD0036", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:output port='result'/>" ^
          "  <p:json-join flatten-to-depth='-1'><p:with-input><p:inline content-type='application/json' expand-text='false'>[1]</p:inline></p:with-input></p:json-join>" ^
          "</p:declare-step>", []));
      expectErrorCode ("p:text-head huge integer count raises XD0036 instead of Overflow", "XD0036", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:output port='result'/>" ^
          "  <p:text-head count='99999999999999999999999'><p:with-input><p:inline content-type='text/plain'>a\nb</p:inline></p:with-input></p:text-head>" ^
          "</p:declare-step>", []));
      expectErrorCode ("p:text-head SML tilde integer count raises XD0036", "XD0036", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:output port='result'/>" ^
          "  <p:text-head count='~1'><p:with-input><p:inline content-type='text/plain'>a\nb</p:inline></p:with-input></p:text-head>" ^
          "</p:declare-step>", []));
      expectErrorCode ("p:insert position=before on document node raises XC0025", "XC0025", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:input port='source'/>" ^
          "  <p:output port='result'/>" ^
          "  <p:insert match='/' position='before'><p:with-input port='insertion'><p:inline><x/></p:inline></p:with-input></p:insert>" ^
          "</p:declare-step>", [("source", [mkXml "<a/>"])]));
      expectErrorCode ("p:wrap matching attribute raises XC0023", "XC0023", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:input port='source'/>" ^
          "  <p:output port='result'/>" ^
          "  <p:wrap match='@a' wrapper='w'/>" ^
          "</p:declare-step>", [("source", [mkXml "<r a='1'/>"])]));
      expectErrorCode ("p:namespace-delete prefixes=xml raises XC0014", "XC0014", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:input port='source'/>" ^
          "  <p:output port='result'/>" ^
          "  <p:namespace-delete prefixes='xml'/>" ^
          "</p:declare-step>", [("source", [mkXml "<r/>"])]));
      expectErrorCode ("p:namespace-rename invalid apply-to raises XD0036", "XD0036", fn () =>
        runPipe (XProc.defaultConfig,
          "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
          "  <p:input port='source'/>" ^
          "  <p:output port='result'/>" ^
          "  <p:namespace-rename from='urn:a' to='urn:b' apply-to='bogus'/>" ^
          "</p:declare-step>", [("source", [mkXml "<r/>"])]))
    end

  val tests =
    Test.describe "xproc/steps"
      [Test.it "core-xml-manipulation-steps" testCoreXmlManipulationSteps,
       Test.it "xinclude-with-xpath-scheme" testXIncludeWithXPathScheme,
       Test.it "xsd-and-dtd-validation" testXsdAndDtdValidation,
       Test.it "xslt-and-xquery-steps" testXsltAndXQuerySteps,
       Test.it "json-cast-text-crypto-steps" testJsonCastTextAndCryptoSteps,
       Test.it "end-to-end-cross-library-pipeline" testEndToEndCrossLibraryPipeline,
       Test.it "serialization-params-and-xslt-patterns" testSerializationParametersAndXsltPatterns,
       Test.it "step-edge-cases-and-conformance" testStepEdgeCasesAndConformance]
end

structure XProcStepsTestsMain = Main (struct val name = "xproc/steps" val tests = XProcStepsTests.tests end)
val () = XProcStepsTestsMain.main ()
