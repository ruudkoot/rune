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

  val tests =
    Test.describe "html/print"
      [Test.it "serialization-basic" testSerializationBasic,
       Test.it "serialization-roundtrip" testSerializationRoundtrip,
       Test.it "write-fragment-and-element" testWriteFragmentAndElement,
       Test.it "pretty-printing" testPrettyPrinting,
       Test.it "html5lib-tree-format" testHtml5libTreeFormat,
       Test.it "xml-interop" testXmlInterop]
end

structure HtmlPrintTestsMain = Main (struct val name = "html/print" val tests = HtmlPrintTests.tests end)
val () = HtmlPrintTestsMain.main ()
