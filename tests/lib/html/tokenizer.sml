(* libraries: test/unit html encoding *)
(* Unit tests for HtmlStream: WHATWG §13.2.5 80-state tokenizer (pull reader,
   push decoder), character references, script escape states, chunk equivalence,
   and streaming writer. The `TrackContext` cases hold the streaming heuristic
   only: `Html.parse` drives the tokenizer from tree construction instead
   (docs/plans/lib/html-tokenizer.md), which tests/lib/html/tree.sml holds. *)

structure HtmlTokenizerTests =
struct
  val check = Expect.that

  fun collectTokens r =
    List.rev (HtmlStream.fold (fn (t, _, acc) => t :: acc) [] r)

  fun feedInChunks cfg (strVal : string, chunkSize : int) : (HtmlStream.token * HtmlPos.span) list =
    let
      val bv = Byte.stringToBytes strVal
      val n = Word8Vector.length bv
      fun loop (i, dec, accRev) =
        if i >= n then
          let val (tail, _) = HtmlStream.finishPush dec
          in List.revAppend (accRev, tail) end
        else
          let
            val sz = if i + chunkSize <= n then chunkSize else n - i
            val sl = Word8VectorSlice.slice (bv, i, SOME sz)
            val (toks, dec') = HtmlStream.feed (dec, sl)
          in
            loop (i + sz, dec', List.revAppend (toks, accRev))
          end
    in
      loop (0, HtmlStream.pushDecoder cfg, [])
    end

  fun testDoctypes () =
    let
      val cfg = HtmlConfig.default
      val toks1 = collectTokens (HtmlStream.fromString cfg "<!DOCTYPE html>")
      val () = check ("simple doctype",
        case toks1 of
            [HtmlStream.Doctype {name = SOME "html", publicId = NONE, systemId = NONE, forceQuirks = false}, HtmlStream.Eof] => true
          | _ => false)

      val toks2 = collectTokens (HtmlStream.fromString cfg "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.01//EN\" \"http://www.w3.org/TR/html4/strict.dtd\">")
      val () = check ("doctype with public and system",
        case toks2 of
            [HtmlStream.Doctype {name = SOME "html", publicId = SOME "-//W3C//DTD HTML 4.01//EN", systemId = SOME "http://www.w3.org/TR/html4/strict.dtd", forceQuirks = false}, HtmlStream.Eof] => true
          | _ => false)

      val toks3 = collectTokens (HtmlStream.fromString cfg "<!DOCTYPE html SYSTEM \"about:legacy-compat\">")
      val () = check ("doctype with system only",
        case toks3 of
            [HtmlStream.Doctype {name = SOME "html", publicId = NONE, systemId = SOME "about:legacy-compat", forceQuirks = false}, HtmlStream.Eof] => true
          | _ => false)
    in
      ()
    end

  fun testTagsAndAttributes () =
    let
      val cfg = HtmlConfig.default
      val s = "<div id=\"main\" class='test' data-x=123 hidden>Hello</div>"
      val toks = collectTokens (HtmlStream.fromString cfg s)
      val () = check ("start tag with attributes",
        case toks of
            [HtmlStream.StartTag {name = "div", attributes = attrs, selfClosing = false},
             HtmlStream.Characters "Hello",
             HtmlStream.EndTag {name = "div", ...},
             HtmlStream.Eof] =>
              List.length attrs = 4 andalso
              List.exists (fn a => #name a = "id" andalso #value a = "main") attrs andalso
              List.exists (fn a => #name a = "class" andalso #value a = "test") attrs andalso
              List.exists (fn a => #name a = "data-x" andalso #value a = "123") attrs andalso
              List.exists (fn a => #name a = "hidden" andalso #value a = "") attrs
          | _ => false)

      (* Duplicate attributes: first attribute wins *)
      val dupInput = "<a href=\"first\" href=\"second\">"
      val dupToks = collectTokens (HtmlStream.fromString cfg dupInput)
      val () = check ("duplicate attribute first wins",
        case dupToks of
            [HtmlStream.StartTag {name = "a", attributes = [{name = "href", value = "first"}], ...}, HtmlStream.Eof] => true
          | _ => false)

      (* Self-closing tag *)
      val scInput = "<br/>"
      val scToks = collectTokens (HtmlStream.fromString cfg scInput)
      val () = check ("self closing tag",
        case scToks of
            [HtmlStream.StartTag {name = "br", selfClosing = true, ...}, HtmlStream.Eof] => true
          | _ => false)
    in
      ()
    end

  fun testCharacterReferences () =
    let
      val cfg = HtmlConfig.default

      (* Named reference *)
      val s1 = "<p>&copy; 2026 &amp; &lt;&gt;</p>"
      val toks1 = collectTokens (HtmlStream.fromString cfg s1)
      val () = check ("named char refs",
        case toks1 of
            [HtmlStream.StartTag {name = "p", ...},
             HtmlStream.Characters "\194\169 2026 & <>",
             HtmlStream.EndTag {name = "p", ...},
             HtmlStream.Eof] => true
          | _ => false)

      (* Numeric references *)
      val s2 = "<p>&#65;&#x42;&#x20AC;</p>"
      val toks2 = collectTokens (HtmlStream.fromString cfg s2)
      val () = check ("numeric char refs",
        case toks2 of
            [HtmlStream.StartTag {name = "p", ...},
             HtmlStream.Characters "AB\226\130\172",
             HtmlStream.EndTag {name = "p", ...},
             HtmlStream.Eof] => true
          | _ => false)

      (* Windows-1252 remapping for control chars (0x80 -> 0x20AC Euro) *)
      val s3 = "<p>&#128;</p>"
      val toks3 = collectTokens (HtmlStream.fromString cfg s3)
      val () = check ("windows-1252 euro remapping",
        case toks3 of
            [HtmlStream.StartTag {name = "p", ...},
             HtmlStream.Characters "\226\130\172",
             HtmlStream.EndTag {name = "p", ...},
             HtmlStream.Eof] => true
          | _ => false)
    in
      ()
    end

  fun testRawAndScriptStates () =
    let
      val cfg = HtmlConfig.default

      (* RCDATA title: entities expanded, tags ignored *)
      val s1 = "<title>Hello &amp; <b>World</b></title>"
      val toks1 = collectTokens (HtmlStream.fromString cfg s1)
      val () = check ("title rcdata content",
        case toks1 of
            [HtmlStream.StartTag {name = "title", ...},
             HtmlStream.Characters "Hello & <b>World</b>",
             HtmlStream.EndTag {name = "title", ...},
             HtmlStream.Eof] => true
          | _ => false)

      (* RAWTEXT style: entities not expanded, tags ignored *)
      val s2 = "<style>body { color: red; } &amp; <b></style>"
      val toks2 = collectTokens (HtmlStream.fromString cfg s2)
      val () = check ("style rawtext content",
        case toks2 of
            [HtmlStream.StartTag {name = "style", ...},
             HtmlStream.Characters "body { color: red; } &amp; <b>",
             HtmlStream.EndTag {name = "style", ...},
             HtmlStream.Eof] => true
          | _ => false)

      (* Script with escaped comment and double escaped script tag *)
      val s3 = "<script><!-- <script>var x = 1;</script> -->alert(1);</script>"
      val toks3 = collectTokens (HtmlStream.fromString cfg s3)
      val () = check ("script double escaped",
        case toks3 of
            [HtmlStream.StartTag {name = "script", ...},
             HtmlStream.Characters "<!-- <script>var x = 1;</script> -->alert(1);",
             HtmlStream.EndTag {name = "script", ...},
             HtmlStream.Eof] => true
          | _ => false)
    in
      ()
    end

  fun testChunkEquivalence () =
    let
      val cfg = HtmlConfig.default
      val doc = "<!DOCTYPE html><html><head><title>Test &amp; Page</title></head><body><div class=\"c1\"><!-- comment -->Hello world!</div></body></html>"
      val pullToks = List.rev (List.map #1 (HtmlStream.fold (fn (t, sp, acc) => (t, sp) :: acc) [] (HtmlStream.fromString cfg doc)))

      fun checkChunkSize sz =
        let
          val chunkToks = List.map #1 (feedInChunks cfg (doc, sz))
        in
          check ("chunk size " ^ Int.toString sz ^ " equivalence", pullToks = chunkToks)
        end
    in
      checkChunkSize 1;
      checkChunkSize 2;
      checkChunkSize 3;
      checkChunkSize 5;
      checkChunkSize 16
    end

  fun testWriter () =
    let
      val opts = HtmlStream.defaultWriteOptions
      val outParts = ref []
      val w = HtmlStream.writerToSink opts (fn s => outParts := s :: !outParts)

      val () = HtmlStream.writeEvent (w, HtmlStream.WriteDoctype {name = SOME "html", publicId = NONE, systemId = NONE})
      val () = HtmlStream.writeEvent (w, HtmlStream.WriteStartTag {name = "div", attributes = [("class", "container"), ("hidden", "hidden")]})
      val () = HtmlStream.writeEvent (w, HtmlStream.WriteText "5 < 10 & 10 > 5")
      val () = HtmlStream.writeEvent (w, HtmlStream.WriteVoidTag {name = "br", attributes = []})
      val () = HtmlStream.writeEvent (w, HtmlStream.WriteComment "a note")
      val () = HtmlStream.writeEvent (w, HtmlStream.WriteEndTag "div")
      val () = HtmlStream.finishWriter w

      val result = String.concat (List.rev (!outParts))
      val expected = "<!DOCTYPE html><div class=\"container\" hidden>5 &lt; 10 &amp; 10 &gt; 5<br><!--a note--></div>"
      val () = check ("writer output matches expected", result = expected)

      (* Unbalanced tags reject *)
      val badWriter = HtmlStream.writerToSink opts (fn _ => ())
      val () = HtmlStream.writeEvent (badWriter, HtmlStream.WriteStartTag {name = "p", attributes = []})
      val caught = ref false
      val () = (HtmlStream.writeEvent (badWriter, HtmlStream.WriteEndTag "div") handle HtmlPos.HtmlError _ => caught := true)
      val () = check ("unbalanced tag error", !caught)
    in
      ()
    end

  (* Cases of the html5lib-tests tokenizer suite (tokenizer/test1, test3,
     entities, test4, domjs) that the tokenizer once got wrong. *)
  fun rawTokens (state, lastTag, input) =
    collectTokens (HtmlStream.fromStringWith HtmlConfig.default
      (HtmlStream.RawSpec {initialState = state, lastStartTag = lastTag, allowCdata = false}) input)

  fun testHtml5libRegressions () =
    let
      val data = HtmlStream.DataState
      fun chars s = [HtmlStream.Characters s, HtmlStream.Eof]
      fun dt (n, p, sy, fq) = HtmlStream.Doctype {name = n, publicId = p, systemId = sy, forceQuirks = fq}
      fun attrOf (input, name) =
        case rawTokens (data, NONE, input) of
            HtmlStream.StartTag {attributes, ...} :: _ =>
              Option.map #value (List.find (fn (a : HtmlStream.raw_attr) => #name a = name) attributes)
          | _ => NONE
    in
      check ("NULL in a DOCTYPE name is U+FFFD",
             rawTokens (data, NONE, "<!DOCTYPE a\000") = [dt (SOME "a\239\191\189", NONE, NONE, true), HtmlStream.Eof]);
      check ("NULL in a public identifier is U+FFFD",
             rawTokens (data, NONE, "<!DOCTYPE a PUBLIC\"\000") = [dt (SOME "a", SOME "\239\191\189", NONE, true), HtmlStream.Eof]);
      check ("NULL in a system identifier is U+FFFD",
             rawTokens (data, NONE, "<!DOCTYPE a SYSTEM'\000") = [dt (SOME "a", NONE, SOME "\239\191\189", true), HtmlStream.Eof]);
      check ("non-ASCII characters in a DOCTYPE name are kept",
             rawTokens (data, NONE, "<!DOCTYPE a\244\128\128\128") = [dt (SOME "a\244\128\128\128", NONE, NONE, true), HtmlStream.Eof]);
      check ("non-ASCII characters in a public identifier are kept",
             rawTokens (data, NONE, "<!DOCTYPE a PUBLIC\"\244\128\128\128") = [dt (SOME "a", SOME "\244\128\128\128", NONE, true), HtmlStream.Eof]);
      check ("an unknown entity ending in a semicolon stays in a quoted attribute",
             attrOf ("<h a=\"&noti;\">", "a") = SOME "&noti;");
      check ("an unknown entity ending in a semicolon stays in an unquoted attribute",
             attrOf ("<h a=&noti;>", "a") = SOME "&noti;");
      check ("a legacy entity followed by a letter stays in an attribute",
             attrOf ("<h a='&notx'>", "a") = SOME "&notx");
      check ("a legacy entity followed by a digit stays in an attribute",
             attrOf ("<h a='&not1'>", "a") = SOME "&not1");
      check ("a legacy entity before a semicolon-ending name in text is decoded",
             rawTokens (data, NONE, "&noti;") = chars "\194\172i;");
      check ("empty hex and decimal references are text",
             rawTokens (data, NONE, "&#x &#X ") = chars "&#x &#X ");
      check ("a huge numeric reference is U+FFFD",
             rawTokens (data, NONE, "&#xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF;") = chars "\239\191\189");
      check ("a huge decimal reference is U+FFFD",
             rawTokens (data, NONE, "&#99999999999999999999999999;") = chars "\239\191\189");
      check ("a hex reference leaves no state for a following comment",
             rawTokens (data, NONE, "&#x20AC;<!-- a -->") = [HtmlStream.Characters "\226\130\172", HtmlStream.Comment " a ", HtmlStream.Eof]);
      check ("<!- inside a comment keeps its dash",
             rawTokens (data, NONE, "<!-- <!-test-->") = [HtmlStream.Comment " <!-test", HtmlStream.Eof]);
      check ("NULL in escaped script data is U+FFFD",
             rawTokens (HtmlStream.ScriptDataState, SOME "script", "<!--test\000--><!--test-\000--><!--test--\000-->")
             = chars "<!--test\239\191\189--><!--test-\239\191\189--><!--test--\239\191\189-->");
      check ("NULL in double-escaped script data is U+FFFD",
             rawTokens (HtmlStream.ScriptDataState, SOME "script", "<!--<script>\000--><!--<script>-\000--><!--<script>--\000-->")
             = chars "<!--<script>\239\191\189--><!--<script>-\239\191\189--><!--<script>--\239\191\189-->");
      check ("whitespace before = preserves attribute value",
             attrOf ("<a href = \"foo\">", "href") = SOME "foo");
      check ("whitespace before = with missing value keeps empty attr",
             attrOf ("<a href = >", "href") = SOME "");
      check ("solidus before = commits prior attribute and starts =c",
             rawTokens (data, NONE, "<a b /=c>")
             = [HtmlStream.StartTag {name = "a",
                                     attributes = [{name = "b", value = ""}, {name = "=c", value = ""}],
                                     selfClosing = false},
                HtmlStream.Eof]);
      check ("solidus between attributes commits first attribute",
             rawTokens (data, NONE, "<a foo/bar=1>")
             = [HtmlStream.StartTag {name = "a",
                                     attributes = [{name = "foo", value = ""}, {name = "bar", value = "1"}],
                                     selfClosing = false},
                HtmlStream.Eof]);
      check ("truncated keyword after DOCTYPE name forces quirks",
             rawTokens (data, NONE, "<!DOCTYPE html p>") = [dt (SOME "html", NONE, NONE, true), HtmlStream.Eof]);
      check ("split PUBLIC keyword across whitespace forces quirks",
             rawTokens (data, NONE, "<!DOCTYPE html pub lic \"x\">") = [dt (SOME "html", NONE, NONE, true), HtmlStream.Eof]);
      check ("failed DOCTYPE keyword does not leak tempBuffer into following comment",
             rawTokens (data, NONE, "<!DOCTYPE html px><!--hello-->")
             = [dt (SOME "html", NONE, NONE, true), HtmlStream.Comment "hello", HtmlStream.Eof]);
      let
        val lim = HtmlConfig.defaultLimits
        val smallLim : HtmlConfig.limits = {
          maxInputBytes = #maxInputBytes lim,
          maxElementDepth = #maxElementDepth lim,
          maxNodes = #maxNodes lim,
          maxAttributes = #maxAttributes lim,
          maxTokenBytes = SOME 16,
          maxErrors = #maxErrors lim
        }
        val cfgSmall = HtmlConfig.withLimits smallLim HtmlConfig.default
        val raised =
          (ignore (HtmlStream.fold (fn (_, _, a) => a) () (HtmlStream.fromString cfgSmall "<!DOCTYPE aaaaaaaaaaaaaaaaaaaaaaaa>"));
           false)
          handle HtmlPos.HtmlError e => #code e = "max-token-bytes-exceeded"
      in
        check ("maxTokenBytes applies to DOCTYPE names", raised)
      end
    end

  (* Processing instructions (WHATWG 13.2.5.72 to 13.2.5.76). *)
  fun testProcessingInstructions () =
    let
      val data = HtmlStream.DataState
      fun pi (t, d) = HtmlStream.ProcessingInstruction {target = t, data = d}
      fun toks input = rawTokens (data, NONE, input)
    in
      check ("a target with no data", toks "<?namespace>" = [pi ("namespace", ""), HtmlStream.Eof]);
      check ("data ends at ?>", toks "<?foo bar?>" = [pi ("foo", "bar"), HtmlStream.Eof]);
      check ("data ends at > too", toks "<?foo bar>" = [pi ("foo", "bar"), HtmlStream.Eof]);
      check ("a ? before ?> belongs to the data", toks "<?foo bar??>" = [pi ("foo", "bar?"), HtmlStream.Eof]);
      check ("a lone ? inside the data", toks "<?foo b?c>" = [pi ("foo", "b?c"), HtmlStream.Eof]);
      check ("white space after the target is skipped", toks "<?a \t\n b?>" = [pi ("a", "b"), HtmlStream.Eof]);
      check ("the target ends at ?", toks "<?foo?>" = [pi ("foo", ""), HtmlStream.Eof]);
      check ("the target ends at >", toks "<?foo>" = [pi ("foo", ""), HtmlStream.Eof]);
      check ("an underscore starts a target", toks "<?_a-1 x?>" = [pi ("_a-1", "x"), HtmlStream.Eof]);
      check ("text around a processing instruction",
             toks "a<?t d?>b" = [HtmlStream.Characters "a", pi ("t", "d"), HtmlStream.Characters "b", HtmlStream.Eof]);
      check ("end of input inside the target drops it", toks "<?a" = [HtmlStream.Eof]);
      check ("end of input after <? drops it", toks "<?" = [HtmlStream.Eof]);
      check ("end of input inside the data drops it", toks "<?a b" = [HtmlStream.Eof]);
      check ("end of input after a ? drops it", toks "<?a b?" = [HtmlStream.Eof]);
      check ("xml is a bogus comment", toks "<?xml version=\"1.0\"?>" = [HtmlStream.Comment "?xml version=\"1.0\"?", HtmlStream.Eof]);
      check ("xml-stylesheet in any case is a bogus comment",
             toks "<?XML-Stylesheet href=a?>" = [HtmlStream.Comment "?XML-Stylesheet href=a?", HtmlStream.Eof]);
      check ("xmlfoo is a target", toks "<?xmlfoo a?>" = [pi ("xmlfoo", "a"), HtmlStream.Eof]);
      check ("a digit cannot start a target", toks "<?1a b?>" = [HtmlStream.Comment "?1a b?", HtmlStream.Eof]);
      check ("a space cannot start a target", toks "<? a?>" = [HtmlStream.Comment "? a?", HtmlStream.Eof]);
      check ("a character that cannot be in a target makes a comment", toks "<?a/b>" = [HtmlStream.Comment "?a/b", HtmlStream.Eof]);
      check ("NULL after <? is U+FFFD in the comment", toks "<?\000>" = [HtmlStream.Comment "?\239\191\189", HtmlStream.Eof]);
      check ("non-ASCII data is kept", toks "<?a \195\169?>" = [pi ("a", "\195\169"), HtmlStream.Eof]);
      check ("NULL in the data is U+FFFD", toks "<?foo a\000b?>" = [pi ("foo", "a\239\191\189b"), HtmlStream.Eof]);
      check ("CR, LF and CRLF after the target are one skipped break",
             List.all (fn src => toks src = [pi ("foo", "bar"), HtmlStream.Eof])
                      ["<?foo\rbar?>", "<?foo\r\nbar?>", "<?foo\nbar?>"]);
      check ("a CR in the data is a line feed", toks "<?foo bar\rbaz?>" = [pi ("foo", "bar\nbaz"), HtmlStream.Eof]);
      let
        val cfg = HtmlConfig.default
        val doc = "a<?foo a?b??>x<?bar>y<?xml v?>z<?c\r\nd?>e<?"
        val pull = List.map #1 (List.rev (HtmlStream.fold (fn (t, sp, acc) => (t, sp) :: acc) [] (HtmlStream.fromString cfg doc)))
        fun same sz = pull = List.map #1 (feedInChunks cfg (doc, sz))
      in
        List.app (fn sz => check ("chunks of " ^ Int.toString sz ^ " give the same tokens", same sz)) [1, 2, 3, 5, 7]
      end
    end

  val tests =
    Test.describe "html/tokenizer"
      [Test.it "doctypes" testDoctypes,
       Test.it "tags-and-attributes" testTagsAndAttributes,
       Test.it "character-references" testCharacterReferences,
       Test.it "raw-and-script-states" testRawAndScriptStates,
       Test.it "chunk-equivalence" testChunkEquivalence,
       Test.it "writer" testWriter,
       Test.it "html5lib-regressions" testHtml5libRegressions,
       Test.it "processing-instructions" testProcessingInstructions]
end

structure HtmlTokenizerTestsMain = Main (struct val name = "html/tokenizer" val tests = HtmlTokenizerTests.tests end)
val () = HtmlTokenizerTestsMain.main ()
