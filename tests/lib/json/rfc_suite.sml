(* libraries: test/unit unicode json json/path *)
(* Conformance tests for RFC 6901 JSON Pointer, RFC 6902 JSON Patch + diff,
   RFC 7396 Merge Patch, RFC 8785 JCS Canonicalization, and RFC 9535 JSONPath. *)
structure JsonRfcSuiteTest =
struct
  val check = Expect.that

  fun raisesCat (cat : JsonPos.error_category, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle JsonPos.JsonError e => #category e = cat
         | _ => false

  (* 1. RFC 6901 JSON Pointer (§5 and §6 examples) *)
  fun testRfc6901 () =
    let
      val doc = Json.parse (
        "{\n"
        ^ "  \"foo\": [\"bar\", \"baz\"],\n"
        ^ "  \"\": 0,\n"
        ^ "  \"a/b\": 1,\n"
        ^ "  \"c%d\": 2,\n"
        ^ "  \"e^f\": 3,\n"
        ^ "  \"g|h\": 4,\n"
        ^ "  \"i\\\\j\": 5,\n"
        ^ "  \"k\\\"l\": 6,\n"
        ^ "  \" \": 7,\n"
        ^ "  \"m~n\": 8\n"
        ^ "}")
      fun getS p = JsonPointer.get (JsonPointer.parse p, doc)
      fun getU u = JsonPointer.get (JsonPointer.parseUriFragment u, doc)
    in
      check ("RFC 6901 root \"\"", getS "" = SOME doc);
      check ("RFC 6901 /foo", getS "/foo" = SOME (Json.Array [Json.String "bar", Json.String "baz"]));
      check ("RFC 6901 /foo/0", getS "/foo/0" = SOME (Json.String "bar"));
      check ("RFC 6901 /", getS "/" = SOME (Json.Number "0"));
      check ("RFC 6901 /a~1b", getS "/a~1b" = SOME (Json.Number "1"));
      check ("RFC 6901 /c%d", getS "/c%d" = SOME (Json.Number "2"));
      check ("RFC 6901 /e^f", getS "/e^f" = SOME (Json.Number "3"));
      check ("RFC 6901 /g|h", getS "/g|h" = SOME (Json.Number "4"));
      check ("RFC 6901 /i\\j", getS "/i\\j" = SOME (Json.Number "5"));
      check ("RFC 6901 /k\"l", getS "/k\"l" = SOME (Json.Number "6"));
      check ("RFC 6901 / ", getS "/ " = SOME (Json.Number "7"));
      check ("RFC 6901 /m~0n", getS "/m~0n" = SOME (Json.Number "8"));
      check ("RFC 6901 ~01 decodes to ~1 not /",
             JsonPointer.tokens (JsonPointer.parse "/~01") = ["~1"]);
      check ("RFC 6901 URI fragment #", getU "#" = SOME doc);
      check ("RFC 6901 URI fragment #/c%25d", getU "#/c%25d" = SOME (Json.Number "2"));
      check ("RFC 6901 URI fragment #/e%5Ef", getU "#/e%5Ef" = SOME (Json.Number "3"));
      check ("RFC 6901 URI fragment #/%20", getU "#/%20" = SOME (Json.Number "7"));
      check ("RFC 6901 URI round-trip UTF-8",
             let val p = JsonPointer.fromTokens ["a/b", "c~d", "caf\195\169", "x y"]
             in JsonPointer.parseUriFragment (JsonPointer.toUriFragment p) = p end);
      check ("RFC 6901 rejects leading-zero array index /foo/01",
             getS "/foo/01" = NONE);
      check ("RFC 6901 allows 01 as object key",
             JsonPointer.get (JsonPointer.parse "/01", Json.parse "{\"01\":9}") = SOME (Json.Number "9"));
      check ("RFC 6901 rejects missing leading /",
             raisesCat (JsonPos.Pointer, fn () => JsonPointer.parse "foo"));
      check ("RFC 6901 rejects invalid ~2 escape",
             raisesCat (JsonPos.Pointer, fn () => JsonPointer.parse "/a~2b"));
      check ("isProperPrefix",
             JsonPointer.isProperPrefix (JsonPointer.parse "/a", JsonPointer.parse "/a/b")
             andalso not (JsonPointer.isProperPrefix (JsonPointer.parse "/a", JsonPointer.parse "/a"))
             andalso not (JsonPointer.isProperPrefix (JsonPointer.parse "/a", JsonPointer.parse "/ab")))
    end

  (* 2. RFC 6902 JSON Patch + diff & RFC 7396 Merge Patch *)
  fun testRfc6902And7396 () =
    let
      fun runPatch (docS, patchS, expS) =
        let
          val d = Json.parse docS
          val p = JsonPatch.fromJson (Json.parse patchS)
          val got = JsonPatch.apply (p, d)
          val exp = Json.parse expS
        in
          Json.equal (got, exp)
        end
      val bombDoc = Json.parse "{\"a\":[1,2,3,4,5]}"
      val bombOps =
        List.tabulate (18, fn i =>
          let val src = if i = 0 then "/a" else "/k" ^ Int.toString (i - 1)
              val dst = "/k" ^ Int.toString i
          in [JsonPatch.Add {path = JsonPointer.parse dst, value = Json.Array []},
              JsonPatch.Copy {from = JsonPointer.parse src, path = JsonPointer.parse (dst ^ "/-")},
              JsonPatch.Copy {from = JsonPointer.parse src, path = JsonPointer.parse (dst ^ "/-")}] end)
      val bombPatch = List.concat bombOps
    in
      check ("RFC 6902 A.1 add object member",
             runPatch ("{\"foo\":\"bar\"}", "[{\"op\":\"add\",\"path\":\"/baz\",\"value\":\"qux\"}]",
                       "{\"baz\":\"qux\",\"foo\":\"bar\"}"));
      check ("RFC 6902 A.2 add array element",
             runPatch ("{\"foo\":[\"bar\",\"baz\"]}", "[{\"op\":\"add\",\"path\":\"/foo/1\",\"value\":\"qux\"}]",
                       "{\"foo\":[\"bar\",\"qux\",\"baz\"]}"));
      check ("RFC 6902 A.3 remove object member",
             runPatch ("{\"baz\":\"qux\",\"foo\":\"bar\"}", "[{\"op\":\"remove\",\"path\":\"/baz\"}]",
                       "{\"foo\":\"bar\"}"));
      check ("RFC 6902 A.4 remove array element",
             runPatch ("{\"foo\":[\"bar\",\"qux\",\"baz\"]}", "[{\"op\":\"remove\",\"path\":\"/foo/1\"}]",
                       "{\"foo\":[\"bar\",\"baz\"]}"));
      check ("RFC 6902 A.5 replace value",
             runPatch ("{\"baz\":\"qux\",\"foo\":\"bar\"}", "[{\"op\":\"replace\",\"path\":\"/baz\",\"value\":\"boo\"}]",
                       "{\"baz\":\"boo\",\"foo\":\"bar\"}"));
      check ("RFC 6902 A.6 move value",
             runPatch ("{\"foo\":{\"bar\":\"baz\",\"waldo\":\"fred\"},\"qux\":{\"corge\":\"grault\"}}",
                       "[{\"op\":\"move\",\"from\":\"/foo/waldo\",\"path\":\"/qux/thud\"}]",
                       "{\"foo\":{\"bar\":\"baz\"},\"qux\":{\"corge\":\"grault\",\"thud\":\"fred\"}}"));
      check ("RFC 6902 A.7 move array element",
             runPatch ("{\"foo\":[\"all\",\"grass\",\"cows\",\"eat\"]}",
                       "[{\"op\":\"move\",\"from\":\"/foo/1\",\"path\":\"/foo/3\"}]",
                       "{\"foo\":[\"all\",\"cows\",\"eat\",\"grass\"]}"));
      check ("RFC 6902 A.8 test success (numeric 1.0 == 1)",
             runPatch ("{\"baz\":\"qux\",\"foo\":[\"a\",2,\"c\"]}",
                       "[{\"op\":\"test\",\"path\":\"/baz\",\"value\":\"qux\"},{\"op\":\"test\",\"path\":\"/foo/1\",\"value\":2.0}]",
                       "{\"baz\":\"qux\",\"foo\":[\"a\",2,\"c\"]}"));
      check ("RFC 6902 A.9 test failure raises PatchTestFailed",
             raisesCat (JsonPos.PatchTestFailed, fn () =>
               JsonPatch.apply (JsonPatch.fromJson (Json.parse "[{\"op\":\"test\",\"path\":\"/baz\",\"value\":\"bar\"}]"),
                                Json.parse "{\"baz\":\"qux\"}")));
      check ("RFC 6902 A.16 add array append -",
             runPatch ("{\"foo\":[\"bar\"]}", "[{\"op\":\"add\",\"path\":\"/foo/-\",\"value\":[\"abc\",\"def\"]}]",
                       "{\"foo\":[\"bar\",[\"abc\",\"def\"]]}"));
      check ("RFC 6902 rejects self-ancestor move",
             raisesCat (JsonPos.Patch, fn () =>
               JsonPatch.apply ([JsonPatch.Move {from = JsonPointer.parse "/a", path = JsonPointer.parse "/a/b"}],
                                Json.parse "{\"a\":{\"b\":1}}")));
      check ("RFC 6902 copy bomb rejected by maxPatchCopyNodes",
             raisesCat (JsonPos.Limit, fn () => JsonPatch.apply (bombPatch, bombDoc)));
      check ("RFC 6902 diff round-trip & array insert minimality",
             let
               val a = Json.parse "{\"a\":1,\"arr\":[1,2,3,4],\"drop\":true}"
               val b = Json.parse "{\"a\":2,\"arr\":[1,2,99,3,4],\"add\":\"x\"}"
               val p = JsonPatch.diff (a, b)
             in
               Json.equal (JsonPatch.apply (p, a), b) andalso List.length p = 4
               andalso Json.equal (JsonPatch.apply (JsonPatch.fromJson (JsonPatch.toJson p), a), b)
             end);
      (* RFC 7396 Appendix A *)
      check ("RFC 7396 A.1 replace",
             Json.equal (JsonPatch.applyMergePatch (Json.parse "{\"a\":\"z\"}", Json.parse "{\"a\":\"b\"}"),
                         Json.parse "{\"a\":\"z\"}"));
      check ("RFC 7396 A.2 delete via null",
             Json.equal (JsonPatch.applyMergePatch (Json.parse "{\"a\":null}", Json.parse "{\"a\":\"b\",\"c\":\"d\"}"),
                         Json.parse "{\"c\":\"d\"}"));
      check ("RFC 7396 A.3 replace array wholesale",
             Json.equal (JsonPatch.applyMergePatch (Json.parse "{\"a\":\"c\"}", Json.parse "{\"a\":[\"b\"]}"),
                         Json.parse "{\"a\":\"c\"}"));
      check ("RFC 7396 A.4 nested recursive merge",
             Json.equal (JsonPatch.applyMergePatch (Json.parse "{\"a\":{\"bb\":{\"ccc\":null}}}",
                                                    Json.parse "{\"a\":{\"bb\":{\"ccc\":1,\"ddd\":2}}}"),
                         Json.parse "{\"a\":{\"bb\":{\"ddd\":2}}}"));
      check ("RFC 7396 diffMergePatch round-trip",
             let
               val a = Json.parse "{\"a\":1,\"b\":{\"x\":10,\"y\":20}}"
               val b = Json.parse "{\"a\":1,\"b\":{\"x\":99,\"z\":30}}"
               val mp = JsonPatch.diffMergePatch (a, b)
             in Json.equal (JsonPatch.applyMergePatch (mp, a), b) end);
      check ("RFC 7396 merge patch preserves key order and handles delete-then-readd",
             let
               val target = Json.Object [("a", Json.int 1), ("b", Json.int 2)]
               val patch = Json.Object [("a", Json.Null), ("c", Json.int 3), ("a", Json.int 4)]
               val res = JsonPatch.applyMergePatch (patch, target)
             in res = Json.Object [("b", Json.int 2), ("c", Json.int 3), ("a", Json.int 4)] end);
      check ("O(N log N) diff / applyMergePatch / diffMergePatch on 800-key objects",
             let
               val a = Json.Object (List.tabulate (800, fn i => ("k" ^ Int.toString i, Json.int i)))
               val b = Json.Object (List.tabulate (800, fn i =>
                 if i = 400 then ("k400", Json.int 9999)
                 else if i = 799 then ("k800", Json.int 800)
                 else ("k" ^ Int.toString i, Json.int i)))
               val p = JsonPatch.diff (a, b)
               val mp = JsonPatch.diffMergePatch (a, b)
             in
               List.length p = 3
               andalso Json.equal (JsonPatch.apply (p, a), b)
               andalso Json.equal (JsonPatch.applyMergePatch (mp, a), b)
             end);
      check ("tail-recursive array set and patch add on 2000-element array",
             let
               val arr = Json.Array (List.tabulate (2000, Json.int))
               val arr1 = JsonPointer.set (JsonPointer.parse "/1999", Json.int ~1, arr)
               val arr2 = JsonPatch.apply ([JsonPatch.Add {path = JsonPointer.parse "/1500", value = Json.int 42}], arr1)
             in
               JsonPointer.get (JsonPointer.parse "/1999", arr1) = SOME (Json.int ~1)
               andalso JsonPointer.get (JsonPointer.parse "/1500", arr2) = SOME (Json.int 42)
               andalso JsonPointer.get (JsonPointer.parse "/2000", arr2) = SOME (Json.int ~1)
             end)
    end

  (* 3. RFC 8785 JCS Canonicalization *)
  fun testRfc8785Jcs () =
    let
      fun jcs s = Json.encodeCanonical (Json.parse s)
      (* RFC 8785 §3.2.3 sorting test: \r (0x0D) < "1" (0x31) < "€" (U+20AC) < "😀" (U+D83D U+DE00) < "\uFB33" (0xFB33) *)
      val sortIn = "{\"\\uFB33\":1,\"\\uD83D\\uDE00\":2,\"\\u20AC\":3,\"1\":4,\"\\r\":5}"
      val sortExp = "{\"\\r\":5,\"1\":4,\"\226\130\172\":3,\"\240\159\152\128\":2,\"\239\172\179\":1}"
    in
      check ("JCS numbers: -0.0 -> 0", jcs "-0.0" = "0");
      check ("JCS numbers: 1e20 fixed", jcs "1e20" = "100000000000000000000");
      check ("JCS numbers: 1e21 scientific", jcs "1e21" = "1e+21");
      check ("JCS numbers: 0.000001 fixed", jcs "0.000001" = "0.000001");
      check ("JCS numbers: 0.0000001 scientific", jcs "0.0000001" = "1e-7");
      check ("JCS numbers: 333333333.33333329", jcs "333333333.33333329" = "333333333.3333333");
      check ("JCS numbers: 1E30 -> 1e+30", jcs "1E30" = "1e+30");
      check ("JCS numbers: 4.50 -> 4.5", jcs "4.50" = "4.5");
      check ("JCS numbers: 2e-3 -> 0.002", jcs "2e-3" = "0.002");
      check ("JCS numbers: 0.000000000000000000000000001 -> 1e-27",
             jcs "0.000000000000000000000000001" = "1e-27");
      check ("JCS numbers: subnormal 5e-324", jcs "5e-324" = "5e-324");
      check ("JCS numbers: maxFinite", jcs "1.7976931348623157e+308" = "1.7976931348623157e+308");
      check ("JCS UTF-16 key ordering (U+1F600 before U+FB33)", jcs sortIn = sortExp);
      check ("JCS lowercase control escape \\u000b", jcs "\"\\u000B\"" = "\"\\u000b\"");
      check ("JCS rejects NaN / Infinity",
             raisesCat (JsonPos.Canonical, fn () => Json.encodeCanonical (Json.Number "NaN"))
             andalso raisesCat (JsonPos.Canonical, fn () => Json.encodeCanonical (Json.Number "Infinity")))
    end

  (* 4. RFC 9535 JSONPath *)
  fun testRfc9535JsonPath () =
    let
      val doc = Json.parse (
        "{\n"
        ^ "  \"store\": {\n"
        ^ "    \"book\": [\n"
        ^ "      {\"author\": \"Nigel\", \"price\": 8.95, \"flag\": false},\n"
        ^ "      {\"author\": \"Evelyn\", \"price\": 12.99, \"isbn\": \"0-553\"},\n"
        ^ "      {\"author\": \"Herman\", \"price\": 8.99, \"title\": \"Moby\"}\n"
        ^ "    ],\n"
        ^ "    \"bicycle\": {\"color\": \"red\", \"price\": 399}\n"
        ^ "  },\n"
        ^ "  \"a'b\": [10, 20, 30, 40, 50]\n"
        ^ "}")
      fun q s = JsonPath.query (JsonPath.parse s, doc)
      fun qn s = JsonPath.queryNodes (JsonPath.parse s, doc)
    in
      check ("RFC 9535 dot & index",
             q "$.store.book[1].author" = [Json.String "Evelyn"]);
      check ("RFC 9535 negative index",
             q "$.store.book[-1].author" = [Json.String "Herman"]);
      check ("RFC 9535 negative step slice [4:1:-2]",
             q "$[\"a'b\"][4:1:-2]" = [Json.Number "50", Json.Number "30"]);
      check ("RFC 9535 reverse slice [::-1]",
             q "$['a\\'b'][::-1]" = [Json.Number "50", Json.Number "40", Json.Number "30", Json.Number "20", Json.Number "10"]);
      check ("RFC 9535 zero step slice [::0] -> []",
             q "$[\"a'b\"][::0]" = []);
      check ("RFC 9535 descendant ..price",
             List.length (q "$..price") = 4);
      check ("RFC 9535 NodesType truthiness: @.flag is true even when value is false",
             List.length (q "$.store.book[?@.flag]") = 1);
      check ("RFC 9535 ValueType comparison: @.flag == false",
             List.length (q "$.store.book[?@.flag == false]") = 1);
      check ("RFC 9535 Nothing == Nothing",
             List.length (q "$.store.book[?@.missing1 == @.missing2]") = 3);
      check ("RFC 9535 numeric comparison 8.95 < 10",
             List.length (q "$.store.book[?@.price < 10]") = 2);
      check ("RFC 9535 length() on Unicode emoji counts scalars = 1",
             JsonPath.query (JsonPath.parse "$[?length(@) == 1]", Json.parse "[\"\240\159\152\128\",\"ab\"]")
             = [Json.String "\240\159\152\128"]);
      check ("RFC 9535 count() & value()",
             List.length (q "$.store.book[?count(@.*) >= 3]") = 3);
      check ("RFC 9535 match() anchored & search() unanchored via lib/regex IRegexp",
             JsonPath.query (JsonPath.parse "$[?match(@, \"a.c\")]", Json.parse "[\"abc\",\"xabcy\",\"a\\nc\"]")
             = [Json.String "abc"]
             andalso JsonPath.query (JsonPath.parse "$[?search(@, \"a.c\")]", Json.parse "[\"abc\",\"xabcy\",\"a\\nc\"]")
             = [Json.String "abc", Json.String "xabcy"]);
      check ("RFC 9535 normalized path single-quote escaping",
             case qn "$[\"a'b\"][0]" of
               [{normalizedPath, value}] => normalizedPath = "$['a\\'b'][0]" andalso value = Json.Number "10"
             | _ => false);
      (* Strict RFC 9535 compile-time rejections *)
      check ("rejects leading space", raisesCat (JsonPos.Path, fn () => JsonPath.parse " $"));
      check ("rejects trailing space", raisesCat (JsonPos.Path, fn () => JsonPath.parse "$ "));
      check ("rejects -0 index", raisesCat (JsonPos.Path, fn () => JsonPath.parse "$[-0]"));
      check ("rejects leading zero index", raisesCat (JsonPos.Path, fn () => JsonPath.parse "$[01]"));
      check ("rejects > 2^53-1 index", raisesCat (JsonPos.Path, fn () => JsonPath.parse "$[9007199254740992]"));
      check ("rejects bare literal test", raisesCat (JsonPos.Path, fn () => JsonPath.parse "$[?true]"));
      check ("rejects ValueType func as test", raisesCat (JsonPos.Path, fn () => JsonPath.parse "$[?length(@.a)]"));
      check ("rejects LogicalType func in cmp", raisesCat (JsonPos.Path, fn () => JsonPath.parse "$[?match(@, \"a\") == true]"));
      check ("rejects non-singular query in cmp", raisesCat (JsonPos.Path, fn () => JsonPath.parse "$[?@.* == 1]"));
      check ("rejects !@.a == 1 precedence", raisesCat (JsonPos.Path, fn () => JsonPath.parse "$[?!@.a == 1]"))
    end

  val tests =
    Test.describe "json/rfc_suite"
      [Test.it "rfc6901-pointer" testRfc6901,
       Test.it "rfc6902-patch-and-rfc7396-merge" testRfc6902And7396,
       Test.it "rfc8785-jcs-canonicalization" testRfc8785Jcs,
       Test.it "rfc9535-jsonpath" testRfc9535JsonPath]
end

structure JsonRfcSuiteTestMain = Main (struct val name = "json/rfc_suite" val tests = JsonRfcSuiteTest.tests end)
val () = JsonRfcSuiteTestMain.main ()
