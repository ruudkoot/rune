(* Example: Constant-memory streaming tarballs (.tar.gz, .tar.xz BCJ+LZMA2,
   .tar.zst, .tar.lz4) with PAX 1.0 sparse files and 1-byte pull verification. *)
structure TarStreamingAndSparseExample =
struct
  fun main () =
    let
      val codecs = [
        ("gzip", TarCodec.Gzip Deflate.Default),
        ("xz-x86", TarCodec.Xz {lzma2 = Lzma2.defaultEncodeOptions, filters = [Bcj.X86], check = Xz.CheckCrc64, blockSize = NONE}),
        ("zstd", TarCodec.Zstd Zstd.defaultEncodeOptions),
        ("lz4", TarCodec.Lz4 Lz4.defaultEncodeOptions)
      ]
      val () =
        List.app (fn (tag, comp) =>
          let
            val opts : Tar.write_options = {
              format = TarFormat.FormatPax,
              compression = comp,
              reproducible = true,
              fixedTime = SOME DateTime.unixEpochInstant,
              sortEntries = true
            }
            val (w, done) = TarStream.writeToBytes opts
            val () = TarStream.addSparseEntry w {
              header = Tar.makeEntryHeader "disk.img",
              realSize = IntInf.fromInt 16384,
              regions = [
                {offset = IntInf.fromInt 0, data = Byte.stringToBytes "BOOT"},
                {offset = IntInf.fromInt 16380, data = Byte.stringToBytes "END!"}
              ]
            }
            val () = TarStream.addEntry w (Tar.makeEntryHeader "readme.txt", Byte.stringToBytes ("codec=" ^ tag))
            val () = TarStream.finishWriter w
            val bytes = done ()

            val pos = ref 0
            val n = Word8Vector.length bytes
            val r = TarStream.newReader Tar.defaultReadOptions (fn () =>
              if !pos >= n then Word8Vector.fromList []
              else
                let val tk = Int.min (17, n - !pos)
                    val v = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, !pos, SOME tk))
                in pos := !pos + tk; v end)
            val se0 = Option.valOf (TarStream.nextEntry r)
            val img = TarStream.readAll se0
            val se1 = Option.valOf (TarStream.nextEntry r)
            val txt = Byte.bytesToString (TarStream.readAll se1)
            val sum = TarStream.finishReader r
          in
            if Word8Vector.length img = 16384 andalso Word8Vector.sub (img, 8192) = 0w0
               andalso txt = "codec=" ^ tag andalso #entriesRead sum = 2 then
              print ("verified " ^ tag ^ " (" ^ Int.toString n ^ " bytes)\n")
            else raise Fail ("stream mismatch for " ^ tag)
          end) codecs
    in
      print "OK tar/streaming_and_sparse\n"
    end
end

val () = TarStreamingAndSparseExample.main ()
