(* M11 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of NDJSON through JsonStream.fromChunksMode Ndjson +
   JsonStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying O(depth) constant
   live memory (docs/plans/lib/json.md, M11). *)
structure JsonStreamBound =
struct
  val oneRecord =
    "{\"id\":123456,\"level\":\"info\",\"service\":\"rune-json\",\"tags\":[\"fast\",\"stream\"],\"ok\":true}\n"
  val chunkBytes = Byte.stringToBytes (BombHarness.repeatStr (oneRecord, 160))

  fun main () =
    let
      val targetBytes = BombHarness.parseTargetBytes {
        defaultBytes = IntInf.fromInt (32 * 1024 * 1024),
        args = CommandLine.arguments ()
      }
      val feed = StreamBound.makeChunkRefill {
        header = NONE,
        chunk = chunkBytes,
        footer = NONE,
        targetBytes = targetBytes
      }
      val cfg = JsonConfig.withLimits JsonConfig.unlimited JsonConfig.rfc8259
      val r = JsonStream.fromChunksMode JsonStream.Ndjson cfg (#refill feed)
      val (objs, keys, maxOff) =
        JsonStream.fold
          (fn (JsonStream.ObjectStart, sp, (o0, k0, m)) => (o0 + 1, k0, IntInf.max (m, #byteOffset (#endPos sp)))
            | (JsonStream.ObjectKey _, sp, (o0, k0, m)) => (o0, k0 + 1, IntInf.max (m, #byteOffset (#endPos sp)))
            | (_, sp, (o0, k0, m)) => (o0, k0, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, 0, IntInf.fromInt 0) r
      val expectedObjs = (#targetChunks feed) * 160
      val sent = #totalBytes feed ()
      val ok =
        objs = expectedObjs
        andalso keys = expectedObjs * 5
        andalso IntInf.>= (sent, targetBytes)
        andalso IntInf.>= (maxOff, IntInf.- (targetBytes, IntInf.fromInt 64))
    in
      StreamBound.finish {
        suite = "json-stream-bound",
        ok = ok,
        detail =
          "bytes=" ^ IntInf.toString sent ^
          " records=" ^ Int.toString objs ^
          " keys=" ^ Int.toString keys ^
          " maxOffset=" ^ IntInf.toString maxOff
      }
    end
end

val () = JsonStreamBound.main ()
