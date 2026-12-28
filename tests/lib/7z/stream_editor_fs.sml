(* libraries: test/unit binary compress archive io *)
(* Unit tests for SevenZipStream, SevenZipEditor (raw untouched-folder copy
   for solid & non-solid, partial solid repack, commitAtomic, O(delta+header)
   appendToFile), and SevenZipFs (pack/extract + Zip-Slip + symlink-jail +
   anti-items). *)
structure SevenZipStreamEditorFsTests =
struct
  val check = Expect.that

  fun mkRepeat (s, n) = Byte.stringToBytes (String.concat (List.tabulate (n, fn _ => s)))

  fun rmTree path =
    if not (ArchiveFs.pathExists path) then ()
    else if OS.FileSys.isLink path then OS.FileSys.remove path
    else if OS.FileSys.isDir path then
      let
        val ds = OS.FileSys.openDir path
        fun lp () =
          case OS.FileSys.readDir ds of
            NONE => OS.FileSys.closeDir ds
          | SOME n => (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else (); lp ())
      in lp (); OS.FileSys.rmDir path end
    else OS.FileSys.remove path

  fun readRawFolderBytes (a, fi) =
    let val b = ByteBuf.new 256
        val () = SevenZip.streamRawFolder (a, fi, fn sl => ByteBuf.pushSlice (b, sl))
    in ByteBuf.toVector b end

  fun testStreamWriterAndEditorZeroRecompression () =
    let
      val p1 = mkRepeat ("solid-folder-0-alpha ", 30)
      val p2 = mkRepeat ("solid-folder-0-beta ", 30)
      val p3 = mkRepeat ("solid-folder-1-gamma ", 30)
      val p4 = mkRepeat ("solid-folder-1-delta ", 30)
      val opts : SevenZip.write_options = {
        method = SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast),
        filter = SevenZip.NoFilter, solid = SevenZip.Solid,
        compressHeaders = false, password = NONE, encryptHeaders = false,
        kdfCyclesPower = 10, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false,
        deterministicCryptoSeed = NONE
      }
      (* Create 2 explicit solid folders using flushSolidFolder *)
      val (w, done) = SevenZipStream.writeToBytes opts
      val () = SevenZipStream.addEntry w (SevenZip.makeEntryHeader "f0/a.txt", p1)
      val () = SevenZipStream.addEntry w (SevenZip.makeEntryHeader "f0/b.txt", p2)
      val () = SevenZipStream.flushSolidFolder w
      val () = SevenZipStream.addEntry w (SevenZip.makeEntryHeader "f1/c.txt", p3)
      val () = SevenZipStream.addEntry w (SevenZip.makeEntryHeader "f1/d.txt", p4)
      val () = SevenZipStream.finishWriter w
      val origBytes = done ()

      val a0 = SevenZip.openBytes origBytes
      val rawF0Before = readRawFolderBytes (a0, 0)

      (* Edit: rename f0/a.txt (untouched folder 0 -> raw copy!), delete f1/d.txt (dirty folder 1 -> repack!), add new.txt *)
      val ed = SevenZipEditor.openBytes origBytes
      val () = SevenZipEditor.rename ed {from = "f0/a.txt", to = "f0/a_renamed.txt"}
      val () = ignore (SevenZipEditor.remove ed "f1/d.txt")
      val () = SevenZipEditor.addBytes ed (SevenZip.makeEntryHeader "new.txt", Byte.stringToBytes "fresh")
      val pl = SevenZipEditor.plan ed
      val editedBytes = SevenZipEditor.commitToBytes opts ed
      val () = SevenZipEditor.close ed

      val a1 = SevenZip.openBytes editedBytes
      val rawF0After = readRawFolderBytes (a1, 0)

      (* Test fast O(delta + header) appendToFile on disk *)
      val tmpP = OS.FileSys.tmpName ()
      val () = SevenZip.createFile opts tmpP [
        {header = SevenZip.makeEntryHeader "one.txt", data = Byte.stringToBytes "1111"}
      ]
      val () = SevenZipEditor.appendToFile opts tmpP [
        {header = SevenZip.makeEntryHeader "two.txt", data = Byte.stringToBytes "2222"}
      ]
      val aApp = SevenZip.openFile tmpP
      val appOk =
        SevenZip.entryCount aApp = 2 andalso
        SevenZip.readEntryText (aApp, Option.valOf (SevenZip.find (aApp, "one.txt"))) = "1111" andalso
        SevenZip.readEntryText (aApp, Option.valOf (SevenZip.find (aApp, "two.txt"))) = "2222"
      val () = SevenZip.close aApp
      val () = OS.FileSys.remove tmpP handle _ => ()
    in
      check ("orig has 2 solid folders", SevenZip.folderCount a0 = 2);
      check ("plan: 1 rawCopiedFolder, 1 repackedFolder",
             #rawCopiedFolders pl = 1 andalso #repackedFolders pl = 1 andalso #addedEntries pl = 1 andalso #removedEntries pl = 1);
      check ("untouched solid folder 0 raw packed bytes BIT-FOR-BIT IDENTICAL",
             rawF0Before = rawF0After);
      check ("renamed f0/a_renamed.txt readable",
             SevenZip.readEntry (a1, Option.valOf (SevenZip.find (a1, "f0/a_renamed.txt"))) = p1);
      check ("repacked f1/c.txt readable",
             SevenZip.readEntry (a1, Option.valOf (SevenZip.find (a1, "f1/c.txt"))) = p3);
      check ("f1/d.txt removed", SevenZip.find (a1, "f1/d.txt") = NONE);
      check ("new.txt added", SevenZip.readEntryText (a1, Option.valOf (SevenZip.find (a1, "new.txt"))) = "fresh");
      check ("O(delta + header) appendToFile works cleanly", appOk)
    end

  fun testFsPackExtractAndSecurity () =
    let
      val base = OS.FileSys.tmpName ()
      val srcDir = base ^ "/src"
      val outDir = base ^ "/out"
      val z7Path = base ^ "/pkg.7z"
      val () = rmTree base
      val () = OS.FileSys.mkDir base
      val () = OS.FileSys.mkDir srcDir
      val () = OS.FileSys.mkDir (srcDir ^ "/sub")
      val () = OS.FileSys.mkDir (srcDir ^ "/empty_dir")
      fun writeTxt (p, s) = let val o1 = BinIO.openOut p in BinIO.output (o1, Byte.stringToBytes s); BinIO.closeOut o1 end
      fun readTxt p = let val i1 = BinIO.openIn p val v = BinIO.inputAll i1 in BinIO.closeIn i1; Byte.bytesToString v end
      val () = writeTxt (srcDir ^ "/root.txt", "root 7z")
      val () = writeTxt (srcDir ^ "/sub/nested.txt", "nested 7z")
      val () = SevenZipFs.packDir SevenZipFs.defaultPackOptions {sourceDir = srcDir, outPath = z7Path}
      val rep = SevenZipFs.extractFileToDir SevenZipFs.defaultExtractOptions {path = z7Path, destDir = outDir}
      val rootTxt = readTxt (outDir ^ "/root.txt")
      val nestedTxt = readTxt (outDir ^ "/sub/nested.txt")
      val emptyOk = OS.FileSys.isDir (outDir ^ "/empty_dir")

      (* Zip-Slip blocked *)
      val evil = SevenZip.createBytes SevenZip.defaultWriteOptions [
        {header = SevenZip.makeEntryHeader "../../escape.txt", data = Byte.stringToBytes "pwn"}
      ]
      val zipSlipBlocked =
        (ignore (SevenZipFs.extractToDir SevenZipFs.defaultExtractOptions {archive = SevenZip.openBytes evil, destDir = base ^ "/jail"}); false)
        handle SevenZip.SevenZipError {kind = SevenZip.UnsafePath _, ...} => true

      (* Symlink rejected by default *)
      val (wS, doneS) = SevenZipStream.writeToBytes SevenZip.defaultWriteOptions
      val () = SevenZipStream.addSymlink wS {name = "lnk", target = "../../etc/passwd", mtime = NONE}
      val () = SevenZipStream.finishWriter wS
      val symBlocked =
        (ignore (SevenZipFs.extractToDir SevenZipFs.defaultExtractOptions {archive = SevenZip.openBytes (doneS ()), destDir = base ^ "/jail2"}); false)
        handle SevenZip.SevenZipError {kind = SevenZip.UnsafePath _, ...} => true

      (* Anti-item ignored by default, rejected under AntiReject *)
      val (wA, doneA) = SevenZipStream.writeToBytes SevenZip.defaultWriteOptions
      val () = SevenZipStream.addAntiItem wA "root.txt"
      val () = SevenZipStream.finishWriter wA
      val antiArch = SevenZip.openBytes (doneA ())
      val repAnti = SevenZipFs.extractToDir SevenZipFs.defaultExtractOptions {archive = antiArch, destDir = outDir}
      val antiRejOpts : SevenZipFs.extract_options = {
        readOptions = SevenZip.defaultReadOptions, overwrite = SevenZipFs.Overwrite,
        symlinks = SevenZipFs.SymlinkReject, antiItems = SevenZipFs.AntiReject,
        restoreTimestamps = false, restorePermissions = false, stripSpecialModeBits = true, filter = NONE
      }
      val antiRejected =
        (ignore (SevenZipFs.extractToDir antiRejOpts {archive = antiArch, destDir = outDir}); false)
        handle SevenZip.SevenZipError {kind = SevenZip.UnsafePath _, ...} => true
      val rootStillThere = ArchiveFs.pathExists (outDir ^ "/root.txt")
      val outStreamPath = base ^ "/outstream.7z"
      val outS = BinIO.openOut outStreamPath
      val wOut = SevenZipStream.writeToOutstream SevenZip.defaultWriteOptions outS
      val () = SevenZipStream.addEntry wOut (SevenZip.makeEntryHeader "s.txt", Byte.stringToBytes "stream-out")
      val () = SevenZipStream.finishWriter wOut
      val () = BinIO.closeOut outS handle _ => ()

      fun checkPull (lbl, r) =
        let
          val se = Option.valOf (SevenZipStream.nextEntry r)
          val txt = Byte.bytesToString (SevenZipStream.readAll se)
          val sum = SevenZipStream.finishReader r
        in
          check (lbl, txt = "stream-out" andalso #entriesRead sum = 1)
        end
      val () = checkPull ("SevenZipStream.readFromFile",
        SevenZipStream.readFromFile SevenZip.defaultReadOptions outStreamPath)
      val src = ByteSource.fromFile outStreamPath
      val () = checkPull ("SevenZipStream.readFromSource",
        SevenZipStream.readFromSource SevenZip.defaultReadOptions src)
      val () = ByteSource.close src
      val ins = BinIO.openIn outStreamPath
      val () = checkPull ("SevenZipStream.readFromInstream",
        SevenZipStream.readFromInstream SevenZip.defaultReadOptions ins)
      val () = BinIO.closeIn ins handle _ => ()
      val () = rmTree base
    in
      check ("packDir + extractFileToDir files", #filesExtracted rep = 2);
      check ("root.txt extracted", rootTxt = "root 7z");
      check ("sub/nested.txt extracted", nestedTxt = "nested 7z");
      check ("empty_dir preserved", emptyOk);
      check ("Zip-Slip blocked", zipSlipBlocked);
      check ("POSIX symlink rejected by default", symBlocked);
      check ("AntiItem ignored safely by default", #entriesSkipped repAnti = 1 andalso rootStillThere);
      check ("AntiItem rejected under AntiReject", antiRejected)
    end

  fun testLazyReaderEditorMetaAndFsFixes () =
    let
      val opts : SevenZip.write_options = {
        method = SevenZip.WriteCopy, filter = SevenZip.NoFilter, solid = SevenZip.NonSolid,
        compressHeaders = false, password = NONE, encryptHeaders = false,
        kdfCyclesPower = 10, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false,
        deterministicCryptoSeed = NONE
      }
      val twoFolderBytes = SevenZip.createBytes opts [
        {header = SevenZip.makeEntryHeader "f0.txt", data = Byte.stringToBytes "zero"},
        {header = SevenZip.makeEntryHeader "f1.txt", data = Byte.stringToBytes "one"}
      ]
      (* 1. Lazy pull reader: skipping all entries decodes 0 folders; reading only 1 decodes 1 folder *)
      val rSkip = SevenZipStream.readFromBytes SevenZip.defaultReadOptions twoFolderBytes
      val () =
        let fun lp () = case SevenZipStream.nextEntry rSkip of NONE => () | SOME se => (SevenZipStream.skipEntry se; lp ())
        in lp () end
      val sumSkip = SevenZipStream.finishReader rSkip

      val rOne = SevenZipStream.readFromBytes SevenZip.defaultReadOptions twoFolderBytes
      val se0 = Option.valOf (SevenZipStream.nextEntry rOne)
      val got0 = Byte.bytesToString (SevenZipStream.readAll se0)
      val se1 = Option.valOf (SevenZipStream.nextEntry rOne)
      val () = SevenZipStream.skipEntry se1
      val sumOne = SevenZipStream.finishReader rOne

      (* 2. SevenZipEditor: setMetadata + replaceBytes preserves patched mtime; replacing empty entry marks headerOnlyEdit = false *)
      val tPatch = Option.valOf (ArchiveTime.unixU32ToInstant 0w1700000123)
      val withEmpty = SevenZip.createBytes opts [
        {header = SevenZip.makeEntryHeader "empty.txt", data = Word8Vector.fromList []},
        {header = SevenZip.makeEntryHeader "full.txt", data = Byte.stringToBytes "old"}
      ]
      val ed = SevenZipEditor.openBytes withEmpty
      val () = SevenZipEditor.setMetadata ed ("full.txt", {
        ctime = NONE, atime = NONE, mtime = SOME tPatch, winAttrs = NONE, posixMode = SOME 0wx81ED
      })
      val () = SevenZipEditor.replaceBytes ed ("full.txt", Byte.stringToBytes "new")
      val updatedEmpty = SevenZipEditor.updateBytes ed (SevenZip.makeEntryHeader "empty.txt", Word8Vector.fromList [])
      val edEmptyRepl = SevenZipEditor.openBytes withEmpty
      val () = SevenZipEditor.replaceBytes edEmptyRepl ("empty.txt", Byte.stringToBytes "now-non-empty")
      val plEmptyRepl = SevenZipEditor.plan edEmptyRepl
      val () = SevenZipEditor.close edEmptyRepl
      val editedB = SevenZipEditor.commitToBytes opts ed
      val () = SevenZipEditor.close ed
      val aEd = SevenZip.openBytes editedB
      val eFull = Option.valOf (SevenZip.find (aEd, "full.txt"))

      (* 3. SevenZipFs: AntiDeleteSafe must not create missing parent dirs *)
      val base = OS.FileSys.tmpName ()
      val () = rmTree base
      val () = OS.FileSys.mkDir base
      val antiTargetDir = base ^ "/anti_root"
      val () = OS.FileSys.mkDir antiTargetDir
      val (wAnti, doneAnti) = SevenZipStream.writeToBytes opts
      val () = SevenZipStream.addAntiItem wAnti "ghost_dir/missing.txt"
      val () = SevenZipStream.finishWriter wAnti
      val antiDelOpts : SevenZipFs.extract_options = {
        readOptions = SevenZip.defaultReadOptions, overwrite = SevenZipFs.Overwrite,
        symlinks = SevenZipFs.SymlinkReject, antiItems = SevenZipFs.AntiDeleteSafe,
        restoreTimestamps = false, restorePermissions = false, stripSpecialModeBits = true, filter = NONE
      }
      val _ = SevenZipFs.extractToDir antiDelOpts {archive = SevenZip.openBytes (doneAnti ()), destDir = antiTargetDir}
      val ghostCreated = ArchiveFs.pathExists (antiTargetDir ^ "/ghost_dir")

      (* 4. SevenZipFs.extractToDir enforces stricter maxEntryUncompressed in extract_options *)
      val d0 = SevenZip.defaultLimits
      val strictEntryOpts : SevenZipFs.extract_options = {
        readOptions = {
          limits = {
            maxEntries = #maxEntries d0, maxEntryUncompressed = SOME (IntInf.fromInt 2),
            maxFolderUncompressed = #maxFolderUncompressed d0, maxTotalUncompressed = #maxTotalUncompressed d0,
            maxCompressionRatio = #maxCompressionRatio d0, ratioMinBytes = #ratioMinBytes d0,
            maxHeaderBytes = #maxHeaderBytes d0, maxHeaderChainDepth = #maxHeaderChainDepth d0,
            maxCodersPerFolder = #maxCodersPerFolder d0, maxDictSize = #maxDictSize d0,
            maxPpmdMemBytes = #maxPpmdMemBytes d0, maxKdfCyclesPower = #maxKdfCyclesPower d0,
            maxScanBytes = #maxScanBytes d0, allowPrefixBytes = #allowPrefixBytes d0,
            allowTrailingBytes = #allowTrailingBytes d0, allowDuplicateNames = #allowDuplicateNames d0
          },
          password = NONE
        },
        overwrite = SevenZipFs.Overwrite, symlinks = SevenZipFs.SymlinkReject,
        antiItems = SevenZipFs.AntiIgnore, restoreTimestamps = false,
        restorePermissions = false, stripSpecialModeBits = true, filter = NONE
      }
      val fsLimitBlocked =
        (ignore (SevenZipFs.extractToDir strictEntryOpts {archive = SevenZip.openBytes twoFolderBytes, destDir = base ^ "/lim_out"}); false)
        handle SevenZip.SevenZipError {kind = SevenZip.OutputLimitExceeded, ...} => true
      val () = rmTree base
    in
      check ("lazy pull reader decodes 0 folders when all skipped", #entriesRead sumSkip = 2 andalso #foldersDecoded sumSkip = 0);
      check ("lazy pull reader decodes only 1 of 2 folders", got0 = "zero" andalso #foldersDecoded sumOne = 1);
      check ("SevenZipEditor replaceBytes preserves queued setMetadata mtime/mode",
             #mtime eFull = SOME tPatch andalso #posixMode eFull = SOME 0wx81ED andalso SevenZip.readEntryText (aEd, eFull) = "new");
      check ("SevenZipEditor updateBytes skips unchanged 0-byte file", not updatedEmpty);
      check ("SevenZipEditor plan marks replacing empty file as non-headerOnlyEdit", not (#headerOnlyEdit plEmptyRepl));
      check ("SevenZipFs AntiDeleteSafe does not create missing parent dirs", not ghostCreated);
      check ("SevenZipFs extractToDir enforces extract_options maxEntryUncompressed", fsLimitBlocked)
    end

  val tests =
    Test.describe "7z/stream_editor_fs" [
      Test.it "stream-and-editor-zero-recompression" testStreamWriterAndEditorZeroRecompression,
      Test.it "fs-pack-extract-and-security" testFsPackExtractAndSecurity,
      Test.it "lazy-reader-editor-meta-and-fs-fixes" testLazyReaderEditorMetaAndFsFixes
    ]
end

structure SevenZipStreamEditorFsMain =
  Main (struct val name = "7z/stream_editor_fs" val tests = SevenZipStreamEditorFsTests.tests end)
val () = SevenZipStreamEditorFsMain.main ()
