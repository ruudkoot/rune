(* libraries: test/unit html uri *)
(* Unit tests for HtmlValidate: HTML Living Standard static conformance validator.
   Covers valid documents, doctype & quirks detection, document structure,
   content models, transparent models, forbidden descendants, duplicate IDs
   with template scoping, obsolete tags/attributes, and microsyntaxes. *)

structure HtmlValidateTests =
struct
  val check = Expect.that

  fun hasCode (code : string) (diags : HtmlValidate.diagnostic list) : bool =
    List.exists (fn d => #code d = code) diags

  fun hasCategory (cat : HtmlValidate.category) (diags : HtmlValidate.diagnostic list) : bool =
    List.exists (fn d => #category d = cat) diags

  fun hasSeverity (sev : HtmlValidate.severity) (diags : HtmlValidate.diagnostic list) : bool =
    List.exists (fn d => #severity d = sev) diags

  (* 1. Valid HTML5 Document *)
  fun testValidDocument () =
    let
      val src = "<!DOCTYPE html><html lang=\"en\"><head><meta charset=\"utf-8\"><title>Valid Title</title></head><body><header><h1>Welcome</h1></header><main><p>This is a paragraph with <a href=\"https://example.com\">a link</a> and <em>emphasis</em>.</p><section><h2>List</h2><ul><li>Item 1</li><li>Item 2</li></ul></section></main><footer><small>Footer info</small></footer></body></html>"
      val doc = Html.parse src
      val diags = HtmlValidate.validate doc
      val valid = HtmlValidate.isValid doc
      val () = check ("valid doc has no diagnostics", List.null diags)
      val () = check ("valid doc isValid is true", valid)
    in
      ()
    end

  (* 2. Doctype & Quirks Mode Checks *)
  fun testDoctypesAndQuirks () =
    let
      (* Missing DOCTYPE *)
      val noDoctypeSrc = "<html><head><title>No Doctype</title></head><body><p>Hello</p></body></html>"
      val docNoDt = Html.parse noDoctypeSrc
      val diagsNoDt = HtmlValidate.validate docNoDt
      val () = check ("missing doctype detected", hasCode "missing-doctype" diagsNoDt)
      val () = check ("missing doctype invalidates", not (HtmlValidate.isValid docNoDt))

      (* Quirks mode doctype *)
      val quirksSrc = "<!DOCTYPE html SYSTEM \"about:legacy-compat\"><html><head><title>Quirks</title></head><body><p>Quirks</p></body></html>"
      val docQuirks = Html.parse "<!DOCTYPE html \"-//W3C//DTD HTML 4.01//EN\"><html><head><title>Q</title></head><body><p>Q</p></body></html>"
      val diagsQuirks = HtmlValidate.validate docQuirks
      val () = check ("quirks mode detected", hasCategory HtmlValidate.QuirksMode diagsQuirks)
    in
      ()
    end

  (* 3. Document Structure (Head, Body, Title) *)
  fun testDocumentStructure () =
    let
      (* Missing title *)
      val noTitleSrc = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"></head><body><p>No Title</p></body></html>"
      val docNoTitle = Html.parse noTitleSrc
      val diagsNoTitle = HtmlValidate.validate docNoTitle
      val () = check ("missing title detected", hasCode "missing-title" diagsNoTitle)
      val () = check ("missing title invalidates", not (HtmlValidate.isValid docNoTitle))

      (* Duplicate title *)
      val dupTitleElem =
        HtmlBuild.page {
          lang = NONE,
          title = "Title 1",
          head = [HtmlBuild.el "title" [] [HtmlBuild.txt "Title 2"]],
          bodyAttrs = [],
          body = [HtmlBuild.p [] [HtmlBuild.txt "Dup Title"]]
        }
      val diagsDupTitle = HtmlValidate.validate dupTitleElem
      val () = check ("duplicate title detected", hasCode "duplicate-title" diagsDupTitle)
      val () = check ("duplicate title invalidates", not (HtmlValidate.isValid dupTitleElem))

      (* Disallowed child in head (e.g. <p> inside <head>) *)
      val badHeadDoc =
        HtmlBuild.docWith {
          doctype = SOME HtmlBuild.html5Doctype,
          quirks = Html.NoQuirks,
          baseUri = NONE,
          prologComments = [],
          epilogComments = []
        } (HtmlBuild.html [] [
          HtmlBuild.head [] [HtmlBuild.title "Test", HtmlBuild.p [] [HtmlBuild.txt "P in head"]],
          HtmlBuild.body [] [HtmlBuild.p [] [HtmlBuild.txt "Body"]]
        ])
      val diagsBadHead = HtmlValidate.validate badHeadDoc
      val () = check ("invalid head child detected", hasCode "invalid-head-child" diagsBadHead)
    in
      ()
    end

  (* 4. Unique ID Validation & Template Scoping *)
  fun testUniqueIdsAndTemplates () =
    let
      (* Duplicate ID in document *)
      val dupIdSrc = "<!DOCTYPE html><html><head><title>Dup ID</title></head><body><div id=\"unique1\"></div><p id=\"unique1\">Dup</p></body></html>"
      val docDupId = Html.parse dupIdSrc
      val diagsDupId = HtmlValidate.validate docDupId
      val () = check ("duplicate id detected", hasCode "duplicate-id" diagsDupId)
      val () = check ("duplicate id has DuplicateId category", hasCategory HtmlValidate.DuplicateId diagsDupId)
      val () = check ("duplicate id invalidates", not (HtmlValidate.isValid docDupId))

      (* Empty ID attribute *)
      val emptyIdSrc = "<!DOCTYPE html><html><head><title>Empty ID</title></head><body><div id=\"\"></div></body></html>"
      val docEmptyId = Html.parse emptyIdSrc
      val diagsEmptyId = HtmlValidate.validate docEmptyId
      val () = check ("empty id detected", hasCode "empty-id" diagsEmptyId)

      (* Template-scoped IDs: IDs inside <template> do not collide with outer IDs *)
      val tmplScopeSrc = "<!DOCTYPE html><html><head><title>Template Scope</title></head><body><div id=\"shared-id\">Outer</div><template><div id=\"shared-id\">Inside Template</div></template></body></html>"
      val docTmplScope = Html.parse tmplScopeSrc
      val diagsTmplScope = HtmlValidate.validate docTmplScope
      val () = check ("template-scoped id does not collide with outer id", not (hasCode "duplicate-id" diagsTmplScope))
      val () = check ("template scope doc isValid", HtmlValidate.isValid docTmplScope)

      (* Duplicate ID inside the same template DOES get flagged *)
      val dupInsideTmplSrc = "<!DOCTYPE html><html><head><title>Dup In Template</title></head><body><template><div id=\"t-id\">One</div><p id=\"t-id\">Two</p></template></body></html>"
      val docDupInsideTmpl = Html.parse dupInsideTmplSrc
      val diagsDupInsideTmpl = HtmlValidate.validate docDupInsideTmpl
      val () = check ("duplicate id inside template is detected", hasCode "duplicate-id" diagsDupInsideTmpl)
    in
      ()
    end

  (* 5. Content Models & Transparent Elements *)
  fun testContentModels () =
    let
      (* Disallowed block in <p> *)
      val pWithDiv =
        HtmlBuild.page {
          lang = NONE,
          title = "P with Div",
          head = [],
          bodyAttrs = [],
          body = [HtmlBuild.p [] [HtmlBuild.div [] [HtmlBuild.txt "Block inside p"]]]
        }
      val diagsPWithDiv = HtmlValidate.validate pWithDiv
      val () = check ("disallowed div in p detected", hasCode "disallowed-child" diagsPWithDiv)

      (* Disallowed child in <ul> *)
      val ulWithP =
        HtmlBuild.page {
          lang = NONE,
          title = "UL with P",
          head = [],
          bodyAttrs = [],
          body = [HtmlBuild.el "ul" [] [HtmlBuild.p [] [HtmlBuild.txt "Not LI"]]]
        }
      val diagsUlWithP = HtmlValidate.validate ulWithP
      val () = check ("disallowed child in ul detected", hasCode "disallowed-child" diagsUlWithP)

      (* Transparent inheritance: <a> inside <p> containing <div> is invalid *)
      val aInPWithDiv =
        HtmlBuild.page {
          lang = NONE,
          title = "Transparent in P",
          head = [],
          bodyAttrs = [],
          body = [HtmlBuild.p [] [HtmlBuild.a [HtmlBuild.href "#"] [HtmlBuild.div [] [HtmlBuild.txt "Div in A in P"]]]]
        }
      val diagsAInP = HtmlValidate.validate aInPWithDiv
      val () = check ("transparent a in p inherits phrasing constraint", hasCode "disallowed-child" diagsAInP)

      (* Transparent <a> in <div> containing <div> is valid *)
      val aInDivWithDiv =
        HtmlBuild.page {
          lang = NONE,
          title = "Transparent in Div",
          head = [],
          bodyAttrs = [],
          body = [HtmlBuild.div [] [HtmlBuild.a [HtmlBuild.href "#"] [HtmlBuild.div [] [HtmlBuild.txt "Div in A in Div"]]]]
        }
      val diagsAInDiv = HtmlValidate.validate aInDivWithDiv
      val () = check ("transparent a in div allows flow content", not (hasCode "disallowed-child" diagsAInDiv))

      (* Void element with children *)
      val voidWithChild =
        HtmlBuild.page {
          lang = NONE,
          title = "Void with child",
          head = [],
          bodyAttrs = [],
          body = [HtmlBuild.el "img" [HtmlBuild.src "pic.png", HtmlBuild.alt "pic"] [HtmlBuild.txt "text in img"]]
        }
      val diagsVoid = HtmlValidate.validate voidWithChild
      val () = check ("void element children detected", hasCode "void-element-children" diagsVoid)
    in
      ()
    end

  (* 6. Forbidden Descendants *)
  fun testForbiddenDescendants () =
    let
      (* <a> containing <a> *)
      val nestedA =
        HtmlBuild.page {
          lang = NONE,
          title = "Nested A",
          head = [],
          bodyAttrs = [],
          body = [
            HtmlBuild.a [HtmlBuild.href "https://a.com"] [
              HtmlBuild.txt "Link 1 ",
              HtmlBuild.a [HtmlBuild.href "https://b.com"] [HtmlBuild.txt "Link 2"]
            ]
          ]
        }
      val diagsNestedA = HtmlValidate.validate nestedA
      val () = check ("nested a forbidden descendant detected", hasCode "forbidden-descendant" diagsNestedA)

      (* <button> containing interactive <button> or <a> *)
      val buttonWithA =
        HtmlBuild.page {
          lang = NONE,
          title = "Button with A",
          head = [],
          bodyAttrs = [],
          body = [
            HtmlBuild.button [] [
              HtmlBuild.a [HtmlBuild.href "https://example.com"] [HtmlBuild.txt "Link inside button"]
            ]
          ]
        }
      val diagsButtonWithA = HtmlValidate.validate buttonWithA
      val () = check ("interactive in button forbidden descendant detected", hasCode "forbidden-descendant" diagsButtonWithA)

      (* Nested <header> inside <header> *)
      val nestedHeader =
        HtmlBuild.page {
          lang = NONE,
          title = "Nested Header",
          head = [],
          bodyAttrs = [],
          body = [
            HtmlBuild.header [] [
              HtmlBuild.header [] [HtmlBuild.txt "Subheader"]
            ]
          ]
        }
      val diagsNestedHeader = HtmlValidate.validate nestedHeader
      val () = check ("nested header forbidden descendant detected", hasCode "forbidden-descendant" diagsNestedHeader)

      (* <address> containing heading <h1> *)
      val addressWithH1 =
        HtmlBuild.page {
          lang = NONE,
          title = "Address with H1",
          head = [],
          bodyAttrs = [],
          body = [
            HtmlBuild.el "address" [] [
              HtmlBuild.h1 [] [HtmlBuild.txt "Author"]
            ]
          ]
        }
      val diagsAddress = HtmlValidate.validate addressWithH1
      val () = check ("heading in address forbidden descendant detected", hasCode "forbidden-descendant" diagsAddress)
    in
      ()
    end

  (* 7. Obsolete Elements and Attributes *)
  fun testObsoleteFeatures () =
    let
      val obsoleteSrc = "<!DOCTYPE html><html><head><title>Obsolete</title></head><body bgcolor=\"#ffffff\"><center><font color=\"red\">Centered</font></center><marquee>Moving text</marquee></body></html>"
      val docObsolete = Html.parse obsoleteSrc
      val diagsObsolete = HtmlValidate.validate docObsolete
      val () = check ("obsolete elements detected", hasCode "obsolete-element" diagsObsolete)
      val () = check ("obsolete attributes detected", hasCode "obsolete-attribute" diagsObsolete)
      val () = check ("obsolete category present", hasCategory HtmlValidate.Obsolete diagsObsolete)
      (* Warnings for obsolete elements do not cause isValid to return false! *)
      val () = check ("warnings do not invalidate isValid", HtmlValidate.isValid docObsolete)
    in
      ()
    end

  (* 8. Attributes and Microsyntaxes *)
  fun testAttributesAndMicrosyntaxes () =
    let
      (* Missing src on img *)
      val imgNoSrc =
        HtmlBuild.page {
          lang = NONE,
          title = "Img No Src",
          head = [],
          bodyAttrs = [],
          body = [HtmlBuild.el "img" [HtmlBuild.alt "no src"] []]
        }
      val diagsImg = HtmlValidate.validate imgNoSrc
      val () = check ("missing src on img detected", hasCode "missing-required-attribute" diagsImg)

      (* Invalid method on form *)
      val formBadMethod =
        HtmlBuild.page {
          lang = NONE,
          title = "Form Bad Method",
          head = [],
          bodyAttrs = [],
          body = [HtmlBuild.form [HtmlBuild.attr ("method", "delete")] []]
        }
      val diagsForm = HtmlValidate.validate formBadMethod
      val () = check ("invalid form method detected", hasCode "invalid-attribute-value" diagsForm)

      (* Invalid colspan integer *)
      val tdBadColspan =
        HtmlBuild.page {
          lang = NONE,
          title = "Bad Colspan",
          head = [],
          bodyAttrs = [],
          body = [
            HtmlBuild.table [] [
              HtmlBuild.tr [] [
                HtmlBuild.el "td" [HtmlBuild.attr ("colspan", "0")] [HtmlBuild.txt "Cell"]
              ]
            ]
          ]
        }
      val diagsColspan = HtmlValidate.validate tdBadColspan
      val () = check ("invalid colspan detected", hasCode "invalid-integer" diagsColspan)

      (* Boolean attribute value check *)
      val boolBadVal =
        HtmlBuild.page {
          lang = NONE,
          title = "Bad Boolean Val",
          head = [],
          bodyAttrs = [],
          body = [HtmlBuild.p [HtmlBuild.attr ("hidden", "false")] [HtmlBuild.txt "P"]]
        }
      val diagsBool = HtmlValidate.validate boolBadVal
      val () = check ("invalid boolean attribute value detected", hasCode "invalid-boolean-attribute-value" diagsBool)
    in
      ()
    end

  (* 9. validateFragment, validateElement, and formatDiagnostic *)
  fun testFragmentsAndFormatting () =
    let
      val opts = HtmlValidate.defaultOptions

      (* validateFragment in phrasing context *)
      val fragDiags = HtmlValidate.validateFragment opts {contextTag = "p"} [
        HtmlBuild.div [] [HtmlBuild.txt "Block in phrasing"]
      ]
      val () = check ("validateFragment detects phrasing violation", hasCode "disallowed-child" fragDiags)

      (* validateElement on an element *)
      val elem = HtmlBuild.elem "button" [] [
        HtmlBuild.a [HtmlBuild.href "https://example.com"] [HtmlBuild.txt "Link"]
      ]
      val elemDiags = HtmlValidate.validateElement opts elem
      val () = check ("validateElement detects forbidden descendant", hasCode "forbidden-descendant" elemDiags)

      (* formatDiagnostic *)
      val sampleDiag : HtmlValidate.diagnostic = {
        severity = HtmlValidate.Error,
        category = HtmlValidate.Structure,
        code = "missing-title",
        path = "html > head",
        element = SOME "head",
        message = "<head> must contain a <title> element"
      }
      val formatted = HtmlValidate.formatDiagnostic sampleDiag
      val () = check ("formatted diagnostic contains [Error]", String.isSubstring "[Error]" formatted)
      val () = check ("formatted diagnostic contains code", String.isSubstring "missing-title" formatted)
      val () = check ("formatted diagnostic contains path", String.isSubstring "html > head" formatted)
    in
      ()
    end

  (* 10. Option Toggle Monotonicity and Category Isolation Regressions *)
  fun testOptionToggleRegressions () =
    let
      val srcEmptyId = "<!DOCTYPE html><html lang=\"en\"><head><title>T</title></head><body><div id=\"\"></div></body></html>"
      val docEmptyId = Html.parse srcEmptyId

      (* With defaultOptions: empty-id (Attribute) is detected *)
      val diagsAll = HtmlValidate.validate docEmptyId
      val () = check ("default options detects empty-id", hasCode "empty-id" diagsAll)

      (* With checkAttributes = false, checkDuplicateIds = true: empty-id must NOT be emitted *)
      val optsNoAttr = {
        checkQuirks = true,
        checkContentModels = true,
        checkAttributes = false,
        checkDuplicateIds = true,
        checkObsolete = true,
        checkMicrosyntaxes = true,
        allowCustomElements = true
      }
      val diagsNoAttr = HtmlValidate.validateWith optsNoAttr docEmptyId
      val () = check ("checkAttributes=false suppresses empty-id", not (hasCode "empty-id" diagsNoAttr))
      val () = check ("checkAttributes=false suppresses all Attribute diags", not (hasCategory HtmlValidate.Attribute diagsNoAttr))

      (* With checkAttributes = true, checkDuplicateIds = false: empty-id MUST still be emitted! *)
      val optsNoDup = {
        checkQuirks = true,
        checkContentModels = true,
        checkAttributes = true,
        checkDuplicateIds = false,
        checkObsolete = true,
        checkMicrosyntaxes = true,
        allowCustomElements = true
      }
      val diagsNoDup = HtmlValidate.validateWith optsNoDup docEmptyId
      val () = check ("checkDuplicateIds=false preserves empty-id", hasCode "empty-id" diagsNoDup)

      (* Missing doctype with checkQuirks = false: missing-doctype (Structure) is preserved *)
      val srcNoDt = "<html><head><title>T</title></head><body><p>P</p></body></html>"
      val docNoDt = Html.parse srcNoDt
      val optsNoQuirks = {
        checkQuirks = false,
        checkContentModels = true,
        checkAttributes = true,
        checkDuplicateIds = true,
        checkObsolete = true,
        checkMicrosyntaxes = true,
        allowCustomElements = true
      }
      val diagsNoQuirks = HtmlValidate.validateWith optsNoQuirks docNoDt
      val () = check ("checkQuirks=false suppresses quirks-mode", not (hasCategory HtmlValidate.QuirksMode diagsNoQuirks))
      val () = check ("checkQuirks=false preserves missing-doctype", hasCode "missing-doctype" diagsNoQuirks)
    in
      ()
    end

  (* Customizable select (WHATWG 4.10.7, 4.10.17): content models of select,
     optgroup, option, and where selectedcontent belongs. *)
  fun testCustomizableSelect () =
    let
      fun docOf body =
        Html.parse ("<!DOCTYPE html><html lang=\"en\"><head><title>T</title></head><body>"
                    ^ body ^ "</body></html>")
      fun diagsOf body = HtmlValidate.validate (docOf body)
      val rich = diagsOf "<select><button><selectedcontent></selectedcontent></button>\
                         \<option><img src=\"a.png\" alt=\"\"><span>A</span></option>\
                         \<hr><optgroup><legend>G</legend><option>B</option></optgroup>\
                         \<div><option>C</option></div></select>"
      val () = check ("rich select content is valid", List.null rich)
      val () = check ("classic select is valid",
                      List.null (diagsOf "<select><option>A</option><optgroup label=\"g\"><option>B</option></optgroup></select>"))
      val () = check ("text in select is an error",
                      hasCode "disallowed-child" (diagsOf "<select>x<option>A</option></select>"))
      val () = check ("span child of select is an error",
                      hasCode "disallowed-child" (diagsOf "<select><span>x</span><option>A</option></select>"))
      val () = check ("button after an option is an error",
                      hasCode "disallowed-child" (diagsOf "<select><option>A</option><button>b</button></select>"))
      val () = check ("legend after an option in optgroup is an error",
                      hasCode "disallowed-child" (diagsOf "<select><optgroup><option>A</option><legend>L</legend></optgroup></select>"))
      val () = check ("option with label holds no elements",
                      hasCode "disallowed-child" (diagsOf "<select><option label=\"a\"><b>A</b></option></select>"))
      val () = check ("option holds a div",
                      List.null (diagsOf "<select><option><div>A</div></option></select>"))
      val () = check ("selectedcontent outside a select button is an error",
                      hasCode "misplaced-selectedcontent" (diagsOf "<p><selectedcontent></selectedcontent></p>"))
      val () = check ("selectedcontent in a button outside select is an error",
                      hasCode "misplaced-selectedcontent" (diagsOf "<button><selectedcontent></selectedcontent></button>"))
    in
      ()
    end

  fun testAuditFixes () =
    let
      fun docOf body =
        Html.parse ("<!DOCTYPE html><html lang=\"en\"><head><title>T</title></head><body>"
                    ^ body ^ "</body></html>")
      fun diagsOf body = HtmlValidate.validate (docOf body)

      (* Huge integer microsyntax does not raise Overflow *)
      val hugeColspan = diagsOf "<table><tr><td colspan=\"999999999999999999999999999\">x</td></tr></table>"
      val () = check ("huge colspan integer accepted without Overflow",
                      not (hasCode "invalid-integer" hugeColspan))

      (* SML tilde and trailing junk rejected in integer microsyntaxes *)
      val tildeTab = diagsOf "<button tabindex=\"~1\">x</button>"
      val () = check ("tabindex='~1' rejected as invalid-integer", hasCode "invalid-integer" tildeTab)
      val junkColspan = diagsOf "<table><tr><td colspan=\"2abc\">x</td></tr></table>"
      val () = check ("colspan='2abc' rejected as invalid-integer", hasCode "invalid-integer" junkColspan)
      val validNegTab = diagsOf "<button tabindex=\"-1\">x</button>"
      val () = check ("tabindex='-1' accepted as valid integer", not (hasCode "invalid-integer" validNegTab))

      (* Foreign SVG inside <p> does not trigger false phrasing errors, yet duplicate IDs are caught *)
      val svgInP = diagsOf "<p><svg><rect width=\"10\" height=\"10\"></rect></svg></p>"
      val () = check ("inline <svg> inside <p> validates cleanly", List.null svgInP)
      val dupSvgId = diagsOf "<div id=\"dup\"></div><svg><rect id=\"dup\"></rect></svg>"
      val () = check ("duplicate ID across HTML and SVG is caught", hasCode "duplicate-id" dupSvgId)
    in
      ()
    end

  val tests =
    Test.describe "html/validate"
      [Test.it "valid-document" testValidDocument,
       Test.it "doctypes-and-quirks" testDoctypesAndQuirks,
       Test.it "document-structure" testDocumentStructure,
       Test.it "unique-ids-and-templates" testUniqueIdsAndTemplates,
       Test.it "content-models" testContentModels,
       Test.it "forbidden-descendants" testForbiddenDescendants,
       Test.it "obsolete-features" testObsoleteFeatures,
       Test.it "attributes-and-microsyntaxes" testAttributesAndMicrosyntaxes,
       Test.it "fragments-and-formatting" testFragmentsAndFormatting,
       Test.it "option-toggle-regressions" testOptionToggleRegressions,
       Test.it "customizable-select" testCustomizableSelect,
       Test.it "audit-fixes" testAuditFixes]
end

structure HtmlValidateTestsMain = Main (struct val name = "html/validate" val tests = HtmlValidateTests.tests end)
val () = HtmlValidateTestsMain.main ()
