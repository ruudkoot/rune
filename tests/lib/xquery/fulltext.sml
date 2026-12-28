(* libraries: test/unit xml xdm xpath xsd uri *)
(* Unit tests for XPath/XQuery Full Text 3.0 positional AllMatches interval
   algebra, UAX #29 tokenization, NFD diacritics stripping, wildcards,
   built-in English Porter2 stemmer, pluggable ft_linguistic callbacks,
   without content, and BM25 relevance scoring (docs/plans/lib/xml-part2.md, M9 / D6). *)
structure XQueryFullTextTests =
struct
  val check = Expect.that

  val ftCfg = XQuery.withFullText true XQuery.defaultConfig

  fun evalBoolCfg (cfg, docOpt, src) =
    let
      val q = XQuery.compile cfg src
      val dc =
        case docOpt of
          NONE => XPath.defaultDynamic
        | SOME n => XPath.withContextItem (Xdm.Node n) XPath.defaultDynamic
    in
      XPathEval.ebv (#value (XQuery.evaluate dc q))
    end

  fun evalStrCfg (cfg, docOpt, src) =
    let
      val q = XQuery.compile cfg src
      val dc =
        case docOpt of
          NONE => XPath.defaultDynamic
        | SOME n => XPath.withContextItem (Xdm.Node n) XPath.defaultDynamic
    in
      XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default) (#value (XQuery.evaluate dc q))
    end

  fun testBooleanAndPositionalAlgebra () =
    let
    in
      check ("basic contains text (case insensitive by default)",
        evalBoolCfg (ftCfg, NONE, "'The Quick Brown Fox' contains text 'quick brown'"));
      check ("ftor and ftand",
        evalBoolCfg (ftCfg, NONE, "'alpha beta gamma' contains text 'alpha' ftand ('delta' ftor 'gamma')"));
      check ("unary ftnot positive and negative",
        evalBoolCfg (ftCfg, NONE, "'alpha beta' contains text 'alpha' ftand ftnot 'gamma'") andalso
        not (evalBoolCfg (ftCfg, NONE, "'alpha beta' contains text 'alpha' ftand ftnot 'beta'")));
      check ("mild not in excludes phrase occurrence while allowing other occurrence",
        evalBoolCfg (ftCfg, NONE, "'Mexico City is in Mexico' contains text 'Mexico' not in 'Mexico City'") andalso
        not (evalBoolCfg (ftCfg, NONE, "'Mexico City' contains text 'Mexico' not in 'Mexico City'")));
      check ("ordered filter enforces token order",
        evalBoolCfg (ftCfg, NONE, "'one two three' contains text 'one' ftand 'three' ordered") andalso
        not (evalBoolCfg (ftCfg, NONE, "'three two one' contains text 'one' ftand 'three' ordered")));
      check ("window N words",
        evalBoolCfg (ftCfg, NONE, "'a b c d e' contains text 'b' ftand 'd' window 3 words") andalso
        not (evalBoolCfg (ftCfg, NONE, "'a b c d e' contains text 'b' ftand 'e' window 3 words")));
      check ("W3C Full Text 3.0 section 4.2.7.2 ftnot inside window",
        not (evalBoolCfg (ftCfg, NONE, "'The quick brown fox' contains text 'quick' ftand 'fox' ftand ftnot 'brown' window 3 words")) andalso
        evalBoolCfg (ftCfg, NONE, "'The quick red fox brown' contains text 'quick' ftand 'fox' ftand ftnot 'brown' window 3 words"));
      check ("distance exactly / at least / at most / from..to words",
        evalBoolCfg (ftCfg, NONE, "'a x y b' contains text 'a' ftand 'b' distance exactly 2 words") andalso
        not (evalBoolCfg (ftCfg, NONE, "'a x y b' contains text 'a' ftand 'b' distance at most 1 words")) andalso
        evalBoolCfg (ftCfg, NONE, "'a x y b' contains text 'a' ftand 'b' distance from 1 to 3 words"));
      check ("same sentence and different sentence",
        evalBoolCfg (ftCfg, NONE, "'First sentence has alpha and beta. Second has gamma.' contains text 'alpha' ftand 'beta' same sentence") andalso
        not (evalBoolCfg (ftCfg, NONE, "'First sentence has alpha. Second has beta.' contains text 'alpha' ftand 'beta' same sentence")) andalso
        evalBoolCfg (ftCfg, NONE, "'First sentence has alpha. Second has beta.' contains text 'alpha' ftand 'beta' different sentence"));
      check ("same paragraph and different paragraph over XML blocks",
        evalBoolCfg (ftCfg, NONE, "<doc><p>alpha beta</p><p>gamma</p></doc> contains text 'alpha' ftand 'beta' same paragraph") andalso
        evalBoolCfg (ftCfg, NONE, "<doc><p>alpha</p><p>gamma</p></doc> contains text 'alpha' ftand 'gamma' different paragraph"));
      check ("at start, at end, entire content",
        evalBoolCfg (ftCfg, NONE, "'hello world today' contains text 'hello' at start") andalso
        not (evalBoolCfg (ftCfg, NONE, "'hello world today' contains text 'world' at start")) andalso
        evalBoolCfg (ftCfg, NONE, "'hello world today' contains text 'today' at end") andalso
        evalBoolCfg (ftCfg, NONE, "'hello world' contains text 'hello world' entire content") andalso
        not (evalBoolCfg (ftCfg, NONE, "'hello world today' contains text 'hello world' entire content")));
      check ("any / all / any word / all words / phrase / occurs times",
        evalBoolCfg (ftCfg, NONE, "'red green blue' contains text ('blue', 'red') all") andalso
        evalBoolCfg (ftCfg, NONE, "'red green blue' contains text 'blue red' all words") andalso
        not (evalBoolCfg (ftCfg, NONE, "'red green blue' contains text 'blue red' phrase")) andalso
        evalBoolCfg (ftCfg, NONE, "'ha ha ha' contains text 'ha' occurs at least 3 times") andalso
        not (evalBoolCfg (ftCfg, NONE, "'ha ha' contains text 'ha' occurs exactly 3 times")));
      check ("without content excludes matching subtree nodes",
        not (evalBoolCfg (ftCfg, NONE, "<p>hello <note>secret</note> world</p> contains text 'secret' without content ./note")) andalso
        evalBoolCfg (ftCfg, NONE, "<p>hello <note>secret</note> world</p> contains text 'hello world' without content ./note"))
    end

  fun testMatchOptionsDiacriticsWildcardsStemming () =
    let
      val stem = #stem XQuery.defaultLinguistic
      (* UTF-8 bytes for e-acute: \195\169, and decomposed e + U+0301: e\204\129 *)
      val cafeComposed = "caf\195\169"
      val cafeDecomposed = "cafe\204\129"
    in
      check ("case sensitive / lowercase / uppercase",
        not (evalBoolCfg (ftCfg, NONE, "'Hello' contains text 'hello' using case sensitive")) andalso
        evalBoolCfg (ftCfg, NONE, "'Hello' contains text 'Hello' using case sensitive") andalso
        evalBoolCfg (ftCfg, NONE, "'hello' contains text 'HELLO' using lowercase") andalso
        not (evalBoolCfg (ftCfg, NONE, "'Hello' contains text 'hello' using lowercase")) andalso
        evalBoolCfg (ftCfg, NONE, "'HELLO' contains text 'hello' using uppercase"));
      check ("NFD diacritics insensitive by default and diacritics sensitive option",
        evalBoolCfg (ftCfg, NONE, "'" ^ cafeComposed ^ "' contains text 'cafe'") andalso
        evalBoolCfg (ftCfg, NONE, "'" ^ cafeDecomposed ^ "' contains text 'cafe'") andalso
        not (evalBoolCfg (ftCfg, NONE, "'" ^ cafeComposed ^ "' contains text 'cafe' using diacritics sensitive")) andalso
        evalBoolCfg (ftCfg, NONE, "'" ^ cafeComposed ^ "' contains text '" ^ cafeDecomposed ^ "' using diacritics sensitive"));
      check ("Full Text 3.0 wildcards (., .?, .*, .+, .{n,m})",
        evalBoolCfg (ftCfg, NONE, "'running' contains text 'run.+' using wildcards") andalso
        evalBoolCfg (ftCfg, NONE, "'color colour' contains text 'colou.?r' using wildcards") andalso
        evalBoolCfg (ftCfg, NONE, "'cart' contains text 'c.{2}t' using wildcards") andalso
        not (evalBoolCfg (ftCfg, NONE, "'cat' contains text 'c.{2}t' using wildcards")) andalso
        evalBoolCfg (ftCfg, NONE, "'cat' contains text 'c.{1,2}t' using wildcards"));
      check ("English Porter2 stemmer vectors",
        stem ("en", "running") = "run" andalso
        stem ("en", "rationalization") = "ration" andalso
        stem ("en", "caresses") = "caress" andalso
        stem ("en", "ponies") = "poni" andalso
        stem ("en", "generalizations") = "general" andalso
        stem ("en", "happily") = "happili" andalso
        stem ("en", "dying") = "die" andalso
        stem ("en", "skies") = "sky" andalso
        stem ("en", "generously") = "generous");
      check ("using stemming matches inflected English forms",
        evalBoolCfg (ftCfg, NONE, "'The runners were running swiftly' contains text 'run' using stemming") andalso
        not (evalBoolCfg (ftCfg, NONE, "'The runners were running swiftly' contains text 'run' using no stemming")));
      check ("using stop words default skips stop words in phrase matching",
        evalBoolCfg (ftCfg, NONE, "'cat on the mat' contains text 'cat in a mat' using stop words default"))
    end

  fun testPluggableLinguisticAndBm25Scoring () =
    let
      val customLing : XQuery.ft_linguistic = {
        stem = #stem XQuery.defaultLinguistic,
        thesaurus = fn (uri, phrase) =>
          if uri = "urn:syn" andalso phrase = "fast" then ["quick", "rapid"]
          else [],
        stopWords = fn _ => ["xx"]
      }
      val customCfg = XQuery.withLinguistic customLing ftCfg

      val doc = Xdm.fromDocument (Xml.parse
        ("<docs>" ^
         "  <d id=\"d1\">xml</d>" ^
         "  <d id=\"d2\">xml xml xml xml</d>" ^
         "  <d id=\"d3\">xml and many other filler words that dilute term frequency significantly in this long document</d>" ^
         "  <d id=\"d4\">unrelated text about cooking</d>" ^
         "</docs>"))

      val qRank =
        "string-join(for $d score $s in /docs/d[. contains text 'xml'] order by $s descending return string($d/@id), ',')"

      val qScoreBounds =
        "every $s in (for $d score $s in /docs/d[. contains text 'xml'] return $s) satisfies ($s > 0.0 and $s <= 1.0)"
    in
      check ("custom thesaurus callback expands synonyms",
        evalBoolCfg (customCfg, NONE, "'rapid fox' contains text 'fast' using thesaurus at 'urn:syn'"));
      check ("BM25 relevance scoring ranks dense matches above sparse and long docs",
        evalStrCfg (ftCfg, SOME doc, qRank) = "d2,d1,d3");
      check ("all BM25 scores lie strictly in (0.0, 1.0]",
        evalBoolCfg (ftCfg, SOME doc, qScoreBounds))
    end

  fun expectError (label, cfg, src, expectedCode) =
    let
      val got =
        (ignore (XQuery.evaluate XPath.defaultDynamic (XQuery.compile cfg src)); NONE)
        handle XQuery.XQueryError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (expected " ^ expectedCode ^ ", got " ^ Option.getOpt (got, "OK") ^ ")",
        got = SOME expectedCode)
    end

  fun testFullTextHardeningAndEdgeCases () =
    let
      val manyA = String.concatWith " " (List.tabulate (12, fn _ => "a"))
      val qBomb = "'" ^ manyA ^ "' contains text 'a' ftand 'a' ftand 'a' ftand 'a' ftand 'a'"
    in
      expectError ("empty wildcard quantifier .{} raises FTDY0020",
        ftCfg, "'abc' contains text 'a.{}b' using wildcards", "FTDY0020");
      expectError ("inverted wildcard quantifier .{5,2} raises FTDY0020",
        ftCfg, "'abc' contains text 'a.{5,2}b' using wildcards", "FTDY0020");
      expectError ("trailing lone backslash in wildcard raises FTDY0020",
        ftCfg, "'abc' contains text 'abc\\' using wildcards", "FTDY0020");
      expectError ("oversized wildcard quantifier .{1,9999999} raises FTDY0020",
        ftCfg, "'abc' contains text 'a.{1,9999999}b' using wildcards", "FTDY0020");
      check ("huge window size with ftnot completes cleanly in O(|E|^2)",
        evalBoolCfg (ftCfg, NONE, "'alpha beta gamma' contains text 'alpha' ftand 'gamma' ftand ftnot 'delta' window 1000000000 words") andalso
        not (evalBoolCfg (ftCfg, NONE, "'alpha beta gamma' contains text 'alpha' ftand 'gamma' ftand ftnot 'beta' window 1000000000 words")));
      expectError ("exponential AllMatches ftand bomb hits cap (FOER0000)",
        ftCfg, qBomb, "FOER0000");
      check ("FTDistance sentences measures sentence difference (0 = same, 1 = adjacent, 2 = one between)",
        evalBoolCfg (ftCfg, NONE, "'Alpha beta. Gamma. Delta.' contains text 'alpha' ftand 'beta' distance exactly 0 sentences") andalso
        evalBoolCfg (ftCfg, NONE, "'Alpha beta. Gamma. Delta.' contains text 'alpha' ftand 'gamma' distance exactly 1 sentences") andalso
        evalBoolCfg (ftCfg, NONE, "'Alpha beta. Gamma. Delta.' contains text 'alpha' ftand 'delta' distance exactly 2 sentences") andalso
        not (evalBoolCfg (ftCfg, NONE, "'Alpha beta. Gamma. Delta.' contains text 'alpha' ftand 'delta' distance exactly 1 sentences")));
      check ("excludes respected in at start, at end, and entire content",
        evalBoolCfg (ftCfg, NONE, "'hello world' contains text ftnot 'world' at start") andalso
        not (evalBoolCfg (ftCfg, NONE, "'hello world' contains text ftnot 'hello' at start")) andalso
        evalBoolCfg (ftCfg, NONE, "'hello world' contains text ftnot 'hello' at end") andalso
        not (evalBoolCfg (ftCfg, NONE, "'hello world' contains text ftnot 'world' at end")) andalso
        evalBoolCfg (ftCfg, NONE, "'hello world' contains text ftnot 'hello' entire content") andalso
        not (evalBoolCfg (ftCfg, NONE, "'hello' contains text ftnot 'hello' entire content")))
    end

  val tests =
    Test.describe "xquery/fulltext"
      [Test.it "boolean-and-positional-algebra" testBooleanAndPositionalAlgebra,
       Test.it "match-options-diacritics-wildcards-porter2" testMatchOptionsDiacriticsWildcardsStemming,
       Test.it "pluggable-linguistic-and-bm25-scoring" testPluggableLinguisticAndBm25Scoring,
       Test.it "fulltext-hardening-and-edge-cases" testFullTextHardeningAndEdgeCases]
end

structure XQueryFullTextTestsMain = Main (struct val name = "xquery/fulltext" val tests = XQueryFullTextTests.tests end)
val () = XQueryFullTextTestsMain.main ()
