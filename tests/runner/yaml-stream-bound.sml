(* M11 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of multi-document YAML through YamlStream.fromChunks +
   YamlStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying constant O(depth)
   live memory and 63-bit byte offsets (docs/plans/lib/yaml.md, M11). *)
structure YamlStreamBound =
struct
  val oneDoc =
    "---\nid: r0000001\nkind: sample\ntitle: \"Streaming YAML in bounded memory\"\nvalue: 1234567890\ntags: [a, b, c]\n"
  val chunkBytes = Byte.stringToBytes (BombHarness.repeatStr (oneDoc, 160))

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
      val cfg = YamlConfig.withLimits YamlConfig.unlimited YamlConfig.default
      val r = YamlStream.fromChunks cfg (#refill feed)
      val (docs, scalars, maxOff) =
        YamlStream.fold
          (fn (YamlStream.DocumentStart _, sp, (d, s, m)) => (d + 1, s, IntInf.max (m, #byteOffset (#endPos sp)))
            | (YamlStream.Scalar _, sp, (d, s, m)) => (d, s + 1, IntInf.max (m, #byteOffset (#endPos sp)))
            | (_, sp, (d, s, m)) => (d, s, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, 0, IntInf.fromInt 0) r
      val expectedDocs = (#targetChunks feed) * 160
      val sent = #totalBytes feed ()
      val ok =
        docs = expectedDocs
        andalso scalars = expectedDocs * 12
        andalso IntInf.>= (sent, targetBytes)
        andalso IntInf.>= (maxOff, IntInf.- (targetBytes, IntInf.fromInt 64))
    in
      StreamBound.finish {
        suite = "yaml-stream-bound",
        ok = ok,
        detail =
          "bytes=" ^ IntInf.toString sent ^
          " docs=" ^ Int.toString docs ^
          " scalars=" ^ Int.toString scalars ^
          " maxOffset=" ^ IntInf.toString maxOff
      }
    end
end

val () = YamlStreamBound.main ()
