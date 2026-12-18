(* libraries: test/unit json json/path *)
(* -O2 --count benchmarks for lib/json (docs/plans/lib/json.md, M12):
   1. JsonStream NDJSON fold over 10,000 records
   2. Json.parse + RFC 8785 JCS encodeCanonical on a 500-entry object graph
   3. JsonPatch.diff + apply and RFC 9535 JsonPath.query
   4. JsonDoc 1-key surgical update on a 1,000-entry commented JSONC config *)
structure JsonBenchTest =
struct
  val check = Expect.that

  fun makeNdjson (n : int) : string =
    String.concat (List.tabulate (n, fn i =>
      "{\"id\":" ^ Int.toString i ^ ",\"svc\":\"api\",\"ok\":true,\"ms\":" ^ Int.toString (i mod 50) ^ "}\n"))

  fun makeConfig (n : int) : string =
    let
      fun one i =
        let val s = Int.toString i
            val comma = if i + 1 < n then "," else ""
        in
          "  // Service entry " ^ s ^ "\n"
          ^ "  \"svc_" ^ s ^ "\": {\"host\": \"h" ^ s ^ ".internal\", \"port\": "
          ^ Int.toString (8000 + i) ^ ", \"enabled\": true}" ^ comma ^ " // live\n"
        end
    in
      "{\n" ^ String.concat (List.tabulate (n, one)) ^ "}\n"
    end

  val tests = [
    Test.it "bench 1: JsonStream NDJSON fold over 5,000 records" (fn () =>
      let
        val src = makeNdjson 5000
        val count =
          JsonStream.fold
            (fn (JsonStream.ObjectStart, _, acc) => acc + 1 | (_, _, acc) => acc)
            0 (JsonStream.fromStringMode JsonStream.Ndjson JsonConfig.rfc8259 src)
      in
        check ("streamed 5,000 NDJSON records", count = 5000)
      end),

    Test.it "bench 2: Json.parse + RFC 8785 JCS encodeCanonical on 500-entry graph" (fn () =>
      let
        val src = makeConfig 500
        val v = Json.parseWith JsonConfig.jsonc src
        val jcs = Json.encodeCanonical v
      in
        check ("canonicalized non-empty", String.size jcs > 20000);
        check ("round-trip spot check",
               Json.getIn (["svc_250", "port"], Json.parse jcs) = SOME (Json.Number "8250"))
      end),

    Test.it "bench 3: JsonPatch.diff/apply and RFC 9535 JsonPath.query" (fn () =>
      let
        val a = Json.parseWith JsonConfig.jsonc (makeConfig 200)
        val b = JsonPointer.set (JsonPointer.parse "/svc_100/port", Json.int 9999, a)
        val p = JsonPatch.diff (a, b)
        val applied = JsonPatch.apply (p, a)
        val hits = JsonPath.query (JsonPath.parse "$[?@.port >= 8190].port", applied)
      in
        check ("1-op minimal diff round-trips", List.length p = 1 andalso Json.equal (applied, b));
        check ("RFC 9535 filter finds 11 hits", List.length hits = 11)
      end),

    Test.it "bench 4: JsonDoc 1-key surgical edit on 1,000-entry commented JSONC config" (fn () =>
      let
        val src = makeConfig 1000
        val d0 = JsonDoc.parseWith JsonConfig.jsonc src
        val d1 = JsonDoc.set (d0, JsonPointer.parse "/svc_500/port", Json.int 9999)
        val out = JsonDoc.toString d1
        val st = JsonDoc.diffStats d1
      in
        check ("patched svc_500 port keeping inline comment",
               String.isSubstring "\"svc_500\": {\"host\": \"h500.internal\", \"port\": 9999, \"enabled\": true}, // live\n" out);
        check ("preserved > 99% of bytes", #preservedBytes st * 100 >= #totalBytes st * 99);
        check ("rewrittenNodes = 1", #rewrittenNodes st = 1)
      end)
  ]

  val suite = Test.describe "json/bench" tests
end

structure JsonBenchMain = Main (struct val name = "json/bench" val tests = JsonBenchTest.suite end)
val () = JsonBenchMain.main ()
