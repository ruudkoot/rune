(* libraries: test/unit html encoding uri *)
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

  (* Foreign content (WHATWG 13.2.6.5) with the tokenizer driven by the tree
     builder: integration points, CDATA, breakout tags and case adjustment. *)
  fun testForeignContentRules () =
    let
      fun doc tree = lines (["| <html>", "|   <head>", "|   <body>"] @ tree)
      fun t (name, src, tree) = check (name, dumpDoc (false, src) = doc tree)
    in
      t ("svg title is an HTML integration point", "<svg><title><b>x</b></title></svg>",
         ["|     <svg svg>", "|       <svg title>", "|         <b>", "|           \"x\""]);
      t ("svg style is parsed as markup", "<svg><style>a &amp; <rect/></style></svg>",
         ["|     <svg svg>", "|       <svg style>", "|         \"a & \"", "|         <svg rect>"]);
      t ("CDATA section in MathML is text", "<math><mi><![CDATA[x<y]]></mi></math>",
         ["|     <math math>", "|       <math mi>", "|         \"x<y\""]);
      t ("CDATA section in HTML is a bogus comment", "<div><![CDATA[x]]></div>",
         ["|     <div>", "|       <!-- [CDATA[x]] -->"]);
      t ("style in foreignObject is raw text", "<svg><foreignObject><style>a<b</style></foreignObject></svg>",
         ["|     <svg svg>", "|       <svg foreignObject>", "|         <style>", "|           \"a<b\""]);
      t ("SVG and MathML names are case-adjusted",
         "<svg><clippath viewbox=\"0 0 1 1\"/></svg><math definitionurl=\"u\"></math>",
         ["|     <svg svg>", "|       <svg clipPath>", "|         viewBox=\"0 0 1 1\"",
          "|     <math math>", "|       definitionURL=\"u\""]);
      t ("foreign attributes get namespaces on foreign elements only",
         "<a xlink:href=\"x\"></a><svg xlink:href=\"y\" xml:lang=\"en\"></svg>",
         ["|     <a>", "|       xlink:href=\"x\"", "|     <svg svg>", "|       xlink href=\"y\"",
          "|       xml lang=\"en\""]);
      t ("</script> closes an svg script", "<svg><script>a</script>b</svg>",
         ["|     <svg svg>", "|       <svg script>", "|         \"a\"", "|       \"b\""]);
      t ("font with color breaks out of svg", "<svg><font color=\"red\">x</font></svg>",
         ["|     <svg svg>", "|     <font>", "|       color=\"red\"", "|       \"x\""]);
      t ("font without attributes stays in svg", "<svg><font>x</font></svg>",
         ["|     <svg svg>", "|       <svg font>", "|         \"x\""]);
      t ("annotation-xml with encoding=text/html holds HTML",
         "<math><annotation-xml encoding=\"text/html\"><div>x</div></annotation-xml></math>",
         ["|     <math math>", "|       <math annotation-xml>", "|         encoding=\"text/html\"",
          "|         <div>", "|           \"x\""]);
      t ("div breaks out of plain annotation-xml", "<math><annotation-xml><div>x</div></annotation-xml></math>",
         ["|     <math math>", "|       <math annotation-xml>", "|     <div>", "|       \"x\""]);
      t ("svg inside annotation-xml", "<math><annotation-xml><svg><rect/></svg></annotation-xml></math>",
         ["|     <math math>", "|       <math annotation-xml>", "|         <svg svg>", "|           <svg rect>"]);
      t ("</p> in svg is reprocessed in HTML", "<svg></p><p>x</svg>",
         ["|     <svg svg>", "|     <p>", "|     <p>", "|       \"x\""]);
      check ("svg fragment context: title holds HTML",
             Html.html5libFragmentFormat
               (Html.parseFragment HtmlConfig.default {contextNs = Html.SvgNs, contextTag = "svg"}
                  "<path/><title><b>t</b></title>")
             = lines ["| <svg path>", "| <svg title>", "|   <b>", "|     \"t\""])
    end

  (* Customizable select (WHATWG 13.2.6.4.7 as of December 2026): select
     content is parsed with the "in body" rules. *)
  fun testCustomizableSelect () =
    let
      fun doc tree = lines (["| <html>", "|   <head>", "|   <body>"] @ tree)
      fun t (name, src, tree) = check (name, dumpDoc (false, src) = doc tree)
    in
      t ("selectedcontent clones the selected option",
         "<select><button><selectedcontent></selectedcontent></button><option>A</option>\
         \<option selected><b>B</b></option></select>",
         ["|     <select>", "|       <button>", "|         <selectedcontent>", "|           <b>",
          "|             \"B\"", "|       <option>", "|         \"A\"", "|       <option>",
          "|         selected=\"\"", "|         <b>", "|           \"B\""]);
      t ("selectedcontent clones the first option without selected",
         "<select><button><selectedcontent></selectedcontent></button><option>A<option>B</select>",
         ["|     <select>", "|       <button>", "|         <selectedcontent>", "|           \"A\"",
          "|       <option>", "|         \"A\"", "|       <option>", "|         \"B\""]);
      t ("nested select start tag closes the select", "<select><option>A<select><option>B</select>",
         ["|     <select>", "|       <option>", "|         \"A\"", "|     <option>", "|       \"B\""]);
      t ("multiple: selectedcontent clones every option",
         "<select multiple><button><selectedcontent></selectedcontent></button><option>A\
         \<option selected id=b>B<script>x</script></select>",
         ["|     <select>", "|       multiple=\"\"", "|       <button>", "|         <selectedcontent>",
          "|           <option>", "|             \"A\"", "|           <option>", "|             id=\"b\"",
          "|             selected=\"\"", "|             \"B\"", "|       <option>", "|         \"A\"",
          "|       <option>", "|         id=\"b\"", "|         selected=\"\"", "|         \"B\"",
          "|         <script>", "|           \"x\""]);
      t ("an option ancestor disables selectedcontent",
         "<option><select><button><selectedcontent></selectedcontent></button><option>X</select>",
         ["|     <option>", "|       <select>", "|         <button>", "|           <selectedcontent>",
          "|         <option>", "|           \"X\""]);
      t ("a disabled optgroup's option is not chosen by default",
         "<select><button><selectedcontent></selectedcontent></button><optgroup disabled><option>A</optgroup>\
         \<option>B</select>",
         ["|     <select>", "|       <button>", "|         <selectedcontent>", "|           \"B\"",
          "|       <optgroup>", "|         disabled=\"\"", "|         <option>", "|           \"A\"",
          "|       <option>", "|         \"B\""]);
      t ("display size above 1 chooses no option", "<select size=3><button><selectedcontent></selectedcontent></button><option>A</select>",
         ["|     <select>", "|       size=\"3\"", "|       <button>", "|         <selectedcontent>",
          "|       <option>", "|         \"A\""]);
      t ("iframe and object are left out of the clone",
         "<select><button><selectedcontent></selectedcontent></button><option>A<iframe></iframe><object></object>B</select>",
         ["|     <select>", "|       <button>", "|         <selectedcontent>", "|           \"AB\"",
          "|       <option>", "|         \"A\"", "|         <iframe>", "|         <object>", "|         \"B\""]);
      check ("selectedcontent in template contents is left alone",
             dumpDoc (false, "<template><select><button><selectedcontent></selectedcontent></button><option>A</select></template>")
             = lines ["| <html>", "|   <head>", "|     <template>", "|       content", "|         <select>",
                      "|           <button>", "|             <selectedcontent>", "|           <option>",
                      "|             \"A\"", "|   <body>"]);
      t ("input closes the select", "<select><option>A<input>",
         ["|     <select>", "|       <option>", "|         \"A\"", "|     <input>"]);
      t ("hr closes the option and stays in the select", "<select><option>A<hr><option>B</select>",
         ["|     <select>", "|       <option>", "|         \"A\"", "|       <hr>", "|       <option>",
          "|         \"B\""]);
      t ("</table> closes a select in a cell", "<table><tr><td><select><option>A</table>x",
         ["|     <table>", "|       <tbody>", "|         <tr>", "|           <td>", "|             <select>",
          "|               <option>", "|                 \"A\"", "|     \"x\""]);
      t ("div and legend are kept",
         "<select><div><option>A</option></div><optgroup><legend>L</legend><option>B</optgroup></select>",
         ["|     <select>", "|       <div>", "|         <option>", "|           \"A\"", "|       <optgroup>",
          "|         <legend>", "|           \"L\"", "|         <option>", "|           \"B\""]);
      check ("select context: select and input are ignored",
             dumpFrag ("select", "<option>a<select>b<input><option>c")
             = lines ["| <option>", "|   \"ab\"", "| <option>", "|   \"c\""])
    end

  (* Markup declarations and the DOCTYPE quirks lists (13.2.5.42, 13.2.6.4.1). *)
  fun testDoctypesAndDeclarations () =
    let
      fun quirksOf s = #quirks (Html.parse s)
    in
      check ("a misspelt DOCTYPE is a bogus comment with its name",
             dumpDoc (false, "<!docx><p>")
             = lines ["| <!-- docx -->", "| <html>", "|   <head>", "|   <body>", "|     <p>"]);
      check ("XHTML 1.0 Strict is no-quirks",
             quirksOf "<!DOCTYPE html PUBLIC \"-//W3C//DTD XHTML 1.0 Strict//EN\" \
                      \\"http://www.w3.org/TR/xhtml1/DTD/xhtml1-strict.dtd\">" = Html.NoQuirks);
      check ("XHTML 1.0 Transitional is limited-quirks",
             quirksOf "<!DOCTYPE html PUBLIC \"-//W3C//DTD XHTML 1.0 Transitional//EN\" \
                      \\"http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd\">" = Html.LimitedQuirks);
      check ("HTML 4.01 Transitional without a system id is quirks",
             quirksOf "<!DOCTYPE html PUBLIC \"-//W3C//DTD HTML 4.01 Transitional//EN\">" = Html.Quirks);
      check ("HTML 4.01 Transitional with a system id is limited-quirks",
             quirksOf "<!DOCTYPE html PUBLIC \"-//W3C//DTD HTML 4.01 Transitional//EN\" \
                      \\"http://www.w3.org/TR/html4/loose.dtd\">" = Html.LimitedQuirks);
      check ("a public id prefix of the list is quirks",
             quirksOf "<!DOCTYPE html PUBLIC \"-//W3O//DTD W3 HTML 3.0//EN//\">" = Html.Quirks);
      check ("the IBM system id is quirks",
             quirksOf "<!DOCTYPE html SYSTEM \"http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd\">"
             = Html.Quirks)
    end

  (* Processing instructions (WHATWG 13.2.6, "insert a processing
     instruction"): inserted wherever a comment is. *)
  fun testProcessingInstructions () =
    let
      fun t (name, src, tree) = check (name, dumpDoc (false, src) = lines tree)
      val body = ["| <html>", "|   <head>", "|   <body>"]
    in
      t ("before the root element", "<?php echo 1;?><p>x",
         ["| <?php echo 1;>"] @ body @ ["|     <p>", "|       \"x\""]);
      t ("in every part of a document",
         "<!DOCTYPE html><?a b?><html><?c d?><head><?e f?></head><body><?g h?>x<?i j?></body><?k l?></html><?m n?>",
         ["| <!DOCTYPE html>", "| <?a b>", "| <html>", "|   <?c d>", "|   <head>", "|     <?e f>", "|   <body>",
          "|     <?g h>", "|     \"x\"", "|     <?i j>", "|   <?k l>", "| <?m n>"]);
      t ("data keeps a ? before the end", "<p><?foo bar??>x",
         body @ ["|     <p>", "|       <?foo bar?>", "|       \"x\""]);
      t ("a target with no data", "<p><?foo?>x", body @ ["|     <p>", "|       <?foo >", "|       \"x\""]);
      t ("xml makes a comment", "<?xml version=\"1.0\"?><p>",
         ["| <!-- ?xml version=\"1.0\"? -->"] @ body @ ["|     <p>"]);
      t ("an invalid target makes a comment", "<?1a b?>", ["| <!-- ?1a b? -->"] @ body);
      t ("a cut-off instruction is dropped", "<p><?a b", body @ ["|     <p>"]);
      t ("in a table it stays in the table", "<table><?t d?><tr><td>x</table>",
         body @ ["|     <table>", "|       <?t d>", "|       <tbody>", "|         <tr>", "|           <td>", "|             \"x\""]);
      t ("in foreign content", "<svg><?s d?></svg>", body @ ["|     <svg svg>", "|       <?s d>"]);
      t ("in a select", "<select><?s d?><option>a</select>",
         body @ ["|     <select>", "|       <?s d>", "|       <option>", "|         \"a\""]);
      t ("after the body it goes in the html element", "<body></body><?a b?>",
         ["| <html>", "|   <head>", "|   <body>", "|   <?a b>"]);
      t ("in a frameset", "<frameset><?a b?></frameset><?c d?>",
         ["| <html>", "|   <head>", "|   <frameset>", "|     <?a b>", "|   <?c d>"]);
      t ("in template contents", "<template><?a b?></template>",
         ["| <html>", "|   <head>", "|     <template>", "|       content", "|         <?a b>", "|   <body>"]);
      check ("fragments keep them",
             dumpFrag ("div", "<?a b?>x<?c ?>") = lines ["| <?a b>", "| \"x\"", "| <?c >"]);
      check ("a processing instruction serializes as <?target data?>",
             Html.toString (Html.parse "<p><?foo bar?>x") = "<html><head></head><body><p><?foo bar?>x</p></body></html>");
      check ("what is serialized parses to the same nodes",
             let val d = Html.parse "<?a b??><p><?c ?>x<?d e?></p>"
             in Html.parse (Html.toString d) = d end);
      let
        fun first src =
          case Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "div"} src of
              Html.ProcessingInstruction {target, data} :: _ => "pi:" ^ target ^ ":" ^ data
            | Html.Comment c :: _ => "comment:" ^ c
            | Html.Text t :: _ => "text:" ^ t
            | _ => "none"
        (* web-platform-tests html/syntax/parsing/processing-instruction-parsing.html *)
        val cases = [
          ("<?foo bar?>", "pi:foo:bar"), ("<?foo  bar ?>", "pi:foo:bar "), ("<?foo?>", "pi:foo:"),
          ("<?foo bar>", "pi:foo:bar"), ("<?foo>", "pi:foo:"), ("<?foo??>", "pi:foo:?"),
          ("<?foo a??>", "pi:foo:a?"), ("<?FOO?>", "pi:FOO:"), ("<?_foo?>", "pi:_foo:"),
          ("<?foo-2_x y?>", "pi:foo-2_x:y"), ("<?foo\nbar?>", "pi:foo:bar"),
          ("<?foo bar\nbaz?>", "pi:foo:bar\nbaz"), ("<?foo a\000b?>", "pi:foo:a\239\191\189b"),
          ("<?xmlfoo?>", "pi:xmlfoo:"),
          ("<?xml version=\"1.0\"?>", "comment:?xml version=\"1.0\"?"), ("<?XML?>", "comment:?XML?"),
          ("<?xml-stylesheet x?>", "comment:?xml-stylesheet x?"), ("<?Xml-StyleSheet?>", "comment:?Xml-StyleSheet?"),
          ("<? foo?>", "comment:? foo?"), ("<?-foo?>", "comment:?-foo?"), ("<?f=oo?>", "comment:?f=oo?"),
          ("<??>", "comment:??"),
          ("<?foo\rbar?>", "pi:foo:bar"), ("<?foo\r\nbar?>", "pi:foo:bar"),
          ("<?foo bar\rbaz?>", "pi:foo:bar\nbaz"), ("<?foo bar\r\nbaz?>", "pi:foo:bar\nbaz"),
          ("<?foo ?\rbar?>", "pi:foo:?\nbar")
        ]
        fun body src = Html.elementText (Option.valOf (Html.bodyElement (Html.parse src)))
      in
        List.app (fn (src, expected) => check ("upstream case " ^ String.toString src, first src = expected)) cases;
        List.app (fn src =>
                    check ("truncated at the end of input: " ^ String.toString src,
                           Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "div"} src = [Html.Text "x"]))
                 ["x<?", "x<?f", "x<?foo", "x<?foo ", "x<?foo bar", "x<?foo bar?"];
        check ("a bare > terminator serializes as ?>",
               Html.writeFragment Html.defaultWriteConfig
                 (Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "div"} "<?foo bar>") = "<?foo bar?>");
        check ("a document that is only a processing instruction",
               #nodes (Html.parse "<?start name=\"p\"?>") =
                 [Html.DocProcessingInstruction {target = "start", data = "name=\"p\""}]
                 orelse (case #nodes (Html.parse "<?start name=\"p\"?>") of
                             Html.DocProcessingInstruction {target = "start", data = "name=\"p\""} :: _ => true
                           | _ => false))
      end;
      check ("a processing instruction adds no text",
             Html.elementText (Option.valOf (Html.bodyElement (Html.parse "<p>a<?x y?>b"))) = "ab")
    end

  fun testAuditRegressions () =
    let
      fun t (name, src, tree) = check (name, dumpDoc (false, src) = lines tree)
      val hdr = ["| <html>", "|   <head>", "|   <body>"]
    in
      t ("AAA bookmark order on <b><i><div></b></i>",
         "<b><i><div></b></i>",
         hdr @ ["|     <b>", "|       <i>", "|     <i>", "|     <div>", "|       <i>", "|         <b>"]);
      t ("AAA bookmark order with text <b><i><div>x</b>y</i>z",
         "<b><i><div>x</b>y</i>z",
         hdr @ ["|     <b>", "|       <i>", "|     <i>", "|     <div>", "|       <i>", "|         <b>",
                "|           \"x\"", "|         \"y\"", "|       \"z\""]);
      t ("AAA bookmark order on <a><b><i><div></a></b></i>",
         "<a><b><i><div></a></b></i>",
         hdr @ ["|     <a>", "|       <b>", "|         <i>", "|     <b>", "|       <i>", "|     <i>",
                "|     <div>", "|       <i>", "|         <b>", "|           <a>"]);
      t ("AAA inner loop > 3 evicts formatting element without cloning",
         "<a><b><i><u><s><div></a>",
         hdr @ ["|     <a>", "|       <b>", "|         <i>", "|           <u>", "|             <s>",
                "|     <i>", "|       <u>", "|         <s>", "|           <div>", "|             <a>"]);
      t ("resetInsertionMode skips foreign <svg tr> after </template>",
         "<svg><tr><title><template></template><p>x</p></title></tr></svg>",
         hdr @ ["|     <svg svg>", "|       <svg tr>", "|         <svg title>", "|           <template>",
                "|             content", "|           <p>", "|             \"x\""]);
      t ("select huge size attribute does not raise Overflow",
         "<select size=\"999999999999999999999999999\"><button><selectedcontent></selectedcontent></button><option>A</select>",
         hdr @ ["|     <select>", "|       size=\"999999999999999999999999999\"", "|       <button>",
                "|         <selectedcontent>", "|       <option>", "|         \"A\""]);
      t ("select size=+2 parses leading plus as > 1",
         "<select size=\"+2\"><button><selectedcontent></selectedcontent></button><option>A</select>",
         hdr @ ["|     <select>", "|       size=\"+2\"", "|       <button>",
                "|         <selectedcontent>", "|       <option>", "|         \"A\""]);
      let
        val u = "https://example.org/app/"
        val cfgBase = HtmlConfig.withBaseUri (SOME u) HtmlConfig.default
        val docBase = Html.parseWith cfgBase "<!DOCTYPE html><p>hi</p>"
      in
        check ("HtmlConfig.withBaseUri sets document baseUri", #baseUri docBase = SOME u)
      end;
      let
        val cfgNoComments = HtmlConfig.withPreserveComments false HtmlConfig.default
        val docNoComments = Html.parseWith cfgNoComments "<!--a--><html><body><!--b--><p>hi</p></body><!--c--></html><!--d-->"
      in
        check ("HtmlConfig.withPreserveComments false strips all comments",
               Html.html5libTreeFormat docNoComments
               = lines ["| <html>", "|   <head>", "|   <body>", "|     <p>", "|       \"hi\""])
      end
    end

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
       Test.it "fragment-regressions" testFragmentRegressions,
       Test.it "foreign-content-rules" testForeignContentRules,
       Test.it "customizable-select" testCustomizableSelect,
       Test.it "doctypes-and-declarations" testDoctypesAndDeclarations,
       Test.it "processing-instructions" testProcessingInstructions,
       Test.it "audit-regressions" testAuditRegressions]
end

structure HtmlTreeTestsMain = Main (struct val name = "html/tree" val tests = HtmlTreeTests.tests end)
val () = HtmlTreeTestsMain.main ()
