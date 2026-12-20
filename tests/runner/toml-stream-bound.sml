(* M11 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of multi-table TOML through TomlStream.fromChunks +
   TomlStream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying constant O(depth)
   live memory and 63-bit byte offsets (docs/plans/lib/toml.md, M11). *)
structure TomlStreamBound =
struct
  val oneRecord =
    "[[package]]\nname = \"rune-sample\"\nversion = \"1.2.3\"\nsum = 1234567890\nfeatures = [\"a\", \"b\", \"c\"]\n"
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
      val cfg = TomlConfig.withLimits TomlConfig.unlimited TomlConfig.default
      val r = TomlStream.fromChunks cfg (#refill feed)
      val (tables, keys, maxOff) =
        TomlStream.fold
          (fn (TomlStream.ArrayTableHeader _, sp, (t, k, m)) => (t + 1, k, IntInf.max (m, #byteOffset (#endPos sp)))
            | (TomlStream.Key _, sp, (t, k, m)) => (t, k + 1, IntInf.max (m, #byteOffset (#endPos sp)))
            | (_, sp, (t, k, m)) => (t, k, IntInf.max (m, #byteOffset (#endPos sp))))
          (0, 0, IntInf.fromInt 0) r
      val expectedTables = (#targetChunks feed) * 160
      val sent = #totalBytes feed ()
      val ok =
        tables = expectedTables
        andalso keys = expectedTables * 4
        andalso IntInf.>= (sent, targetBytes)
        andalso IntInf.>= (maxOff, IntInf.- (targetBytes, IntInf.fromInt 64))
    in
      StreamBound.finish {
        suite = "toml-stream-bound",
        ok = ok,
        detail =
          "bytes=" ^ IntInf.toString sent ^
          " tables=" ^ Int.toString tables ^
          " keys=" ^ Int.toString keys ^
          " maxOffset=" ^ IntInf.toString maxOff
      }
    end
end

val () = TomlStreamBound.main ()
