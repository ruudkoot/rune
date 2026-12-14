(* libraries: test/unit unicode pretty json *)
(* Tests for JsonBuild combinators, Pretty.doc semantic annotations, and
   JsonStream pull / 1-byte push / symmetric streaming writer. *)
structure JsonCombinatorsTest =
struct
  val check = Expect.that

  fun testJsonBuild () =
    let
      val v = JsonBuild.object [
        JsonBuild.field ("name", JsonBuild.str "rune"),
        JsonBuild.field ("version", JsonBuild.int 2),
        JsonBuild.field ("pi", JsonBuild.real 3.5),
        JsonBuild.field ("items", JsonBuild.array [JsonBuild.null, JsonBuild.bool true, JsonBuild.number "1e3"]),
        JsonBuild.optField ("skipped", NONE),
        JsonBuild.optField ("kept", SOME (JsonBuild.str "yes"))
      ]
      fun raisesCat (cat, f) =
        (ignore (f ()); false) handle JsonPos.JsonError e => #category e = cat
    in
      check ("JsonBuild builds valid object",
             Json.getField ("name", v) = SOME (Json.String "rune")
             andalso Json.getField ("skipped", v) = NONE
             andalso Json.getField ("kept", v) = SOME (Json.String "yes")
             andalso Json.getField ("pi", v) = SOME (Json.Number "3.5"));
      check ("JsonBuild.object rejects duplicate keys",
             raisesCat (JsonPos.DuplicateKey, fn () =>
               JsonBuild.object [JsonBuild.field ("a", JsonBuild.int 1), JsonBuild.field ("a", JsonBuild.int 2)]));
      check ("JsonBuild.str rejects invalid UTF-8",
             raisesCat (JsonPos.Utf8, fn () => JsonBuild.str "\255"));
      check ("JsonBuild.number rejects malformed number",
             raisesCat (JsonPos.Serialization, fn () => JsonBuild.number "01"));
      check ("JsonBuild.real rejects NaN and Inf",
             raisesCat (JsonPos.Serialization, fn () => JsonBuild.real (0.0 / 0.0))
             andalso raisesCat (JsonPos.Serialization, fn () => JsonBuild.real (1.0 / 0.0)))
    end

  fun testPrettyAndRoles () =
    let
      val v = Json.parse "{\"k\": [1, true, null, \"hi\"]}"
      val d = Json.toDoc JsonConfig.prettyEmit v
      val wide = Json.pretty 80 v
      val narrow = Json.pretty 12 v
      val pieces = Pretty.layout 80 d
      fun hasRole r =
        List.exists (fn Pretty.Begin role => role = r | _ => false) pieces
    in
      check ("pretty wide fits on single line", wide = "{\"k\": [1, true, null, \"hi\"]}");
      check ("pretty narrow breaks across lines and re-parses identically",
             String.isSubstring "\n" narrow andalso Json.equal (Json.parse narrow, v));
      check ("toDoc emits all semantic roles",
             hasRole Json.KeyRole andalso hasRole Json.NumberRole andalso hasRole Json.BoolRole
             andalso hasRole Json.NullRole andalso hasRole Json.StringRole andalso hasRole Json.PunctRole)
    end

  fun testStreamPushAndWriter () =
    let
      val src = "{\"emoji\":\"\\uD83D\\uDE00\",\"nums\":[1,2.5,-3e2],\"ok\":true,\"n\":null}"
      val pullEvs = List.map #1 (JsonStream.toList (JsonStream.fromString JsonConfig.rfc8259 src))
      (* Feed 1 byte at a time into pushDecoder *)
      val bytes = Byte.stringToBytes src
      val n = Word8Vector.length bytes
      fun feedOneByOne (i, dec, acc) =
        if i >= n then
          let val tail = JsonStream.finishPush dec
          in List.map #1 (List.revAppend (acc, tail)) end
        else
          let
            val sl = Word8VectorSlice.slice (bytes, i, SOME 1)
            val (evs, dec') = JsonStream.feed (dec, sl)
          in
            feedOneByOne (i + 1, dec', List.revAppend (evs, acc))
          end
      val pushEvs = feedOneByOne (0, JsonStream.pushDecoder JsonConfig.rfc8259, [])
      (* Replay events into streaming writer *)
      val out = ref []
      val w = JsonStream.writerToSink JsonConfig.compactEmit (fn s => out := s :: (!out))
      val () = List.app (fn ev => JsonStream.writeEvent (w, ev)) pullEvs
      val () = JsonStream.finishWriter w
      val written = String.concat (List.rev (!out))
      (* Invalid writer sequence rejected *)
      val badWrite =
        let val w2 = JsonStream.writerToSink JsonConfig.compactEmit (fn _ => ())
        in
          (JsonStream.writeEvent (w2, JsonStream.ArrayEnd); false)
          handle JsonPos.JsonError e => #category e = JsonPos.Serialization
        end
    in
      check ("1-byte push events match pull events identically", pushEvs = pullEvs);
      check ("streaming writer round-trips identically", Json.equal (Json.parse written, Json.parse src));
      check ("streaming writer rejects invalid event sequence", badWrite)
    end

  val tests =
    Test.describe "json/combinators"
      [Test.it "json-build" testJsonBuild,
       Test.it "pretty-and-roles" testPrettyAndRoles,
       Test.it "stream-push-and-writer" testStreamPushAndWriter]
end

structure JsonCombinatorsTestMain = Main (struct val name = "json/combinators" val tests = JsonCombinatorsTest.tests end)
val () = JsonCombinatorsTestMain.main ()
