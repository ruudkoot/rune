(* M11 capped-heap bomb-resistance proof: verifies all 7 adversarial JSON bomb
   classes are cleanly rejected with JsonPos.JsonError inside a hard 16 MiB VM
   heap cap (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. deep-array-nesting: 50,000 nested '[' arrays
     2. deep-object-nesting: 5,000 nested '{"a":' objects
     3. giant-string-and-number-dos: exceeding maxStringBytes / maxNumberBytes
     4. member-and-item-floods: maxObjectMembers, maxArrayItems, maxInputBytes
     5. rfc6902-exponential-copy-bomb: 25 chained copy ops (> 3e7 nodes)
     6. malformed-utf8-surrogates-unclosed-comment
     7. jsonpath-redos-linear-time: (a+)+b via lib/regex I-Regexp NFA *)
structure JsonBombBound =
struct
  fun raisesJson (cats : JsonPos.error_category list) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle JsonPos.JsonError e => List.exists (fn c => #category e = c) cats

  fun repeatStr (s : string, n : int) : string =
    String.concat (List.tabulate (n, fn _ => s))

  fun main () =
    let
      (* 1. Deep array nesting (50,000 levels) *)
      val arrBomb = repeatStr ("[", 50000) ^ repeatStr ("]", 50000)
      val b1 = raisesJson [JsonPos.Limit] (fn () => Json.parse arrBomb)

      (* 2. Deep object nesting (5,000 levels) *)
      val objBomb = repeatStr ("{\"a\":", 5000) ^ "1" ^ repeatStr ("}", 5000)
      val b2 = raisesJson [JsonPos.Limit] (fn () => Json.parse objBomb)

      (* 3. Giant string & number literal DoS *)
      val smallLim : JsonConfig.limits = {
        maxDepth = SOME 64,
        maxStringBytes = SOME 4096,
        maxNumberBytes = SOME 128,
        maxArrayItems = SOME 200,
        maxObjectMembers = SOME 200,
        maxInputBytes = SOME 8192,
        maxPatchCopyNodes = SOME 5000
      }
      val smallCfg = JsonConfig.withLimits smallLim JsonConfig.rfc8259
      val bigStr = "\"" ^ repeatStr ("a", 5000) ^ "\""
      val bigNum = "1" ^ repeatStr ("0", 200)
      val b3a = raisesJson [JsonPos.Limit] (fn () => Json.parseWith smallCfg bigStr)
      val b3b = raisesJson [JsonPos.Limit] (fn () => Json.parseWith smallCfg bigNum)

      (* 4. Object-member, array-item & input-byte floods *)
      val arrFlood = "[" ^ String.concatWith "," (List.tabulate (250, fn _ => "1")) ^ "]"
      val objFlood = "{" ^ String.concatWith "," (List.tabulate (250, fn i => "\"k" ^ Int.toString i ^ "\":1")) ^ "}"
      val inFlood = repeatStr (" ", 9000) ^ "1"
      val b4a = raisesJson [JsonPos.Limit] (fn () => Json.parseWith smallCfg arrFlood)
      val b4b = raisesJson [JsonPos.Limit] (fn () => Json.parseWith smallCfg objFlood)
      val b4c = raisesJson [JsonPos.Limit] (fn () => Json.parseWith smallCfg inFlood)

      (* 5. RFC 6902 exponential copy bomb (25 chained doublings = >3.3e7 nodes) *)
      val copyDoc = Json.parse "{\"a\":[1,2]}"
      val copyPatch =
        List.concat (List.tabulate (25, fn i =>
          let val src = if i = 0 then "/a" else "/k" ^ Int.toString (i - 1)
              val dst = "/k" ^ Int.toString i
          in [JsonPatch.Add {path = JsonPointer.parse dst, value = Json.Array []},
              JsonPatch.Copy {from = JsonPointer.parse src, path = JsonPointer.parse (dst ^ "/-")},
              JsonPatch.Copy {from = JsonPointer.parse src, path = JsonPointer.parse (dst ^ "/-")}] end))
      val b5a = raisesJson [JsonPos.Limit] (fn () => JsonPatch.apply (copyPatch, copyDoc))
      val b5b = raisesJson [JsonPos.Limit] (fn () => JsonDoc.applyPatch (JsonDoc.parse "{\"a\":[1,2]}", copyPatch))

      (* 6. Unclosed block comment, malformed UTF-8 & lone surrogates *)
      val b6a = raisesJson [JsonPos.Lexical] (fn () => Json.parseWith JsonConfig.jsonc "/* unclosed")
      val b6b = raisesJson [JsonPos.Utf8] (fn () => Json.parse "\"\255\254\"")
      val b6c = raisesJson [JsonPos.Utf8] (fn () => Json.parse "\"\\uD800\"")
      val b6d = raisesJson [JsonPos.Utf8] (fn () => Json.parse "\"\\uDC00\"")

      (* 7. JSONPath ReDoS pattern (a+)+b via lib/regex linear-time NFA *)
      val evilDoc = Json.Array [Json.String (repeatStr ("a", 400) ^ "!")]
      val b7 = List.null (JsonPath.query (JsonPath.parse "$[?match(@, \"(a+)+b\")]", evilDoc))

      val checks = [
        ("deep-array-nesting", b1),
        ("deep-object-nesting", b2),
        ("giant-string", b3a),
        ("giant-number", b3b),
        ("array-item-flood", b4a),
        ("object-member-flood", b4b),
        ("input-byte-flood", b4c),
        ("rfc6902-copy-bomb-value", b5a),
        ("rfc6902-copy-bomb-cst", b5b),
        ("unclosed-block-comment", b6a),
        ("invalid-utf8", b6b),
        ("lone-high-surrogate", b6c),
        ("lone-low-surrogate", b6d),
        ("jsonpath-redos-linear", b7)
      ]
      val failed = List.filter (fn (_, ok) => not ok) checks
    in
      if List.null failed then
        print ("PASS json-bomb-bound: all " ^ Int.toString (List.length checks) ^ " bomb checks passed under 16 MiB heap\n")
      else
        (print ("FAIL json-bomb-bound: failed=" ^ String.concatWith "," (List.map #1 failed) ^ "\n");
         OS.Process.exit OS.Process.failure)
    end
end

val () = JsonBombBound.main ()
