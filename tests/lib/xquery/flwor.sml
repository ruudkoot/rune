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

  val tests =
    Test.describe "xquery/flwor"
      [Test.it "generalized-flwor" testGeneralizedFlwor,
       Test.it "tumbling-and-sliding-windows" testWindows,
       Test.it "switch-typeswitch-try-string-ctor" testControlFlowAndStringConstructors,
       Test.it "xpath31-arrows-maps-arrays-hof" testXPath31Integration]
end

structure XQueryFlworTestsMain = Main (struct val name = "xquery/flwor" val tests = XQueryFlworTests.tests end)
val () = XQueryFlworTestsMain.main ()
