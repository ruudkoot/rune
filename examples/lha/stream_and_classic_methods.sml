(* Example: stream a deterministic reproducible Level-2 LHA archive mixing
   classic and modern codecs (-lh0-, -lh1-, -lh4-, -lh5-, -lh6-, -lh7-, -lzs-,
   -lz5-) and verify every entry through the 1-byte-chunk pull reader. *)
structure StreamAndClassicMethods =
struct
  fun mkData tag =
    Byte.stringToBytes (String.concat (List.tabulate (32, fn i => tag ^ ":" ^ Int.toString i ^ "\n")))

  fun main () =
    let
      val items = [
        ("01_lh0.txt", LhaFormat.Lh0),
        ("02_lh1.txt", LhaFormat.Lh1),
        ("03_lh4.txt", LhaFormat.Lh4),
        ("04_lh5.txt", LhaFormat.Lh5),
        ("05_lh6.txt", LhaFormat.Lh6),
        ("06_lh7.txt", LhaFormat.Lh7),
        ("07_lzs.txt", LhaFormat.Lzs),
        ("08_lz5.txt", LhaFormat.Lz5)
      ]
      val (w, finish) = LhaStream.writeToBytes Lha.reproducibleWriteOptions
      val () = List.app (fn (nm, m) =>
        let
          val h0 = Lha.makeEntryHeader nm
          val eh : Lha.entry_header = {
            name = #name h0, kind = #kind h0, method = SOME m, level = #level h0,
            mtime = #mtime h0, atime = #atime h0, ctime = #ctime h0, dosTime = #dosTime h0,
            unixMode = #unixMode h0, dosAttrs = #dosAttrs h0, uid = #uid h0, gid = #gid h0,
            userName = #userName h0, groupName = #groupName h0, comment = "", extraHeaders = []
          }
          val ew = LhaStream.beginEntry w eh
          val data = mkData nm
        in
          LhaStream.writeChunk (ew, Word8VectorSlice.full data);
          LhaStream.endEntry ew
        end) items
      val () = LhaStream.finishWriter w
      val archiveBytes = finish ()

      val pos = ref 0
      val total = Word8Vector.length archiveBytes
      val r = LhaStream.newReader Lha.defaultReadOptions (fn () =>
        if !pos >= total then Word8Vector.fromList []
        else let val b = Word8Vector.fromList [Word8Vector.sub (archiveBytes, !pos)] in pos := !pos + 1; b end)
      fun checkAll [] = ()
        | checkAll ((nm, _) :: rest) =
            case LhaStream.nextEntry r of
              NONE => raise Fail ("missing streamed entry: " ^ nm)
            | SOME se =>
                let val got = LhaStream.readAll se
                in
                  if #name (LhaStream.entryInfo se) = nm andalso got = mkData nm then checkAll rest
                  else raise Fail ("stream mismatch on " ^ nm)
                end
      val () = checkAll items
      val sum = LhaStream.finishReader r
    in
      if #entriesRead sum = 8 then print "stream_and_classic_methods: OK (8 methods verified)\n"
      else raise Fail "unexpected entry count"
    end
end

val () = StreamAndClassicMethods.main ()
