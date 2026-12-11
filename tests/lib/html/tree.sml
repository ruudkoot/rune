(* libraries: test/unit html encoding *)
(* Unit tests for Html tree builder, DOM ADT, and inspection helpers. *)

structure HtmlTreeTests =
struct
  val check = Expect.that

  fun testSimpleDocument () =
    let
      val src = "<!DOCTYPE html><html><head><title>My Title</title></head><body><h1 id=\"heading\" class=\"header bold\">Hello</h1><p>Paragraph text</p></body></html>"
      val doc = Html.parse src
      val dtOpt = Html.doctypeOf doc
      val () = check ("doctype present", Option.isSome dtOpt)
      val () = check ("doctype name", case dtOpt of SOME dt => #name dt = SOME "html" | NONE => false)

      val rootOpt = Html.rootElement doc
      val () = check ("root element", case rootOpt of SOME el => #tag el = "html" andalso #ns el = Html.HtmlNs | NONE => false)

      val headOpt = Html.headElement doc
      val () = check ("head element", case headOpt of SOME el => #tag el = "head" | NONE => false)

      val bodyOpt = Html.bodyElement doc
      val () = check ("body element", case bodyOpt of SOME el => #tag el = "body" | NONE => false)

      val title = Html.titleText doc
      val () = check ("title text", title = SOME "My Title")

      val bodyEl = Option.valOf bodyOpt
      val textAll = Html.elementText bodyEl
      val () = check ("element text includes heading and paragraph",
                      String.isSubstring "Hello" textAll andalso String.isSubstring "Paragraph text" textAll)
    in
      ()
    end

  fun testInspectionHelpers () =
    let
      val src = "<div id=\"box\" class=\"card shadow active\" data-kind=\"widget\">Content</div>"
      val doc = Html.parse src
      val bodyEl = Option.valOf (Html.bodyElement doc)
      val divNode = List.find (fn Html.Element el => #tag el = "div" | _ => false) (#children bodyEl)
      val () = check ("div found", Option.isSome divNode)
      val divEl = case divNode of SOME (Html.Element el) => el | _ => raise Fail "impossible"

      val () = check ("hasAttr id", Html.hasAttr (divEl, "id"))
      val () = check ("hasAttr missing", not (Html.hasAttr (divEl, "href")))
      val () = check ("getAttr id", Html.getAttr (divEl, "id") = SOME "box")
      val () = check ("getAttr case-insensitive", Html.getAttr (divEl, "ID") = SOME "box")
      val () = check ("getAttr data-kind", Html.getAttr (divEl, "data-kind") = SOME "widget")

      val clsList = Html.classes divEl
      val () = check ("classes count", List.length clsList = 3)
      val () = check ("hasClass card", Html.hasClass (divEl, "card"))
      val () = check ("hasClass shadow", Html.hasClass (divEl, "shadow"))
      val () = check ("hasClass active", Html.hasClass (divEl, "active"))
      val () = check ("hasClass missing", not (Html.hasClass (divEl, "inactive")))

      val txt = Html.elementText divEl
      val () = check ("elementText", txt = "Content")
    in
      ()
    end

  fun testTableStructure () =
    let
      val src = "<table><thead><tr><th>Header 1</th><th>Header 2</th></tr></thead><tbody><tr><td>Cell 1</td><td>Cell 2</td></tr></tbody></table>"
      val doc = Html.parse src
      val bodyEl = Option.valOf (Html.bodyElement doc)
      val tblNode = List.find (fn Html.Element el => #tag el = "table" | _ => false) (#children bodyEl)
      val () = check ("table element", Option.isSome tblNode)
      val tblEl = case tblNode of SOME (Html.Element el) => el | _ => raise Fail "no table"
      val text = Html.elementText tblEl
      val () = check ("table content text",
                      String.isSubstring "Header 1" text andalso
                      String.isSubstring "Cell 2" text)

      (* Test formatted content inside table cells *)
      val formattedSrc = "<table><tr><td><b>bold</b> and <i>italic</i></td></tr></table>"
      val doc2 = Html.parse formattedSrc
      val bodyEl2 = Option.valOf (Html.bodyElement doc2)
      val tblNode2 = List.find (fn Html.Element el => #tag el = "table" | _ => false) (#children bodyEl2)
      val tblEl2 = case tblNode2 of SOME (Html.Element el) => el | _ => raise Fail "no table2"
      val text2 = Html.elementText tblEl2
      val () = check ("cell formatted text", String.isSubstring "bold and italic" text2)

      (* Test cell closed implicitly by tr *)
      val unclosedSrc = "<table><tr><td>first<td>second</tr></table>"
      val doc3 = Html.parse unclosedSrc
      val bodyEl3 = Option.valOf (Html.bodyElement doc3)
      val tblNode3 = List.find (fn Html.Element el => #tag el = "table" | _ => false) (#children bodyEl3)
      val tblEl3 = case tblNode3 of SOME (Html.Element el) => el | _ => raise Fail "no table3"
      val text3 = Html.elementText tblEl3
      val () = check ("unclosed cell text", String.isSubstring "first" text3 andalso String.isSubstring "second" text3)
    in
      ()
    end

  fun testTemplateContent () =
    let
      val src = "<template id=\"tpl\"><span class=\"item\">Template Item</span></template>"
      val doc = Html.parse src
      val headEl = Option.valOf (Html.headElement doc)
      val tplNode = List.find (fn Html.Element el => #tag el = "template" | _ => false) (#children headEl)
      val () = check ("template element found in head", Option.isSome tplNode)
      val tplEl = case tplNode of SOME (Html.Element el) => el | _ => raise Fail "no template"
      val () = check ("template has templateContent", Option.isSome (#templateContent tplEl))
      val tcontent = Option.valOf (#templateContent tplEl)
      val () = check ("template content has child span",
                      case tcontent of
                          [Html.Element el] => #tag el = "span"
                        | _ => false)
    in
      ()
    end

  fun testForeignContent () =
    let
      val src = "<div><svg width=\"100\" height=\"100\"><circle cx=\"50\" cy=\"50\" r=\"40\"/></svg></div>"
      val doc = Html.parse src
      val bodyEl = Option.valOf (Html.bodyElement doc)
      val divNode = List.find (fn Html.Element el => #tag el = "div" | _ => false) (#children bodyEl)
      val divEl = case divNode of SOME (Html.Element el) => el | _ => raise Fail "no div"
      val svgNode = List.find (fn Html.Element el => #tag el = "svg" | _ => false) (#children divEl)
      val () = check ("svg found", Option.isSome svgNode)
      val svgEl = case svgNode of SOME (Html.Element el) => el | _ => raise Fail "no svg"
      val () = check ("svg namespace is SvgNs", #ns svgEl = Html.SvgNs)
    in
      ()
    end

  fun testFragmentParsing () =
    let
      val ctx = {contextNs = Html.HtmlNs, contextTag = "div"}
      val nodes = Html.parseFragment HtmlConfig.default ctx "<p>Hello <b>world</b></p><span>more</span>"
      val () = check ("fragment node count", List.length nodes = 2)
      val pEl = case List.hd nodes of Html.Element el => el | _ => raise Fail "expected p"
      val () = check ("fragment first element is p", #tag pEl = "p")
      val () = check ("fragment p text", Html.elementText pEl = "Hello world")
    in
      ()
    end

  fun testQuirksMode () =
    let
      val stdDoc = Html.parse "<!DOCTYPE html><html><body></body></html>"
      val () = check ("standards mode is NoQuirks", #quirks stdDoc = Html.NoQuirks)

      val quirksDoc = Html.parse "<html><body>No doctype</body></html>"
      val () = check ("missing doctype is Quirks", #quirks quirksDoc = Html.Quirks)
    in
      ()
    end

  (* Regressions found by the html5lib differential oracle
     (tests/runner/html5libconf.sml --oracle-check); expected trees follow
     WHATWG §13.2.6 and agree with Python html5lib 1.1. *)
  fun dumpDoc (scripting, s) =
    Html.html5libTreeFormat (Html.parseWith (HtmlConfig.withScripting scripting HtmlConfig.default) s)

  fun dumpFrag (ctx, s) =
    Html.html5libFragmentFormat
      (Html.parseFragment (HtmlConfig.withScripting false HtmlConfig.default) {contextNs = Html.HtmlNs, contextTag = ctx} s)

  fun lines ls = String.concat (List.map (fn l => l ^ "\n") ls)

  fun testInBodyRegressions () =
    (check ("noscript in head is raw text when scripting is enabled",
            dumpDoc (true, "<noscript><p>x</p></noscript>") =
              lines ["| <html>", "|   <head>", "|     <noscript>", "|       \"<p>x</p>\"", "|   <body>"]);
     check ("end tag stops at a special element (any other end tag)",
            dumpDoc (false, "<div><span>a<div>b</span>c</div>") =
              lines ["| <html>", "|   <head>", "|   <body>", "|     <div>", "|       <span>",
                     "|         \"a\"", "|         <div>", "|           \"bc\""]);
     check ("table does not close p in quirks mode",
            dumpDoc (false, "<p><table><tr><td>foo</table>bar") =
              lines ["| <html>", "|   <head>", "|   <body>", "|     <p>", "|       <table>", "|         <tbody>",
                     "|           <tr>", "|             <td>", "|               \"foo\"", "|       \"bar\""]);
     check ("table closes p in no-quirks mode",
            dumpDoc (false, "<!DOCTYPE html><p><table></table>") =
              lines ["| <!DOCTYPE html>", "| <html>", "|   <head>", "|   <body>", "|     <p>", "|     <table>"]);
     check ("ul closes an open p",
            dumpDoc (false, "<p><ul><li>one<li>two</ul>three") =
              lines ["| <html>", "|   <head>", "|   <body>", "|     <p>", "|     <ul>", "|       <li>",
                     "|         \"one\"", "|       <li>", "|         \"two\"", "|     \"three\""]);
     check ("nested form is ignored and </form> uses the form pointer",
            dumpDoc (false, "<form><p><input><form><input></form></p></form>") =
              lines ["| <html>", "|   <head>", "|   <body>", "|     <form>", "|       <p>", "|         <input>",
                     "|         <input>", "|     <p>"]))

  fun testFragmentRegressions () =
    (check ("td context: <tr>, <td> and </td> are ignored",
            dumpFrag ("td", "<tr><td>cell 1</td><td>cell 2</td></tr>") = lines ["| \"cell 1cell 2\""]);
     check ("select context: <script> is inserted",
            dumpFrag ("select", "<script>var x = 1;</script>") = lines ["| <script>", "|   \"var x = 1;\""]);
     check ("textarea context: no end tag is appropriate",
            dumpFrag ("textarea", "a</textarea>b") = lines ["| \"a</textarea>b\""]);
     check ("p context: </table> resets to in body, not before head",
            dumpFrag ("p", "<table></table>x") = lines ["| <table>", "| \"x\""]);
     check ("table context: foster parenting goes to the root and text runs merge",
            dumpFrag ("table", "<dl><tr>a<tr>b</dl>") =
              lines ["| <dl>", "| <tbody>", "|   <tr>", "|   <tr>", "| \"ab\""]);
     check ("table context: <caption> clears the stack back to the table",
            dumpFrag ("table", "<em><ol>x<caption>y</caption>") =
              lines ["| <em>", "|   <ol>", "|     \"x\"", "| <caption>", "|   \"y\""]);
     check ("table context: comments stay inside <colgroup>",
            dumpFrag ("table", "<colgroup><!--c-->x</colgroup>") =
              lines ["| <colgroup>", "|   <!-- c -->", "| \"x\""]);
     check ("tr context: <th> closes the open cell without a table on the stack",
            dumpFrag ("tr", "<td><select>a</select><th>b") =
              lines ["| <td>", "|   <select>", "|     \"a\"", "| <th>", "|   \"b\""]);
     check ("td context: adoption agency keeps content under the context",
            dumpFrag ("td", "<u id=\"x\"><h1>1<dt>w</dt></u>") =
              lines ["| <u>", "|   id=\"x\"", "| <h1>", "|   <u>", "|     id=\"x\"", "|     \"1\"",
                     "|     <dt>", "|       \"w\""]))

  val tests =
    Test.describe "html/tree"
      [Test.it "simple-document" testSimpleDocument,
       Test.it "inspection-helpers" testInspectionHelpers,
       Test.it "table-structure" testTableStructure,
       Test.it "template-content" testTemplateContent,
       Test.it "foreign-content" testForeignContent,
       Test.it "fragment-parsing" testFragmentParsing,
       Test.it "quirks-mode" testQuirksMode,
       Test.it "in-body-regressions" testInBodyRegressions,
       Test.it "fragment-regressions" testFragmentRegressions]
end

structure HtmlTreeTestsMain = Main (struct val name = "html/tree" val tests = HtmlTreeTests.tests end)
val () = HtmlTreeTestsMain.main ()
