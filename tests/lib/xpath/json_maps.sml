(* libraries: test/unit xml xdm uri *)
(* Unit tests for XPath 3.1 maps, arrays, lookup '?', op:same-key,
   map:* / array:* functions, and JSON functions (parse-json, json-doc,
   json-to-xml, xml-to-json) (docs/plans/lib/xml-part2.md, M6). *)
structure XPathJsonMapsTests =
struct
  val check = Expect.that

  val emptyDoc = Xdm.fromDocument (Xml.parse "<r/>")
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

  fun testMapsAndSameKey () =
    (
      check ("map constructor, lookup ?key, ?*, ?(expr), and map($k) call",
        evalS "string(map { 'a' : 1, 'b' : 2 }?a)" = "1" andalso
        evalS "string(map { 'a' : 10, 'b' : 20 }('b'))" = "20" andalso
        evalS "string(sum(map { 'a' : 1, 'b' : 2, 'c' : 3 }?*))" = "6" andalso
        evalS "string-join(map { 'x' : 'hi', 'y' : '!' }?('x', 'y'), '')" = "hi!");
      expectError ("duplicate key in map constructor raises XQDY0137", "XQDY0137",
        fn () => XPath.eval emptyDoc "map { 'a' : 1, 'a' : 2 }");
      check ("op:same-key keeps 9007199254740993 distinct from 9007199254740992.0e0",
        evalS "string(map:size(map { 9007199254740993 : 'int', 9007199254740992.0e0 : 'dbl' }))" = "2");
      check ("map:put, map:remove, map:contains, map:entry, map:keys, map:for-each",
        evalB "let $m := map:put(map:entry('k', 1), 'm', 2) return map:size($m) eq 2 and map:contains($m, 'k') and not(map:contains(map:remove($m, 'k'), 'k'))" andalso
        evalS "string-join(sort(map:for-each(map { 'a' : 1, 'b' : 2 }, function($k, $v) { $k || '=' || $v })), ',')" = "a=1,b=2");
      check ("map:merge duplicate policies (default use-first, use-last, combine, reject)",
        evalS "string(map:merge((map{'a':1}, map{'a':2}))?a)" = "1" andalso
        evalS "string(map:merge((map{'a':1}, map{'a':2}), map{'duplicates':'use-last'})?a)" = "2" andalso
        evalS "string-join(map:merge((map{'a':1}, map{'a':2}), map{'duplicates':'combine'})?a ! string(.), ',')" = "1,2");
      expectError ("map:merge duplicates=reject raises FOJS0003", "FOJS0003",
        fn () => XPath.eval emptyDoc "map:merge((map{'a':1}, map{'a':2}), map{'duplicates':'reject'})");
      check ("map:find deep search across nested maps and arrays",
        evalS "string-join(array:flatten(map:find([map{'x':1, 'sub':map{'x':2}}, map{'x':3}], 'x')) ! string(.), ',')" = "1,2,3")
    )

  fun testArrays () =
    (
      check ("square vs curly array constructors",
        evalS "string(array:size([(1, 2), (), [3]]))" = "3" andalso
        evalS "string(array:size(array { (1, 2), (), 3 }))" = "3" andalso
        evalB "empty([(1, 2), ()]?2) and count([(1, 2), ()]?1) eq 2");
      check ("array:get, put, append, subarray, remove, insert-before, head, tail, reverse, join",
        evalS "string(array:get([10, 20, 30], 2))" = "20" andalso
        evalS "string(array:put([10, 20, 30], 2, 99)?2)" = "99" andalso
        evalS "string(array:size(array:append([1, 2], 3)))" = "3" andalso
        evalS "string-join(array:subarray([10, 20, 30, 40], 2, 2)?* ! string(.), ',')" = "20,30" andalso
        evalS "string-join(array:remove([10, 20, 30, 40], (2, 4))?* ! string(.), ',')" = "10,30" andalso
        evalS "string-join(array:insert-before([1, 3], 2, 2)?* ! string(.), ',')" = "1,2,3" andalso
        evalS "string(array:head([7, 8, 9]))" = "7" andalso
        evalS "string-join(array:tail([7, 8, 9])?* ! string(.), ',')" = "8,9" andalso
        evalS "string-join(array:reverse([1, 2, 3])?* ! string(.), ',')" = "3,2,1" andalso
        evalS "string-join(array:join(([1, 2], [3, 4]))?* ! string(.), ',')" = "1,2,3,4");
      check ("array HOFs: for-each, filter, fold-left, fold-right, for-each-pair, sort, flatten",
        evalS "string-join(array:for-each([1, 2, 3], function($x){ $x * 10 })?* ! string(.), ',')" = "10,20,30" andalso
        evalS "string-join(array:filter([1, 2, 3, 4], function($x){ $x mod 2 eq 0 })?* ! string(.), ',')" = "2,4" andalso
        evalS "string(array:fold-left([1, 2, 3, 4], 0, function($a, $b){ $a + $b }))" = "10" andalso
        evalS "array:fold-right(['a', 'b', 'c'], '', function($x, $acc){ $x || $acc })" = "abc" andalso
        evalS "string-join(array:for-each-pair([1, 2], [10, 20], function($a, $b){ $a + $b })?* ! string(.), ',')" = "11,22" andalso
        evalS "string-join(array:sort([3, 1, 2])?* ! string(.), ',')" = "1,2,3" andalso
        evalS "string-join(array:flatten([1, [2, [3, ()]], 4]) ! string(.), ',')" = "1,2,3,4");
      check ("atomization flattens arrays & maps/arrays are function(*)",
        evalS "string-join(data([1, [2, 3]]) ! string(.), ',')" = "1,2,3" andalso
        evalB "(map {'a':1} instance of function(*)) and ([1, 2] instance of function(*)) and (map {'a':1} instance of map(xs:string, xs:integer)) and ([1, 2] instance of array(xs:integer))");
      check ("typed function(...) instance-of rules for maps and arrays",
        evalB "([1, 2] instance of function(xs:integer) as xs:integer) and not([1, 2] instance of function(xs:string) as item()*)" andalso
        evalB "(map {'a':1} instance of function(xs:string) as xs:integer?) and not(map {'a':1} instance of function(xs:string) as xs:integer) and not(map {'a':1} instance of function(node()) as item()*)");
      expectError ("array:get out of bounds raises FOAY0001", "FOAY0001",
        fn () => XPath.eval emptyDoc "array:get([1, 2], 3)");
      expectError ("array:subarray huge start raises FOAY0001 without Overflow", "FOAY0001",
        fn () => XPath.eval emptyDoc "array:subarray([1, 2], 9999999999999999999999, 1)");
      expectError ("array:subarray negative length raises FOAY0002", "FOAY0002",
        fn () => XPath.eval emptyDoc "array:subarray([1, 2], 1, -1)");
      expectError ("array:subarray huge negative length raises FOAY0002", "FOAY0002",
        fn () => XPath.eval emptyDoc "array:subarray([1, 2], 1, -9999999999999999999999)");
      check ("array:remove coerces untypedAtomic positions and handles duplicates",
        evalS "string-join(array:remove([10, 20, 30], (xs:untypedAtomic('2'), 2))?* ! string(.), ',')" = "10,30")
    )

  fun testJsonFunctionsAndChainedLookups () =
    let
      val jsonText = "{\"users\":[{\"name\":\"Ada\",\"active\":true,\"score\":98},{\"name\":\"Bob\",\"active\":false,\"score\":72},{\"name\":\"Cy\",\"active\":true,\"score\":85}]}"
    in
      check ("parse-json + chained ? lookup + predicate + unary ?",
        evalS ("let $d := parse-json('" ^ jsonText ^ "') return string-join($d?users?*[?active]?name, ',')") = "Ada,Cy");
      check ("parse-json duplicate key policies",
        evalS "string(parse-json('{\"a\":1,\"a\":2}')?a)" = "1" andalso
        evalS "string(parse-json('{\"a\":1,\"a\":2}', map{'duplicates':'use-last'})?a)" = "2");
      expectError ("parse-json duplicates=reject raises FOJS0003", "FOJS0003",
        fn () => XPath.eval emptyDoc "parse-json('{\"a\":1,\"a\":2}', map{'duplicates':'reject'})");
      expectError ("parse-json duplicates=retain raises FOJS0005", "FOJS0005",
        fn () => XPath.eval emptyDoc "parse-json('{\"a\":1,\"a\":2}', map{'duplicates':'retain'})");
      expectError ("parse-json invalid JSON raises FOJS0001", "FOJS0001",
        fn () => XPath.eval emptyDoc "parse-json('{bad}')");
      check ("json-to-xml defaults to duplicates=retain",
        evalS "string(count(json-to-xml('{\"a\":1,\"a\":2}')/*:map/*[@key='a']))" = "2");
      check ("xml-to-json normalizes non-JSON number lexical forms (+01, .5)",
        evalS "xml-to-json(parse-xml('<number xmlns=\"http://www.w3.org/2005/xpath-functions\">+01</number>'))" = "1" andalso
        evalS "xml-to-json(parse-xml('<number xmlns=\"http://www.w3.org/2005/xpath-functions\">.5</number>'))" = "0.5");
      check ("json-to-xml & xml-to-json round-trip",
        evalB ("let $j := '{\"k\":[1,true,null,\"hi\"]}', " ^
               "    $x := json-to-xml($j), " ^
               "    $j2 := xml-to-json($x) " ^
               "return deep-equal(parse-json($j), parse-json($j2)) and ($x/*:map/*:array[@key='k']/*:string eq 'hi')"));
      check ("serialize map/array with method=json",
        evalS "serialize(map { 'n' : [1, 2] }, map { 'method' : 'json' })" = "{\"n\":[1,2]}")
    end

  val tests =
    Test.describe "xpath/json_maps"
      [Test.it "maps-and-same-key" testMapsAndSameKey,
       Test.it "arrays" testArrays,
       Test.it "json-and-chained-lookups" testJsonFunctionsAndChainedLookups]
end

structure XPathJsonMapsTestsMain = Main (struct val name = "xpath/json_maps" val tests = XPathJsonMapsTests.tests end)
val () = XPathJsonMapsTestsMain.main ()
