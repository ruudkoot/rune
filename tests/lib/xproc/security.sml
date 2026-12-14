(* libraries: test/unit xml xdm xpath xproc uri encoding json *)
(* Unit tests for XProc 3.0 security sandboxing (D14: default-Deny on p:load,
   p:store, p:http-request, p:os-exec; opt-in withResolver / withOutputSink /
   withCustomStep) and pluggable p:xsl-formatter hook (D7)
   (docs/plans/lib/xml-part2.md, M12). *)

structure XProcSecurityTests =
struct
  val check = Expect.that

  fun qnNs (u, loc) : XmlName.qname = {uri = SOME u, localName = loc, prefix = NONE}
  val pNs = "http://www.w3.org/ns/xproc"

  fun mkXml (s : string) : XProc.port_doc =
    XProc.xmlDoc (Xdm.fromDocument (Xml.parse s))

  fun serXml (n : Xdm.node) : string =
    XdmSerialize.serializeString
      (XdmSerialize.withOmitXmlDecl true XdmSerialize.default)
      (Xdm.singleton (Xdm.Node n))

  fun getPort (outs : (string * XProc.port_doc list) list, p : string) : XProc.port_doc list =
    case List.find (fn (k, _) => k = p) outs of
      SOME (_, ds) => ds
    | NONE => []

  fun expectError (label : string, wantCode : string, msgSub : string option, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle XProc.XProcError {code, message, ...} => SOME (#localName code, message)
    in
      case got of
        NONE => check (label ^ " (expected error " ^ wantCode ^ ", got success)", false)
      | SOME (c, m) =>
          let
            val subOk = case msgSub of NONE => true | SOME s => String.isSubstring s m
          in
            check (label ^ " (got " ^ c ^ ": " ^ m ^ ")", c = wantCode andalso subOk)
          end
    end

  fun testDefaultDenySandbox () =
    let
      val loadPipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:output port='result'/>" ^
         "  <p:load href='https://evil.example/secret.xml'/>" ^
         "</p:declare-step>"))

      val docBindingPipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:output port='result'/>" ^
         "  <p:identity><p:with-input><p:document href='file:///etc/passwd'/></p:with-input></p:identity>" ^
         "</p:declare-step>"))

      val storePipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:output port='result'/>" ^
         "  <p:store href='file:///tmp/should-not-write.xml'>" ^
         "    <p:with-input><p:inline><a/></p:inline></p:with-input>" ^
         "  </p:store>" ^
         "</p:declare-step>"))

      val httpPipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:output port='result'/>" ^
         "  <p:http-request href='http://169.254.169.254/latest/meta-data/'/>" ^
         "</p:declare-step>"))

      val execPipe = XProc.compile XProc.defaultConfig (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
         "  <p:output port='result'/>" ^
         "  <p:os-exec command='/bin/sh' args='-c id'/>" ^
         "</p:declare-step>"))
    in
      expectError ("p:load denied by default (XC0011)", "XC0011", NONE, fn () =>
        XProc.run loadPipe {inputs = [], options = []});
      expectError ("p:document denied by default (XC0011)", "XC0011", NONE, fn () =>
        XProc.run docBindingPipe {inputs = [], options = []});
      expectError ("p:store denied by default (XC0050)", "XC0050", NONE, fn () =>
        XProc.run storePipe {inputs = [], options = []});
      expectError ("p:http-request denied by default (XC0077)", "XC0077", NONE, fn () =>
        XProc.run httpPipe {inputs = [], options = []});
      expectError ("p:os-exec denied by default (XC0064)", "XC0064", NONE, fn () =>
        XProc.run execPipe {inputs = [], options = []})
    end

  fun testOptInResolverSinkAndCustomSteps () =
    let
      val stored = ref ([] : (string * XProc.port_doc) list)
      val res : XPath.resource_resolver = {
        loadDoc = fn u =>
          if Uri.toString u = "urn:res:doc.xml" then SOME (Xdm.fromDocument (Xml.parse "<loaded>yes</loaded>"))
          else NONE,
        loadText = fn (u, _) =>
          if Uri.toString u = "urn:res:note.txt" then SOME "hello-from-resolver"
          else NONE,
        loadCollection = fn _ => NONE
      }

      val mockHttp : XProc.step_handler = fn {options, ...} =>
        let
          val hrefStr =
            case List.find (fn (q, _) => #localName q = "href") options of
              SOME (_, s) =>
                (case Xdm.head s of SOME it => XPathEval.stringValueOfItem it | NONE => "")
            | NONE => ""
        in
          [("result", [XProc.textDoc ("HTTP-MOCK:" ^ hrefStr)]),
           ("report", [mkXml "<c:report xmlns:c='http://www.w3.org/ns/xproc-step' status='200'/>"])]
        end

      val mockExec : XProc.step_handler = fn {options, ...} =>
        let
          val cmdStr =
            case List.find (fn (q, _) => #localName q = "command") options of
              SOME (_, s) =>
                (case Xdm.head s of SOME it => XPathEval.stringValueOfItem it | NONE => "")
            | NONE => ""
        in
          [("result", [XProc.textDoc ("EXEC-MOCK:" ^ cmdStr)]),
           ("error", []),
           ("exit-status", [mkXml "<c:result xmlns:c='http://www.w3.org/ns/xproc-step'>0</c:result>"])]
        end

      val customReverse : XProc.step_handler = fn {inputs, ...} =>
        let
          val txt =
            case List.find (fn (p, _) => p = "source") inputs of
              SOME (_, [{payload = XProc.TextPayload s, ...}]) => String.implode (List.rev (String.explode s))
            | _ => ""
        in
          [("result", [XProc.textDoc txt])]
        end

      val cfg =
        XProc.withCustomStep (qnNs ("urn:custom", "reverse"), customReverse)
          (XProc.withCustomStep (qnNs (pNs, "os-exec"), mockExec)
            (XProc.withCustomStep (qnNs (pNs, "http-request"), mockHttp)
              (XProc.withOutputSink (fn (u, d) => stored := (Uri.toString u, d) :: !stored)
                (XProc.withResolver res XProc.defaultConfig))))

      val pipe = XProc.compile cfg (Xml.parse
        ("<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc' xmlns:ex='urn:custom'>" ^
         "  <p:output port='loaded-xml' pipe='result@s1'/>" ^
         "  <p:output port='stored-uri' pipe='result-uri@s2'/>" ^
         "  <p:output port='http-out' pipe='result@s3'/>" ^
         "  <p:output port='exec-out' pipe='result@s4'/>" ^
         "  <p:output port='rev-out' primary='true' pipe='result@s5'/>" ^
         "  <p:load name='s1' href='urn:res:doc.xml'/>" ^
         "  <p:store name='s2' href='urn:out:saved.xml'/>" ^
         "  <p:http-request name='s3' href='https://api.example/v1'/>" ^
         "  <p:os-exec name='s4' command='echo'/>" ^
         "  <ex:reverse name='s5'><p:with-input><p:document href='urn:res:note.txt' content-type='text/plain'/></p:with-input></ex:reverse>" ^
         "</p:declare-step>"))

      val out = XProc.run pipe {inputs = [], options = []}
      val loadedXml =
        case getPort (out, "loaded-xml") of
          [{payload = XProc.XmlPayload n, ...}] => serXml n
        | _ => ""
      val storedUri =
        case getPort (out, "stored-uri") of
          [{payload = XProc.XmlPayload n, ...}] => Xdm.stringValue n
        | _ => ""
      val httpOut =
        case getPort (out, "http-out") of
          [{payload = XProc.TextPayload s, ...}] => s
        | _ => ""
      val execOut =
        case getPort (out, "exec-out") of
          [{payload = XProc.TextPayload s, ...}] => s
        | _ => ""
      val revOut =
        case getPort (out, "rev-out") of
          [{payload = XProc.TextPayload s, ...}] => s
        | _ => ""
    in
      check ("opt-in withResolver loads XML via p:load", loadedXml = "<loaded>yes</loaded>");
      check ("opt-in withOutputSink invoked with URI and document",
        List.length (!stored) = 1 andalso #1 (List.hd (!stored)) = "urn:out:saved.xml" andalso
        storedUri = "urn:out:saved.xml");
      check ("opt-in withCustomStep overrides p:http-request", httpOut = "HTTP-MOCK:https://api.example/v1");
      check ("opt-in withCustomStep overrides p:os-exec", execOut = "EXEC-MOCK:echo");
      check ("opt-in withCustomStep custom step ex:reverse over p:document", revOut = "revloser-morf-olleh")
    end

  fun testXslFormatterHookD7 () =
    let
      val xpl =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source'/>" ^
        "  <p:output port='result'/>" ^
        "  <p:xsl-formatter content-type='application/pdf'/>" ^
        "</p:declare-step>"

      val defaultPipe = XProc.compile XProc.defaultConfig (Xml.parse xpl)

      val calledOpts = ref ([] : (string * string) list)
      val pdfHeader = Word8Vector.fromList [0wx25, 0wx50, 0wx44, 0wx46, 0wx2D, 0wx31, 0wx2E, 0wx37] (* %PDF-1.7 *)
      val cfg = XProc.withXslFormatter (fn (doc, opts) =>
        let
          val () =
            calledOpts := List.map (fn (q, s) =>
              (#localName q, case Xdm.head s of SOME it => XPathEval.stringValueOfItem it | NONE => "")
            ) opts
          val txt = case #payload doc of XProc.XmlPayload n => Xdm.stringValue n | _ => ""
          val body = Word8Vector.tabulate (size txt, fn i => Word8.fromInt (Char.ord (String.sub (txt, i))))
        in
          {contentType = "application/pdf",
           properties = #properties doc,
           payload = XProc.BinaryPayload (Word8Vector.concat [pdfHeader, body])}
        end) XProc.defaultConfig

      val hookedPipe = XProc.compile cfg (Xml.parse xpl)
      val out = XProc.run hookedPipe {inputs = [("source", [mkXml "<fo:root xmlns:fo='http://www.w3.org/1999/XSL/Format'>HelloFO</fo:root>"])], options = []}
      val pdfOk =
        case getPort (out, "result") of
          [{contentType = "application/pdf", payload = XProc.BinaryPayload bv, ...}] =>
            Word8Vector.length bv = 15 andalso
            Word8.toInt (Word8Vector.sub (bv, 0)) = 0x25 andalso
            Word8.toInt (Word8Vector.sub (bv, 1)) = 0x50
        | _ => false
      val gotCtOpt = List.exists (fn (k, v) => k = "content-type" andalso v = "application/pdf") (!calledOpts)
    in
      expectError ("p:xsl-formatter unconfigured raises XC0053 per D7", "XC0053",
        SOME "withXslFormatter", fn () =>
          XProc.run defaultPipe {inputs = [("source", [mkXml "<fo/>"])], options = []});
      check ("withXslFormatter callback produces application/pdf binary payload", pdfOk);
      check ("withXslFormatter callback receives step options", gotCtOpt)
    end

  val tests =
    Test.describe "xproc/security"
      [Test.it "default-deny-sandbox" testDefaultDenySandbox,
       Test.it "opt-in-resolver-sink-custom-steps" testOptInResolverSinkAndCustomSteps,
       Test.it "xsl-formatter-hook-D7" testXslFormatterHookD7]
end

structure XProcSecurityTestsMain = Main (struct val name = "xproc/security" val tests = XProcSecurityTests.tests end)
val () = XProcSecurityTestsMain.main ()
