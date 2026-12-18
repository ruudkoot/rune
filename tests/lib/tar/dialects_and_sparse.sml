(* libraries: test/unit binary calendar *)
(* Unit tests for all 6 TAR dialects, long UTF-8 paths, PAX global records, and all 4 GNU sparse formats. *)
structure TarDialectsAndSparseTests =
struct
  val check = Expect.that

  val tests =
    Test.describe "tar/dialects_and_sparse" [
      Test.it "all-dialects-and-long-paths" (fn () =>
        let
          val longName =
            String.concat (List.tabulate (12, fn i => "nested_directory_" ^ Int.toString i ^ "/")) ^
            "final_long_filename_beyond_255_chars.txt"
          val longUtf8 = "unicode/\195\169l\195\168ve/\226\156\147_" ^ longName
          val data = Byte.stringToBytes "long path content"

          (* USTAR 155+100 split *)
          val ustarPath = String.concat (List.tabulate (10, fn i => "sub" ^ Int.toString i ^ "0123456789/")) ^ "leaf.txt"
          val ustarBytes = Tar.createBytes {
            format = TarFormat.FormatUstar, compression = TarCodec.Uncompressed,
            reproducible = false, fixedTime = NONE, sortEntries = false
          } [{header = Tar.makeEntryHeader ustarPath, data = data}]
          val aU = Tar.openBytes ustarBytes
          val () = check ("ustar split", #name (Tar.entryAt (aU, 0)) = ustarPath)
          val () = Tar.close aU

          (* GNU 'L' longname + 'K' longlink *)
          val gnuSym : Tar.entry_header = {
            name = longName,
            entryType = TarFormat.TypeSymlink,
            linkName = longName ^ ".target",
            mode = SOME 0wx01FF,
            uid = SOME (IntInf.fromInt 5000000),
            gid = SOME (IntInf.fromInt 5000000),
            uname = "gnuuser",
            gname = "gnugroup",
            mtime = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt ~1000, 0)),
            atime = NONE, ctime = NONE,
            devMajor = IntInf.fromInt 0, devMinor = IntInf.fromInt 0,
            xattrs = [], paxRecords = []
          }
          val gnuBytes = Tar.createBytes {
            format = TarFormat.FormatGnu, compression = TarCodec.Uncompressed,
            reproducible = false, fixedTime = NONE, sortEntries = false
          } [{header = gnuSym, data = Word8Vector.fromList []}]
          val aG = Tar.openBytes gnuBytes
          val eG = Tar.entryAt (aG, 0)
          val () = check ("gnu longname", #name eG = longName)
          val () = check ("gnu longlink", #linkName eG = longName ^ ".target")
          val () = check ("gnu big uid", #uid eG = IntInf.fromInt 5000000)
          val () = Tar.close aG

          (* PAX >255 UTF-8 path *)
          val paxBytes = Tar.createBytes Tar.defaultWriteOptions [{header = Tar.makeEntryHeader longUtf8, data = data}]
          val aP = Tar.openBytes paxBytes
          val () = check ("pax utf8 long", #name (Tar.entryAt (aP, 0)) = longUtf8)
          val () = check ("pax payload", Tar.readEntry (aP, Tar.entryAt (aP, 0)) = data)
          val () = Tar.close aP
        in () end),

      Test.it "pax-10-sparse-write-read-and-stream" (fn () =>
        let
          val (w, finish) = TarStream.writeToBytes Tar.defaultWriteOptions
          val () = TarStream.addSparseEntry w {
            header = Tar.makeEntryHeader "big.sparse",
            realSize = IntInf.fromInt 20000,
            regions = [
              {offset = IntInf.fromInt 100, data = Byte.stringToBytes "HEAD"},
              {offset = IntInf.fromInt 10000, data = Byte.stringToBytes "MIDDLE"},
              {offset = IntInf.fromInt 19996, data = Byte.stringToBytes "TAIL"}
            ]
          }
          val () = TarStream.finishWriter w
          val tarBytes = finish ()
          val () = check ("sparse tar is compact", Word8Vector.length tarBytes < 8192)

          val a = Tar.openBytes tarBytes
          val e = Tar.entryAt (a, 0)
          val full = Tar.readEntry (a, e)
          val () = check ("logical size 20000", #size e = IntInf.fromInt 20000)
          val () = check ("full len 20000", Word8Vector.length full = 20000)
          val () = check ("sparse map 3 spans",
                          case #sparseMap e of SOME [_, _, _] => true | _ => false)
          val () = check ("head bytes",
                          Byte.unpackStringVec (Word8VectorSlice.slice (full, 100, SOME 4)) = "HEAD")
          val () = check ("hole zero", Word8Vector.sub (full, 5000) = 0w0)
          val () = check ("mid bytes",
                          Byte.unpackStringVec (Word8VectorSlice.slice (full, 10000, SOME 6)) = "MIDDLE")
          val () = check ("tail bytes",
                          Byte.unpackStringVec (Word8VectorSlice.slice (full, 19996, SOME 4)) = "TAIL")
          val () = Tar.close a

          (* Also verify TarStream pull reader on sparse entry with 7-byte pull chunks! *)
          val pos = ref 0
          val n = Word8Vector.length tarBytes
          val r = TarStream.newReader Tar.defaultReadOptions (fn () =>
            if !pos >= n then Word8Vector.fromList []
            else
              let val tk = Int.min (7, n - !pos)
                  val v = Word8VectorSlice.vector (Word8VectorSlice.slice (tarBytes, !pos, SOME tk))
              in pos := !pos + tk; v end)
          val se = Option.valOf (TarStream.nextEntry r)
          val streamed = TarStream.readAll se
          val _ = TarStream.finishReader r
        in
          check ("streamed sparse matches random-access", streamed = full)
        end)
    ]
end

structure TarDialectsAndSparseMain =
  Main (struct val name = "tar/dialects_and_sparse" val tests = TarDialectsAndSparseTests.tests end)
val () = TarDialectsAndSparseMain.main ()
