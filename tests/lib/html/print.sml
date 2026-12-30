(* libraries: test/unit html encoding pretty xml *)
(* Unit tests for Html serialization, Wadler-Lindig pretty printing,
   html5lib tree dump format, and XML interop. *)

structure HtmlPrintTests =
struct
  val check = Expect.that

  fun testSerializationBasic () =
    let
      val src = "<!DOCTYPE html><html><head><title>Test Title</title></head><body><div id=\"main\" class=\"container\"><p>Hello &amp; welcome &lt;user&gt;!</p><img src=\"logo.png\" alt=\"Logo\"><br><input type=\"checkbox\" checked></div></body></html>"
      val doc = Html.parse src
      val out = Html.toString doc
      val () = check ("doctype in output", String.isSubstring "<!DOCTYPE html>" out)
      val () = check ("escaped amp in output", String.isSubstring "&amp;" out)
      val () = check ("escaped lt in output", String.isSubstring "&lt;" out)
      val () = check ("void img has no closing tag", String.isSubstring "<img src=\"logo.png\" alt=\"Logo\">" out andalso not (String.isSubstring "</img>" out))
      val () = check ("void br has no closing tag", String.isSubstring "<br>" out andalso not (String.isSubstring "</br>" out))
      val () = check ("minimized boolean attr", String.isSubstring "checked" out)
    in
      ()
    end

  fun testSerializationRoundtrip () =
    let
      val src = "<!DOCTYPE html><html><head><title>Roundtrip</title></head><body><div><h1>Heading</h1><p>Some text</p></div></body></html>"
      val doc1 = Html.parse src
      val str1 = Html.toString doc1
      val doc2 = Html.parse str1
      val str2 = Html.toString doc2
      val () = check ("roundtrip string equality", str1 = str2)
      val () = check ("roundtrip title preserved", Html.titleText doc2 = SOME "Roundtrip")
    in
      ()
    end

  fun testWriteFragmentAndElement () =
    let
      val ctx = {contextNs = Html.HtmlNs, contextTag = "div"}
      val nodes = Html.parseFragment HtmlConfig.default ctx "<span>Alpha</span><b>Beta</b>"
      val fragStr = Html.writeFragment Html.defaultWriteConfig nodes
      val () = check ("writeFragment", fragStr = "<span>Alpha</span><b>Beta</b>")
      val el = case List.hd nodes of Html.Element e => e | _ => raise Fail "expected element"
      val elStr = Html.writeElement Html.defaultWriteConfig el
      val () = check ("writeElement", elStr = "<span>Alpha</span>")
    in
      ()
    end

  fun testPrettyPrinting () =
    let
      val src = "<!DOCTYPE html><html><head><title>Pretty</title></head><body><div><p>Formatted text</p></div></body></html>"
      val doc = Html.parse src
      val prettyStr = Html.pretty 40 doc
      val () = check ("pretty output contains title", String.isSubstring "Pretty" prettyStr)
      val () = check ("pretty output contains newlines", String.isSubstring "\n" prettyStr)

      val pcfg : Html.pretty_config = {
        indent = 4,
        escapeNbsp = false,
        minimizeBooleanAttrs = true,
        trimIgnorableWhitespace = true
      }
      val pretty4 = Html.prettyWith pcfg 30 doc
      val () = check ("prettyWith custom indent", String.isSubstring "Formatted text" pretty4)

      val rdoc = Html.toDoc pcfg doc
      val () = check ("toDoc produces doc", true)
    in
      ()
    end

  fun testHtml5libTreeFormat () =
    let
      val src = "<!DOCTYPE html><html><head></head><body><div class=\"box\"><p>Hello</p></div></body></html>"
      val doc = Html.parse src
      val dump = Html.html5libTreeFormat doc
      val () = check ("tree format starts with pipe", String.isPrefix "| " dump)
      val () = check ("tree format contains doctype line", String.isSubstring "| <!DOCTYPE html>" dump)
      val () = check ("tree format contains <html>", String.isSubstring "| <html>" dump)
      val () = check ("tree format contains attribute line", String.isSubstring "class=\"box\"" dump)
      val () = check ("tree format contains text line", String.isSubstring "\"Hello\"" dump)
    in
      ()
    end

  fun testXmlInterop () =
    let
      val src = "<!DOCTYPE html><html><head><title>XML Test</title></head><body><div id=\"content\"><p>Paragraph in XML</p></div></body></html>"
      val doc = Html.parse src
      val xmlDoc = Html.toXml doc
      val () = check ("xmlDoc root localName is html", #localName (#name (#root xmlDoc)) = "html")
      val () = check ("xmlDoc root uri is xhtml", #uri (#name (#root xmlDoc)) = SOME "http://www.w3.org/1999/xhtml")

      val roundtripDoc = Html.fromXml xmlDoc
      val rtTitle = Html.titleText roundtripDoc
      val () = check ("fromXml roundtrip preserves title", rtTitle = SOME "XML Test")

      (* Coerce test with arbitrary characters *)
      val docCoerce = Html.toXmlCoerce doc
      val () = check ("toXmlCoerce succeeds", #localName (#name (#root docCoerce)) = "html")
    in
      ()
    end

  fun testWhitespaceSensitiveElements () =
    let
      val src = "<!DOCTYPE html><html><head><title>WS</title><style>body { margin: 0; }</style><script>var x = 1 < 2;</script></head><body><pre>  line 1\n  line 2  </pre><textarea>  text  </textarea><listing>  listing  </listing><xmp>  <b>raw</b>  </xmp></body></html>"
      val doc = Html.parse src
      val widths = [20, 40, 80, 120]
      fun verifyWidth w =
        let
          val pstr = Html.pretty w doc
          val pdoc = Html.parse pstr
          val preText =
            case HtmlSelect.selectFirst "pre" pdoc of
                SOME c => Html.textContent (HtmlCursor.current c)
              | NONE => ""
          val taText =
            case HtmlSelect.selectFirst "textarea" pdoc of
                SOME c => Html.textContent (HtmlCursor.current c)
              | NONE => ""
          val scriptText =
            case HtmlSelect.selectFirst "script" pdoc of
                SOME c => Html.textContent (HtmlCursor.current c)
              | NONE => ""
          val styleText =
            case HtmlSelect.selectFirst "style" pdoc of
                SOME c => Html.textContent (HtmlCursor.current c)
              | NONE => ""
        in
          check ("pre text preserved at width " ^ Int.toString w, preText = "  line 1\n  line 2  ");
          check ("textarea text preserved at width " ^ Int.toString w, taText = "  text  ");
          check ("script text preserved at width " ^ Int.toString w, scriptText = "var x = 1 < 2;");
          check ("style text preserved at width " ^ Int.toString w, styleText = "body { margin: 0; }")
        end
      val () = List.app verifyWidth widths
    in
      ()
    end

  fun testInlinePhrasingWhitespace () =
    let
      val src = "<!DOCTYPE html><html><head><title>P</title></head><body><p>Hello <b>world</b>!</p></body></html>"
      val doc = Html.parse src
      val pstr = Html.pretty 80 doc
      val () = check ("no unwanted space before punctuation or inside b",
                      String.isSubstring "<p>Hello <b>world</b>!</p>" pstr)
    in
      ()
    end

  fun testXmlCommentAndAttrSanitization () =
    let
      val src = "<!DOCTYPE html><html><!-- prolog -- comment - --><body><!-- inside -- comment ---><div 1=\"first\" 1=\"second\" a=\"x\" a=\"y\"><p>Text</p></div></body><!-- epilog -- - --></html>"
      val doc = Html.parse src
      val xdoc = Html.toXmlCoerce doc
      val xstr = Xml.toString xdoc
      val reparsed = Xml.parse xstr
      val () = check ("coerced xml parsed without error", #localName (#name (#root reparsed)) = "html")

      (* Strict rejection *)
      val badCommentDoc = Html.parse "<!DOCTYPE html><html><!-- bad -- comment --><body><p>Hi</p></body></html>"
      val strictFailedComment =
        (Html.toXml badCommentDoc; false) handle HtmlPos.HtmlError _ => true
      val () = check ("strict toXml rejects comment with --", strictFailedComment)

      val badCommentTrailingDoc : Html.document = {
        quirks = Html.NoQuirks,
        encoding = Encoding.Utf8,
        baseUri = NONE,
        nodes = [Html.DocComment "bad comment-",
                 Html.DocElement {
                   ns = Html.HtmlNs,
                   tag = "html",
                   attributes = [],
                   children = [],
                   templateContent = NONE
                 }]
      }
      val strictFailedTrailing =
        (Html.toXml badCommentTrailingDoc; false) handle HtmlPos.HtmlError _ => true
      val () = check ("strict toXml rejects comment ending with -", strictFailedTrailing)
    in
      ()
    end

  (* Processing instructions in serialization, pretty printing, the html5lib
     tree dump, the streaming writer and the XML bridge. *)
  fun testProcessingInstructions () =
    let
      val doc = Html.parse "<?a b?><p>x<?c d?></p></html><?e f?>"
      val () = check ("serialization",
                      Html.toString doc = "<?a b?><html><head></head><body><p>x<?c d?></p></body></html><?e f?>");
      val () = check ("a processing instruction as a fragment node",
                      Html.writeNode Html.defaultWriteConfig (HtmlBuild.processingInstruction "t" "d e") = "<?t d e?>");
      val () = check ("pretty printing keeps it",
                      String.isSubstring "<?c d?>" (Html.pretty 80 doc) andalso String.isSubstring "<?a b?>" (Html.pretty 80 doc));
      val () = check ("html5lib tree dump",
                      Html.html5libTreeFormat (Html.parse "<?a b?>") = "| <?a b>\n| <html>\n|   <head>\n|   <body>\n");
      val () = check ("writerToBinStream escapes attributes and streams PI/comments",
                      let
                        val tmp = OS.FileSys.tmpName ()
                        val bos = BinIO.openOut tmp
                        val w = HtmlStream.writerToBinStream HtmlStream.defaultWriteOptions bos
                        val () = HtmlStream.writeEvent (w, HtmlStream.WriteDoctype {name = SOME "html", publicId = NONE, systemId = NONE})
                        val () = HtmlStream.writeEvent (w, HtmlStream.WriteStartTag {name = "p", attributes = [("data-q", "a\"b&c<d>e")]})
                        val () = HtmlStream.writeEvent (w, HtmlStream.WriteComment "c")
                        val () = HtmlStream.writeEvent (w, HtmlStream.WriteProcessingInstruction {target = "pi", data = "v"})
                        val () = HtmlStream.writeEvent (w, HtmlStream.WriteText "hi")
                        val () = HtmlStream.writeEvent (w, HtmlStream.WriteEndTag "p")
                        val () = HtmlStream.finishWriter w
                        val () = BinIO.closeOut bos
                        val bis = BinIO.openIn tmp
                        val bytes = BinIO.inputAll bis
                        val () = BinIO.closeIn bis
                        val () = OS.FileSys.remove tmp
                        val txt = Byte.bytesToString bytes
                        val rep = Html.parseBytes HtmlConfig.default bytes
                        val pEl = hd (case Html.bodyElement rep of SOME b => #children b | NONE => [])
                        val attrV = case pEl of Html.Element e => Html.getAttr (e, "data-q") | _ => NONE
                      in
                        String.isSubstring "&quot;" txt
                        andalso String.isSubstring "&amp;" txt
                        andalso String.isSubstring "<!--c-->" txt
                        andalso String.isSubstring "<?pi v?>" txt
                        andalso attrV = SOME "a\"b&c<d>e"
                      end);
      (* XML bridge *)
      val xdoc = Html.toXml (Html.parse "<?a b?><p>x<?c d?></p></html><?e f?>")
      val () = check ("the prolog and epilog carry processing instructions",
                      #prolog xdoc = [Xml.PrologPI {target = "a", data = "b"}]
                      andalso #epilog xdoc = [Xml.PrologPI {target = "e", data = "f"}]);
      val () = check ("an element child becomes an XML processing instruction",
                      Xml.toString xdoc <> "" andalso String.isSubstring "<?c d?>" (Xml.toString xdoc));
      val back = Html.fromXml (Xml.parse "<?a b?><r><?c d?></r><?e f?>")
      val () = check ("XML processing instructions come back",
                      (case #nodes back of
                           [Html.DocProcessingInstruction {target = "a", data = "b"}, Html.DocElement el, Html.DocProcessingInstruction {target = "e", data = "f"}] =>
                             #children el = [Html.ProcessingInstruction {target = "c", data = "d"}]
                         | _ => false));
      val () = check ("toXml accepts what the parser produces",
                      (Html.toXml (Html.parse "<p><?a b?></p>"); true));
      val odd = [Html.DocElement {ns = Html.HtmlNs, tag = "p", attributes = [],
                                   children = [Html.ProcessingInstruction {target = "xml", data = "x?>y"}],
                                   templateContent = NONE}]
      val oddDoc = {quirks = Html.NoQuirks, encoding = Encoding.Utf8, baseUri = NONE, nodes = odd}
      val () = check ("toXml rejects an xml target",
                      (Html.toXml oddDoc; false) handle HtmlPos.HtmlError e => #code e = "invalid-xml-pi-target");
      val () = check ("toXmlCoerce drops an xml target",
                      #children (#root (Html.toXmlCoerce oddDoc)) = [])
      val () = check ("toXmlCoerce repairs ?> in the data",
                      let
                        val d = {quirks = Html.NoQuirks, encoding = Encoding.Utf8, baseUri = NONE,
                                 nodes = [Html.DocElement {ns = Html.HtmlNs, tag = "p", attributes = [],
                                                           children = [Html.ProcessingInstruction {target = "t", data = "x?>y"}],
                                                           templateContent = NONE}]}
                      in #children (#root (Html.toXmlCoerce d)) = [Xml.PI {target = "t", data = "x? >y"}] end)
    in
      ()
    end

  fun testCommentBreakoutRejection () =
    let
      fun rejects f =
        (f (); false) handle HtmlPos.HtmlError _ => true
      val badPayloads = [
        ">",
        ">x",
        "->",
        "->x",
        "<!--",
        "<!--x",
        "x<!--y",
        "-->",
        "x-->y",
        "--!>",
        "x--!>y",
        "<!-",
        "x<!-"
      ]
      val safePayloads = [
        "",
        " hello ",
        "-",
        "--",
        "<!",
        "x > y",
        "a -> b"
      ]
      fun checkBadStream s =
        let
          val out = ref []
          val w = HtmlStream.writerToSink HtmlStream.defaultWriteOptions (fn chunk => out := chunk :: !out)
        in
          rejects (fn () => HtmlStream.writeEvent (w, HtmlStream.WriteComment s))
          andalso null (!out)
        end
      fun checkBadNode s =
        rejects (fn () => Html.writeNode Html.defaultWriteConfig (Html.Comment s))
      fun checkBadDoc s =
        let
          val doc = {
            quirks = Html.NoQuirks,
            encoding = Encoding.Utf8,
            baseUri = NONE,
            nodes = [Html.DocComment s]
          }
        in
          rejects (fn () => Html.toString doc)
        end
      fun checkSafeStream s =
        let
          val out = ref []
          val w = HtmlStream.writerToSink HtmlStream.defaultWriteOptions (fn chunk => out := chunk :: !out)
          val () = HtmlStream.writeEvent (w, HtmlStream.WriteComment s)
          val () = HtmlStream.finishWriter w
        in
          String.concat (List.rev (!out)) = ("<!--" ^ s ^ "-->")
        end
      fun checkSafeDoc s =
        let
          val doc = {
            quirks = Html.NoQuirks,
            encoding = Encoding.Utf8,
            baseUri = NONE,
            nodes = [Html.DocComment s]
          }
        in
          Html.writeNode Html.defaultWriteConfig (Html.Comment s) = ("<!--" ^ s ^ "-->")
          andalso Html.toString doc = ("<!--" ^ s ^ "-->")
        end
      val () =
        List.app
          (fn s =>
            (check ("HtmlStream.WriteComment rejects unsafe payload: " ^ s, checkBadStream s);
             check ("Html.writeNode rejects unsafe Comment: " ^ s, checkBadNode s);
             check ("Html.toString rejects unsafe DocComment: " ^ s, checkBadDoc s)))
          badPayloads
      val () =
        List.app
          (fn s =>
            (check ("HtmlStream.WriteComment allows safe payload: " ^ s, checkSafeStream s);
             check ("HtmlPrint allows safe Comment/DocComment: " ^ s, checkSafeDoc s)))
          safePayloads
    in
      ()
    end

  fun testSerializerAndXmlAuditFixes () =
    let
      val baseCfg = Html.defaultWriteConfig
      val cfgAscii : Html.write_config = {
        escapeNbsp = #escapeNbsp baseCfg,
        escapeNonAscii = true,
        minimizeBooleanAttrs = #minimizeBooleanAttrs baseCfg,
        preservePreNewline = #preservePreNewline baseCfg,
        scripting = #scripting baseCfg
      }
      val () = check ("escapeNonAscii escapes non-ASCII text as hex char ref",
                      Html.writeNode cfgAscii (Html.Text "caf\195\169") = "caf&#xE9;")

      val cfgScript : Html.write_config = {
        escapeNbsp = false,
        escapeNonAscii = false,
        minimizeBooleanAttrs = true,
        preservePreNewline = false,
        scripting = true
      }
      val noscriptNode = Html.Element {
        ns = Html.HtmlNs, tag = "noscript", attributes = [],
        children = [Html.Text "<p>fallback</p>"], templateContent = NONE
      }
      val () = check ("scripting=true serializes <noscript> text raw",
                      Html.writeNode cfgScript noscriptNode = "<noscript><p>fallback</p></noscript>")
      val () = check ("scripting=false escapes <noscript> text",
                      Html.writeNode baseCfg noscriptNode = "<noscript>&lt;p&gt;fallback&lt;/p&gt;</noscript>")

      val cfgPre : Html.write_config = {
        escapeNbsp = false,
        escapeNonAscii = false,
        minimizeBooleanAttrs = true,
        preservePreNewline = true,
        scripting = false
      }
      val preNode = Html.Element {
        ns = Html.HtmlNs, tag = "pre", attributes = [],
        children = [Html.Text "\nline1"], templateContent = NONE
      }
      val () = check ("preservePreNewline prepends leading newline inside <pre>",
                      Html.writeNode cfgPre preNode = "<pre>\n\nline1</pre>")

      val frameNode = Html.Element {
        ns = Html.HtmlNs, tag = "frame",
        attributes = [{ns = Html.NoNs, prefix = NONE, localName = "src", value = "a.html"}],
        children = [], templateContent = NONE
      }
      val () = check ("legacy serial void <frame> has no closing tag",
                      Html.writeNode baseCfg frameNode = "<frame src=\"a.html\">")

      val svgDoc = Html.parse "<!DOCTYPE html><html><body><svg><a xlink:href=\"#x\">go</a></svg></body></html>"
      val xmlStr = Xml.toString (Html.toXmlCoerce svgDoc)
      val reparsed = Xml.parse xmlStr
      val () = check ("toXmlCoerce binds xlink namespace so Xml.parse succeeds",
                      #localName (#name (#root reparsed)) = "html")

      val badDtDoc : Html.document = {
        quirks = Html.NoQuirks,
        encoding = Encoding.Utf8,
        baseUri = NONE,
        nodes = [
          Html.DocDoctype {name = SOME "html", publicId = SOME "bad\"pub<>", systemId = SOME "a\"b'c"},
          Html.DocElement {ns = Html.HtmlNs, tag = "html", attributes = [], children = [], templateContent = NONE}
        ]
      }
      val strictRejected =
        (ignore (Html.toXml badDtDoc); false)
        handle HtmlPos.HtmlError e => #code e = "invalid-xml-doctype"
      val () = check ("toXml strictly rejects invalid XML DOCTYPE identifiers", strictRejected)
      val coercedDtXml = Xml.toString (Html.toXmlCoerce badDtDoc)
      val () = check ("toXmlCoerce produces Xml.parse-valid DOCTYPE",
                      #localName (#name (#root (Xml.parse coercedDtXml))) = "html")

      val tplDoc = Html.parse "<!DOCTYPE html><html><body><template><p>inside</p></template></body></html>"
      val roundTpl = Html.fromXml (Html.toXmlCoerce tplDoc)
      val tplOk =
        case Html.bodyElement roundTpl of
            SOME b =>
              (case #children b of
                   [Html.Element t] =>
                     #tag t = "template" andalso List.null (#children t) andalso
                     (case #templateContent t of SOME [Html.Element p] => #tag p = "p" | _ => false)
                 | _ => false)
          | NONE => false
      val () = check ("fromXml restores <template> children into templateContent", tplOk)
    in
      ()
    end

  val tests =
    Test.describe "html/print"
      [Test.it "serialization-basic" testSerializationBasic,
       Test.it "serialization-roundtrip" testSerializationRoundtrip,
       Test.it "write-fragment-and-element" testWriteFragmentAndElement,
       Test.it "pretty-printing" testPrettyPrinting,
       Test.it "html5lib-tree-format" testHtml5libTreeFormat,
       Test.it "xml-interop" testXmlInterop,
       Test.it "whitespace-sensitive-elements" testWhitespaceSensitiveElements,
       Test.it "inline-phrasing-whitespace" testInlinePhrasingWhitespace,
       Test.it "xml-comment-and-attr-sanitization" testXmlCommentAndAttrSanitization,
       Test.it "processing-instructions" testProcessingInstructions,
       Test.it "comment-breakout-rejection" testCommentBreakoutRejection,
       Test.it "serializer-and-xml-audit-fixes" testSerializerAndXmlAuditFixes]
end

structure HtmlPrintTestsMain = Main (struct val name = "html/print" val tests = HtmlPrintTests.tests end)
val () = HtmlPrintTestsMain.main ()
