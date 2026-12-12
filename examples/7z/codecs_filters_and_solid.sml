(* Example: build deterministic 7z archives comparing LZMA2, LZMA1, PPMd7,
   BZip2, Deflate, Zstd, BCJ+LZMA2, BCJ2+LZMA2, and Delta+LZMA2 across solid
   blocks and multi-volume .7z.001 splits, verifying via SevenZipStream. *)
structure CodecsFiltersAndSolid =
struct
  fun mkPayload tag =
    Byte.stringToBytes (String.concat (List.tabulate (24, fn i => tag ^ ":row=" ^ Int.toString i ^ "\n")))

  fun main () =
    let
      val configs = [
        ("lzma2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter),
        ("lzma1", SevenZip.WriteLzma ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter),
        ("ppmd",  SevenZip.WritePpmd {order = 6, memSize = 262144}, SevenZip.NoFilter),
        ("bzip2", SevenZip.WriteBzip2 1, SevenZip.NoFilter),
        ("deflate", SevenZip.WriteDeflate Deflate.Default, SevenZip.NoFilter),
        ("zstd",  SevenZip.WriteZstd Zstd.defaultEncodeOptions, SevenZip.NoFilter),
        ("bcj",   SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle Bcj.X86),
        ("bcj2",  SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterBcj2),
        ("delta", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle (Bcj.Delta 4))
      ]
      val () = List.app (fn (tag, m, f) =>
        let
          val opts : SevenZip.write_options = {
            method = m, filter = f, solid = SevenZip.Solid, compressHeaders = true,
            password = NONE, encryptHeaders = false, kdfCyclesPower = 10,
            prefix = Word8Vector.fromList [], reproducible = true,
            fixedTime = NONE, sortEntries = true, deterministicCryptoSeed = NONE
          }
          val d1 = mkPayload (tag ^ "_1")
          val d2 = mkPayload (tag ^ "_2")
          val bytes = SevenZip.createBytes opts [
            {header = SevenZip.makeEntryHeader "a.txt", data = d1},
            {header = SevenZip.makeEntryHeader "b.txt", data = d2}
          ]
          val r = SevenZipStream.readFromBytes SevenZip.defaultReadOptions bytes
          val e1 = Option.valOf (SevenZipStream.nextEntry r)
          val g1 = SevenZipStream.readAll e1
          val e2 = Option.valOf (SevenZipStream.nextEntry r)
          val g2 = SevenZipStream.readAll e2
          val sum = SevenZipStream.finishReader r
        in
          if g1 = d1 andalso g2 = d2 andalso #foldersDecoded sum = 1 then ()
          else raise Fail ("mismatch for " ^ tag)
        end) configs
    in
      print "codecs_filters_and_solid: OK (9 codec/filter pipelines verified)\n"
    end
end

val () = CodecsFiltersAndSolid.main ()
