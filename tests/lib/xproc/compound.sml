(* libraries: test/unit xml xdm xpath xproc uri encoding json *)
(* Unit tests for XProc 3.0 compound steps: p:for-each, p:viewport,
   p:choose/p:when/p:otherwise, p:if, p:group, and p:try/p:catch/p:finally
   (docs/plans/lib/xml-part2.md, M12). *)

structure XProcCompoundTests =
struct
  val check = Expect.that

  fun serXml (n : Xdm.node) : string =
    XdmSerialize.serializeString
      (XdmSerialize.withOmitXmlDecl true XdmSerialize.default)
      (Xdm.singleton (Xdm.Node n))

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

  fun expectErrorCode (label : string, wantCode : string, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle XProc.XProcError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (expected " ^ wantCode ^ ")", got = SOME wantCode)
    end

  fun testForEach () =
    let
      val xpl =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source' sequence='true'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:for-each>" ^
        "    <p:add-attribute match='/*' attribute-name='pos' attribute-value='{p:iteration-position()}'/>" ^
        "    <p:add-attribute match='/*' attribute-name='of' attribute-value='{p:iteration-size()}'/>" ^
        "  </p:for-each>" ^
        "  <p:wrap-sequence wrapper='list'/>" ^
        "</p:declare-step>"
      val p = XProc.compile XProc.defaultConfig (Xml.parse xpl)
      val out = XProc.run p {inputs = [("source", [mkXml "<a>1</a>", mkXml "<a>2</a>", mkXml "<a>3</a>"])], options = []}
      val outEmpty = XProc.run p {inputs = [("source", [])], options = []}
    in
      check ("p:for-each binds p:iteration-position() and p:iteration-size()",
        singleXmlStr (out, "result") =
        "<list><a pos=\"1\" of=\"3\">1</a><a pos=\"2\" of=\"3\">2</a><a pos=\"3\" of=\"3\">3</a></list>");
      check ("p:for-each over empty sequence produces empty output",
        singleXmlStr (outEmpty, "result") = "<list/>")
    end

  fun testViewport () =
    let
      (* Replace matched subtrees in document order while preserving surrounding markup, comments, PIs, and outermost semantics *)
      val xpl =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:viewport match='sec'>" ^
        "    <p:add-attribute match='/*' attribute-name='idx' attribute-value='{p:iteration-position()}/{p:iteration-size()}'/>" ^
        "    <p:rename match='/*' new-name='section'/>" ^
        "  </p:viewport>" ^
        "</p:declare-step>"
      val p = XProc.compile XProc.defaultConfig (Xml.parse xpl)
      val inXml = "<doc a='1'><!--keep--><sec><sec>nested</sec></sec><mid/><?pi ok?><sec>two</sec></doc>"
      val out = XProc.run p {inputs = [("source", [mkXml inXml])], options = []}

      (* Viewport deleting matched elements via p:empty *)
      val delXpl =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:viewport match='bad'>" ^
        "    <p:output port='result' sequence='true'><p:empty/></p:output>" ^
        "    <p:sink/>" ^
        "  </p:viewport>" ^
        "</p:declare-step>"
      val delOut = XProc.run (XProc.compile XProc.defaultConfig (Xml.parse delXpl))
        {inputs = [("source", [mkXml "<r><ok/><bad>x</bad><ok2/></r>"])], options = []}
    in
      check ("p:viewport preserves surrounding markup, comments, PIs, and outermost-only matching",
        singleXmlStr (out, "result") =
        "<doc a=\"1\"><!--keep--><section idx=\"1/2\"><sec>nested</sec></section><mid/><?pi ok?><section idx=\"2/2\">two</section></doc>");
      check ("p:viewport replacing matched nodes with empty sequence removes them",
        singleXmlStr (delOut, "result") = "<r><ok/><ok2/></r>");
      expectErrorCode ("p:viewport matching attribute node raises XD0010", "XD0010", fn () =>
        XProc.run (XProc.compile XProc.defaultConfig (Xml.parse
          ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
           "  <p:input port='source'/>" ^
           "  <p:output port='result'/>" ^
           "  <p:viewport match='@a'><p:identity/></p:viewport>" ^
           "</p:declare-step>")))
          {inputs = [("source", [mkXml "<r a='1'/>"])], options = []})
    end

  fun testChooseIfAndGroup () =
    let
      val choosePipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:input port='source'/>" ^
         "  <p:output port='result'/>" ^
         "  <p:choose>" ^
         "    <p:when test='/n &lt; 0'><p:add-attribute match='/*' attribute-name='sign' attribute-value='neg'/></p:when>" ^
         "    <p:when test='/n = 0'><p:add-attribute match='/*' attribute-name='sign' attribute-value='zero'/></p:when>" ^
         "    <p:otherwise><p:add-attribute match='/*' attribute-name='sign' attribute-value='pos'/></p:otherwise>" ^
         "  </p:choose>" ^
         "</p:declare-step>"))

      val ifPipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:input port='source'/>" ^
         "  <p:output port='result'/>" ^
         "  <p:if test='/item/@flag = \"yes\"'>" ^
         "    <p:add-attribute match='/*' attribute-name='flagged' attribute-value='true'/>" ^
         "  </p:if>" ^
         "</p:declare-step>"))

      val groupPipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:input port='source'/>" ^
         "  <p:output port='result'/>" ^
         "  <p:group>" ^
         "    <p:variable name='v' select=\"'scoped'\"/>" ^
         "    <p:add-attribute match='/*' attribute-name='g' attribute-value='{$v}'/>" ^
         "  </p:group>" ^
         "</p:declare-step>"))

      val cNeg = XProc.run choosePipe {inputs = [("source", [mkXml "<n>-5</n>"])], options = []}
      val cZero = XProc.run choosePipe {inputs = [("source", [mkXml "<n>0</n>"])], options = []}
      val cPos = XProc.run choosePipe {inputs = [("source", [mkXml "<n>9</n>"])], options = []}
      val ifT = XProc.run ifPipe {inputs = [("source", [mkXml "<item flag='yes'/>"])], options = []}
      val ifF = XProc.run ifPipe {inputs = [("source", [mkXml "<item flag='no'/>"])], options = []}
      val grp = XProc.run groupPipe {inputs = [("source", [mkXml "<x/>"])], options = []}
    in
      check ("p:choose first when", singleXmlStr (cNeg, "result") = "<n sign=\"neg\">-5</n>");
      check ("p:choose second when", singleXmlStr (cZero, "result") = "<n sign=\"zero\">0</n>");
      check ("p:choose otherwise", singleXmlStr (cPos, "result") = "<n sign=\"pos\">9</n>");
      check ("p:if true runs body", singleXmlStr (ifT, "result") = "<item flag=\"yes\" flagged=\"true\"/>");
      check ("p:if false passes input through unchanged", singleXmlStr (ifF, "result") = "<item flag=\"no\"/>");
      check ("p:group scopes variable and passes output", singleXmlStr (grp, "result") = "<x g=\"scoped\"/>");
      expectErrorCode ("p:choose with no match and no otherwise raises XD0004", "XD0004", fn () =>
        XProc.run (XProc.compile XProc.defaultConfig (Xml.parse
          ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
           "  <p:input port='source'/>" ^
           "  <p:output port='result'/>" ^
           "  <p:choose><p:when test='false()'><p:identity/></p:when></p:choose>" ^
           "</p:declare-step>")))
          {inputs = [("source", [mkXml "<a/>"])], options = []});
      expectErrorCode ("p:choose mismatched branch output ports raises XS0009", "XS0009", fn () =>
        XProc.compile XProc.defaultConfig (Xml.parse
          ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
           "  <p:input port='source'/>" ^
           "  <p:output port='result'/>" ^
           "  <p:choose>" ^
           "    <p:when test='true()'><p:output port='a'/><p:identity/></p:when>" ^
           "    <p:otherwise><p:output port='b'/><p:identity/></p:otherwise>" ^
           "  </p:choose>" ^
           "</p:declare-step>")))
    end

  fun testTryCatchAndFinally () =
    let
      val finallyCount = ref 0
      val cfg = XProc.withOutputSink (fn _ => finallyCount := !finallyCount + 1) XProc.defaultConfig

      (* Specific catch code, catch-all fallback, reading <c:errors><c:error code="..."> on error port, plus p:finally *)
      val tryPipe = XProc.compile cfg (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc' xmlns:my='urn:err' xmlns:c='http://www.w3.org/ns/xproc-step'>" ^
         "  <p:input port='source'/>" ^
         "  <p:output port='result'/>" ^
         "  <p:try>" ^
         "    <p:choose>" ^
         "      <p:when test='/req/@mode = \"ok\"'><p:add-attribute match='/*' attribute-name='status' attribute-value='ok'/></p:when>" ^
         "      <p:when test='/req/@mode = \"e1\"'><p:error code='my:E1'><p:with-input><p:inline><msg>boom-one</msg></p:inline></p:with-input></p:error></p:when>" ^
         "      <p:when test='/req/@mode = \"e2\"'><p:error code='my:E2'><p:with-input><p:inline><msg>boom-two</msg></p:inline></p:with-input></p:error></p:when>" ^
         "      <p:otherwise>" ^
         "        <p:compare fail-if-not-equal='true'>" ^
         "          <p:with-input port='source'><p:inline><a/></p:inline></p:with-input>" ^
         "          <p:with-input port='alternate'><p:inline><b/></p:inline></p:with-input>" ^
         "        </p:compare>" ^
         "      </p:otherwise>" ^
         "    </p:choose>" ^
         "    <p:catch code='my:E1'>" ^
         "      <p:variable name='m' select='string(/c:errors/c:error)'/>" ^
         "      <p:variable name='cd' select='string(/c:errors/c:error/@code)'/>" ^
         "      <p:identity><p:with-input><p:inline><caught which='E1' code='{$cd}'>{$m}</caught></p:inline></p:with-input></p:identity>" ^
         "    </p:catch>" ^
         "    <p:catch>" ^
         "      <p:identity/>" ^
         "    </p:catch>" ^
         "    <p:finally>" ^
         "      <p:store href='urn:finally:ping'><p:with-input><p:inline><done/></p:inline></p:with-input></p:store>" ^
         "      <p:sink/>" ^
         "    </p:finally>" ^
         "  </p:try>" ^
         "</p:declare-step>"))

      val rOk = XProc.run tryPipe {inputs = [("source", [mkXml "<req mode='ok'/>"])], options = []}
      val rE1 = XProc.run tryPipe {inputs = [("source", [mkXml "<req mode='e1'/>"])], options = []}
      val rE2 = XProc.run tryPipe {inputs = [("source", [mkXml "<req mode='e2'/>"])], options = []}
      val rCmp = XProc.run tryPipe {inputs = [("source", [mkXml "<req mode='cmp'/>"])], options = []}

      (* Uncaught error still executes p:finally before propagating *)
      val uncaughtPipe = XProc.compile cfg (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc' xmlns:my='urn:err'>" ^
         "  <p:output port='result'/>" ^
         "  <p:try>" ^
         "    <p:error code='my:UNCAUGHT'/>" ^
         "    <p:catch code='my:OTHER'><p:identity/></p:catch>" ^
         "    <p:finally>" ^
         "      <p:store href='urn:finally:uncaught'><p:with-input><p:inline><done/></p:inline></p:with-input></p:store>" ^
         "      <p:sink/>" ^
         "    </p:finally>" ^
         "  </p:try>" ^
         "</p:declare-step>"))
      (* p:try with custom non-'result' primary output delivers p:catch output on that port *)
      val customOutPipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc' xmlns:my='urn:err'>" ^
         "  <p:output port='result' pipe='custom@t'/>" ^
         "  <p:try name='t'>" ^
         "    <p:output port='custom' primary='true'/>" ^
         "    <p:error code='my:BOOM'/>" ^
         "    <p:catch><p:identity><p:with-input><p:inline><recovered/></p:inline></p:with-input></p:identity></p:catch>" ^
         "  </p:try>" ^
         "</p:declare-step>"))
      val rCustom = XProc.run customOutPipe {inputs = [], options = []}
    in
      check ("p:try success path", singleXmlStr (rOk, "result") = "<req mode=\"ok\" status=\"ok\"/>");
      check ("p:catch code='my:E1' reads c:errors/c:error code and message",
        singleXmlStr (rE1, "result") = "<caught which=\"E1\" code=\"my:E1\">boom-one</caught>");
      check ("p:catch catch-all exposes <c:errors><c:error> on error port",
        String.isSubstring "<c:errors" (singleXmlStr (rE2, "result")) andalso
        String.isSubstring "boom-two" (singleXmlStr (rE2, "result")));
      check ("p:catch catches standard step error XC0019",
        String.isSubstring "XC0019" (singleXmlStr (rCmp, "result")));
      check ("p:finally ran on all 4 try outcomes", !finallyCount = 4);
      expectErrorCode ("uncaught error propagates after p:finally", "UNCAUGHT", fn () =>
        XProc.run uncaughtPipe {inputs = [], options = []});
      check ("p:finally also ran on uncaught error", !finallyCount = 5);
      check ("p:try with non-result primary output delivers catch on custom port",
        singleXmlStr (rCustom, "result") = "<recovered/>")
    end

  val tests =
    Test.describe "xproc/compound"
      [Test.it "for-each" testForEach,
       Test.it "viewport" testViewport,
       Test.it "choose-if-group" testChooseIfAndGroup,
       Test.it "try-catch-finally" testTryCatchAndFinally]
end

structure XProcCompoundTestsMain = Main (struct val name = "xproc/compound" val tests = XProcCompoundTests.tests end)
val () = XProcCompoundTestsMain.main ()
