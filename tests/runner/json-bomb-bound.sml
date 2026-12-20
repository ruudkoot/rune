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
  fun raisesJson (name : string) (cats : JsonPos.error_category list) (f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn JsonPos.JsonError e => List.exists (fn c => #category e = c) cats | _ => false
    }

  fun main () =
    let
      val arrBomb = BombHarness.repeatStr ("[", 50000) ^ BombHarness.repeatStr ("]", 50000)
      val objBomb = BombHarness.repeatStr ("{\"a\":", 5000) ^ "1" ^ BombHarness.repeatStr ("}", 5000)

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
      val bigStr = "\"" ^ BombHarness.repeatStr ("a", 5000) ^ "\""
      val bigNum = "1" ^ BombHarness.repeatStr ("0", 200)

      val arrFlood = "[" ^ String.concatWith "," (List.tabulate (250, fn _ => "1")) ^ "]"
      val objFlood = "{" ^ String.concatWith "," (List.tabulate (250, fn i => "\"k" ^ Int.toString i ^ "\":1")) ^ "}"
      val inFlood = BombHarness.repeatStr (" ", 9000) ^ "1"

      val copyDoc = Json.parse "{\"a\":[1,2]}"
      val copyPatch =
        List.concat (List.tabulate (25, fn i =>
          let val src = if i = 0 then "/a" else "/k" ^ Int.toString (i - 1)
              val dst = "/k" ^ Int.toString i
          in [JsonPatch.Add {path = JsonPointer.parse dst, value = Json.Array []},
              JsonPatch.Copy {from = JsonPointer.parse src, path = JsonPointer.parse (dst ^ "/-")},
              JsonPatch.Copy {from = JsonPointer.parse src, path = JsonPointer.parse (dst ^ "/-")}] end))

      val evilDoc = Json.Array [Json.String (BombHarness.repeatStr ("a", 400) ^ "!")]
    in
      BombHarness.runSuite {
        suite = "json-bomb-bound",
        checks = [
          ("deep-array-nesting", fn () => raisesJson "deep-array-nesting" [JsonPos.Limit] (fn () => Json.parse arrBomb)),
          ("deep-object-nesting", fn () => raisesJson "deep-object-nesting" [JsonPos.Limit] (fn () => Json.parse objBomb)),
          ("giant-string", fn () => raisesJson "giant-string" [JsonPos.Limit] (fn () => Json.parseWith smallCfg bigStr)),
          ("giant-number", fn () => raisesJson "giant-number" [JsonPos.Limit] (fn () => Json.parseWith smallCfg bigNum)),
          ("array-item-flood", fn () => raisesJson "array-item-flood" [JsonPos.Limit] (fn () => Json.parseWith smallCfg arrFlood)),
          ("object-member-flood", fn () => raisesJson "object-member-flood" [JsonPos.Limit] (fn () => Json.parseWith smallCfg objFlood)),
          ("input-byte-flood", fn () => raisesJson "input-byte-flood" [JsonPos.Limit] (fn () => Json.parseWith smallCfg inFlood)),
          ("rfc6902-copy-bomb-value", fn () => raisesJson "rfc6902-copy-bomb-value" [JsonPos.Limit] (fn () => JsonPatch.apply (copyPatch, copyDoc))),
          ("rfc6902-copy-bomb-cst", fn () => raisesJson "rfc6902-copy-bomb-cst" [JsonPos.Limit] (fn () => JsonDoc.applyPatch (JsonDoc.parse "{\"a\":[1,2]}", copyPatch))),
          ("unclosed-block-comment", fn () => raisesJson "unclosed-block-comment" [JsonPos.Lexical] (fn () => Json.parseWith JsonConfig.jsonc "/* unclosed")),
          ("invalid-utf8", fn () => raisesJson "invalid-utf8" [JsonPos.Utf8] (fn () => Json.parse "\"\255\254\"")),
          ("lone-high-surrogate", fn () => raisesJson "lone-high-surrogate" [JsonPos.Utf8] (fn () => Json.parse "\"\\uD800\"")),
          ("lone-low-surrogate", fn () => raisesJson "lone-low-surrogate" [JsonPos.Utf8] (fn () => Json.parse "\"\\uDC00\"")),
          ("jsonpath-redos-linear", fn () => List.null (JsonPath.query (JsonPath.parse "$[?match(@, \"(a+)+b\")]", evilDoc)))
        ]
      }
    end
end

val () = JsonBombBound.main ()
