(* libraries: test/unit unicode dot *)
(* Unit tests for DotHtml AST, entity decoding, table attributes, and serialization. *)
structure DotHtmlTests =
struct
  val check = Expect.that

  fun raisesHtml (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle DotError.DotError {code = DotError.HtmlError, ...} => true
         | _ => false

  fun testTableAndAttributes () =
    let
      val html =
        "<TABLE BORDER=\"0\" CELLBORDER=\"1\" CELLSPACING=\"2\" CELLPADDING=\"4\" "
        ^ "BGCOLOR=\"lightyellow\" STYLE=\"ROUNDED\" SIDES=\"TBLR\">\n"
        ^ "  <TR><TD PORT=\"hdr\" COLSPAN=\"2\" ALIGN=\"CENTER\" VALIGN=\"MIDDLE\" "
        ^ "BGCOLOR=\"#ddeeff\"><B>Header &amp; Title</B></TD></TR>\n"
        ^ "  <HR/>\n"
        ^ "  <TR><TD PORT=\"left\" ROWSPAN=\"2\">A<BR ALIGN=\"LEFT\"/>B</TD>"
        ^ "<VR/><TD PORT=\"right\"><FONT FACE=\"monospace\" POINT-SIZE=\"11\" COLOR=\"navy\">"
        ^ "<I>x</I><SUB>1</SUB> + <U>y</U><SUP>2</SUP> &copy; &#945; &#x03B2;</FONT></TD></TR>\n"
        ^ "  <TR><TD><O>over</O> <S>strike</S> <IMG SRC=\"icon.png\" SCALE=\"TRUE\"/></TD></TR>\n"
        ^ "</TABLE>"
      val parsed = DotHtml.parse html
      val out = DotHtml.toString parsed
      val reparsed = DotHtml.parse out
      val plain = DotHtml.toPlainText parsed
      val ports = DotHtml.collectPorts parsed
    in
      check ("table parsed as Table",
             case parsed of DotHtml.Table _ => true | _ => false);
      check ("ports extracted in document order",
             ports = ["hdr", "left", "right"]);
      check ("entities decoded (&amp;, &copy;, &#945;, &#x03B2;)",
             String.isSubstring "Header & Title" plain
             andalso String.isSubstring (Utf8.encode 0x00A9) plain
             andalso String.isSubstring (Utf8.encode 0x03B1) plain
             andalso String.isSubstring (Utf8.encode 0x03B2) plain);
      check ("toString -> parse -> toString idempotent",
             DotHtml.toString reparsed = out);
      check ("table attributes preserved",
             case parsed of
               DotHtml.Table (DotHtml.TableNode {attrs, rows}) =>
                 #border attrs = SOME 0
                 andalso #cellborder attrs = SOME 1
                 andalso #cellspacing attrs = SOME 2
                 andalso #cellpadding attrs = SOME 4
                 andalso #style attrs = SOME "ROUNDED"
                 andalso #sides attrs = SOME "TBLR"
                 andalso length rows = 4
             | _ => false)
    end

  fun testNestedTableAndErrors () =
    let
      val nested =
        "<TABLE><TR><TD><TABLE><TR><TD PORT=\"inner\">ok</TD></TR></TABLE></TD></TR></TABLE>"
      val p = DotHtml.parse nested
    in
      check ("nested table port collected", DotHtml.collectPorts p = ["inner"]);
      check ("unknown entity rejected", raisesHtml (fn () => DotHtml.parse "<B>&nosuchentity;</B>"));
      check ("mismatched tag rejected", raisesHtml (fn () => DotHtml.parse "<B><I>x</B></I>"));
      check ("unclosed tag rejected", raisesHtml (fn () => DotHtml.parse "<TABLE><TR><TD>x</TR></TABLE>"));
      check ("TD outside TR rejected", raisesHtml (fn () => DotHtml.parse "<TABLE><TD>x</TD></TABLE>"))
    end

  fun testWhitespaceStrictIntsAndTypedAttrs () =
    let
      (* Spaces between top-level inline elements must be preserved *)
      val spaced = DotHtml.parse "<B>hello</B> <I>world</I>"
      (* Explicit void closing tags like <BR></BR> accepted *)
      val explicitBr = DotHtml.parse "a<BR></BR>b"
      (* Leading whitespace before <TABLE> still allowed *)
      val leadWsTable = DotHtml.parse "  \n <TABLE><TR><TD>ok</TD></TR></TABLE>  "
      (* Typed attrs with empty rawAttrs serialize all fields without SML '~' *)
      val tbl =
        DotHtml.Table (DotHtml.TableNode {
          attrs = {
            align = NONE, balign = NONE, bgcolor = NONE, border = SOME 1,
            cellborder = NONE, cellpadding = NONE, cellspacing = NONE,
            color = NONE, columns = SOME "*", fixedsize = SOME true,
            gradientangle = SOME (~45), height = SOME 20, href = SOME "https://a",
            id = SOME "t1", port = NONE, rows = SOME "*", sides = NONE,
            style = NONE, target = SOME "_blank", title = SOME "ttl",
            tooltip = SOME "tip", valign = NONE, width = SOME 100, rawAttrs = []
          },
          rows = [DotHtml.Tr {attrs = [], cells = [DotHtml.TdCell (DotHtml.Td {
            attrs = {
              align = NONE, balign = NONE, bgcolor = NONE, border = NONE,
              cellpadding = SOME 3, cellspacing = SOME 2, color = NONE, colspan = 1,
              fixedsize = SOME false, gradientangle = SOME (~10), height = SOME 12,
              href = SOME "/x", id = SOME "c1", port = NONE, rowspan = 1,
              sides = NONE, style = NONE, target = NONE, title = NONE,
              tooltip = NONE, valign = NONE, width = SOME 40, rawAttrs = []
            },
            content = DotHtml.CellInline [DotHtml.Text "v"]
          })]}]
        })
      val tblStr = DotHtml.toString tbl
      val tblReparsed = DotHtml.parse tblStr
    in
      check ("top-level space between inline tags preserved",
             DotHtml.toPlainText spaced = "hello world");
      check ("explicit <BR></BR> accepted",
             DotHtml.toPlainText explicitBr = "a\nb");
      check ("leading/trailing whitespace around <TABLE> accepted",
             DotHtml.toPlainText leadWsTable = "ok");
      check ("huge int attribute raises HtmlError instead of Overflow",
             raisesHtml (fn () => DotHtml.parse "<TABLE BORDER=\"99999999999999999999999\"><TR><TD>x</TD></TR></TABLE>"));
      check ("trailing junk in int attribute rejected",
             raisesHtml (fn () => DotHtml.parse "<TABLE BORDER=\"12abc\"><TR><TD>x</TD></TR></TABLE>"));
      check ("SML tilde in int/real attribute rejected",
             raisesHtml (fn () => DotHtml.parse "<TABLE BORDER=\"~1\"><TR><TD>x</TD></TR></TABLE>")
             andalso raisesHtml (fn () => DotHtml.parse "<FONT POINT-SIZE=\"~10\">x</FONT>"));
      check ("typed table/td attributes emit all fields and negative values with '-'",
             String.isSubstring "GRADIENTANGLE=\"-45\"" tblStr
             andalso String.isSubstring "WIDTH=\"100\"" tblStr
             andalso String.isSubstring "FIXEDSIZE=\"TRUE\"" tblStr
             andalso String.isSubstring "CELLPADDING=\"3\"" tblStr
             andalso (case tblReparsed of
                        DotHtml.Table (DotHtml.TableNode {attrs, ...}) =>
                          #gradientangle attrs = SOME (~45) andalso #width attrs = SOME 100
                          andalso #fixedsize attrs = SOME true
                      | _ => false))
    end

  val tests =
    Test.describe "dot/html"
      [Test.it "table-inline-and-entities" testTableAndAttributes,
       Test.it "nested-table-and-errors" testNestedTableAndErrors,
       Test.it "whitespace-strict-ints-and-typed-attrs" testWhitespaceStrictIntsAndTypedAttrs]
end

structure DotHtmlTestsMain =
  Main (struct val name = "dot/html" val tests = DotHtmlTests.tests end)
val () = DotHtmlTestsMain.main ()
