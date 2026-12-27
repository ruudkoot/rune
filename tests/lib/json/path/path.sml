(* libraries: test/unit json *)
(* Regression and conformance tests for lib/json/path (RFC 9535 JSONPath):
   selectors, DFS pre-order descendants, slice bounds and negative steps,
   filter type checking and comparisons, built-in functions (length, count,
   match, search, value), RFC 9535 s.2.7 normalized path escaping, and
   security/DoS bounds (node explosion, deep filter/paren recursion, huge
   index digits, deep JSON trees, long boolean chains). *)
structure JsonPathTest =
struct
  val check = Expect.that

  fun raisesCat (cat : JsonPos.error_category, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle JsonPos.JsonError e => #category e = cat
         | _ => false

  fun raisesDomain (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Domain => true
         | _ => false

  fun repeatStr (s : string, n : int) : string =
    String.concat (List.tabulate (n, fn _ => s))

  fun testSelectorsAndSlices () =
    let
      val arr = Json.parse "[0, 1, 2, 3, 4]"
      fun q s = JsonPath.query (JsonPath.parse s, arr)
      fun ints xs = List.map Json.int xs
    in
      check ("root query returns document", q "$" = [arr]);
      check ("toString preserves source", JsonPath.toString (JsonPath.parse "$.a[0:2]") = "$.a[0:2]");
      check ("slice default [:]", q "$[:]" = ints [0, 1, 2, 3, 4]);
      check ("slice default [::]", q "$[::]" = ints [0, 1, 2, 3, 4]);
      check ("slice positive step [1:4:2]", q "$[1:4:2]" = ints [1, 3]);
      check ("slice zero step [0:5:0] is empty", q "$[0:5:0]" = []);
      check ("slice reverse [::-1]", q "$[::-1]" = ints [4, 3, 2, 1, 0]);
      check ("slice negative step [4:1:-2]", q "$[4:1:-2]" = ints [4, 2]);
      check ("slice negative step reversed bounds [1:4:-1] is empty", q "$[1:4:-1]" = []);
      check ("slice positive step reversed bounds [4:1:1] is empty", q "$[4:1:1]" = []);
      check ("slice extreme I-JSON bounds positive step",
             q "$[-9007199254740991:9007199254740991:1]" = ints [0, 1, 2, 3, 4]);
      check ("slice extreme I-JSON bounds negative step",
             q "$[9007199254740991:-9007199254740991:-1]" = ints [4, 3, 2, 1, 0]);
      check ("slice negative step on empty array",
             JsonPath.query (JsonPath.parse "$[::-1]", Json.Array []) = []);
      check ("extreme valid positive index out of bounds returns empty",
             q "$[9007199254740991]" = []);
      check ("extreme valid negative index out of bounds returns empty",
             q "$[-9007199254740991]" = []);
      check ("queryFirst and exists",
             JsonPath.queryFirst (JsonPath.parse "$[2:]", arr) = SOME (Json.int 2)
             andalso JsonPath.queryFirst (JsonPath.parse "$[99]", arr) = NONE
             andalso JsonPath.exists (JsonPath.parse "$[-1]", arr)
             andalso not (JsonPath.exists (JsonPath.parse "$[99]", arr)))
    end

  fun testDescendantsAndNormalizedPaths () =
    let
      val tree = Json.parse "{\"a\": [{\"id\": 1, \"c\": [{\"id\": 2}]}, {\"id\": 3}], \"id\": 0}"
      val ids = JsonPath.query (JsonPath.parse "$..id", tree)
      val tricky = Json.Object [
        ("a'b\\c\"d/e", Json.Object [
          ("\b\f\n\r\t\000\011\031\127", Json.int 42)
        ]),
        ("", Json.int 7)
      ]
      val nodes = JsonPath.queryNodes (JsonPath.parse "$['a\\'b\\\\c\"d/e']['\\b\\f\\n\\r\\t\\u0000\\u000B\\u001f\127']", tricky)
      val emptyKeyNodes = JsonPath.queryNodes (JsonPath.parse "$['']", tricky)
    in
      check ("descendant DFS pre-order visits parent before children in array order",
             ids = [Json.int 0, Json.int 1, Json.int 2, Json.int 3]);
      check ("normalized path RFC 9535 s.2.7 escaping",
             case nodes of
               [{normalizedPath, value}] =>
                 normalizedPath = "$['a\\'b\\\\c\"d/e']['\\b\\f\\n\\r\\t\\u0000\\u000b\\u001f\127']"
                 andalso value = Json.int 42
             | _ => false);
      check ("normalized path empty key",
             case emptyKeyNodes of
               [{normalizedPath, value}] => normalizedPath = "$['']" andalso value = Json.int 7
             | _ => false);
      check ("deeply nested tree descendant traversal does not stack-overflow",
             let
               fun nest (0, v) = v
                 | nest (k, v) = nest (k - 1, Json.Array [v])
               val deep = nest (2500, Json.Object [("leaf", Json.int 99)])
             in
               JsonPath.query (JsonPath.parse "$..leaf", deep) = [Json.int 99]
             end)
    end

  fun testFiltersAndFunctions () =
    let
      val doc = Json.parse "[{\"a\": 1}, {\"a\": null}, {\"a\": false}, {\"b\": 2}, {\"a\": \"abc\"}, {\"a\": \"xabcy\"}, {\"a\": \"a\\rc\"}]"
      val nanDoc = Json.Array [Json.Number "NaN", Json.Number "1", Json.Number "2"]
    in
      check ("Nothing != null and Nothing == Nothing",
             List.length (JsonPath.query (JsonPath.parse "$[?@.a == @.missing]", doc)) = 1
             andalso List.length (JsonPath.query (JsonPath.parse "$[?@.missing == null]", doc)) = 0
             andalso List.length (JsonPath.query (JsonPath.parse "$[?@.missing != null]", doc)) = 7);
      check ("non-comparable <= and >= follow (a < b || a == b)",
             List.length (JsonPath.query (JsonPath.parse "$[?null <= null && true <= true && !(false < true) && !(false <= true)]", Json.parse "[1]")) = 1);
      check ("NaN is neither < nor > nor == finite numbers",
             JsonPath.query (JsonPath.parse "$[?@ < 2]", nanDoc) = [Json.Number "1"]
             andalso JsonPath.query (JsonPath.parse "$[?@ > 1]", nanDoc) = [Json.Number "2"]
             andalso JsonPath.query (JsonPath.parse "$[?@ == @]", nanDoc) = [Json.Number "1", Json.Number "2"]);
      check ("match() is full-string anchored I-Regexp excluding CR/LF on dot",
             JsonPath.query (JsonPath.parse "$[?match(@.a, \"a.c\")].a", doc) = [Json.String "abc"]);
      check ("search() is unanchored I-Regexp substring match",
             JsonPath.query (JsonPath.parse "$[?search(@.a, \"a.c\")].a", doc) = [Json.String "abc", Json.String "xabcy"]);
      check ("invalid I-Regexp in match()/search() evaluates to false rather than parse error",
             JsonPath.query (JsonPath.parse "$[?match(@.a, \"[unclosed\")]", doc) = []
             andalso JsonPath.query (JsonPath.parse "$[?search(@.a, \"\\\\d+\")]", doc) = []);
      check ("dynamic regex pattern expression works",
             JsonPath.query (JsonPath.parse "$[?match(@.s, @.p)].s",
               Json.parse "[{\"s\":\"abc\",\"p\":\"a.c\"},{\"s\":\"xabcy\",\"p\":\"a.c\"},{\"s\":\"abc\",\"p\":123}]")
             = [Json.String "abc"]);
      check ("value() returns Nothing for 0 or >=2 nodes and value for 1 node",
             JsonPath.query (JsonPath.parse "$[?value(@.*) == 1]", Json.parse "[[1], [1, 2], []]")
             = [Json.parse "[1]"]);
      check ("singular query forbids whitespace inside brackets",
             raisesCat (JsonPos.Path, fn () => JsonPath.parse "$[?@[ 'a' ] == 1]")
             andalso raisesCat (JsonPos.Path, fn () => JsonPath.parse "$[?@[ 0] == 1]"));
      check ("singular query allows whitespace before bracket or dot",
             JsonPath.query (JsonPath.parse "$[?@ ['a'] == 1].a", doc) = [Json.int 1]
             andalso JsonPath.query (JsonPath.parse "$[?@ .a == 1].a", doc) = [Json.int 1]);
      check ("long flat boolean chain evaluates iteratively without stack overflow",
             let
               val chain = "$[?" ^ repeatStr ("@.missing || ", 3000) ^ "@.a == 1]"
               val q = JsonPath.parse chain
             in
               List.length (JsonPath.query (q, doc)) = 1
             end)
    end

  fun testSecurityAndLimits () =
    let
      fun nestObj (0, v) = v
        | nestObj (k, v) = nestObj (k - 1, Json.Object [("a", v)])
      fun binTree 0 = Json.int 1
        | binTree k = let val sub = binTree (k - 1) in Json.Array [sub, sub] end
      (* Depth-24 chain under 6 descendant-wildcards visits ~435k nodes (> 100k default cap). *)
      val chainTree = nestObj (24, Json.int 1)
      (* 5-level binary array (63 nodes) under 5 repeated 10-way wildcards visits >168k nodes. *)
      val arrayTree = binTree 5
      val descentBomb = JsonPath.parse "$..*..*..*..*..*..*"
      val unionBomb = JsonPath.parse "$[*,*,*,*,*,*,*,*,*,*][*,*,*,*,*,*,*,*,*,*][*,*,*,*,*,*,*,*,*,*][*,*,*,*,*,*,*,*,*,*][*,*,*,*,*,*,*,*,*,*]"
      val filterCountBomb = JsonPath.parse "$[?count($..*..*..*..*..*..*) > 0]"
      val deepParens = "$[?" ^ repeatStr ("(", 300) ^ "@.a" ^ repeatStr (")", 300) ^ "]"
      val deepFilters = "$" ^ repeatStr ("[?@", 300) ^ repeatStr ("]", 300)
      val deepFuncs = "$[?" ^ repeatStr ("length(", 300) ^ "@.a" ^ repeatStr (")", 300) ^ " == 1]"
      val hugeIdx = "$[" ^ repeatStr ("9", 50000) ^ "]"
      val smallLim : JsonPath.limits = {maxDepth = 8, maxEvalNodes = 20}
    in
      check ("descendant explosion $..*..*..*..*..*..* rejected with Limit",
             raisesCat (JsonPos.Limit, fn () => JsonPath.query (descentBomb, chainTree)));
      check ("union cartesian explosion rejected with Limit",
             raisesCat (JsonPos.Limit, fn () => JsonPath.query (unionBomb, arrayTree)));
      check ("nested filter count($..*..*..) explosion rejected with Limit",
             raisesCat (JsonPos.Limit, fn () => JsonPath.query (filterCountBomb, Json.Array [chainTree])));
      check ("deep parenthesis nesting rejected with Limit",
             raisesCat (JsonPos.Limit, fn () => JsonPath.parse deepParens));
      check ("deep filter nesting rejected with Limit",
             raisesCat (JsonPos.Limit, fn () => JsonPath.parse deepFilters));
      check ("deep function nesting rejected with Limit",
             raisesCat (JsonPos.Limit, fn () => JsonPath.parse deepFuncs));
      check ("50000-digit index rejected immediately with Path error",
             raisesCat (JsonPos.Path, fn () => JsonPath.parse hugeIdx));
      check ("custom limits respected by parseWith and queryWith",
             raisesCat (JsonPos.Limit, fn () => JsonPath.parseWith smallLim "$[?(((((((((@.a)))))))))]")
             andalso raisesCat (JsonPos.Limit, fn () =>
               JsonPath.queryWith smallLim (JsonPath.parse "$[*]", Json.Array (List.tabulate (30, Json.int)))));
      check ("non-positive limits raise Domain",
             raisesDomain (fn () => JsonPath.parseWith {maxDepth = 0, maxEvalNodes = 10} "$")
             andalso raisesDomain (fn () => JsonPath.queryWith {maxDepth = 10, maxEvalNodes = 0} (JsonPath.parse "$", Json.Null)));
      check ("multiline error reports accurate line and column",
             (ignore (JsonPath.parse "$\n  [bad]"); false)
             handle JsonPos.JsonError e => #line (#startPos (#span e)) = 2 andalso #column (#startPos (#span e)) = 4
                  | _ => false)
    end

  val tests =
    Test.describe "json/path"
      [Test.it "selectors-and-slices" testSelectorsAndSlices,
       Test.it "descendants-and-normalized-paths" testDescendantsAndNormalizedPaths,
       Test.it "filters-and-functions" testFiltersAndFunctions,
       Test.it "security-and-limits" testSecurityAndLimits]
end

structure JsonPathMain = Main (struct val name = "json/path" val tests = JsonPathTest.tests end)
val () = JsonPathMain.main ()
