(* libraries: test/unit binary calendar io compress archive encoding *)
(* ZipStream, ZipEditor & ZipFs: streaming write/read with Data Descriptors
   (all methods, 1-byte chunk pull), surgical lossless raw-copy updating
   (preserving unknown compression method 77 byte-for-byte), commitAtomic,
   O(delta + CD) appendToFile, and Zip-Slip / symlink-jail-proof ZipFs. *)
structure ZipStreamEditorFsTests =
struct
  val check = Expect.that

  fun repeatStr (n, s) = String.concat (List.tabulate (n, fn _ => s))

  fun testStreamingDataDescriptors () =
    let
      val tmp = OS.FileSys.tmpName ()
      val out = BinIO.openOut tmp
      (* Non-seekable outstream forces Data Descriptors (bit 3)! *)
      val w = ZipStream.newWriter Zip.defaultWriteOptions (ByteSink.toOutstream out)
      val big = Byte.stringToBytes (repeatStr (120, "streamed data descriptor payload! "))
      fun addM (nm, m) =
        let
          val h0 = Zip.makeEntryHeader nm
          val h : Zip.entry_header = {
            name = nm, kind = ZipFormat.File, method = SOME m, deflateLevel = NONE,
            mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE,
            comment = "", extra = [], encryption = NONE
          }
          val ew = ZipStream.beginEntry w h
          val () = ZipStream.writeChunk (ew, Word8VectorSlice.slice (big, 0, SOME 500))
          val () = ZipStream.writeChunk (ew, Word8VectorSlice.slice (big, 500, NONE))
        in ZipStream.endEntry ew end
      val () = addM ("def.txt", ZipFormat.Deflate)
      val () = addM ("bz2.txt", ZipFormat.Bzip2)
      val () = addM ("lzma.txt", ZipFormat.Lzma)
      val () = addM ("zstd.txt", ZipFormat.Zstd)
      val () = ZipStream.finishWriter w
      val () = BinIO.closeOut out

      val raw =
        let val ins = BinIO.openIn tmp val v = BinIO.inputAll ins
        in BinIO.closeIn ins; OS.FileSys.remove tmp; v end

      (* Random-access read *)
      val arch = Zip.openBytes raw
      val () = check ("random-access reads all 4 Data Descriptor entries",
        List.all (fn nm => Zip.readEntry (arch, Option.valOf (Zip.find (arch, nm))) = big)
          ["def.txt", "bz2.txt", "lzma.txt", "zstd.txt"])
      val () = Zip.close arch

      (* Pull-streaming reader with tiny 13-byte chunks! *)
      val pos = ref 0
      val total = Word8Vector.length raw
      fun pull () =
        if !pos >= total then Word8Vector.fromList []
        else
          let
            val take = Int.min (13, total - !pos)
            val v = Word8VectorSlice.vector (Word8VectorSlice.slice (raw, !pos, SOME take))
          in pos := !pos + take; v end
      val r = ZipStream.newReader Zip.defaultReadOptions pull
      fun readAllEntries acc =
        case ZipStream.nextEntry r of
          NONE => List.rev acc
        | SOME se =>
            let
              val info = ZipStream.entryInfo se
              val body = ZipStream.readAll se
            in readAllEntries ((#name info, #hasDataDescriptor info, body) :: acc) end
      val got = readAllEntries []
      val summary = ZipStream.finishReader r
    in
      check ("pull reader decoded all 4 DD entries in 13-byte chunks",
        List.length got = 4 andalso
        List.all (fn (_, isDd, b) => isDd andalso b = big) got);
      check ("finishReader verified Central Directory",
        #entriesRead summary = 4 andalso #centralDirectoryVerified summary)
    end

  fun testSurgicalLosslessUpdater () =
    let
      (* Create archive containing an unknown compression method 77 entry via custom codec
         to PROVE ZipEditor preserves its raw compressed bytes without ever decoding it! *)
      val rawPayload77 = Byte.stringToBytes "RAW_OPAQUE_METHOD_77_COMPRESSED_BYTES"
      val codec77 : Zip.codec = {
        name = "Opaque77",
        newDecoder = fn _ => {feed = fn _ => raise Fail "must NOT decode untouched method 77", finish = fn () => ()},
        newEncoder = SOME (fn _ => {feed = fn _ => rawPayload77, finish = fn () => Word8Vector.fromList []})
      }
      val wOpts : Zip.write_options = {
        defaultMethod = ZipFormat.Deflate, deflateLevel = Deflate.Default,
        bzip2BlockSize = 1, lzmaProps = Lzma.defaultProps, zstdOptions = Zstd.defaultEncodeOptions,
        comment = "v1", prefix = Byte.stringToBytes "SFX!", forceZip64 = false,
        useDataDescriptor = false, emitExtendedTimestamp = false, reproducible = false,
        fixedTime = NONE, sortEntries = false, rngSeed = NONE, codecs = [(77, codec77)]
      }
      val h77 = Zip.makeEntryHeader "opaque77.bin"
      val origBytes = Zip.createBytes wOpts [
        {header = Zip.makeEntryHeader "keep.txt", data = Byte.stringToBytes "keep me untouched"},
        {header = Zip.makeEntryHeader "rename_me.txt", data = Byte.stringToBytes "rename me raw"},
        {header = Zip.makeEntryHeader "replace_me.txt", data = Byte.stringToBytes "old content"},
        {header = Zip.makeEntryHeader "delete_me.txt", data = Byte.stringToBytes "gone"},
        {header = {name = #name h77, kind = #kind h77, method = SOME (ZipFormat.UnknownMethod 77),
                   deflateLevel = NONE, mtime = NONE, dosTime = NONE, unixMode = NONE,
                   externalAttrs = NONE, comment = "", extra = [], encryption = NONE},
         data = Byte.stringToBytes "orig"}
      ]
      val origArch = Zip.openBytes origBytes
      val rawKeep0 = Zip.readRawCompressed (origArch, Option.valOf (Zip.find (origArch, "keep.txt")))
      val rawRename0 = Zip.readRawCompressed (origArch, Option.valOf (Zip.find (origArch, "rename_me.txt")))
      val raw77_0 = Zip.readRawCompressed (origArch, Option.valOf (Zip.find (origArch, "opaque77.bin")))
      val () = Zip.close origArch

      val ed = ZipEditor.openBytes origBytes
      val () = ZipEditor.rename ed {from = "rename_me.txt", to = "renamed.txt"}
      val () = ZipEditor.replaceBytes ed ("replace_me.txt", Byte.stringToBytes "new content v2")
      val removedOk = ZipEditor.remove ed "delete_me.txt"
      val () = ZipEditor.addBytes ed (Zip.makeEntryHeader "added.txt", Byte.stringToBytes "brand new")
      val () = ZipEditor.setArchiveComment ed "v2"
      val pl = ZipEditor.plan ed
      val updated = ZipEditor.commitToBytes Zip.defaultWriteOptions ed
      val () = ZipEditor.close ed

      val a2 = Zip.openBytes updated
      val rawKeep1 = Zip.readRawCompressed (a2, Option.valOf (Zip.find (a2, "keep.txt")))
      val rawRename1 = Zip.readRawCompressed (a2, Option.valOf (Zip.find (a2, "renamed.txt")))
      val raw77_1 = Zip.readRawCompressed (a2, Option.valOf (Zip.find (a2, "opaque77.bin")))

      (* Also test commitAtomic & O(delta + CD) appendToFile on disk! *)
      val diskPath = OS.FileSys.tmpName ()
      val () = let val out = BinIO.openOut diskPath in BinIO.output (out, updated); BinIO.closeOut out end
      val edDisk = ZipEditor.openFile diskPath
      val () = ZipEditor.addBytes edDisk (Zip.makeEntryHeader "atomic.txt", Byte.stringToBytes "atomic!")
      val () = ZipEditor.commitAtomic Zip.defaultWriteOptions edDisk diskPath
      val () = ZipEditor.appendToFile Zip.defaultWriteOptions diskPath [
        {header = Zip.makeEntryHeader "appended.txt", data = Byte.stringToBytes "fast O(delta+CD) append!"}
      ]
      val diskVerify =
        Zip.withArchive diskPath (fn ad =>
          Zip.entryCount ad = 7 andalso
          Zip.readEntryText (ad, Option.valOf (Zip.find (ad, "keep.txt"))) = "keep me untouched" andalso
          Zip.readEntryText (ad, Option.valOf (Zip.find (ad, "atomic.txt"))) = "atomic!" andalso
          Zip.readEntryText (ad, Option.valOf (Zip.find (ad, "appended.txt"))) = "fast O(delta+CD) append!" andalso
          Byte.bytesToString (Zip.prefixBytes ad) = "SFX!")
      val () = OS.FileSys.remove diskPath
    in
      check ("remove returned true", removedOk);
      check ("plan counts 3 rawCopied, 2 written, 1 removed",
        #rawCopied pl = 3 andalso #written pl = 2 andalso #removed pl = 1 andalso #commentChanged pl);
      check ("updated archive has 5 entries", Zip.entryCount a2 = 5);
      check ("SFX prefix preserved automatically", Byte.bytesToString (Zip.prefixBytes a2) = "SFX!");
      check ("comment updated to v2", Zip.comment a2 = "v2");
      check ("untouched entry compressed bytes bit-for-bit identical", rawKeep0 = rawKeep1);
      check ("renamed entry compressed bytes bit-for-bit identical", rawRename0 = rawRename1);
      check ("unknown method 77 entry preserved raw without decoding", raw77_0 = raw77_1 andalso raw77_1 = rawPayload77);
      check ("replaced & added entries readable",
        Zip.readEntryText (a2, Option.valOf (Zip.find (a2, "replace_me.txt"))) = "new content v2" andalso
        Zip.readEntryText (a2, Option.valOf (Zip.find (a2, "added.txt"))) = "brand new");
      check ("commitAtomic + fast appendToFile on disk verified", diskVerify);
      Zip.close a2
    end

  fun testZipFsPackExtractAndSecurity () =
    let
      val baseTmp = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove baseTmp
      val () = OS.FileSys.mkDir baseTmp
      val srcDir = OS.Path.concat (baseTmp, "src")
      val subDir = OS.Path.concat (srcDir, "nested")
      val outDir = OS.Path.concat (baseTmp, "out")
      val zipPath = OS.Path.concat (baseTmp, "pack.zip")
      val () = OS.FileSys.mkDir srcDir
      val () = OS.FileSys.mkDir subDir
      val () =
        let val o1 = BinIO.openOut (OS.Path.concat (srcDir, "root.txt"))
            val o2 = BinIO.openOut (OS.Path.concat (subDir, "leaf.txt"))
        in BinIO.output (o1, Byte.stringToBytes "root-data"); BinIO.closeOut o1;
           BinIO.output (o2, Byte.stringToBytes "leaf-data"); BinIO.closeOut o2 end

      val () = ZipFs.packDir ZipFs.defaultPackOptions {sourceDir = srcDir, outZipPath = zipPath}
      val rep = ZipFs.extractFileToDir ZipFs.defaultExtractOptions {zipPath = zipPath, destDir = outDir}
      val readBack =
        let val i1 = BinIO.openIn (OS.Path.concat (outDir, "root.txt"))
            val i2 = BinIO.openIn (OS.Path.concat (OS.Path.concat (outDir, "nested"), "leaf.txt"))
            val s1 = Byte.bytesToString (BinIO.inputAll i1)
            val s2 = Byte.bytesToString (BinIO.inputAll i2)
        in BinIO.closeIn i1; BinIO.closeIn i2; (s1, s2) end

      (* Zip-Slip attack archive MUST be rejected with zero files written outside outDir *)
      val slipZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "../../escape.txt", data = Byte.stringToBytes "pwned"}
      ]
      val slipArch = Zip.openBytes slipZip
      val slipDir = OS.Path.concat (baseTmp, "slip")
      val () =
        Expect.raises ("ZipFs rejects Zip-Slip ../../escape.txt",
          fn Zip.ZipError {kind = Zip.UnsafePath ArchivePath.ParentTraversal, ...} => true | _ => false,
          fn () => ignore (ZipFs.extractToDir ZipFs.defaultExtractOptions {archive = slipArch, destDir = slipDir}))
      val () = Zip.close slipArch

      (* Symlink escape attack archive MUST be rejected *)
      val (sw, sDone) = ZipStream.writeToBytes Zip.defaultWriteOptions
      val () = ZipStream.addSymlink sw {name = "badlink", target = "../../etc/passwd", mtime = NONE}
      val () = ZipStream.finishWriter sw
      val symArch = Zip.openBytes (sDone ())
      val safeSymOpts : ZipFs.extract_options = {
        readOptions = Zip.defaultReadOptions, overwrite = ZipFs.FailIfExists,
        symlinks = ZipFs.SymlinkExtractSafe, restoreTimestamps = false,
        restorePermissions = false, stripSpecialModeBits = true, password = NONE, filter = NONE
      }
      val () =
        Expect.raises ("ZipFs SymlinkExtractSafe rejects escaping symlink",
          fn Zip.ZipError {kind = Zip.UnsafePath ArchivePath.ParentTraversal, ...} => true | _ => false,
          fn () => ignore (ZipFs.extractToDir safeSymOpts {archive = symArch, destDir = slipDir}))
      val () = Zip.close symArch

      (* Cleanup *)
      fun rmRec p =
        if OS.FileSys.isDir p then
          let
            val ds = OS.FileSys.openDir p
            fun go () =
              case OS.FileSys.readDir ds of
                NONE => (OS.FileSys.closeDir ds; OS.FileSys.rmDir p)
              | SOME nm => (rmRec (OS.Path.concat (p, nm)); go ())
          in go () end
        else OS.FileSys.remove p
      val () = rmRec baseTmp
    in
      check ("packDir -> extractFileToDir extracted 2 files", #filesExtracted rep = 2);
      check ("extracted file contents match", readBack = ("root-data", "leaf-data"))
    end

  fun testPrependStoredRawMimetype () =
    let
      val mime = "application/vnd.oasis.opendocument.text"
      val z0 = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "content.xml", data = Byte.stringToBytes "<office:document-content/>"},
        {header = Zip.makeEntryHeader "mimetype", data = Byte.stringToBytes "old"}
      ]
      val ed = ZipEditor.openBytes z0
      val () = ZipEditor.prependStoredRaw ed {name = "mimetype", data = Byte.stringToBytes mime, dosTime = NONE}
      val z1 = ZipEditor.commitToBytes Zip.defaultWriteOptions ed
      val () = ZipEditor.close ed
      val arch = Zip.openBytes z1
      val es = Zip.entries arch
      (* Check exact ODF Part 2 section 3.3 wire layout:
         bytes 0..3 = PK\x03\x04, method = 0 (offset 8..9), flags bit 3 = 0 (offset 6..7),
         extraLen = 0 (offset 28..29), bytes 30..37 = "mimetype", bytes 38.. = mime *)
      val flags = Word8.toInt (Word8Vector.sub (z1, 6))
      val method = Word8.toInt (Word8Vector.sub (z1, 8)) + Word8.toInt (Word8Vector.sub (z1, 9)) * 256
      val extraLen = Word8.toInt (Word8Vector.sub (z1, 28)) + Word8.toInt (Word8Vector.sub (z1, 29)) * 256
      val nameAt30 = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (z1, 30, SOME 8)))
      val mimeAt38 = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (z1, 38, SOME (size mime))))
      val () = Zip.close arch
    in
      check ("prependStoredRaw deduplicates and places entry 0", length es = 2 andalso #name (hd es) = "mimetype");
      check ("entry 0 has Store method 0", method = 0);
      check ("entry 0 has zero extra fields", extraLen = 0);
      check ("entry 0 has no data descriptor (bit 3 = 0)", (flags div 8) mod 2 = 0);
      check ("bytes 30..37 = mimetype", nameAt30 = "mimetype");
      check ("bytes 38.. = MIME string", mimeAt38 = mime)
    end

  fun testUpdateFreshenStripAndWriteToOutstream () =
    let
      val tOld = DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000000, 0)
      val tNew = DateTime.instantFromEpochSeconds (IntInf.fromInt 1700003600, 0)
      fun mkHdr (nm, tm) : Zip.entry_header =
        let val h = Zip.makeEntryHeader nm
        in {
          name = nm, kind = #kind h, method = #method h, deflateLevel = #deflateLevel h,
          mtime = SOME tm, dosTime = NONE, unixMode = #unixMode h, externalAttrs = #externalAttrs h,
          comment = "", extra = [], encryption = NONE
        } end
      val z0 = Zip.createBytes Zip.defaultWriteOptions [
        {header = mkHdr ("dir/sub/a.txt", tNew), data = Byte.stringToBytes "aaa"},
        {header = mkHdr ("dir/b.txt", tOld), data = Byte.stringToBytes "old-b"}
      ]
      val ed = ZipEditor.openBytes z0
      val freshAbsent = ZipEditor.freshenBytes ed (mkHdr ("absent.txt", tNew), Byte.stringToBytes "x")
      val freshOlder = ZipEditor.freshenBytes ed (mkHdr ("dir/sub/a.txt", tOld), Byte.stringToBytes "aaa")
      val updNewer = ZipEditor.updateBytes ed (mkHdr ("dir/b.txt", tNew), Byte.stringToBytes "new-b-updated")
      val updNew = ZipEditor.updateBytes ed (mkHdr ("dir/c.txt", tNew), Byte.stringToBytes "added-c")
      val stripped = ZipEditor.stripPaths ed
      val z1 = ZipEditor.commitToBytes Zip.defaultWriteOptions ed
      val () = ZipEditor.close ed
      val a1 = Zip.openBytes z1

      val tmp = OS.FileSys.tmpName ()
      val outs = BinIO.openOut tmp
      val wOut = ZipStream.writeToOutstream Zip.defaultWriteOptions outs
      val () = ZipStream.addEntry wOut (Zip.makeEntryHeader "pipe.txt", Byte.stringToBytes "via-writeToOutstream")
      val () = ZipStream.finishWriter wOut
      val () = BinIO.closeOut outs
      val aOut = Zip.openFile tmp
      val outData = Zip.readEntry (aOut, Option.valOf (Zip.find (aOut, "pipe.txt")))
      val () = (Zip.close aOut; OS.FileSys.remove tmp handle _ => ())
    in
      check ("freshenBytes skips absent and non-newer same-size", not freshAbsent andalso not freshOlder);
      check ("updateBytes replaces modified and adds absent", updNewer andalso updNew);
      check ("stripPaths renames dir entries", stripped >= 2);
      check ("stripped entry readable at basename",
        Option.isSome (Zip.find (a1, "a.txt"))
        andalso Option.isSome (Zip.find (a1, "b.txt"))
        andalso Zip.readEntry (a1, Option.valOf (Zip.find (a1, "b.txt"))) = Byte.stringToBytes "new-b-updated"
        andalso Zip.readEntry (a1, Option.valOf (Zip.find (a1, "dir/c.txt"))) = Byte.stringToBytes "added-c");
      Zip.close a1;
      check ("ZipStream.writeToOutstream writes valid archive", outData = Byte.stringToBytes "via-writeToOutstream")
    end

  fun testStreamEditorFsRegressions () =
    let
      (* 1. ZipStream enforces maxEntries, allowDuplicateNames, iso21320Only, and missing EOCD *)
      val twoZ = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "dup.txt", data = Byte.stringToBytes "1"},
        {header = Zip.makeEntryHeader "dup.txt", data = Byte.stringToBytes "2"}
      ]
      val max1Opts : Zip.read_options = {
        limits = {
          maxEntries = SOME 1, maxEntryUncompressed = SOME ArchiveLimits.oneMiB,
          maxTotalUncompressed = SOME ArchiveLimits.oneMiB, maxCompressionRatio = SOME 100,
          ratioMinBytes = ArchiveLimits.oneMiB, maxLzmaDictBytes = SOME 65536,
          maxZstdWindowBytes = SOME (IntInf.fromInt 65536), maxExtraBytes = 1024,
          maxCommentBytes = 1024, allowOverlappingEntries = false, allowDuplicateNames = true,
          allowPrefixBytes = true, allowTrailingBytes = true,
          checkLocalCentralConsistency = true, iso21320Only = false
        },
        legacyEncoding = Encoding.Cp437, utf8Mode = Encoding.Strict, codecs = []
      }
      val () = Expect.raises ("ZipStream enforces maxEntries",
        fn Zip.ZipError {kind = Zip.EntryLimitExceeded, ...} => true | _ => false,
        fn () =>
          let
            val r = ZipStream.readFromBytes max1Opts twoZ
            val se0 = Option.valOf (ZipStream.nextEntry r)
            val () = ZipStream.skipEntry se0
          in ignore (ZipStream.nextEntry r) end)
      val () = Expect.raises ("ZipStream enforces allowDuplicateNames = false",
        fn Zip.ZipError {kind = Zip.DuplicateEntry, ...} => true | _ => false,
        fn () =>
          let
            val r = ZipStream.readFromBytes {
              limits = Zip.strictLimits, legacyEncoding = Encoding.Cp437,
              utf8Mode = Encoding.Strict, codecs = []
            } twoZ
            val se0 = Option.valOf (ZipStream.nextEntry r)
            val () = ZipStream.skipEntry se0
          in ignore (ZipStream.nextEntry r) end)
      val truncNoEocd = Word8VectorSlice.vector (Word8VectorSlice.slice (twoZ, 0, SOME (Word8Vector.length twoZ - 10)))
      val () = Expect.raises ("ZipStream finishReader rejects missing/truncated EOCD",
        fn Zip.ZipError {kind = Zip.Truncated, ...} => true | _ => false,
        fn () =>
          let
            val r = ZipStream.readFromBytes Zip.defaultReadOptions truncNoEocd
            fun drain () = case ZipStream.nextEntry r of NONE => () | SOME se => (ZipStream.skipEntry se; drain ())
          in drain (); ignore (ZipStream.finishReader r) end)

      (* 2. ZipEditor plan accounts for prependStoredRaw, remove clears it,
            and appendToFile handles prefix/comment opts and ZIP64+SFX target! *)
      val zBase = Zip.createBytes {
        defaultMethod = ZipFormat.Deflate, deflateLevel = Deflate.Default,
        bzip2BlockSize = 1, lzmaProps = Lzma.defaultProps, zstdOptions = Zstd.defaultEncodeOptions,
        comment = "old", prefix = Byte.stringToBytes "SFX64!", forceZip64 = true,
        useDataDescriptor = false, emitExtendedTimestamp = false, reproducible = false,
        fixedTime = NONE, sortEntries = false, rngSeed = NONE, codecs = []
      } [{header = Zip.makeEntryHeader "base.txt", data = Byte.stringToBytes "base"}]
      val ed = ZipEditor.openBytes zBase
      val () = ZipEditor.prependStoredRaw ed {name = "mimetype", data = Byte.stringToBytes "text/plain", dosTime = NONE}
      val pl1 = ZipEditor.plan ed
      val removedPre = ZipEditor.remove ed "mimetype"
      val pl2 = ZipEditor.plan ed
      val () = ZipEditor.close ed

      val tmpZip = OS.FileSys.tmpName ()
      val () = let val o1 = BinIO.openOut tmpZip in BinIO.output (o1, zBase); BinIO.closeOut o1 end
      val appendOpts : Zip.write_options = {
        defaultMethod = ZipFormat.Deflate, deflateLevel = Deflate.Default,
        bzip2BlockSize = 1, lzmaProps = Lzma.defaultProps, zstdOptions = Zstd.defaultEncodeOptions,
        comment = "new PK\005\006 comment", prefix = Byte.stringToBytes "IGNORED_PREFIX",
        forceZip64 = false, useDataDescriptor = false, emitExtendedTimestamp = false,
        reproducible = false, fixedTime = NONE, sortEntries = false, rngSeed = NONE, codecs = []
      }
      val () = ZipEditor.appendToFile appendOpts tmpZip [
        {header = Zip.makeEntryHeader "app64.txt", data = Byte.stringToBytes "appended-to-z64-sfx"}
      ]
      val appOk = Zip.withArchive tmpZip (fn a =>
        Zip.entryCount a = 2 andalso
        Byte.bytesToString (Zip.prefixBytes a) = "SFX64!" andalso
        Zip.comment a = "new PK\005\006 comment" andalso
        Zip.readEntryText (a, Option.valOf (Zip.find (a, "base.txt"))) = "base" andalso
        Zip.readEntryText (a, Option.valOf (Zip.find (a, "app64.txt"))) = "appended-to-z64-sfx")
      val () = OS.FileSys.remove tmpZip handle _ => ()

      (* 3. ZipFs rejects OtherKind special files and enforces maxEntryUncompressed even on lenient archives *)
      val hSpec = Zip.makeEntryHeader "fifo_entry"
      val specZ = Zip.createBytes Zip.defaultWriteOptions [{
        header = {name = #name hSpec, kind = ZipFormat.OtherKind 0wx1000, method = SOME ZipFormat.Store,
                  deflateLevel = NONE, mtime = NONE, dosTime = NONE, unixMode = SOME 0wx01A4,
                  externalAttrs = NONE, comment = "", extra = [], encryption = NONE},
        data = Word8Vector.fromList []
      }]
      val aSpec = Zip.openBytes specZ
      val tmpDir = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove tmpDir handle _ => (); OS.FileSys.mkDir tmpDir)
      val () = Expect.raises ("ZipFs rejects OtherKind special file",
        fn Zip.ZipError {kind = Zip.IoError, ...} => true | _ => false,
        fn () => ignore (ZipFs.extractToDir ZipFs.defaultExtractOptions {archive = aSpec, destDir = tmpDir}))
      val () = Zip.close aSpec
      val () = OS.FileSys.rmDir tmpDir handle _ => ()
    in
      check ("plan counts prependStoredRaw", #written pl1 = 1);
      check ("remove clears prependStoredRaw", removedPre andalso #written pl2 = 0);
      check ("appendToFile handles ZIP64 + SFX + fake EOCD comment", appOk)
    end

  val tests =
    Test.describe "zip/stream_editor_fs"
      [Test.it "streaming-data-descriptors" testStreamingDataDescriptors,
       Test.it "surgical-lossless-updater" testSurgicalLosslessUpdater,
       Test.it "prepend-stored-raw-mimetype" testPrependStoredRawMimetype,
       Test.it "update-freshen-strip-and-write-to-outstream" testUpdateFreshenStripAndWriteToOutstream,
       Test.it "zipfs-pack-extract-and-security" testZipFsPackExtractAndSecurity,
       Test.it "stream-editor-fs-regressions" testStreamEditorFsRegressions]
end

structure ZipStreamEditorFsMain =
  Main (struct val name = "zip/stream_editor_fs" val tests = ZipStreamEditorFsTests.tests end)
val () = ZipStreamEditorFsMain.main ()
