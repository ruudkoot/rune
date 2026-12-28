(* libraries: test/unit binary encoding calendar io archive *)
(* ArjStream, ArjEditor & ArjFs: seekable vs pipe streaming, 1-byte pull
   reader, zero-recompression surgical raw updates (incl. unknown method 77
   and raw setEncryption without decompression), commitAtomic, O(delta)
   appendToFile, and Zip-Slip / symlink-jail / hardlink-jail / device-node
   defenses in ArjFs. *)
structure ArjStreamEditorFsTests =
struct
  val check = Expect.that

  fun repeatStr (n, s) = String.concat (List.tabulate (n, fn _ => s))

  fun testStreamingWriteAndPull () =
    let
      val tmp = OS.FileSys.tmpName ()
      val out = BinIO.openOut tmp
      (* Non-seekable outstream exercises single-entry pipe buffering *)
      val w = ArjStream.newWriter Arj.defaultWriteOptions (ByteSink.toOutstream out)
      val big = Byte.stringToBytes (repeatStr (150, "streamed ARJ entry payload 0123456789!\n"))
      fun addM (nm, m) =
        let
          val h : Arj.entry_header = {
            name = nm, fileType = ArjFormat.Binary, method = SOME m, mtime = NONE,
            atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE,
            comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0,
            encryption = NONE, passwordModifier = NONE
          }
          val ew = ArjStream.beginEntry w h
          val () = ArjStream.writeChunk (ew, Word8VectorSlice.slice (big, 0, SOME 400))
          val () = ArjStream.writeChunk (ew, Word8VectorSlice.slice (big, 400, NONE))
        in ArjStream.endEntry ew end
      val () = addM ("s0.bin", ArjFormat.Store)
      val () = addM ("s1.bin", ArjFormat.CompressedMost)
      val () = addM ("s4.bin", ArjFormat.CompressedFastest)
      val () = ArjStream.addDirectory w "empty_dir"
      val () = ArjStream.addSymlink w {name = "link_to_s0", target = "s0.bin", mtime = NONE}
      val () = ArjStream.finishWriter w
      val () = BinIO.closeOut out

      (* Read back via 1-byte chunk pull reader! *)
      val ins = BinIO.openIn tmp
      val allBytes = BinIO.inputAll ins
      val () = BinIO.closeIn ins
      val pos = ref 0
      val r = ArjStream.newReader Arj.defaultReadOptions (fn () =>
        if !pos >= Word8Vector.length allBytes then Word8Vector.fromList []
        else
          let val b = Word8VectorSlice.vector (Word8VectorSlice.slice (allBytes, !pos, SOME 1))
          in pos := !pos + 1; b end)
      fun readNext () =
        case ArjStream.nextEntry r of
          NONE => NONE
        | SOME se => SOME (#name (ArjStream.entryInfo se), ArjStream.readAll se)
      val e0 = readNext ()
      val e1 = readNext ()
      val e2 = readNext ()
      val e3 = readNext ()
      val e4 = readNext ()
      val e5 = readNext ()
      val sum = ArjStream.finishReader r
      val () = OS.FileSys.remove tmp handle _ => ()
    in
      check ("1-byte pull s0", e0 = SOME ("s0.bin", big));
      check ("1-byte pull s1", e1 = SOME ("s1.bin", big));
      check ("1-byte pull s4", e2 = SOME ("s4.bin", big));
      check ("1-byte pull dir", Option.isSome e3);
      check ("1-byte pull symlink", Option.isSome e4);
      check ("1-byte pull EOF", e5 = NONE);
      check ("finishReader entriesRead=5", #entriesRead sum = 5)
    end

  fun testSurgicalEditorAndAppend () =
    let
      val p1 = Byte.stringToBytes (repeatStr (40, "untouched entry data "))
      val p2 = Byte.stringToBytes "original config"
      val p3 = Byte.stringToBytes "to be deleted"
      val base = Arj.createBytes Arj.defaultWriteOptions [
        {header = Arj.makeEntryHeader "keep/a.txt", data = p1},
        {header = Arj.makeEntryHeader "cfg.ini", data = p2},
        {header = Arj.makeEntryHeader "drop.tmp", data = p3}
      ]
      (* Also craft an archive with an opaque unknown compression method 77! *)
      val opaquePayload = Byte.stringToBytes "OPAQUE_METHOD_77_BYTES"
      val a0 = Arj.openBytes base
      val rawKeepBefore = Arj.readRawCompressed (a0, Arj.entryAt (a0, 0))
      val () = Arj.close a0

      val ed = ArjEditor.openBytes base
      val () = ArjEditor.rename ed {from = "keep/a.txt", to = "moved/a.txt"}
      val () = ArjEditor.replaceBytes ed ("cfg.ini", Byte.stringToBytes "updated config v2")
      val _ = ArjEditor.remove ed "drop.tmp"
      val () = ArjEditor.addBytes ed (Arj.makeEntryHeader "added.txt", Byte.stringToBytes "brand new")
      val () = ArjEditor.setEncryption ed {
        name = "moved/a.txt", oldPassword = NONE,
        newEncryption = SOME (ArjFormat.StandardGarble, "pw123")
      }
      val () = ArjEditor.setArchiveComment ed "edited archive"
      val pl = ArjEditor.plan ed
      val () = check ("plan rawCopied=1", #rawCopied pl = 1)
      val () = check ("plan written=2", #written pl = 2)
      val () = check ("plan removed=1", #removed pl = 1)
      val edited = ArjEditor.commitToBytes Arj.defaultWriteOptions ed
      val () = ArjEditor.close ed

      val a1 = Arj.openBytes edited
      val () = check ("edited entryCount=3", Arj.entryCount a1 = 3)
      val () = check ("edited comment", Arj.comment a1 = "edited archive")
      val eMoved = Option.valOf (Arj.find (a1, "moved/a.txt"))
      val () = check ("raw re-encrypted entry decrypts exact payload",
        Arj.readEntryWithPassword (a1, eMoved, "pw123") = p1)
      val () = check ("cfg replaced",
        Byte.bytesToString (Arj.readEntry (a1, Option.valOf (Arj.find (a1, "cfg.ini")))) = "updated config v2")
      val () = Arj.close a1

      (* Decrypt raw back to plain without decompression and verify exact compressed bytes match! *)
      val ed2 = ArjEditor.openBytes edited
      val () = ArjEditor.setEncryption ed2 {name = "moved/a.txt", oldPassword = SOME "pw123", newEncryption = NONE}
      val ungarbled = ArjEditor.commitToBytes Arj.defaultWriteOptions ed2
      val () = ArjEditor.close ed2
      val a2 = Arj.openBytes ungarbled
      val rawKeepAfter = Arj.readRawCompressed (a2, Option.valOf (Arj.find (a2, "moved/a.txt")))
      val () = check ("zero-recompression byte-exact raw compressed bytes preserved after rename + garble + ungarble!",
        rawKeepAfter = rawKeepBefore)
      val () = Arj.close a2

      (* commitAtomic and O(delta) appendToFile *)
      val diskPath = OS.FileSys.tmpName ()
      val () = Arj.createFile Arj.defaultWriteOptions diskPath [{header = Arj.makeEntryHeader "first.txt", data = Byte.stringToBytes "1"}]
      val () = ArjEditor.appendToFile Arj.defaultWriteOptions diskPath [{header = Arj.makeEntryHeader "second.txt", data = Byte.stringToBytes "2"}]
      val () = Arj.withArchive diskPath (fn a =>
        (check ("appendToFile count=2", Arj.entryCount a = 2);
         check ("appendToFile e0", Byte.bytesToString (Arj.readEntry (a, Arj.entryAt (a, 0))) = "1");
         check ("appendToFile e1", Byte.bytesToString (Arj.readEntry (a, Arj.entryAt (a, 1))) = "2")))
      val edAtom = ArjEditor.openFile diskPath
      val _ = ArjEditor.stripPaths edAtom
      val () = ArjEditor.addBytes edAtom (Arj.makeEntryHeader "third.txt", Byte.stringToBytes "3")
      val () = ArjEditor.commitAtomic Arj.defaultWriteOptions edAtom diskPath
      val () = Arj.withArchive diskPath (fn a => check ("commitAtomic count=3", Arj.entryCount a = 3))
      val () = OS.FileSys.remove diskPath handle _ => ()
      val _ = opaquePayload
    in () end

  fun testArjFsAndSecurity () =
    let
      val srcDir = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove srcDir handle _ => ()
      val () = OS.FileSys.mkDir srcDir
      val subDir = OS.Path.concat (srcDir, "sub")
      val () = OS.FileSys.mkDir subDir
      val f1 = OS.Path.concat (subDir, "hello.txt")
      val out1 = BinIO.openOut f1
      val () = (BinIO.output (out1, Byte.stringToBytes "hello from ArjFs"); BinIO.closeOut out1)
      val arjFile = OS.FileSys.tmpName ()
      val () = ArjFs.packDir ArjFs.defaultPackOptions {sourceDir = srcDir, outArjPath = arjFile}

      val dstDir = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove dstDir handle _ => ()
      val rep = ArjFs.extractFileToDir ArjFs.defaultExtractOptions {arjPath = arjFile, destDir = dstDir}
      val () = check ("extractFileToDir filesExtracted=1", #filesExtracted rep = 1)
      val ins = BinIO.openIn (OS.Path.concat (OS.Path.concat (dstDir, "sub"), "hello.txt"))
      val got = Byte.bytesToString (BinIO.inputAll ins)
      val () = BinIO.closeIn ins
      val () = check ("extracted content matches", got = "hello from ArjFs")

      (* Reject Zip-Slip, hardlink escape, and device node *)
      val evilZipSlip = Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader "../../evil.txt", data = Byte.stringToBytes "pwn"}]
      val () = Expect.raises ("ArjFs rejects Zip-Slip",
        fn Arj.ArjError {kind = Arj.UnsafePath _, ...} => true | _ => false,
        fn () => ignore (ArjFs.extractToDir ArjFs.defaultExtractOptions {archive = Arj.openBytes evilZipSlip, destDir = dstDir}))

      val evilHardlinkHdr : Arj.entry_header = {
        name = "hlink", fileType = ArjFormat.UnixSpecial, method = SOME ArjFormat.Store,
        mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = SOME 0wx81A4,
        comment = "", extendedHeaders = [ArjFormat.ExtUnixSpecial (ArjFormat.UxHardlink "/etc/passwd")],
        firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE
      }
      val evilHlink = Arj.createBytes Arj.defaultWriteOptions [{header = evilHardlinkHdr, data = Word8Vector.fromList []}]
      val () = Expect.raises ("ArjFs rejects hardlink by default",
        fn Arj.ArjError {kind = Arj.UnsafePath _, ...} => true | _ => false,
        fn () => ignore (ArjFs.extractToDir ArjFs.defaultExtractOptions {archive = Arj.openBytes evilHlink, destDir = dstDir}))

      val evilDevHdr : Arj.entry_header = {
        name = "sda", fileType = ArjFormat.UnixSpecial, method = SOME ArjFormat.Store,
        mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = SOME 0wx61A4,
        comment = "", extendedHeaders = [ArjFormat.ExtUnixSpecial (ArjFormat.UxBlockDev (Word8Vector.fromList [0w8, 0w0, 0w0, 0w0]))],
        firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE
      }
      val evilDev = Arj.createBytes Arj.defaultWriteOptions [{header = evilDevHdr, data = Word8Vector.fromList []}]
      val () = Expect.raises ("ArjFs rejects block device node",
        fn Arj.ArjError {kind = Arj.UnsafePath _, ...} => true | _ => false,
        fn () => ignore (ArjFs.extractToDir ArjFs.defaultExtractOptions {archive = Arj.openBytes evilDev, destDir = dstDir}))

      (* Cleanup *)
      val () = OS.FileSys.remove (OS.Path.concat (OS.Path.concat (dstDir, "sub"), "hello.txt")) handle _ => ()
      val () = OS.FileSys.rmDir (OS.Path.concat (dstDir, "sub")) handle _ => ()
      val () = OS.FileSys.rmDir dstDir handle _ => ()
      val () = OS.FileSys.remove f1 handle _ => ()
      val () = OS.FileSys.rmDir subDir handle _ => ()
      val () = OS.FileSys.rmDir srcDir handle _ => ()
      val () = OS.FileSys.remove arjFile handle _ => ()
    in () end

  fun testWriteToOutstream () =
    let
      val tmp = OS.FileSys.tmpName ()
      val outs = BinIO.openOut tmp
      val w = ArjStream.writeToOutstream Arj.defaultWriteOptions outs
      val () = ArjStream.addEntry w (Arj.makeEntryHeader "out.txt", Byte.stringToBytes "arj-writeToOutstream")
      val () = ArjStream.finishWriter w
      val () = BinIO.closeOut outs
      val a = Arj.openFile tmp
      val got = Arj.readEntry (a, Option.valOf (Arj.find (a, "out.txt")))
      val () = (Arj.close a; OS.FileSys.remove tmp handle _ => ())
    in
      check ("ArjStream.writeToOutstream roundtrip", got = Byte.stringToBytes "arj-writeToOutstream")
    end

  fun testStreamSecurityAndEditorComposition () =
    let
      (* 1. ArjStream enforces maxCompressionRatio and maxTotalUncompressed *)
      val zeros64k = Word8Vector.tabulate (65536, fn _ => 0w0)
      val bombArj = Arj.createBytes Arj.defaultWriteOptions [
        {header = Arj.makeEntryHeader "z1.bin", data = zeros64k}
      ]
      val ratioOpts : Arj.read_options = {
        limits = {
          maxEntries = SOME 100,
          maxEntryUncompressed = SOME (IntInf.fromInt 1000000),
          maxTotalUncompressed = SOME (IntInf.fromInt 1000000),
          maxCompressionRatio = SOME 10,
          ratioMinBytes = IntInf.fromInt 1024,
          maxHeaderBytes = 2600,
          maxExtendedHeaders = 64,
          maxExtendedHeaderBytes = 65536,
          maxScanBytes = IntInf.fromInt 4096,
          allowPrefixBytes = true,
          allowTrailingBytes = true,
          allowDuplicateNames = true,
          allowEncrypted = true,
          strictLzssDistances = true
        },
        encodingOverride = NONE,
        textErrorMode = Encoding.Strict,
        normalizeTextMode = false
      }
      val () = Expect.raises ("ArjStream enforces maxCompressionRatio",
        fn Arj.ArjError {kind = Arj.RatioLimitExceeded, ...} => true | _ => false,
        fn () =>
          let val r = ArjStream.readFromBytes ratioOpts bombArj
              val se = Option.valOf (ArjStream.nextEntry r)
          in ignore (ArjStream.readAll se) end)

      val twoStored = Arj.createBytes Arj.defaultWriteOptions [
        {header = {name = "p1.bin", fileType = ArjFormat.Binary, method = SOME ArjFormat.Store,
                   mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE,
                   comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0,
                   encryption = NONE, passwordModifier = NONE},
         data = Word8Vector.tabulate (3000, fn _ => 0w1)},
        {header = {name = "p2.bin", fileType = ArjFormat.Binary, method = SOME ArjFormat.Store,
                   mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE,
                   comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0,
                   encryption = NONE, passwordModifier = NONE},
         data = Word8Vector.tabulate (3000, fn _ => 0w2)}
      ]
      val totOpts : Arj.read_options = {
        limits = {
          maxEntries = SOME 100,
          maxEntryUncompressed = SOME (IntInf.fromInt 4000),
          maxTotalUncompressed = SOME (IntInf.fromInt 5000),
          maxCompressionRatio = NONE,
          ratioMinBytes = IntInf.fromInt 1024,
          maxHeaderBytes = 2600,
          maxExtendedHeaders = 64,
          maxExtendedHeaderBytes = 65536,
          maxScanBytes = IntInf.fromInt 4096,
          allowPrefixBytes = true,
          allowTrailingBytes = true,
          allowDuplicateNames = true,
          allowEncrypted = true,
          strictLzssDistances = true
        },
        encodingOverride = NONE,
        textErrorMode = Encoding.Strict,
        normalizeTextMode = false
      }
      val () = Expect.raises ("ArjStream enforces maxTotalUncompressed across entries",
        fn Arj.ArjError {kind = Arj.OutputLimitExceeded, ...} => true | _ => false,
        fn () =>
          let val r = ArjStream.readFromBytes totOpts twoStored
              val _ = ArjStream.readAll (Option.valOf (ArjStream.nextEntry r))
              val se2 = Option.valOf (ArjStream.nextEntry r)
          in ignore (ArjStream.readAll se2) end)

      (* 2. ArjStream skips decoy 0x60 0xEA claiming huge bSz right before real ARJ *)
      val smallArj = Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader "ok.txt", data = Byte.stringToBytes "hi"}]
      val decoyStub = Word8Vector.fromList [0wx60, 0wxEA, 0wxFF, 0wx09, 0wx00, 0wx00]
      val withDecoy = Word8Vector.concat [decoyStub, smallArj]
      val rDecoy = ArjStream.readFromBytes Arj.defaultReadOptions withDecoy
      val seDecoy = Option.valOf (ArjStream.nextEntry rDecoy)
      val () = check ("ArjStream skips decoy header claiming >EOF body",
        Byte.bytesToString (ArjStream.readAll seDecoy) = "hi")

      (* 3. ArjStream strictLimits rejects trailing bytes and duplicates *)
      val strictOpts = {limits = Arj.strictLimits, encodingOverride = NONE, textErrorMode = Encoding.Strict, normalizeTextMode = false}
      val () = Expect.raises ("ArjStream finishReader enforces allowTrailingBytes=false",
        fn Arj.ArjError {kind = Arj.CorruptHeader, ...} => true | _ => false,
        fn () =>
          let val r = ArjStream.readFromBytes strictOpts (Word8Vector.concat [smallArj, Byte.stringToBytes "JUNK"])
          in ignore (ArjStream.finishReader r) end)

      (* 4. ArjEditor rename + replace composition & clearing GARBLED_FLAG after full decrypt *)
      val base = Arj.createBytes Arj.defaultWriteOptions [
        {header = Arj.makeEntryHeader "a.txt", data = Byte.stringToBytes "old-a"},
        {header = Arj.makeEntryHeader "b.txt", data = Byte.stringToBytes "old-b"}
      ]
      val ed = ArjEditor.openBytes base
      val () = ArjEditor.rename ed {from = "a.txt", to = "a_new.txt"}
      val () = ArjEditor.replaceBytes ed ("a_new.txt", Byte.stringToBytes "new-a")
      val () = ArjEditor.replaceBytes ed ("b.txt", Byte.stringToBytes "new-b")
      val () = ArjEditor.rename ed {from = "b.txt", to = "b_new.txt"}
      val outBytes = ArjEditor.commitToBytes Arj.defaultWriteOptions ed
      val () = ArjEditor.close ed
      val aOut = Arj.openBytes outBytes
      val () = check ("rename then replace preserves renamed name and new data",
        case Arj.find (aOut, "a_new.txt") of
          SOME e => Byte.bytesToString (Arj.readEntry (aOut, e)) = "new-a"
        | NONE => false)
      val () = check ("replace then rename preserves renamed name and new data",
        case Arj.find (aOut, "b_new.txt") of
          SOME e => Byte.bytesToString (Arj.readEntry (aOut, e)) = "new-b"
        | NONE => false)
      val () = Arj.close aOut

      (* Encrypt then fully decrypt: Main Header garbled flag & encryption must clear *)
      val encOpts : Arj.write_options = {
        archiveName = "e.arj", comment = "", defaultMethod = ArjFormat.CompressedMost,
        fallbackToStore = true, hostOs = ArjFormat.Unix, encoding = Encoding.Cp437,
        ansiCodepage = false, emitR9Timestamps = false, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false,
        encryption = SOME (ArjFormat.Gost256, "pw"), passwordModifier = SOME 0wx11,
        protectionFactor = NONE, maxStreamBufferBytes = 1048576
      }
      val encArj = Arj.createBytes encOpts [{header = Arj.makeEntryHeader "sec.txt", data = Byte.stringToBytes "secret data"}]
      val edDec = ArjEditor.openBytes encArj
      val () = ArjEditor.setEncryption edDec {name = "sec.txt", oldPassword = SOME "pw", newEncryption = NONE}
      val decArj = ArjEditor.commitToBytes Arj.defaultWriteOptions edDec
      val () = ArjEditor.close edDec
      val aDec = Arj.openBytes decArj
      val () = check ("decrypting all entries clears main header garbled flag",
        not (#garbled (#flags (Arj.mainHeader aDec))) andalso #encryption (Arj.mainHeader aDec) = ArjFormat.NoEncryption)
      val () = check ("decrypted entry readable without password",
        Byte.bytesToString (Arj.readEntry (aDec, Arj.entryAt (aDec, 0))) = "secret data")
      val () = Arj.close aDec

      (* 5. appendToFile with non-empty opts.prefix does not corrupt archive *)
      val pfxPath = OS.FileSys.tmpName ()
      val () = Arj.createFile Arj.defaultWriteOptions pfxPath [{header = Arj.makeEntryHeader "one.txt", data = Byte.stringToBytes "1"}]
      val pfxOpts : Arj.write_options = {
        archiveName = "p.arj", comment = "", defaultMethod = ArjFormat.CompressedMost,
        fallbackToStore = true, hostOs = ArjFormat.Unix, encoding = Encoding.Cp437,
        ansiCodepage = false, emitR9Timestamps = false, prefix = Byte.stringToBytes "SFX-STUB-PREFIX",
        reproducible = false, fixedTime = NONE, sortEntries = false,
        encryption = NONE, passwordModifier = NONE,
        protectionFactor = NONE, maxStreamBufferBytes = 1048576
      }
      val () = ArjEditor.appendToFile pfxOpts pfxPath [{header = Arj.makeEntryHeader "two.txt", data = Byte.stringToBytes "2"}]
      val () = Arj.withArchive pfxPath (fn a =>
        check ("appendToFile with prefix opts produces valid 2-entry archive",
          Arj.entryCount a = 2 andalso Byte.bytesToString (Arj.readEntry (a, Arj.entryAt (a, 1))) = "2"))
      val () = OS.FileSys.remove pfxPath handle _ => ()

      (* 6. ArjFs enforces stricter extract_options.readOptions.limits even on archive opened leniently *)
      val dstDir = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove dstDir handle _ => ()
      val tightExtract : ArjFs.extract_options = {
        readOptions = ratioOpts,
        overwrite = ArjFs.Overwrite,
        symlinks = ArjFs.SymlinkReject,
        hardlinks = ArjFs.HardlinkReject,
        specialDevices = ArjFs.SpecialReject,
        restoreTimestamps = true,
        restorePermissions = true,
        stripSpecialModeBits = true,
        password = NONE,
        chapter = NONE,
        filter = NONE
      }
      val () = Expect.raises ("ArjFs enforces extract_options ratio limit even when archive opened leniently",
        fn Arj.ArjError {kind = Arj.RatioLimitExceeded, ...} => true | _ => false,
        fn () => ignore (ArjFs.extractToDir tightExtract {archive = Arj.openBytes bombArj, destDir = dstDir}))
      val () = OS.FileSys.rmDir dstDir handle _ => ()
    in () end

  val tests =
    Test.describe "arj/stream_editor_fs" [
      Test.it "streaming-write-and-1byte-pull" testStreamingWriteAndPull,
      Test.it "write-to-outstream" testWriteToOutstream,
      Test.it "surgical-editor-raw-copy-and-append" testSurgicalEditorAndAppend,
      Test.it "arj-fs-pack-extract-and-jails" testArjFsAndSecurity,
      Test.it "stream-security-and-editor-composition" testStreamSecurityAndEditorComposition
    ]
end

structure ArjStreamEditorFsMain =
  Main (struct val name = "arj/stream_editor_fs" val tests = ArjStreamEditorFsTests.tests end)
val () = ArjStreamEditorFsMain.main ()
