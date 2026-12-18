(* libraries: test/unit html encoding *)
(* Unit tests for parser security: foster parenting, foreign content namespace inheritance,
   loop prevention, script isolation, and malformed vector handling. *)

structure HtmlSecurityTests =
struct
  val check = Expect.that

  fun testFosterParentingMisplacedText () =
    let
      val src = "<!DOCTYPE html><html><body><table>text<tr><td>cell</td></tr></table></body></html>"
      val doc = Html.parse src
      val bodyEl = Option.valOf (Html.bodyElement doc)
      val children = #children bodyEl
      val () = check ("body has children", List.length children >= 2)
      (* The foster parented text should precede the table *)
      val firstIsText =
        case List.hd children of
            Html.Text s => String.isSubstring "text" s
          | _ => false
      val () = check ("foster-parented text precedes table", firstIsText)
    in
      ()
    end

  fun testFosterParentingMisplacedElement () =
    let
      val src = "<!DOCTYPE html><html><body><table><b>misplaced</b><tr><td>cell</td></tr></table></body></html>"
      val doc = Html.parse src
      val bodyEl = Option.valOf (Html.bodyElement doc)
      val children = #children bodyEl
      val firstIsB =
        case List.hd children of
            Html.Element el => #tag el = "b"
          | _ => false
      val () = check ("foster-parented b element precedes table", firstIsB)
    in
      ()
    end

  fun testTableModeRecursionSafety () =
    let
      (* Previously triggered infinite recursion *)
      val doc1 = Html.parse "<table><tbody>text</tbody></table>"
      val () = check ("tbody text terminates safely", Option.isSome (Html.rootElement doc1))

      val doc2 = Html.parse "<table><tr>text<td>cell</td></tr></table>"
      val () = check ("tr text terminates safely", Option.isSome (Html.rootElement doc2))

      val doc3 = Html.parse "<table><caption>text<p>para</p></caption></table>"
      val () = check ("caption terminates safely", Option.isSome (Html.rootElement doc3))

      val doc4 = Html.parse "<head><noscript><p>noscript</p></noscript></head>"
      val () = check ("noscript terminates safely", Option.isSome (Html.rootElement doc4))
    in
      ()
    end

  fun testForeignNamespaceInheritance () =
    let
      val src = "<div><svg><g><circle r=\"5\"/><rect width=\"10\" height=\"10\"/></g></svg></div>"
      val doc = Html.parse src
      val bodyEl = Option.valOf (Html.bodyElement doc)
      val divNode = List.hd (#children bodyEl)
      val divEl = case divNode of Html.Element el => el | _ => raise Fail "expected div"
      val svgNode = List.hd (#children divEl)
      val svgEl = case svgNode of Html.Element el => el | _ => raise Fail "expected svg"
      val gNode = List.hd (#children svgEl)
      val gEl = case gNode of Html.Element el => el | _ => raise Fail "expected g"

      val () = check ("g inherits SvgNs", #ns gEl = Html.SvgNs)
      val circleNode = List.hd (#children gEl)
      val circleEl = case circleNode of Html.Element el => el | _ => raise Fail "expected circle"
      val () = check ("circle inherits SvgNs", #ns circleEl = Html.SvgNs)
    in
      ()
    end

  fun testHtmlIntegrationPointInSvg () =
    let
      val src = "<svg><foreignObject><div><span>HTML inside SVG</span></div></foreignObject></svg>"
      val doc = Html.parse src
      val bodyEl = Option.valOf (Html.bodyElement doc)
      val svgNode = List.hd (#children bodyEl)
      val svgEl = case svgNode of Html.Element el => el | _ => raise Fail "expected svg"
      val foNode = List.hd (#children svgEl)
      val foEl = case foNode of Html.Element el => el | _ => raise Fail "expected foreignObject"
      val divNode = List.hd (#children foEl)
      val divEl = case divNode of Html.Element el => el | _ => raise Fail "expected div"

      val () = check ("foreignObject is in SvgNs", #ns foEl = Html.SvgNs)
      val () = check ("div inside foreignObject is in HtmlNs", #ns divEl = Html.HtmlNs)
    in
      ()
    end

  fun testScriptRawtextIsolation () =
    let
      val src = "<script>var x = \"<b>not bold</b>\";</script><div>real div</div>"
      val doc = Html.parse src
      val headEl = Html.headElement doc
      val bodyEl = Option.valOf (Html.bodyElement doc)
      val () = check ("body contains real div",
                      List.exists (fn Html.Element el => #tag el = "div" | _ => false) (#children bodyEl))
    in
      ()
    end

  fun testEncodingPreservation () =
    let
      val src = "<!DOCTYPE html><html><head><meta charset=\"windows-1252\"></head><body></body></html>"
      val doc = Html.parse src
      val () = check ("encoding is preserved from meta",
                      #encoding doc = WhatwgEncoding.Windows1252)
    in
      ()
    end

  val tests =
    Test.describe "html/security"
      [Test.it "foster-parenting-misplaced-text" testFosterParentingMisplacedText,
       Test.it "foster-parenting-misplaced-element" testFosterParentingMisplacedElement,
       Test.it "table-mode-recursion-safety" testTableModeRecursionSafety,
       Test.it "foreign-namespace-inheritance" testForeignNamespaceInheritance,
       Test.it "html-integration-point-in-svg" testHtmlIntegrationPointInSvg,
       Test.it "script-rawtext-isolation" testScriptRawtextIsolation,
       Test.it "encoding-preservation" testEncodingPreservation]
end

structure HtmlSecurityTestsMain = Main (struct val name = "html/security" val tests = HtmlSecurityTests.tests end)
val () = HtmlSecurityTestsMain.main ()
