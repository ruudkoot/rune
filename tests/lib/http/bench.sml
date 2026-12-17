(* libraries: test/unit binary collections unicode encoding idna uri digest calendar pretty json compress crypto pki net/addr net tls quic http *)
(* Deterministic micro-benchmark for lib/http (HPACK, HTTP/1.1, HTTP/2, Brotli)
   (docs/plans/lib/http.md, M10). *)
structure HttpBench =
struct
  val check = Expect.that

  fun benchCore () =
    let
      val enc = HttpHpack.newEncoder {maxTableSize = 4096, useHuffman = true}
      val dec = HttpHpack.newDecoder HttpLimits.defaults
      val hdrs = [
        {name = ":method", value = "GET", sensitive = false},
        {name = ":scheme", value = "https", sensitive = false},
        {name = ":authority", value = "bench.rune.dev", sensitive = false},
        {name = ":path", value = "/v1/resources/12345?expand=true", sensitive = false},
        {name = "accept-encoding", value = "gzip, deflate, br, zstd", sensitive = false},
        {name = "user-agent", value = "rune-http/1.0", sensitive = false}
      ]
      val hpackOk = ref true
      fun lpHpack 0 = ()
        | lpHpack k =
            let val b = HttpHpack.encode (enc, hdrs)
                val d = HttpHpack.decode (dec, b)
            in if length d <> 6 then hpackOk := false else (); lpHpack (k - 1) end
      val () = lpHpack 200

      val html = Byte.stringToBytes (String.concat (List.tabulate (100, fn i =>
        "<div class=\"row\">Benchmark item " ^ Int.toString i ^ " application/json</div>\n")))
      val brComp = HttpBody.compressBytes (HttpBody.Br, html)
      val brDec = HttpBody.decompressBytes {encoding = HttpBody.Br, maxBytes = 65536} brComp
      val gzComp = HttpBody.compressBytes (HttpBody.Gzip, html)
      val gzDec = HttpBody.decompressBytes {encoding = HttpBody.Gzip, maxBytes = 65536} gzComp
    in
      check ("200 HPACK header-block roundtrips + Brotli/Gzip HTML benchmark",
             !hpackOk andalso brDec = html andalso gzDec = html
             andalso Word8Vector.length brComp < Word8Vector.length html div 4)
    end

  val tests = Test.describe "http/bench" [Test.it "hpack-and-brotli-bench" benchCore]
end

structure HttpBenchMain = Main (struct val name = "http/bench" val tests = HttpBench.tests end)
val () = HttpBenchMain.main ()
