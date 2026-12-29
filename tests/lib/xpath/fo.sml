(* libraries: test/unit xml xdm uri json *)
(* Unit tests for Functions and Operators 3.1: fn:, math:, xs: constructors,
   collations, dates/times/durations, regex, URI/doc sandboxing, serialization,
   extension hooks and resource limits (docs/plans/lib/xml-part2.md, M6). *)
structure XPathFoTests =
struct
  val check = Expect.that

  fun parseDoc s = Xdm.fromDocument (Xml.parse s)
  val emptyDoc = parseDoc "<r/>"

  fun evalS expr = XPath.evalString emptyDoc expr
  fun evalB expr = XPath.evalBool emptyDoc expr

  fun expectError (label, codeExpected, f) =
    let
      val got =
        (ignore (f ()); NONE)
        handle XPath.XPathError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (expected " ^ codeExpected ^ ", got " ^ Option.getOpt (got, "OK") ^ ")",
        got = SOME codeExpected)
    end

  fun testNumericAndMath () =
    (
      check ("abs/ceiling/floor",
        evalS "string(abs(-7))" = "7" andalso
        evalS "string(ceiling(-2.1))" = "-2" andalso
        evalS "string(floor(-2.1))" = "-3");
      check ("round half toward +inf vs round-half-to-even (incl. -0.0 and huge precision)",
        evalS "string(round(2.5))" = "3" andalso
        evalS "string(round(-2.5))" = "-2" andalso
        evalS "string(round(-0.5e0))" = "-0" andalso
        evalS "string(round-half-to-even(-0.5e0))" = "-0" andalso
        evalS "string(ceiling(-0.5e0))" = "-0" andalso
        evalS "string(floor(-0.0e0))" = "-0" andalso
        evalS "string(abs(-0.0e0))" = "0" andalso
        evalS "string(round-half-to-even(2.5))" = "2" andalso
        evalS "string(round-half-to-even(3.5))" = "4" andalso
        evalS "string(round(1234.567, 2))" = "1234.57" andalso
        evalS "string(round(1234, -2))" = "1200" andalso
        evalB "round(1.5, 100000000000000000000) eq 1.5 and round(1.5, -100000000000000000000) eq 0");
      check ("IEEE 754 arithmetic, exact float mod, idiv truncation, NaN & -0.0 semantics",
        evalB "((-7) idiv 2 eq -3) and ((-7) mod 2 eq -1) and (7 idiv (-2) eq -3) and (7 mod (-2) eq 1)" andalso
        evalB "(1e0 idiv xs:double('INF') eq 0) and (1.0e0 div 0.0e0 eq xs:double('INF')) and (string(0.0e0 div 0.0e0) eq 'NaN')" andalso
        evalB "(1e100 mod 3.0e0 eq 1.0e0) and (0.7e0 mod 0.1e0 gt 0.0e0) and ((-7.0e0) mod 2.0e0 eq -1.0e0)" andalso
        evalB "(1e308 mod 1e-10 lt 1e-10) and (1e308 mod 1e-10 ge 0.0e0)" andalso
        evalB "(xs:double('NaN') != xs:double('NaN')) and (xs:double('NaN') ne xs:double('NaN')) and not(xs:double('NaN') = xs:double('NaN')) and not(xs:double('NaN') eq xs:double('NaN'))" andalso
        evalB "(xs:double('-0.0') eq xs:double('0.0')) and not(boolean(xs:double('-0.0'))) and not(boolean(xs:double('NaN')))");
      expectError ("integer div by 0 raises FOAR0001", "FOAR0001",
        fn () => XPath.eval emptyDoc "1 div 0");
      check ("format-number & format-integer (incl. Infinity prefix/suffix)",
        evalS "format-number(1234567.89, '#,##0.00')" = "1,234,567.89" andalso
        evalS "format-number(-0.45, '0%;(0%)')" = "(45%)" andalso
        evalS "format-number(xs:double('INF'), '$#,##0')" = "$Infinity" andalso
        evalS "format-number(xs:double('-INF'), '$#,##0;($#,##0)')" = "($Infinity)" andalso
        evalS "format-integer(42, 'I')" = "XLII" andalso
        evalS "format-integer(7, '000')" = "007");
      expectError ("format-number validates picture even on NaN (FODF1310)", "FODF1310",
        fn () => evalS "format-number(xs:double('NaN'), '0;0;0')");
      expectError ("format-number rejects '#' after '0' in int part (FODF1310)", "FODF1310",
        fn () => evalS "format-number((), '0#')");
      expectError ("format-number rejects '0' after '#' in frac part (FODF1310)", "FODF1310",
        fn () => evalS "format-number(1, '0.#0')");
      expectError ("format-number rejects multiple '.' (FODF1310)", "FODF1310",
        fn () => evalS "format-number(1, '0.0.0')");
      check ("random-number-generator deterministic with seed + next + permute",
        evalB ("let $g1 := random-number-generator('seed-1'), " ^
               "    $g2 := random-number-generator('seed-1'), " ^
               "    $n1 := $g1?number, $n2 := $g2?number, " ^
               "    $next1 := $g1?next()?number, " ^
               "    $p := $g1?permute(1 to 5) " ^
               "return ($n1 eq $n2) and ($n1 ge 0) and ($n1 lt 1) and ($next1 ne $n1) and (count($p) eq 5) and (sum($p) eq 15)"));
      check ("math: functions and IEEE 754 edge cases",
        evalB "abs(math:pi() - 3.141592653589793) < 1e-12" andalso
        evalB "abs(math:sin(math:pi() div 2) - 1.0) < 1e-12" andalso
        evalB "abs(math:cos(0) - 1.0) < 1e-12" andalso
        evalB "abs(math:exp(0) - 1.0) < 1e-12 and abs(math:exp10(3) - 1000.0) < 1e-9" andalso
        evalB "abs(math:log(math:exp(2)) - 2.0) < 1e-12 and (math:log10(1000) eq 3.0e0)" andalso
        evalB "math:sqrt(9) eq 3.0e0 and math:pow(2, 10) eq 1024.0e0" andalso
        evalB "math:pow(xs:double('NaN'), 0) eq 1.0e0 and math:pow(1.0e0, xs:double('NaN')) eq 1.0e0" andalso
        evalB "abs(math:atan2(1, 1) - (math:pi() div 4)) < 1e-12" andalso
        evalB "abs(math:asin(0.5) - (math:pi() div 6)) < 1e-12" andalso
        evalB "abs(math:acos(0.5) - (math:pi() div 3)) < 1e-12" andalso
        evalB "abs(math:tan(0)) < 1e-12 and abs(math:atan(1) - (math:pi() div 4)) < 1e-12")
    )

  fun testStringsRegexAndCollations () =
    (
      check ("codepoints-to-string & string-to-codepoints (incl. untypedAtomic)",
        evalS "codepoints-to-string((72, 105, 8364))" = "Hi\226\130\172" andalso
        evalS "codepoints-to-string(xs:untypedAtomic('65'))" = "A" andalso
        evalS "string-join(string-to-codepoints('Hi') ! string(.), ',')" = "72,105");
      check ("string-length & substring on UTF-8 codepoints and IEEE 754 NaN/INF edge cases",
        evalS "string(string-length('caf\195\169'))" = "4" andalso
        evalS "substring('caf\195\169', 2, 3)" = "af\195\169" andalso
        evalS "substring('12345', 1.5, 2.6)" = "234" andalso
        evalS "substring('12345', -2, 5)" = "12" andalso
        evalS "substring('abc', 1e0 div 0e0, -1e0 div 0e0)" = "" andalso
        evalS "substring('abc', -1e0 div 0e0, 1e0 div 0e0)" = "" andalso
        evalS "substring('abc', -1e0 div 0e0, 5)" = "" andalso
        evalS "substring('abc', -1e0 div 0e0)" = "abc" andalso
        evalS "substring('abc', 1, 1e0 div 0e0)" = "abc" andalso
        evalS "substring('abc', -0.5, 2)" = "a");
      expectError ("substring validates 3rd arg type even when start is +INF", "XPTY0004",
        fn () => evalS "substring('abc', 1e0 div 0e0, 'bad')");
      expectError ("string-join 2nd arg requires xs:string (not empty seq)", "XPTY0004",
        fn () => evalS "string-join(('a', 'b'), ())");
      check ("concat, string-join, normalize-space, upper/lower, translate",
        evalS "concat('a', 1, 'b', 2)" = "a1b2" andalso
        evalS "string-join(('a', 'b', 'c'))" = "abc" andalso
        evalS "string-join(('a', 'b', 'c'), '-')" = "a-b-c" andalso
        evalS "normalize-space('  hello \t\n  world  ')" = "hello world" andalso
        evalS "upper-case('stra\195\159e')" = "STRASSE" andalso
        evalS "lower-case('AbC')" = "abc" andalso
        evalS "translate('bar', 'abc', 'ABC')" = "BAr" andalso
        evalS "translate('--aaa--', 'abc-', 'ABC')" = "AAA");
      check ("normalize-unicode NFC/NFD/NFKC/NFKD",
        evalS "normalize-unicode('e\204\129', 'NFC')" = "\195\169" andalso
        evalS "normalize-unicode('\195\169', 'NFD')" = "e\204\129" andalso
        evalS "normalize-unicode('\239\172\129', 'NFKC')" = "fi" andalso
        evalS "normalize-unicode('\195\169', 'NFKD')" = "e\204\129");
      check ("contains, starts-with, ends-with, substring-before/after, contains-token",
        evalB "contains('tattoo', 'tat') and starts-with('tattoo', 'tat') and ends-with('tattoo', 'too')" andalso
        evalS "substring-before('2026-12-07', '-')" = "2026" andalso
        evalS "substring-after('2026-12-07', '-')" = "12-07" andalso
        evalB "contains-token('red green blue', 'green') and not(contains-token('red green', 'ree'))");
      check ("URI encoding functions",
        evalS "encode-for-uri('a/b c?d=1')" = "a%2Fb%20c%3Fd%3D1" andalso
        evalS "iri-to-uri('http://example.org/caf\195\169')" = "http://example.org/caf%C3%A9" andalso
        evalS "escape-html-uri('http://example.org/a b/\195\169')" = "http://example.org/a b/%C3%A9");
      check ("regex matches, replace, tokenize (1-arg & 2-arg), analyze-string (incl. nested groups & offsets)",
        evalB "matches('Hello', 'hello', 'i')" andalso
        evalS "replace('a=1 b=22', '(\\w+)=(\\d+)', '$2:$1')" = "1:a 22:b" andalso
        evalS "string-join(tokenize('  one  two\tthree '), '|')" = "one|two|three" andalso
        evalS "string-join(tokenize('a, b,c', ',\\s*'), '|')" = "a|b|c" andalso
        evalS "string(count(analyze-string('x12y34z', '(\\d+)')/*:match))" = "2" andalso
        evalS "string(analyze-string('x12y', '(\\d+)')/*:match/*:group[@nr='1'])" = "12" andalso
        evalS "string(analyze-string('12-34', '((\\d+)-(\\d+))')/*:match/*:group[@nr='1']/*:group[@nr='2'])" = "12" andalso
        evalS "string(analyze-string('12-34', '((\\d+)-(\\d+))')/*:match/*:group[@nr='1']/*:group[@nr='3'])" = "34" andalso
        evalS "string(count(analyze-string('ac', '(a)(b?)(c)')/*:match/*:group))" = "3" andalso
        evalS "serialize(analyze-string('aa', 'a(a)')/*:match, map{'omit-xml-declaration':true()})" =
          "<match xmlns=\"http://www.w3.org/2005/xpath-functions\">a<group nr=\"1\">a</group></match>");
      expectError ("replace zero-length pattern raises FORX0003", "FORX0003",
        fn () => evalS "replace('abc', 'a*', 'X')");
      check ("HTML ASCII CI & UCA primary/secondary/tertiary collations & collation-key consistency",
        evalB ("compare('Hello', 'hello', 'http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive') eq 0") andalso
        evalB ("compare('caf\195\169', 'CAFE', 'http://www.w3.org/2013/collation/UCA?strength=primary') eq 0") andalso
        evalB ("compare('caf\195\169', 'cafe', 'http://www.w3.org/2013/collation/UCA?strength=secondary') ne 0") andalso
        evalB ("collation-key('caf\195\169', 'http://www.w3.org/2013/collation/UCA?strength=primary') eq collation-key('CAFE', 'http://www.w3.org/2013/collation/UCA?strength=primary')") andalso
        evalB ("collation-key('caf\195\169', 'http://www.w3.org/2013/collation/UCA') ne collation-key('cafe', 'http://www.w3.org/2013/collation/UCA')") andalso
        evalB ("(compare('a', 'A', 'http://www.w3.org/2013/collation/UCA') lt 0) eq (collation-key('a', 'http://www.w3.org/2013/collation/UCA') lt collation-key('A', 'http://www.w3.org/2013/collation/UCA'))") andalso
        evalB ("contains('Hello World', 'world', 'http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive')"))
    )

  fun testDatesTimesDurationsAndQNames () =
    let
      val doc = parseDoc "<r xmlns:ex=\"urn:ex\" xml:lang=\"en-US\"><ex:child/></r>"
    in
      check ("date/time component extractors & dateTime()",
        evalB "year-from-dateTime(xs:dateTime('2026-12-07T10:30:45Z')) eq 2026" andalso
        evalB "month-from-date(xs:date('2026-12-07')) eq 12 and day-from-date(xs:date('2026-12-07')) eq 7" andalso
        evalB "hours-from-time(xs:time('14:25:30')) eq 14 and minutes-from-time(xs:time('14:25:30')) eq 25" andalso
        evalS "string(dateTime(xs:date('2026-12-07'), xs:time('09:15:00Z')))" = "2026-12-07T09:15:00Z");
      check ("duration extractors & arithmetic",
        evalB "years-from-duration(xs:yearMonthDuration('P2Y5M')) eq 2 and months-from-duration(xs:yearMonthDuration('P2Y5M')) eq 5" andalso
        evalB "days-from-duration(xs:dayTimeDuration('P3DT4H5M6S')) eq 3 and hours-from-duration(xs:dayTimeDuration('P3DT4H5M6S')) eq 4" andalso
        evalB "(xs:date('2026-12-10') - xs:date('2026-12-07')) eq xs:dayTimeDuration('P3D')" andalso
        evalB "(xs:date('2026-01-31') + xs:yearMonthDuration('P1M')) eq xs:date('2026-02-28')");
      check ("adjust-dateTime-to-timezone",
        evalS "string(adjust-dateTime-to-timezone(xs:dateTime('2026-12-07T10:00:00Z'), xs:dayTimeDuration('-PT5H')))" = "2026-12-07T05:00:00-05:00" andalso
        evalS "string(adjust-dateTime-to-timezone(xs:dateTime('2026-12-07T10:00:00Z'), ()))" = "2026-12-07T10:00:00");
      check ("format-dateTime / format-date / parse-ietf-date (incl. 4-digit 0050, 2-digit year, tz comment)",
        evalS "format-date(xs:date('2026-12-07'), '[Y0001]-[M01]-[D01] ([MNn], [FNn])')" = "2026-12-07 (December, Monday)" andalso
        evalS "string(parse-ietf-date('Mon, 07 Dec 2026 10:30:00 GMT'))" = "2026-12-07T10:30:00Z" andalso
        evalS "string(parse-ietf-date('Mon, 07 Dec 0050 10:30:00 GMT'))" = "0050-12-07T10:30:00Z" andalso
        evalS "string(parse-ietf-date('Mon, 07 Dec 95 10:30:00 -0500 (EST)'))" = "1995-12-07T10:30:00-05:00");
      expectError ("parse-ietf-date rejects trailing junk in day", "FORG0010",
        fn () => evalS "string(parse-ietf-date('Mon, 07x Dec 2026 10:30:00 GMT'))");
      expectError ("parse-ietf-date rejects invalid tz minutes +0599", "FORG0010",
        fn () => evalS "string(parse-ietf-date('Mon, 07 Dec 2026 10:30:00 +0599'))");
      expectError ("parse-ietf-date rejects overflowing day without uncaught Overflow", "FORG0010",
        fn () => evalS "string(parse-ietf-date('Mon, 9999999999999999999999 Dec 2026 10:30:00 GMT'))");
      check ("untypedAtomic coercion in date/time/duration functions",
        evalB "year-from-date(xs:untypedAtomic('2026-12-07')) eq 2026 and days-from-duration(xs:untypedAtomic('P3D')) eq 3");
      expectError ("adjust-dateTime-to-timezone rejects xs:yearMonthDuration", "XPTY0004",
        fn () => XPath.eval emptyDoc "adjust-dateTime-to-timezone(xs:dateTime('2026-12-07T10:00:00Z'), xs:yearMonthDuration('P0M'))");
      expectError ("date + general xs:duration raises XPTY0004", "XPTY0004",
        fn () => XPath.eval emptyDoc "xs:date('2026-12-07') + xs:duration('P1D')");
      check ("QName & node functions (lang, path, has-children, innermost, outermost)",
        XPath.evalBool doc "lang('en', /r/*:child) and not(lang('fr', /r/*:child))" andalso
        XPath.evalString doc "path(/r/*:child)" = "/Q{}r[1]/Q{urn:ex}child[1]" andalso
        XPath.evalBool doc "has-children(/r) and not(has-children(/r/*:child))" andalso
        XPath.evalString doc "local-name-from-QName(resolve-QName('ex:foo', /r))" = "foo" andalso
        XPath.evalString doc "string(namespace-uri-for-prefix('ex', /r))" = "urn:ex" andalso
        XPath.evalString doc "local-name(outermost((/r, /r/*:child)))" = "r" andalso
        XPath.evalString doc "local-name(innermost((/r, /r/*:child)))" = "child")
    end

  fun testSequencesAggregatesAndXml () =
    let
      val doc = parseDoc "<r><n>10</n><n>20</n><n>30</n></r>"
    in
      check ("sequence manipulation functions (incl. arbitrary IntInf positions)",
        evalS "string-join(reverse((1, 2, 3)) ! string(.), ',')" = "3,2,1" andalso
        evalS "string-join(insert-before((1, 3), 2, 2) ! string(.), ',')" = "1,2,3" andalso
        evalS "string-join(insert-before((1, 2), 99999999999999999999999, 3) ! string(.), ',')" = "1,2,3" andalso
        evalS "string-join(remove((1, 2, 3), 2) ! string(.), ',')" = "1,3" andalso
        evalS "string-join(remove((1, 2), 99999999999999999999999) ! string(.), ',')" = "1,2" andalso
        evalS "string-join(subsequence((10, 20, 30, 40), 2, 2) ! string(.), ',')" = "20,30" andalso
        evalS "string(head((9, 8, 7)))" = "9" andalso
        evalS "string-join(tail((9, 8, 7)) ! string(.), ',')" = "8,7");
      check ("cardinality checks",
        evalS "string(exactly-one(5))" = "5" andalso
        evalB "empty(zero-or-one(())) and count(one-or-more((1, 2))) eq 2");
      expectError ("exactly-one on 2 items raises FORG0005", "FORG0005",
        fn () => evalS "string(exactly-one((1, 2)))");
      check ("distinct-values, index-of, deep-equal, count, sum, avg, min, max (incl. NaN & O(n))",
        evalS "string-join(distinct-values(('a', 'b', 'a', 'c')), ',')" = "a,b,c" andalso
        evalB "count(distinct-values((xs:double('NaN'), xs:float('NaN'), 1, 1.0, 'a', xs:untypedAtomic('a')))) eq 3" andalso
        evalB "count(distinct-values(1 to 5000)) eq 5000" andalso
        evalS "string-join(index-of((10, 20, 10, 30), 10) ! string(.), ',')" = "1,3" andalso
        evalB "deep-equal((1, 'a', true()), (1.0, 'a', true())) and deep-equal(xs:double('NaN'), xs:double('NaN')) and not(deep-equal((1, 2), (1, 3)))" andalso
        evalS "string(min((xs:double('NaN'), 5)))" = "NaN" andalso
        XPath.evalString doc "string(sum(/r/n))" = "60" andalso
        XPath.evalString doc "string(avg(/r/n))" = "20" andalso
        XPath.evalString doc "string(min(/r/n))" = "10" andalso
        XPath.evalString doc "string(max(/r/n))" = "30");
      expectError ("sum on singleton string raises FORG0006", "FORG0006",
        fn () => XPath.eval emptyDoc "sum('hello')");
      expectError ("min mixing NaN and string raises FORG0006", "FORG0006",
        fn () => XPath.eval emptyDoc "min((xs:double('NaN'), 'hello'))");
      expectError ("min on unordered singleton xs:QName raises XPTY0004", "XPTY0004",
        fn () => XPath.eval emptyDoc "min(xs:QName('fn:a'))");
      check ("parse-xml, parse-xml-fragment, serialize",
        evalS "string(parse-xml('<a><b>hi</b></a>')/a/b)" = "hi" andalso
        evalS "string(count(parse-xml-fragment('<a/><b/>')/*))" = "2" andalso
        evalS "serialize(parse-xml('<a/>'), map { 'omit-xml-declaration' : true() })" = "<a/>" andalso
        evalS "serialize((1, 2, 3), map { 'method' : 'text', 'item-separator' : '-' })" = "1-2-3");
      check ("xs: constructors",
        evalB "(xs:integer('42') eq 42) and (xs:boolean('1') eq true()) and (xs:hexBinary('0aFf') eq xs:hexBinary('0AFF')) and (xs:unsignedByte('255') instance of xs:unsignedByte)")
    end

  fun testHooksSandboxingAndLimits () =
    let
      val base = Uri.parse (Uri.Rfc3986, "http://example.org/dir/a.xml")
      val sc =
        XPath.withNamespace ("my", "urn:my")
          (XPath.withBaseUri base XPath.defaultStatic)
      val extDoc = parseDoc "<ext><val>loaded</val></ext>"
      val resolver : XPath.resource_resolver = {
        loadDoc = fn u => if Uri.toString u = "http://example.org/dir/other.xml" then SOME extDoc else NONE,
        loadText = fn (u, _) => if Uri.toString u = "http://example.org/dir/note.txt" then SOME "line1\nline2\n" else NONE,
        loadCollection = fn _ => SOME (Xdm.singleton (Xdm.Node extDoc))
      }
      val customQ = {uri = SOME "urn:my", localName = "double", prefix = SOME "my"}
      val currentQ = {uri = SOME "http://www.w3.org/2005/xpath-functions", localName = "current", prefix = SOME "fn"}
      val evenQ = {uri = SOME "urn:my", localName = "evenInt", prefix = SOME "my"}
      val dc0 = XPath.withContextItem (Xdm.Node emptyDoc) XPath.defaultDynamic
      val dc1 = XPath.withCurrentItem (Xdm.Node extDoc) dc0
      val dc2 = XPath.withResolver resolver dc1
      val dc3 = XPath.withCustomFunction (customQ, 1, fn (_, [s]) =>
               let val n = case XPathEval.atomize s of [{value = XdmAtomic.AInteger iv, ...}] => iv | _ => IntInf.fromInt 0
               in Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Integer, XdmAtomic.AInteger (IntInf.* (n, IntInf.fromInt 2))))) end
             | _ => Xdm.empty) dc2
      val dc4 = XPath.withCustomFunction (currentQ, 0, fn (c, _) =>
               case XPath.currentItemOf c of SOME it => Xdm.singleton it | NONE => Xdm.empty) dc3
      val dc5 = XPath.withTransformHook (fn m =>
               Xdm.mapPut (Xdm.mapEmpty, XdmAtomic.parseLexical (XdmAtomic.String, "output"),
                 Option.getOpt (Xdm.mapGet (m, XdmAtomic.parseLexical (XdmAtomic.String, "input")), Xdm.empty))) dc4
      val dc = XPath.withTypeCheckHook (fn (q, a) =>
               XmlName.equalExpanded (q, evenQ) andalso
               (case #value a of XdmAtomic.AInteger iv => IntInf.rem (iv, IntInf.fromInt 2) = IntInf.fromInt 0 | _ => false)) dc5
      fun runSc expr =
        XPathEval.stringValueOfItem (valOf (Xdm.head (XPath.evaluate dc (XPath.compile sc expr))))
    in
      expectError ("default Deny resolver blocks fn:doc()", "FODC0002",
        fn () => XPath.eval emptyDoc "doc('http://example.org/x.xml')");
      check ("doc-available false under default Deny",
        not (XPath.evalBool emptyDoc "doc-available('http://example.org/x.xml')"));
      check ("resolver loads relative doc, unparsed-text-lines, collection",
        runSc "string(doc('other.xml')/ext/val)" = "loaded" andalso
        runSc "string-join(unparsed-text-lines('note.txt'), '|')" = "line1|line2" andalso
        runSc "string(collection()/ext/val)" = "loaded" andalso
        runSc "string(resolve-uri('../b.xml'))" = "http://example.org/b.xml");
      check ("withCustomFunction and XSLT fn:current() hook",
        runSc "string(my:double(21))" = "42" andalso
        runSc "string(current()/ext/val)" = "loaded");
      check ("withTransformHook invoked by fn:transform()",
        runSc "string(transform(map { 'input' : 'ok' })?output)" = "ok");
      check ("withTypeCheckHook invoked by instance of and cast as",
        XPathEval.ebv (XPath.evaluate dc (XPath.compile sc "(4 instance of my:evenInt) and not(5 instance of my:evenInt)")) andalso
        XPathEval.ebv (XPath.evaluate dc (XPath.compile sc "(6 cast as my:evenInt) eq 6")));
      expectError ("maxSteps limit stops runaway range/loop", "FOER0000",
        fn () =>
          let val dcLim = XPath.withLimits {maxSteps = SOME 50, maxCallDepth = SOME 64, maxRegexSteps = SOME 1000} XPath.defaultDynamic
          in XPath.evaluate dcLim (XPath.compile XPath.defaultStatic "count(1 to 1000)") end);
      expectError ("huge range 1 to 1000000000 rejected in O(1) without OOM", "FOER0000",
        fn () => XPath.eval emptyDoc "1 to 1000000000");
      expectError ("string-doubling OOM bomb stopped by maxSteps work budget", "FOER0000",
        fn () =>
          let val dcLim = XPath.withLimits {maxSteps = SOME 50000, maxCallDepth = SOME 64, maxRegexSteps = SOME 1000} XPath.defaultDynamic
          in XPath.evaluate dcLim (XPath.compile XPath.defaultStatic "fold-left(1 to 25, 'a', function($a, $b) { $a || $a })") end);
      expectError ("fn:replace expansion bomb stopped by maxSteps work budget", "FOER0000",
        fn () =>
          let val dcLim = XPath.withLimits {maxSteps = SOME 50000, maxCallDepth = SOME 64, maxRegexSteps = SOME 10000} XPath.defaultDynamic
          in XPath.evaluate dcLim (XPath.compile XPath.defaultStatic "let $s := string-join((1 to 500) ! 'x', '') return replace($s, 'x', $s)") end);
      expectError ("cartesian general comparison stopped by maxSteps", "FOER0000",
        fn () =>
          let val dcLim = XPath.withLimits {maxSteps = SOME 5000, maxCallDepth = SOME 64, maxRegexSteps = SOME 1000} XPath.defaultDynamic
          in XPath.evaluate dcLim (XPath.compile XPath.defaultStatic "(1 to 500) = (501 to 1000)") end);
      expectError ("cartesian for-expression stopped by maxSteps", "FOER0000",
        fn () =>
          let val dcLim = XPath.withLimits {maxSteps = SOME 2000, maxCallDepth = SOME 64, maxRegexSteps = SOME 1000} XPath.defaultDynamic
          in XPath.evaluate dcLim (XPath.compile XPath.defaultStatic "for $a in 1 to 100, $b in 1 to 100 return 1") end);
      expectError ("cartesian simple-map stopped by maxSteps", "FOER0000",
        fn () =>
          let val dcLim = XPath.withLimits {maxSteps = SOME 2000, maxCallDepth = SOME 64, maxRegexSteps = SOME 1000} XPath.defaultDynamic
          in XPath.evaluate dcLim (XPath.compile XPath.defaultStatic "(1 to 100) ! (1 to 100)") end)
    end

  fun testSharedXPathEvalExports () =
    let
      fun iSeq s = Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, s)))
      val sumSeq = XPathEval.evalArith XPath.defaultDynamic ("+", iSeq "19", iSeq "23")
      val negSeq = XPathEval.evalUnary ("-", iSeq "7")
      val doc = parseDoc "<r><a/><b/><c/></r>"
      val aSeq = XPath.eval doc "/r/a"
      val bSeq = XPath.eval doc "/r/b"
      val cSeq = XPath.eval doc "/r/c"
      val uSeq = XPathEval.combineNodes ("union", cSeq, aSeq)
      val iNodeSeq = XPathEval.combineNodes ("intersect", Xdm.append (aSeq, bSeq), Xdm.append (bSeq, cSeq))
      val eNodeSeq = XPathEval.combineNodes ("except", XPath.eval doc "/r/*", bSeq)
      val parts = XPathEval.parseValueTemplate "hi {map{'k': 'v'}?k (: comment {ignored} :)} {{ok}}"
      val jSeq = XPathEval.jsonToXdm (Json.Object [("n", Json.Number "42"), ("b", Json.Bool true), ("z", Json.Null)])
    in
      check ("XPathEval.evalArith",
        XPathEval.stringValueOfItem (valOf (Xdm.head sumSeq)) = "42");
      check ("XPathEval.evalUnary",
        XPathEval.stringValueOfItem (valOf (Xdm.head negSeq)) = "-7");
      check ("XPathEval.combineNodes union/intersect/except",
        List.map (fn Xdm.Node n => #localName (valOf (Xdm.nodeName n)) | _ => "") (Xdm.toList uSeq) = ["a", "c"] andalso
        List.map (fn Xdm.Node n => #localName (valOf (Xdm.nodeName n)) | _ => "") (Xdm.toList iNodeSeq) = ["b"] andalso
        List.map (fn Xdm.Node n => #localName (valOf (Xdm.nodeName n)) | _ => "") (Xdm.toList eNodeSeq) = ["a", "c"]);
      check ("XPathEval.parseValueTemplate nested braces, comments, escapes",
        parts = [XPathEval.TemplateLit "hi ",
                 XPathEval.TemplateExpr "map{'k': 'v'}?k (: comment {ignored} :)",
                 XPathEval.TemplateLit " {ok}"]);
      expectError ("XPathEval.parseValueTemplate unmatched '}'", "XPST0003",
        fn () => XPathEval.parseValueTemplate "bad}text");
      check ("XPathEval.jsonToXdm converts object/number/bool/null",
        case Xdm.head jSeq of
          SOME (Xdm.Map m) =>
            Xdm.mapSize m = 3 andalso
            Xdm.isEmpty (valOf (Xdm.mapGet (m, XdmAtomic.parseLexical (XdmAtomic.String, "z"))))
        | _ => false)
    end

  val tests =
    Test.describe "xpath/fo"
      [Test.it "numeric-and-math" testNumericAndMath,
       Test.it "strings-regex-and-collations" testStringsRegexAndCollations,
       Test.it "dates-times-durations-qnames" testDatesTimesDurationsAndQNames,
       Test.it "sequences-aggregates-and-xml" testSequencesAggregatesAndXml,
       Test.it "hooks-sandboxing-and-limits" testHooksSandboxingAndLimits,
       Test.it "shared-xpatheval-exports" testSharedXPathEvalExports]
end

structure XPathFoTestsMain = Main (struct val name = "xpath/fo" val tests = XPathFoTests.tests end)
val () = XPathFoTestsMain.main ()
