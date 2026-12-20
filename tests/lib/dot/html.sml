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

  val tests =
    Test.describe "dot/html"
      [Test.it "table-inline-and-entities" testTableAndAttributes,
       Test.it "nested-table-and-errors" testNestedTableAndErrors]
end

structure DotHtmlTestsMain =
  Main (struct val name = "dot/html" val tests = DotHtmlTests.tests end)
val () = DotHtmlTestsMain.main ()
