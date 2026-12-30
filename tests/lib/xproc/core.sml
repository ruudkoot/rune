(* libraries: test/unit xml xdm xpath xproc uri encoding json *)
(* Unit tests for XProc 3.0 pipeline compilation, section 5.1 implicit port
   wiring, explicit p:pipe bindings, XS0001 cycle rejection, options/variables,
   AVTs/TVTs, multi-content-type ports, and user-defined subpipelines
   (docs/plans/lib/xml-part2.md, M12). *)

structure XProcCoreTests =
struct
  val check = Expect.that

  fun qn loc : XmlName.qname = {uri = NONE, localName = loc, prefix = NONE}
  fun qnNs (u, loc) : XmlName.qname = {uri = SOME u, localName = loc, prefix = NONE}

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
    | _ => "<NOT-SINGLE-XML>"

  fun expectErrorCode (label : string, wantCode : string, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle XProc.XProcError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (expected " ^ wantCode ^ ")", got = SOME wantCode)
    end

  fun testImplicitWiringAndExplicitPipes () =
    let
      (* Chain 3 steps using implicit section 5.1 primary port wiring *)
      val pipe1 = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:input port='source'/>" ^
         "  <p:output port='result'/>" ^
         "  <p:add-attribute match='/*' attribute-name='step1' attribute-value='ok'/>" ^
         "  <p:wrap match='item' wrapper='box'/>" ^
         "  <p:add-attribute match='box' attribute-name='wrapped' attribute-value='yes'/>" ^
         "</p:declare-step>"))
      val out1 = XProc.run pipe1 {inputs = [("source", [mkXml "<r><item>hi</item></r>"])], options = []}

      (* Out-of-textual-order explicit pipe="port@step" and <p:pipe>: step s1 consumes s2! *)
      val pipe2 = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc' name='main'>" ^
         "  <p:input port='source'/>" ^
         "  <p:output port='result' pipe='result@s1'/>" ^
         "  <p:add-attribute name='s1' match='/*' attribute-name='second' attribute-value='2'>" ^
         "    <p:with-input pipe='result@s2'/>" ^
         "  </p:add-attribute>" ^
         "  <p:add-attribute name='s2' match='/*' attribute-name='first' attribute-value='1'>" ^
         "    <p:with-input><p:pipe step='main' port='source'/></p:with-input>" ^
         "  </p:add-attribute>" ^
         "</p:declare-step>"))
      val out2 = XProc.run pipe2 {inputs = [("source", [mkXml "<doc/>"])], options = []}

      (* <p:with-input select="..."/> extracts nodes into sequence *)
      val pipe3 = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:input port='source'/>" ^
         "  <p:output port='result'/>" ^
         "  <p:count>" ^
         "    <p:with-input select='//item'/>" ^
         "  </p:count>" ^
         "</p:declare-step>"))
      val out3 = XProc.run pipe3 {inputs = [("source", [mkXml "<r><item/><item/><item/></r>"])], options = []}

      (* <p:empty/> binding produces empty sequence *)
      val pipe4 = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:output port='result'/>" ^
         "  <p:count><p:with-input><p:empty/></p:with-input></p:count>" ^
         "</p:declare-step>"))
      val out4 = XProc.run pipe4 {inputs = [], options = []}
    in
      check ("implicit section 5.1 3-step chain",
        singleXmlStr (out1, "result") = "<r step1=\"ok\"><box wrapped=\"yes\"><item>hi</item></box></r>");
      check ("topological reorder of out-of-order explicit pipes",
        singleXmlStr (out2, "result") = "<doc first=\"1\" second=\"2\"/>");
      check ("with-input select extracts sequence",
        singleXmlStr (out3, "result") = "<c:result xmlns:c=\"http://www.w3.org/ns/xproc-step\">3</c:result>");
      check ("p:empty yields count 0",
        singleXmlStr (out4, "result") = "<c:result xmlns:c=\"http://www.w3.org/ns/xproc-step\">0</c:result>");

      (* After p:sink, default readable port becomes NONE -> XS0032 for unbound consumer *)
      expectErrorCode ("DRP cleared after p:sink raises XS0032", "XS0032", fn () =>
        XProc.compile XProc.defaultConfig (Xml.parse
          ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
           "  <p:input port='source'/>" ^
           "  <p:output port='result'/>" ^
           "  <p:sink/>" ^
           "  <p:identity/>" ^
           "</p:declare-step>")))
    end

  fun testCycleDetectionXS0001 () =
    let
      val cyc2 =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:output port='result' pipe='result@a'/>" ^
        "  <p:identity name='a'><p:with-input pipe='result@b'/></p:identity>" ^
        "  <p:identity name='b'><p:with-input pipe='result@a'/></p:identity>" ^
        "</p:declare-step>"
      val cycSelf =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:output port='result' pipe='result@a'/>" ^
        "  <p:identity name='a'><p:with-input pipe='result@a'/></p:identity>" ^
        "</p:declare-step>"
      val cyc3 =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:output port='result' pipe='result@a'/>" ^
        "  <p:identity name='a'><p:with-input pipe='result@c'/></p:identity>" ^
        "  <p:identity name='b'><p:with-input pipe='result@a'/></p:identity>" ^
        "  <p:identity name='c'><p:with-input pipe='result@b'/></p:identity>" ^
        "</p:declare-step>"
      val cycVar =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:output port='result' pipe='result@s1'/>" ^
        "  <p:variable name='v' select='string(/a)' pipe='result@s1'/>" ^
        "  <p:identity name='s1'><p:with-input><p:inline><a>{$v}</a></p:inline></p:with-input></p:identity>" ^
        "</p:declare-step>"
    in
      expectErrorCode ("2-step pipe cycle raises XS0001", "XS0001", fn () =>
        XProc.compile XProc.defaultConfig (Xml.parse cyc2));
      expectErrorCode ("self-loop pipe cycle raises XS0001", "XS0001", fn () =>
        XProc.compile XProc.defaultConfig (Xml.parse cycSelf));
      expectErrorCode ("3-step pipe cycle raises XS0001", "XS0001", fn () =>
        XProc.compile XProc.defaultConfig (Xml.parse cyc3));
      expectErrorCode ("variable-step cycle raises XS0001", "XS0001", fn () =>
        XProc.compile XProc.defaultConfig (Xml.parse cycVar))
    end

  fun testOptionsVariablesAvtsAndTvts () =
    let
      val pipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:input port='source'/>" ^
         "  <p:output port='result'/>" ^
         "  <p:option name='tag' select=\"'default-tag'\" as='xs:string' xmlns:xs='http://www.w3.org/2001/XMLSchema'/>" ^
         "  <p:option name='mult' select='2' as='xs:integer' xmlns:xs='http://www.w3.org/2001/XMLSchema'/>" ^
         "  <p:variable name='num' select='number(/in/@n) * $mult'/>" ^
         "  <p:add-attribute match='/*' attribute-name='computed' attribute-value='{$tag}:{$num}:{{lit}}'/>" ^
         "  <p:insert position='last-child'>" ^
         "    <p:with-input port='insertion'>" ^
         "      <p:inline><note who='{$tag}'>val={$num}</note></p:inline>" ^
         "    </p:with-input>" ^
         "  </p:insert>" ^
         "  <p:insert position='last-child'>" ^
         "    <p:with-input port='insertion'>" ^
         "      <p:inline expand-text='false'><raw>{$tag}</raw></p:inline>" ^
         "    </p:with-input>" ^
         "  </p:insert>" ^
         "</p:declare-step>"))

      val outDef = XProc.run pipe {inputs = [("source", [mkXml "<in n='7'/>"])], options = []}
      val outSup = XProc.run pipe {
        inputs = [("source", [mkXml "<in n='5'/>"])],
        options = [
          (qn "tag", Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.String, "custom")))),
          (qn "mult", Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "10"))))
        ]
      }
    in
      check ("default options + variable + AVT + escaped braces + TVT + expand-text='false'",
        singleXmlStr (outDef, "result") =
        "<in n=\"7\" computed=\"default-tag:14:{lit}\"><note who=\"default-tag\">val=14</note><raw>{$tag}</raw></in>");
      check ("supplied options override defaults",
        singleXmlStr (outSup, "result") =
        "<in n=\"5\" computed=\"custom:50:{lit}\"><note who=\"custom\">val=50</note><raw>{$tag}</raw></in>");

      (* Required option missing raises XS0018 *)
      expectErrorCode ("missing required option raises XS0018", "XS0018", fn () =>
        let
          val reqPipe = XProc.compile XProc.defaultConfig (Xml.parse
            ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
             "  <p:output port='result'/>" ^
             "  <p:option name='need' required='true'/>" ^
             "  <p:identity><p:with-input><p:inline><a/></p:inline></p:with-input></p:identity>" ^
             "</p:declare-step>"))
        in
          XProc.run reqPipe {inputs = [], options = []}
        end)
    end

  fun testMultiContentTypePorts () =
    let
      (* Pipeline routing XML, JSON, text, and binary ports simultaneously *)
      val pipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc' name='top'>" ^
         "  <p:input port='xml-in' content-types='application/xml'/>" ^
         "  <p:input port='json-in' content-types='application/json'/>" ^
         "  <p:input port='text-in' content-types='text/plain'/>" ^
         "  <p:input port='bin-in' content-types='application/octet-stream'/>" ^
         "  <p:output port='xml-out' pipe='xml-in@top'/>" ^
         "  <p:output port='json-out' pipe='json-in@top'/>" ^
         "  <p:output port='text-out' pipe='text-in@top'/>" ^
         "  <p:output port='bin-out' pipe='bin-in@top'/>" ^
         "  <p:output port='summary' primary='true'>" ^
         "    <p:inline><sum ct='{$jct}'/></p:inline>" ^
         "  </p:output>" ^
         "  <p:variable name='jv' select='?k' pipe='json-in@top'/>" ^
         "  <p:variable name='jct' select=\"p:document-property(., 'content-type')\" pipe='json-in@top'/>" ^
         "  <p:variable name='tv' select='string(.)' pipe='text-in@top'/>" ^
         "  <p:identity name='mk'>" ^
         "    <p:with-input><p:inline><res j='{$jv}' t='{$tv}'/></p:inline></p:with-input>" ^
         "  </p:identity>" ^
         "  <p:output port='merged' pipe='result@mk'/>" ^
         "</p:declare-step>"))

      val jMap = Xdm.Map (Xdm.mapPut (Xdm.mapEmpty,
        XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString "k"),
        Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString "v99")))))
      val rawBytes = Word8Vector.fromList [0wxDE, 0wxAD, 0wxBE, 0wxEF]

      val out = XProc.run pipe {
        inputs = [
          ("xml-in", [mkXml "<x/>"]),
          ("json-in", [XProc.jsonDoc jMap]),
          ("text-in", [XProc.textDoc "hello text"]),
          ("bin-in", [XProc.binaryDoc rawBytes])
        ],
        options = []
      }

      val gotBin =
        case getPort (out, "bin-out") of
          [{payload = XProc.BinaryPayload bv, contentType = "application/octet-stream", ...}] => bv = rawBytes
        | _ => false
      val gotJson =
        case getPort (out, "json-out") of
          [{payload = XProc.JsonPayload it, contentType = "application/json", ...}] => serJson it = "{\"k\":\"v99\"}"
        | _ => false
      val gotText =
        case getPort (out, "text-out") of
          [{payload = XProc.TextPayload s, contentType = "text/plain", ...}] => s = "hello text"
        | _ => false

      (* Inline JSON, text, and base64 binary bindings *)
      val inlinePipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:output port='j' pipe='result@jstep'/>" ^
         "  <p:output port='t' pipe='result@tstep'/>" ^
         "  <p:output port='b' pipe='result@bstep'/>" ^
         "  <p:identity name='jstep'><p:with-input><p:inline content-type='application/json' expand-text='false'>{\"a\": [1, 2]}</p:inline></p:with-input></p:identity>" ^
         "  <p:identity name='tstep'><p:with-input><p:inline content-type='text/plain'>line1</p:inline></p:with-input></p:identity>" ^
         "  <p:identity name='bstep'><p:with-input><p:inline content-type='application/octet-stream' encoding='base64'>SGVsbG8=</p:inline></p:with-input></p:identity>" ^
         "</p:declare-step>"))
      val inOut = XProc.run inlinePipe {inputs = [], options = []}
      val inJsonOk =
        case getPort (inOut, "j") of
          [{payload = XProc.JsonPayload it, ...}] => serJson it = "{\"a\":[1,2]}"
        | _ => false
      val inTextOk =
        case getPort (inOut, "t") of
          [{payload = XProc.TextPayload s, ...}] => s = "line1"
        | _ => false
      val inBinOk =
        case getPort (inOut, "b") of
          [{payload = XProc.BinaryPayload bv, ...}] =>
            Word8Vector.length bv = 5 andalso Word8.toInt (Word8Vector.sub (bv, 0)) = 72
        | _ => false
    in
      check ("XML port preserved", singleXmlStr (out, "xml-out") = "<x/>");
      check ("JSON port preserved and queried via ?k", gotJson);
      check ("Text port preserved", gotText);
      check ("Binary port preserved", gotBin);
      check ("Variables read JSON and text ports", singleXmlStr (out, "merged") = "<res j=\"v99\" t=\"hello text\"/>");
      check ("p:document-property reads content-type on JSON port", singleXmlStr (out, "summary") = "<sum ct=\"application/json\"/>");
      check ("p:inline JSON/text/base64-binary bindings", inJsonOk andalso inTextOk andalso inBinOk);

      (* Wrong content-type raises XD0038 *)
      expectErrorCode ("wrong content-type on port raises XD0038", "XD0038", fn () =>
        XProc.run pipe {
          inputs = [
            ("xml-in", [XProc.textDoc "not xml"]),
            ("json-in", [XProc.jsonDoc jMap]),
            ("text-in", [XProc.textDoc "hi"]),
            ("bin-in", [XProc.binaryDoc rawBytes])
          ],
          options = []
        })
    end

  fun testUserSubpipelinesAndLibraryImport () =
    let
      val libXml = Xml.parse
        ("<p:library version='3.0' xmlns:p='http://www.w3.org/ns/xproc' xmlns:my='urn:my'>" ^
         "  <p:declare-step type='my:badge'>" ^
         "    <p:input port='source'/>" ^
         "    <p:output port='result'/>" ^
         "    <p:option name='label' select=\"'OK'\"/>" ^
         "    <p:add-attribute match='/*' attribute-name='badge' attribute-value='{$label}'/>" ^
         "  </p:declare-step>" ^
         "  <p:declare-step type='my:countdown'>" ^
         "    <p:input port='source'/>" ^
         "    <p:output port='result'/>" ^
         "    <p:option name='n' as='xs:integer' xmlns:xs='http://www.w3.org/2001/XMLSchema'/>" ^
         "    <p:choose>" ^
         "      <p:when test='$n le 0'><p:identity/></p:when>" ^
         "      <p:otherwise>" ^
         "        <p:insert position='last-child'>" ^
         "          <p:with-input port='insertion'><p:inline><n>{$n}</n></p:inline></p:with-input>" ^
         "        </p:insert>" ^
         "        <my:countdown>" ^
         "          <p:with-option name='n' select='$n - 1'/>" ^
         "        </my:countdown>" ^
         "      </p:otherwise>" ^
         "    </p:choose>" ^
         "  </p:declare-step>" ^
         "</p:library>")

      val cfg = XProc.withImportResolver (fn u =>
        if Uri.toString u = "urn:my:lib.xpl" then SOME libXml else NONE) XProc.defaultConfig

      val mainPipe = XProc.compile cfg (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc' xmlns:my='urn:my'>" ^
         "  <p:import href='urn:my:lib.xpl'/>" ^
         "  <p:input port='source'/>" ^
         "  <p:output port='result'/>" ^
         "  <p:declare-step type='my:local-wrap'>" ^
         "    <p:input port='source'/>" ^
         "    <p:output port='result'/>" ^
         "    <p:wrap match='/*' wrapper='outer'/>" ^
         "  </p:declare-step>" ^
         "  <my:badge label='V3'/>" ^
         "  <my:countdown n='3'/>" ^
         "  <my:local-wrap/>" ^
         "</p:declare-step>"))

      val out = XProc.run mainPipe {inputs = [("source", [mkXml "<root/>"])], options = []}
    in
      check ("imported library step + recursive step + nested local step",
        singleXmlStr (out, "result") = "<outer><root badge=\"V3\"><n>3</n><n>2</n><n>1</n></root></outer>")
    end

  fun testCompilerAndAvtHardening () =
    let
      (* Variable prefix boundary: $a must NOT falsely match $ab and raise XS0001 *)
      val prefixPipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:output port='result' pipe='result@s1'/>" ^
         "  <p:variable name='a' select='string(/x)' pipe='result@s1'/>" ^
         "  <p:variable name='ab' select=\"'ok'\"/>" ^
         "  <p:identity name='s1'><p:with-input><p:inline><x>{$ab}</x></p:inline></p:with-input></p:identity>" ^
         "</p:declare-step>"))
      val prefixOut = XProc.run prefixPipe {inputs = [], options = []}

      (* Compound step <p:output> referencing an in-scope variable depending on a later step is scheduled after both *)
      val lateVarPipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:output port='result' pipe='result@g'/>" ^
         "  <p:variable name='late' select='string(/in)' pipe='result@prod'/>" ^
         "  <p:group name='g'>" ^
         "    <p:output port='result'><p:inline><out>{$late}</out></p:inline></p:output>" ^
         "    <p:sink><p:with-input><p:empty/></p:with-input></p:sink>" ^
         "  </p:group>" ^
         "  <p:identity name='prod'><p:with-input><p:inline><in>bound-ok</in></p:inline></p:with-input></p:identity>" ^
         "</p:declare-step>"))
      val lateVarOut = XProc.run lateVarPipe {inputs = [], options = []}

      (* p:system-property() rejects foreign-namespace property names *)
      val sysPipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc' xmlns:my='urn:my'>" ^
         "  <p:output port='result'/>" ^
         "  <p:identity><p:with-input><p:inline><sys p=\"{p:system-property('p:version')}\" m=\"{p:system-property('my:version')}\"/></p:inline></p:with-input></p:identity>" ^
         "</p:declare-step>"))
      val sysOut = XProc.run sysPipe {inputs = [], options = []}

      (* exclude-inline-prefixes strips unused namespace declarations on <p:inline> *)
      val exclPipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc' xmlns:unused='urn:u' xmlns:used='urn:k'>" ^
         "  <p:output port='result'/>" ^
         "  <p:identity><p:with-input><p:inline exclude-inline-prefixes='unused'><used:doc xmlns:unused='urn:u' xmlns:used='urn:k'/></p:inline></p:with-input></p:identity>" ^
         "</p:declare-step>"))
      val exclStr = singleXmlStr (XProc.run exclPipe {inputs = [], options = []}, "result")
    in
      check ("variable prefix boundary ($a vs $ab) does not falsely cycle",
        singleXmlStr (prefixOut, "result") = "<x>ok</x>");
      check ("compound step <p:output> variable dependency scheduled before group",
        singleXmlStr (lateVarOut, "result") = "<out>bound-ok</out>");
      check ("p:system-property returns 3.0 for p:version and empty for foreign namespace",
        singleXmlStr (sysOut, "result") = "<sys p=\"3.0\" m=\"\"/>");
      check ("exclude-inline-prefixes strips unused namespace while keeping used one",
        not (String.isSubstring "urn:u" exclStr) andalso String.isSubstring "urn:k" exclStr);
      expectErrorCode ("unknown <p:with-input port='bogus'/> raises XS0010", "XS0010", fn () =>
        XProc.compile XProc.defaultConfig (Xml.parse
          ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
           "  <p:output port='result'/>" ^
           "  <p:identity><p:with-input port='bogus'><p:inline><a/></p:inline></p:with-input></p:identity>" ^
           "</p:declare-step>")));
      expectErrorCode ("cyclic variable reference inside compound step <p:output> raises XS0001", "XS0001", fn () =>
        XProc.compile XProc.defaultConfig (Xml.parse
          ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
           "  <p:output port='result' pipe='result@g'/>" ^
           "  <p:variable name='v' select='string(/out)' pipe='result@g'/>" ^
           "  <p:group name='g'>" ^
           "    <p:output port='result'><p:inline><out>{$v}</out></p:inline></p:output>" ^
           "    <p:sink><p:with-input><p:empty/></p:with-input></p:sink>" ^
           "  </p:group>" ^
           "</p:declare-step>")))
    end

  val tests =
    Test.describe "xproc/core"
      [Test.it "implicit-wiring-and-explicit-pipes" testImplicitWiringAndExplicitPipes,
       Test.it "cycle-detection-XS0001" testCycleDetectionXS0001,
       Test.it "options-variables-avts-tvts" testOptionsVariablesAvtsAndTvts,
       Test.it "multi-content-type-ports" testMultiContentTypePorts,
       Test.it "user-subpipelines-and-library-import" testUserSubpipelinesAndLibraryImport,
       Test.it "compiler-and-avt-hardening" testCompilerAndAvtHardening]
end

structure XProcCoreTestsMain = Main (struct val name = "xproc/core" val tests = XProcCoreTests.tests end)
val () = XProcCoreTestsMain.main ()
