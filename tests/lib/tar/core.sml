(* libraries: test/unit compress calendar io archive *)
(* Unit tests for Tar core reader, validator, listing, creation, and reproducible builds. *)
structure TarCoreTests =
struct
  val check = Expect.that

  val tests =
    Test.describe "tar/core" [
      Test.it "empty-create-open-find-and-listing" (fn () =>
        let
          val emptyBytes = Tar.createBytes Tar.defaultWriteOptions []
          val a0 = Tar.openBytes emptyBytes
          val () = check ("empty count", Tar.entryCount a0 = 0)
          val () = check ("empty valid", #valid (Tar.validate a0))
          val () = Tar.close a0

          val t1 = DateTime.instantFromEpochSeconds (IntInf.fromInt 1710000000, 987654321)
          val h1 : Tar.entry_header = {
            name = "docs/notes.txt",
            entryType = TarFormat.TypeRegular,
            linkName = "",
            mode = SOME 0wx01A4,
            uid = SOME (IntInf.fromInt 1000),
            gid = SOME (IntInf.fromInt 100),
            uname = "ruud",
            gname = "users",
            mtime = SOME t1,
            atime = SOME t1,
            ctime = NONE,
            devMajor = IntInf.fromInt 0,
            devMinor = IntInf.fromInt 0,
            xattrs = [("user.mime", Byte.stringToBytes "text/plain")],
            paxRecords = [("RUNE.custom", "42")]
          }
          val h2 : Tar.entry_header = {
            name = "docs/link.txt",
            entryType = TarFormat.TypeSymlink,
            linkName = "notes.txt",
            mode = SOME 0wx01FF,
            uid = SOME (IntInf.fromInt 1000),
            gid = SOME (IntInf.fromInt 100),
            uname = "ruud",
            gname = "users",
            mtime = SOME t1,
            atime = NONE,
            ctime = NONE,
            devMajor = IntInf.fromInt 0,
            devMinor = IntInf.fromInt 0,
            xattrs = [],
            paxRecords = []
          }
          val bytes = Tar.createBytes Tar.defaultWriteOptions [
            {header = h1, data = Byte.stringToBytes "hello pax world!\n"},
            {header = h2, data = Word8Vector.fromList []}
          ]
          val a = Tar.openBytes bytes
          val e1 = Option.valOf (Tar.find (a, "docs/notes.txt"))
          val e2 = Option.valOf (Tar.find (a, "docs/link.txt"))
          val listing = Tar.formatListing a
        in
          check ("count 2", Tar.entryCount a = 2);
          check ("text", Tar.readEntryText (a, e1) = "hello pax world!\n");
          check ("mtime ns", #mtime e1 = t1);
          check ("atime ns", #atime e1 = SOME t1);
          check ("xattr", #xattrs e1 = [("user.mime", Byte.stringToBytes "text/plain")]);
          check ("custom pax", #paxRecords e1 = [("RUNE.custom", "42")]);
          check ("symlink target", #linkName e2 = "notes.txt");
          check ("listing has notes", String.isSubstring "docs/notes.txt" listing);
          check ("listing has arrow", String.isSubstring "-> notes.txt" listing);
          check ("valid", #valid (Tar.validate a));
          Tar.close a
        end),

      Test.it "reproducible-determinism-and-all-compressions" (fn () =>
        let
          val specsA = [
            {header = Tar.makeEntryHeader "z.txt", data = Byte.stringToBytes "zzz"},
            {header = Tar.makeEntryHeader "a.txt", data = Byte.stringToBytes "aaa"}
          ]
          val specsB = List.rev specsA
          val codecs = [
            TarCodec.Uncompressed,
            TarCodec.Gzip Deflate.Default,
            TarCodec.Bzip2 1,
            TarCodec.Xz Xz.defaultEncodeOptions,
            TarCodec.Zstd Zstd.defaultEncodeOptions,
            TarCodec.Lz4 Lz4.defaultEncodeOptions,
            TarCodec.Lzma Lzma.defaultEncodeOptions,
            TarCodec.UnixCompress
          ]
        in
          List.app (fn c =>
            let
              val opts : Tar.write_options = {
                format = TarFormat.FormatPax,
                compression = c,
                reproducible = true,
                fixedTime = SOME DateTime.unixEpochInstant,
                sortEntries = true
              }
              val b1 = Tar.createBytes opts specsA
              val b2 = Tar.createBytes opts specsB
              val a = Tar.openBytes b1
            in
              check ("repro eq " ^ TarCodec.compressionName c, b1 = b2);
              check ("auto-detect " ^ TarCodec.compressionName c,
                     TarCodec.compressionName (Tar.compression a) = TarCodec.compressionName c);
              check ("sorted 0", #name (Tar.entryAt (a, 0)) = "a.txt");
              check ("sorted 1", #name (Tar.entryAt (a, 1)) = "z.txt");
              check ("data 0", Tar.readEntryText (a, Tar.entryAt (a, 0)) = "aaa");
              Tar.close a
            end) codecs
        end),

      Test.it "strict-limits-reject-duplicates-and-trailing-garbage" (fn () =>
        let
          val dupTar = Tar.createBytes Tar.defaultWriteOptions [
            {header = Tar.makeEntryHeader "same.txt", data = Byte.stringToBytes "1"},
            {header = Tar.makeEntryHeader "same.txt", data = Byte.stringToBytes "2"}
          ]
          val dupRej =
            (ignore (Tar.openBytesWith {limits = Tar.strictLimits, compressionOverride = NONE} dupTar); false)
            handle Tar.TarError {kind = Tar.DuplicateEntry, ...} => true
          val () = check ("strict rejects dup", dupRej)

          val base = Tar.createBytes Tar.defaultWriteOptions [{header = Tar.makeEntryHeader "ok.txt", data = Byte.stringToBytes "ok"}]
          val withJunk = Word8Vector.concat [base, Byte.stringToBytes "JUNK"]
          val junkRej =
            (ignore (Tar.openBytesWith {limits = Tar.strictLimits, compressionOverride = NONE} withJunk); false)
            handle Tar.TarError {kind = Tar.CorruptHeader, ...} => true
          val () = check ("strict rejects trailing non-zero", junkRej)

          val good = Tar.createBytes Tar.defaultWriteOptions [
            {header = Tar.makeEntryHeader "hello.txt", data = Byte.stringToBytes "hello tar"}
          ]
          val aGood = Tar.openBytes good
          val issuesGood = Tar.verifyAll aGood
          val () = Tar.close aGood

          val failOnRead = ref false
          val badSrc = ByteSource.fromReader {
            size = IntInf.fromInt (Word8Vector.length good),
            readAt = fn (off, len) =>
              if !failOnRead then Word8Vector.fromList []
              else Word8VectorSlice.vector (Word8VectorSlice.slice (good, IntInf.toInt off, SOME (Int.min (len, Word8Vector.length good - IntInf.toInt off)))),
            close = fn () => ()
          }
          val aFault = Tar.openSource Tar.defaultReadOptions badSrc
          val () = failOnRead := true
          val issuesTrunc = Tar.verifyAll aFault
          val () = Tar.close aFault
        in
          check ("verifyAll empty on valid tar", null issuesGood);
          check ("verifyAll detects unreadable payload",
            case issuesTrunc of [{severity = Tar.SeverityError, ...}] => true | _ => false)
        end),

      Test.it "metadata-flood-case-collision-ratio-and-sparse-convert" (fn () =>
        let
          (* 1. Case/path collision detection in Tar.validate *)
          val collTar = Tar.createBytes Tar.defaultWriteOptions [
            {header = Tar.makeEntryHeader "Dir/File.txt", data = Byte.stringToBytes "1"},
            {header = Tar.makeEntryHeader "dir/file.txt", data = Byte.stringToBytes "2"}
          ]
          val aColl = Tar.openBytes collTar
          val repColl = Tar.validate aColl
          val () = Tar.close aColl
          val () = check ("validate detects case-colliding TAR entries",
            List.exists (fn iss => #kind iss = Tar.DuplicateEntry) (#issues repColl))

          (* 2. Chained PAX 'g' global record flood exceeding maxPaxRecords is rejected *)
          fun mkPaxGlobal (k, v) =
            let
              val payload = TarFormat.encodePaxRecords [(k, v)]
              val pLen = Word8Vector.length payload
              val pad = let val r = pLen mod 512 in if r = 0 then 0 else 512 - r end
              val hdr : TarFormat.header = {
                format = TarFormat.FormatUstar, entryType = TarFormat.TypeOther #"g",
                name = "PaxHeaders/global", linkName = "", mode = 0wx01A4,
                uid = IntInf.fromInt 0, gid = IntInf.fromInt 0, uname = "", gname = "",
                size = IntInf.fromInt pLen, physicalSize = IntInf.fromInt pLen,
                mtime = DateTime.unixEpochInstant, atime = NONE, ctime = NONE,
                devMajor = IntInf.fromInt 0, devMinor = IntInf.fromInt 0,
                sparseMap = NONE, xattrs = [], paxRecords = []
              }
              val hBlk = TarFormat.encodeHeaderBlocks {format = TarFormat.FormatUstar, header = hdr}
            in
              Word8Vector.concat [hBlk, payload, Word8Vector.tabulate (pad, fn _ => 0w0)]
            end
          val floodBlocks = List.tabulate (40, fn i => mkPaxGlobal ("RUNE.k" ^ Int.toString i, "v"))
          val floodGlobalTar = Word8Vector.concat (floodBlocks @ [TarFormat.endOfArchiveBlocks])
          val lim32 : Tar.limits = {
            maxEntries = SOME 16, maxEntryUncompressed = SOME (IntInf.fromInt 65536),
            maxTotalUncompressed = SOME (IntInf.fromInt 65536), maxStreamBytes = SOME (IntInf.fromInt 1048576),
            maxCompressionRatio = SOME 100, ratioMinBytes = IntInf.fromInt 4096,
            maxMetaBytes = 65536, maxPaxRecords = 16, maxSparseEntries = 16,
            maxDictSize = 65536, maxLz4BlockSize = 65536,
            allowTrailingBytes = true, allowDuplicateNames = true, requireTwoZeroBlocks = false
          }
          val globalFloodTarRej =
            (ignore (Tar.openBytesWith {limits = lim32, compressionOverride = NONE} floodGlobalTar); false)
            handle Tar.TarError {kind = Tar.HeaderLimitExceeded, ...} => true
          val globalFloodStreamRej =
            (ignore (TarStream.nextEntry (TarStream.readFromBytes {limits = lim32, compressionOverride = NONE} floodGlobalTar)); false)
            handle Tar.TarError {kind = Tar.HeaderLimitExceeded, ...} => true
          val () = check ("Tar rejects chained global PAX flood", globalFloodTarRej)
          val () = check ("TarStream rejects chained global PAX flood", globalFloodStreamRej)

          (* 3. High-ratio .tar.gz bomb triggers RatioLimitExceeded when ratioCap < maxStreamBytes *)
          val bigZeros = Word8Vector.tabulate (262144, fn _ => 0w0)
          val gzBomb = Tar.createBytes {
            format = TarFormat.FormatPax, compression = TarCodec.Gzip Deflate.Best,
            reproducible = false, fixedTime = NONE, sortEntries = false
          } [{header = Tar.makeEntryHeader "zeros.bin", data = bigZeros}]
          val ratioTightLim : Tar.limits = {
            maxEntries = SOME 16, maxEntryUncompressed = SOME ArchiveLimits.sixteenMiB,
            maxTotalUncompressed = SOME ArchiveLimits.sixteenMiB, maxStreamBytes = SOME ArchiveLimits.sixteenMiB,
            maxCompressionRatio = SOME 10, ratioMinBytes = IntInf.fromInt 4096,
            maxMetaBytes = 65536, maxPaxRecords = 64, maxSparseEntries = 64,
            maxDictSize = 65536, maxLz4BlockSize = 65536,
            allowTrailingBytes = true, allowDuplicateNames = true, requireTwoZeroBlocks = false
          }
          val ratioRej =
            (ignore (Tar.openBytesWith {limits = ratioTightLim, compressionOverride = NONE} gzBomb); false)
            handle Tar.TarError {kind = Tar.RatioLimitExceeded, ...} => true
          val () = check ("high-ratio .tar.gz raises RatioLimitExceeded before allocating full stream", ratioRej)

          (* 4. Converting a sparse archive to USTAR via TarStream.copyRawEntry normalizes entryType *)
          val (sw, sDone) = TarStream.writeToBytes Tar.defaultWriteOptions
          val () = TarStream.addSparseEntry sw {
            header = Tar.makeEntryHeader "sp.bin",
            realSize = IntInf.fromInt 2048,
            regions = [{offset = IntInf.fromInt 1024, data = Byte.stringToBytes "DATA"}]
          }
          val () = TarStream.finishWriter sw
          val aSp = Tar.openBytes (sDone ())
          val (uw, uDone) = TarStream.writeToBytes {
            format = TarFormat.FormatUstar, compression = TarCodec.Uncompressed,
            reproducible = false, fixedTime = NONE, sortEntries = false
          }
          val () = TarStream.copyRawEntry uw (aSp, Tar.entryAt (aSp, 0), NONE)
          val () = TarStream.finishWriter uw
          val () = Tar.close aSp
          val aUstar = Tar.openBytes (uDone ())
          val eU = Tar.entryAt (aUstar, 0)
          val uData = Tar.readEntry (aUstar, eU)
          val () = Tar.close aUstar
        in
          check ("sparse converted to USTAR has TypeRegular and full expanded data",
            #entryType eU = TarFormat.TypeRegular andalso
            Word8Vector.length uData = 2048 andalso
            Byte.unpackStringVec (Word8VectorSlice.slice (uData, 1024, SOME 4)) = "DATA")
        end)
    ]
end

structure TarCoreMain = Main (struct val name = "tar/core" val tests = TarCoreTests.tests end)
val () = TarCoreMain.main ()
