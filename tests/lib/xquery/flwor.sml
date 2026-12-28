(* libraries: test/unit xml xdm xpath xsd uri *)
(* Unit tests for XQuery 3.1 generalized FLWOR (arbitrary clause order,
   allowing empty, tumbling/sliding windows, group by, order by, count),
   switch, typeswitch, try/catch, string constructors, maps/arrays/HOFs
   (docs/plans/lib/xml-part2.md, M8). *)
structure XQueryFlworTests =
struct
  val check = Expect.that

  fun evalStr (docOpt : Xdm.node option, src : string) : string =
    let
      val q = XQuery.compile XQuery.defaultConfig src
      val dc =
        case docOpt of
          NONE => XPath.defaultDynamic
        | SOME n => XPath.withContextItem (Xdm.Node n) XPath.defaultDynamic
      val res = XQuery.evaluate dc q
    in
      XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default) (#value res)
    end

  fun evalXml (docOpt : Xdm.node option, src : string) : string =
    let
      val q = XQuery.compile XQuery.defaultConfig src
      val dc =
        case docOpt of
          NONE => XPath.defaultDynamic
        | SOME n => XPath.withContextItem (Xdm.Node n) XPath.defaultDynamic
      val res = XQuery.evaluate dc q
    in
      XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) (#value res)
    end

  fun testGeneralizedFlwor () =
    let
      val doc = Xdm.fromDocument (Xml.parse
        ("<sales>" ^
         "  <sale dept=\"books\" amt=\"10\"/>" ^
         "  <sale dept=\"music\" amt=\"25\"/>" ^
         "  <sale dept=\"books\" amt=\"30\"/>" ^
         "  <sale dept=\"games\" amt=\"15\"/>" ^
         "  <sale dept=\"music\" amt=\"5\"/>" ^
         "</sales>"))
    in
      check ("for allowing empty yields 0 position and empty value",
        evalStr (NONE,
          "string-join(for $x allowing empty at $p in () return $p || ':' || count($x), ',')") = "0:0");
      check ("for allowing empty with outer join",
        evalStr (NONE,
          "string-join(for $k in (1, 2, 3) for $v allowing empty at $p in (if ($k eq 2) then () else $k * 10) return $k || '=' || $p || ':' || string($v), ';')") =
          "1=1:10;2=0:;3=1:30");
      check ("generalized clause order: for -> where -> order by -> count -> where -> let -> return",
        evalStr (NONE,
          "string-join(for $x in (5, 1, 4, 2, 3) where $x > 1 order by $x descending count $c where $c <= 3 let $sq := $x * $x return $c || ':' || $x || '=' || $sq, ',')") =
          "1:5=25,2:4=16,3:3=9");
      check ("group by with := initializer and aggregation",
        evalStr (SOME doc,
          "string-join(for $s in /sales/sale let $a := xs:integer($s/@amt) group by $d := string($s/@dept) order by $d return $d || '=' || sum($a) || '(' || count($s) || ')', ',')") =
          "books=40(2),games=15(1),music=30(2)");
      check ("group by with HTML ASCII case-insensitive collation",
        evalStr (NONE,
          "string-join(for $w in ('Apple', 'banana', 'APPLE', 'Banana') group by $k := $w collation 'http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive' return lower-case($k) || ':' || count($w), ',')") =
          "apple:2,banana:2");
      check ("order by empty greatest vs empty least",
        evalStr (NONE,
          "let $xs := (<r><v>2</v></r>, <r/>, <r><v>1</v></r>) return " ^
          "string-join(for $r in $xs order by xs:integer($r/v) ascending empty greatest return if ($r/v) then string($r/v) else '_', ',') || '|' || " ^
          "string-join(for $r in $xs order by xs:integer($r/v) ascending empty least return if ($r/v) then string($r/v) else '_', ',')") =
          "1,2,_|_,1,2");
      check ("declare default order empty greatest",
        evalStr (NONE,
          "declare default order empty greatest; " ^
          "let $xs := (<r><v>2</v></r>, <r/>, <r><v>1</v></r>) " ^
          "return string-join(for $r in $xs order by xs:integer($r/v) return if ($r/v) then string($r/v) else '_', ',')") =
          "1,2,_")
    end

  fun testWindows () =
    let
      val qTumble3 =
        "string-join(for tumbling window $w in 1 to 10 " ^
        "start at $s when $s mod 3 eq 1 " ^
        "end at $e when $e - $s eq 2 " ^
        "return '[' || string-join($w ! string(.), ',') || '](' || $s || '-' || $e || ')', ' ')"

      val qTumbleOnlyEnd =
        "string-join(for tumbling window $w in 1 to 10 " ^
        "start at $s when $s mod 3 eq 1 " ^
        "only end at $e when $e - $s eq 2 " ^
        "return '[' || string-join($w ! string(.), ',') || ']', ' ')"

      val qTumbleNoEnd =
        "string-join(for tumbling window $w in (1, 2, 10, 11, 12, 20) " ^
        "start $s previous $p when empty($p) or ($s - $p > 1) " ^
        "return '[' || string-join($w ! string(.), ',') || ']', ' ')"

      val qSlide3 =
        "string-join(for sliding window $w in 1 to 5 " ^
        "start at $s when true() " ^
        "only end at $e when $e - $s eq 2 " ^
        "return '[' || string-join($w ! string(.), ',') || ']', ' ')"

      val qSlideNextPrev =
        "string-join(for sliding window $w in (2, 4, 6, 8) " ^
        "start $cur next $nxt when exists($nxt) " ^
        "end $ec when $ec eq $nxt " ^
        "return $cur || '->' || $ec || '=' || sum($w), ',')"
    in
      check ("tumbling window fixed size with trailing partial window",
        evalStr (NONE, qTumble3) = "[1,2,3](1-3) [4,5,6](4-6) [7,8,9](7-9) [10](10-10)");
      check ("tumbling window with only end drops trailing partial window",
        evalStr (NONE, qTumbleOnlyEnd) = "[1,2,3] [4,5,6] [7,8,9]");
      check ("tumbling window without end clause splits on gaps using previous",
        evalStr (NONE, qTumbleNoEnd) = "[1,2] [10,11,12] [20]");
      check ("sliding window width 3 with only end",
        evalStr (NONE, qSlide3) = "[1,2,3] [2,3,4] [3,4,5]");
      check ("sliding window accessing start next and end item vars",
        evalStr (NONE, qSlideNextPrev) = "2->4=6,4->6=10,6->8=14")
    end

  fun testControlFlowAndStringConstructors () =
    let
      val qSwitch =
        "string-join(for $x in (1, 2, 3, 9) return " ^
        "switch ($x) case 1 return 'one' case 2 case 3 return 'few' default return 'many', ',')"

      val qTypeswitch =
        "string-join(for $x in (42, 'hi', <a/>, true()) return " ^
        "typeswitch ($x) " ^
        "case $i as xs:integer return 'int:' || $i " ^
        "case $s as xs:string return 'str:' || $s " ^
        "case $e as element(a) return 'elem:' || local-name($e) " ^
        "default $d return 'other:' || string($d), ',')"

      val qTryCatch =
        "try { 1 idiv 0 } catch err:FOAR0001 { 'caught:' || local-name-from-QName($err:code) || ':' || string-length($err:description) > 0 }"

      val qTryWild =
        "try { error(QName('urn:ex', 'BOOM'), 'bad input') } catch * { namespace-uri-from-QName($err:code) || '#' || local-name-from-QName($err:code) || ':' || $err:description }"

      val qStrCtor =
        "let $name := 'Rune', $nums := (1, 2, 3) return ``[Hello `{$name}`! Items: `{$nums}`. Empty: `{}`.]``"
    in
      check ("switch with multi-case and default",
        evalStr (NONE, qSwitch) = "one,few,few,many");
      check ("typeswitch with variable bindings and element kind test",
        evalStr (NONE, qTypeswitch) = "int:42,str:hi,elem:a,other:true");
      check ("try/catch specific err:FOAR0001",
        evalStr (NONE, "try { 1 idiv 0 } catch err:FOAR0001 { 'caught:' || local-name-from-QName($err:code) }") = "caught:FOAR0001");
      check ("try/catch wildcard with custom error QName and description",
        evalStr (NONE, qTryWild) = "urn:ex#BOOM:bad input");
      check ("XQuery 3.1 string constructor with interpolations",
        evalStr (NONE, qStrCtor) = "Hello Rune! Items: 1 2 3. Empty: .")
    end

  fun testXPath31Integration () =
    let
      val qArrow =
        "'  hello world  ' => normalize-space() => upper-case() => tokenize(' ') => reverse() => string-join('-')"
      val qMapArray =
        "let $m := map { 'nums' : [10, 20, 30], 'k' : 'ok' } " ^
        "return $m?k || ':' || sum($m?nums?*)"
      val qHof =
        "let $add := function($a, $b) { $a + $b }, " ^
        "    $inc := $add(1, ?) " ^
        "return string-join(for-each((10, 20, 30), $inc) ! string(.), ',')"
      val qFold =
        "fold-left(1 to 5, 1, function($a, $b) { $a * $b })"
      val qNamedRef =
        "apply(concat#3, ['X', '-', 'Y'])"
    in
      check ("arrow operator chain =>", evalStr (NONE, qArrow) = "WORLD-HELLO");
      check ("maps, arrays, and postfix lookup ?", evalStr (NONE, qMapArray) = "ok:60");
      check ("inline functions, partial application, and F&O for-each", evalStr (NONE, qHof) = "11,21,31");
      check ("fold-left with XQuery inline function", evalStr (NONE, qFold) = "120");
      check ("named function ref concat#3 with apply", evalStr (NONE, qNamedRef) = "X-Y")
    end

  fun testArithmeticConsolidationRegressions () =
    let
      (* Dynamic implicit timezone +02:00 for Bug 6 regression *)
      val dtPlus2 =
        case #value (XdmAtomic.parseLexical (XdmAtomic.DateTime, "2026-06-01T12:00:00+02:00")) of
          XdmAtomic.ADateTime dt => dt
        | _ => raise Fail "expected dateTime"
      val dcPlus2 = XPath.withCurrentDateTime dtPlus2 XPath.defaultDynamic
      fun evalWithDc (dc, src) =
        let
          val q = XQuery.compile XQuery.defaultConfig src
          val res = XQuery.evaluate dc q
        in
          XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default) (#value res)
        end
    in
      (* Bug 1: duration + date, duration + dateTime, and duration + time *)
      check ("Bug 1a: yearMonthDuration + date",
        evalStr (NONE, "string(xs:yearMonthDuration('P1M') + xs:date('2026-01-31'))") = "2026-02-28");
      check ("Bug 1b: dayTimeDuration + dateTime",
        evalStr (NONE, "string(xs:dayTimeDuration('PT2H') + xs:dateTime('2026-06-01T10:00:00Z'))") = "2026-06-01T12:00:00Z");
      check ("Bug 1c: dayTimeDuration + time",
        evalStr (NONE, "string(xs:dayTimeDuration('PT30M') + xs:time('10:00:00'))") = "10:30:00");

      (* Bug 2: time - time *)
      check ("Bug 2: time - time yields dayTimeDuration",
        evalStr (NONE, "string(xs:time('14:30:00Z') - xs:time('12:00:00Z'))") = "PT2H30M");

      (* Bug 3: duration div duration *)
      check ("Bug 3a: dayTimeDuration div dayTimeDuration",
        evalStr (NONE, "string(xs:dayTimeDuration('PT3H') div xs:dayTimeDuration('PT30M'))") = "6");
      check ("Bug 3b: yearMonthDuration div yearMonthDuration",
        evalStr (NONE, "string(xs:yearMonthDuration('P2Y') div xs:yearMonthDuration('P6M'))") = "4");
      check ("Bug 3c: duration div zero duration raises FOAR0001",
        evalStr (NONE, "try { xs:dayTimeDuration('PT1H') div xs:dayTimeDuration('PT0S') } catch err:FOAR0001 { 'FOAR0001' }") = "FOAR0001");

      (* Bug 4: number * duration *)
      check ("Bug 4a: number * dayTimeDuration",
        evalStr (NONE, "string(3 * xs:dayTimeDuration('PT1H30M'))") = "PT4H30M");
      check ("Bug 4b: number * yearMonthDuration",
        evalStr (NONE, "string(2 * xs:yearMonthDuration('P1Y2M'))") = "P2Y4M");

      (* Bug 5: duration subtype checks *)
      check ("Bug 5a: yearMonthDuration + dayTimeDuration raises XPTY0004",
        evalStr (NONE, "try { xs:yearMonthDuration('P1M') + xs:dayTimeDuration('P1D') } catch err:XPTY0004 { 'XPTY0004' }") = "XPTY0004");
      check ("Bug 5b: general xs:duration + xs:duration raises XPTY0004",
        evalStr (NONE, "try { xs:duration('P1Y1D') + xs:duration('P1Y1D') } catch err:XPTY0004 { 'XPTY0004' }") = "XPTY0004");
      check ("Bug 5c: time + yearMonthDuration raises XPTY0004",
        evalStr (NONE, "try { xs:time('10:00:00') + xs:yearMonthDuration('P1M') } catch err:XPTY0004 { 'XPTY0004' }") = "XPTY0004");

      (* Bug 6: dynamic implicit timezone in dateTime/date/time subtraction *)
      check ("Bug 6a: dynamic implicit timezone +02:00 on dateTime subtraction",
        evalWithDc (dcPlus2, "string(xs:dateTime('2026-06-01T12:00:00') - xs:dateTime('2026-06-01T12:00:00Z'))") = "-PT2H");
      check ("Bug 6b: dynamic implicit timezone +02:00 on time subtraction",
        evalWithDc (dcPlus2, "string(xs:time('12:00:00') - xs:time('12:00:00Z'))") = "-PT2H");

      (* Additional numeric promotion, untypedAtomic, decimal div, idiv/mod, and node-set checks *)
      check ("xs:float promotion and double promotion",
        evalStr (NONE, "((xs:float('1.5') + 2) instance of xs:float) and ((xs:float('1.5') + xs:double('2.5')) instance of xs:double)") = "true");
      check ("xs:untypedAtomic promotes to xs:double",
        evalStr (NONE, "let $x := xs:untypedAtomic('3.5') + 1.5 return ($x instance of xs:double) and ($x eq 5.0)") = "true");
      check ("integer div produces xs:decimal",
        evalStr (NONE, "let $d := 10 div 4 return ($d instance of xs:decimal) and ($d eq 2.5)") = "true");
      check ("idiv and mod edge cases including INF and zero",
        evalStr (NONE, "(-10 idiv 3 eq -3) and (-10 mod 3 eq -1) and (xs:double('5.5') mod xs:double('INF') eq 5.5) and (string(xs:double('1.0') mod xs:double('0.0')) eq 'NaN')") = "true");
      check ("union, intersect, except delegated to XPathEval.combineNodes",
        evalStr (NONE,
          "let $d := <r><a/><b/><c/></r> return " ^
          "string-join(($d/c | $d/a) ! local-name(), ',') || '|' || " ^
          "string-join((($d/a, $d/b) intersect ($d/b, $d/c)) ! local-name(), ',') || '|' || " ^
          "string-join(($d/* except $d/b) ! local-name(), ',')") = "a,c|b|a,c")
    end

  fun testAuditHardeningAndConformance () =
    let
      fun evalDc (dc, src) =
        let
          val q = XQuery.compile XQuery.defaultConfig src
          val res = XQuery.evaluate dc q
        in
          XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default) (#value res)
        end

      fun expectErrDc (label, dc, src, expected) =
        let
          val got =
            (ignore (XQuery.evaluate dc (XQuery.compile XQuery.defaultConfig src)); NONE)
            handle XQuery.XQueryError {code, ...} => SOME (#localName code)
        in
          check (label ^ " (expected " ^ expected ^ ", got " ^ Option.getOpt (got, "OK") ^ ")",
            got = SOME expected)
        end

      val dcSmallDepth =
        XPath.withLimits {maxSteps = SOME 100000, maxCallDepth = SOME 12, maxRegexSteps = SOME 10000} XPath.defaultDynamic
      val dcSmallSteps =
        XPath.withLimits {maxSteps = SOME 500, maxCallDepth = SOME 64, maxRegexSteps = SOME 10000} XPath.defaultDynamic

      val deepParens =
        String.concat (List.tabulate (300, fn _ => "(")) ^ "1" ^
        String.concat (List.tabulate (300, fn _ => ")"))
    in
      expectErrDc ("recursive user function bounded by maxCallDepth", dcSmallDepth,
        "declare function local:loop($n) { local:loop($n + 1) }; local:loop(1)", "FOER0000");
      expectErrDc ("recursive inline lambda bounded by maxCallDepth", dcSmallDepth,
        "let $f := function($self, $n) { $self($self, $n + 1) } return $f($f, 0)", "FOER0000");
      check ("callDepth does not leak when FOER0000 is caught in try/catch",
        evalDc (dcSmallDepth,
          "declare function local:boom($n) { local:boom($n + 1) }; " ^
          "declare function local:ok($n) { if ($n <= 0) then 0 else 1 + local:ok($n - 1) }; " ^
          "try { local:boom(0) } catch err:FOER0000 { local:ok(5) }") = "5");
      expectErrDc ("Cartesian FLWOR explosion bounded by maxSteps", dcSmallSteps,
        "count(for $a in 1 to 1000, $b in 1 to 1000 return $a + $b)", "FOER0000");
      check ("lazy range head(1 to 1000000000) succeeds in O(1)",
        evalDc (dcSmallSteps, "head(1 to 1000000000)") = "1");
      expectErrDc ("forcing huge range bounded by maxSteps", dcSmallSteps,
        "count(1 to 1000000000)", "FOER0000");
      expectErrDc ("deeply nested parentheses rejected by parser depth guard", XPath.defaultDynamic,
        deepParens, "XPST0003");
      expectErrDc ("duplicate window variable names raise XQST0103", XPath.defaultDynamic,
        "for tumbling window $w in 1 to 5 start $x at $x when true() return $w", "XQST0103");
      check ("group by casts xs:untypedAtomic key to xs:string",
        evalStr (NONE,
          "let $xs := (xs:untypedAtomic('k'), xs:untypedAtomic('k')) " ^
          "for $x in $xs group by $g := $x return ($g instance of xs:string) || ':' || count($x)") = "true:2");
      check ("O(N log G) group by on 500 items into 50 groups",
        evalStr (NONE,
          "count(for $i in 1 to 500 let $g := $i mod 50 group by $g return count($i))") = "50");
      check ("order by NaN follows empty greatest/least",
        evalStr (NONE,
          "string-join(for $x in (2.0e0, xs:double('NaN'), 1.0e0) order by $x ascending empty greatest return string($x), ',')") = "1,2,NaN")
    end

  val tests =
    Test.describe "xquery/flwor"
      [Test.it "generalized-flwor" testGeneralizedFlwor,
       Test.it "tumbling-and-sliding-windows" testWindows,
       Test.it "switch-typeswitch-try-string-ctor" testControlFlowAndStringConstructors,
       Test.it "xpath31-arrows-maps-arrays-hof" testXPath31Integration,
       Test.it "arithmetic-consolidation-regressions" testArithmeticConsolidationRegressions,
       Test.it "audit-hardening-and-conformance" testAuditHardeningAndConformance]
end

structure XQueryFlworTestsMain = Main (struct val name = "xquery/flwor" val tests = XQueryFlworTests.tests end)
val () = XQueryFlworTestsMain.main ()
