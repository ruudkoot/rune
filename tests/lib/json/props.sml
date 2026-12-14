(* libraries: test/unit test/property random unicode json *)
(* Property-based QuickCheck laws for lib/json (docs/plans/lib/json.md, M9). *)
structure JsonPropsTest =
struct
  val check = Expect.that

  fun drawString g =
    let
      val (len, g) = Random.int (0, 8) g
      fun go (0, g, acc) = (Utf8.implode (List.rev acc), g)
        | go (k, g, acc) =
            let
              val (which, g) = Random.int (0, 4) g
              val (cp, g) =
                case which of
                  0 => Random.int (0x20, 0x7E) g
                | 1 => Random.int (0x00, 0x1F) g
                | 2 => Random.int (0x80, 0x7FF) g
                | 3 => Random.int (0xE000, 0xFFFF) g
                | _ => Random.int (0x10000, 0x10FFFF) g
            in go (k - 1, g, cp :: acc) end
    in
      go (len, g, [])
    end

  fun drawKey g =
    let
      val (which, g) = Random.int (0, 3) g
    in
      case which of
        0 => let val (k, g) = Random.int (0, 6) g in ("k" ^ Int.toString k, g) end
      | 1 => ("a/b~c", g)
      | 2 => ("\240\159\152\128", g)
      | _ => drawString g
    end

  fun drawValue (depth, g) =
    let
      val (tag, g) = Random.int (0, if depth <= 0 then 4 else 6) g
    in
      case tag of
        0 => (Json.Null, g)
      | 1 => let val (b, g) = Random.int (0, 1) g in (Json.Bool (b = 1), g) end
      | 2 => let val (n, g) = Random.int (~50000, 50000) g in (Json.int n, g) end
      | 3 =>
          let val (s, g) = drawString g in (Json.String s, g) end
      | 4 =>
          let
            val (n, g) = Random.int (0, 4) g
            fun go (0, g, acc) = (Json.Array (List.rev acc), g)
              | go (k, g, acc) =
                  let val (v, g) = drawValue (depth - 1, g)
                  in go (k - 1, g, v :: acc) end
          in go (n, g, []) end
      | _ =>
          let
            val (n, g) = Random.int (0, 4) g
            fun go (0, g, acc) = (Json.Object (List.rev acc), g)
              | go (k, g, acc) =
                  let
                    val (key, g) = drawKey g
                    val (v, g) = drawValue (depth - 1, g)
                  in
                    if List.exists (fn (k0, _) => k0 = key) acc then go (k - 1, g, acc)
                    else go (k - 1, g, (key, v) :: acc)
                  end
          in go (n, g, []) end
    end

  fun utf16List (s : string) : int list =
    let
      val n = size s
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          case Utf8.decode (s, i) of
            SOME (cp, k) =>
              if cp < 0x10000 then go (i + k, cp :: acc)
              else
                let val u = cp - 0x10000
                in go (i + k, (0xDC00 + (u mod 0x400)) :: (0xD800 + (u div 0x400)) :: acc) end
          | NONE => go (i + 1, Char.ord (String.sub (s, i)) :: acc)
    in go (0, []) end

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (a :: xs, b :: ys) =
        case Int.compare (a, b) of EQUAL => cmpIntList (xs, ys) | ord => ord

  fun checkUtf16Sorted (Json.Object ms) =
        let
          fun ordered ((k1, _) :: (rest as (k2, _) :: _)) =
                cmpIntList (utf16List k1, utf16List k2) <> GREATER
                andalso ordered rest
            | ordered _ = true
        in ordered ms andalso List.all (fn (_, v) => checkUtf16Sorted v) ms end
    | checkUtf16Sorted (Json.Array xs) = List.all checkUtf16Sorted xs
    | checkUtf16Sorted _ = true

  fun testRoundTripAndJcsIdempotence () =
    let
      fun loop (0, _) = true
        | loop (n, g) =
            let
              val (v, g) = drawValue (3, g)
              val compact = Json.encodeWith JsonConfig.compactEmit v
              val pretty = Json.pretty 40 v
              val jcs1 = Json.encodeCanonical v
              val jcsParsed = Json.parse jcs1
              val jcs2 = Json.encodeCanonical jcsParsed
            in
              Json.equal (Json.parse compact, v)
              andalso Json.equal (Json.parse pretty, v)
              andalso Json.equal (jcsParsed, v)
              andalso jcs1 = jcs2
              andalso checkUtf16Sorted jcsParsed
              andalso loop (n - 1, g)
            end
    in
      check ("200 random values: compact, pretty, JCS idempotence & UTF-16 key order",
             loop (200, Random.fromSeed 0w101))
    end

  fun testPatchDiffRoundTrip () =
    let
      fun loop (0, _) = true
        | loop (n, g) =
            let
              val (a, g) = drawValue (3, g)
              val (b, g) = drawValue (3, g)
              val p = JsonPatch.diff (a, b)
              val applied = JsonPatch.apply (p, a)
              val docApplied = JsonDoc.toValue (JsonDoc.applyPatch (JsonDoc.parse (Json.encodeIndented 2 a), p))
            in
              Json.equal (applied, b)
              andalso Json.equal (docApplied, b)
              andalso loop (n - 1, g)
            end
    in
      check ("200 random pairs: RFC 6902 diff/apply & lossless JsonDoc.applyPatch round-trip",
             loop (200, Random.fromSeed 0w202))
    end

  fun testOneBytePushAndCstIdentity () =
    let
      fun pushAll (bytes : Word8Vector.vector) =
        let
          val n = Word8Vector.length bytes
          fun go (i, dec, acc) =
            if i >= n then List.revAppend (acc, JsonStream.finishPush dec)
            else
              let
                val sl = Word8VectorSlice.slice (bytes, i, SOME 1)
                val (evs, dec') = JsonStream.feed (dec, sl)
              in go (i + 1, dec', List.revAppend (evs, acc)) end
        in go (0, JsonStream.pushDecoder JsonConfig.rfc8259, []) end
      fun loop (0, _) = true
        | loop (n, g) =
            let
              val (v, g) = drawValue (3, g)
              val s = Json.encodeIndented 2 v ^ "\n"
              val bytes = Byte.stringToBytes s
              val pullEvs = JsonStream.toList (JsonStream.fromBytes JsonConfig.rfc8259 bytes)
              val pushEvs = pushAll bytes
              val doc = JsonDoc.parse s
              val st = JsonDoc.diffStats doc
            in
              pullEvs = pushEvs
              andalso JsonDoc.toString doc = s
              andalso #preservedBytes st = #totalBytes st
              andalso loop (n - 1, g)
            end
    in
      check ("100 random docs: 1-byte push invariance & lossless CST identity",
             loop (100, Random.fromSeed 0w303))
    end

  fun testCursorDocEquivalence () =
    let
      fun loop (0, _) = true
        | loop (n, g) =
            let
              val (v1, g) = drawValue (2, g)
              val (v2, g) = drawValue (2, g)
              val (v3, g) = drawValue (2, g)
              val s = Json.encodeIndented 2 (Json.Object [("a", v1), ("b", v2), ("c", v3)]) ^ "\n"
              val d0 = JsonDoc.parse s
              val dViaDoc = JsonDoc.set (d0, JsonPointer.parse "/b", Json.String "updated")
              val c0 = JsonCursor.fromDoc d0
              val cb = valOf (JsonCursor.downKey (c0, "b"))
              val dViaCursor = JsonCursor.toDoc (JsonCursor.replaceValue (Json.String "updated") cb)
              val st = JsonDoc.diffStats dViaDoc
            in
              JsonDoc.toString dViaDoc = JsonDoc.toString dViaCursor
              andalso Json.equal (Json.parse (JsonDoc.toString dViaDoc),
                                  Json.Object [("a", v1), ("b", Json.String "updated"), ("c", v3)])
              andalso #preservedBytes st > 0
              andalso loop (n - 1, g)
            end
    in
      check ("100 random objects: JsonCursor.replaceValue equals JsonDoc.set byte-for-byte",
             loop (100, Random.fromSeed 0w404))
    end

  val tests =
    Test.describe "json/props"
      [Test.it "roundtrip-and-jcs-idempotence" testRoundTripAndJcsIdempotence,
       Test.it "rfc6902-diff-apply-roundtrip" testPatchDiffRoundTrip,
       Test.it "one-byte-push-and-cst-identity" testOneBytePushAndCstIdentity,
       Test.it "cursor-doc-equivalence" testCursorDocEquivalence]
end

structure JsonPropsTestMain = Main (struct val name = "json/props" val tests = JsonPropsTest.tests end)
val () = JsonPropsTestMain.main ()
