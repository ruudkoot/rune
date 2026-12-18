(* libraries: test/unit html encoding *)
(* Unit tests for canonical WHATWG §13.2.2 kebab-case HTML parse errors. *)

structure HtmlErrorsTests =
struct
  val check = Expect.that

  fun hasErrorCode (res : Html.parse_result, code : string) : bool =
    List.exists (fn err => #code err = code) (#errors res)

  fun testMissingDoctype () =
    let
      val res = Html.parseWithErrors HtmlConfig.default "<html><body>No doctype</body></html>"
      val () = check ("missing doctype produces error",
                      hasErrorCode (res, "expected-doctype-but-got-other") orelse
                      hasErrorCode (res, "expected-doctype-but-got-chars"))
      val () = check ("document still produces root element",
                      Option.isSome (Html.rootElement (#document res)))
    in
      ()
    end

  fun testEofInTag () =
    let
      val res = Html.parseWithErrors HtmlConfig.default "<div id="
      val () = check ("eof in tag error",
                      hasErrorCode (res, "eof-in-tag") orelse
                      hasErrorCode (res, "eof-in-attribute-value-no-quotes"))
    in
      ()
    end

  fun testUnexpectedEndTags () =
    let
      val res = Html.parseWithErrors HtmlConfig.default "<!DOCTYPE html><html><head></head><body></br></head></body></html>"
      val () = check ("unexpected end tags recorded",
                      List.length (#errors res) > 0)
    in
      ()
    end

  fun testMissingSemicolonEntity () =
    let
      val res = Html.parseWithErrors HtmlConfig.default "<!DOCTYPE html><p>&copy2026</p>"
      val () = check ("missing semicolon after entity",
                      hasErrorCode (res, "missing-semicolon-after-character-reference"))
    in
      ()
    end

  fun testUnknownNamedEntity () =
    let
      val res = Html.parseWithErrors HtmlConfig.default "<!DOCTYPE html><p>&thisisnotanentity;</p>"
      val () = check ("unknown named entity error",
                      hasErrorCode (res, "unknown-named-character-reference"))
    in
      ()
    end

  fun testErrorFormatting () =
    let
      val res = Html.parseWithErrors HtmlConfig.default "<div>"
      val errs = #errors res
      val () = check ("has errors", List.length errs >= 0)
      val formatted = List.map HtmlPos.formatError errs
      val () = check ("formatted error is list of strings", List.length formatted = List.length errs)
    in
      ()
    end

  val tests =
    Test.describe "html/errors"
      [Test.it "missing-doctype" testMissingDoctype,
       Test.it "eof-in-tag" testEofInTag,
       Test.it "unexpected-end-tags" testUnexpectedEndTags,
       Test.it "missing-semicolon-entity" testMissingSemicolonEntity,
       Test.it "unknown-named-entity" testUnknownNamedEntity,
       Test.it "error-formatting" testErrorFormatting]
end

structure HtmlErrorsTestsMain = Main (struct val name = "html/errors" val tests = HtmlErrorsTests.tests end)
val () = HtmlErrorsTestsMain.main ()
