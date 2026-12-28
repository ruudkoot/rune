(* libraries: test/unit html *)
(* Unit tests for HtmlBuild combinator DSL: generic and named constructors,
   void-element validation, breakout rejection, and structured page assembly. *)

structure HtmlCombinatorsTests =
struct
  val check = Expect.that

  fun expectValidation (codeExpected, label, f) =
    Expect.raises (label, fn HtmlPos.HtmlError e =>
      #category e = HtmlPos.Validation andalso #code e = codeExpected
    | _ => false, f)

  fun testAttributes () =
    let
      val a1 = HtmlBuild.attr ("lang", "en")
      val () = check ("attr localName", #localName a1 = "lang")
      val () = check ("attr value", #value a1 = "en")
      val () = check ("attr ns", #ns a1 = Html.NoNs)

      val a2 = HtmlBuild.attrNs (Html.XmlNs, SOME "xml", "lang", "fr")
      val () = check ("attrNs ns", #ns a2 = Html.XmlNs)
      val () = check ("attrNs prefix", #prefix a2 = SOME "xml")

      val b1 = HtmlBuild.boolAttr "disabled"
      val () = check ("boolAttr value is empty", #value b1 = "")

      val () = check ("attrOpt SOME", List.length (HtmlBuild.attrOpt ("k", SOME "v")) = 1)
      val () = check ("attrOpt NONE", List.length (HtmlBuild.attrOpt ("k", NONE)) = 0)

      val da = HtmlBuild.dataAttr ("item-id", "42")
      val () = check ("dataAttr", #localName da = "data-item-id" andalso #value da = "42")

      val aa = HtmlBuild.ariaAttr ("hidden", "true")
      val () = check ("ariaAttr", #localName aa = "aria-hidden" andalso #value aa = "true")

      val idA = HtmlBuild.id "hdr"
      val clsA = HtmlBuild.cls "btn"
      val classesA = HtmlBuild.classes ["btn", "btn-primary", "active"]
      val () = check ("classes", #value classesA = "btn btn-primary active")

      val tabA = HtmlBuild.tabindex 3
      val () = check ("tabindex", #value tabA = "3")

      val wA = HtmlBuild.width 800
      val hA = HtmlBuild.height 600
      val () = check ("width", #value wA = "800")
      val () = check ("height", #value hA = "600")

      val () = check ("disabled", #localName HtmlBuild.disabled = "disabled")
      val () = check ("checked", #localName HtmlBuild.checked = "checked")
      val () = check ("selected", #localName HtmlBuild.selected = "selected")
      val () = check ("selectedcontent is empty",
                      Html.writeNode Html.defaultWriteConfig (HtmlBuild.selectedcontent [])
                      = "<selectedcontent></selectedcontent>")
      val () = check ("required", #localName HtmlBuild.required = "required")
      val () = check ("readonly", #localName HtmlBuild.readonly = "readonly")
      val () = check ("hidden", #localName HtmlBuild.hidden = "hidden")
      val () = check ("defer", #localName HtmlBuild.defer = "defer")
      val () = check ("async", #localName HtmlBuild.async = "async")
      val () = check ("open_", #localName HtmlBuild.open_ = "open")
      val () = check ("multiple", #localName HtmlBuild.multiple = "multiple")
      val () = check ("novalidate", #localName HtmlBuild.novalidate = "novalidate")
    in
      ()
    end

  fun testGenericCombinators () =
    let
      val n1 = HtmlBuild.el "div" [HtmlBuild.cls "box"]
                 [HtmlBuild.txt "Hello", HtmlBuild.txt " ", HtmlBuild.txt "World"]
      val el1 = case n1 of Html.Element e => e | _ => raise Fail "expected element"
      val () = check ("div tag", #tag el1 = "div")
      val () = check ("text coalescing in frag",
                 case #children el1 of
                   [Html.Text s] => s = "Hello World"
                 | _ => false)

      val it1 = HtmlBuild.intText ~99
      val () = check ("intText negative", it1 = Html.Text "-99")
      val it2 = HtmlBuild.intText 123
      val () = check ("intText positive", it2 = Html.Text "123")

      val tmpl = HtmlBuild.template [HtmlBuild.id "t1"]
                   [HtmlBuild.p [] [HtmlBuild.txt "Tmpl Content"]]
      val tmplEl = case tmpl of Html.Element e => e | _ => raise Fail "expected template element"
      val () = check ("template children empty", #children tmplEl = [])
      val () = check ("template templateContent present",
                 case #templateContent tmplEl of
                   SOME [Html.Element pEl] => #tag pEl = "p"
                 | _ => false)

      val svg = HtmlBuild.svgEl "circle" [HtmlBuild.attr ("r", "5")] []
      val svgEl = case svg of Html.Element e => e | _ => raise Fail "expected svg element"
      val () = check ("svgEl namespace", #ns svgEl = Html.SvgNs)

      val math = HtmlBuild.mathEl "mrow" [] []
      val mathEl = case math of Html.Element e => e | _ => raise Fail "expected math element"
      val () = check ("mathEl namespace", #ns mathEl = Html.MathMlNs)

      val fragNodes = HtmlBuild.rawHtml "<p>One</p><p>Two</p>"
      val () = check ("rawHtml parses nodes", List.length fragNodes = 2)
    in
      ()
    end

  fun testValidationAndBreakout () =
    let
      (* voidEl valid *)
      val br = HtmlBuild.voidEl "br" []
      val () = check ("voidEl br", case br of Html.Element e => #tag e = "br" andalso #children e = [] | _ => false)
      val img = HtmlBuild.voidEl "img" [HtmlBuild.src "pic.png"]
      val () = check ("voidEl img", case img of Html.Element e => #tag e = "img" andalso #children e = [] | _ => false)

      (* voidEl non-void tag rejection *)
      val () = expectValidation ("non-void-element", "div is not void",
                 fn () => HtmlBuild.voidEl "div" [])
      val () = expectValidation ("non-void-element", "span is not void",
                 fn () => HtmlBuild.voidEl "span" [])
      val () = expectValidation ("non-void-element", "p is not void",
                 fn () => HtmlBuild.voidEl "p" [])

      (* comment breakout rejection *)
      val cOk = HtmlBuild.comment "A valid comment"
      val () = check ("comment ok", cOk = Html.Comment "A valid comment")

      val () = expectValidation ("combinator-breakout", "comment with -->",
                 fn () => HtmlBuild.comment "bad --> comment")
      val () = expectValidation ("combinator-breakout", "comment with --!>",
                 fn () => HtmlBuild.comment "bad --!> comment")

      (* scriptText breakout rejection *)
      val sOk = HtmlBuild.scriptText "console.log('hello');"
      val () = check ("scriptText ok", sOk = Html.Text "console.log('hello');")

      val () = expectValidation ("combinator-breakout", "script with </script",
                 fn () => HtmlBuild.scriptText "var x = '</script>';")
      val () = expectValidation ("combinator-breakout", "script with </SCRIPT (case-insensitive)",
                 fn () => HtmlBuild.scriptText "var x = '</SCRIPT>';")

      (* styleText breakout rejection *)
      val stOk = HtmlBuild.styleText "body { margin: 0; }"
      val () = check ("styleText ok", stOk = Html.Text "body { margin: 0; }")

      val () = expectValidation ("combinator-breakout", "style with </style",
                 fn () => HtmlBuild.styleText "body { color: red; } </style>")
      val () = expectValidation ("combinator-breakout", "style with </STYLE (case-insensitive)",
                 fn () => HtmlBuild.styleText "body { color: blue; } </STYLE>")
    in
      ()
    end

  fun testDocumentAndPage () =
    let
      val pDoc = HtmlBuild.page {
        lang = SOME "en",
        title = "My Web Page",
        head = [
          HtmlBuild.meta [HtmlBuild.charset "utf-8"],
          HtmlBuild.link [HtmlBuild.rel "stylesheet", HtmlBuild.href "style.css"]
        ],
        bodyAttrs = [HtmlBuild.cls "app-body"],
        body = [
          HtmlBuild.header [] [HtmlBuild.h1 [] [HtmlBuild.txt "Welcome"]],
          HtmlBuild.main [] [
            HtmlBuild.p [] [HtmlBuild.txt "This is a paragraph."],
            HtmlBuild.img [HtmlBuild.src "image.png", HtmlBuild.alt "Image"]
          ],
          HtmlBuild.footer [] [HtmlBuild.small [] [HtmlBuild.txt "Copyright 2026"]]
        ]
      }

      val str = Html.toString pDoc
      val () = check ("page has doctype", String.isSubstring "<!DOCTYPE html>" str)
      val () = check ("page has lang", String.isSubstring "<html lang=\"en\">" str)
      val () = check ("page titleText", Html.titleText pDoc = SOME "My Web Page")
      val () = check ("page body class", String.isSubstring "<body class=\"app-body\">" str)
      val () = check ("page h1", String.isSubstring "<h1>Welcome</h1>" str)
      val () = check ("page img is void", String.isSubstring "<img src=\"image.png\" alt=\"Image\">" str andalso not (String.isSubstring "</img>" str))

      (* docWith custom opts *)
      val customDoc = HtmlBuild.docWith {
        doctype = SOME HtmlBuild.html5Doctype,
        quirks = Html.NoQuirks,
        baseUri = SOME "https://example.com/base/",
        prologComments = ["Prolog comment"],
        epilogComments = ["Epilog comment"]
      } (HtmlBuild.elem "html" [] [HtmlBuild.body [] [HtmlBuild.p [] [HtmlBuild.txt "Hi"]]])

      val customStr = Html.toString customDoc
      val () = check ("docWith prolog comment", String.isSubstring "<!--Prolog comment-->" customStr)
      val () = check ("docWith epilog comment", String.isSubstring "<!--Epilog comment-->" customStr)
      val () = check ("docWith baseUri", #baseUri customDoc = SOME "https://example.com/base/")
    in
      ()
    end

  fun testNamedElements () =
    let
      val tableEl = HtmlBuild.table [HtmlBuild.cls "data-table"] [
        HtmlBuild.caption [] [HtmlBuild.txt "Sample Table"],
        HtmlBuild.thead [] [
          HtmlBuild.tr [] [
            HtmlBuild.th [HtmlBuild.attr ("scope", "col")] [HtmlBuild.txt "Col 1"],
            HtmlBuild.th [] [HtmlBuild.txt "Col 2"]
          ]
        ],
        HtmlBuild.tbody [] [
          HtmlBuild.tr [] [
            HtmlBuild.td [] [HtmlBuild.txt "Val 1"],
            HtmlBuild.td [] [HtmlBuild.txt "Val 2"]
          ]
        ]
      ]
      val strTable = Html.writeNode Html.defaultWriteConfig tableEl
      val () = check ("table serialized", String.isSubstring "<table class=\"data-table\">" strTable)
      val () = check ("thead in table", String.isSubstring "<thead>" strTable)
      val () = check ("tbody in table", String.isSubstring "<tbody>" strTable)

      val formEl = HtmlBuild.form [HtmlBuild.action "/submit", HtmlBuild.method "POST"] [
        HtmlBuild.label [HtmlBuild.for_ "name-input"] [HtmlBuild.txt "Name:"],
        HtmlBuild.input [HtmlBuild.type_ "text", HtmlBuild.id "name-input", HtmlBuild.name "username", HtmlBuild.required],
        HtmlBuild.button [HtmlBuild.type_ "submit"] [HtmlBuild.txt "Submit"]
      ]
      val strForm = Html.writeNode Html.defaultWriteConfig formEl
      val () = check ("form serialized", String.isSubstring "<form action=\"/submit\" method=\"POST\">" strForm)
      val () = check ("void input in form", String.isSubstring "<input type=\"text\" id=\"name-input\" name=\"username\" required>" strForm)

      val listEl = HtmlBuild.ul [] [
        HtmlBuild.li [] [HtmlBuild.txt "Item 1"],
        HtmlBuild.li [] [HtmlBuild.txt "Item 2"]
      ]
      val strList = Html.writeNode Html.defaultWriteConfig listEl
      val () = check ("ul list serialized", String.isSubstring "<ul><li>Item 1</li><li>Item 2</li></ul>" strList)

      val mediaEl = HtmlBuild.video [HtmlBuild.width 640, HtmlBuild.height 480] [
        HtmlBuild.source [HtmlBuild.src "movie.mp4", HtmlBuild.type_ "video/mp4"]
      ]
      val strMedia = Html.writeNode Html.defaultWriteConfig mediaEl
      val () = check ("video serialized", String.isSubstring "<video width=\"640\" height=\"480\"><source src=\"movie.mp4\" type=\"video/mp4\"></video>" strMedia)
    in
      ()
    end

  fun testProcessingInstruction () =
    let
      val pi = HtmlBuild.processingInstruction "php" "echo 1;"
      val () = check ("node", pi = Html.ProcessingInstruction {target = "php", data = "echo 1;"})
      val () = check ("serialized", Html.writeNode Html.defaultWriteConfig pi = "<?php echo 1;?>")
      val () = check ("round trip",
                      (case Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "div"}
                              (Html.writeNode Html.defaultWriteConfig pi) of
                           [n] => n = pi
                         | _ => false))
      val () = expectValidation ("invalid-pi-target", "xml target",
                 fn () => HtmlBuild.processingInstruction "xml" "x")
      val () = expectValidation ("invalid-pi-target", "xml-stylesheet target in any case",
                 fn () => HtmlBuild.processingInstruction "XML-Stylesheet" "x")
      val () = expectValidation ("invalid-pi-target", "digit first",
                 fn () => HtmlBuild.processingInstruction "1a" "x")
      val () = expectValidation ("invalid-pi-target", "empty target",
                 fn () => HtmlBuild.processingInstruction "" "x")
      val () = expectValidation ("invalid-pi-target", "space in target",
                 fn () => HtmlBuild.processingInstruction "a b" "x")
      val () = expectValidation ("combinator-breakout", "> in data",
                 fn () => HtmlBuild.processingInstruction "a" "x>y")
    in
      ()
    end

  fun testAuditFixes () =
    let
      val btn = HtmlBuild.button [HtmlBuild.tabindex ~1] [HtmlBuild.txt "Focus"]
      val () = check ("tabindex ~1 formats ASCII minus -1",
                      Html.writeNode Html.defaultWriteConfig btn = "<button tabindex=\"-1\">Focus</button>")
      val () = expectValidation ("combinator-breakout", "leading > in comment",
                 fn () => HtmlBuild.comment ">x")
      val () = expectValidation ("combinator-breakout", "leading -> in comment",
                 fn () => HtmlBuild.comment "->x")
      val () = expectValidation ("combinator-breakout", "nested <!-- in comment",
                 fn () => HtmlBuild.comment "a<!--b")
      val () = expectValidation ("combinator-breakout", "trailing <!- in comment",
                 fn () => HtmlBuild.comment "a<!-")
      val merged = HtmlBuild.frag [HtmlBuild.txt "a", HtmlBuild.txt "", HtmlBuild.txt "b", HtmlBuild.txt "c"]
      val () = check ("frag coalesces adjacent text runs cleanly", merged = [Html.Text "abc"])
    in
      ()
    end

  val tests =
    Test.describe "html/combinators"
      [Test.it "attributes" testAttributes,
       Test.it "generic-combinators" testGenericCombinators,
       Test.it "validation-and-breakout" testValidationAndBreakout,
       Test.it "document-and-page" testDocumentAndPage,
       Test.it "named-elements" testNamedElements,
       Test.it "processing-instruction" testProcessingInstruction,
       Test.it "audit-fixes" testAuditFixes]
end

structure HtmlCombinatorsTestsMain = Main (struct val name = "html/combinators" val tests = HtmlCombinatorsTests.tests end)
val () = HtmlCombinatorsTestsMain.main ()
