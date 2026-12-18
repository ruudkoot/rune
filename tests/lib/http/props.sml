(* libraries: test/unit test/property binary collections unicode encoding idna uri digest calendar pretty json compress crypto pki net/addr net tls quic http *)
(* QuickCheck property tests for lib/http: HPACK, QPACK, Brotli/Gzip/Deflate/
   Zstd, URL query, and WebSocket framing (docs/plans/lib/http.md, M10). *)
structure HttpPropsTests =
struct
  val cfg = {
    tests = 30, maxSize = 32, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261215 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val arbAsciiStr : string Arb.arb = {
    gen = Gen.map (fn cs => String.implode (List.map Char.chr cs))
            (Gen.listOf (Gen.intRange (0, 48)) (Gen.intRange (32, 126))),
    co = Co.string,
    show = fn s => "\"" ^ s ^ "\"",
    eq = SOME (op=)
  }

  val arbTokenStr : string Arb.arb = {
    gen = Gen.map (fn cs => String.implode (List.map (fn i => Char.chr (97 + i)) cs))
            (Gen.listOf (Gen.intRange (1, 20)) (Gen.intRange (0, 25))),
    co = Co.string,
    show = fn s => s,
    eq = SOME (op=)
  }

  val arbBytes : Word8Vector.vector Arb.arb = {
    gen = Gen.map (fn xs => Word8Vector.fromList (List.map Word8.fromInt xs))
            (Gen.listOf (Gen.intRange (0, 128)) (Gen.intRange (0, 255))),
    co = Co.string o Byte.bytesToString,
    show = fn v => "bytes(" ^ Int.toString (Word8Vector.length v) ^ ")",
    eq = SOME (op=)
  }

  fun propHpack () =
    Expect.that ("HPACK Huffman + dynamic table roundtrip",
      Check.passed (Check.check cfg "http-hpack" (Prop.forAll (Arb.pair (arbTokenStr, arbAsciiStr)) (fn (k, v) =>
        let
          val enc = HttpHpack.newEncoder {maxTableSize = 4096, useHuffman = true}
          val dec = HttpHpack.newDecoder HttpLimits.defaults
          val fs = [{name = ":method", value = "GET", sensitive = false}, {name = k, value = v, sensitive = false}]
          val blk1 = HttpHpack.encode (enc, fs)
          val blk2 = HttpHpack.encode (enc, fs)
          val d1 = HttpHpack.decode (dec, blk1)
          val d2 = HttpHpack.decode (dec, blk2)
        in Prop.holds (d1 = [(":method", "GET"), (k, v)] andalso d2 = d1) end))))

  fun propQpack () =
    Expect.that ("QPACK field section roundtrip",
      Check.passed (Check.check cfg "http-qpack" (Prop.forAll (Arb.pair (arbTokenStr, arbAsciiStr)) (fn (k, v) =>
        let
          val enc = HttpQpack.newEncoder {maxTableCapacity = 4096, maxBlockedStreams = 4, useHuffman = true}
          val dec = HttpQpack.newDecoder HttpLimits.defaults
          val fs = [{name = ":status", value = "200", sensitive = false}, {name = k, value = v, sensitive = false}]
          val blk = HttpQpack.encodeFieldSection (enc, {streamId = IntInf.fromInt 0, fields = fs})
        in Prop.holds (HttpQpack.decodeFieldSection (dec, {streamId = IntInf.fromInt 0, block = blk}) = HttpQpack.Decoded [(":status", "200"), (k, v)]) end))))

  fun propQuery () =
    Expect.that ("URL query encode/decode roundtrip",
      Check.passed (Check.check cfg "http-query" (Prop.forAll (Arb.pair (arbTokenStr, arbAsciiStr)) (fn (k, v) =>
        Prop.holds (HttpBody.parseQuery (HttpBody.encodeQuery [(k, v)]) = [(k, v)])))))

  fun propEncodings () =
    Expect.that ("Brotli + Gzip + Deflate + Zstd content-coding roundtrip",
      Check.passed (Check.check cfg "http-encodings" (Prop.forAll arbBytes (fn data =>
        Prop.holds (List.all (fn enc =>
          HttpBody.decompressBytes {encoding = enc, maxBytes = 65536} (HttpBody.compressBytes (enc, data)) = data)
          [HttpBody.Gzip, HttpBody.Deflate, HttpBody.Br, HttpBody.Zstd])))))

  fun propWebSocket () =
    let val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "ws-prop")
    in
      Expect.that ("WebSocket masked frame encode/decode roundtrip",
        Check.passed (Check.check cfg "http-ws" (Prop.forAll arbBytes (fn data =>
          let
            val wire = HttpWs.encodeMessage {asClient = true, rng = rng} (HttpWs.BinaryMsg data)
            val dec = HttpWs.newDecoder {isServer = true, maxMessageBytes = 65536}
          in Prop.holds (HttpWs.feed (dec, Word8VectorSlice.full wire) = [HttpWs.BinaryMsg data]) end))))
    end

  val tests =
    Test.describe "http/props"
      [Test.it "hpack-roundtrip" propHpack,
       Test.it "qpack-roundtrip" propQpack,
       Test.it "query-roundtrip" propQuery,
       Test.it "content-encodings-roundtrip" propEncodings,
       Test.it "websocket-roundtrip" propWebSocket]
end

structure HttpPropsMain = Main (struct val name = "http/props" val tests = HttpPropsTests.tests end)
val () = HttpPropsMain.main ()
